import AppKit
import FlockCore
import Foundation

/// Sessions running in a terminal or editor: where they are, typing into them, and taking them over.
extension AppModel {
    /// Finds the terminal for each live outside session, off the main thread, once per process.
    func locateTerminals() {
        guard !demo else { return }
        var live: Set<String> = []
        for t in threads where t.live && (t.host == .terminal || t.host == .editor) {
            guard let pid = t.pid else { continue }
            live.insert(t.id)
            if terminals[t.id]?.pid == pid || locating.contains(t.id) { continue }
            locating.insert(t.id)
            let id = t.id
            Task.detached(priority: .utility) {
                let target = TerminalInput.locate(pid: pid)
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.locating.remove(id)
                    self.terminals[id] = TerminalSlot(pid: pid, target: target)
                    self.changed()
                }
            }
        }
        for id in terminals.keys where !live.contains(id) { terminals[id] = nil }
    }

    /// Brings the session's own tab forward when Flock knows it, otherwise opens a new terminal on it.
    func openTerminal(_ t: AgentThread) -> Outcome {
        guard let target = terminals[t.id]?.target else { return Actions.openInTerminal(t) }
        Task.detached(priority: .userInitiated) {
            if TerminalInput.focus(target) { return }
            await MainActor.run {
                if let pid = target.hostPid, let app = NSRunningApplication(processIdentifier: pid) {
                    app.activate()
                } else if let id = target.app.bundleIdentifier,
                          let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first {
                    app.activate()
                }
            }
        }
        return .done()
    }

    /// Ends the copy running in a terminal Flock can't type into, so the conversation can continue here.
    /// The session itself is saved by the CLI; the next message resumes it headlessly.
    func takeOver(_ id: String) async -> Outcome {
        guard !demo else { return .fail("The demo can't take over sessions.") }
        guard let t = thread(id) else { return .fail("That conversation isn't here anymore.") }
        guard t.live, let pid = t.pid else { return .done("It's free. Send your message.") }
        if active[id] != nil { return .fail("Flock is already running this one.") }
        guard kill(pid, SIGTERM) == 0 else { return .fail("Flock couldn't stop it. Quit it in its terminal.") }
        for _ in 0 ..< 30 {
            try? await Task.sleep(for: .milliseconds(200))
            if kill(pid, 0) != 0 { break }
        }
        if kill(pid, 0) == 0 {
            return .fail("It didn't stop. Quit it in its terminal, then send your message here.")
        }
        terminals[id] = nil
        if let i = threads.firstIndex(where: { $0.id == id }) {
            threads[i].live = false
            threads[i].host = .none
            if threads[i].state == .working { threads[i].state = .idle }
        }
        changed()
        poll()
        return .done("Took over \(name(t)). It continues here.")
    }
}
