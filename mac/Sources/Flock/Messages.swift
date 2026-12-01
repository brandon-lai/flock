import FlockCore
import SwiftUI

/// An action on one message. The same list fills the hover toolbar, the right-click menu and the VoiceOver actions,
/// so nothing is reachable only by pointing.
struct MessageTool: Identifiable {
    var symbol: String
    var label: String
    var action: () -> Void
    var id: String { label }
}

/// One Slack message: avatar gutter, bold sender and time, then content. Follow-ups from the same sender
/// drop the header and show the time in the gutter on hover.
struct MessageFrame<Content: View>: View {
    var who: Avatar.Who
    var name: String
    var tag: String?
    var at: Date
    var header: Bool
    var highlight: Color?
    var dimAvatar: Bool
    var onName: (() -> Void)?
    var tools: [MessageTool]
    @ViewBuilder var content: Content
    @State private var hovering = false
    @FocusState private var toolFocus: String?

    init(who: Avatar.Who, name: String, tag: String? = nil, at: Date, header: Bool, highlight: Color? = nil, dimAvatar: Bool = false,
         onName: (() -> Void)? = nil, tools: [MessageTool] = [], @ViewBuilder content: () -> Content) {
        self.who = who
        self.name = name
        self.tag = tag
        self.at = at
        self.header = header
        self.highlight = highlight
        self.dimAvatar = dimAvatar
        self.onName = onName
        self.tools = tools
        self.content = content()
    }

    /// Pointing at the message, or tabbing onto one of its tools with keyboard navigation on.
    private var active: Bool { hovering || toolFocus != nil }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Group {
                if header {
                    if let onName { Button(action: onName) { Avatar(who: who) }.buttonStyle(.plain).accessibilityLabel("\(name) details") }
                    else { Avatar(who: who) }
                } else {
                    Text(When.time(at))
                        .font(Typeface.lato(11).monospacedDigit())
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                        .fixedSize()
                        .opacity(active ? 1 : 0)
                        .frame(width: Metrics.avatar, alignment: .trailing)
                        .padding(.top, 3)
                        .accessibilityHidden(true)
                }
            }
            .opacity(dimAvatar ? 0.5 : 1)
            .frame(width: Metrics.avatar, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                if header {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if let onName {
                            Button(action: onName) { Text(name).font(Typeface.sender).foregroundStyle(Palette.text) }.buttonStyle(.plain)
                        } else {
                            Text(name).font(Typeface.sender).foregroundStyle(Palette.text)
                        }
                        if let tag {
                            Text(tag)
                                .font(Typeface.lato(11, .bold))
                                .foregroundStyle(Palette.muted)
                                .padding(.horizontal, 5)
                                .frame(height: 16)
                                .background(RoundedRectangle(cornerRadius: 3, style: .continuous).fill(Palette.surfaceStrong))
                        }
                        Text(When.time(at)).font(Typeface.meta).foregroundStyle(Palette.muted)
                    }
                    .accessibilityElement(children: .combine)
                }
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 20)
        .padding(.top, header ? 8 : 2)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(highlight ?? (hovering ? Palette.hover : Color.clear))
        .overlay(alignment: .topTrailing) {
            // Always laid out so keyboard navigation can reach it; shown while pointed at or focused.
            if !tools.isEmpty {
                HStack(spacing: 0) {
                    ForEach(tools) { tool in
                        IconButton(symbol: tool.symbol, label: tool.label, action: tool.action)
                            .focused($toolFocus, equals: tool.id)
                    }
                }
                .padding(2)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.background))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Palette.rule, lineWidth: 1))
                .shadow(color: Palette.shadow.opacity(0.1), radius: 4, y: 2)
                .offset(x: -16, y: -12)
                .opacity(active ? 1 : 0)
                .allowsHitTesting(active)
                // VoiceOver gets the same tools as named actions on the message.
                .accessibilityHidden(true)
            }
        }
        .onHover { hovering = $0 }
        .zIndex(active ? 1 : 0)
        .accessibilityElement(children: .contain)
        .modifier(ToolMenu(tools: tools))
    }
}

/// Right-click and VoiceOver's actions menu for a message's tools.
private struct ToolMenu: ViewModifier {
    var tools: [MessageTool]

    func body(content: Content) -> some View {
        if tools.isEmpty {
            content
        } else {
            content
                .contextMenu {
                    ForEach(tools) { tool in
                        Button(action: tool.action) { Label(tool.label, systemImage: tool.symbol) }
                    }
                }
                .accessibilityActions {
                    ForEach(tools) { tool in
                        Button(tool.label, action: tool.action)
                    }
                }
        }
    }
}

// MARK: Direct message

struct DMView: View {
    @Bindable var model: AppModel
    var id: String

