import Foundation
import NaturalLanguage

// MARK: - Documents, results and queries

/// One thread as the search index sees it: the session, what the sidebar calls it, and its transcript.
public struct SearchDoc: Sendable {
    public var thread: AgentThread
    /// What the sidebar shows: the user's custom name, else `thread.title`.
    public var name: String
    public var items: [ChatItem]
    public var turns: [Turn]

    public init(thread: AgentThread, name: String, items: [ChatItem], turns: [Turn]) {
        self.thread = thread
        self.name = name
        self.items = items
        self.turns = turns
    }
}

public struct SearchHit: Codable, Sendable, Hashable, Identifiable {
    public enum Kind: String, Codable, Sendable { case agent, project, message, prompt, file, command }

    /// Stable, and unique within one result list.
    public var id: String
    public var kind: Kind
    public var threadId: String?
    public var projectPath: String?
    /// The `ChatItem` to scroll to (message and prompt hits).
    public var itemId: String?
    public var turnKey: String?
    /// The agent's name for agent and message hits; the project's name; a file path relative to the project; a command.
    public var title: String
    /// Highlight ranges in `title`, as `[utf16Offset, utf16Length]`.
    public var titleRanges: [[Int]]
    /// Where the hit lives, without a time ("Claude Code · flock"); the UI formats `at`.
    public var subtitle: String
    /// About 180 characters centred on the best match, whitespace collapsed, "…" where cut.
    public var snippet: String
    /// Highlight ranges in `snippet`, as `[utf16Offset, utf16Length]` (the UI is JavaScript).
    public var ranges: [[Int]]
    public var score: Double
    public var at: Date?
}

public struct SearchQuery: Sendable, Hashable {
    /// Lowercased, diacritic-folded free-text terms. A quoted phrase is one term, its words joined by a space.
    public var terms: [String]
    /// The terms that were quoted: matched exactly (no prefix or typo matching), and multi-word ones as a phrase.
    public var phrases: Set<String>
    /// `in:<name>`: prefix of the project's name or custom channel name (folded).
    public var project: String?
    /// `from:claude|codex|copilot` (also `cc`, `claude-code`, `gh`, …; unambiguous prefixes work).
    public var provider: Provider?
    /// `is:working|needs|waiting|idle|failed`.
    public var state: AgentState?
    /// `has:files`, `has:commands`.
    public var has: Set<String>

    public init(terms: [String] = [], phrases: Set<String> = [], project: String? = nil, provider: Provider? = nil,
                state: AgentState? = nil, has: Set<String> = []) {
        self.terms = terms
        self.phrases = phrases
        self.project = project
        self.provider = provider
        self.state = state
        self.has = has
    }

    /// No terms and no filters.
    public var isEmpty: Bool { terms.isEmpty && project == nil && provider == nil && state == nil && has.isEmpty }

    static let providers: [(String, Provider)] = [
        ("claude", .claude), ("cc", .claude), ("claude-code", .claude), ("claudecode", .claude), ("anthropic", .claude),
        ("codex", .codex), ("openai", .codex), ("gpt", .codex),
        ("copilot", .copilot), ("gh", .copilot), ("github", .copilot), ("github-copilot", .copilot), ("ghcp", .copilot),
    ]
    static let states: [(String, AgentState)] = [
        ("working", .working), ("busy", .working), ("running", .working), ("active", .working),
        ("needs", .needsYou), ("needsyou", .needsYou), ("needs-you", .needsYou), ("waiting", .needsYou), ("blocked", .needsYou),
        ("idle", .idle), ("done", .idle), ("stopped", .idle),
        ("failed", .failed), ("failing", .failed), ("error", .failed), ("errored", .failed), ("broken", .failed),
    ]
    static let hasValues: [(String, String)] = [
        ("files", "files"), ("file", "files"), ("edits", "files"), ("edit", "files"), ("changes", "files"), ("diff", "files"),
        ("commands", "commands"), ("command", "commands"), ("cmd", "commands"), ("cmds", "commands"), ("runs", "commands"),
        ("shell", "commands"),
    ]

    /// An exact alias, or a prefix that only one value answers to ("from:cl" is Claude; "from:co" is nothing yet).
    static func resolve<T: Equatable>(_ raw: String, _ table: [(String, T)]) -> T? {
        let v = raw.lowercased()
        guard !v.isEmpty else { return nil }
        if let hit = table.first(where: { $0.0 == v }) { return hit.1 }
        var found: T?
        for (alias, value) in table where alias.hasPrefix(v) {
            if let f = found, f != value { return nil }
            found = value
        }
        return found
    }

    static func isQuote(_ c: Character) -> Bool { c == "\"" || c == "“" || c == "”" }

    public static func parse(_ raw: String) -> SearchQuery {
        var q = SearchQuery()
        let chars = Array(raw)
        var i = 0

        func add(_ term: String, quoted: Bool) {
            guard !term.isEmpty, !q.terms.contains(term), q.terms.count < 16 else { return }
            q.terms.append(term)
            if quoted { q.phrases.insert(term) }
        }
        func readQuoted(from start: Int) -> (String, Int) {
            var j = start + 1
            while j < chars.count, !isQuote(chars[j]) { j += 1 }
            return (String(chars[min(start + 1, chars.count)..<j]), j + 1)
        }

        while i < chars.count {
            if chars[i].isWhitespace { i += 1; continue }
            if isQuote(chars[i]) {
                let (body, next) = readQuoted(from: i)
                let words = SearchTokenizer.words(body)
                if !words.isEmpty { add(words.joined(separator: " "), quoted: true) }
                i = next
                continue
            }
            var j = i
            while j < chars.count, !chars[j].isWhitespace, !isQuote(chars[j]) { j += 1 }
            let token = String(chars[i..<j])
            if let colon = token.firstIndex(of: ":") {
                let key = token[..<colon].lowercased()
                if ["in", "from", "is", "has"].contains(key) {
                    var value = String(token[token.index(after: colon)...])
                    if value.isEmpty, j < chars.count, isQuote(chars[j]) {
                        let (body, next) = readQuoted(from: j)
                        value = body
                        j = next
                    }
                    let v = value.trimmingCharacters(in: .whitespaces)
                    switch key {
                    case "in": if !v.isEmpty { q.project = SearchTokenizer.fold(v) }
                    case "from": if let p = resolve(v, providers) { q.provider = p }
                    case "is": if let s = resolve(v, states) { q.state = s }
                    default: if let h = resolve(v, hasValues) { q.has.insert(h) }
                    }
                    i = j
                    continue
                }
            }
            for w in SearchTokenizer.words(token) { add(w, quoted: false) }
            i = j
        }
        return q
    }
}

/// Incremental full-text index over every thread's name, project, transcript, files and commands.
///
/// Not thread-safe: the app confines each index to one serial queue, calling `update` whenever a thread's
/// transcript changes and `search` on every keystroke. That confinement is why it is `@unchecked Sendable`.
public final class SearchIndex: @unchecked Sendable {
    /// Re-rank the top message hits of queries of three or more words by sentence-embedding similarity,
    /// when the system has an English sentence embedding.
    public var semantic = true

    private var core = SearchCore()

    public init() {}

    /// (Re)indexes one thread. Items whose id and size haven't changed are kept, so repeated calls are cheap.
    public func update(_ doc: SearchDoc) { core.update(doc) }

    public func remove(threadId: String) { core.remove(threadId) }

    /// projectPath → display name (custom channel names), used for `in:` and for project hits.
    public func setProjectNames(_ names: [String: String]) { core.setProjectNames(names) }

    public func search(_ raw: String, now: Date = Date(), limit: Int = 40) -> [SearchHit] {
        core.search(raw, now: now, limit: limit, semantic: semantic)
    }

    /// Threads currently indexed.
    public var count: Int { core.slotOf.count }
}

// MARK: - Tokenizer

/// Lowercase, diacritic-insensitive words, plus the camelCase parts of identifiers ("KeychainMigration" also gives
/// "keychain" and "migration") and the joined form of snake/kebab-case ones ("keychain_migration" gives "keychainmigration").
enum SearchTokenizer {
    enum Kind { case word, part, compound }

    static let maxWord = 48
    static let maxToken = 64
    static let alnum = CharacterSet.alphanumerics

