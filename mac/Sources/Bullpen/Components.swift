import AppKit
import BullpenCore
import SwiftUI

// MARK: Avatars

struct Avatar: View {
    enum Who: Hashable {
        case agent(Provider)
        case you
        case standup
    }

    var who: Who
    var size: CGFloat = Metrics.avatar

    var body: some View {
        RoundedRectangle(cornerRadius: size >= 28 ? 8 : 4, style: .continuous)
            .fill(fill)
            .frame(width: size, height: size)
            .overlay { glyph }
            .overlay(RoundedRectangle(cornerRadius: size >= 28 ? 8 : 4, style: .continuous).strokeBorder(Color.black.opacity(0.1), lineWidth: 1))
            .accessibilityHidden(true)
    }

    private var fill: Color {
        switch who {
        case .agent(let p): Palette.avatar(p)
        case .you: Palette.you
        case .standup: Palette.bot
        }
    }

    @ViewBuilder private var glyph: some View {
        switch who {
        case .agent(let p):
            Image(systemName: Self.symbol(p))
                .font(.system(size: size * 0.46, weight: .semibold))
                .foregroundStyle(Palette.onPrimary)
        case .you:
            Text(Self.initials)
                .font(Typeface.lato(size * 0.4, .black))
                .foregroundStyle(Palette.onPrimary)
        case .standup:
            Image(systemName: "sunrise.fill")
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(Palette.onPrimary)
        }
    }

    static func symbol(_ p: Provider) -> String {
        switch p {
        case .claude: "staroflife.fill"
        case .codex: "chevron.left.forwardslash.chevron.right"
        case .copilot: "airplane"
        }
    }

    static var initials: String {
        let parts = NSFullUserName().split(separator: " ").prefix(2)
        let s = parts.compactMap(\.first).map(String.init).joined()
        return s.isEmpty ? "Me" : s.uppercased()
    }

    static var yourName: String {
        let n = NSFullUserName()
        return n.isEmpty ? "You" : n
    }
}

/// Slack's presence, as DESIGN.md sets it: a filled green dot while the agent is working, a hollow ring otherwise.
/// Needing you and stopping on an error are red badges and words, never a dot colour. The dot is decorative:
/// whatever holds it says the state in words.
struct Presence: View {
    var state: AgentState
    var ring: Color = Palette.sidebar
    var size: CGFloat = 9
    var idle: Color = Palette.onSidebarDim

    var body: some View {
        ZStack {
            if state == .working {
                Circle().fill(Palette.presence)
            } else {
                Circle().strokeBorder(idle, lineWidth: 1.5)
            }
        }
        .frame(width: size, height: size)
        .background(Circle().fill(ring).padding(-2))
        .accessibilityHidden(true)
    }

    static func label(_ s: AgentState) -> String {
        switch s {
        case .working: "Working"
        case .needsYou: "Needs you"
        case .idle: "Idle"
        case .failed: "Stopped on an error"
        }
    }

    /// The state mid-sentence: "Copilot · docs · stopped on an error".
    static func words(_ s: AgentState) -> String { label(s).lowercased() }
}

/// The red mention badge: a count when an agent needs you, "!" when it stopped on an error.
struct Badge: View {
    var text: String
    var body: some View {
        Text(text)
            .font(Typeface.lato(12, .black).monospacedDigit())
            .foregroundStyle(Palette.onBadge)
            .padding(.horizontal, 6)
            .frame(minWidth: 20, minHeight: 18)
            .background(Capsule().fill(Palette.badge))
    }
}

struct CountBadge: View {
    var count: Int
    var body: some View {
        Badge(text: "\(count)").accessibilityLabel("\(count) waiting")
    }
}

struct ErrorBadge: View {
    var body: some View {
        Badge(text: "!").accessibilityLabel("Stopped on an error")
    }
}

enum Words {
    /// "1 needs you", "2 need you".
    static func needYou(_ n: Int) -> String { "\(n) \(n == 1 ? "needs" : "need") you" }
}

// MARK: Times

enum When {
    static func time(_ d: Date) -> String {
        d.formatted(date: .omitted, time: .shortened)
    }

    static func day(_ d: Date, now: Date = Date()) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Today" }
        if cal.isDateInYesterday(d) { return "Yesterday" }
        let sameYear = cal.component(.year, from: d) == cal.component(.year, from: now)
        let base = Date.FormatStyle.dateTime.weekday(.wide).month(.wide).day()
        return d.formatted(sameYear ? base : base.year())
    }

    /// "now", "4m", "2h", "3d": waits and ages in whole units, never ticking seconds.
    static func ago(_ d: Date, now: Date = Date()) -> String {
        let s = max(0, now.timeIntervalSince(d))
        if s < 60 { return "now" }
        if s < 3600 { return "\(Int(s / 60))m" }
        if s < 86400 { return "\(Int(s / 3600))h" }
        return "\(Int(s / 86400))d"
    }

    static func agoLong(_ d: Date, now: Date = Date()) -> String {
        let s = max(0, now.timeIntervalSince(d))
        if s < 60 { return "just now" }
        if s < 3600 { let m = Int(s / 60); return "\(m) min ago" }
        if s < 86400 { let h = Int(s / 3600); return "\(h) \(h == 1 ? "hour" : "hours") ago" }
        let dd = Int(s / 86400)
        return "\(dd) \(dd == 1 ? "day" : "days") ago"
    }
}

