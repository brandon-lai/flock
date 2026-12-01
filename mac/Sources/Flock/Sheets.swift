import AppKit
import FlockCore
import SwiftUI

// MARK: New message

/// "New message" is how you start an agent: pick who, where, and how much rope, then say what you want.
struct NewMessageSheet: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var provider: Provider = .claude
    @State private var folder = ""
    @State private var autonomy: Autonomy = .edits
    @State private var modelName = ""
    @State private var prompt = ""
    @FocusState private var promptFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("New message").font(Typeface.lato(20, .black)).foregroundStyle(Palette.text)
                Spacer()
                IconButton(symbol: "xmark", label: "Close") { dismiss() }
            }
            .padding(.bottom, 16)

            field("To") {
                HStack(spacing: 8) {
                    ForEach(Provider.allCases) { p in providerChoice(p) }
                }
            }
            field("In") {
                HStack(spacing: 8) {
                    Menu {
                        ForEach(recentFolders, id: \.self) { f in
                            Button(Self.pretty(f)) { folder = f }
                        }
                        if !recentFolders.isEmpty { Divider() }
                        Button("Choose a folder…") { choose() }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "folder")
                            Text(folder.isEmpty ? "Choose a project folder" : Self.pretty(folder)).lineLimit(1).truncationMode(.head)
                        }
                        .font(Typeface.small)
                    }
                    .menuStyle(.borderlessButton)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Palette.ruleStrong, lineWidth: 1))
                    .accessibilityLabel("Project folder: \(folder.isEmpty ? "none chosen" : Self.pretty(folder))")
                }
            }
            field("Permissions") {
                VStack(alignment: .leading, spacing: 4) {
                    Picker("Permissions", selection: $autonomy) {
                        ForEach(Autonomy.allCases) { a in Text(a.label).tag(a) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    Text(autonomy.detail).font(Typeface.lato(12)).foregroundStyle(Palette.muted)
                }
            }
            field("Model") {
                TextField("Default for \(provider.name)", text: $modelName)
                    .textFieldStyle(.roundedBorder)
                    .font(Typeface.small)
                    .accessibilityLabel("Model, optional")
            }
            Text("Message").font(Typeface.smallBold).foregroundStyle(Palette.text).padding(.top, 6).padding(.bottom, 6)
            ZStack(alignment: .topLeading) {
                if prompt.isEmpty {
                    Text("What should \(provider.name) do? Write it the way you'd brief a teammate.")
                        .font(Typeface.message).foregroundStyle(Palette.muted)
                        .padding(.horizontal, 13).padding(.vertical, 10)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $prompt)
                    .font(Typeface.message)
                    .scrollContentBackground(.hidden)
                    .focused($promptFocused)
                    .padding(.horizontal, 8).padding(.vertical, 10)
                    .accessibilityLabel("Message")
            }
            .frame(height: 140)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.background))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(promptFocused ? Palette.muted : Palette.ruleStrong, lineWidth: 1))

            // An empty message only disables Start; the placeholder already says what goes there.
            if let problem, !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !model.installed.contains(provider) || folder.isEmpty {
                Label(problem, systemImage: "exclamationmark.circle")
                    .font(Typeface.lato(12)).foregroundStyle(Palette.muted)
                    .padding(.top, 8)
            }
            HStack {
                Text("It runs in the background. Its replies show up in your DMs, and #review gets the result.")
                    .font(Typeface.lato(12)).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                Button("Cancel") { dismiss() }.buttonStyle(FlockButton()).keyboardShortcut(.cancelAction)
                Button("Start") { start() }
                    .buttonStyle(FlockButton(kind: .primary))
                    .disabled(problem != nil)
                    .keyboardShortcut(.return, modifiers: .command)
                    .help("⌘Return")
            }
            .padding(.top, 16)
        }
        .padding(24)
        .frame(width: 560)
        .background(Palette.background)
        .onAppear {
            model.refreshInstalled()
            let p = model.newPrefill
            provider = p?.provider ?? model.settings.defaultProvider
            if !model.installed.contains(provider), let first = Provider.allCases.first(where: model.installed.contains) { provider = first }
            folder = p?.folder ?? (recentFolders.first ?? "")
            autonomy = p?.autonomy ?? model.settings.defaultAutonomy
            modelName = p?.model.isEmpty == false ? p!.model : (model.settings.models[provider.rawValue] ?? "")
            prompt = p?.prompt ?? ""
            model.newPrefill = nil
            promptFocused = true
        }
        .onChange(of: provider) { _, p in modelName = model.settings.models[p.rawValue] ?? "" }
    }

    private var problem: String? {
        if !model.installed.contains(provider) { return "\(provider.name) isn't installed on this Mac." }
        if folder.isEmpty { return "Choose the folder it should work in." }
        if !FileManager.default.fileExists(atPath: folder) { return "That folder doesn't exist any more." }
        if prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Write what you want it to do." }
        return nil
    }

    private var recentFolders: [String] {
        var seen = Set<String>()
        return model.threads.sorted { $0.updated > $1.updated }.map(\.projectPath).filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(10).map { $0 }
    }

    private func providerChoice(_ p: Provider) -> some View {
        let ok = model.installed.contains(p)
        let on = provider == p
        return Button { provider = p } label: {
            HStack(spacing: 8) {
                Avatar(who: .agent(p), size: 22)
                VStack(alignment: .leading, spacing: 0) {
                    Text(p.name).font(Typeface.lato(13, .bold)).foregroundStyle(Palette.text)
                    Text(ok ? p.executable : "Not installed").font(Typeface.lato(11)).foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 44)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? Palette.surface : Palette.background))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(on ? Palette.selected : Palette.ruleStrong, lineWidth: on ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .disabled(!ok)
        .opacity(ok ? 1 : 0.5)
        .accessibilityLabel(p.name + (ok ? "" : ", not installed"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func field<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label).font(Typeface.smallBold).foregroundStyle(Palette.text).frame(width: 84, alignment: .leading)
            content()
        }
        .padding(.bottom, 12)
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        if !folder.isEmpty { panel.directoryURL = URL(fileURLWithPath: folder) }
        if panel.runModal() == .OK, let url = panel.url {
            var p = url.standardizedFileURL.path(percentEncoded: false)
            if p.count > 1, p.hasSuffix("/") { p.removeLast() }
            folder = p
        }
    }

    private func start() {
        guard problem == nil else { return }
        if !modelName.isEmpty { model.settings.models[provider.rawValue] = modelName }
        model.create(.init(provider: provider, folder: folder, autonomy: autonomy, model: modelName, prompt: prompt))
        dismiss()
    }

    static func pretty(_ path: String) -> String { path.replacingOccurrences(of: NSHomeDirectory(), with: "~") }
}