    @inline(__always) static func isDigit(_ b: UInt8) -> Bool { b &- 48 < 10 }
    @inline(__always) static func isUpper(_ b: UInt8) -> Bool { b &- 65 < 26 }
    @inline(__always) static func isLower(_ b: UInt8) -> Bool { b &- 97 < 26 }
    @inline(__always) static func isAlnum(_ b: UInt8) -> Bool { isDigit(b) || isUpper(b) || isLower(b) }
    @inline(__always) static func lower(_ b: UInt8) -> UInt8 { isUpper(b) ? b + 32 : b }

    static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).lowercased()
    }

    /// The plain words of `s`, normalized, for queries and phrase checks.
    static func words(_ s: String, min: Int = 1) -> [String] {
        var out: [String] = []
        var t = s
        t.withUTF8 { buf in
            scan(buf, min: min) { tok, _, _, kind in
                if kind == .word { out.append(String(decoding: tok, as: UTF8.self)) }
            }
        }
        return out
    }

    static func hash(_ b: UnsafeBufferPointer<UInt8>) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for x in b { h = (h ^ UInt64(x)) &* 0x100_0000_01b3 }
        return h
    }

    static func hash(_ s: String) -> UInt64 {
        var t = s
        return t.withUTF8 { hash($0) }
    }

    /// The characters a token contains, as bits: the cheap filter in front of edit distance.
    static func mask(_ b: UnsafeBufferPointer<UInt8>) -> UInt64 {
        var m: UInt64 = 0
        for x in b {
            let bit: UInt64 = isLower(x) ? UInt64(x - 97) : isDigit(x) ? UInt64(x - 48 + 26) : UInt64(36 + Int(x) % 28)
            m |= 1 << bit
        }
        return m
    }

    /// Calls `emit(normalized, start, end, kind)` for every token in `buf`; `start` and `end` are UTF-8 offsets.
    /// The normalized bytes are only valid during the call.
    static func scan(_ buf: UnsafeBufferPointer<UInt8>, min: Int = 2,
                     _ emit: (UnsafeBufferPointer<UInt8>, Int, Int, Kind) -> Void) {
        let n = buf.count
        guard n > 0 else { return }
        withUnsafeTemporaryAllocation(of: UInt8.self, capacity: maxToken) { w in
            withUnsafeTemporaryAllocation(of: UInt8.self, capacity: maxToken) { c in
                var cLen = 0, cParts = 0, cStart = 0, cEnd = -1

                func flush() {
                    if cParts >= 2, cLen >= 2, cLen <= maxToken {
                        emit(UnsafeBufferPointer(rebasing: c[0..<cLen]), cStart, cEnd, .compound)
                    }
                    cParts = 0
                    cLen = 0
                }

                func emitLower(_ a: Int, _ b: Int, _ kind: Kind) {
                    for k in a..<b { w[k - a] = lower(buf[k]) }
                    emit(UnsafeBufferPointer(rebasing: w[0..<(b - a)]), a, b, kind)
                }

                func asciiWord(_ s: Int, _ e: Int) {
                    let len = e - s
                    guard len >= min, len <= maxWord else { return }
                    emitLower(s, e, .word)
                    guard len >= 4 else { return }
                    var ps = s
                    var split = false
                    var k = s + 1
                    while k < e {
                        let p = buf[k - 1], x = buf[k]
                        if isUpper(x), isLower(p) || isDigit(p) || (isUpper(p) && k + 1 < e && isLower(buf[k + 1])) {
                            if k - ps >= 2 { emitLower(ps, k, .part) }
                            ps = k
                            split = true
                        }
                        k += 1
                    }
                    if split, e - ps >= 2 { emitLower(ps, e, .part) }
                }

                // A run holding non-ASCII bytes: split on Unicode alphanumerics and fold each word.
                func unicodeRun(_ s: Int, _ e: Int) {
                    let str = String(decoding: UnsafeBufferPointer(rebasing: buf[s..<e]), as: UTF8.self)
                    var off = s
                    var ws = -1
                    var ascii = true
                    var scalars = String.UnicodeScalarView()
                    func finish(_ we: Int) {
                        if ascii {
                            asciiWord(ws, we)
                        } else {
                            var f = fold(String(scalars))
                            f.withUTF8 { fb in
                                if fb.count >= Swift.max(min, 1), fb.count <= maxToken {
                                    emit(fb, ws, we, .word)
                                }
                            }
                        }
                        ws = -1
                        ascii = true
                        scalars = String.UnicodeScalarView()
                    }
                    for sc in str.unicodeScalars {
                        let v = sc.value
                        let len = v < 0x80 ? 1 : v < 0x800 ? 2 : v < 0x10000 ? 3 : 4
                        if alnum.contains(sc) {
                            if ws < 0 { ws = off }
                            if v >= 0x80 { ascii = false }
                            scalars.append(sc)
                        } else if ws >= 0 {
                            finish(off)
                        }
                        off += len
                    }
                    if ws >= 0 { finish(off) }
                }

                var i = 0
                while i < n {
                    let b = buf[i]
                    if b < 0x80, !isAlnum(b) {
                        // "_" and "-" between two words keep a compound going.
                        if !((b == 95 || b == 45) && cParts > 0 && i == cEnd && i + 1 < n && isAlnum(buf[i + 1])) { flush() }
                        i += 1
                        continue
                    }
                    let s = i
                    var ascii = true
                    while i < n {
                        let x = buf[i]
                        if x >= 0x80 { ascii = false } else if !isAlnum(x) { break }
                        i += 1
                    }
                    if !ascii {
                        flush()
                        unicodeRun(s, i)
                        continue
                    }
                    if !(cParts > 0 && s == cEnd + 1) {
                        flush()
                        cStart = s
                    }
                    let len = i - s
                    if cLen + len <= maxToken {
                        for k in 0..<len { c[cLen + k] = lower(buf[s + k]) }
                        cLen += len
                    } else {
                        cLen = maxToken + 1
                    }
                    cParts += 1
                    cEnd = i
                    asciiWord(s, i)
                }
                flush()
            }
        }
    }

    /// Optimal-string-alignment (Damerau–Levenshtein) distance, or `k + 1` once it must exceed `k`.
    static func distance(_ a: UnsafeBufferPointer<UInt8>, _ b: UnsafeBufferPointer<UInt8>, _ k: Int) -> Int {
        let n = a.count, m = b.count
        if abs(n - m) > k { return k + 1 }
        if n == 0 || m == 0 { return Swift.max(n, m) }
        return withUnsafeTemporaryAllocation(of: Int.self, capacity: 3 * (m + 1)) { rows in
            var p2 = 0, p1 = m + 1, cur = 2 * (m + 1)
            for j in 0...m { rows[p1 + j] = j }
            for i in 1...n {
                rows[cur] = i
                var rowMin = i
                for j in 1...m {
                    let cost = a[i - 1] == b[j - 1] ? 0 : 1
                    var v = Swift.min(rows[p1 + j] + 1, rows[cur + j - 1] + 1, rows[p1 + j - 1] + cost)
                    if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] { v = Swift.min(v, rows[p2 + j - 2] + 1) }
                    rows[cur + j] = v
                    rowMin = Swift.min(rowMin, v)
                }
                if rowMin > k { return k + 1 }
                (p2, p1, cur) = (p1, cur, p2)
            }
            return Swift.min(rows[p1 + m], k + 1)
        }
    }
}

// MARK: - Index internals

private enum SearchUnitKind: UInt8 { case thread, item, file, command, project }

private enum SearchField: UInt32 {
    case name, title, project, branch, model, prompt, final, text, note, label, detail, fileName, fileDir, command, projectName

    static let weights: [Float] = [12, 10, 7, 4, 2, 5, 4, 3, 1.5, 2, 1.5, 4, 2, 3, 7]
}

private struct ItemSignature: Equatable {
    var kind: ChatItem.Kind
    var at: Date
    var length: Int
    var steps: Int
    var stepBytes: Int
    var final: Bool
    var turn: String?

    init(_ item: ChatItem) {
        kind = item.kind
        at = item.at
        length = item.text.utf8.count
        steps = item.steps.count
        stepBytes = item.steps.reduce(0) { $0 + $1.label.utf8.count + ($1.detail?.utf8.count ?? 0) }
        final = item.final
        turn = item.turn
    }
}

private struct FileRef {
    var path: String
    var rel: String
    var turn: String?
    var at: Date
}

private struct CommandRef {
    var text: String
    var turn: String?
    var at: Date
}

private final class SearchThreadEntry {
    let slot: Int32
    var doc: SearchDoc
    var projectName: String
    var metaSignature = ""
    var metaUnit: Int32 = -1
    var items: [String: (sig: ItemSignature, unit: Int32)] = [:]
    var files: [FileRef] = []
    var fileUnits: [String: Int32] = [:]
    var commands: [CommandRef] = []
    var commandUnits: [String: Int32] = [:]
    var turnsWithFiles: Set<String> = []
    var turnsWithCommands: Set<String> = []
    var prompts: [String: String] = [:]