/// The day pill. Lists pin it as a section header so it sticks under the channel header while its day scrolls by.
/// The rule through it is `DayRule`, the first row of the section, so the line scrolls away instead of crossing messages.
struct DayDivider: View {
    var date: Date
    static let height: CGFloat = 42

    var body: some View {
        Text(When.day(date))
            .font(Typeface.lato(13, .bold))
            .foregroundStyle(Palette.text)
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(Capsule().fill(Palette.background))
            .overlay(Capsule().strokeBorder(Palette.rule, lineWidth: 1))
            .frame(maxWidth: .infinity)
            .frame(height: Self.height)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The line behind a day pill: no height of its own, drawn back up through the middle of the header above it.
struct DayRule: View {
    var body: some View {
        Rectangle().fill(Palette.rule).frame(height: 1)
            .frame(height: 0)
            .offset(y: -DayDivider.height / 2)
            .accessibilityHidden(true)
    }
}

/// Items split by calendar day, in order, for one pinned section per day.
struct DayGroup<Item>: Identifiable {
    var date: Date
    var items: [Item]
    var id: Date { date }

    static func make(_ items: [Item], at: (Item) -> Date) -> [DayGroup] {
        var out: [DayGroup] = []
        for it in items {
            let day = Calendar.current.startOfDay(for: at(it))
            if out.last?.date == day { out[out.count - 1].items.append(it) } else { out.append(DayGroup(date: day, items: [it])) }
        }
        return out
    }
}

// MARK: Markdown

/// Agents write Markdown. Blocks come from BullpenCore; inline styling from AttributedString.
struct MarkdownText: View {
    var text: String
    var limit: Int? = nil
    @State private var expanded = false

    var body: some View {
        let all = Markdown.blocks(text)
        let shown = (limit != nil && !expanded) ? Array(all.prefix(limit!)) : all
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(shown.enumerated()), id: \.offset) { _, b in
                block(b)
            }
            if let limit, all.count > limit {
                Button(expanded ? "Show less" : "Show more") { expanded.toggle() }
                    .buttonStyle(.plain)
                    .font(Typeface.smallBold)
                    .foregroundStyle(Palette.link)
            }
        }
        .textSelection(.enabled)
    }

    static func inline(_ s: String) -> AttributedString {
        var a = (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(s)
        for run in a.runs {
            if let intent = run.inlinePresentationIntent {
                if intent.contains(.code) {
                    a[run.range].font = Typeface.mono
                    a[run.range].backgroundColor = Palette.codeFill
                }
                if intent.contains(.stronglyEmphasized) { a[run.range].font = Typeface.messageBold }
                if intent.contains(.emphasized) { a[run.range].font = Typeface.lato(15, .italic) }
            }
            if run.link != nil { a[run.range].foregroundColor = Palette.link }
        }
        return a
    }

    @ViewBuilder private func block(_ b: Block) -> some View {
        switch b {
        case .heading(_, let s):
            Text(Self.inline(s)).font(Typeface.messageBold).foregroundStyle(Palette.text).padding(.top, 2)
        case .paragraph(let s):
            Text(Self.inline(s)).font(Typeface.message).foregroundStyle(Palette.text).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        case .bullets(let items):
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, it in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(it.checked == nil ? "•" : (it.checked! ? "☑︎" : "☐")).foregroundStyle(Palette.muted)
                        Text(Self.inline(it.text)).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, CGFloat(it.depth) * 18 + 4)
                }
            }
            .font(Typeface.message).foregroundStyle(Palette.text)
        case .numbered(let start, let items):
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, it in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(start + i).").monospacedDigit().foregroundStyle(Palette.muted)
                        Text(Self.inline(it.text)).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, CGFloat(it.depth) * 18 + 2)
                }
            }
            .font(Typeface.message).foregroundStyle(Palette.text)
        case .code(_, let s):
            ScrollView(.horizontal, showsIndicators: false) {
                Text(s).font(Typeface.mono).foregroundStyle(Palette.text).padding(10)
                    .fixedSize(horizontal: true, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Palette.codeFill))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Palette.rule, lineWidth: 1))
        case .quote(let s):
            HStack(spacing: 10) {
                Rectangle().fill(Palette.ruleStrong).frame(width: 4)
                Text(Self.inline(s)).font(Typeface.message).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
        case .rule:
            Rectangle().fill(Palette.rule).frame(height: 1).padding(.vertical, 4)
        case .table(let header, let rows):
            ScrollView(.horizontal, showsIndicators: false) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                    GridRow { ForEach(Array(header.enumerated()), id: \.offset) { _, h in Text(Self.inline(h)).font(Typeface.smallBold) } }
                    Divider()
                    ForEach(Array(rows.prefix(40).enumerated()), id: \.offset) { _, r in
                        GridRow { ForEach(Array(r.enumerated()), id: \.offset) { _, c in Text(Self.inline(c)).font(Typeface.small) } }
                    }
                }
                .foregroundStyle(Palette.text)
                .padding(10)
            }
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Palette.rule, lineWidth: 1))
        }
    }
}