// MARK: Quick switcher

struct QuickSwitcher: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var index = 0
    @FocusState private var focused: Bool

    struct Hit: Identifiable {
        var id: String
        var dest: Destination
        var title: String
        var detail: String
        var who: Avatar.Who?
        var state: AgentState?
        var archived = false
    }

    var body: some View {
        let hits = results
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                TextField("Jump to a conversation or channel", text: $query)
                    .textFieldStyle(.plain)
                    .font(Typeface.lato(17))
                    .focused($focused)
                    .onSubmit { go(hits) }
                    .onKeyPress(.downArrow) { index = min(index + 1, max(hits.count - 1, 0)); return .handled }
                    .onKeyPress(.upArrow) { index = max(index - 1, 0); return .handled }
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.rule).frame(height: 1) }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if hits.isEmpty {
                            Text("Nothing matches \u{201C}\(query)\u{201D}.").font(Typeface.small).foregroundStyle(Palette.muted).padding(20)
                        }
                        ForEach(Array(hits.enumerated()), id: \.element.id) { i, h in
                            Button { index = i; go(hits) } label: { hitRow(h, on: i == index) }
                                .buttonStyle(.plain)
                                .id(i)
                        }
                    }
                    .padding(.vertical, 6)
                }
                .onChange(of: index) { _, i in proxy.scrollTo(i) }
            }
            .frame(height: 360)
            HStack(spacing: 14) {
                Text("↑↓ to move").font(Typeface.lato(11)).foregroundStyle(Palette.muted)
                Text("Return to open").font(Typeface.lato(11)).foregroundStyle(Palette.muted)
                Text("Esc to close").font(Typeface.lato(11)).foregroundStyle(Palette.muted)
                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(height: 30)
            .background(Palette.surface)
        }
        .frame(width: 560)
        .background(Palette.background)
        .onAppear { focused = true }
        .onChange(of: query) { _, _ in index = 0 }
        .onExitCommand { dismiss() }
    }

    private var results: [Hit] {
        let channels: [Hit] = [
            Hit(id: "#review", dest: .review, title: "review", detail: "\(model.openPosts.count) waiting for review"),
            Hit(id: "#standup", dest: .standup, title: "standup", detail: "Daily report"),
            Hit(id: "activity", dest: .activity, title: "Activity", detail: Words.needYou(model.attention.count)),
        ]
        let projects = model.projects.map { Hit(id: "#" + $0.path, dest: .project($0.path), title: $0.name, detail: NewMessageSheet.pretty($0.path)) }
        let dm = { (t: AgentThread) in
            let state = t.state == .idle ? "" : " · \(Presence.words(t.state))"
            return Hit(id: t.id, dest: .dm(t.id), title: t.title, detail: "\(t.provider.name) · \(t.project)\(state) · \(When.agoLong(t.updated))",
                       who: .agent(t.provider), state: t.state, archived: model.data.archived.contains(t.id))
        }
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else {
            // Nothing typed: where you're most likely headed. Agents waiting on you, then recent conversations, then the rest.
            let live = model.threads.filter { !model.data.archived.contains($0.id) }.sorted { $0.updated > $1.updated }
            let waiting = Set(model.attention.map(\.id))
            let ordered = live.filter { waiting.contains($0.id) } + live.filter { !waiting.contains($0.id) }
            // Capped so the channels stay in reach with a long history.
            return Array((ordered.prefix(30).map(dm) + channels + projects).prefix(40))
        }
        let all = channels + projects + model.threads.map(dm)
        let words = q.split(separator: " ")
        return all.filter { h in
            let hay = (h.title + " " + h.detail).lowercased()
            return words.allSatisfy { hay.contains($0) }
        }
        .sorted { a, b in
            let ap = a.title.lowercased().hasPrefix(q), bp = b.title.lowercased().hasPrefix(q)
            if ap != bp { return ap }
            return a.archived == b.archived ? false : !a.archived
        }
        .prefix(60).map { $0 }
    }

    private func hitRow(_ h: Hit, on: Bool) -> some View {
        HStack(spacing: 10) {
            if let who = h.who {
                Avatar(who: who, size: 22)
            } else {
                Image(systemName: h.dest == .activity ? "bell" : "number").font(.system(size: 13, weight: .bold)).frame(width: 22)
            }
            Text(h.title).font(Typeface.lato(15, .bold)).lineLimit(1)
            if h.state == .working { Presence(state: .working, ring: on ? Palette.selected : Palette.background, size: 8) }
            Text(h.detail + (h.archived ? " · archived" : "")).font(Typeface.lato(13)).lineLimit(1)
                .foregroundStyle(on ? Palette.onSelected.opacity(0.85) : Palette.muted)
            Spacer(minLength: 0)
        }
        .foregroundStyle(on ? Palette.onSelected : Palette.text)
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(on ? Palette.selected : Color.clear))
        .padding(.horizontal, 6)
        .contentShape(Rectangle())
    }

    private func go(_ hits: [Hit]) {
        guard hits.indices.contains(index) else { return }
        let h = hits[index]
        if h.archived { model.toggle(\.archived, h.id) }
        model.selection = h.dest
        dismiss()
    }
}

