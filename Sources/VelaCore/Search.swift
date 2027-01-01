import Foundation

public enum FileSearch {
    public static let minimumQueryLength = 2

    public static func isSearchable(_ query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count >= minimumQueryLength
    }

    public static func title(for query: String) -> String {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return "Search for \"\(trimmed)\" on files"
    }
}

public enum WebSearch {
    public static func url(for query: String) -> URL? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var components = URLComponents()
        components.scheme = "https"
        components.host = "www.google.com"
        components.path = "/search"
        components.queryItems = [URLQueryItem(name: "q", value: trimmed)]
        // Google decodes query strings as form data, where a literal plus means space.
        if let encoded = components.percentEncodedQuery {
            components.percentEncodedQuery = encoded.replacingOccurrences(of: "+", with: "%2B")
        }
        return components.url
    }

    public static func title(for query: String) -> String {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return "Search the web for \"\(trimmed)\""
    }
}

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

    static func score(query: String, application: ApplicationItem) -> Int? {
        nameScore(query: query, name: application.name, weight: 120)
    }

    static func score(query: String, setting: SystemSettingItem) -> Int? {
        titleAndKeywordScore(query: query, title: setting.name, keywords: setting.keywords)
    }

    static func score(query: String, action: SystemAction) -> Int? {
        titleAndKeywordScore(query: query, title: action.title, keywords: action.keywords)
    }

    static func score(query: String, file: FileItem) -> Int? {
        nameScore(query: query, name: file.name, weight: 100)
    }

    private static func titleAndKeywordScore(query: String, title rawTitle: String, keywords: [String]) -> Int? {
        let queryTokens = tokens(for: query)
        guard !queryTokens.isEmpty else { return nil }
        var total = 0
        for token in queryTokens {
            var best = fieldScore(token: token, in: rawTitle) * 120
            for keyword in keywords {
                best = max(best, fieldScore(token: token, in: keyword) * 60)
            }
            guard best > 0 else { return nil }
            total += best
        }
        let whole = wholeQuery(query)
        guard !whole.isEmpty else { return nil }
        let title = normalize(rawTitle)
        if title == whole {
            total += 120
        } else if title.hasPrefix(whole) {
            total += 60
        }
        if keywords.contains(where: { normalize($0) == whole }) {
            total += 40
        }
        return total
    }

    private static func nameScore(query: String, name: String, weight: Int) -> Int? {
        let queryTokens = tokens(for: query)
        guard !queryTokens.isEmpty else { return nil }
        var total = 0
        for token in queryTokens {
            let score = fieldScore(token: token, in: name) * weight
            guard score > 0 else { return nil }
            total += score
        }
        let whole = wholeQuery(query)
        guard !whole.isEmpty else { return nil }
        let normalizedName = normalize(name)
        if normalizedName == whole {
            total += 120
        } else if normalizedName.hasPrefix(whole) {
            total += 60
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
    /// Blank queries return every enabled command in catalog order.
    public func ranked(matching query: String, disabledCommands: Set<CommandID> = []) -> [CommandID] {
        let available = disabledCommands.isEmpty
            ? commands
            : commands.filter { !disabledCommands.contains($0.id) }
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return available.map(\.id)
        }
        let scored: [(index: Int, id: CommandID, score: Int)] = available.enumerated().compactMap { index, command in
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
    static let maxLocalRows = 40
    static let maxFileSearchRows = 40
    private static let locale = Locale(identifier: "en_US_POSIX")

    static func sections(
        catalog: CommandCatalog,
        recents: [CommandID],
        query: String,
        applications: [ApplicationItem] = [],
        settings: [SystemSettingItem] = [],
        disabledCommands: Set<CommandID> = []
    ) -> [ResultSection] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return defaultSections(catalog: catalog, recents: recents, disabledCommands: disabledCommands)
        }
        let calculation = Calculator.evaluate(query)
        let local = localRows(
            catalog: catalog,
            query: query,
            applications: applications,
            settings: settings,
            disabledCommands: disabledCommands
        )
        var rows: [SearchRow] = []
        if let calculation {
            rows.append(calculatorRow(query: query, result: calculation))
        }
        rows.append(contentsOf: local)
        if FileSearch.isSearchable(query) {
            rows.append(fileSearchRow(query: trimmed))
        }
        if calculation == nil, local.isEmpty, trimmed.contains(where: { $0.isLetter || $0.isNumber }) {
            rows.append(webRow(query: trimmed))
        }
        guard !rows.isEmpty else { return [] }
        return [ResultSection(id: "matches", title: nil, rows: rows)]
    }

    static func defaultSections(
        catalog: CommandCatalog,
        recents: [CommandID],
        disabledCommands: Set<CommandID> = []
    ) -> [ResultSection] {
        var used = Set<CommandID>()
        var recentRows: [SearchRow] = []
        for id in recents {
            guard recentRows.count < 5, !used.contains(id), !disabledCommands.contains(id),
                  let command = catalog[id] else { continue }
            used.insert(id)
            recentRows.append(commandRow(for: command))
        }
        var sections: [ResultSection] = []
        if !recentRows.isEmpty {
            sections.append(ResultSection(id: "recent", title: "Recent", rows: recentRows))
        }
        for category in CommandCategory.allCases {
            let rows = catalog.commands
                .filter { $0.category == category && !used.contains($0.id) && !disabledCommands.contains($0.id) }
                .map(commandRow(for:))
            if !rows.isEmpty {
                sections.append(ResultSection(id: category.rawValue, title: category.title, rows: rows))
            }
        }
        return sections
    }

    static func flatRows(
        catalog: CommandCatalog,
        recents: [CommandID],
        query: String,
        applications: [ApplicationItem] = [],
        settings: [SystemSettingItem] = [],
        disabledCommands: Set<CommandID> = []
    ) -> [SearchRow] {
        sections(
            catalog: catalog,
            recents: recents,
            query: query,
            applications: applications,
            settings: settings,
            disabledCommands: disabledCommands
        ).flatMap(\.rows)
    }

    static func firstRowID(
        catalog: CommandCatalog,
        recents: [CommandID],
        query: String,
        applications: [ApplicationItem] = [],
        settings: [SystemSettingItem] = [],
        disabledCommands: Set<CommandID> = []
    ) -> ResultID? {
        sections(
            catalog: catalog,
            recents: recents,
            query: query,
            applications: applications,
            settings: settings,
            disabledCommands: disabledCommands
        ).first?.rows.first?.id
    }

    static func fileSearchRows(query: String, files: [FileItem]) -> [SearchRow] {
        let scored: [(index: Int, file: FileItem, score: Int)] = files.enumerated().compactMap { index, file in
            guard let score = FuzzySearch.score(query: query, file: file) else { return nil }
            return (index, file, score)
        }
        return scored
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                let comparison = lhs.file.name.compare(
                    rhs.file.name,
                    options: [.caseInsensitive],
                    range: nil,
                    locale: locale
                )
                if comparison != .orderedSame { return comparison == .orderedAscending }
                if lhs.file.path != rhs.file.path { return lhs.file.path < rhs.file.path }
                return lhs.index < rhs.index
            }
            .prefix(maxFileSearchRows)
            .map { fileRow(for: $0.file) }
    }

    static func commandRow(for command: Command) -> SearchRow {
        SearchRow(
            id: .command(command.id),
            kind: .command(command.id, command.category),
            title: command.title,
            subtitle: nil,
            categoryTitle: command.category.title
        )
    }

    static func applicationRow(for item: ApplicationItem) -> SearchRow {
        SearchRow(
            id: .application(item.id),
            kind: .application(item),
            title: item.name,
            subtitle: nil,
            categoryTitle: "Application"
        )
    }

    static func settingRow(for item: SystemSettingItem) -> SearchRow {
        SearchRow(
            id: .setting(item.id),
            kind: .setting(item),
            title: item.name,
            subtitle: nil,
            categoryTitle: "Setting"
        )
    }

    static func systemActionRow(for action: SystemAction) -> SearchRow {
        SearchRow(
            id: .systemAction(action),
            kind: .systemAction(action),
            title: action.title,
            subtitle: nil,
            categoryTitle: action.categoryTitle
        )
    }

    static func fileRow(for item: FileItem) -> SearchRow {
        SearchRow(
            id: .file(item.path),
            kind: .file(item),
            title: item.name,
            subtitle: item.directory,
            categoryTitle: item.isDirectory ? "Folder" : "File"
        )
    }

    private static func fileSearchRow(query: String) -> SearchRow {
        SearchRow(
            id: .fileSearch,
            kind: .fileSearch(query: query),
            title: FileSearch.title(for: query),
            subtitle: nil,
            categoryTitle: "Files"
        )
    }

    private static func calculatorRow(query: String, result: String) -> SearchRow {
        var expression = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if expression.hasPrefix("=") {
            expression = String(expression.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return SearchRow(
            id: .calculator,
            kind: .calculator(expression: expression, result: result),
            title: result,
            subtitle: expression,
            categoryTitle: "Calculator"
        )
    }

    private static func webRow(query: String) -> SearchRow {
        SearchRow(
            id: .webSearch,
            kind: .webSearch(query: query),
            title: WebSearch.title(for: query),
            subtitle: nil,
            categoryTitle: "Web"
        )
    }

    private enum CandidateKind: Int, Comparable {
        case systemAction
        case command
        case application
        case setting

        static func < (lhs: CandidateKind, rhs: CandidateKind) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    private struct Candidate {
        let row: SearchRow
        let score: Int
        let priority: CandidateKind
        let name: String?
        let identifier: String
        let order: Int
    }

    private static func localRows(
        catalog: CommandCatalog,
        query: String,
        applications: [ApplicationItem],
        settings: [SystemSettingItem],
        disabledCommands: Set<CommandID>
    ) -> [SearchRow] {
        var candidates: [Candidate] = []
        for (index, command) in catalog.commands.enumerated() {
            guard !disabledCommands.contains(command.id),
                  let score = FuzzySearch.score(query: query, command: command) else { continue }
            candidates.append(Candidate(
                row: commandRow(for: command),
                score: score,
                priority: .command,
                name: nil,
                identifier: "",
                order: index
            ))
        }
        for (index, item) in applications.enumerated() {
            guard let score = FuzzySearch.score(query: query, application: item) else { continue }
            candidates.append(Candidate(
                row: applicationRow(for: item),
                score: score,
                priority: .application,
                name: item.name,
                identifier: item.id,
                order: index
            ))
        }
        for (index, item) in settings.enumerated() {
            guard let score = FuzzySearch.score(query: query, setting: item) else { continue }
            candidates.append(Candidate(
                row: settingRow(for: item),
                score: score,
                priority: .setting,
                name: item.name,
                identifier: item.id,
                order: index
            ))
        }
        for (index, action) in SystemAction.allCases.enumerated() {
            guard let score = FuzzySearch.score(query: query, action: action) else { continue }
            candidates.append(Candidate(
                row: systemActionRow(for: action),
                score: score,
                priority: .systemAction,
                name: nil,
                identifier: action.rawValue,
                order: index
            ))
        }
        candidates.sort(by: ordered)
        return candidates.prefix(maxLocalRows).map(\.row)
    }

    private static func ordered(_ lhs: Candidate, _ rhs: Candidate) -> Bool {
        if lhs.score != rhs.score { return lhs.score > rhs.score }
        if lhs.priority != rhs.priority { return lhs.priority < rhs.priority }
        if let lhsName = lhs.name, let rhsName = rhs.name {
            let comparison = lhsName.compare(
                rhsName,
                options: [.caseInsensitive],
                range: nil,
                locale: locale
            )
            if comparison != .orderedSame { return comparison == .orderedAscending }
            if lhs.identifier != rhs.identifier { return lhs.identifier < rhs.identifier }
        }
        return lhs.order < rhs.order
    }
}
