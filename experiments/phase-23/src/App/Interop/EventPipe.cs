using System.IO.Pipes;
using System.Runtime.InteropServices;
using System.Security.Principal;
using Microsoft.Win32.SafeHandles;

namespace AIDesk.Spike.App.Interop;

/// <summary>
/// The server end of the event pipe, made with CreateNamedPipe itself
/// (23.13), so that each protection is set explicitly rather than assumed of
/// .NET's <see cref="PipeOptions.CurrentUserOnly"/> (the measure "hooks"
/// compares the two over <c>\\&lt;machine&gt;\pipe\…</c>). The pipe is made with:
/// <list type="bullet">
/// <item><c>PIPE_REJECT_REMOTE_CLIENTS</c>, so remote clients are refused;</item>
/// <item>a DACL that denies network logons (NU) and allows only the current user;</item>
/// <item><c>FILE_FLAG_FIRST_PIPE_INSTANCE</c> on the first instance, so that a
/// process which took the name first is noticed instead of receiving the events.</item>
/// </list>
/// </summary>
internal static unsafe partial class EventPipe
{
    const uint PipeAccessInbound = 0x1;
    const uint FileFlagOverlapped = 0x40000000;
    const uint FileFlagFirstPipeInstance = 0x00080000;
    const uint PipeRejectRemoteClients = 0x8;
    const uint PipeUnlimitedInstances = 255;
    const uint SeKernelObject = 6;
    const uint DaclSecurityInformation = 4;

    [StructLayout(LayoutKind.Sequential)]
    struct SecurityAttributes
    {
        public uint nLength;
        public nint lpSecurityDescriptor;
        public int bInheritHandle;
    }

    [LibraryImport("kernel32.dll", SetLastError = true)]
    private static partial nint CreateNamedPipeW(char* name, uint openMode, uint pipeMode, uint maxInstances, uint outSize, uint inSize, uint defaultTimeout, SecurityAttributes* attributes);

    [LibraryImport("advapi32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool ConvertStringSecurityDescriptorToSecurityDescriptorW(char* sddl, uint revision, out nint descriptor, nint size);

    [LibraryImport("advapi32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool ConvertSecurityDescriptorToStringSecurityDescriptorW(nint descriptor, uint revision, uint information, out nint text, out uint length);

    [LibraryImport("advapi32.dll")]
    private static partial uint GetSecurityInfo(nint handle, uint objectType, uint information, nint owner, nint group, out nint dacl, nint sacl, out nint descriptor);

    [LibraryImport("kernel32.dll")]
    private static partial nint LocalFree(nint memory);

    /// <summary>The DACL: network logons denied, the current user allowed, nobody else.</summary>
    public static string Sddl(bool denyNetwork = true) =>
        "D:P" + (denyNetwork ? "(D;;GA;;;NU)" : "") + $"(A;;GA;;;{WindowsIdentity.GetCurrent().User!.Value})";

    /// <summary>
    /// One server instance, or null with the Win32 error (5 for the first
    /// instance: the name is taken). The app always keeps both protections;
    /// turning one off is for the measure's controls only.
    /// </summary>
    public static NamedPipeServerStream? Create(string name, bool first, out int error, bool rejectRemote = true, bool denyNetwork = true)
    {
        error = 0;
        var sddl = Sddl(denyNetwork);
        nint descriptor;
        fixed (char* text = sddl)
        {
            if (!ConvertStringSecurityDescriptorToSecurityDescriptorW(text, 1, out descriptor, 0))
            {
                error = Marshal.GetLastPInvokeError();
                return null;
            }
        }
        try
        {
            var attributes = new SecurityAttributes { nLength = (uint)sizeof(SecurityAttributes), lpSecurityDescriptor = descriptor };
            var path = @"\\.\pipe\" + name;
            nint handle;
            fixed (char* pipe = path)
            {
                handle = CreateNamedPipeW(pipe, PipeAccessInbound | FileFlagOverlapped | (first ? FileFlagFirstPipeInstance : 0),
                    rejectRemote ? PipeRejectRemoteClients : 0, PipeUnlimitedInstances, 4096, 4096, 0, &attributes);
            }
            if (handle == -1)
            {
                error = Marshal.GetLastPInvokeError();
                return null;
            }
            return new NamedPipeServerStream(PipeDirection.In, isAsync: true, isConnected: false, new SafePipeHandle(handle, ownsHandle: true));
        }
        finally
        {
            LocalFree(descriptor);
        }
    }

    /// <summary>The DACL a pipe really has, as SDDL with the user's SID replaced by "&lt;user&gt;".</summary>
    public static string Dacl(NamedPipeServerStream server)
    {
        var handle = server.SafePipeHandle.DangerousGetHandle();
        if (GetSecurityInfo(handle, SeKernelObject, DaclSecurityInformation, 0, 0, out _, 0, out var descriptor) != 0) return "unreadable";
        try
        {
            if (!ConvertSecurityDescriptorToStringSecurityDescriptorW(descriptor, 1, DaclSecurityInformation, out var text, out _)) return "unconvertible";
            try
            {
                var sddl = Marshal.PtrToStringUni(text) ?? "";
                var user = WindowsIdentity.GetCurrent().User?.Value;
                return user is null ? sddl : sddl.Replace(user, "<user>", StringComparison.Ordinal);
            }
            finally
            {
                LocalFree(text);
            }
        }
        finally
        {
            LocalFree(descriptor);
        }
    }
}
