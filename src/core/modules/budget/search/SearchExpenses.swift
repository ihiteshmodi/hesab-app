public struct SearchMonth: Equatable, Sendable {
    public let month: CalendarDate.YearMonth
    /// Newest first.
    public let expenses: [Expense]
}

public struct SearchResults: Equatable, Sendable {
    /// Newest month first.
    public let groups: [SearchMonth]
    /// What the matching expenses really cost, after refunds.
    public let total: Money
    /// How many expenses matched, including any not shown.
    public let matchCount: Int

    public init(groups: [SearchMonth], total: Money, matchCount: Int? = nil) {
        self.groups = groups
        self.total = total
        self.matchCount = matchCount ?? groups.reduce(0) { $0 + $1.expenses.count }
    }

    /// Only the newest `limit` expenses, so a long list is not all drawn at once; the total and count still cover every match.
    public func showing(first limit: Int) -> SearchResults {
        guard groups.reduce(0, { $0 + $1.expenses.count }) > limit else { return self }
        var left = limit
        var kept: [SearchMonth] = []
        for group in groups where left > 0 {
            let part = Array(group.expenses.prefix(left))
            kept.append(SearchMonth(month: group.month, expenses: part))
            left -= part.count
        }
        return SearchResults(groups: kept, total: total, matchCount: matchCount)
    }
}

public struct SearchExpenses: Sendable {
    let expenses: ExpenseRepository

    /// Matches the description, entity, category, notes or amount, ignoring case.
    public func callAsFunction(_ typed: String) throws -> SearchResults {
        let text = typed.trimmed.lowercased()
        guard !text.isEmpty else { return SearchResults(groups: [], total: .zero) }
        let amountText = text.filter { $0 != "," && $0 != "₹" && !$0.isWhitespace }
        let matching = try expenses.all().filter { expense in
            let words = [expense.description, expense.entity ?? "", expense.category, expense.subCategory ?? "", expense.notes]
            return words.contains { $0.lowercased().contains(text) }
                || (amountText.allSatisfy { $0.isNumber || $0 == "." } && Self.digits(expense.amount).contains(amountText))
        }
        let groups = Dictionary(grouping: matching, by: { $0.date.yearMonth }).map { month, items in
            SearchMonth(month: month, expenses: items.sorted { ($0.date, $0.id ?? 0) > ($1.date, $1.id ?? 0) })
        }
        return SearchResults(
            groups: groups.sorted { $0.month > $1.month }, total: matching.reduce(.zero) { $0 + $1.netAmount }
        )
    }

    /// "1250" or "1250.50": the amount as typed without grouping.
    static func digits(_ money: Money) -> String {
        let paise = money.paise % 100
        return paise == 0 ? String(money.paise / 100) : "\(money.paise / 100).\(paise < 10 ? "0" : "")\(paise)"
    }
}

public struct IncomeSearchResults: Equatable, Sendable {
    /// Newest first.
    public let entries: [IncomeEntry]
    /// Money that came in; moves into savings are not counted.
    public let total: Money

    public init(entries: [IncomeEntry], total: Money) {
        self.entries = entries
        self.total = total
    }
}

public struct SearchIncome: Sendable {
    let income: IncomeRepository

    /// Matches the note, the type's name or the amount, ignoring case.
    public func callAsFunction(_ typed: String) throws -> IncomeSearchResults {
        let text = typed.trimmed.lowercased()
        guard !text.isEmpty else { return IncomeSearchResults(entries: [], total: .zero) }
        let amountText = text.filter { $0 != "," && $0 != "₹" && !$0.isWhitespace }
        let matching = try income.all().filter { entry in
            entry.note.lowercased().contains(text) || entry.kind.title.lowercased().contains(text)
                || (amountText.allSatisfy { $0.isNumber || $0 == "." } && SearchExpenses.digits(entry.amount).contains(amountText))
        }
        return IncomeSearchResults(
            entries: matching.sorted { ($0.date, $0.id) > ($1.date, $1.id) },
            total: matching.filter { $0.kind != .savings }.reduce(.zero) { $0 + $1.amount }
        )
    }
}
