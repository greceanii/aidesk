using AIDesk.Spike.App.Interop;

namespace AIDesk.Spike.App.Measure;

/// <summary>The counters of one process at one moment.</summary>
internal readonly record struct ProcessSample(
    int Pid, int ParentPid, string Name, long PrivateWorkingSet, long PrivateBytes, long WorkingSet, TimeSpan Cpu, uint Handles);

/// <summary>
/// Reads what the phase measures: the private working set (Task Manager's
/// "Memory"), private bytes, the working set, CPU time and handles, for this
/// process and for every process below it, which are sorted into ConPTY hosts
/// (conhost.exe, OpenConsole.exe) and the rest (shells, CLIs, fixtures).
/// </summary>
internal static unsafe class ProcessProbe
{
    public static ProcessSample Self() => Sample(Environment.ProcessId, 0, "self", Win32.GetCurrentProcess(), ownsHandle: false)!.Value;

    public static ProcessSample? Sample(int pid, int parent, string name)
    {
        var handle = Win32.OpenProcess(Win32.ProcessQueryLimitedInformation, false, pid);
        if (handle == 0) return null;
        return Sample(pid, parent, name, handle, ownsHandle: true);
    }

    static ProcessSample? Sample(int pid, int parent, string name, nint handle, bool ownsHandle)
    {
        try
        {
            var counters = new Win32.ProcessMemoryCountersEx2 { cb = (uint)sizeof(Win32.ProcessMemoryCountersEx2) };
            if (!Win32.GetProcessMemoryInfo(handle, &counters, counters.cb)) return null;
            Win32.GetProcessTimes(handle, out _, out _, out var kernel, out var user);
            Win32.GetProcessHandleCount(handle, out var handles);
            return new ProcessSample(pid, parent, name, (long)counters.PrivateWorkingSetSize, (long)counters.PrivateUsage,
                (long)counters.WorkingSetSize, TimeSpan.FromTicks(kernel + user), handles);
        }
        finally
        {
            if (ownsHandle) Win32.CloseHandle(handle);
        }
    }

    /// <summary>Process creation time of this process, as UTC.</summary>
    public static DateTime SelfCreationTime()
    {
        Win32.GetProcessTimes(Win32.GetCurrentProcess(), out var creation, out _, out _, out _);
        return DateTime.FromFileTimeUtc(creation);
    }

    /// <summary>Every process now: PID, parent PID, exe name.</summary>
    static List<(int Pid, int Parent, string Name)> Snapshot()
    {
        var entries = new List<(int Pid, int Parent, string Name)>();
        var snapshot = Win32.CreateToolhelp32Snapshot(Win32.Th32csSnapProcess, 0);
        if (snapshot == -1) return entries;
        try
        {
            var entry = new Win32.ProcessEntry32W { dwSize = (uint)sizeof(Win32.ProcessEntry32W) };
            if (Win32.Process32FirstW(snapshot, &entry))
            {
                do
                {
                    entries.Add(((int)entry.th32ProcessID, (int)entry.th32ParentProcessID, new string(entry.szExeFile)));
                } while (Win32.Process32NextW(snapshot, &entry));
            }
        }
        finally
        {
            Win32.CloseHandle(snapshot);
        }
        return entries;
    }

    /// <summary>The exe names above this process, the parent first (23.14: who started the app).</summary>
    public static List<string> Ancestors(int depth = 4)
    {
        var byPid = new Dictionary<int, (int Parent, string Name)>();
        foreach (var e in Snapshot()) byPid[e.Pid] = (e.Parent, e.Name);
        var names = new List<string>();
        var pid = Environment.ProcessId;
        while (names.Count < depth && byPid.TryGetValue(pid, out var self) && byPid.TryGetValue(self.Parent, out var parent) && self.Parent != pid)
        {
            names.Add(parent.Name);
            pid = self.Parent;
        }
        return names;
    }

    /// <summary>Every process below <paramref name="root"/> (not the root itself).</summary>
    public static List<ProcessSample> Descendants(int root)
    {
        var entries = Snapshot();
        var byParent = entries.ToLookup(e => e.Parent);
        var result = new List<ProcessSample>();
        var queue = new Queue<int>([root]);
        var seen = new HashSet<int> { root };
        while (queue.Count > 0)
        {
            foreach (var child in byParent[queue.Dequeue()])
            {
                // PIDs are reused: a "child" whose parent PID is old may not be ours.
                if (!seen.Add(child.Pid)) continue;
                queue.Enqueue(child.Pid);
                if (Sample(child.Pid, child.Parent, child.Name) is { } sample) result.Add(sample);
            }
        }
        return result;
    }

    public static bool IsHost(in ProcessSample sample) =>
        sample.Name.Equals("conhost.exe", StringComparison.OrdinalIgnoreCase)
        || sample.Name.Equals("OpenConsole.exe", StringComparison.OrdinalIgnoreCase);
}
