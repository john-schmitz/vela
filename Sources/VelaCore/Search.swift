import Foundation

enum FuzzySearch {
    private static let locale = Locale(identifier: "en_US_POSIX")

    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: locale).lowercased()
    }

    static func tokens(for query: String) -> [String] {
        normalize(query)
            .split(whereSeparator: { $0.isWhitespace || $0 == "-" || $0 == "_" })
            .map(String.init)
    }

    static func wholeQuery(_ query: String) -> String {
        normalize(query)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    static func score(query: String, command: Command) -> Int? {
        let queryTokens = tokens(for: query)
        guard !queryTokens.isEmpty else { return nil }
        var total = 0
        for token in queryTokens {
            let best = tokenScore(token: token, command: command)
            guard best > 0 else { return nil }
            total += best
        }
        let whole = wholeQuery(query)
        guard !whole.isEmpty else { return nil }
        let title = normalize(command.title)
        if title == whole {
            total += 120
        } else if title.hasPrefix(whole) {
            total += 60
        }
        if command.keywords.contains(where: { normalize($0) == whole }) {
            total += 40
        }
        return total
    }

    private static func tokenScore(token: String, command: Command) -> Int {
        var best = fieldScore(token: token, in: command.title) * 100
        for keyword in command.keywords {
            best = max(best, fieldScore(token: token, in: keyword) * 60)
        }
        best = max(best, fieldScore(token: token, in: command.category.title) * 30)
        return best
    }

    static func fieldScore(token: String, in rawField: String) -> Int {
        let field = normalize(rawField)
        guard !field.isEmpty, !token.isEmpty else { return 0 }
        if field == token { return 100 }
        if field.hasPrefix(token) { return 70 }
        if containsAtWordBoundary(token, in: field) { return 50 }
        if field.contains(token) { return 30 }
        return subsequenceScore(token: token, in: field) ?? 0
    }

    private static func containsAtWordBoundary(_ token: String, in field: String) -> Bool {
        let fieldChars = Array(field)
        let tokenChars = Array(token)
        guard tokenChars.count <= fieldChars.count else { return false }
        for start in 0...(fieldChars.count - tokenChars.count) {
            guard fieldChars[start] == tokenChars[0] else { continue }
            var matches = true
            if tokenChars.count > 1 {
                for offset in 1..<tokenChars.count where fieldChars[start + offset] != tokenChars[offset] {
                    matches = false
                    break
                }
            }
            guard matches else { continue }
            if start == 0 { return true }
            let previous = fieldChars[start - 1]
            if !previous.isLetter && !previous.isNumber { return true }
        }
        return false
    }

    private static func subsequenceScore(token: String, in field: String) -> Int? {
        let tokenChars = Array(token)
        let fieldChars = Array(field)
        var tokenIndex = 0
        var positions: [Int] = []
        for (fieldIndex, character) in fieldChars.enumerated() {
            guard tokenIndex < tokenChars.count else { break }
            if character == tokenChars[tokenIndex] {
                positions.append(fieldIndex)
                tokenIndex += 1
            }
        }
        guard tokenIndex == tokenChars.count, let first = positions.first else { return nil }
        var score = 10
        if positions.count > 1 {
            for index in 1..<positions.count where positions[index] == positions[index - 1] + 1 {
                score += 2
            }
        }
        score -= first
        return max(0, score)
    }
}

extension CommandCatalog {
    /// Non-empty queries return matches sorted by score descending with ties in catalog order.
    /// Blank queries return every command in catalog order.
    public func ranked(matching query: String) -> [CommandID] {
        if FuzzySearch.tokens(for: query).isEmpty {
            return commands.map(\.id)
        }
        let scored: [(index: Int, id: CommandID, score: Int)] = commands.enumerated().compactMap { index, command in
            guard let score = FuzzySearch.score(query: query, command: command) else { return nil }
            return (index, command.id, score)
        }
        return scored
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                return lhs.index < rhs.index
            }
            .map(\.id)
    }
}

enum SearchResults {
    static func sections(catalog: CommandCatalog, recents: [CommandID], query: String) -> [ResultSection] {
        guard !FuzzySearch.tokens(for: query).isEmpty else {
            return defaultSections(catalog: catalog, recents: recents)
        }
        let rows = catalog.ranked(matching: query).compactMap { catalog[$0] }.map(row(for:))
        guard !rows.isEmpty else { return [] }
        return [ResultSection(title: nil, rows: rows)]
    }

    static func defaultSections(catalog: CommandCatalog, recents: [CommandID]) -> [ResultSection] {
        var used = Set<CommandID>()
        var recentRows: [SearchRow] = []
        for id in recents {
            guard recentRows.count < 5, !used.contains(id), let command = catalog[id] else { continue }
            used.insert(id)
            recentRows.append(row(for: command))
        }
        var sections: [ResultSection] = []
        if !recentRows.isEmpty {
            sections.append(ResultSection(title: "Recent", rows: recentRows))
        }
        for category in CommandCategory.allCases {
            let rows = catalog.commands
                .filter { $0.category == category && !used.contains($0.id) }
                .map(row(for:))
            if !rows.isEmpty {
                sections.append(ResultSection(title: category.title, rows: rows))
            }
        }
        return sections
    }

    static func flatRows(catalog: CommandCatalog, recents: [CommandID], query: String) -> [SearchRow] {
        sections(catalog: catalog, recents: recents, query: query).flatMap(\.rows)
    }

    static func firstRowID(catalog: CommandCatalog, recents: [CommandID], query: String) -> CommandID? {
        sections(catalog: catalog, recents: recents, query: query).first?.rows.first?.command
    }

    static func row(for command: Command) -> SearchRow {
        SearchRow(
            command: command.id,
            title: command.title,
            category: command.category.title,
            takesArgument: command.takesArgument
        )
    }
}
