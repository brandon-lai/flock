import Foundation

/// Block-level Markdown, enough for what agents write: headings, paragraphs, lists, code, quotes,
/// rules and tables. Inline styling is left to `AttributedString(markdown:)` in the view.
public enum Block: Sendable, Hashable {
    case heading(Int, String)
    case paragraph(String)
    case bullets([ListItem])
    case numbered(start: Int, [ListItem])
    case code(lang: String?, String)
    case quote(String)
    case rule
    case table(header: [String], rows: [[String]])
}

public struct ListItem: Sendable, Hashable {
    public var text: String
    public var depth: Int
    public var checked: Bool?
}

public enum Markdown {
    public static func blocks(_ src: String) -> [Block] {
        let lines = src.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var out: [Block] = []
        var para: [String] = []
        var i = 0

        func flush() {
            if !para.isEmpty {
                out.append(.paragraph(para.joined(separator: "\n")))
                para = []
            }
        }

        while i < lines.count {
            let line = lines[i]
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { flush(); i += 1; continue }

            if t.hasPrefix("```") || t.hasPrefix("~~~") {
                flush()
                let fence = String(t.prefix(3))
                let lang = t.dropFirst(3).trimmingCharacters(in: .whitespaces)
                var body: [String] = []
                i += 1
                while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix(fence) {
                    body.append(lines[i])
                    i += 1
                }
                i += 1
                out.append(.code(lang: lang.isEmpty ? nil : lang, body.joined(separator: "\n")))
                continue
            }
            if let h = heading(t) { flush(); out.append(h); i += 1; continue }
            if isRule(t) { flush(); out.append(.rule); i += 1; continue }
            if t.hasPrefix(">") {
                flush()
                var body: [String] = []
                while i < lines.count, lines[i].trimmingCharacters(in: .whitespaces).hasPrefix(">") {
                    body.append(String(lines[i].trimmingCharacters(in: .whitespaces).dropFirst()).trimmingCharacters(in: .whitespaces))
                    i += 1
                }
                out.append(.quote(body.joined(separator: "\n")))
                continue
            }
            if t.hasPrefix("|"), i + 1 < lines.count, isTableDivider(lines[i + 1]) {
                flush()
                let header = cells(t)
                var rows: [[String]] = []
                i += 2
                while i < lines.count, lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("|") {
                    rows.append(cells(lines[i]))
                    i += 1
                }
                out.append(.table(header: header, rows: rows))
                continue
            }
            if listMarker(line) != nil {
                flush()
                var items: [ListItem] = []
                var numbered = false
                var start = 1
                while i < lines.count {
                    let l = lines[i]
                    if let m = listMarker(l) {
                        if items.isEmpty { numbered = m.number != nil; start = m.number ?? 1 }
                        else if (m.number != nil) != numbered, m.depth == 0 { break }
                        var text = m.text
                        var checked: Bool?
                        if text.hasPrefix("[ ] ") { checked = false; text = String(text.dropFirst(4)) }
                        else if text.lowercased().hasPrefix("[x] ") { checked = true; text = String(text.dropFirst(4)) }
                        items.append(ListItem(text: text, depth: m.depth, checked: checked))
                        i += 1
                    } else if !l.trimmingCharacters(in: .whitespaces).isEmpty, l.hasPrefix("  "), !items.isEmpty {
                        // A wrapped continuation of the previous item.
                        items[items.count - 1].text += " " + l.trimmingCharacters(in: .whitespaces)
                        i += 1
                    } else {
                        break
                    }
                }
                out.append(numbered ? .numbered(start: start, items) : .bullets(items))
                continue
            }
            para.append(t)
            i += 1
        }
        flush()
        return out
    }

    static func heading(_ t: String) -> Block? {
        var n = 0
        for c in t { if c == "#" { n += 1 } else { break } }
        guard (1...6).contains(n), t.count > n, t[t.index(t.startIndex, offsetBy: n)] == " " else { return nil }
        return .heading(n, String(t.dropFirst(n + 1)).trimmingCharacters(in: CharacterSet(charactersIn: " #")))
    }

