import BullpenCore
import SwiftUI

struct Rail: View {
    @Bindable var model: AppModel
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Palette.onSidebar)
                .frame(width: 36, height: 36)
                .overlay(Text("B").font(Typeface.lato(20, .black)).foregroundStyle(Palette.rail))
                .padding(.top, 8)
                .accessibilityLabel("Bullpen workspace")
            RailItem(symbol: "house.fill", label: "Home", selected: model.selection != .activity) {
                if model.selection == .activity { model.selection = .review }
            }
            RailItem(symbol: "bell.fill", label: "Activity", selected: model.selection == .activity, badge: model.attention.count) {
                model.selection = .activity
            }
            Spacer()
            RailItem(symbol: "plus", label: "New", selected: false, round: true) { model.showNew = true }
            RailItem(symbol: "gearshape.fill", label: "Settings", selected: false) { openSettings() }
            Avatar(who: .you, size: 32)
                .padding(.bottom, 14)
                .help(Avatar.yourName)
        }
        .frame(width: Metrics.rail)
        .frame(maxHeight: .infinity)
        .background(Palette.rail)
    }
}

struct RailItem: View {
    var symbol: String
    var label: String
    var selected: Bool
    var badge: Int = 0
    var round = false
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.onSidebar)
                    .frame(width: 36, height: 36)
                    .background(
                        Group {
                            if round { Circle().fill(Palette.onSidebar.opacity(hovering ? 0.28 : 0.18)) }
                            else { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.onSidebar.opacity(selected ? 0.22 : hovering ? 0.12 : 0)) }
                        }
                    )
                    .overlay(alignment: .topTrailing) {
                        if badge > 0 { CountBadge(count: badge).scaleEffect(0.82).offset(x: 8, y: -6) }
                    }
                Text(label).font(Typeface.lato(11, .bold)).foregroundStyle(Palette.onSidebar)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(badge > 0 ? "\(label), \(Words.needYou(badge))" : label)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .onHover { hovering = $0 }
    }
}

struct Sidebar: View {
    @Bindable var model: AppModel
    @AppStorage("section.starred") private var starredOpen = true
    @AppStorage("section.channels") private var channelsOpen = true
    @AppStorage("section.dms") private var dmsOpen = true

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    SidebarRow(title: "Activity", symbol: "bell", selected: model.selection == .activity,
                               bold: false, badge: model.attention.count) { model.selection = .activity }
                    let starred = model.visibleThreads.filter { model.data.starred.contains($0.id) }
                    if !starred.isEmpty {
                        SectionHeader(title: "Starred", open: $starredOpen)
                        if starredOpen { ForEach(starred) { dm($0) } }
                    }
                    SectionHeader(title: "Channels", open: $channelsOpen)
                    if channelsOpen {
                        channel(.review, "review")
                        channel(.standup, "standup")
                        ForEach(model.projects) { p in channel(.project(p.path), p.name, working: p.working) }
                    }
                    SectionHeader(title: "Direct messages", open: $dmsOpen)
                    if dmsOpen {
                        let dms = model.visibleThreads.filter { !model.data.starred.contains($0.id) }
                        if dms.isEmpty {
                            Text(model.loaded ? "No agent sessions in the last \(model.settings.days) days." : "Looking for agent sessions…")
                                .font(Typeface.small).foregroundStyle(Palette.onSidebarDim)
                                .padding(.horizontal, 26).padding(.vertical, 6)
                        }
                        ForEach(dms) { dm($0) }
                    }
                    SidebarRow(title: "New message", symbol: "plus", selected: false, bold: false, shortcut: "⌘N", dim: true) {
                        model.showNew = true
                    }
                    .padding(.top, 6)
                }
                .padding(.vertical, 8)
            }
            .scrollIndicators(.never)
        }
        .frame(width: Metrics.sidebar)
        .background(Palette.sidebar)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text("Bullpen").font(Typeface.lato(18, .black)).foregroundStyle(Palette.onSidebar)
            Spacer()
            Button { model.showNew = true } label: {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.sidebar)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Palette.onSidebar))
            }
            .buttonStyle(PressStyle())
            .help("New message to an agent (⌘N)")
            .accessibilityLabel("New message")
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .frame(height: Metrics.header)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.onSidebar.opacity(0.12)).frame(height: 1) }
    }

    private func channel(_ d: Destination, _ name: String, working: Int = 0) -> some View {
        SidebarRow(title: name, symbol: "number", selected: model.selection == d, bold: model.unread(d) && model.selection != d,
                   badge: model.badge(d), workingCount: working) { model.selection = d }
            .contextMenu {
                if case .project(let path) = d {
                    Button("New agent in \(name)…") {
                        model.newPrefill = .init(provider: model.settings.defaultProvider, folder: path, autonomy: model.settings.defaultAutonomy, model: "", prompt: "")
                        model.showNew = true
                    }
                    Button("Reveal in Finder") { Actions.reveal(path) }
                }
            }
    }

    private func dm(_ t: AgentThread) -> some View {
        let d = Destination.dm(t.id)
        let muted = model.data.muted.contains(t.id)
        return DMRow(thread: t, selected: model.selection == d, bold: model.unread(d) && model.selection != d,
                     badge: model.badge(d), muted: muted) { model.selection = d }
            .contextMenu { ThreadMenu(model: model, thread: t) }
    }
}

