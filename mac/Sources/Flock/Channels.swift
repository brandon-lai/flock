import FlockCore
import SwiftUI

// MARK: Channel header

struct ChannelHeader<Trailing: View>: View {
    var name: String
    var detail: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Image(systemName: "number").font(.system(size: 15, weight: .bold))
                    Text(name).font(Typeface.title)
                }
                .foregroundStyle(Palette.text)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Text(detail).font(Typeface.lato(12)).foregroundStyle(Palette.muted).lineLimit(1)
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 16)
        .frame(height: Metrics.header + 6)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.rule).frame(height: 1) }
    }
}

// MARK: #review and project channels

struct ReviewChannel: View {
    @Bindable var model: AppModel
    var project: String?
    @State private var showAll = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let dest: Destination = project.map { .project($0) } ?? .review
        let all = model.posts(in: dest).sorted { $0.postedAt < $1.postedAt }
        let open = all.filter { $0.status == .open || $0.status == .changesRequested }
        // Closing a post keeps it in place, dimmed, until you leave: it doesn't vanish from under the pointer.
        let shown = (showAll || project != nil) ? all : all.filter { open.contains($0) || model.closedThisVisit.contains($0.id) }
        VStack(spacing: 0) {
            ChannelHeader(name: title, detail: detail) {
                if project == nil, !all.isEmpty {
                    Picker("Show", selection: $showAll) {
                        Text("Needs review · \(open.count)").tag(false)
                        Text("All").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                } else if let p = project {
                    IconButton(symbol: "folder", label: "Show in Finder") { Actions.reveal(p) }
                    IconButton(symbol: "chevron.left.forwardslash.chevron.right", label: "Open in \(Actions.editorName)") { Actions.openInEditor(p) }
                }
            }
            if shown.isEmpty {
                if project == nil, !all.isEmpty {
                    EmptyState(symbol: "checkmark.circle", title: "You're all caught up",
                               detail: "Every finished task has been reviewed. New results land here as soon as an agent stops working.")
                } else if project == nil {
                    EmptyState(symbol: "tray", title: "Nothing to review yet",
                               detail: "When an agent finishes a task, it posts the result here: a summary, the files it touched, and buttons to approve it or send it back.")
                } else {
                    projectEmpty
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        if project != nil { ProjectIntro(model: model, path: project!) }
                        ForEach(DayGroup.make(shown, at: \.postedAt)) { day in
                            Section {
                                DayRule().padding(.horizontal, 20)
                                ForEach(day.items) { post in
                                    ReviewCard(model: model, post: post)
                                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 8)))
                                }
                            } header: {
                                DayDivider(date: day.date).padding(.horizontal, 20)
                            }
                        }
                        Color.clear.frame(height: 12)
                    }
                    // The one authored moment: a new post slides in. Only arrivals animate, not approving or switching.
                    .animation(Motion.easeOut, value: model.data.posts.count)
                }
                .bottomAnchored()
                .id(dest.readKey + (showAll ? "-all" : ""))
            }
            if let p = project {
                ProjectComposer(model: model, path: p)
            }
        }
    }

    private var title: String {
        guard let project else { return "review" }
        return model.projects.first { $0.path == project }?.name ?? (project as NSString).lastPathComponent
    }

    private var detail: String {
        guard let project else { return "Finished work from every agent, posted when it stops. Approve it, or reply to send it back." }
        let n = model.visibleThreads.filter { $0.projectPath == project }.count
        return "\(project.replacingOccurrences(of: NSHomeDirectory(), with: "~")) · \(n) \(n == 1 ? "agent" : "agents")"
    }

    private var projectEmpty: some View {
        VStack(spacing: 0) {
            ProjectIntro(model: model, path: project!)
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ProjectIntro: View {
    var model: AppModel
    var path: String

    var body: some View {
        let agents = model.visibleThreads.filter { $0.projectPath == path }
        VStack(alignment: .leading, spacing: 10) {
            Text("Agents in this project").font(Typeface.smallBold).foregroundStyle(Palette.muted)
            if agents.isEmpty {
                Text("None in the lookback window. Start one below.").font(Typeface.small).foregroundStyle(Palette.muted)
            }
            FlowRow(spacing: 6) {
                ForEach(agents.prefix(12)) { t in
                    let needs = model.badge(.dm(t.id))
                    let failed = t.state == .failed && !model.data.muted.contains(t.id)
                    Button { model.selection = .dm(t.id) } label: {
                        HStack(spacing: 6) {
                            Avatar(who: .agent(t.provider), size: 18)
                            Text(t.title).font(Typeface.lato(13, .bold)).foregroundStyle(Palette.text).lineLimit(1)
                            // As in the sidebar: a dot only for working, the red badge for needing you or an error.
                            if needs > 0 {
                                CountBadge(count: needs)
                            } else if failed {
                                ErrorBadge()
                            } else {
                                Presence(state: t.state, ring: Palette.surface, size: 7, idle: Palette.muted)
                            }
                        }
                        .padding(.leading, 4)
                        .padding(.trailing, needs > 0 || failed ? 5 : 10)
                        .frame(height: 28)
                        .frame(maxWidth: 280)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.surface))
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel("\(t.title), \(t.provider.name), \(Presence.label(t.state))")
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 8)
    }
}

/// A row that wraps, for chips.
struct FlowRow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 600
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let size = Self.measure(s, width)
            if x > 0, x + size.width > width { x = 0; y += line + spacing; line = 0 }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            line = max(line, size.height)
        }
        return CGSize(width: proposal.width ?? widest, height: y + line)
    }

    /// Each chip at its own width, wrapping only what can't fit on a line by itself.
    static func measure(_ s: LayoutSubview, _ width: CGFloat) -> CGSize {
        let ideal = s.sizeThatFits(.unspecified)
        return ideal.width <= width ? ideal : s.sizeThatFits(.init(width: width, height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for s in subviews {
            let size = Self.measure(s, bounds.width)
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += line + spacing; line = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: .init(size))
            x += size.width + spacing
            line = max(line, size.height)
        }
    }
}

/// A project channel's composer starts a new agent in that folder.
struct ProjectComposer: View {
    @Bindable var model: AppModel
    var path: String
    @State private var provider: Provider?

    var body: some View {
        let p = provider ?? model.settings.defaultProvider
        let key = "#" + path
        Composer(text: Binding(get: { model.data.drafts[key] ?? "" }, set: { model.data.drafts[key] = $0.isEmpty ? nil : $0 }),
                 placeholder: "Start a new \(p.name) agent in this project",
                 blocked: nil,
                 autonomy: Binding(get: { model.settings.defaultAutonomy }, set: { model.settings.defaultAutonomy = $0 }),
                 leading: AnyView(providerMenu(p))) {
            let text = model.data.drafts[key] ?? ""
            model.data.drafts[key] = nil
            model.create(.init(provider: p, folder: path, autonomy: model.settings.defaultAutonomy,
                               model: model.settings.models[p.rawValue] ?? "", prompt: text))
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .padding(.top, 4)
    }

    private func providerMenu(_ p: Provider) -> some View {
        Menu {
            ForEach(Provider.allCases) { q in
                Button { provider = q } label: { Text(q.name) }
                    .disabled(!model.installed.contains(q))
            }
        } label: {
            HStack(spacing: 5) {
                Avatar(who: .agent(p), size: 16)
                Text(p.name).font(Typeface.lato(12, .bold))
            }
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel("Agent: \(p.name)")
    }
}

// MARK: The #review post

/// The signature: an agent's finished task, posted like a Slack message with an attachment and actions.
struct ReviewCard: View {
    @Bindable var model: AppModel
    var post: ReviewPost
    var inThread = false

    /// Closed in the channel: still readable (muted text, not faded), with the pill to reopen it and no actions.
    private var closed: Bool { post.status == .approved && !inThread }

    var body: some View {
        let t = model.thread(post.threadId)
        MessageFrame(who: .agent(post.provider), name: post.provider.name, tag: post.project, at: post.postedAt, header: true,
                     highlight: highlight, dimAvatar: closed, onName: { model.profile = post.threadId }, tools: tools) {
            VStack(alignment: .leading, spacing: 6) {
                lead
                if inThread {
                    MarkdownText(text: post.final.isEmpty ? post.summary : post.final, limit: 60)
                } else if !post.summary.isEmpty {
                    Text(post.summary).font(Typeface.message).foregroundStyle(closed ? Palette.muted : Palette.text).lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                Attachment(post: post, thread: t) { model.selection = .dm(post.threadId); model.threadPost = nil }
                if !inThread, !closed { actions(t) }
                reactions
                if !inThread, !post.replies.isEmpty { footer }
            }
        }
    }

    /// Blue for the post whose thread is open; amber only for a question still waiting on you.
    private var highlight: Color? {
        guard !inThread else { return nil }
        if model.threadPost == post.id { return Palette.selected.opacity(0.08) }
        if post.kind == .question, post.status == .open { return Palette.needsYou }
        return nil
    }

    private var tools: [MessageTool] {
        guard !inThread else { return [] }
        return [
            MessageTool(symbol: "checkmark.circle", label: post.status == .approved ? "Reopen" : post.closeLabel) { model.approve(post.id) },
            MessageTool(symbol: "bubble.left", label: "Reply in thread") { model.threadPost = post.id },
            MessageTool(symbol: "doc.on.doc", label: "Copy result") { Actions.copy(post.final); model.flash("Copied") },
        ]
    }

    @ViewBuilder private var lead: some View {
        // Once it's answered or closed, the label stops asking for attention.
        let settled = post.status != .open
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            switch post.kind {
            case .question:
                Label("Asking you", systemImage: "questionmark.bubble.fill")
                    .labelStyle(.titleAndIcon)
                    .font(Typeface.lato(12, .black))
                    .foregroundStyle(settled ? Palette.muted : Palette.onNeedsYou)
                    .padding(.horizontal, 6).frame(height: 20)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(settled ? Palette.surfaceStrong : Palette.needsYou))
            case .failed:
                Label("Stopped on an error", systemImage: "exclamationmark.triangle.fill")
                    .font(Typeface.lato(12, .black))
                    .foregroundStyle(closed ? Palette.muted : Palette.danger)
                    .padding(.horizontal, 6).frame(height: 20)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(closed ? Palette.surfaceStrong : Palette.dangerTint))
            case .finished:
                EmptyView()
            }
            Text(post.headline).font(Typeface.messageBold).foregroundStyle(closed ? Palette.muted : Palette.text)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }

    private func actions(_ t: AgentThread?) -> some View {
        // A finished task's next step is approval; a question or a failure needs a reply first.
        let replyFirst = post.kind != .finished
        return HStack(spacing: 8) {
            if replyFirst {
                Button { model.threadPost = post.id } label: {
                    Label(post.kind == .question ? "Answer" : "Reply in thread", systemImage: "arrowshape.turn.up.left")
                }
                .buttonStyle(FlockButton(kind: .primary))
            }
            Button { model.approve(post.id) } label: {
                if post.kind == .finished { Label(post.closeLabel, systemImage: "checkmark") } else { Text(post.closeLabel) }
            }
            .buttonStyle(FlockButton(kind: post.kind == .finished ? .primary : .secondary))
            .help("Close this in #review")
            if !replyFirst {
                Button("Reply in thread") { model.threadPost = post.id }
                    .buttonStyle(FlockButton())
            }
            if !post.files.isEmpty {
                Button("Show changes") {
                    Task { model.changes = await Changes.load(for: post) }
                }
                .buttonStyle(FlockButton())
            }
            if let t {
                Button(t.live && t.host != .flock ? "Switch to it" : "Open in Terminal") { model.flash(Actions.openInTerminal(t)) }
                    .buttonStyle(FlockButton())
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder private var reactions: some View {
        if post.status == .approved {
            // Like a Slack reaction: click your own to take it back.
            Button { model.approve(post.id) } label: { pill }
                .buttonStyle(PressStyle())
                .help("Click to reopen")
                .accessibilityLabel("\(post.closedLabel). Reopen")
        } else if post.status == .changesRequested {
            pill
        }
    }

    /// Green for closed. "Sent back" and "Answered" are neutral: the agent has it, so nothing is waiting on you.
    private var pill: some View {
        let approved = post.status == .approved
        return HStack(spacing: 4) {
            Image(systemName: approved ? "checkmark.circle.fill" : "arrow.uturn.backward")
                .foregroundStyle(approved ? Palette.primary : Palette.muted)
            Text(approved ? post.closedLabel : (post.kind == .question ? "Answered" : "Sent back")).font(Typeface.lato(12, .bold))
        }
        .foregroundStyle(approved ? Palette.onPrimaryTint : Palette.text)
        .padding(.horizontal, 8)
        .frame(height: 24)
        .background(Capsule().fill(approved ? Palette.primaryTint : Palette.surfaceStrong))
        .overlay(Capsule().strokeBorder(approved ? Palette.primary.opacity(0.5) : Palette.ruleStrong, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private var footer: some View {
        Button { model.threadPost = post.id } label: {
            HStack(spacing: 8) {
                HStack(spacing: -4) {
                    if post.replies.contains(where: { !$0.fromAgent }) { Avatar(who: .you, size: 22) }
                    if post.replies.contains(where: \.fromAgent) { Avatar(who: .agent(post.provider), size: 22) }
                }
                Text("\(post.replies.count) \(post.replies.count == 1 ? "reply" : "replies")").font(Typeface.smallBold).foregroundStyle(Palette.link)
                if let last = post.replies.last {
                    Text("Last reply \(When.agoLong(last.at))").font(Typeface.lato(12)).foregroundStyle(Palette.muted)
                }
                if model.active[post.threadId] != nil, post.status == .changesRequested {
                    TypingDots()
                    Text("\(post.provider.name) is on it").font(Typeface.lato(12)).foregroundStyle(Palette.muted)
                }
            }
            .padding(4)
            .padding(.trailing, 8)
            .hoverFill(Palette.background)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.leading, -4)
    }
}

extension ReviewPost {
    /// What closing the post means for its kind: approving work, settling a question yourself, or letting a failure go.
    var closeLabel: String {
        switch kind {
        case .finished: "Approve"
        case .question: "Mark done"
        case .failed: "Dismiss"
        }
    }

    var closedLabel: String {
        switch kind {
        case .finished: "Approved"
        case .question: "Done"
        case .failed: "Dismissed"
        }
    }
}

/// The attachment: a left rule in the agent's colour, the task it was given, and what it touched.
struct Attachment: View {
    var post: ReviewPost
    var thread: AgentThread?
    var openDM: () -> Void
    @State private var showFiles = false

    /// Paths always shown; the rest sit behind "and N more".
    private static let inline = 3
    /// Past this many the expanded list stops, so a huge change doesn't make a huge card.
    private static let cap = 40

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(Palette.avatar(post.provider)).frame(width: 4)
            VStack(alignment: .leading, spacing: 6) {
                Button(action: openDM) {
                    HStack(spacing: 4) {
                        Text(post.title).font(Typeface.smallBold).foregroundStyle(Palette.link).lineLimit(1)
                        Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold)).foregroundStyle(Palette.link)
                    }
                }
                .buttonStyle(.plain)
                .help("Open the conversation")
                if !post.prompt.isEmpty {
                    Text("Asked: \(Monitor.cleanTitle(post.prompt))")
                        .font(Typeface.small).foregroundStyle(Palette.muted).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // Counts never wrap. When the branch won't fit beside them (the thread pane),
                // it drops to its own line, as on the web, rather than shrinking to "fix…ch".
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) { counts; branch }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 14) { counts }
                        branch
                    }
                }
                .font(Typeface.lato(12))
                .foregroundStyle(Palette.muted)
                .labelStyle(TightLabel())
                .accessibilityElement(children: .combine)
                if !post.files.isEmpty { files }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(10)
        .frame(maxWidth: 640, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Palette.rule, lineWidth: 1))
        .padding(.vertical, 2)
    }

    @ViewBuilder private var counts: some View {
        if !post.files.isEmpty {
            Label("\(post.files.count) \(post.files.count == 1 ? "file" : "files")", systemImage: "doc").fixedSize()
        }
        if post.commands > 0 { Label("\(post.commands) \(post.commands == 1 ? "command" : "commands")", systemImage: "terminal").fixedSize() }
        Label(Self.duration(post.ended.timeIntervalSince(post.started)), systemImage: "clock").fixedSize()
    }

    @ViewBuilder private var branch: some View {
        if let b = post.branch {
            Label(b, systemImage: "arrow.triangle.branch").lineLimit(1).truncationMode(.middle).help(b)
        }
    }

    private var files: some View {
        let rest = post.files.count - Self.inline
        let listed = showFiles ? post.files.prefix(Self.cap) : post.files.prefix(Self.inline)
        return VStack(alignment: .leading, spacing: 2) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(listed), id: \.self) { f in
                    Text(Self.relative(f, to: post.projectPath)).font(Typeface.mono).foregroundStyle(Palette.muted)
                        .lineLimit(1).truncationMode(.middle)
                }
                if showFiles, post.files.count > Self.cap {
                    Text("\(post.files.count - Self.cap) more not shown").font(Typeface.lato(12)).foregroundStyle(Palette.muted)
                }
            }
            .textSelection(.enabled)
            if rest > 0 {
                Button { showFiles.toggle() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                            .rotationEffect(.degrees(showFiles ? 90 : 0))
                        Text(showFiles ? "Show fewer" : "and \(rest) more")
                    }
                    .font(Typeface.lato(12, .bold))
                    .foregroundStyle(Palette.link)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
                .accessibilityLabel(showFiles ? "Show fewer files" : "and \(rest) more \(rest == 1 ? "file" : "files")")
                .accessibilityValue(showFiles ? "expanded" : "collapsed")
            }
        }
    }

    static func duration(_ s: TimeInterval) -> String {
        if s < 60 { return "under a minute" }
        let m = Int(s / 60)
        if m < 60 { return "\(m) min" }
        let h = m / 60
        return m % 60 == 0 ? "\(h) h" : "\(h) h \(m % 60) min"
    }

    static func relative(_ f: String, to root: String) -> String {
        f.hasPrefix(root + "/") ? String(f.dropFirst(root.count + 1)) : f.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }
}

struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.font(.system(size: 10))
            configuration.title
        }
    }
}

// MARK: #standup

struct StandupChannel: View {
    @Bindable var model: AppModel

    var body: some View {
        let posts = model.data.standups.sorted { $0.at < $1.at }
        VStack(spacing: 0) {
            ChannelHeader(name: "standup", detail: schedule) {
                Button { model.postStandupNow() } label: { Label("Post standup now", systemImage: "sunrise") }
                    .buttonStyle(FlockButton(compact: true))
            }
            if posts.isEmpty {
                EmptyState(symbol: "sunrise", title: "No standups yet",
                           detail: "Every agent reports what it finished, what it's on, and what it needs from you. The first one posts \(nextText).")
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        ForEach(DayGroup.make(posts, at: \.at)) { day in
                            Section {
                                DayRule().padding(.horizontal, 20)
                                ForEach(day.items) { p in
                                    StandupMessage(model: model, post: p)
                                }
                            } header: {
                                DayDivider(date: day.date).padding(.horizontal, 20)
                            }
                        }
                        Color.clear.frame(height: 12)
                    }
                }
                .bottomAnchored()
            }
        }
    }

    private var schedule: String {
        let s = model.settings.standup
        guard s.enabled else { return "Scheduled standups are off. Post one any time." }
        return "Every \(Self.daysText(s.days)) at \(Self.timeText(s.hour, s.minute)) · next \(nextText)"
    }

    private var nextText: String {
        guard let n = model.settings.standup.next(after: Date()) else { return "when you post one" }
        let cal = Calendar.current
        if cal.isDateInToday(n) { return "today at \(When.time(n))" }
        if cal.isDateInTomorrow(n) { return "tomorrow at \(When.time(n))" }
        return n.formatted(.dateTime.weekday(.wide)) + " at " + When.time(n)
    }

    static func timeText(_ h: Int, _ m: Int) -> String {
        var c = DateComponents()
        c.hour = h
        c.minute = m
        let d = Calendar.current.date(from: c) ?? Date()
        return When.time(d)
    }

    static func daysText(_ days: Set<Int>) -> String {
        if days == [2, 3, 4, 5, 6] { return "weekday" }
        if days.count == 7 { return "day" }
        let syms = Calendar.current.shortWeekdaySymbols
        return days.sorted().map { syms[$0 - 1] }.joined(separator: ", ")
    }
}

