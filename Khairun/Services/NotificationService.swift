import Foundation
import UserNotifications

/// Pengelola notifikasi lokal macOS saat project mengalami crash.
final class NotificationService {
    static let shared = NotificationService()

    private var didRequestAuthorization = false

    private init() {}

    private var canUseUserNotifications: Bool {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return false
        }
        return Bundle.main.bundleURL.pathExtension == "app"
    }

    func requestAuthorizationIfNeeded() {
        guard canUseUserNotifications, !didRequestAuthorization else { return }
        didRequestAuthorization = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func notifyCrash(projectName: String, exitCode: Int32) {
        guard canUseUserNotifications else { return }
        let content = UNMutableNotificationContent()
        content.title = "Project Crashed: \(projectName)"
        content.body = "Process exited unexpectedly with code \(exitCode)."
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "khairun.crash.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }
}
