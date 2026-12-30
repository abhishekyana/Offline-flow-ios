import XCTest
@testable import OfflineFlowCore

final class CleanupEngineTests: XCTestCase {
    private let engine = CleanupEngine()

    private func clean(
        _ raw: String,
        level: CleanupLevel = .light,
        dictionary: [DictionaryEntry] = [],
        snippets: [Snippet] = []
    ) -> String {
        engine.clean(raw, level: level, dictionary: dictionary, snippets: snippets)
    }

    // MARK: Basics

    func testCapitalisesAndAddsPeriod() {
        XCTAssertEqual(clean("hello world"), "Hello world.")
    }

    func testVerbatimOnlyTrimsAndExpandsUserData() {
        XCTAssertEqual(clean("  um hello   world ", level: .verbatim), "um hello world")
    }

    func testEmptyInput() {
        XCTAssertEqual(clean("   "), "")
    }

    func testStandaloneIAndContractions() {
        XCTAssertEqual(clean("i dont think i can"), "I don't think I can.")
    }

    // MARK: Fillers & repeats

    func testRemovesHesitationFillers() {
        XCTAssertEqual(clean("um so uh the meeting is at noon"), "The meeting is at noon.")
    }

    func testRemovesYouKnowAndLikeFiller() {
        XCTAssertEqual(clean("it was, like, you know really good"), "It was, really good.")
    }

    func testKeepsLikeAsVerb() {
        XCTAssertEqual(clean("i like this plan"), "I like this plan.")
    }

    func testRemovesRepeatedWords() {
        XCTAssertEqual(clean("send the the report to to kruthi"), "Send the report to kruthi.")
    }

    // MARK: Spoken punctuation & corrections

    func testSpokenPunctuation() {
        XCTAssertEqual(
            clean("thanks comma see you tomorrow period"),
            "Thanks, see you tomorrow."
        )
        XCTAssertEqual(clean("are we still on question mark"), "Are we still on?")
    }

    func testNewParagraph() {
        XCTAssertEqual(
            clean("first point new paragraph second point"),
            "First point\n\nSecond point."
        )
    }

    func testScratchThatReplacesCurrentSentence() {
        XCTAssertEqual(
            clean("send it on tuesday scratch that send it on wednesday"),
            "Send it on wednesday."
        )
    }

    func testScratchThatKeepsEarlierSentences() {
        XCTAssertEqual(
            clean("the venue is booked. send it tuesday scratch that send it wednesday"),
            "The venue is booked. Send it wednesday."
        )
    }

    // MARK: Numbers

    func testMultiWordNumbers() {
        XCTAssertEqual(clean("we need twenty five chairs"), "We need 25 chairs.")
        XCTAssertEqual(clean("about one hundred people came"), "About 100 people came.")
        XCTAssertEqual(
            clean("one hundred and five people came"),
            "105 people came."
        )
    }

    func testSingleNumberBeforeUnit() {
        XCTAssertEqual(clean("give me five minutes"), "Give me 5 minutes.")
        XCTAssertEqual(clean("we are fifty percent done"), "We are 50% done.")
    }

    func testBareOnePronounIsKept() {
        XCTAssertEqual(clean("one of us should go"), "One of us should go.")
    }

    func testSpokenDecimal() {
        XCTAssertEqual(clean("it costs three point five dollars"), "It costs 3.5 dollars.")
    }

    // MARK: Dictionary & snippets

    func testDictionaryReplacementRespectsCasing() {
        let dictionary = [
            DictionaryEntry(spoken: "kruthi", replacement: "Kruthi"),
            DictionaryEntry(spoken: "bella cavalli", replacement: "Bella Cavalli"),
        ]
        XCTAssertEqual(
            clean("tell kruthi the venue is bella cavalli", dictionary: dictionary),
            "Tell Kruthi the venue is Bella Cavalli."
        )
    }

    func testSnippetExpansionIsNotMangled() {
        let snippets = [Snippet(trigger: "my email", expansion: "ay@example.com")]
        XCTAssertEqual(
            clean("send it to my email", snippets: snippets),
            "Send it to ay@example.com."
        )
    }

    func testLongestSnippetTriggerWins() {
        let snippets = [
            Snippet(trigger: "my email", expansion: "personal@example.com"),
            Snippet(trigger: "my work email", expansion: "work@example.com"),
        ]
        XCTAssertEqual(
            clean("send it to my work email", snippets: snippets),
            "Send it to work@example.com."
        )
    }

    func testVerbatimStillExpandsSnippets() {
        let snippets = [Snippet(trigger: "sign off", expansion: "Thanks,\nAY")]
        XCTAssertEqual(clean("sign off", level: .verbatim, snippets: snippets), "Thanks,\nAY")
    }

    // MARK: Levels

    func testMediumRulesMatchLightWithoutLLM() {
        let raw = "um hello world"
        XCTAssertEqual(clean(raw, level: .medium), clean(raw, level: .light))
    }
}