struct StandupMessage: View {
    var model: AppModel
    var post: StandupPost
    @State private var showQuiet = false

    var body: some View {
        let active = post.entries.filter { !$0.quiet }
        let quiet = post.entries.filter(\.quiet)
        MessageFrame(who: .standup, name: "Standup", tag: post.manual ? "ON DEMAND" : "APP", at: post.at, header: true) {
            VStack(alignment: .leading, spacing: 12) {
                Text(post.headline).font(Typeface.messageBold).foregroundStyle(Palette.text)
                Text("Since \(post.since.formatted(date: .abbreviated, time: .shortened))")
                    .font(Typeface.lato(12)).foregroundStyle(Palette.muted)
                    .padding(.top, -8)
                ForEach(active) { e in entry(e) }
                if !quiet.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Button { showQuiet.toggle() } label: {
                            Text("\(quiet.count) quiet: ").font(Typeface.smallBold) + Text(quiet.prefix(4).map(\.title).joined(separator: ", ") + (quiet.count > 4 ? "…" : "")).font(Typeface.small)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                        if showQuiet {
                            ForEach(quiet) { e in
                                Button { model.selection = .dm(e.threadId) } label: {
                                    HStack(spacing: 6) {
                                        Avatar(who: .agent(e.provider), size: 16)
                                        Text(e.title).foregroundStyle(Palette.link)
                                        Text("· \(e.project) · last active \(When.agoLong(e.lastActive))").foregroundStyle(Palette.muted)
                                    }
                                    .font(Typeface.small)
                                    .lineLimit(1)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
    }

    private func entry(_ e: StandupEntry) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Avatar(who: .agent(e.provider), size: 20).padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Button { model.selection = .dm(e.threadId) } label: {
                        Text(e.title).font(Typeface.messageBold).foregroundStyle(Palette.link).lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    Text("\(e.provider.name) · \(e.project)").font(Typeface.lato(12)).foregroundStyle(Palette.muted).lineLimit(1)
                }
                ForEach(Array(e.done.enumerated()), id: \.offset) { _, d in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Palette.primary)
                        Text(MarkdownText.inline(d)).font(Typeface.message).foregroundStyle(Palette.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if e.moreDone > 0 {
                    Text("and \(e.moreDone) more").font(Typeface.small).foregroundStyle(Palette.muted).padding(.leading, 16)
                }
                if e.files > 0 {
                    Text("\(e.files) \(e.files == 1 ? "file" : "files") changed").font(Typeface.lato(12)).foregroundStyle(Palette.muted).padding(.leading, 16)
                }
                if e.state == .working {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Circle().fill(Palette.presence).frame(width: 7, height: 7)
                        Text("Now: " + (e.activity ?? "working")).font(Typeface.small).foregroundStyle(Palette.text)
                    }
                }
                if let b = e.blocker {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: e.state == .failed ? "exclamationmark.triangle.fill" : "hand.raised.fill")
                            .font(.system(size: 10))
                        Text(b).fixedSize(horizontal: false, vertical: true)
                    }
                    .font(Typeface.small)
                    .foregroundStyle(e.state == .failed ? Palette.danger : Palette.onNeedsYou)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(e.state == .failed ? Palette.dangerTint : Palette.needsYou))
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

// MARK: Activity

struct ActivityView: View {
    @Bindable var model: AppModel

    var body: some View {
        let needs = model.attention
        let failed = model.visibleThreads.filter { $0.state == .failed && !model.data.muted.contains($0.id) }
        // Each thread shows up once: in its own section when it's asking or broken, otherwise as work to review.
        let elsewhere = Set((needs + failed).map(\.id))
        let open = model.openPosts.filter { !elsewhere.contains($0.threadId) }.sorted { $0.postedAt > $1.postedAt }
        let working = model.visibleThreads.filter { $0.state == .working }
        VStack(spacing: 0) {
            HStack {
                Text("Activity").font(Typeface.title).foregroundStyle(Palette.text).accessibilityAddTraits(.isHeader)
                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(height: Metrics.header + 6)
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.rule).frame(height: 1) }
            if needs.isEmpty && open.isEmpty && failed.isEmpty {
                EmptyState(symbol: "bell.slash", title: "Nothing needs you",
                           detail: working.isEmpty ? "No agent is waiting on an answer and every result has been reviewed."
                                                   : "\(working.count) \(working.count == 1 ? "agent is" : "agents are") working. You'll hear when one finishes or gets stuck.")
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if !needs.isEmpty {
                            group("Waiting on you", needs.count)
                            ForEach(needs) { t in
                                row(t: t, symbol: "hand.raised.fill", tint: Palette.needsYouRule, line: t.waitingFor ?? "Waiting for your answer") {
                                    model.selection = .dm(t.id)
                                }
                            }
                        }
                        if !open.isEmpty {
                            group("To review", open.count)
                            ForEach(open) { p in
                                row(provider: p.provider, title: p.headline, sub: "\(p.provider.name) · \(p.project)", at: p.postedAt,
                                    symbol: "checkmark.circle", tint: Palette.primary, line: p.summary) {
                                    model.selection = .review
                                    model.threadPost = p.id
                                }
                            }
                        }
                        if !failed.isEmpty {
                            group("Stopped on an error", failed.count)
                            ForEach(failed) { t in
                                row(t: t, symbol: "exclamationmark.triangle.fill", tint: Palette.danger, line: t.preview) {
                                    model.selection = .dm(t.id)
                                }
                            }
                        }
                    }
                    .padding(.bottom, 16)
                }
            }
        }
    }

    private func group(_ title: String, _ n: Int) -> some View {
        HStack(spacing: 6) {
            Text(title).font(Typeface.smallBold).foregroundStyle(Palette.text)
            Text("\(n)").font(Typeface.lato(12).monospacedDigit()).foregroundStyle(Palette.muted)
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 6)
        .accessibilityAddTraits(.isHeader)
    }

    private func row(t: AgentThread, symbol: String, tint: Color, line: String, open: @escaping () -> Void) -> some View {
        row(provider: t.provider, title: t.title, sub: "\(t.provider.name) · \(t.project)", at: t.updated, symbol: symbol, tint: tint, line: line, open: open)
    }

    private func row(provider: Provider, title: String, sub: String, at: Date, symbol: String, tint: Color, line: String,
                     open: @escaping () -> Void) -> some View {
        Button(action: open) {
            HStack(alignment: .top, spacing: 10) {
                Avatar(who: .agent(provider))
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(tint)
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(Palette.background))
                            .offset(x: 5, y: 5)
                    }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(title).font(Typeface.messageBold).foregroundStyle(Palette.text).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(When.agoLong(at)).font(Typeface.meta).foregroundStyle(Palette.muted)
                    }
                    Text(sub).font(Typeface.lato(12)).foregroundStyle(Palette.muted).lineLimit(1)
                    Text(line).font(Typeface.small).foregroundStyle(Palette.text).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
            .hoverFill()
        }
        .buttonStyle(.plain)
    }
}
