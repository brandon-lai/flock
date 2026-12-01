import AppKit
import BullpenCore
import SwiftUI

/// `Bullpen --snapshot <dir> [--live]`: renders every screen and sheet to PNG, light and dark, from the demo data
/// (or, with `--live`, from this Mac's real sessions into a throwaway store, for private checks only).
@MainActor
enum Snapshot {
    static let window = CGSize(width: 1440, height: 900)

    static func run(dir: String, live: Bool) {
        NSApplication.shared.setActivationPolicy(.accessory)
        Typeface.register()
        let out = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        let model: AppModel
        if live {
            let store = NSTemporaryDirectory() + "bullpen-live-\(UUID().uuidString.prefix(6))"
            model = AppModel(storeDirectory: store)
            model.refreshInstalled()
            model.poll()
            let end = Date().addingTimeInterval(20)
            while !model.loaded, Date() < end { spin(0.1) }
            spin(0.5)
            print("live: \(model.threads.count) threads, \(model.data.posts.count) posts, \(model.data.standups.count) standups")
        } else {
            model = AppModel(demo: true)
        }

        func id(_ suffix: String) -> String { model.threads.first { $0.id.hasSuffix(suffix) }?.id ?? model.threads.first?.id ?? "" }
        func post(_ suffix: String) -> String? { model.data.posts.first { $0.threadId.hasSuffix(suffix) }?.id }

        // A scene that changes the data sets this to put it back before the next scene.
        var undo: (() -> Void)?
        var scenes: [(String, () -> Void)] = [
            ("review", { model.selection = .review; model.threadPost = nil }),
            ("review-thread", { model.selection = .review; model.threadPost = post("1ed9-kc") ?? model.data.posts.last?.id }),
            ("standup", { model.selection = .standup }),
            ("activity", { model.selection = .activity }),
        ]
        if live {
            for (i, t) in model.threads.prefix(4).enumerated() { scenes.append(("dm-live-\(i)", { model.selection = .dm(t.id) })) }
            if let p = model.projects.first { scenes.append(("project-live", { model.selection = .project(p.path) })) }
        } else {
            scenes += [
                ("dm-finished", { model.selection = .dm(id("ratelimit")) }),
                ("dm-working", { model.selection = .dm(id("flaky")) }),
                ("dm-working-draft", {
                    let t = id("flaky")
                    model.selection = .dm(t)
                    model.data.drafts[t] = "When the suite is green, also run it with -race."
                    undo = { model.data.drafts[t] = nil }
                }),
                ("dm-terminal", { model.selection = .dm(id("-tf")) }),
                ("dm-needs-you", { model.selection = .dm(id("rsc")) }),
                ("dm-failed", { model.selection = .dm(id("links")) }),
                ("project", { model.selection = .project(Demo.root + "/storefront") }),
                ("review-approved", {
                    model.selection = .review
                    model.threadPost = nil
                    // Just approved: it stays where it was, dimmed, until you leave #review.
                    if let p = post("ratelimit"), model.data.posts.first(where: { $0.id == p })?.status == .open {
                        model.approve(p)
                        undo = { model.approve(p); model.closedThisVisit = [] }
                    }
                }),
            ]
        }

        var count = 0
        for dark in [false, true] {
            let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let win = NSWindow(contentRect: NSRect(x: -6000, y: -6000, width: window.width, height: window.height),
                               styleMask: [.borderless], backing: .buffered, defer: false)
            win.appearance = appearance
            let host = NSHostingView(rootView: RootView(model: model))
            host.frame = NSRect(origin: .zero, size: window)
            win.contentView = host
            win.orderFrontRegardless()
            for (name, setup) in scenes {
                undo?()
                undo = nil
                setup()
                spin(0.6)
                write(host, to: out.appendingPathComponent("\(name)\(dark ? "-dark" : "").png"))
                count += 1
            }
            undo?()
            undo = nil
            win.orderOut(nil)

            let sheets: [(String, AnyView, CGSize)] = [
                ("sheet-new", AnyView(NewMessageSheet(model: model)), CGSize(width: 560, height: 520)),
                ("sheet-switcher", AnyView(QuickSwitcher(model: model)), CGSize(width: 560, height: 442)),
                ("sheet-profile", AnyView(AgentProfile(model: model, id: id(live ? "" : "ratelimit"))), CGSize(width: 520, height: 560)),
                ("sheet-changes", AnyView(ChangesView(sheet: sampleChanges, model: model)), CGSize(width: 820, height: 620)),
                ("settings", AnyView(SettingsView(model: model)), CGSize(width: 520, height: 620)),
            ]
            for (name, view, size) in sheets {
                render(view, size: size, appearance: appearance, to: out.appendingPathComponent("\(name)\(dark ? "-dark" : "").png"))
                count += 1
            }
        }
        if !live {
            let empty = AppModel(demo: true)
            empty.data.posts = []
            empty.data.standups = []
            empty.selection = .review
            for dark in [false, true] {
                render(AnyView(RootView(model: empty)), size: window, appearance: NSAppearance(named: dark ? .darkAqua : .aqua),
                       to: out.appendingPathComponent("review-empty\(dark ? "-dark" : "").png"))
                count += 1
            }
        }
        print("Wrote \(count) captures to \(out.path)")
    }

    static let sampleChanges = ChangesSheet(id: "sample", title: "Rate limiting is in", project: "atlas-api", text: """
    diff --git a/cmd/api/main.go b/cmd/api/main.go
    index 3b1f2a0..9c4d7e1 100644
    --- a/cmd/api/main.go
    +++ b/cmd/api/main.go
    @@ -41,9 +41,12 @@ func main() {
     \tr := chi.NewRouter()
     \tr.Use(middleware.RequestID)
     \tr.Use(auth.Middleware(store))
    +\tlimits := plans.NewLimits(db, 60*time.Second)
    +\tr.Use(ratelimit.Middleware(rdb, limits, ratelimit.Exempt("/healthz", "/metrics")))
     \tr.Mount("/v1", api.Routes(store))
    -\tr.Get("/healthz", health)
    +\tr.Get("/healthz", health)
    +\tr.Handle("/metrics", promhttp.Handler())
     \tlog.Fatal(http.ListenAndServe(addr, r))
     }
    """, note: nil)

    static func render(_ view: AnyView, size: CGSize, appearance: NSAppearance?, to url: URL) {
        let win = NSWindow(contentRect: NSRect(x: -6000, y: -6000, width: size.width, height: size.height),
                           styleMask: [.borderless], backing: .buffered, defer: false)
        win.appearance = appearance
        // Sheets size themselves; a fixed frame only fills in what has no natural height (the changes view, settings).
        let host = NSHostingView(rootView: view.background(Palette.background))
        let fit = host.fittingSize
        let real = CGSize(width: fit.width > 10 ? fit.width : size.width, height: fit.height > 10 && fit.height < 2000 ? fit.height : size.height)
        win.setContentSize(real)
        host.frame = NSRect(origin: .zero, size: real)
        win.contentView = host
        win.orderFrontRegardless()
        spin(0.6)
        write(host, to: url)
        win.orderOut(nil)
    }

    static func spin(_ t: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(t))
    }

    static func write(_ view: NSView, to url: URL) {
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