    var body: some View {
        if let t = model.thread(id) {
            VStack(spacing: 0) {
                DMHeader(model: model, thread: t)
                ChatList(model: model, thread: t)
                ComposerArea(model: model, thread: t, replyTo: nil)
            }
        } else {
            EmptyState(symbol: "bubble.left.and.bubble.right", title: "This conversation is gone",
                       detail: "Its session file was moved or deleted, or it's older than the lookback window in Settings.")
        }
    }
}

struct DMHeader: View {
    var model: AppModel
    var thread: AgentThread
    private var t: AgentThread { thread }

    var body: some View {
        HStack(spacing: 10) {
            Button { model.profile = t.id } label: {
                HStack(spacing: 8) {
                    Avatar(who: .agent(t.provider), size: 24)
                        .overlay(alignment: .bottomTrailing) { Presence(state: t.state, ring: Palette.background, size: 8, idle: Palette.muted).offset(x: 3, y: 3) }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.title).font(Typeface.lato(16, .black)).foregroundStyle(Palette.text).lineLimit(1)
                        Text(subtitle).font(Typeface.lato(12)).foregroundStyle(Palette.muted).lineLimit(1)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(t.title). \(subtitle). Show details")
            Spacer(minLength: 8)
            if model.active[t.id] != nil {
                Button { model.stop(t.id) } label: { Label("Stop", systemImage: "stop.fill") }
                    .buttonStyle(FlockButton(kind: .danger, compact: true))
                    .help("Stop this run. The session stays and you can message it again.")
            }
            IconButton(symbol: model.data.starred.contains(t.id) ? "star.fill" : "star",
                       label: model.data.starred.contains(t.id) ? "Unstar" : "Star") { model.toggle(\.starred, t.id) }
            IconButton(symbol: "terminal", label: t.live && t.host != .flock ? "Switch to it" : "Open in Terminal") {
                model.flash(Actions.openInTerminal(t))
            }
            IconButton(symbol: "info.circle", label: "Agent details") { model.profile = t.id }
        }
        .padding(.horizontal, 16)
        .frame(height: Metrics.header + 6)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.rule).frame(height: 1) }
    }

    private var subtitle: String {
        var parts = [t.provider.name, t.project]
        if let b = t.branch { parts.append(b) }
        if t.state != .idle { parts.append(Presence.words(t.state)) }
        switch (t.live, t.host) {
        case (true, .terminal): parts.append("open in a terminal")
        case (true, .editor): parts.append("open in an editor")
        case (true, .flock): parts.append("running from Flock")
        default: break
        }
        return parts.joined(separator: " · ")
    }
}

/// The messages of one thread, grouped Slack-style, anchored to the bottom.
struct ChatList: View {
    var model: AppModel
    var thread: AgentThread
    private var t: AgentThread { thread }

    enum Row: Identifiable {
        case user(ChatItem, header: Bool)
        case agent(ChatItem, header: Bool)
        case work(ChatItem, header: Bool)
        case note(ChatItem)

        var id: String {
            switch self {
            case .user(let i, _), .agent(let i, _), .work(let i, _), .note(let i): i.id
            }
        }
    }

    /// One section per day, so each day's pill pins under the header while its messages scroll by.
    static func days(_ items: [ChatItem]) -> [DayGroup<Row>] {
        var out: [DayGroup<Row>] = []
        var lastSender: ChatItem.Kind?
        var lastAt = Date.distantPast
        for it in items {
            let day = Calendar.current.startOfDay(for: it.at)
            var newDay = false
            if out.last?.date != day {
                out.append(DayGroup(date: day, items: []))
                newDay = true
            }
            let sender: ChatItem.Kind = it.kind == .work ? .agent : it.kind
            let header = newDay || sender != lastSender || it.at.timeIntervalSince(lastAt) > 300
            let row: Row
            switch it.kind {
            case .user: row = .user(it, header: header)
            case .agent: row = .agent(it, header: header)
            case .work: row = .work(it, header: header)
            case .note: row = .note(it)
            }
            out[out.count - 1].items.append(row)
            if it.kind != .note { lastSender = sender }
            lastAt = it.at
        }
        return out
    }