    init(slot: Int32, doc: SearchDoc, projectName: String) {
        self.slot = slot
        self.doc = doc
        self.projectName = projectName
    }

    var hasFiles: Bool { !files.isEmpty }
    var hasCommands: Bool { !commands.isEmpty }
}

private final class SearchProjectEntry {
    let slot: Int32
    let path: String
    var folder: String
    var display: String
    var threads = 0
    var unit: Int32 = -1
    var signature = ""

    init(slot: Int32, path: String, folder: String) {
        self.slot = slot
        self.path = path
        self.folder = folder
        self.display = folder
    }
}

/// A query term, normalized, with what it takes to match it.
private struct SearchTerm {
    var text: String
    var words: [[UInt8]]
    var quoted: Bool
    var optional = false
    /// A single character: only matches the start of a name.
    var initial: Bool
    var mask: UInt64
    /// Typo budget.
    var k: Int

    init(_ text: String, quoted: Bool) {
        self.text = text
        self.words = text.split(separator: " ").map { Array($0.utf8) }
        self.quoted = quoted
        let len = words.first?.count ?? 0
        self.initial = !quoted && words.count == 1 && len < 2
        self.mask = words.first.map { w in w.withUnsafeBufferPointer(SearchTokenizer.mask) } ?? 0
        self.k = quoted || words.count != 1 ? 0 : len >= 8 ? 2 : len >= 4 ? 1 : 0
    }

    var phrase: Bool { words.count > 1 }

    static func equal(_ t: UnsafeBufferPointer<UInt8>, _ w: [UInt8]) -> Bool {
        guard t.count == w.count else { return false }
        for i in 0..<w.count where t[i] != w[i] { return false }
        return true
    }

    static func prefix(_ t: UnsafeBufferPointer<UInt8>, _ w: [UInt8]) -> Bool {
        guard t.count > w.count else { return false }
        for i in 0..<w.count where t[i] != w[i] { return false }
        return true
    }

    /// How well one normalized token answers this term: 1 exact, 0.6–0.9 prefix, 0.55/0.4 one/two typos, 0 not at all.
    func quality(_ t: UnsafeBufferPointer<UInt8>) -> Float {
        if phrase {
            for (i, w) in words.enumerated() {
                if Self.equal(t, w) { return 1 }
                if i == words.count - 1, w.count >= 2, Self.prefix(t, w) { return 0.8 }
            }
            return 0
        }
        let w = words[0]
        if Self.equal(t, w) { return 1 }
        if quoted { return 0 }
        if initial { return Self.prefix(t, w) ? 0.5 : 0 }
        if w.count >= 2, Self.prefix(t, w) { return 0.6 + 0.3 * Float(w.count) / Float(t.count) }
        if k > 0, abs(t.count - w.count) <= k {
            let tm = SearchTokenizer.mask(t)
            guard (mask & ~tm).nonzeroBitCount <= k, (tm & ~mask).nonzeroBitCount <= k else { return 0 }
            let d = w.withUnsafeBufferPointer { SearchTokenizer.distance($0, t, k) }
            if d <= k { return d == 1 ? 0.55 : 0.4 }
        }
        return 0
    }
}

private struct Pending {
    var kind: SearchHit.Kind
    var score: Float
    var at: Date
    var slot: Int32
    /// The unit behind a content hit, the best content unit behind an agent hit, or -1.
    var unit: Int32
    var metaMatched = false
    var projectSlot: Int32 = -1
}

private enum Semantic {
    static let model: NLEmbedding? = NLEmbedding.sentenceEmbedding(for: .english)

    static func vector(_ s: String) -> [Float]? {
        guard let m = model, let v = m.vector(for: s), !v.isEmpty else { return nil }
        var norm: Double = 0
        for x in v { norm += x * x }
        let n = norm.squareRoot()
        guard n > 0 else { return nil }
        return v.map { Float($0 / n) }
    }

    static func cosine(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count else { return 0 }
        var s: Float = 0
        for i in 0..<a.count { s += a[i] * b[i] }
        return s
    }
}

private let stopwords: Set<String> = [
    "a", "an", "the", "and", "or", "of", "to", "in", "on", "for", "with", "is", "it", "at", "by", "be", "this", "that",
    "from", "as", "are", "was", "were", "i", "me", "my", "we", "our", "you", "your", "do", "did", "does", "how", "what",
    "why", "where", "when", "which", "who", "can", "about", "into", "its", "so", "if", "then", "there", "these", "those",
]

private struct SearchCore {
    // Vocabulary: every distinct token once, its bytes in `arena`.
    var tokenIds: [UInt64: Int32] = [:]
    var arena: [UInt8] = []
    var tokStart: [Int32] = []
    var tokLen: [UInt8] = []
    var tokMask: [UInt64] = []
    /// Token ids by their first two bytes, for prefix lookups.
    var byPrefix: [[Int32]] = Array(repeating: [], count: 65536)
    /// Token ids by length, for typo lookups.
    var byLength: [[Int32]] = Array(repeating: [], count: SearchTokenizer.maxToken + 1)
    /// Token id → `unit << 4 | field`, one entry per unit and field.
    var postings: [[UInt32]] = []
    /// The same, without transcript items: names, paths, commands and projects only.
    var namePostings: [[UInt32]] = []
    var lastUnit: [Int32] = []
    var lastFields: [UInt16] = []

    // Units: the things a token can be found in (a thread's names, an item, a file, a command, a project).
    var unitKind: [SearchUnitKind] = []
    var unitSlot: [Int32] = []
    var unitRef: [Int32] = []
    var unitAlive: [Bool] = []
    var unitEntries: [Int32] = []
    /// When an item unit was said, so ranking needn't touch the transcript.
    var unitAt: [Double] = []
    var liveEntries = 0
    var deadEntries = 0

    var slots: [SearchThreadEntry?] = []
    var slotOf: [String: Int32] = [:]
    var freeSlots: [Int32] = []
    var projectNames: [String: String] = [:]
    var projects: [String: SearchProjectEntry] = [:]
    var projectSlots: [SearchProjectEntry?] = []

    var bestScratch: [Float] = []
    var maskScratch: [UInt16] = []
    var totalScratch: [Float] = []
    var phraseScratch: [UInt8] = []
    var embeddings: [Int32: [Float]] = [:]
    var queryVector: (text: String, vector: [Float]?)?

    // MARK: Indexing

    mutating func intern(_ b: UnsafeBufferPointer<UInt8>) -> Int {
        let h = SearchTokenizer.hash(b)
        if let id = tokenIds[h] { return Int(id) }
        let id = tokLen.count
        tokenIds[h] = Int32(id)
        tokStart.append(Int32(arena.count))
        arena.append(contentsOf: b)
        tokLen.append(UInt8(b.count))
        tokMask.append(SearchTokenizer.mask(b))
        byPrefix[Int(b[0]) << 8 | Int(b[1])].append(Int32(id))
        byLength[b.count].append(Int32(id))
        postings.append([])
        namePostings.append([])
        lastUnit.append(-1)
        lastFields.append(0)
        return id
    }

    mutating func newUnit(_ kind: SearchUnitKind, slot: Int32, ref: Int, at: Date? = nil) -> Int32 {
        let u = Int32(unitKind.count)
        unitAt.append(at?.timeIntervalSinceReferenceDate ?? 0)
        unitKind.append(kind)
        unitSlot.append(slot)
        unitRef.append(Int32(ref))
        unitAlive.append(true)
        unitEntries.append(0)
        return u
    }

    mutating func kill(_ u: Int32) {
        guard u >= 0, unitAlive[Int(u)] else { return }
        unitAlive[Int(u)] = false
        let n = Int(unitEntries[Int(u)])
        liveEntries -= n
        deadEntries += n
        embeddings[u] = nil
    }

    mutating func add(_ text: String, _ field: SearchField, _ u: Int32) {
        guard !text.isEmpty else { return }
        var t = text.utf8.count > 100_000 ? String(decoding: text.utf8.prefix(100_000), as: UTF8.self) : text
        var added: Int32 = 0
        let bit = UInt16(1) << UInt16(field.rawValue)
        let entry = UInt32(u) << 4 | field.rawValue
        let isName = unitKind[Int(u)] != .item
        t.withUTF8 { buf in
            SearchTokenizer.scan(buf) { tok, _, _, _ in
                let id = intern(tok)
                if lastUnit[id] != u {
                    lastUnit[id] = u
                    lastFields[id] = 0
                }
                if lastFields[id] & bit == 0 {
                    lastFields[id] |= bit
                    postings[id].append(entry)
                    if isName { namePostings[id].append(entry) }
                    added += 1
                }
            }
        }
        unitEntries[Int(u)] += added
        liveEntries += Int(added)
    }

