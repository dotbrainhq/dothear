import Testing

@testable import DotHearCore

@Test func wordListSkipsNotesBlanksAndRepeats() {
    let text = """
        # Names
        Anneke
          WooCommerce  

        anneke
        HP
        WP-CLI
        """
    #expect(WordList.words(in: text) == ["Anneke", "WooCommerce", "WP-CLI"])
}

@Test func starterFileHoldsNoWords() {
    #expect(WordList.words(in: WordList.starter).isEmpty)
}

@Test func wordListStopsAtTheLimit() {
    let text = (1...(WordList.limit + 20)).map { "Name\($0)" }.joined(separator: "\n")
    #expect(WordList.words(in: text).count == WordList.limit)
}