    var body: some View {
        let items = model.items(for: t.id)
        let midway = model.views[t.id]?.startsMidway ?? false
        // The question an agent is waiting on gets the needs-you highlight.
        let asking = t.state == .needsYou ? items.last(where: { $0.kind == .agent })?.id : nil
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                if midway {
                    HStack {
                        Spacer()
                        Button("Load earlier messages") { model.loadEarlier(t.id) }
                            .buttonStyle(FlockButton(compact: true))
                        Spacer()
                    }
                    .padding(.vertical, 14)
                } else {
                    DMIntro(model: model, thread: t)
                }
                ForEach(Self.days(items)) { day in
                    Section {
                        DayRule().padding(.horizontal, 20)
                        ForEach(day.items) { row in
                            rowView(row, asking: asking)
                        }
                    } header: {
                        DayDivider(date: day.date).padding(.horizontal, 20)
                    }
                }
                if let typing = typingLine {
                    HStack(spacing: 8) {
                        TypingDots()
                        Text(typing).font(Typeface.small).foregroundStyle(Palette.muted).lineLimit(1)
                    }
                    .padding(.leading, 20 + Metrics.avatar + 8)
                    .padding(.vertical, 8)
                    .id("typing")
                    .accessibilityElement(children: .combine)
                }
                Color.clear.frame(height: 8).id("bottom")
            }
        }
        .bottomAnchored()
        .id(t.id)
    }

    private var typingLine: String? {
        guard t.state == .working else { return nil }
        let a = t.activity.map { $0.prefix(1).uppercased() + $0.dropFirst() }
        return a.map { "\(t.provider.name) is working · \($0)" } ?? "\(t.provider.name) is working"
    }

    private func copyText(_ text: String) -> [MessageTool] {
        [MessageTool(symbol: "doc.on.doc", label: "Copy text") { Actions.copy(text); model.flash("Copied") }]
    }

    @ViewBuilder private func rowView(_ row: Row, asking: String?) -> some View {
        switch row {
        case .user(let it, let header):
            MessageFrame(who: .you, name: Avatar.yourName, at: it.at, header: header, tools: copyText(it.text)) {
                MarkdownText(text: it.text, limit: 14)
            }
        case .agent(let it, let header):
            MessageFrame(who: .agent(t.provider), name: t.provider.name, at: it.at, header: header,
                         highlight: it.id == asking ? Palette.needsYou : nil, onName: { model.profile = t.id }, tools: copyText(it.text)) {
                MarkdownText(text: it.text, limit: it.final ? 40 : 14)
            }
        case .work(let it, let header):
            MessageFrame(who: .agent(t.provider), name: t.provider.name, at: it.at, header: header, onName: { model.profile = t.id }) {
                WorkLine(steps: it.steps)
            }
        case .note(let it):
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: it.error ? "exclamationmark.triangle.fill" : "info.circle")
                    .foregroundStyle(it.error ? Palette.danger : Palette.muted)
                Text(it.text).font(Typeface.small).foregroundStyle(it.error ? Palette.danger : Palette.muted)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 20 + Metrics.avatar + 8)
            .padding(.trailing, 20)
            .padding(.vertical, 4)
        }
    }
}

struct DMIntro: View {
    var model: AppModel
    var thread: AgentThread
    private var t: AgentThread { thread }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Avatar(who: .agent(t.provider), size: 72)
            Text(t.title).font(Typeface.lato(22, .black)).foregroundStyle(Palette.text)
            Text(intro).font(Typeface.message).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button("View details") { model.profile = t.id }.buttonStyle(FlockButton(compact: true))
                Button("Open in \(Actions.editorName)") { Actions.openInEditor(t.projectPath) }.buttonStyle(FlockButton(compact: true))
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 20)
        .padding(.top, 28)
        .padding(.bottom, 12)
    }

    private var intro: String {
        let started = t.created.formatted(date: .abbreviated, time: .shortened)
        let origin = model.data.managed[t.id] != nil ? "You started this \(t.provider.name) session from Flock" : "This \(t.provider.name) session started outside Flock"
        return "\(origin) on \(started), in \(t.projectPath.replacingOccurrences(of: NSHomeDirectory(), with: "~")). Everything it said and did is here."
    }
}

struct EmptyState: View {
    var symbol: String
    var title: String
    var detail: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 30, weight: .light)).foregroundStyle(Palette.muted)
            Text(title).font(Typeface.lato(17, .black)).foregroundStyle(Palette.text)
            Text(detail).font(Typeface.message).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                .frame(maxWidth: 420)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension View {
    /// Pass `false` to start at the top, as a thread with no replies does: it opens on the parent post.
    @ViewBuilder func bottomAnchored(_ on: Bool = true) -> some View {
        if !on {
            self.defaultScrollAnchor(.top)
        } else if #available(macOS 15, *) {
            self.defaultScrollAnchor(.bottom).defaultScrollAnchor(.bottom, for: .sizeChanges)
        } else {
            self.defaultScrollAnchor(.bottom)
        }
    }
}

// MARK: Composer

/// The composer, or, when Flock can't message the agent, the reason and the way to reach it instead.
struct ComposerArea: View {
    @Bindable var model: AppModel
    var thread: AgentThread
    private var t: AgentThread { thread }
    var replyTo: String?

