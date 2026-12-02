import Foundation
import UserNotifications
import AppKit
import AVFoundation
import os

// View with: log stream --predicate 'subsystem == "<bundle id>" AND category == "notifications"'
private nonisolated let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "ntfyme", category: "notifications")

@MainActor
final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationService()

    private override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func requestAuthorizationIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let status = ["notDetermined", "denied", "authorized", "provisional", "ephemeral"]
        let style = ["none", "banners", "alerts"]
        let s = settings.authorizationStatus.rawValue, a = settings.alertStyle.rawValue
        log.notice("Notification permission: \(s < status.count ? status[s] : "\(s)", privacy: .public), alert style: \(a < style.count ? style[a] : "\(a)", privacy: .public)")
        guard settings.authorizationStatus == .notDetermined else { return }
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            log.notice("Notification permission request answered: granted=\(granted, privacy: .public)")
        } catch {
            log.error("Notification permission request failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func deliver(_ msg: NtfyMessage) {
        let content = UNMutableNotificationContent()
        content.title = Emoji.decorate(msg.displayTitle, tags: msg.tags)
        if !msg.displayBody.isEmpty {
            content.body = msg.displayBody
        }

        let store = Store.shared
        if store.soundEnabled {
            let isHighPriority = msg.priorityLevel.rawValue >= NtfyMessage.PriorityLevel.high.rawValue
            let chosen: String = (isHighPriority && store.highPrioritySoundEnabled)
                ? store.highPrioritySoundName
                : store.soundName
            if chosen == "default" {
                content.sound = .default
            } else {
                content.sound = nil
                Self.playSystemSound(named: chosen)
            }
        } else {
            content.sound = nil
        }

        if let click = msg.click {
            content.userInfo = ["click": click]
        }
        let request = UNNotificationRequest(
            identifier: msg.id,
            content: content,
            trigger: nil
        )
        let id = msg.id
        UNUserNotificationCenter.current().add(request) { error in
            // Message content stays out of the log; the id is enough to correlate.
            if let error {
                log.error("Posting notification \(id, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func previewSound(named name: String) {
        if name == "default" {
            Self.playSystemSound(named: "Funk")
        } else {
            Self.playSystemSound(named: name)
        }
    }

    // Keep one player alive across calls so the sound is actually heard
    // (an AVAudioPlayer that goes out of scope is stopped before its
    // buffer flushes). NSSound.play() would be simpler, but on the
    // sandbox it triggers AudioAnalytics' mach-lookup precondition and
    // crashes the process; AVAudioPlayer reading the .aiff file
    // directly avoids that path.
    private static var previewPlayer: AVAudioPlayer?

    private static func playSystemSound(named name: String) {
        let url = URL(fileURLWithPath: "/System/Library/Sounds/\(name).aiff")
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            previewPlayer = player
            player.prepareToPlay()
            player.play()
        } catch {
            // ignore — sound is non-essential
        }
    }

    // Show banners even while app is foreground.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        if let click = userInfo["click"] as? String, let url = URL(string: click), url.isSafeToOpen {
            Task { @MainActor in NSWorkspace.shared.open(url) }
        }
        completionHandler()
    }
}