// MARK: Agent profile

struct AgentProfile: View {
    @Bindable var model: AppModel
    var id: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let t = model.thread(id) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 14) {
                    Avatar(who: .agent(t.provider), size: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t.title).font(Typeface.lato(20, .black)).foregroundStyle(Palette.text).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 6) {
                            Presence(state: t.state, ring: Palette.background, size: 9, idle: Palette.muted)
                            Text(status(t)).font(Typeface.small).foregroundStyle(Palette.text)
                        }
                    }
                    Spacer()
                    IconButton(symbol: "xmark", label: "Close") { dismiss() }
                }
                HStack(spacing: 8) {
                    Button(t.live && t.host != .flock ? "Switch to it" : "Open in Terminal") { model.flash(Actions.openInTerminal(t)) }
                        .buttonStyle(FlockButton(kind: .primary))
                    Button("Open in \(Actions.editorName)") { Actions.openInEditor(t.projectPath) }.buttonStyle(FlockButton())
                    Button("Message") { model.selection = .dm(t.id); dismiss() }.buttonStyle(FlockButton())
                    if model.active[t.id] != nil {
                        Button("Stop") { model.stop(t.id) }.buttonStyle(FlockButton(kind: .danger))
                    }
                }
                Rectangle().fill(Palette.rule).frame(height: 1)
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                    row("Agent", t.provider.name)
                    row("Project", t.project)
                    row("Folder", NewMessageSheet.pretty(t.cwd.isEmpty ? t.projectPath : t.cwd), copy: t.cwd)
                    if let b = t.branch { row("Branch", b) }
                    if let m = t.model ?? model.data.managed[t.id]?.model { row("Model", m) }
                    if let m = model.data.managed[t.id] { row("Permissions", m.autonomy.label) }
                    row("Started", t.created.formatted(date: .abbreviated, time: .shortened))
                    row("Last active", When.agoLong(t.updated))
                    if let tk = t.tokens { row("Context", "\(tk.formatted()) tokens") }
                    row("Session", t.sessionId, mono: true, copy: t.sessionId)
                    row("Resume", t.resumeCommand, mono: true, copy: t.resumeCommand)
                    if let path = t.transcript { row("Log", NewMessageSheet.pretty(path), mono: true, copy: path) }
                }
                Rectangle().fill(Palette.rule).frame(height: 1)
                HStack(spacing: 8) {
                    Toggle("Star", isOn: Binding(get: { model.data.starred.contains(t.id) }, set: { _ in model.toggle(\.starred, t.id) }))
                    Toggle("Mute notifications", isOn: Binding(get: { model.data.muted.contains(t.id) }, set: { _ in model.toggle(\.muted, t.id) }))
                    Spacer()
                    if let path = t.transcript {
                        Button("Show log in Finder") { Actions.reveal(path) }.buttonStyle(FlockButton(compact: true))
                    }
                    Button(model.data.archived.contains(t.id) ? "Unarchive" : "Archive") { model.toggle(\.archived, t.id); dismiss() }
                        .buttonStyle(FlockButton(compact: true))
                }
                .toggleStyle(.checkbox)
                .font(Typeface.small)
            }
            .padding(24)
            .frame(width: 520)
            .background(Palette.background)
        } else {
            EmptyState(symbol: "person.crop.circle.badge.questionmark", title: "Agent not found", detail: "Its session is gone.")
                .frame(width: 420, height: 240)
        }
    }

    private func status(_ t: AgentThread) -> String {
        switch t.state {
        case .working: return "Working" + (t.activity.map { " · \($0)" } ?? "")
        case .needsYou: return "Needs you" + (t.waitingFor.map { " · \($0)" } ?? "")
        case .failed: return "Stopped on an error"
        case .idle:
            switch (t.live, t.host) {
            case (true, .terminal): return "Idle · open in a terminal"
            case (true, .editor): return "Idle · open in an editor"
            default: return "Idle · last active \(When.agoLong(t.updated))"
            }
        }
    }

    private func row(_ k: String, _ v: String, mono: Bool = false, copy: String? = nil) -> some View {
        GridRow(alignment: .firstTextBaseline) {
            Text(k).font(Typeface.smallBold).foregroundStyle(Palette.muted)
            HStack(spacing: 4) {
                Text(v).font(mono ? Typeface.monoSmall : Typeface.small).foregroundStyle(Palette.text)
                    .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                if let copy {
                    Button { Actions.copy(copy); model.flash("Copied") } label: {
                        Image(systemName: "doc.on.doc").font(.system(size: 11)).foregroundStyle(Palette.muted)
                    }
                    .buttonStyle(.plain)
                    .help("Copy")
                    .accessibilityLabel("Copy \(k.lowercased())")
                }
            }
        }
    }
}