    static func isRule(_ t: String) -> Bool {
        let s = t.replacingOccurrences(of: " ", with: "")
        guard s.count >= 3, let c = s.first, "-*_".contains(c) else { return false }
        return s.allSatisfy { $0 == c }
    }

    static func isTableDivider(_ l: String) -> Bool {
        let t = l.trimmingCharacters(in: .whitespaces)
        return t.hasPrefix("|") && t.contains("-") && t.allSatisfy { "|-: ".contains($0) }
    }

    static func cells(_ l: String) -> [String] {
        var t = l.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("|") { t.removeFirst() }
        if t.hasSuffix("|") { t.removeLast() }
        return t.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
    }

    static func listMarker(_ line: String) -> (depth: Int, number: Int?, text: String)? {
        let indent = line.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
        let t = line.trimmingCharacters(in: .whitespaces)
        for b in ["- ", "* ", "+ ", "• "] where t.hasPrefix(b) {
            return (indent / 2, nil, String(t.dropFirst(b.count)))
        }
        let digits = t.prefix { $0.isNumber }
        if !digits.isEmpty, digits.count < 4 {
            let rest = t.dropFirst(digits.count)
            if rest.hasPrefix(". ") || rest.hasPrefix(") ") {
                return (indent / 2, Int(digits), String(rest.dropFirst(2)))
            }
        }
        return nil
    }

    /// Markdown flattened to readable text: for previews, notifications and summaries.
    public static func plain(_ src: String) -> String {
        var parts: [String] = []
        for b in blocks(src) {
            switch b {
            case .heading(_, let s), .paragraph(let s), .quote(let s): parts.append(inline(s))
            case .bullets(let items), .numbered(_, let items): parts.append(items.map { inline($0.text) }.joined(separator: "\n"))
            case .code(_, let s): parts.append(s)
            case .rule: break
            case .table(let h, let rows): parts.append(([h] + rows).map { $0.map(inline).joined(separator: " · ") }.joined(separator: "\n"))
            }
        }
        return parts.joined(separator: "\n")
    }

