import AppKit
import BullpenCore
import SwiftUI

struct BullpenApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model: AppModel

    init() {
        Typeface.register()
        _model = State(initialValue: AppModel(demo: CommandLine.arguments.contains("--demo")))
    }

    var body: some Scene {
        Window("Bullpen", id: "main") {
            RootView(model: model)
                .onAppear { model.start() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 820)
        .commands { BullpenCommands(model: model) }

        Settings {
            SettingsView(model: model)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // `swift run` starts a bare executable; give it a Dock icon and focus like the bundled app.
        if Bundle.main.bundleIdentifier == nil {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

struct BullpenCommands: Commands {
    var model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Message…") { model.showNew = true }.keyboardShortcut("n")
        }
        CommandMenu("Go") {
            Button("Search and Jump…") { model.showSwitcher = true }.keyboardShortcut("k")
            Divider()
            Button("Review") { model.selection = .review }.keyboardShortcut("1")
            Button("Standup") { model.selection = .standup }.keyboardShortcut("2")
            Button("Activity") { model.selection = .activity }.keyboardShortcut("3")
            Divider()
            Button("Close Thread") { model.threadPost = nil }.disabled(model.threadPost == nil)
        }
        CommandMenu("Agents") {
            Button("Post Standup Now") { model.postStandupNow() }.keyboardShortcut("s", modifiers: [.command, .shift])
            Button("Check for Changes") { model.poll() }.keyboardShortcut("r")
        }
    }
}

/// The whole window: Slack's aubergine frame with a search bar on top, the rail, and a rounded pane holding the sidebar and content.
struct RootView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            TopBar(model: model)
            HStack(spacing: 0) {
                Rail(model: model)
                HStack(spacing: 0) {
                    Sidebar(model: model)
                    content
                        .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
                        .background(Palette.background)
                    if let id = model.threadPost {
                        Rectangle().fill(Palette.rule).frame(width: 1)
                        ThreadPane(model: model, postId: id)
                            .frame(width: Metrics.threadPane)
                            .transition(.opacity)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .padding(.trailing, 4)
                .padding(.bottom, 4)
            }
        }
        .background(Palette.rail)
        .ignoresSafeArea()
        .frame(minWidth: 960, minHeight: 560)
        .overlay(alignment: .bottom) {
            if let t = model.toast { Toast(text: t).padding(.bottom, 24) }
        }
        .animation(Motion.fast, value: model.toast)
        .sheet(isPresented: $model.showNew) { NewMessageSheet(model: model) }
        .sheet(isPresented: $model.showSwitcher) { QuickSwitcher(model: model) }
        .sheet(item: Binding(get: { model.profile.map(ProfileRef.init) }, set: { model.profile = $0?.id })) { ref in
            AgentProfile(model: model, id: ref.id)
        }
        .sheet(item: $model.changes) { ChangesView(sheet: $0, model: model) }
        .onChange(of: model.selection) { _, d in
            switch d {
            case .review, .project: break
            default: model.threadPost = nil
            }
        }
        .tint(Palette.selected)
    }

    @ViewBuilder private var content: some View {
        switch model.selection {
        case .review: ReviewChannel(model: model, project: nil).id("review")
        case .standup: StandupChannel(model: model)
        case .activity: ActivityView(model: model)
        case .project(let p): ReviewChannel(model: model, project: p).id(p)
        case .dm(let id): DMView(model: model, id: id).id(id)
        }
    }
}

struct ProfileRef: Identifiable { var id: String }

struct TopBar: View {
    var model: AppModel
    @State private var hovering = false

    var body: some View {
        HStack {
            Spacer(minLength: 90)
            Button { model.showSwitcher = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .semibold))
                    Text("Search agents, projects and channels").font(Typeface.lato(13))
                    Spacer()
                    Text("⌘K").font(Typeface.lato(12, .bold))
                }
                .foregroundStyle(Palette.onSidebar)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .frame(maxWidth: 620)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(hovering ? Palette.sidebar.opacity(1) : Palette.sidebar))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Palette.onSidebar.opacity(hovering ? 0.35 : 0.2), lineWidth: 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .accessibilityLabel("Search and jump")
            Spacer(minLength: 90)
        }
        .frame(height: 40)
        .frame(maxWidth: .infinity)
        .background(Palette.rail)
    }
}