// MARK: Changes

struct ChangesView: View {
    var sheet: ChangesSheet
    var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let lines = sheet.text.split(separator: "\n", omittingEmptySubsequences: false)
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Changes").font(Typeface.lato(18, .black)).foregroundStyle(Palette.text)
                    Text("\(sheet.project) · \(sheet.title)").font(Typeface.lato(12)).foregroundStyle(Palette.muted).lineLimit(1)
                }
                Spacer()
                Button("Copy diff") { Actions.copy(sheet.text); model.flash("Copied") }.buttonStyle(FlockButton(compact: true))
                    .disabled(sheet.text.isEmpty)
                IconButton(symbol: "xmark", label: "Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20)
            .frame(height: 64)
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.rule).frame(height: 1) }
            if let note = sheet.note {
                Label(note, systemImage: "info.circle").font(Typeface.small).foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20).padding(.vertical, 10)
                    .background(Palette.surface)
            }
            if sheet.text.isEmpty {
                EmptyState(symbol: "doc.text.magnifyingglass", title: "No changes to show",
                           detail: "The files it touched match what's committed now.")
            } else {
                // Code doesn't wrap: long lines scroll sideways, and every row's tint spans at least the viewport.
                GeometryReader { geo in
                    ScrollView([.vertical, .horizontal]) {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                                let (fg, bg) = Self.colors(l)
                                Text(l.isEmpty ? " " : String(l).replacingOccurrences(of: "\t", with: "    "))
                                    .font(Typeface.mono)
                                    .foregroundStyle(fg)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .padding(.horizontal, 16)
                                    .frame(minWidth: geo.size.width, minHeight: 20, alignment: .leading)
                                    .background(bg)
                            }
                        }
                        .padding(.vertical, 8)
                        .frame(minWidth: geo.size.width, minHeight: geo.size.height, alignment: .topLeading)
                        .textSelection(.enabled)
                    }
                }
            }
        }
        .frame(width: 820, height: 620)
        .background(Palette.background)
    }

    static func colors(_ l: Substring) -> (Color, Color) {
        if l.hasPrefix("+++") || l.hasPrefix("---") || l.hasPrefix("diff ") || l.hasPrefix("index ") { return (Palette.muted, Palette.surface) }
        if l.hasPrefix("@@") { return (Palette.link, Palette.surface) }
        if l.hasPrefix("+") { return (Palette.added, Palette.addedTint) }
        if l.hasPrefix("-") { return (Palette.removed, Palette.removedTint) }
        return (Palette.text, Color.clear)
    }
}