    mutating func update(_ doc: SearchDoc) {
        let id = doc.thread.id
        let path = doc.thread.projectPath
        let entry: SearchThreadEntry
        var oldProject: String?
        if let s = slotOf[id], let e = slots[Int(s)] {
            entry = e
            oldProject = e.doc.thread.projectPath
            entry.doc = doc
        } else {
            let slot: Int32
            if let f = freeSlots.popLast() { slot = f } else { slot = Int32(slots.count); slots.append(nil) }
            entry = SearchThreadEntry(slot: slot, doc: doc, projectName: doc.thread.project)
            slots[Int(slot)] = entry
            slotOf[id] = slot
        }
        entry.projectName = projectNames[path] ?? doc.thread.project
        indexMeta(entry)
        indexItems(entry)
        indexFilesAndCommands(entry)
        if oldProject != path {
            if let old = oldProject { releaseProject(old) }
            retainProject(path, folder: doc.thread.project)
        } else if let p = projects[path], p.folder != doc.thread.project {
            p.folder = doc.thread.project
            syncProject(p)
        }
        compactIfNeeded()
    }

    mutating func remove(_ threadId: String) {
        guard let s = slotOf.removeValue(forKey: threadId), let e = slots[Int(s)] else { return }
        kill(e.metaUnit)
        for (_, v) in e.items { kill(v.unit) }
        for (_, u) in e.fileUnits { kill(u) }
        for (_, u) in e.commandUnits { kill(u) }
        releaseProject(e.doc.thread.projectPath)
        slots[Int(s)] = nil
        freeSlots.append(s)
        compactIfNeeded()
    }

    mutating func setProjectNames(_ names: [String: String]) {
        let old = projectNames
        projectNames = names
        let changed = Set(old.keys).union(names.keys).filter { old[$0] != names[$0] }
        guard !changed.isEmpty else { return }
        for path in changed { if let p = projects[path] { syncProject(p) } }
        for case let e? in slots where changed.contains(e.doc.thread.projectPath) {
            e.projectName = names[e.doc.thread.projectPath] ?? e.doc.thread.project
            indexMeta(e)
        }
    }

    mutating func indexMeta(_ e: SearchThreadEntry) {
        let t = e.doc.thread
        let sig = [e.doc.name, t.title, e.projectName, t.project, t.branch ?? "", t.model ?? ""].joined(separator: "\u{1}")
        guard sig != e.metaSignature || e.metaUnit < 0 else { return }
        kill(e.metaUnit)
        let u = newUnit(.thread, slot: e.slot, ref: 0)
        let name = e.doc.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty, name != t.title { add(name, .name, u) }
        add(t.title, .title, u)
        add(e.projectName, .project, u)
        if t.project != e.projectName { add(t.project, .project, u) }
        if let b = t.branch { add(b, .branch, u) }
        if let m = t.model { add(m, .model, u) }
        e.metaUnit = u
        e.metaSignature = sig
    }

    mutating func indexItems(_ e: SearchThreadEntry) {
        var next: [String: (sig: ItemSignature, unit: Int32)] = [:]
        next.reserveCapacity(e.doc.items.count)
        for (idx, item) in e.doc.items.enumerated() {
            var key = item.id
            if next[key] != nil { key += "#\(idx)" }
            let sig = ItemSignature(item)
            if let old = e.items.removeValue(forKey: key) {
                if old.sig == sig {
                    unitRef[Int(old.unit)] = Int32(idx)
                    next[key] = old
                    continue
                }
                kill(old.unit)
            }
            next[key] = (sig, indexItem(item, idx, e.slot))
        }
        for (_, old) in e.items { kill(old.unit) }
        e.items = next
    }

    mutating func indexItem(_ item: ChatItem, _ idx: Int, _ slot: Int32) -> Int32 {
        let u = newUnit(.item, slot: slot, ref: idx, at: item.at)
        switch item.kind {
        case .user: add(item.text, .prompt, u)
        case .agent: add(item.text, item.final ? .final : .text, u)
        case .note: add(item.text, .note, u)
        case .work:
            add(item.text, .text, u)
            for st in item.steps {
                add(st.label, .label, u)
                if let d = st.detail, [.search, .web, .delegate, .plan].contains(st.kind) { add(d, .detail, u) }
            }
        }
        return u
    }

    static func relative(_ path: String, to root: String) -> String {
        if !root.isEmpty, path.hasPrefix(root + "/") { return String(path.dropFirst(root.count + 1)) }
        let home = NSHomeDirectory()
        if path.hasPrefix(home + "/") { return "~" + path.dropFirst(home.count) }
        return path
    }

    mutating func indexFilesAndCommands(_ e: SearchThreadEntry) {
        let doc = e.doc
        var files: [FileRef] = []
        var fileAt: [String: Int] = [:]
        var commands: [CommandRef] = []
        var commandAt: [String: Int] = [:]
        e.turnsWithFiles = []
        e.turnsWithCommands = []
        e.prompts = [:]

        func addFile(_ path: String, _ turn: String?, _ at: Date) {
            guard !path.isEmpty else { return }
            if let t = turn { e.turnsWithFiles.insert(t) }
            if let i = fileAt[path] {
                if at > files[i].at { files[i].at = at; files[i].turn = turn ?? files[i].turn }
            } else {
                fileAt[path] = files.count
                files.append(FileRef(path: path, rel: Self.relative(path, to: doc.thread.projectPath), turn: turn, at: at))
            }
        }
        func addCommand(_ raw: String, _ turn: String?, _ at: Date) {
            let c = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !c.isEmpty else { return }
            if let t = turn { e.turnsWithCommands.insert(t) }
            if let i = commandAt[c] {
                if at > commands[i].at { commands[i].at = at; commands[i].turn = turn ?? commands[i].turn }
            } else {
                commandAt[c] = commands.count
                commands.append(CommandRef(text: c, turn: turn, at: at))
            }
        }

        for t in doc.turns {
            let at = t.ended ?? t.started
            e.prompts[t.key] = t.prompt
            for f in t.files { addFile(f, t.key, at) }
            for c in t.commands { addCommand(c, t.key, at) }
        }
        for item in doc.items where item.kind == .work {
            for st in item.steps {
                if st.kind == .edit, let p = st.path { addFile(p, item.turn, item.at) }
                if st.kind == .run, let d = st.detail { addCommand(d, item.turn, item.at) }
            }
        }

        var nextFiles: [String: Int32] = [:]
        for (i, f) in files.enumerated() {
            let key = f.path + "\u{1}" + f.rel
            if let u = e.fileUnits.removeValue(forKey: key) {
                unitRef[Int(u)] = Int32(i)
                nextFiles[key] = u
            } else {
                let u = newUnit(.file, slot: e.slot, ref: i)
                let name = (f.rel as NSString).lastPathComponent
                add(name, .fileName, u)
                add(String(f.rel.dropLast(name.count)), .fileDir, u)
                nextFiles[key] = u
            }
        }
        for (_, u) in e.fileUnits { kill(u) }
        e.fileUnits = nextFiles
        e.files = files

        var nextCommands: [String: Int32] = [:]
        for (i, c) in commands.enumerated() {
            if let u = e.commandUnits.removeValue(forKey: c.text) {
                unitRef[Int(u)] = Int32(i)
                nextCommands[c.text] = u
            } else {
                let u = newUnit(.command, slot: e.slot, ref: i)
                add(c.text.utf8.count > 4000 ? String(decoding: c.text.utf8.prefix(4000), as: UTF8.self) : c.text, .command, u)
                nextCommands[c.text] = u
            }
        }
        for (_, u) in e.commandUnits { kill(u) }
        e.commandUnits = nextCommands
        e.commands = commands
    }

    mutating func retainProject(_ path: String, folder: String) {
        let p: SearchProjectEntry
        if let existing = projects[path] {
            p = existing
        } else {
            p = SearchProjectEntry(slot: Int32(projectSlots.count), path: path, folder: folder)
            projectSlots.append(p)
            projects[path] = p
        }
        p.threads += 1
        p.folder = folder
        syncProject(p)
    }

