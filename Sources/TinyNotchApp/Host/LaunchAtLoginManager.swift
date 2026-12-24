import Foundation
import ServiceManagement

@MainActor
enum LaunchAtLoginManager {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// Toggles login item registration via SMAppService. Returns the resulting enabled state.
    @discardableResult
    static func toggle() -> Bool {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            fputs("TinyNotch warning: failed to update Launch at Login status: \(error)\n", stderr)
        }
        return service.status == .enabled
    }
}
