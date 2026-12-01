import BullpenCore
import SwiftUI

/// One Slack message: avatar gutter, bold sender and time, then content. Follow-ups from the same sender
/// drop the header and show the time in the gutter on hover.
struct MessageFrame<Content: View, Tools: View>: View {
    var who: Avatar.Who
    var name: String
    var tag: String?
    var at: Date
    var header: Bool
    var highlight: Color?
    var onName: (() -> Void)?
    @ViewBuilder var content: Content
    @ViewBuilder var tools: Tools
    @State private var hovering = false

    init(who: Avatar.Who, name: String, tag: String? = nil, at: Date, header: Bool, highlight: Color? = nil, onName: (() -> Void)? = nil,
         @ViewBuilder content: () -> Content, @ViewBuilder tools: () -> Tools) {
        self.who = who
        self.name = name
        self.tag = tag
        self.at = at
        self.header = header
        self.highlight = highlight
        self.onName = onName
        self.content = content()
        self.tools = tools()
    }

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
                        .opacity(hovering ? 1 : 0)
                        .frame(width: Metrics.avatar, alignment: .trailing)
                        .padding(.top, 3)
                        .accessibilityHidden(true)
                }
            }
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
            if hovering, Tools.self != EmptyView.self {
                HStack(spacing: 0) { tools }
                    .padding(2)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.background))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Palette.rule, lineWidth: 1))
                    .shadow(color: Palette.shadow.opacity(0.1), radius: 4, y: 2)
                    .offset(x: -16, y: -12)
            }
        }
        .onHover { hovering = $0 }
        .zIndex(hovering ? 1 : 0)
    }
}