// MARK: Small pieces

struct IconButton: View {
    var symbol: String
    var label: String
    var action: () -> Void
    var tint: Color = Palette.muted
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(hovering ? Palette.text : tint)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(hovering ? Palette.surface : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .help(label)
        .accessibilityLabel(label)
        .onHover { hovering = $0 }
    }
}

struct Toast: View {
    var text: String
    var body: some View {
        Text(text)
            .font(Typeface.smallBold)
            .foregroundStyle(Palette.onSelected)
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(Capsule().fill(Color(nsColor: NSColor(hex: 0x232123))))
            .shadow(color: Palette.shadow.opacity(0.18), radius: 8, y: 3)
            .transition(.opacity)
    }
}

/// "Edited 3 files, ran 5 commands": a stretch of agent work folded into one line that opens in place.
struct WorkLine: View {
    var steps: [Step]
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { open.toggle() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .rotationEffect(.degrees(open ? 90 : 0))
                    Text(Self.caption(steps))
                    if steps.contains(where: \.failed) {
                        Text("· \(steps.filter(\.failed).count) failed").foregroundStyle(Palette.danger)
                    }
                }
                .font(Typeface.small)
                .foregroundStyle(Palette.muted)
                .frame(minHeight: 22)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Self.caption(steps) + (open ? ", expanded" : ", collapsed"))
            if open {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { _, s in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: Self.symbol(s.kind)).frame(width: 14).foregroundStyle(s.failed ? Palette.danger : Palette.muted)
                            Text(s.label).foregroundStyle(Palette.text)
                            if let d = s.detail, d != s.path, d.count < 200 {
                                Text(d).font(Typeface.monoSmall).foregroundStyle(Palette.muted).lineLimit(1).truncationMode(.middle)
                            }
                        }
                        .font(Typeface.small)
                    }
                }
                .padding(.leading, 4)
                .padding(.vertical, 4)
                .overlay(alignment: .leading) { Rectangle().fill(Palette.rule).frame(width: 2).offset(x: -8) }
                .padding(.leading, 8)
                .textSelection(.enabled)
            }
        }
    }

    static func caption(_ steps: [Step]) -> String {
        let edits = Set(steps.filter { $0.kind == .edit }.compactMap { $0.path ?? $0.label })
        let runs = steps.filter { $0.kind == .run }.count
        let reads = steps.filter { $0.kind == .read || $0.kind == .search }.count
        let web = steps.filter { $0.kind == .web }.count
        let other = steps.count - steps.filter { [.edit, .run, .read, .search, .web].contains($0.kind) }.count
        var parts: [String] = []
        if !edits.isEmpty { parts.append(edits.count == 1 ? "Edited \(Steps.baseName(edits.first!))" : "Edited \(edits.count) files") }
        if runs > 0 { parts.append("ran \(runs) \(runs == 1 ? "command" : "commands")") }
        if reads > 0 { parts.append("read \(reads) \(reads == 1 ? "file" : "files")") }
        if web > 0 { parts.append("checked the web \(web == 1 ? "once" : "\(web) times")") }
        if other > 0 { parts.append("\(other) other \(other == 1 ? "step" : "steps")") }
        guard var s = parts.first else { return "Worked" }
        s = s.prefix(1).uppercased() + s.dropFirst()
        return ([s] + parts.dropFirst()).joined(separator: ", ")
    }

    static func symbol(_ k: Step.Kind) -> String {
        switch k {
        case .edit: "pencil"
        case .read: "doc.text"
        case .run: "terminal"
        case .search: "magnifyingglass"
        case .web: "globe"
        case .delegate: "person.2"
        case .ask: "questionmark.bubble"
        case .plan: "checklist"
        case .other: "circle.dotted"
        }
    }
}

/// Three dots that fade in turn, the Slack typing indicator. A fade only, so it holds under reduced motion.
struct TypingDots: View {
    @State private var phase = 0
    let timer = Timer.publish(every: 0.4, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<3) { i in
                Circle().fill(Palette.muted).frame(width: 5, height: 5).opacity(phase == i ? 1 : 0.35)
            }
        }
        .onReceive(timer) { _ in withAnimation(Motion.fast) { phase = (phase + 1) % 3 } }
        .accessibilityHidden(true)
    }
}

extension Steps {
    static func baseName(_ p: String) -> String { (p as NSString).lastPathComponent }
}
