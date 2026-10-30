import AIDeskCore
import AppKit
import Foundation

/// Sleeps until a moment and wakes once: no polling (phase 16, F10; the
/// budget of `PERFORMANCE.md`, nothing constant while idle).
@MainActor
protocol HideUntilTimer: AnyObject {
    func schedule(after delay: TimeInterval, _ fire: @escaping @MainActor () -> Void)
    func cancel()
}

@MainActor
final class SleepingHideUntilTimer: HideUntilTimer {
    private var task: Task<Void, Never>?

    func schedule(after delay: TimeInterval, _ fire: @escaping @MainActor () -> Void) {
        task?.cancel()
        task = Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay), tolerance: .seconds(1), clock: .continuous)
            guard !Task.isCancelled else { return }
            fire()
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}

/// Hide Until… (phase 16, F10): only the project's row is hidden. Its sessions
/// keep running and a waiting agent reaches the user as usual, so nothing here
/// touches a run or the attention queue.
extension AppModel {
    func hide(_ project: ProjectID, until moment: Date) {
        sidebarVisibility.hide(project, until: moment)
        hiddenUntilChanged()
    }

    /// Hide Project (with no time) and Show Now.
    func setHidden(_ project: ProjectID, _ hidden: Bool) {
        sidebarVisibility.setHidden(project, hidden)
        hiddenUntilChanged()
    }

    /// Brings back every project whose moment has come, and sleeps until the
    /// next one. Runs at launch, after sleep, when the clock changes and by the timer.
    func checkHiddenUntil() {
        let now = time.now().wall
        let returning = sidebarVisibility.hiddenUntil.filter { $0.value <= now }.map(\.key)
        for project in returning { sidebarVisibility.setHidden(project, false) }
        if returning.isEmpty {
            scheduleHiddenUntilTimer(now: now)
        } else {
            hiddenUntilChanged()
        }
    }

    func hiddenUntilChanged() {
        persistence.save(
            sidebarVisibility.hiddenUntil.map { SavedHiddenUntil(project: $0.key, until: $0.value) }
                .sorted { $0.project.description < $1.project.description })
        scheduleHiddenUntilTimer(now: time.now().wall)
    }

    private func scheduleHiddenUntilTimer(now: Date) {
        guard let next = sidebarVisibility.hiddenUntil.values.min() else {
            hideUntilTimer.cancel()
            return
        }
        hideUntilTimer.schedule(after: max(0, next.timeIntervalSince(now))) { [weak self] in
            self?.checkHiddenUntil()
        }
    }
}
