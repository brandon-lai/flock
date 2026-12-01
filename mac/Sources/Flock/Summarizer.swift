import FlockCore
import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Rewrites a long result's headline and summary with Apple's on-device model (macOS 26, Apple
/// Intelligence on). Nothing leaves the Mac. Short results keep the agent's own words, which are already
/// a summary, and anything the model writes is checked against the source before it replaces them.
@MainActor
final class Summarizer {
    var onRefined: ((String, String, String) -> Void)?
    private var running: Set<String> = []

    static var available: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26, *) {
            if case .available = SystemLanguageModel.default.availability { return true }
        }
        #endif
        return false
    }

    /// Rewrites the summary of a long final message. `id` is a post id, or "thread|turn" for a reply in a DM.
    func refine(id: String, request: String, final: String, files: [String], kind: PostKind) {
        guard Self.available, kind == .finished, final.count > 700, !running.contains(id) else { return }
        running.insert(id)
        let prompt = Self.prompt(request: request, final: final, files: files)
        Task { [weak self] in
            let out = await Self.generate(prompt)
            guard let self else { return }
            self.running.remove(id)
            if let out, Self.plausible(out.0, out.1, source: final) { self.onRefined?(id, out.0, out.1) }
        }
    }

    nonisolated static let instructions = """
    You write the note a reader sees when an AI coding agent finishes a piece of work. \
    Use only facts from the agent's final message. Write in the past tense, about the work, not about the agent. \
    Never add advice, greetings or anything the message doesn't say.
    """

    static func prompt(request: String, final: String, files: [String]) -> String {
        var lines = ["<request>", Extract.clip(request, 400), "</request>", "<final_message>", Extract.clip(final, 3500), "</final_message>"]
        if !files.isEmpty {
            lines.append("Files changed: " + files.prefix(8).map { ($0 as NSString).lastPathComponent }.joined(separator: ", "))
        }
        lines.append("Write the headline and the summary.")
        return lines.joined(separator: "\n")
    }

    /// The model must stay short, skip filler, and not introduce file names the agent never mentioned.
    nonisolated static func plausible(_ headline: String, _ summary: String, source: String) -> Bool {
        let h = headline.trimmingCharacters(in: .whitespacesAndNewlines)
        let s = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (8...110).contains(h.count), (20...320).contains(s.count) else { return false }
        let low = (h + " " + s).lowercased()
        if ["sure", "here's", "here is", "certainly"].contains(where: low.hasPrefix) || low.contains("the agent") { return false }
        let files = (h + " " + s).split(whereSeparator: { $0 == " " || $0 == "," || $0 == "(" || $0 == ")" || $0 == "`" })
            .map(String.init).filter { $0.contains(".") && $0.range(of: #"^[\w\-/]+\.[a-z]{1,5}$"#, options: .regularExpression) != nil }
        return files.allSatisfy { source.contains($0) }
    }

    nonisolated static func generate(_ prompt: String) async -> (String, String)? {
        #if canImport(FoundationModels)
        if #available(macOS 26, *) {
            guard case .available = SystemLanguageModel.default.availability else { return nil }
            let session = LanguageModelSession(instructions: instructions)
            let options = GenerationOptions(temperature: 0.2, maximumResponseTokens: 160)
            guard let r = try? await session.respond(to: prompt, generating: PostNote.self, options: options) else { return nil }
            return (r.content.headline, r.content.summary)
        }
        #endif
        return nil
    }
}

#if canImport(FoundationModels)
@available(macOS 26, *)
@Generable
struct PostNote {
    @Guide(description: "What was done, in under 12 words, past tense, no trailing period. For example: \"Fixed rounding in the cart total and added a regression test\".")
    var headline: String
    @Guide(description: "One or two plain sentences that add to the headline without repeating it: what changed and anything the reviewer should check or decide. Under 45 words.")
    var summary: String
}
#endif
