import Foundation

/// Word error rate for the built-in self-test: read a known phrase,
/// compare what the engine heard. WER = (substitutions + deletions +
/// insertions) / reference words. Lower is better; 0 is perfect.
public enum WordErrorRate {
    public static func compute(reference: String, hypothesis: String) -> Double {
        let ref = normalise(reference)
        let hyp = normalise(hypothesis)
        guard !ref.isEmpty else { return hyp.isEmpty ? 0 : 1 }

        // Classic Levenshtein DP over words.
        var previous = Array(0...hyp.count)
        var current = [Int](repeating: 0, count: hyp.count + 1)
        for i in 1...ref.count {
            current[0] = i
            for j in 1...hyp.count {
                let substitution = previous[j - 1] + (ref[i - 1] == hyp[j - 1] ? 0 : 1)
                current[j] = min(substitution, previous[j] + 1, current[j - 1] + 1)
            }
            swap(&previous, &current)
        }
        return Double(previous[hyp.count]) / Double(ref.count)
    }

    static func normalise(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }
}