    mutating func releaseProject(_ path: String) {
        guard let p = projects[path] else { return }
        p.threads -= 1
        guard p.threads <= 0 else { return }
        kill(p.unit)
        projects[path] = nil
        projectSlots[Int(p.slot)] = nil
    }

    mutating func syncProject(_ p: SearchProjectEntry) {
        p.display = projectNames[p.path] ?? p.folder
        let sig = p.display + "\u{1}" + p.folder
        guard sig != p.signature || p.unit < 0 else { return }
        kill(p.unit)
        let u = newUnit(.project, slot: -1, ref: Int(p.slot))
        add(p.display, .projectName, u)
        if p.folder != p.display { add(p.folder, .projectName, u) }
        p.unit = u
        p.signature = sig
    }

    /// Drops postings of replaced and removed units once they outnumber the live ones.
    mutating func compactIfNeeded() {
        guard deadEntries > 100_000, deadEntries > liveEntries / 2 else { return }
        let alive = unitAlive
        for i in postings.indices where !postings[i].isEmpty {
            postings[i].removeAll { !alive[Int($0 >> 4)] }
        }
        for i in namePostings.indices where !namePostings[i].isEmpty {
            namePostings[i].removeAll { !alive[Int($0 >> 4)] }
        }
        deadEntries = 0
        if embeddings.count > 4000 { embeddings = [:] }
    }

    // MARK: Lookup

    /// Every vocabulary token that answers a term, with its match quality. Prefixes of two-letter terms, and loose
    /// matches past a budget of postings, only count in names, paths and commands: typing "co" shouldn't walk every message.
    func expand(_ term: SearchTerm) -> [(token: Int32, quality: Float, namesOnly: Bool)] {
        let w = term.words[0]
        let L = w.count
        var out: [(token: Int32, quality: Float, namesOnly: Bool)] = []
        if let id = tokenId(w) { out.append((id, 1, false)) }
        if term.quoted || L < 2 { return out }
        var loose: [(Int32, Float)] = []
        arena.withUnsafeBufferPointer { A in
            for id in byPrefix[Int(w[0]) << 8 | Int(w[1])] {
                let len = Int(tokLen[Int(id)])
                guard len > L else { continue }
                let s = Int(tokStart[Int(id)])
                var ok = true
                if L > 2 { for i in 2..<L where A[s + i] != w[i] { ok = false; break } }
                if ok { loose.append((id, 0.6 + 0.3 * Float(L) / Float(len))) }
            }
            let k = term.k
            guard k > 0, L - k <= SearchTokenizer.maxToken else { return }
            w.withUnsafeBufferPointer { W in
                for len in Swift.max(2, L - k)...Swift.min(SearchTokenizer.maxToken, L + k) {
                    for id in byLength[len] {
                        let tm = tokMask[Int(id)]
                        if (term.mask & ~tm).nonzeroBitCount > k || (tm & ~term.mask).nonzeroBitCount > k { continue }
                        let tok = UnsafeBufferPointer(rebasing: A[Int(tokStart[Int(id)])..<(Int(tokStart[Int(id)]) + len)])
                        if len >= L, SearchTerm.equal(UnsafeBufferPointer(rebasing: tok[0..<L]), w) { continue }
                        let d = SearchTokenizer.distance(W, tok, k)
                        if d <= k { loose.append((id, d == 1 ? 0.55 : 0.4)) }
                    }
                }
            }
        }
        loose.sort { a, b in a.1 != b.1 ? a.1 > b.1 : postings[Int(a.0)].count < postings[Int(b.0)].count }
        var budget = L <= 2 ? 0 : Self.looseBudget
        for (id, q) in loose {
            let n = postings[Int(id)].count
            if n <= budget {
                budget -= n
                out.append((id, q, false))
            } else {
                out.append((id, q, true))
            }
        }
        return out
    }

    static let looseBudget = 250_000

    func tokenId(_ w: [UInt8]) -> Int32? {
        w.withUnsafeBufferPointer { tokenIds[SearchTokenizer.hash($0)] }
    }

    func fieldText(_ u: Int, _ f: SearchField) -> String {
        let ref = Int(unitRef[u])
        if unitKind[u] == .project { return projectSlots[ref].map { $0.display + " " + $0.folder } ?? "" }
        guard let e = slots[Int(unitSlot[u])] else { return "" }
        switch unitKind[u] {
        case .thread:
            let t = e.doc.thread
            switch f {
            case .name: return e.doc.name
            case .title: return t.title
            case .project: return e.projectName + "\n" + t.project
            case .branch: return t.branch ?? ""
            default: return t.model ?? ""
            }
        case .item:
            let item = e.doc.items[ref]
            switch f {
            case .label: return item.steps.map(\.label).joined(separator: "\n")
            case .detail: return item.steps.compactMap(\.detail).joined(separator: "\n")
            default: return item.text
            }
        case .file: return e.files[ref].rel
        case .command: return e.commands[ref].text
        case .project: return ""
        }
    }

    /// Units where a multi-word term appears as a phrase (its last word may be cut short): the units holding every
    /// word come from the postings, and only those are read through.
    mutating func phraseHits(_ term: SearchTerm, _ allowed: [Bool], _ best: inout [Float], _ touched: inout [Int32]) {
        let words = Array(term.words.prefix(32))
        guard let last = words.last else { return }
        // Single letters aren't indexed; they're still checked when the text is read.
        var lists: [Int32] = []
        for w in words.dropLast() where w.count >= 2 {
            guard let id = tokenId(w) else { return }
            lists.append(id)
        }
        lists.sort { postings[Int($0)].count < postings[Int($1)].count }
        var lastTokens: [Int32] = []
        if last.count >= 2 {
            lastTokens = tokenId(last).map { [$0] } ?? []
            arena.withUnsafeBufferPointer { A in
                for id in byPrefix[Int(last[0]) << 8 | Int(last[1])] where Int(tokLen[Int(id)]) > last.count {
                    let s = Int(tokStart[Int(id)])
                    if (2..<last.count).allSatisfy({ A[s + $0] == last[$0] }) { lastTokens.append(id) }
                }
            }
        }
        let source = lists.first.map { [$0] } ?? lastTokens
        guard !source.isEmpty else { return }

        var level = Self.take(&phraseScratch, unitKind.count)
        defer {
            for id in source { for e in postings[Int(id)] { level[Int(e >> 4)] = 0 } }
            phraseScratch = level
        }
        // level[u] counts the words found in u so far, so each pass only moves units that passed every earlier one.
        var need: UInt8 = 0
        func narrow(_ ids: [Int32]) {
            for id in ids {
                for e in postings[Int(id)] where level[Int(e >> 4)] == need { level[Int(e >> 4)] = need + 1 }
            }
            need += 1
        }
        for id in lists { narrow([id]) }
        if !lastTokens.isEmpty, lists.isEmpty || lastTokens.reduce(0, { $0 + postings[Int($1)].count }) <= Self.looseBudget {
            narrow(lastTokens)
        }

        var checked = 0
        scan: for id in source {
            for e in postings[Int(id)] {
                let u = Int(e >> 4)
                guard level[u] == need, unitAlive[u] else { continue }
                let s = unitSlot[u]
                if s >= 0, !allowed[Int(s)] { continue }
                checked += 1
                if checked > 5000 { break scan }
                let f = SearchField(rawValue: e & 15) ?? .text
                guard Self.contains(phrase: words, in: fieldText(u, f)) else { continue }
                let v = 1.15 * SearchField.weights[Int(f.rawValue)]
                if best[u] == 0 { touched.append(Int32(u)) }
                if v > best[u] { best[u] = v }
            }
        }
    }

    /// Whether the words follow one another in `text`, the last one complete or (from two letters) a prefix.
    static func contains(phrase words: [[UInt8]], in text: String) -> Bool {
        let n = words.count
        guard n > 0, n < 64 else { return false }
        var state: UInt64 = 0
        var found = false
        var t = text
        t.withUTF8 { buf in
            SearchTokenizer.scan(buf, min: 1) { tok, _, _, kind in
                guard !found, kind == .word else { return }
                var next: UInt64 = 0
                var open = state | 1
                while open != 0 {
                    let i = open.trailingZeroBitCount
                    open &= open - 1
                    let w = words[i]
                    if SearchTerm.equal(tok, w) || (i == n - 1 && w.count >= 2 && SearchTerm.prefix(tok, w)) {
                        next |= 1 << UInt64(i + 1)
                    }
                }
                if next >> UInt64(n) & 1 != 0 { found = true }
                state = next & ~(1 << UInt64(n))
            }
        }
        return found
    }

