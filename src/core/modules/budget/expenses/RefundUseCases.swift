public struct MarkRefundable: Sendable {
    let expenses: ExpenseRepository

    public func callAsFunction(_ id: Int64) throws {
        try expenses.change(id) { try $0.markedRefundable() }
    }
}

public struct RecordReceived: Sendable {
    let expenses: ExpenseRepository

    public func callAsFunction(_ id: Int64, _ received: Money) throws {
        try expenses.change(id) { try $0.receiving(received) }
    }
}

public struct UndoSettlement: Sendable {
    let expenses: ExpenseRepository

    public func callAsFunction(_ id: Int64) throws {
        try expenses.change(id) { $0.settlementUndone() }
    }
}

public struct UnmarkRefundable: Sendable {
    let expenses: ExpenseRepository

    public func callAsFunction(_ id: Int64) throws {
        try expenses.change(id) { try $0.unmarked() }
    }
}

public struct PendingRefundItem: Equatable, Sendable {
    public enum Target: Equatable, Sendable {
        case expense(Int64)
        case tripExpense(tripID: Int64, expenseID: Int64)
    }

    public let target: Target
    public let date: CalendarDate
    public let title: String
    public let amountHome: Money

    public init(target: Target, date: CalendarDate, title: String, amountHome: Money) {
        self.target = target
        self.date = date
        self.title = title
        self.amountHome = amountHome
    }
}

public struct PendingRefunds: Equatable, Sendable {
    /// Oldest first.
    public let expenses: [Expense]
    public let items: [PendingRefundItem]
    public let stillToCome: Money

    init(allExpenses: [Expense], tripItems: [PendingRefundItem] = []) {
        expenses = allExpenses
            .filter { $0.refund == .pending }
            .sorted { ($0.date, $0.id ?? 0) < ($1.date, $1.id ?? 0) }
        var combined: [(date: CalendarDate, rank: Int, order: Int64, item: PendingRefundItem)] = expenses.compactMap { expense in
            expense.id.map {
                (expense.date, 0, $0, PendingRefundItem(target: .expense($0), date: expense.date, title: expense.description, amountHome: expense.amount))
            }
        }
        for (index, item) in tripItems.enumerated() {
            combined.append((item.date, 1, Int64(index), item))
        }
        items = combined.sorted { ($0.date, $0.rank, $0.order) < ($1.date, $1.rank, $1.order) }.map(\.item)
        stillToCome = items.reduce(.zero) { $0 + $1.amountHome }
    }
}

public struct GetPendingRefunds: Sendable {
    let expenses: ExpenseRepository
    let trips: TripStore

    public func callAsFunction() throws -> PendingRefunds {
        PendingRefunds(allExpenses: try expenses.all(), tripItems: try trips.pendingRefundItems())
    }
}

public struct GetExpense: Sendable {
    let expenses: ExpenseRepository

    /// Finds one expense in any month; nil once it has been deleted.
    public func callAsFunction(_ id: Int64) throws -> Expense? {
        try expenses.all().first { $0.id == id }
    }
}
