import AppKit
import BullpenCore
import Foundation
import UserNotifications

/// Banners for finished work, questions and standups. Only inside a bundled app: the notification center
/// needs a bundle identifier, and `swift run` has none.
final class Notifier: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    private var onOpen: (@MainActor (Destination) -> Void)?

    @MainActor
    static func make(onOpen: @escaping @MainActor (Destination) -> Void) -> Notifier? {
        guard Bundle.main.bundleIdentifier != nil, Bundle.main.bundleURL.pathExtension == "app" else { return nil }
        let n = Notifier()
        n.onOpen = onOpen
        let center = UNUserNotificationCenter.current()
        center.delegate = n
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        return n
    }

    func post(title: String, body: String, dest: Destination) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        if let d = try? JSONEncoder().encode(dest) { c.userInfo = ["dest": d.base64EncodedString()] }
        c.threadIdentifier = dest.readKey
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        let raw = response.notification.request.content.userInfo["dest"] as? String
        let dest = raw.flatMap { Data(base64Encoded: $0) }.flatMap { try? JSONDecoder().decode(Destination.self, from: $0) }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                NSApp.activate(ignoringOtherApps: true)
                if let dest { self.onOpen?(dest) }
            }
            done()
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        // The window is in front: keep it in Notification Center rather than covering what you're reading.
        done([.list])
    }
}

enum Actions {
    /// What an action did, for the toast. Errors stay up longer, since they tell you what to do next.
    struct Outcome {
        var text: String
        var error = false
    }

    /// Brings the session's terminal or editor forward when it's open there; otherwise opens a new
    /// Terminal window that resumes it. Returns what happened, for the toast.
    @MainActor
    static func openInTerminal(_ t: AgentThread) -> Outcome {
        if t.live, t.host == .terminal || t.host == .editor, let pid = t.pid {
            for p in Processes.snapshot().ancestors(of: pid) {
                if let app = NSRunningApplication(processIdentifier: p.pid), app.activationPolicy == .regular {
                    app.activate()
                    return Outcome(text: "Switched to \(app.localizedName ?? "its window")")
                }
            }
        }
        let cwd = t.cwd.isEmpty ? t.projectPath : t.cwd
        let script = "#!/bin/zsh -l\ncd \(shellQuote(cwd)) && exec \(t.resumeCommand)\n"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("bullpen-\(t.provider.rawValue)-\(t.sessionId.prefix(8)).command")
        do {
            try script.write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path(percentEncoded: false))
            NSWorkspace.shared.open(url)
            return Outcome(text: "Opening in Terminal")
        } catch {
            copy("cd \(shellQuote(cwd)) && \(t.resumeCommand)")
            return Outcome(text: "Couldn't open Terminal. The resume command is on the clipboard.", error: true)
        }
    }

    static func reveal(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    static func openInEditor(_ path: String) {
        let url = URL(fileURLWithPath: path)
        let ids = ["com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92", "dev.zed.Zed", "com.microsoft.VSCodeInsiders"]
        for id in ids {
            if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
                return
            }
        }
        NSWorkspace.shared.open(url)
    }

    static var editorName: String {
        let ids = [("com.microsoft.VSCode", "VS Code"), ("com.todesktop.230313mzl4w4u92", "Cursor"), ("dev.zed.Zed", "Zed")]
        for (id, name) in ids where NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) != nil { return name }
        return "Editor"
    }

    static func copy(_ s: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
    }

    static func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

/// What "Show changes" opens: the diff of the files a review post touched.
struct ChangesSheet: Identifiable, Hashable {
    var id: String
    var title: String
    var project: String
    var text: String
    var note: String?
}

enum Changes {
    static func load(for post: ReviewPost) async -> ChangesSheet {
        await Task.detached(priority: .userInitiated) { compute(post) }.value
    }

    static func compute(_ post: ReviewPost) -> ChangesSheet {
        var sheet = ChangesSheet(id: post.id, title: post.headline, project: post.project, text: "")
        let root = post.projectPath
        guard Project.gitRoot(root) != nil || FileManager.default.fileExists(atPath: root + "/.git") else {
            sheet.note = "\(post.project) isn't a git repository, so there's no diff to show. Files it touched:\n" +
                post.files.map { "  " + $0 }.joined(separator: "\n")
            return sheet
        }
        let rel = post.files.map { f -> String in
            f.hasPrefix(root + "/") ? String(f.dropFirst(root.count + 1)) : f
        }
        guard !rel.isEmpty else {
            sheet.note = "This post didn't record any file changes."
            return sheet
        }
        var out = run(["diff", "--no-color", "HEAD", "--"] + rel, cwd: root)
        let untracked = run(["ls-files", "--others", "--exclude-standard", "--"] + rel, cwd: root)
            .split(separator: "\n").map(String.init)
        for f in untracked.prefix(10) {
            let body = (try? String(contentsOfFile: root + "/" + f, encoding: .utf8)) ?? ""
            let lines = body.split(separator: "\n", omittingEmptySubsequences: false).prefix(400)
            out += "\ndiff --git a/\(f) b/\(f)\nnew file\n--- /dev/null\n+++ b/\(f)\n" + lines.map { "+" + $0 }.joined(separator: "\n") + "\n"
        }
        if out.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // Already committed: show the commits since the work started instead.
            let since = ISO8601DateFormatter().string(from: post.started.addingTimeInterval(-60))
            out = run(["log", "--no-color", "-p", "--since=\(since)", "--format=commit %h  %s", "--"] + rel, cwd: root)
            if out.isEmpty {
                sheet.note = "No uncommitted changes and no commits to these files since the work started. They may have been reverted."
            } else {
                sheet.note = "These changes are already committed."
            }
        }
        let lines = out.split(separator: "\n", omittingEmptySubsequences: false)
        sheet.text = lines.prefix(4000).joined(separator: "\n") + (lines.count > 4000 ? "\n… \(lines.count - 4000) more lines" : "")
        return sheet
    }

    static func run(_ args: [String], cwd: String) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        p.arguments = args
        p.currentDirectoryURL = URL(fileURLWithPath: cwd)
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: data.prefix(4_000_000), as: UTF8.self)
    }
}
