import XCTest
@testable import FlockCore

final class TerminalInputTests: XCTestCase {
    func testPayloadTypesSingleLinesAsIs() {
        XCTAssertEqual(TerminalInput.payload("hello world", bracketed: true), "hello world")
        XCTAssertEqual(TerminalInput.payload("  indented", bracketed: true), "  indented")
        XCTAssertEqual(TerminalInput.payload("", bracketed: true), "")
        XCTAssertEqual(TerminalInput.payload(" \n\t\n", bracketed: true), "")
    }

    func testPayloadBracketsMultiLineText() {
        XCTAssertEqual(TerminalInput.payload("one\ntwo\r\nthree", bracketed: true), "\u{1B}[200~one\rtwo\rthree\u{1B}[201~")
        XCTAssertEqual(TerminalInput.payload("a\tb", bracketed: true), "\u{1B}[200~a\tb\u{1B}[201~", "a tab could trigger completion")
        XCTAssertEqual(TerminalInput.payload("one\ntwo", bracketed: false), "one\ntwo", "tmux and WezTerm frame pastes themselves")
    }

    func testPayloadTrimsBlankLinesAndDropsControls() {
        XCTAssertEqual(TerminalInput.payload("fix it\n\n", bracketed: true), "fix it")
        XCTAssertEqual(TerminalInput.payload("\n  \nfix it  \n", bracketed: true), "fix it")
        XCTAssertEqual(TerminalInput.payload("go\u{7}\u{8}", bracketed: true), "go")
        // An embedded paste-end can't break out of the paste and run the rest as keystrokes.
        XCTAssertEqual(TerminalInput.payload("a\n\u{1B}[201~rm -rf ~\n", bracketed: true), "\u{1B}[200~a\r[201~rm -rf ~\u{1B}[201~")
    }

    func testOsascriptPassesTextAndTtyAsArguments() {
        let evil = "\"; do shell script \"rm -rf ~\" --\""
        for app in [TerminalApp.terminal, .iterm] {
            let target = TerminalTarget(app: app, tty: "/dev/ttys042", canType: true)
            let argv = TerminalInput.osascriptArguments(for: target, action: "send", text: evil)
            XCTAssertEqual(argv.suffix(2), ["/dev/ttys042", evil], "\(app)")
            let script = stride(from: 0, to: argv.count - 2, by: 2).map { i -> String in
                XCTAssertEqual(argv[i], "-e")
                return argv[i + 1]
            }
            XCTAssertTrue(script.contains("on run argv"))
            XCTAssertFalse(script.contains { $0.contains("rm -rf") || $0.contains("ttys042") }, "\(app) script embeds user data")

            let focus = TerminalInput.osascriptArguments(for: target, action: "focus")
            XCTAssertEqual(focus.last, "/dev/ttys042")
            XCTAssertEqual(focus.count % 2, 1, "focus passes only the tty")
        }
        let multi = TerminalInput.osascriptArguments(for: TerminalTarget(app: .iterm, tty: "/dev/ttys1"), action: "send", text: "a\nb")
        XCTAssertEqual(multi.last, "\u{1B}[200~a\rb\u{1B}[201~")
        XCTAssertEqual(TerminalInput.osascriptArguments(for: TerminalTarget(app: .ghostty, tty: "/dev/ttys1"), action: "send", text: "x"), [])
        XCTAssertEqual(TerminalInput.osascriptArguments(for: TerminalTarget(app: .terminal), action: "send", text: "x"), [])
    }

    func testLocateToleratesItsOwnProcessAndMissingOnes() {
        if let t = TerminalInput.locate(pid: getpid()), let tty = t.tty {
            XCTAssertTrue(tty.hasPrefix("/dev/"))
        }
        XCTAssertNil(TerminalInput.locate(pid: Int32.max))
    }

    func testSendRefusesWhatItCantType() {
        let ghostty = TerminalTarget(app: .ghostty, tty: "/dev/ttys1", reason: "Ghostty doesn't let other apps type into it.")
        XCTAssertEqual(TerminalInput.send("hi", to: ghostty).failure, .unsupported("Ghostty doesn't let other apps type into it."))
        XCTAssertEqual(TerminalInput.send("hi", to: TerminalTarget(app: .terminal, canType: true)).failure, .notFound)
        // A pid whose tty doesn't match the target means the session moved on.
        let stale = TerminalTarget(app: .terminal, tty: "/dev/ttys999", canType: true, pid: Int32.max)
        XCTAssertEqual(TerminalInput.send("hi", to: stale).failure, .notFound)
        XCTAssertEqual(TerminalInputError.unsupported("Warp").errorDescription, "Warp doesn't let other apps type into it.")
    }

