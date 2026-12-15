import Foundation
import Testing
import VelaCore

@Suite("Web search")
struct WebSearchTests {
    @Test func urlUsesURLComponentsAndEncodesQuery() throws {
        #expect(WebSearch.url(for: "hello world")?.absoluteString == "https://www.google.com/search?q=hello%20world")
        #expect(WebSearch.url(for: "  swift  ")?.absoluteString == "https://www.google.com/search?q=swift")
        #expect(WebSearch.url(for: "a&b=c")?.absoluteString == "https://www.google.com/search?q=a%26b%3Dc")
        #expect(WebSearch.url(for: "café")?.absoluteString == "https://www.google.com/search?q=caf%C3%A9")
        #expect(WebSearch.url(for: "2+2")?.absoluteString == "https://www.google.com/search?q=2%2B2")
        #expect(WebSearch.url(for: "c++")?.absoluteString == "https://www.google.com/search?q=c%2B%2B")
        #expect(WebSearch.url(for: "a+b c")?.absoluteString == "https://www.google.com/search?q=a%2Bb%20c")
        let url = try #require(WebSearch.url(for: "swift concurrency"))
        #expect(url.scheme == "https")
        #expect(url.host == "www.google.com")
        #expect(url.path == "/search")
    }

    @Test func titleUsesTrimmedQueryAndStraightQuotes() {
        #expect(WebSearch.title(for: "  hello world  ") == "Search the web for \"hello world\"")
        #expect(WebSearch.title(for: "zzzz") == "Search the web for \"zzzz\"")
        #expect(WebSearch.title(for: "") == "Search the web for \"\"")
        #expect(WebSearch.title(for: "swift").contains("\u{22}swift\u{22}"))
    }

    @Test func fallbackRowAppearsForAlphanumericQueryWithNoLocalMatches() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let view = try Fixture.firstPresentedView(driver.send(.queryChanged("zzzz")))
        let search = try #require(Fixture.searchView(view))
        #expect(search.sections.count == 1)
        #expect(search.sections.first?.title == nil)
        let row = try #require(search.sections.first?.rows.first)
        #expect(search.sections.first?.rows.count == 1)
        #expect(row.id == .webSearch)
        #expect(row.kind == .webSearch(query: "zzzz"))
        #expect(row.title == "Search the web for \"zzzz\"")
        #expect(row.subtitle == nil)
        #expect(row.categoryTitle == "Web")
        #expect(search.selected == .webSearch)
        #expect(search.emptyMessage == nil)

        let trimmedView = try Fixture.firstPresentedView(driver.send(.queryChanged("  zzzz  ")))
        let trimmed = try #require(Fixture.searchView(trimmedView))
        let trimmedRow = try #require(trimmed.sections.first?.rows.first)
        #expect(trimmedRow.kind == .webSearch(query: "zzzz"))
        #expect(trimmedRow.title == "Search the web for \"zzzz\"")
        #expect(trimmed.selected == .webSearch)
        #expect(trimmed.emptyMessage == nil)
    }

    @Test func punctuationOnlyNoMatchStaysEmptyWithNoResultsMessage() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        for query in ["!!!", "???", "!!%", "=", "-", "_", "--", " - "] {
            let view = try Fixture.firstPresentedView(driver.send(.queryChanged(query)))
            let search = try #require(Fixture.searchView(view))
            #expect(search.sections.isEmpty, "query \(query)")
            #expect(search.selected == nil, "query \(query)")
            #expect(search.emptyMessage == "No results for \"\(query)\".", "query \(query)")
        }
    }

    @Test func noFallbackWhenCalculatorOrLocalRowsExist() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))

        let calcView = try Fixture.firstPresentedView(driver.send(.queryChanged("50%")))
        let calc = try #require(Fixture.searchView(calcView))
        #expect(calc.sections.first?.rows.map(\.id) == [.calculator])
        #expect(calc.selected == .calculator)

        let invalidCalcView = try Fixture.firstPresentedView(driver.send(.queryChanged("1/0")))
        let invalidCalc = try #require(Fixture.searchView(invalidCalcView))
        #expect(invalidCalc.sections.first?.rows.map(\.id) == [.webSearch])
        #expect(invalidCalc.selected == .webSearch)

        _ = driver.send(.applicationsUpdated([Fixture.app("Zapp")]))
        let appView = try Fixture.firstPresentedView(driver.send(.queryChanged("zapp")))
        let appSearch = try #require(Fixture.searchView(appView))
        #expect(appSearch.sections.first?.rows.map(\.id) == [.application(Fixture.app("Zapp").id)])
        #expect(appSearch.selected == .application(Fixture.app("Zapp").id))

        _ = driver.send(.queryChanged("zfile"))
        let file = Fixture.fileItem("zfile.txt")
        let updated = try Fixture.firstPresentedView(driver.send(.fileResultsUpdated(query: "zfile", items: [file])))
        let fileSearch = try #require(Fixture.searchView(updated))
        #expect(fileSearch.sections.first?.rows.map(\.id) == [.file(file.path)])
        #expect(fileSearch.selected == .file(file.path))
    }

    @Test func webFallbackRequiresAtLeastOneAlphanumericCharacter() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))

        let letterView = try Fixture.firstPresentedView(driver.send(.queryChanged("!!!a")))
        let letter = try #require(Fixture.searchView(letterView))
        #expect(letter.sections.first?.rows.map(\.kind) == [.webSearch(query: "!!!a")])

        let digitView = try Fixture.firstPresentedView(driver.send(.queryChanged("!!7")))
        let digit = try #require(Fixture.searchView(digitView))
        #expect(digit.sections.first?.rows.map(\.kind) == [.webSearch(query: "!!7")])
    }
}
