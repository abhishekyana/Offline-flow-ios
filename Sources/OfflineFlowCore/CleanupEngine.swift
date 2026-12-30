import Foundation

/// Deterministic, offline, fully unit-tested transcript cleanup.
///
/// This always runs first. The optional Foundation Models rewrite
/// (App/Services/FoundationModelsCleaner.swift) runs afterwards for
/// `.light` / `.medium` and must fall back to this output on any doubt.
/// Keeping the rules pure and total means dictation still works well on
/// devices without Apple Intelligence.
public struct CleanupEngine: Sendable {
    public init() {}

    public func clean(
        _ raw: String,
        level: CleanupLevel,
        dictionary: [DictionaryEntry] = [],
        snippets: [Snippet] = []
    ) -> String {
        var text = collapseWhitespace(raw)
        guard !text.isEmpty else { return "" }

        // Snippet expansions are swapped for placeholders while rules run,
        // so an email address or sign-off is never capitalised, filler-
        // stripped, or number-formatted. Restored verbatim at the end.
        var expansions: [String] = []
        text = applySnippets(text, snippets: snippets, expansions: &expansions)

        if level == .verbatim {
            text = applyDictionary(text, dictionary: dictionary)
            return restoreSnippets(collapseWhitespace(text), expansions: expansions)
        }

        text = applySpokenCorrections(text)
        text = applySpokenPunctuation(text)
        text = removeFillers(text)
        text = removeRepeatedWords(text)
        text = formatSpokenDecimals(text)
        text = formatNumbers(text)
        text = applyDictionary(text, dictionary: dictionary)
        text = fixContractions(text)
        text = normaliseSpacing(text)
        text = capitaliseSentences(text)
        text = restoreSnippets(text, expansions: expansions)
        text = ensureTerminalPunctuation(text)
        return text
    }

    // MARK: - Spoken corrections ("scratch that")

    /// "Send it Tuesday scratch that send it Wednesday" -> "Send it Wednesday"
    /// Deletes from the start of the current sentence up to and including
    /// the correction phrase. Applied repeatedly for multiple corrections.
    func applySpokenCorrections(_ input: String) -> String {
        var text = input
        let phrases = ["scratch that", "delete that", "strike that"]
        for _ in 0..<8 {
            let lower = text.lowercased()
            var found: Range<String.Index>?
            for phrase in phrases {
                if let range = lower.range(of: phrase) {
                    if found == nil || range.lowerBound < found!.lowerBound {
                        found = range
                    }
                }
            }
            guard let phraseRange = found else { break }

            // Start of the sentence containing the correction phrase:
            // just after the previous sentence terminator, or string start.
            let before = text[..<phraseRange.lowerBound]
            var sentenceStart = text.startIndex
            if let terminator = before.lastIndex(where: { ".!?\n".contains($0) }) {
                sentenceStart = text.index(after: terminator)
            }
            var deleteEnd = phraseRange.upperBound
            // Swallow one trailing punctuation mark / spaces after the phrase.
            while deleteEnd < text.endIndex, " ,.".contains(text[deleteEnd]) {
                deleteEnd = text.index(after: deleteEnd)
                if text[text.index(before: deleteEnd)] == "." { break }
            }
            text.removeSubrange(sentenceStart..<deleteEnd)
            text = collapseWhitespace(text)
            if text.isEmpty { break }
        }
        return text
    }

    // MARK: - Snippets & dictionary

    func applySnippets(_ input: String, snippets: [Snippet], expansions: inout [String]) -> String {
        var text = input
        // Longest trigger first so "my work email" wins over "my email".
        for snippet in snippets.sorted(by: { $0.trigger.count > $1.trigger.count }) {
            guard !snippet.trigger.isEmpty else { continue }
            let placeholder = "\u{E000}\(expansions.count)\u{E001}"
            let replaced = replacePhrase(snippet.trigger, with: placeholder, in: text)
            if replaced != text {
                expansions.append(snippet.expansion)
                text = replaced
            }
        }
        return text
    }

    func restoreSnippets(_ input: String, expansions: [String]) -> String {
        var text = input
        for (index, expansion) in expansions.enumerated() {
            text = text.replacingOccurrences(of: "\u{E000}\(index)\u{E001}", with: expansion)
        }
        return text
    }