    func testTmuxSocketFromServerArguments() {
        let tmp = "/private/tmp/tmux-501"
        XCTAssertEqual(TerminalInput.tmuxSocket(args: ["tmux"], env: [:], uid: 501), "\(tmp)/default")
        XCTAssertEqual(TerminalInput.tmuxSocket(args: ["tmux", "-L", "work", "new"], env: [:], uid: 501), "\(tmp)/work")
        XCTAssertEqual(TerminalInput.tmuxSocket(args: ["tmux", "-2Lwork"], env: [:], uid: 501), "\(tmp)/work")
        XCTAssertEqual(TerminalInput.tmuxSocket(args: ["tmux", "-f", "/dev/null", "-L", "w", "-S", "/x/sock"], env: [:], uid: 501), "/x/sock")
        XCTAssertEqual(TerminalInput.tmuxSocket(args: ["tmux", "new", "-L", "notTmux"], env: [:], uid: 501), "\(tmp)/default")
        XCTAssertEqual(TerminalInput.tmuxSocket(args: ["tmux", "-L", "w"], env: ["TMUX_TMPDIR": "/nonexistent-flock"], uid: 7), "/nonexistent-flock/tmux-7/w")
    }

    func testTmuxSocketFromPaneEnvironment() {
        XCTAssertEqual(TerminalInput.tmuxSocket(fromEnv: "/private/tmp/tmux-501/default,4242,0", server: 4242), "/private/tmp/tmux-501/default")
        XCTAssertEqual(TerminalInput.tmuxSocket(fromEnv: "/odd,dir/sock,4242,3", server: 4242), "/odd,dir/sock")
        XCTAssertNil(TerminalInput.tmuxSocket(fromEnv: "/private/tmp/tmux-501/default,4242,0", server: 99), "another server's socket")
        XCTAssertNil(TerminalInput.tmuxSocket(fromEnv: "garbage", server: 4242))
    }

    /// End to end against a private tmux server on a non-default socket: locate a pane's process, type
    /// into it, and read what arrived.
    func testTypesIntoAPrivateTmuxPane() throws {
        guard let tmux = TerminalInput.which("tmux") else { throw XCTSkip("tmux isn't installed") }
        let id = UUID().uuidString.prefix(8).lowercased()
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = caches.appendingPathComponent("flock-tests-\(id)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = "flocktest-\(id)"
        let file = dir.appendingPathComponent("typed.txt").path
        let env = ["TMUX_TMPDIR": dir.path]
        defer {
            _ = TerminalInput.run(tmux, ["-L", name, "kill-server"], env: env)
            try? FileManager.default.removeItem(at: dir)
        }

        // Two panes, so typing has to pick the right one. macOS hides cat's environment ($TMUX), so this
        // also covers finding the socket from the server's -L argument and TMUX_TMPDIR.
        let other = file + ".other"
        let start = TerminalInput.run(tmux, ["-f", "/dev/null", "-L", name, "new-session", "-d", "-s", "t", "cat > '\(file)'"], env: env)
        XCTAssertEqual(start?.status, 0, start?.err ?? "tmux didn't start")
        let second = TerminalInput.run(tmux, ["-L", name, "new-window", "-d", "-t", "t", "cat > '\(other)'"], env: env)
        XCTAssertEqual(second?.status, 0, second?.err ?? "no second window")
        let panes = TerminalInput.run(tmux, ["-L", name, "list-panes", "-a", "-F", "#{window_index} #{pane_pid}"], env: env)
        let pids = (panes?.out ?? "").split(separator: "\n").sorted().compactMap { Int32($0.split(separator: " ").last ?? "") }
        XCTAssertEqual(pids.count, 2)

        for (pid, path) in zip(pids, [file, other]) {
            let target = try XCTUnwrap(TerminalInput.locate(pid: pid))
            XCTAssertEqual(target.app, .tmux)
            XCTAssertTrue(target.canType, target.reason ?? "")
            XCTAssertEqual(target.socket?.hasSuffix("/tmux-\(getuid())/\(name)"), true, target.socket ?? "no socket")
            XCTAssertEqual(target.pane?.hasPrefix("%"), true)
            XCTAssertEqual(target.tty?.hasPrefix("/dev/tty"), true)

            for text in ["hello world", "line one\nline two\n"] {
                if case .failure(let e) = TerminalInput.send(text, to: target) { XCTFail("\(text): \(e)") }
            }
            let expected = "hello world\nline one\nline two\n"
            var got = ""
            let deadline = Date().addingTimeInterval(5)
            while Date() < deadline {
                got = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
                if got == expected { break }
                Thread.sleep(forTimeInterval: 0.1)
            }
            XCTAssertEqual(got, expected)
            XCTAssertTrue(TerminalInput.focus(target))
        }
    }
}

private extension Result {
    var failure: Failure? {
        if case .failure(let e) = self { return e }
        return nil
    }
}