struct ThreadMenu: View {
    var model: AppModel
    var thread: AgentThread
    private var t: AgentThread { thread }

    var body: some View {
        Button("View agent details") { model.profile = t.id }
        Button(model.data.starred.contains(t.id) ? "Unstar" : "Star") { model.toggle(\.starred, t.id) }
        Button(model.data.muted.contains(t.id) ? "Unmute" : "Mute") { model.toggle(\.muted, t.id) }
        Divider()
        Button("Open in Terminal") { model.flash(Actions.openInTerminal(t)) }
        Button("Open in \(Actions.editorName)") { Actions.openInEditor(t.projectPath) }
        Button("Reveal in Finder") { Actions.reveal(t.cwd.isEmpty ? t.projectPath : t.cwd) }
        Button("Copy resume command") { Actions.copy(t.resumeCommand); model.flash("Copied") }
        Divider()
        if model.active[t.id] != nil { Button("Stop") { model.stop(t.id) } }
        Button(model.data.archived.contains(t.id) ? "Unarchive" : "Archive") { model.toggle(\.archived, t.id) }
    }
}

struct SectionHeader: View {
    var title: String
    @Binding var open: Bool

    var body: some View {
        Button { open.toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrowtriangle.right.fill")
                    .font(.system(size: 8))
                    .rotationEffect(.degrees(open ? 90 : 0))
                    .frame(width: 14)
                Text(title).font(Typeface.lato(15))
                Spacer()
            }
            .foregroundStyle(Palette.onSidebarDim)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 12)
        .accessibilityLabel("\(title), \(open ? "expanded" : "collapsed")")
    }
}

struct SidebarRow: View {
    var title: String
    var symbol: String
    var selected: Bool
    var bold: Bool
    var badge: Int = 0
    var workingCount: Int = 0
    var shortcut: String? = nil
    var dim = false
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: bold ? .bold : .regular))
                    .frame(width: 18)
                Text(title)
                    .font(bold ? Typeface.sidebarBold : Typeface.sidebar)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if badge > 0 { CountBadge(count: badge) }
                else if workingCount > 0 {
                    Circle().fill(Palette.presence).frame(width: 7, height: 7).accessibilityLabel("\(workingCount) working")
                }
                else if let shortcut, hovering { Text(shortcut).font(Typeface.meta).opacity(0.8) }
            }
            .foregroundStyle(selected ? Palette.onSelected : bold ? Palette.onSidebar : Palette.onSidebarDim)
            .opacity(dim && !hovering ? 0.85 : 1)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(selected ? Palette.selected : hovering ? Palette.sidebarHover : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct DMRow: View {
    var thread: AgentThread
    private var t: AgentThread { thread }
    var selected: Bool
    var bold: Bool
    var badge: Int
    var muted: Bool
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Avatar(who: .agent(t.provider), size: 20)
                    .overlay(alignment: .bottomTrailing) {
                        Presence(state: t.state, ring: selected ? Palette.selected : hovering ? Palette.sidebarHover : Palette.sidebar, size: 8)
                            .offset(x: 3, y: 3)
                    }
                Text(t.title)
                    .font(bold ? Typeface.sidebarBold : Typeface.sidebar)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                if badge > 0 { CountBadge(count: badge) }
                else if t.state == .failed, !muted { ErrorBadge() }
                else if muted { Image(systemName: "bell.slash").font(.system(size: 11)).accessibilityLabel("Muted") }
                else if hovering { Text(When.ago(t.updated)).font(Typeface.meta) }
            }
            .foregroundStyle(selected ? Palette.onSelected : bold ? Palette.onSidebar : Palette.onSidebarDim)
            .opacity(muted && !selected ? 0.7 : 1)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(selected ? Palette.selected : hovering ? Palette.sidebarHover : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
        .onHover { hovering = $0 }
        .help("\(t.title)\n\(t.provider.name) · \(t.project) · \(Presence.words(t.state))")
        .accessibilityLabel("\(t.title), \(t.provider.name) in \(t.project), \(Presence.words(t.state))\(muted ? ", muted" : "")\(bold ? ", unread" : "")")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