    var body: some View {
        Group {
            switch model.sendBlock(t) {
            case .liveElsewhere(let host):
                Notice(symbol: host == .editor ? "macwindow" : "terminal",
                       text: "This session is open in \(host == .editor ? "your editor" : "a terminal"). Flock won't type into a session you have open, so answer it there.",
                       action: host == .editor ? "Switch to it" : "Open in Terminal") { model.flash(Actions.openInTerminal(t)) }
            case .notInstalled:
                Notice(symbol: "exclamationmark.triangle",
                       text: "Flock can't find the \(t.provider.executable) command, so it can't message this agent. Install it, or check it's on your PATH.",
                       action: "Copy resume command") { Actions.copy(t.resumeCommand); model.flash("Copied") }
            case .working, nil:
                Composer(text: Binding(get: { model.data.drafts[key] ?? "" }, set: { model.data.drafts[key] = $0.isEmpty ? nil : $0 }),
                         placeholder: replyTo == nil ? "Message \(t.provider.name) · \(t.project)" : "Reply…",
                         blocked: model.sendBlock(t) == .working ? "\(t.provider.name) is working. You can send when it's done." : nil,
                         blockedHint: "\(t.provider.name) is working. Your draft is saved.",
                         autonomy: autonomyBinding) {
                    model.send(model.data.drafts[key] ?? "", to: t.id, replyTo: replyTo)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .padding(.top, 4)
    }

    private var key: String { replyTo.map { "reply:" + $0 } ?? t.id }

    private var autonomyBinding: Binding<Autonomy> {
        Binding(get: { model.data.managed[t.id]?.autonomy ?? model.settings.defaultAutonomy }, set: { a in
            if model.data.managed[t.id] == nil {
                model.data.managed[t.id] = ManagedAgent(threadId: t.id, provider: t.provider, cwd: t.cwd, autonomy: a, model: nil,
                                                        created: Date(), placeholder: t.id, firstPrompt: "")
            } else {
                model.data.managed[t.id]?.autonomy = a
            }
            model.save()
        })
    }
}

struct Notice: View {
    var symbol: String
    var text: String
    var action: String
    var perform: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: symbol).font(.system(size: 16)).foregroundStyle(Palette.muted)
            Text(text).font(Typeface.small).foregroundStyle(Palette.text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button(action, action: perform).buttonStyle(FlockButton(compact: true))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.surface))
    }
}

struct Composer: View {
    @Binding var text: String
    var placeholder: String
    /// Why sending is off right now. Typing still saves the draft.
    var blocked: String?
    /// What the hint under the field says while blocked and there's a draft.
    var blockedHint: String? = nil
    var autonomy: Binding<Autonomy>?
    var leading: AnyView? = nil
    var send: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text(blocked ?? placeholder)
                        .font(Typeface.message)
                        .foregroundStyle(Palette.muted)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 8)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $text)
                    .font(Typeface.message)
                    .foregroundStyle(Palette.text)
                    .scrollContentBackground(.hidden)
                    .focused($focused)
                    .frame(minHeight: 22, maxHeight: 180)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 8)
                    .accessibilityLabel(placeholder)
                    .accessibilityHint(blocked ?? "")
                    .onKeyPress(.return, phases: .down) { press in
                        if press.modifiers.contains(.shift) || press.modifiers.contains(.option) { return .ignored }
                        submit()
                        return .handled
                    }
            }
            .padding(.horizontal, 8)
            HStack(spacing: 6) {
                if let leading { leading }
                if let autonomy {
                    Menu {
                        Picker("Permissions", selection: autonomy) {
                            ForEach(Autonomy.allCases) { a in Text("\(a.label): \(a.detail)").tag(a) }
                        }
                        .pickerStyle(.inline)
                    } label: {
                        Label(autonomy.wrappedValue.label, systemImage: autonomy.wrappedValue == .full ? "bolt.fill" : autonomy.wrappedValue == .readOnly ? "eye" : "pencil")
                            .font(Typeface.lato(12, .bold))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("What the agent may do when you message it from Flock")
                }
                Spacer()
                Text(hint)
                    .font(Typeface.lato(11))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
                    .opacity(showHint ? 1 : 0)
                    .accessibilityHidden(!showHint)
                Button(action: submit) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(canSend ? Palette.onPrimary : Palette.muted)
                        .frame(width: 32, height: 28)
                        .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(canSend ? Palette.primary : Color.clear))
                }
                .buttonStyle(PressStyle())
                .disabled(!canSend)
                .accessibilityLabel("Send")
                .keyboardShortcut(.return, modifiers: .command)
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 4)
        }
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.background))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(focused ? Palette.muted : Palette.ruleStrong, lineWidth: 1))
    }

    private var canSend: Bool { blocked == nil && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var hint: String {
        guard let blocked else { return "Return to send · Shift-Return for a new line" }
        return blockedHint ?? blocked
    }

    /// The keys only when Return would send; while blocked, that the draft is kept.
    private var showHint: Bool { blocked == nil ? focused && canSend : !text.isEmpty }

    private func submit() {
        guard canSend else { return }
        send()
    }
}
