import Foundation

enum MemoryPressure: Int, Sendable {
    case normal = 1
    case warning = 2
    case critical = 4
}

struct BatteryInfo: Sendable, Equatable {
    var level: Double
    var isCharging: Bool
    var isPluggedIn: Bool
}

/// Migawka stanu systemu wyświetlana na Pulpicie.
struct SystemSnapshot: Sendable, Equatable {
    var cpuUsage: Double = 0
    var memoryUsed: UInt64 = 0
    var memoryTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    var memoryPressure: MemoryPressure = .normal
    var diskTotal: Int64 = 0
    var diskAvailable: Int64 = 0
    var uptime: TimeInterval = 0
    var battery: BatteryInfo?

    var memoryFraction: Double {
        memoryTotal == 0 ? 0 : Double(memoryUsed) / Double(memoryTotal)
    }

    var diskUsed: Int64 { max(0, diskTotal - diskAvailable) }

    var diskFraction: Double {
        diskTotal == 0 ? 0 : Double(diskUsed) / Double(diskTotal)
    }
}