    /// Strips inline markers: emphasis, code ticks, links (keeping their text), images.
    public static func inline(_ s: String) -> String {
        var t = s
        t = t.replacingOccurrences(of: #"!\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(\*\*|__)(.+?)\1"#, with: "$2", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])"#, with: "$1", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(?<!\w)_(?!\s)(.+?)(?<!\s)_(?!\w)"#, with: "$1", options: .regularExpression)
        t = t.replacingOccurrences(of: "`", with: "")
        t = t.replacingOccurrences(of: "~~", with: "")
        t = t.replacingOccurrences(of: #"<[^>\s]+>"#, with: "", options: .regularExpression)
        return t
    }
}

/// Summaries without a model: the first sentences of the agent's closing message.
public enum Extract {
    /// Openers that carry no information ("Done!", "Sure —").
    static let fillers: [String] = ["done", "done!", "all done", "all set", "sure", "ok", "okay", "great", "perfect", "here's the summary",
                                    "summary", "here's what i did", "here's what changed", "finished", "complete", "completed"]

    public static func summary(_ text: String, limit: Int = 240) -> String {
        pack(sentences(text), limit)
    }

    /// The headline and the body of a #review post, split so the body never repeats the headline. When the
    /// agent ends on a question, the question is the headline: it is the thing the reader has to act on.
    public static func brief(_ text: String, limit: Int = 240) -> (headline: String, summary: String) {
        let ss = sentences(text)
        guard let first = ss.first else { return ("", "") }
        if let q = ss.last, q.hasSuffix("?"), q.count <= 200 {
            return (q, pack(Array(ss.dropLast()), limit))
        }
        // A long first sentence can't be a headline without losing half of it; lead with it in full instead.
        guard first.count <= 140 else { return (clip(first, 90), pack(ss, limit)) }
        if first.hasSuffix(":"), ss.count > 1, first.count + ss[1].count <= 140 {
            return (String(first.dropLast()) + ": " + ss[1], pack(Array(ss.dropFirst(2)), limit))
        }
        return (first, pack(Array(ss.dropFirst()), limit))
    }

    static func pack(_ sentences: [String], _ limit: Int) -> String {
        var out = ""
        for s in sentences {
            if out.isEmpty {
                out = s
            } else if out.count + s.count + 1 <= limit {
                out += " " + s
            } else {
                break
            }
            if out.count >= limit / 2 { break }
        }
        return clip(out, limit)
    }

    /// One line, about the length of a Slack message preview.
    public static func headline(_ text: String, limit: Int = 90) -> String {
        let ss = sentences(text)
        guard var first = ss.first else { return "" }
        // "Here's what changed:" says nothing until the next sentence.
        if first.hasSuffix(":"), ss.count > 1 { first = String(first.dropLast()) + ": " + ss[1] }
        return clip(first, limit)
    }

    static func sentences(_ text: String) -> [String] {
        // Prefer prose: headings, labels and code are structure, not the result.
        var lines: [String] = []
        var labels: [String] = []
        for b in Markdown.blocks(text) {
            switch b {
            case .paragraph(let s), .quote(let s):
                let t = Markdown.inline(s).replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
                if isLabel(t) { labels.append(terminated(t)) } else { lines.append(t) }
            case .bullets(let items), .numbered(_, let items):
                lines.append(items.filter { $0.depth == 0 }.prefix(3).map { Self.terminated(Markdown.inline($0.text)) }.joined(separator: " "))
            case .heading(_, let s): labels.append(terminated(Markdown.inline(s)))
            default: break
            }
        }
        if lines.isEmpty { lines = labels }
        var out: [String] = []
        for l in lines {
            for s in split(l) {
                let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !t.isEmpty else { continue }
                let bare = t.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".!:—- "))
                if out.isEmpty, fillers.contains(bare) || fillers.contains(bare + "!") { continue }
                out.append(t)
            }
        }
        return out
    }

    /// A short line with no sentence ending, like "How it works" or "**Verification**".
    static func isLabel(_ t: String) -> Bool {
        guard t.count < 48, let last = t.last else { return false }
        return !".!?:)".contains(last) && !t.contains(". ")
    }

    static func terminated(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard let last = t.last else { return t }
        return ".!?:".contains(last) ? t : t + "."
    }

    /// Splits on sentence ends, leaving "e.g." and file names like "main.swift" alone.
    static func split(_ s: String) -> [String] {
        var out: [String] = []
        var cur = ""
        let chars = Array(s)
        for (i, c) in chars.enumerated() {
            cur.append(c)
            guard ".!?".contains(c) else { continue }
            let next = i + 1 < chars.count ? chars[i + 1] : " "
            guard next == " " || next == "\n" else { continue }
            let word = cur.split(separator: " ").last.map(String.init)?.lowercased() ?? ""
            if ["e.g.", "i.e.", "etc.", "vs.", "approx.", "(e.g.", "(i.e."].contains(word) { continue }
            out.append(cur)
            cur = ""
        }
        if !cur.trimmingCharacters(in: .whitespaces).isEmpty { out.append(cur) }
        return out
    }

    public static func clip(_ s: String, _ n: Int) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count > n else { return t }
        var cut = String(t.prefix(n - 1))
        if let sp = cut.lastIndex(of: " "), cut.distance(from: cut.startIndex, to: sp) > n / 2 { cut = String(cut[..<sp]) }
        return cut.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:—-")) + "…"
    }

    /// The question an agent ended on, if it ended on one.
    public static func question(_ text: String) -> String? {
        let ss = sentences(text)
        guard let last = ss.last, last.hasSuffix("?") else { return nil }
        return clip(last, 160)
    }
}