    func passes(_ e: SearchThreadEntry, _ q: SearchQuery) -> Bool {
        let t = e.doc.thread
        if let p = q.provider, t.provider != p { return false }
        if let s = q.state, t.state != s { return false }
        if let proj = q.project {
            guard SearchTokenizer.fold(e.projectName).hasPrefix(proj) || SearchTokenizer.fold(t.project).hasPrefix(proj) else { return false }
        }
        if q.has.contains("files"), !e.hasFiles { return false }
        if q.has.contains("commands"), !e.hasCommands { return false }
        return true
    }

    static func recency(_ at: Date, _ now: Date) -> Float {
        let hours = max(0, now.timeIntervalSince(at)) / 3600
        return Float(1 + 0.5 * exp(-hours / 48))
    }

    static func stateBoost(_ s: AgentState) -> Float {
        switch s {
        case .needsYou: 1.12
        case .working: 1.08
        case .idle, .failed: 1
        }
    }

    static func take<T: Numeric>(_ a: inout [T], _ n: Int) -> [T] {
        var x = a
        a = []
        if x.count < n { x.append(contentsOf: repeatElement(0, count: n - x.count)) }
        return x
    }

    // MARK: Search

    mutating func search(_ raw: String, now: Date, limit: Int, semantic: Bool) -> [SearchHit] {
        let q = SearchQuery.parse(raw)
        guard !q.isEmpty, limit > 0 else { return [] }
        let S = slots.count
        var allowed = [Bool](repeating: false, count: S)
        var boost = [Float](repeating: 1, count: S)
        for s in 0..<S {
            guard let e = slots[s] else { continue }
            allowed[s] = passes(e, q)
            boost[s] = Self.stateBoost(e.doc.thread.state)
        }

        var terms = q.terms.map { SearchTerm($0, quoted: q.phrases.contains($0)) }.filter { !$0.words.isEmpty }
        if terms.isEmpty { return browse(allowed, now, limit) }
        if terms.allSatisfy(\.initial) { return initials(terms, allowed, now, limit) }
        terms.removeAll(where: \.initial)
        if terms.count > 12 { terms = Array(terms.prefix(12)) }
        let isStop = { (t: SearchTerm) in !t.quoted && t.words.count == 1 && stopwords.contains(t.text) }
        if terms.contains(where: { !isStop($0) }) {
            for i in terms.indices where isStop(terms[i]) { terms[i].optional = true }
        }

        let T = terms.count
        var required: UInt16 = 0
        for (i, t) in terms.enumerated() where !t.optional { required |= 1 << UInt16(i) }
        let expansions = terms.map { $0.phrase ? [] : expand($0) }

        let U = unitKind.count
        var best = Self.take(&bestScratch, U)
        var mk = Self.take(&maskScratch, U)
        var tot = Self.take(&totalScratch, U)
        var meta = [Float](repeating: 0, count: T * S)
        var content = [Float](repeating: 0, count: T * S)
        var union: [Int32] = []
        var touched: [Int32] = []
        let weights = SearchField.weights

        for i in 0..<T {
            touched.removeAll(keepingCapacity: true)
            let term = terms[i]
            if term.phrase {
                phraseHits(term, allowed, &best, &touched)
            } else {
                for (tok, quality, namesOnly) in expansions[i] {
                    for e in namesOnly ? namePostings[Int(tok)] : postings[Int(tok)] {
                        let u = Int(e >> 4)
                        guard unitAlive[u] else { continue }
                        let s = unitSlot[u]
                        if s >= 0, !allowed[Int(s)] { continue }
                        let v = quality * weights[Int(e & 15)]
                        let old = best[u]
                        if old == 0 { touched.append(Int32(u)) }
                        if v > old { best[u] = v }
                    }
                }
            }
            let bit = UInt16(1) << UInt16(i)
            for u32 in touched {
                let u = Int(u32)
                let v = best[u]
                best[u] = 0
                let s = Int(unitSlot[u])
                if unitKind[u] == .thread {
                    meta[i * S + s] = max(meta[i * S + s], v)
                    continue
                }
                if mk[u] == 0 { union.append(u32) }
                mk[u] |= bit
                tot[u] += term.optional ? 0.3 * v : v
                if s >= 0 { content[i * S + s] = max(content[i * S + s], v) }
            }
        }

        // Content and project units: every required term in the unit itself, or (for content) in its thread's names.
        var cands: [(unit: Int32, score: Float)] = []
        var projectCands: [(unit: Int32, score: Float)] = []
        var threadCount = [Int](repeating: 0, count: S)
        var threadBest = [Int32](repeating: -1, count: S)
        var threadBestScore = [Float](repeating: 0, count: S)
        for u32 in union {
            let u = Int(u32)
            let m = mk[u]
            var sc = tot[u]
            mk[u] = 0
            tot[u] = 0
            guard m & required != 0 else { continue }
            if unitKind[u] == .project {
                if m & required == required { projectCands.append((u32, sc)) }
                continue
            }
            let s = Int(unitSlot[u])
            var missing = required & ~m
            var ok = true
            while missing != 0 {
                let j = missing.trailingZeroBitCount
                missing &= missing - 1
                let mv = meta[j * S + s]
                if mv == 0 { ok = false; break }
                sc += 0.25 * mv
            }
            guard ok else { continue }
            cands.append((u32, sc))
            threadCount[s] += 1
            if sc > threadBestScore[s] { threadBestScore[s] = sc; threadBest[s] = u32 }
        }
        bestScratch = best
        maskScratch = mk
        totalScratch = tot

        // Items are all .message until they're kept, when prompts are told apart: ranking doesn't open the transcript.
        var pend: [Pending] = []
        pend.reserveCapacity(cands.count)
        for (u32, rawScore) in cands {
            let u = Int(u32)
            let s = unitSlot[u]
            var kind = SearchHit.Kind.message
            var at = Date(timeIntervalSinceReferenceDate: unitAt[u])
            var factor: Float = 1
            switch unitKind[u] {
            case .item: break
            case .file:
                guard let e = slots[Int(s)] else { continue }
                kind = .file
                at = e.files[Int(unitRef[u])].at
                factor = 0.95
            case .command:
                guard let e = slots[Int(s)] else { continue }
                kind = .command
                at = e.commands[Int(unitRef[u])].at
                factor = 0.9
            default: continue
            }
            pend.append(Pending(kind: kind, score: rawScore * factor * Self.recency(at, now) * boost[Int(s)], at: at, slot: s, unit: u32))
        }

        // Rank only the best few hundred; look deeper only when the per-thread caps leave too few.
        let wordCount = terms.reduce(0) { $0 + $1.words.count }
        var depth = Swift.min(pend.count, Swift.max(limit * 12, 400))
        var kept: [Pending] = []
        while true {
            var top = Self.best(pend, depth)
            if semantic, wordCount >= 3 { rerank(&top, terms) }
            kept.removeAll(keepingCapacity: true)
            // One hit per turn and three per thread for messages; files and commands once each.
            var usedTurns = Set<String>()
            var perThread: [Int32: Int] = [:]
            var perThreadFiles: [Int32: Int] = [:]
            var perThreadCommands: [Int32: Int] = [:]
            var seenFiles = Set<String>()
            var seenCommands = Set<String>()
            for var p in top {
                guard let e = slots[Int(p.slot)] else { continue }
                let ref = Int(unitRef[Int(p.unit)])
                switch p.kind {
                case .message, .prompt:
                    let item = e.doc.items[ref]
                    if let t = item.turn, e.prompts[t] != nil {
                        if q.has.contains("files"), !e.turnsWithFiles.contains(t) { continue }
                        if q.has.contains("commands"), !e.turnsWithCommands.contains(t) { continue }
                    }
                    let key = "\(p.slot)\u{1}\(item.turn ?? "#" + item.id)"
                    guard !usedTurns.contains(key), perThread[p.slot, default: 0] < 3 else { continue }
                    usedTurns.insert(key)
                    perThread[p.slot, default: 0] += 1
                    p.kind = item.kind == .user ? .prompt : .message
                case .file:
                    let path = e.files[ref].path
                    guard !seenFiles.contains(path), perThreadFiles[p.slot, default: 0] < 5 else { continue }
                    seenFiles.insert(path)
                    perThreadFiles[p.slot, default: 0] += 1
                case .command:
                    let c = e.commands[ref].text
                    guard !seenCommands.contains(c), perThreadCommands[p.slot, default: 0] < 3 else { continue }
                    seenCommands.insert(c)
                    perThreadCommands[p.slot, default: 0] += 1
                default: continue
                }
                kept.append(p)
                if kept.count >= limit { break }
            }
            if kept.count >= limit || depth >= pend.count { break }
            depth = Swift.min(pend.count, depth * 4)
        }

        // Agents: each required term in the thread's names, or (weaker) anywhere in its transcript.
        let queryWords = terms.filter { !$0.optional }.map(\.text).joined(separator: " ")
        for s in 0..<S where allowed[s] {
            guard let e = slots[s] else { continue }
            var score: Float = 0
            var metaAny = false
            var ok = true
            for j in 0..<T {
                let mv = meta[j * S + s], cv = content[j * S + s]
                let req = required & (1 << UInt16(j)) != 0
                if mv == 0, cv == 0 {
                    if req { ok = false; break }
                    continue
                }
                if mv > 0, req { metaAny = true }
                let v = max(mv, 0.4 * cv)
                score += req ? v : 0.3 * v
            }
            guard ok, score > 0 else { continue }
            if threadCount[s] > 0 { score += (metaAny ? 0.25 : 0.5) * log2(1 + Float(threadCount[s])) }
            if metaAny, SearchTokenizer.words(e.doc.name).joined(separator: " ") == queryWords { score *= 1.3 }
            score *= Self.recency(e.doc.thread.updated, now) * Self.stateBoost(e.doc.thread.state)
            kept.append(Pending(kind: .agent, score: score, at: e.doc.thread.updated, slot: Int32(s), unit: threadBest[s], metaMatched: metaAny))
        }

        // Projects whose names match, with at least one agent that passes the filters.
        if !projectCands.isEmpty {
            var latest: [String: (count: Int, at: Date)] = [:]
            for s in 0..<S where allowed[s] {
                guard let e = slots[s] else { continue }
                let path = e.doc.thread.projectPath
                let cur = latest[path]
                latest[path] = ((cur?.count ?? 0) + 1, max(cur?.at ?? .distantPast, e.doc.thread.updated))
            }
            for (u32, sc) in projectCands {
                guard let p = projectSlots[Int(unitRef[Int(u32)])], let info = latest[p.path] else { continue }
                if let proj = q.project, !SearchTokenizer.fold(p.display).hasPrefix(proj), !SearchTokenizer.fold(p.folder).hasPrefix(proj) { continue }
                var score = sc * Self.recency(info.at, now)
                if SearchTokenizer.words(p.display).joined(separator: " ") == queryWords { score *= 1.3 }
                kept.append(Pending(kind: .project, score: score, at: info.at, slot: -1, unit: -1, projectSlot: p.slot))
            }
        }

        kept.sort { a, b in a.score != b.score ? a.score > b.score : a.at > b.at }
        let active = terms.contains { !$0.optional } ? terms.filter { !$0.optional } : terms
        return kept.prefix(limit).compactMap { hit($0, active) }
    }

