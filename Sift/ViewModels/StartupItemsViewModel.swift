import Foundation
import Observation

@Observable
@MainActor
final class StartupItemsViewModel {
    private(set) var items: [LaunchItem] = []
    private(set) var isLoading = false
    private(set) var busyItemIDs: Set<LaunchItem.ID> = []
    var errorMessage: String?
    var launchAtLogin = LoginItemsService.isMainAppLoginItemEnabled

    private let service: LoginItemsManaging

    init(service: LoginItemsManaging = LoginItemsService()) {
        self.service = service
    }

    func items(in scope: LaunchItem.Scope) -> [LaunchItem] {
        items.filter { $0.scope == scope }
    }

    func load() async {
        isLoading = true
        items = await service.launchItems()
        launchAtLogin = LoginItemsService.isMainAppLoginItemEnabled
        isLoading = false
    }

    func setEnabled(_ enabled: Bool, for item: LaunchItem) async {
        guard item.isEditable else { return }
        busyItemIDs.insert(item.id)
        defer { busyItemIDs.remove(item.id) }
        do {
            try await service.setEnabled(enabled, for: item)
        } catch {
            errorMessage = error.localizedDescription
        }
        await load()
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LoginItemsService.setMainAppLoginItem(enabled: enabled)
        } catch {
            errorMessage = error.localizedDescription
        }
        launchAtLogin = LoginItemsService.isMainAppLoginItemEnabled
    }
}