    func applyDictionary(_ input: String, dictionary: [DictionaryEntry]) -> String {
        var text = input
        for entry in dictionary.sorted(by: { $0.spoken.count > $1.spoken.count }) {
            guard !entry.spoken.isEmpty else { continue }
            text = replacePhrase(entry.spoken, with: entry.replacement, in: text)
        }
        return text
    }

    /// Case-insensitive whole-phrase replacement. The replacement is
    /// inserted verbatim (so dictionary casing is respected).
    func replacePhrase(_ phrase: String, with replacement: String, in text: String) -> String {
        let pattern = "(?i)(?<![A-Za-z0-9])" + NSRegularExpression.escapedPattern(for: phrase) + "(?![A-Za-z0-9])"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(
            in: text, range: range,
            withTemplate: NSRegularExpression.escapedTemplate(for: replacement)
        )
    }

    // MARK: - Spoken punctuation

    func applySpokenPunctuation(_ input: String) -> String {
        var text = input
        let replacements: [(String, String)] = [
            ("new paragraph", "\n\n"),
            ("new line", "\n"),
            ("question mark", "?"),
            ("exclamation mark", "!"),
            ("exclamation point", "!"),
            ("full stop", "."),
            ("semicolon", ";"),
            ("colon", ":"),
            ("comma", ","),
            ("period", "."),
        ]
        for (spoken, symbol) in replacements {
            text = replacePhrase(spoken, with: symbol, in: text)
        }
        return text
    }

    // MARK: - Fillers

    func removeFillers(_ input: String) -> String {
        var text = input
        // Standalone hesitation sounds.
        text = regexReplace(text, pattern: "(?i)(?<![A-Za-z])(um+|uh+|erm+|hmm+)(?![A-Za-z])[,]?\\s*", with: "")
        // Discourse fillers that are almost never content in dictation.
        text = regexReplace(text, pattern: "(?i)(?<![A-Za-z])you know(?![A-Za-z])[,]?\\s*", with: "")
        text = regexReplace(text, pattern: "(?i)^\\s*(so|well|okay so)[,]?\\s+", with: "")
        // ", like," as a filler, but keep "I like it".
        text = regexReplace(text, pattern: "(?i),\\s*like,\\s*", with: ", ")
        return collapseWhitespace(text)
    }

    func removeRepeatedWords(_ input: String) -> String {
        // "the the" -> "the". Keeps intentional repeats across punctuation.
        regexReplace(input, pattern: "(?i)\\b(\\w+)(\\s+\\1\\b)+", with: "$1")
    }

    // MARK: - Numbers

    /// Converts spoken numbers where it is safe:
    /// multi-word numbers always ("twenty five" -> 25, "one hundred" -> 100),
    /// single number words only before a unit ("five minutes" -> 5 minutes,
    /// "fifty percent" -> 50%). Bare "one" as a pronoun is left alone.
    func formatNumbers(_ input: String) -> String {
        let ones: [String: Int] = [
            "zero": 0, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5,
            "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
            "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14,
            "fifteen": 15, "sixteen": 16, "seventeen": 17, "eighteen": 18,
            "nineteen": 19,
        ]
        let tens: [String: Int] = [
            "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50,
            "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90,
        ]
        let units: Set<String> = [
            "percent", "minutes", "minute", "hours", "hour", "seconds", "second",
            "days", "day", "weeks", "week", "months", "month", "years", "year",
            "dollars", "dollar", "people", "times", "items",
        ]

        // Tokenise keeping separators simple: words and single spaces.
        // Punctuation attached to a word is preserved via `suffix`.
        struct Token { var word: String; var suffix: String }
        var tokens: [Token] = []
        for rawToken in input.split(separator: " ", omittingEmptySubsequences: true) {
            var word = String(rawToken)
            var suffix = ""
            while let last = word.last, ",.!?;:".contains(last) {
                suffix = String(last) + suffix
                word.removeLast()
            }
            tokens.append(Token(word: word, suffix: suffix))
        }

        func value(of word: String) -> Int? {
            ones[word.lowercased()] ?? tens[word.lowercased()]
        }

        var output: [String] = []
        var i = 0
        while i < tokens.count {
            // Try to parse a number phrase starting at i.
            var j = i
            var total = 0
            var current = 0
            var consumed = 0
            var sawScale = false
            while j < tokens.count {
                let w = tokens[j].word.lowercased()
                if let v = value(of: w) {
                    current += v
                    consumed += 1
                    j += 1
                } else if w == "hundred", consumed > 0 {
                    current = max(current, 1) * 100
                    sawScale = true
                    consumed += 1
                    j += 1
                } else if w == "thousand", consumed > 0 {
                    total += max(current, 1) * 1000
                    current = 0
                    sawScale = true
                    consumed += 1
                    j += 1
                } else if w == "and", consumed > 0, j + 1 < tokens.count,
                          value(of: tokens[j + 1].word) != nil {
                    j += 1 // skip "and" inside e.g. "one hundred and five"
                } else {
                    break
                }
                if !tokens[j - 1].suffix.isEmpty { break }
            }

            let nextWord = j < tokens.count ? tokens[j].word.lowercased() : nil
            let followedByUnit = nextWord.map { units.contains($0) } ?? false
            let shouldConvert = consumed > 1 || sawScale || (consumed == 1 && followedByUnit)

            if shouldConvert {
                let number = total + current
                var rendered = "\(number)"
                if nextWord == "percent" {
                    rendered += "%"
                    output.append(rendered + tokens[j].suffix)
                    i = j + 1
                } else {
                    output.append(rendered + tokens[j - 1].suffix)
                    i = j
                }
            } else {
                output.append(tokens[i].word + tokens[i].suffix)
                i += 1
            }
        }
        return output.joined(separator: " ")
    }

