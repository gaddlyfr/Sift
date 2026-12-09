import Foundation
import Observation

@Observable
@MainActor
final class MaintenanceViewModel {
    enum TaskState: Equatable {
        case idle
        case running
        case succeeded(Date)
        case failed(String)
    }

    private(set) var states: [MaintenanceTask: TaskState] = [:]
    private let service: MaintenanceRunning

    init(service: MaintenanceRunning = MaintenanceService()) {
        self.service = service
    }

    func state(of task: MaintenanceTask) -> TaskState {
        states[task] ?? .idle
    }

    var isAnyRunning: Bool { states.values.contains(.running) }

    func run(_ task: MaintenanceTask) async {
        guard !isAnyRunning else { return }
        states[task] = .running
        do {
            try await service.run(task)
            states[task] = .succeeded(Date())
        } catch MaintenanceService.MaintenanceError.cancelled {
            states[task] = .idle
        } catch {
            states[task] = .failed(error.localizedDescription)
        }
    }
}