// MARK: Settings

struct SettingsView: View {
    @Bindable var model: AppModel

    var body: some View {
        Form {
            Section {
                Toggle("Post a standup on a schedule", isOn: $model.settings.standup.enabled)
                DatePicker("Time", selection: standupTime, displayedComponents: .hourAndMinute)
                    .disabled(!model.settings.standup.enabled)
                LabeledContent("Days") {
                    HStack(spacing: 4) {
                        ForEach(1...7, id: \.self) { d in
                            let on = model.settings.standup.days.contains(d)
                            Button(Calendar.current.veryShortWeekdaySymbols[d - 1]) {
                                if on { model.settings.standup.days.remove(d) } else { model.settings.standup.days.insert(d) }
                            }
                            .buttonStyle(DayToggle(on: on))
                            .accessibilityLabel(Calendar.current.weekdaySymbols[d - 1])
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
                .disabled(!model.settings.standup.enabled)
            } header: {
                Text("Standup")
            } footer: {
                Text("Each agent reports what it finished since the last standup, what it's on now, and what it needs from you. If the Mac was asleep at standup time, it posts when you're back.")
            }

            Section("New agents") {
                Picker("Agent", selection: $model.settings.defaultProvider) {
                    ForEach(Provider.allCases) { p in Text(p.name).tag(p) }
                }
                Picker("Permissions", selection: $model.settings.defaultAutonomy) {
                    ForEach(Autonomy.allCases) { a in Text(a.label).tag(a) }
                }
                ForEach(Provider.allCases) { p in
                    TextField("\(p.name) model", text: Binding(get: { model.settings.models[p.rawValue] ?? "" },
                                                               set: { model.settings.models[p.rawValue] = $0.isEmpty ? nil : $0 }),
                              prompt: Text("CLI default"))
                }
            }

            Section {
                Toggle("Post when a chat-only turn finishes", isOn: $model.settings.reviewChats)
                Toggle("Rewrite long results with Apple Intelligence", isOn: $model.settings.refineSummaries)
                    .disabled(!Summarizer.available)
                Stepper("On first run, post results from the last \(model.settings.backfillHours) hours",
                        value: $model.settings.backfillHours, in: 0...168, step: 12)
            } header: {
                Text("#review")
            } footer: {
                Text(Summarizer.available
                     ? "Summaries are written on this Mac. Nothing leaves it."
                     : "Apple Intelligence isn't available on this Mac, so posts use the agent's own words.")
            }

            Section("Notifications") {
                Toggle("When an agent finishes", isOn: $model.settings.notifyFinished)
                Toggle("When an agent needs you", isOn: $model.settings.notifyNeedsYou)
            }

            Section {
                Stepper("Show sessions from the last \(model.settings.days) days", value: $model.settings.days, in: 1...90)
            } header: {
                Text("History")
            } footer: {
                Text("Flock reads session logs from ~/.claude, ~/.codex and ~/.copilot. It never changes them.")
            }
        }
        .formStyle(.grouped)
        .frame(width: 520, height: 620)
    }

    private var standupTime: Binding<Date> {
        Binding(get: {
            var c = DateComponents()
            c.hour = model.settings.standup.hour
            c.minute = model.settings.standup.minute
            return Calendar.current.date(from: c) ?? Date()
        }, set: { d in
            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
            model.settings.standup.hour = c.hour ?? 9
            model.settings.standup.minute = c.minute ?? 30
        })
    }
}

struct DayToggle: ButtonStyle {
    var on: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typeface.lato(12, .bold))
            .foregroundStyle(on ? Palette.onSelected : Palette.text)
            .frame(width: 26, height: 26)
            .background(Circle().fill(on ? Palette.selected : Palette.surface))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
    }
}