    /// "three point five" -> "3.5". Single digits only, deliberately.
    func formatSpokenDecimals(_ input: String) -> String {
        let digits = ["zero": 0, "one": 1, "two": 2, "three": 3, "four": 4,
                      "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9]
        var text = input
        for (wholeWord, whole) in digits {
            for (fracWord, frac) in digits {
                text = replacePhrase("\(wholeWord) point \(fracWord)",
                                     with: "\(whole).\(frac)", in: text)
            }
        }
        return text
    }

    // MARK: - Finishing

    func fixContractions(_ input: String) -> String {
        var text = input
        let map = [
            "dont": "don't", "cant": "can't", "wont": "won't", "isnt": "isn't",
            "didnt": "didn't", "doesnt": "doesn't", "havent": "haven't",
            "couldnt": "couldn't", "shouldnt": "shouldn't", "wouldnt": "wouldn't",
            "im": "I'm", "ive": "I've", "thats": "that's", "whats": "what's",
        ]
        for (spoken, fixed) in map {
            text = replacePhrase(spoken, with: fixed, in: text)
        }
        // Standalone "i" is the pronoun.
        text = regexReplace(text, pattern: "(?<![A-Za-z])i(?![A-Za-z'])", with: "I")
        return text
    }

    func normaliseSpacing(_ input: String) -> String {
        var text = input
        text = regexReplace(text, pattern: "\\s+([,.!?;:])", with: "$1")
        text = regexReplace(text, pattern: "([,.!?;:])(?=[A-Za-z])", with: "$1 ")
        text = regexReplace(text, pattern: "[ \\t]+\\n", with: "\n")
        text = regexReplace(text, pattern: "\\n[ \\t]+", with: "\n")
        text = regexReplace(text, pattern: "\\n{3,}", with: "\n\n")
        return collapseWhitespacePreservingNewlines(text)
    }

    func capitaliseSentences(_ input: String) -> String {
        var result = ""
        var capitaliseNext = true
        for character in input {
            if capitaliseNext, character.isLetter {
                result += character.uppercased()
                capitaliseNext = false
            } else {
                result.append(character)
                if ".!?\n".contains(character) {
                    capitaliseNext = true
                } else if !character.isWhitespace {
                    // Any other visible character means we are mid-sentence,
                    // unless it is opening punctuation.
                    if !"\"'(".contains(character) {
                        capitaliseNext = false
                    }
                }
            }
        }
        return result
    }

    func ensureTerminalPunctuation(_ input: String) -> String {
        guard let last = input.last, last.isLetter || last.isNumber else { return input }
        return input + "."
    }

    // MARK: - Helpers

    func collapseWhitespace(_ input: String) -> String {
        input.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func collapseWhitespacePreservingNewlines(_ input: String) -> String {
        input
            .components(separatedBy: "\n")
            .map { $0.split(whereSeparator: { $0 == " " || $0 == "\t" }).joined(separator: " ") }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func regexReplace(_ text: String, pattern: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }
}