    /// The `k` highest-scoring pending hits (and any tied with the last), best first.
    static func best(_ pend: [Pending], _ k: Int) -> [Pending] {
        var out: [Pending]
        if k >= pend.count {
            out = pend
        } else {
            var scores = pend.map(\.score)
            let cut = kth(&scores, k)
            out = pend.filter { $0.score >= cut }
        }
        out.sort { a, b in a.score != b.score ? a.score > b.score : a.at > b.at }
        return out
    }

    /// The k-th largest value (k from 1), by quickselect; reorders `a`.
    static func kth(_ a: inout [Float], _ k: Int) -> Float {
        let target = k - 1
        var lo = 0, hi = a.count - 1
        while lo < hi {
            let pivot = a[lo + (hi - lo) / 2]
            var i = lo, j = hi
            while i <= j {
                while a[i] > pivot { i += 1 }
                while a[j] < pivot { j -= 1 }
                if i <= j {
                    a.swapAt(i, j)
                    i += 1
                    j -= 1
                }
            }
            if target <= j { hi = j } else if target >= i { lo = i } else { break }
        }
        return a[target]
    }

    /// Re-scores the top message hits by how close each is in meaning to the query, when every vector is at hand in time.
    mutating func rerank(_ pend: inout [Pending], _ terms: [SearchTerm]) {
        guard Semantic.model != nil else { return }
        let top = pend.indices.filter { pend[$0].kind == .message || pend[$0].kind == .prompt }.prefix(Self.semanticDepth)
        guard top.count > 1 else { return }
        let query = terms.map(\.text).joined(separator: " ")
        if queryVector?.text != query { queryVector = (query, Semantic.vector(query)) }
        guard let qv = queryVector?.vector else { return }
        // A sentence vector costs ~45µs a character, so only the snippet around the match is embedded, a few per
        // keystroke, and kept: the order settles as the person types instead of stalling a keystroke.
        let deadline = Date().addingTimeInterval(0.008)
        var vectors: [Int: [Float]] = [:]
        for i in top {
            let u = pend[i].unit
            if let v = embeddings[u] { vectors[i] = v; continue }
            guard Date() < deadline, let e = slots[Int(pend[i].slot)] else { return }
            let item = e.doc.items[Int(unitRef[Int(u)])]
            let text = Self.snippet(item.text, markdown: item.kind == .agent, terms, width: 160).0
            guard let v = Semantic.vector(text) else { continue }
            embeddings[u] = v
            vectors[i] = v
        }
        for (i, v) in vectors { pend[i].score *= 1 + 0.35 * max(0, Semantic.cosine(qv, v)) }
        pend.sort { a, b in a.score != b.score ? a.score > b.score : a.at > b.at }
    }

    static let semanticDepth = 10

    /// Filters alone: the matching agents, newest first.
    func browse(_ allowed: [Bool], _ now: Date, _ limit: Int) -> [SearchHit] {
        var out: [Pending] = []
        for s in allowed.indices where allowed[s] {
            guard let e = slots[s] else { continue }
            out.append(Pending(kind: .agent, score: Self.recency(e.doc.thread.updated, now), at: e.doc.thread.updated, slot: Int32(s), unit: -1))
        }
        out.sort { a, b in a.at != b.at ? a.at > b.at : a.slot < b.slot }
        return out.prefix(limit).compactMap { hit($0, []) }
    }

    /// Only single characters typed so far: agents and projects with a name word starting with each.
    func initials(_ terms: [SearchTerm], _ allowed: [Bool], _ now: Date, _ limit: Int) -> [SearchHit] {
        func matches(_ text: String, _ term: SearchTerm) -> Bool {
            var found = false
            var t = text
            t.withUTF8 { buf in SearchTokenizer.scan(buf, min: 1) { tok, _, _, kind in if kind == .word, term.quality(tok) > 0 { found = true } } }
            return found
        }
        var out: [Pending] = []
        var counts: [String: (count: Int, at: Date)] = [:]
        for s in allowed.indices where allowed[s] {
            guard let e = slots[s] else { continue }
            let path = e.doc.thread.projectPath
            let cur = counts[path]
            counts[path] = ((cur?.count ?? 0) + 1, max(cur?.at ?? .distantPast, e.doc.thread.updated))
            var score: Float = 0
            for term in terms {
                let v: Float = matches(e.doc.name, term) ? 12 : matches(e.doc.thread.title, term) ? 10 : matches(e.projectName, term) ? 7 : 0
                if v == 0 { score = 0; break }
                score += v * 0.5
            }
            guard score > 0 else { continue }
            score *= Self.recency(e.doc.thread.updated, now)
            out.append(Pending(kind: .agent, score: score, at: e.doc.thread.updated, slot: Int32(s), unit: -1, metaMatched: true))
        }
        for case let p? in projectSlots {
            guard let info = counts[p.path], terms.allSatisfy({ matches(p.display, $0) }) else { continue }
            out.append(Pending(kind: .project, score: 3.5 * Self.recency(info.at, now), at: info.at, slot: -1, unit: -1, projectSlot: p.slot))
        }
        out.sort { a, b in a.score != b.score ? a.score > b.score : a.at > b.at }
        return out.prefix(limit).compactMap { hit($0, terms) }
    }

    // MARK: Hits and snippets

