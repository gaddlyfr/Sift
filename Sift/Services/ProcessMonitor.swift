import AppKit
import Darwin
import Foundation

struct ProcessSample: Identifiable, Hashable, Sendable {
    var id: pid_t { pid }
    let pid: pid_t
    let name: String
    let path: String?
    let bundleID: String?
    let isApp: Bool
    /// Ułamek jednego rdzenia (1.0 = 100% jednego rdzenia), jak w Monitorze aktywności.
    var cpu: Double
    /// Pamięć „footprint” (jak kolumna „Pamięć” w Monitorze aktywności).
    let memory: UInt64
    /// Wybudzenia procesora na sekundę — przybliżenie wpływu na baterię.
    var wakeupsPerSecond: Double
    let threads: Int
}

/// Próbkuje procesy bieżącego użytkownika (`proc_pid_rusage`). Procesy systemowe innych
/// użytkowników nie są dostępne bez uprawnień administratora.
actor ProcessMonitor {
    private struct Previous { let cpuTime: UInt64; let wakeups: UInt64; let at: UInt64 }
    private var previous: [pid_t: Previous] = [:]
    private let timebase: Double = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return Double(info.numer) / Double(info.denom)
    }()

    /// Procesy, których nie wolno zamykać z poziomu Sift.
    static let protectedNames: Set<String> = ["loginwindow", "WindowServer", "launchd", "kernel_task", "Sift", "UserEventAgent", "cfprefsd", "distnoted", "coreaudiod", "trustd", "secd"]

    func sample() async -> [ProcessSample] {
        let apps = await MainActor.run {
            Dictionary(NSWorkspace.shared.runningApplications.map { ($0.processIdentifier, ($0.localizedName, $0.bundleIdentifier, $0.activationPolicy == .regular)) },
                       uniquingKeysWith: { first, _ in first })
        }
        let uid = getuid()
        let now = mach_absolute_time()
        var results: [ProcessSample] = []
        var seen = Set<pid_t>()

        for pid in Self.allPIDs() where pid > 0 {
            var bsd = proc_bsdinfo()
            let bsdSize = Int32(MemoryLayout<proc_bsdinfo>.stride)
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsd, bsdSize) == bsdSize, bsd.pbi_uid == uid else { continue }

            var usage = rusage_info_v4()
            let ok = withUnsafeMutablePointer(to: &usage) { pointer in
                pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) == 0
                }
            }
            guard ok else { continue }

            var task = proc_taskinfo()
            let taskSize = Int32(MemoryLayout<proc_taskinfo>.stride)
            let threads = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &task, taskSize) == taskSize ? Int(task.pti_threadnum) : 0

            let cpuTime = usage.ri_user_time + usage.ri_system_time
            let wakeups = usage.ri_pkg_idle_wkups + usage.ri_interrupt_wkups
            var cpu = 0.0
            var wakeupRate = 0.0
            if let last = previous[pid], now > last.at {
                let elapsedNs = Double(now - last.at) * timebase
                cpu = Double(cpuTime &- last.cpuTime) * timebase / elapsedNs
                wakeupRate = Double(wakeups &- last.wakeups) / (elapsedNs / 1e9)
            }
            previous[pid] = Previous(cpuTime: cpuTime, wakeups: wakeups, at: now)
            seen.insert(pid)

            let path = Self.path(of: pid)
            let app = apps[pid]
            let name = app?.0 ?? Self.name(of: pid, bsd: bsd, path: path)
            results.append(ProcessSample(
                pid: pid, name: name, path: path, bundleID: app?.1, isApp: app?.2 ?? false,
                cpu: max(0, cpu), memory: usage.ri_phys_footprint, wakeupsPerSecond: max(0, wakeupRate), threads: threads
            ))
        }
        previous = previous.filter { seen.contains($0.key) }
        return results
    }

    static func allPIDs() -> [pid_t] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(count) + 64)
        let filled = pids.withUnsafeMutableBufferPointer { buffer in
            proc_listallpids(buffer.baseAddress, Int32(buffer.count * MemoryLayout<pid_t>.stride))
        }
        return Array(pids.prefix(Int(max(filled, 0))))
    }

    static func path(of pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return String(cString: buffer)
    }

    static func name(of pid: pid_t, bsd: proc_bsdinfo, path: String?) -> String {
        if let path {
            // Dla procesów w pakiecie .app pokazujemy nazwę aplikacji, np. „Google Chrome Helper”.
            return (path as NSString).lastPathComponent
        }
        var comm = bsd.pbi_comm
        return withUnsafeBytes(of: &comm) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
    }

    /// Czy proces można zakończyć z poziomu Sift.
    static func canTerminate(_ process: ProcessSample) -> Bool {
        process.pid != getpid() && process.pid > 1 && !protectedNames.contains(process.name)
    }

    /// Zamyka proces: aplikacje — grzecznie przez NSRunningApplication, inne — sygnałem SIGTERM; `force` → SIGKILL.
    @MainActor
    static func terminate(_ process: ProcessSample, force: Bool) -> Bool {
        guard canTerminate(process) else { return false }
        if let app = NSRunningApplication(processIdentifier: process.pid) {
            return force ? app.forceTerminate() : app.terminate()
        }
        return kill(process.pid, force ? SIGKILL : SIGTERM) == 0
    }
}