extension MessageFrame where Tools == EmptyView {
    init(who: Avatar.Who, name: String, tag: String? = nil, at: Date, header: Bool, highlight: Color? = nil, onName: (() -> Void)? = nil,
         @ViewBuilder content: () -> Content) {
        self.init(who: who, name: name, tag: tag, at: at, header: header, highlight: highlight, onName: onName, content: content, tools: { EmptyView() })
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
                    .buttonStyle(BPButton(kind: .danger, compact: true))
                    .help("Stop this run. The session stays and you can message it again.")
            }
            IconButton(symbol: model.data.starred.contains(t.id) ? "star.fill" : "star",
                       label: model.data.starred.contains(t.id) ? "Unstar" : "Star") { model.toggle(\.starred, t.id) }
            IconButton(symbol: "terminal", label: t.live && t.host != .bullpen ? "Switch to it" : "Open in Terminal") {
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
        switch (t.live, t.host) {
        case (true, .terminal): parts.append("open in a terminal")
        case (true, .editor): parts.append("open in an editor")
        case (true, .bullpen): parts.append("running from Bullpen")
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
        case intro
        case earlier
        case day(Date)
        case user(ChatItem, header: Bool)
        case agent(ChatItem, header: Bool)
        case work(ChatItem, header: Bool)
        case note(ChatItem)

        var id: String {
            switch self {
            case .intro: "intro"
            case .earlier: "earlier"
            case .day(let d): "day-\(Int(Calendar.current.startOfDay(for: d).timeIntervalSince1970))"
            case .user(let i, _), .agent(let i, _), .work(let i, _), .note(let i): i.id
            }
        }
    }

    static func rows(_ items: [ChatItem], midway: Bool) -> [Row] {
        var out: [Row] = [midway ? .earlier : .intro]
        var lastDay: Date?
        var lastSender: ChatItem.Kind?
        var lastAt = Date.distantPast
        for it in items {
            let day = Calendar.current.startOfDay(for: it.at)
            var newDay = false
            if day != lastDay {
                out.append(.day(it.at))
                lastDay = day
                newDay = true
            }
            let sender: ChatItem.Kind = it.kind == .work ? .agent : it.kind
            let header = newDay || sender != lastSender || it.at.timeIntervalSince(lastAt) > 300
            switch it.kind {
            case .user: out.append(.user(it, header: header))
            case .agent: out.append(.agent(it, header: header))
            case .work: out.append(.work(it, header: header))
            case .note: out.append(.note(it))
            }
            if it.kind != .note { lastSender = sender }
            lastAt = it.at
        }
        return out
    }

    var body: some View {
        let items = model.items(for: t.id)
        let midway = model.views[t.id]?.startsMidway ?? false
        let rows = Self.rows(items, midway: midway)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(rows) { row in
                    rowView(row)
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

    @ViewBuilder private func rowView(_ row: Row) -> some View {
        switch row {
        case .intro:
            DMIntro(model: model, thread: t)
        case .earlier:
            HStack {
                Spacer()
                Button("Load earlier messages") { model.loadEarlier(t.id) }
                    .buttonStyle(BPButton(compact: true))
                Spacer()
            }
            .padding(.vertical, 14)
        case .day(let d):
            DayDivider(date: d).padding(.horizontal, 20)
        case .user(let it, let header):
            MessageFrame(who: .you, name: Avatar.yourName, at: it.at, header: header) {
                MarkdownText(text: it.text, limit: 14)
            } tools: {
                IconButton(symbol: "doc.on.doc", label: "Copy text") { Actions.copy(it.text); model.flash("Copied") }
            }
        case .agent(let it, let header):
            MessageFrame(who: .agent(t.provider), name: t.provider.name, at: it.at, header: header, onName: { model.profile = t.id }) {
                MarkdownText(text: it.text, limit: it.final ? 40 : 14)
            } tools: {
                IconButton(symbol: "doc.on.doc", label: "Copy text") { Actions.copy(it.text); model.flash("Copied") }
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
                Button("View details") { model.profile = t.id }.buttonStyle(BPButton(compact: true))
                Button("Open in \(Actions.editorName)") { Actions.openInEditor(t.projectPath) }.buttonStyle(BPButton(compact: true))
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 20)
        .padding(.top, 28)
        .padding(.bottom, 12)
    }

    private var intro: String {
        let started = t.created.formatted(date: .abbreviated, time: .shortened)
        let origin = model.data.managed[t.id] != nil ? "You started this \(t.provider.name) session from Bullpen" : "This \(t.provider.name) session started outside Bullpen"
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
    @ViewBuilder func bottomAnchored() -> some View {
        if #available(macOS 15, *) {
            self.defaultScrollAnchor(.bottom).defaultScrollAnchor(.bottom, for: .sizeChanges)
        } else {
            self.defaultScrollAnchor(.bottom)
        }
    }
}

// MARK: Composer

/// The composer, or, when Bullpen can't message the agent, the reason and the way to reach it instead.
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
                       text: "This session is open in \(host == .editor ? "your editor" : "a terminal"). Bullpen won't type into a session you have open, so answer it there.",
                       action: host == .editor ? "Switch to it" : "Open in Terminal") { model.flash(Actions.openInTerminal(t)) }
            case .notInstalled:
                Notice(symbol: "exclamationmark.triangle",
                       text: "Bullpen can't find the \(t.provider.executable) command, so it can't message this agent. Install it, or check it's on your PATH.",
                       action: "Copy resume command") { Actions.copy(t.resumeCommand); model.flash("Copied") }
            case .working, nil:
                Composer(text: Binding(get: { model.data.drafts[key] ?? "" }, set: { model.data.drafts[key] = $0.isEmpty ? nil : $0 }),
                         placeholder: replyTo == nil ? "Message \(t.provider.name) · \(t.project)" : "Reply…",
                         blocked: model.sendBlock(t) == .working ? "\(t.provider.name) is working. You can send when it's done." : nil,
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
            Button(action, action: perform).buttonStyle(BPButton(compact: true))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.surface))
    }
}

struct Composer: View {
    @Binding var text: String
    var placeholder: String
    var blocked: String?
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
                    .help("What the agent may do when you message it from Bullpen")
                }
                Spacer()
                Text("Return to send · Shift-Return for a new line")
                    .font(Typeface.lato(11))
                    .foregroundStyle(Palette.muted)
                    .opacity(focused && !text.isEmpty ? 1 : 0)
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

    private func submit() {
        guard canSend else { return }
        send()
    }
}
