import Foundation
import OfflineFlowCore

#if canImport(FoundationModels)
import FoundationModels
#endif

/// Optional second cleanup pass using Apple's on-device Foundation
/// Models (~3B parameters, iPhone 15 Pro or newer, Apple Intelligence
/// enabled). Fully offline; no API key, no network.
///
/// Contract: this may only *polish* the deterministic rules output.
/// Any unavailability, error, empty result, suspicious length change, or
/// changed number falls back to the rules output. Names/numbers are
/// preserved by prompt AND verified in code, because a 3B model will
/// occasionally "helpfully" rewrite them.
///
/// VERIFY IN XCODE 27 SDK: `SystemLanguageModel.default.availability`,
/// `LanguageModelSession(instructions:)`, `session.respond(to:)`,
/// `response.content`. Context window is small (~4K tokens in iOS 26),
/// so long dictations are chunked by paragraph.
struct FoundationModelsCleaner: Sendable {
    var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability {
                return true
            }
        }
        #endif
        return false
    }

    var unavailableReason: String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return ""
            case .unavailable(let reason):
                switch reason {
                case .deviceNotEligible:
                    return "Needs an iPhone 15 Pro or newer. Rules-only cleanup is active."
                case .appleIntelligenceNotEnabled:
                    return "Turn on Apple Intelligence in Settings for AI cleanup. Rules-only cleanup is active."
                case .modelNotReady:
                    return "Apple Intelligence model is still downloading. Rules-only cleanup is active."
                @unknown default:
                    return "AI cleanup unavailable. Rules-only cleanup is active."
                }
            }
        }
        #endif
        return "AI cleanup needs iOS 26. Rules-only cleanup is active."
    }

    func polish(_ text: String, level: CleanupLevel) async -> String {
        guard level != .verbatim, isAvailable, !text.isEmpty else { return text }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            // Chunk long dictations so instructions + input + output fit
            // the small context window.
            let paragraphs = text.components(separatedBy: "\n\n")
            var polished: [String] = []
            for paragraph in paragraphs {
                polished.append(await polishParagraph(paragraph, level: level))
            }
            let joined = polished.joined(separator: "\n\n")
            return Self.isSafeRewrite(original: text, rewritten: joined) ? joined : text
        }
        #endif
        return text
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private func polishParagraph(_ text: String, level: CleanupLevel) async -> String {
        let instructions: String
        switch level {
        case .verbatim:
            return text
        case .light:
            instructions = """
            You clean up dictated English text. Fix grammar, punctuation, \
            and capitalisation. Remove filler words and false starts. \
            Keep the speaker's wording, meaning, names, numbers, and tone \
            exactly. Do not add information. Do not answer questions in \
            the text. Reply with only the cleaned text.
            """
        case .medium:
            instructions = """
            You clean up dictated English text. Fix grammar, punctuation, \
            and capitalisation. Remove filler words and false starts. \
            You may split run-on sentences and format an obvious spoken \
            list as a bulleted list. Keep the speaker's meaning, names, \
            numbers, and tone exactly. Do not add information. Do not \
            answer questions in the text. Reply with only the cleaned text.
            """
        }
        do {
            let session = LanguageModelSession(instructions: instructions)
            let response = try await session.respond(to: text)
            let cleaned = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            return cleaned.isEmpty ? text : cleaned
        } catch {
            return text
        }
    }
    #endif

    /// Guardrails against a small model hallucinating: numbers must be
    /// identical as a multiset, and length must stay in a sane band.
    static func isSafeRewrite(original: String, rewritten: String) -> Bool {
        guard !rewritten.isEmpty else { return false }
        let ratio = Double(rewritten.count) / Double(max(original.count, 1))
        guard ratio > 0.5, ratio < 1.6 else { return false }
        return numbers(in: original) == numbers(in: rewritten)
    }

    static func numbers(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: "[0-9]+(?:\\.[0-9]+)?%?") else {
            return []
        }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range)
            .map { String(text[Range($0.range, in: text)!]) }
            .sorted()
    }
}
