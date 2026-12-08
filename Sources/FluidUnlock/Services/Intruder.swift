import Foundation
import AppKit
import UserNotifications

struct IntruderRecord: Identifiable {
    var id: String { photo?.path ?? audio?.path ?? date.description }
    var date: Date
    var photo: URL?
    var audio: URL?
}

/// Mugshots, audio clips and remote alerts.
final class IntruderService: ObservableObject {
    static let shared = IntruderService()
    let folder = Paths.sub("Intruders")
    @Published var records: [IntruderRecord] = []

    init() { reload() }

    func reload() {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? []
        var map: [String: IntruderRecord] = [:]
        for f in files {
            let stem = f.deletingPathExtension().lastPathComponent
            let date = (try? f.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
            var r = map[stem] ?? IntruderRecord(date: date)
            if f.pathExtension == "jpg" { r.photo = f } else if f.pathExtension == "caf" { r.audio = f }
            map[stem] = r
        }
        records = map.values.sorted { $0.date > $1.date }
    }

    func clear() {
        for r in records { [r.photo, r.audio].compactMap { $0 }.forEach { try? FileManager.default.removeItem(at: $0) } }
        reload()
    }

    /// Captures (photo and/or audio) since the Mac was last locked, reported after the next unlock.
    private var sinceLock: [(date: Date, reason: String, photo: URL?)] = []

    func noteLocked() { sinceLock = [] }

    /// After an unlock: if anyone was caught while locked, post a notification (with the mugshot).
    func reportAfterUnlock() {
        let caught = sinceLock
        sinceLock = []
        guard !caught.isEmpty else { return }
        // Give a just-taken photo a moment to finish writing.
        after(1.5) { IntruderNotifier.post(caught.map { ($0.date, $0.reason, self.photoFor($0.date) ?? $0.photo) }) }
    }

    private func photoFor(_ d: Date) -> URL? {
        let u = folder.appendingPathComponent("intruder-\(Int(d.timeIntervalSince1970)).jpg")
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    func capture(reason: String) {
        if UnlockEngine.shared.isLocked { sinceLock.append((Date(), reason, nil)) }
        let s = SettingsStore.shared.s
        let stem = "intruder-\(Int(Date().timeIntervalSince1970))"
        let caption = "🚨 FluidUnlock: \(reason) on \(Host.current().localizedName ?? "your Mac") at \(Date().formatted(date: .abbreviated, time: .standard))"
        if s.intruderPhoto, CameraService.authorized {
            CameraService.shared.snapshotJPEG { data in
                guard let data else { return }
                let url = self.folder.appendingPathComponent("\(stem).jpg")
                try? data.write(to: url)
                self.reload()
                self.send(file: url, caption: caption, method: "sendPhoto", field: "photo")
                self.email(caption: caption, attachment: url)
            }
        } else {
            sendText(caption)
        }
        if s.intruderAudio, AudioInputService.authorized {
            let url = folder.appendingPathComponent("\(stem).caf")
            AudioInputService.shared.record(seconds: s.intruderAudioSeconds, to: url) { _ in
                self.reload()
                self.send(file: url, caption: "🎙️ Audio from the scene", method: "sendDocument", field: "document")
            }
        }
    }

    func sendText(_ text: String) {
        let s = SettingsStore.shared.s
        guard s.telegramEnabled, let token = Keychain.telegramToken, !token.isEmpty, !s.telegramChatID.isEmpty,
              let url = URL(string: "https://api.telegram.org/bot\(token)/sendMessage") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["chat_id": s.telegramChatID, "text": text])
        URLSession.shared.dataTask(with: req).resume()
    }

    private func send(file: URL, caption: String, method: String, field: String) {
        let s = SettingsStore.shared.s
        guard s.telegramEnabled, let token = Keychain.telegramToken, !token.isEmpty, !s.telegramChatID.isEmpty,
              let url = URL(string: "https://api.telegram.org/bot\(token)/\(method)"),
              let data = try? Data(contentsOf: file) else { return }
        let boundary = "FU\(UUID().uuidString)"
        var body = Data()
        func part(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".data(using: .utf8)!)
        }
        part("chat_id", s.telegramChatID)
        part("caption", caption)
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(field)\"; filename=\"\(file.lastPathComponent)\"\r\nContent-Type: application/octet-stream\r\n\r\n".data(using: .utf8)!)
        body.append(data)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        URLSession.shared.dataTask(with: req) { _, resp, err in
            if let err { Log.info("Telegram send failed: \(err)") }
        }.resume()
    }

    /// Sends via Mail.app (must be configured; asks for Automation permission once).
    private func email(caption: String, attachment: URL) {
        let s = SettingsStore.shared.s
        guard s.emailEnabled, !s.emailTo.isEmpty else { return }
        let esc = { (x: String) in x.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
        let src = """
        tell application "Mail"
            set m to make new outgoing message with properties {subject:"\(esc(caption))", content:"\(esc(caption))", visible:false}
            tell m
                make new to recipient at end of to recipients with properties {address:"\(esc(s.emailTo))"}
                make new attachment with properties {file name:(POSIX file "\(esc(attachment.path))")} at after the last paragraph
            end tell
            send m
        end tell
        """
        DispatchQueue.main.async {
            var err: NSDictionary?
            NSAppleScript(source: src)?.executeAndReturnError(&err)
            if let err { Log.info("Mail send failed: \(err)") }
        }
    }
}

/// macOS notifications for intruder captures. Clicking one opens Settings → Intruders.
final class IntruderNotifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = IntruderNotifier()
    static let openIntruders = Notification.Name("FluidUnlock.openIntruders")

    /// Call at launch: sets the delegate and asks for permission once.
    func setUp() {
        let c = UNUserNotificationCenter.current()
        c.delegate = self
        c.requestAuthorization(options: [.alert, .sound]) { ok, err in
            Log.info("Notifications allowed=\(ok)\(err.map { " error=\($0)" } ?? "")")
        }
    }

    static func post(_ caught: [(Date, String, URL?)]) {
        let content = UNMutableNotificationContent()
        let n = caught.count
        content.title = n == 1 ? "🚨 Intruder recorded while you were away" : "🚨 \(n) intruders recorded while you were away"
        let last = caught.last!
        content.body = "\(last.1.prefix(1).uppercased() + last.1.dropFirst()) at \(last.0.formatted(date: .omitted, time: .shortened)). Click to see the photos."
        content.sound = .default
        // Attachments are moved into the notification store, so attach a copy of the mugshot.
        if let photo = caught.compactMap(\.2).last {
            let copy = FileManager.default.temporaryDirectory.appendingPathComponent("fu-\(UUID().uuidString).jpg")
            if (try? FileManager.default.copyItem(at: photo, to: copy)) != nil,
               let a = try? UNNotificationAttachment(identifier: "photo", url: copy) {
                content.attachments = [a]
            }
        }
        let req = UNNotificationRequest(identifier: "intruder-\(UUID().uuidString)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req) { err in
            Log.info("Intruder notification posted (\(n))\(err.map { " error=\($0)" } ?? "")")
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        DispatchQueue.main.async {
            (NSApp.delegate as? AppDelegate)?.openSettings()
            // Let a freshly created Settings window subscribe first.
            after(0.3) { NotificationCenter.default.post(name: Self.openIntruders, object: nil) }
        }
        completionHandler()
    }
}