    func hit(_ p: Pending, _ terms: [SearchTerm]) -> SearchHit? {
        if p.kind == .project {
            guard p.projectSlot >= 0, let proj = projectSlots[Int(p.projectSlot)] else { return nil }
            let n = slots.reduce(0) { $0 + (($1?.doc.thread.projectPath == proj.path) ? 1 : 0) }
            let path = Self.abbreviate(proj.path)
            return SearchHit(id: "project:" + proj.path, kind: .project, threadId: nil, projectPath: proj.path, itemId: nil, turnKey: nil,
                             title: proj.display, titleRanges: Self.highlight(proj.display, terms),
                             subtitle: n == 1 ? "1 agent" : "\(n) agents", snippet: path, ranges: Self.highlight(path, terms),
                             score: Double(p.score), at: p.at)
        }
        guard p.slot >= 0, let e = slots[Int(p.slot)] else { return nil }
        let t = e.doc.thread
        let name = e.doc.name.isEmpty ? t.title : e.doc.name
        let subtitle = "\(t.provider.shortName) · \(e.projectName)"
        var h = SearchHit(id: "", kind: p.kind, threadId: t.id, projectPath: t.projectPath, itemId: nil, turnKey: nil,
                          title: name, titleRanges: Self.highlight(name, terms), subtitle: subtitle, snippet: "", ranges: [],
                          score: Double(p.score), at: p.at)
        let ref = p.unit >= 0 ? Int(unitRef[Int(p.unit)]) : -1
        switch p.kind {
        case .agent:
            h.id = "agent:" + t.id
            var line: [String] = []
            if name != t.title { line.append(t.title) }
            if let b = t.branch { line.append(b) }
            let metaLine = line.joined(separator: " · ")
            if p.metaMatched, !Self.highlight(metaLine, terms).isEmpty {
                (h.snippet, h.ranges) = Self.snippet(metaLine, markdown: false, terms)
            } else if p.unit >= 0, let src = sourceText(Int(p.unit)) {
                (h.snippet, h.ranges) = Self.snippet(src.0, markdown: src.1, terms)
                if unitKind[Int(p.unit)] == .item { h.itemId = e.doc.items[ref].id; h.turnKey = e.doc.items[ref].turn }
            } else {
                (h.snippet, h.ranges) = Self.snippet(t.preview, markdown: true, terms)
            }
        case .message, .prompt:
            let item = e.doc.items[ref]
            h.id = (p.kind == .prompt ? "prompt:" : "message:") + t.id + ":" + item.id
            h.itemId = item.id
            h.turnKey = item.turn
            if let src = sourceText(Int(p.unit)) { (h.snippet, h.ranges) = Self.snippet(src.0, markdown: src.1, terms) }
        case .file:
            let f = e.files[ref]
            h.id = "file:" + f.path
            h.turnKey = f.turn
            h.title = f.rel
            h.titleRanges = Self.highlight(f.rel, terms)
            let context = f.turn.flatMap { e.prompts[$0] }.flatMap { $0.isEmpty ? nil : $0 } ?? name
            (h.snippet, h.ranges) = Self.snippet(context, markdown: false, terms)
        case .command:
            let c = e.commands[ref]
            h.id = "command:" + String(SearchTokenizer.hash(c.text), radix: 16)
            h.turnKey = c.turn
            (h.title, h.titleRanges) = Self.snippet(c.text, markdown: false, terms, width: 120)
            let context = c.turn.flatMap { e.prompts[$0] }.flatMap { $0.isEmpty ? nil : $0 } ?? name
            (h.snippet, h.ranges) = Self.snippet(context, markdown: false, terms)
        case .project:
            return nil
        }
        return h
    }

    /// The text a content unit's snippet comes from, and whether it is Markdown.
    func sourceText(_ u: Int) -> (String, Bool)? {
        guard let e = slots[Int(unitSlot[u])] else { return nil }
        let ref = Int(unitRef[u])
        switch unitKind[u] {
        case .item:
            let item = e.doc.items[ref]
            if item.kind == .work {
                var parts = item.steps.map(\.label)
                if !item.text.isEmpty { parts.insert(item.text, at: 0) }
                return (parts.joined(separator: " · "), false)
            }
            return (item.text, item.kind == .agent)
        case .file: return (e.files[ref].rel, false)
        case .command: return (e.commands[ref].text, false)
        default: return nil
        }
    }

    static func abbreviate(_ path: String) -> String {
        let home = NSHomeDirectory()
        return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    static func collapse(_ s: String) -> String {
        s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// The byte range of the first strongest match in `text`.
    static func bestMatch(_ text: String, _ terms: [SearchTerm]) -> (Int, Int)? {
        guard !terms.isEmpty else { return nil }
        var best: (q: Float, s: Int, e: Int)?
        var t = text
        t.withUTF8 { buf in
            SearchTokenizer.scan(buf, min: 1) { tok, s, e, _ in
                var q: Float = 0
                for term in terms { q = max(q, term.quality(tok)) }
                if q > 0, best == nil || q > best!.q { best = (q, s, e) }
            }
        }
        return best.map { ($0.s, $0.e) }
    }

    /// About `width` characters of `raw`, cleaned and collapsed, centred on the best match, and highlight ranges in UTF-16.
    static func snippet(_ raw: String, markdown: Bool, _ terms: [SearchTerm], width: Int = 180) -> (String, [[Int]]) {
        guard !raw.isEmpty else { return ("", []) }
        var text = raw
        var cutStart = false, cutEnd = false
        let n = raw.utf8.count
        let reach = 420
        if n > reach * 2 + 60 {
            // Clean only the neighbourhood of the match: Markdown parsing whole messages per keystroke is too slow.
            let center = bestMatch(raw, terms)?.0 ?? 0
            var a = max(0, center - reach)
            var b = min(n, max(center, a) + reach)
            if center == 0 { a = 0; b = min(n, reach * 2) }
            let u = raw.utf8
            var ia = u.index(u.startIndex, offsetBy: a)
            var ib = u.index(u.startIndex, offsetBy: b)
            while ia < u.endIndex, UTF8.isContinuation(u[ia]) { ia = u.index(after: ia) }
            while ib < u.endIndex, UTF8.isContinuation(u[ib]) { ib = u.index(after: ib) }
            text = String(raw.unicodeScalars[ia..<ib])
            cutStart = a > 0
            cutEnd = ib < u.endIndex
        }
        if markdown { text = Markdown.plain(text) }
        text = collapse(text)
        let chars = Array(text)
        var start = 0, end = chars.count
        if chars.count > width {
            var ci = 0, ce = 0
            if let (mb, me) = bestMatch(text, terms) {
                var off = 0
                for (i, c) in chars.enumerated() {
                    if off <= mb { ci = i }
                    if off < me { ce = i + 1 } else { break }
                    off += c.utf8.count
                }
            }
            let matchLen = max(0, ce - ci)
            start = max(0, ci - max(0, width - matchLen) / 2)
            end = min(chars.count, start + width)
            start = max(0, end - width)
            if start > 0, let sp = chars[start..<min(ci, start + 24)].firstIndex(of: " ") { start = sp + 1 }
            if end < chars.count, let sp = chars[max(ce, end - 24)..<end].lastIndex(of: " ") { end = sp }
        }
        var body = String(chars[start..<end]).trimmingCharacters(in: .whitespaces)
        if start > 0 || cutStart { body = "…" + body }
        if end < chars.count || cutEnd { body += "…" }
        return (body, highlight(body, terms))
    }

    /// `[utf16Offset, utf16Length]` for every token in `text` that answers a term (words, camelCase parts, compounds), merged.
    static func highlight(_ text: String, _ terms: [SearchTerm]) -> [[Int]] {
        guard !terms.isEmpty, !text.isEmpty else { return [] }
        var spans: [(Int, Int)] = []
        var t = text
        var map: [Int] = []
        t.withUTF8 { buf in
            SearchTokenizer.scan(buf, min: 1) { tok, s, e, _ in
                for term in terms where term.quality(tok) > 0 {
                    spans.append((s, e))
                    break
                }
            }
            guard !spans.isEmpty else { return }
            map = [Int](repeating: 0, count: buf.count + 1)
            var u16 = 0
            for (i, b) in buf.enumerated() {
                map[i] = u16
                if !UTF8.isContinuation(b) { u16 += b >= 0xF0 ? 2 : 1 }
            }
            map[buf.count] = u16
        }
        guard !spans.isEmpty else { return [] }
        spans.sort { $0.0 < $1.0 || ($0.0 == $1.0 && $0.1 > $1.1) }
        var merged: [(Int, Int)] = []
        for sp in spans {
            if let last = merged.last, sp.0 <= last.1 {
                merged[merged.count - 1].1 = max(last.1, sp.1)
            } else {
                merged.append(sp)
            }
        }
        return merged.map { [map[$0.0], map[$0.1] - map[$0.0]] }
    }
}
