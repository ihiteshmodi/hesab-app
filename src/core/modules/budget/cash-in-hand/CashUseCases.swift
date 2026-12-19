public struct GetCashInHand: Sendable {
    let expenses: ExpenseRepository
    let adjustments: CashAdjustmentRepository
    let trips: TripRepository
    let income: IncomeRepository
    let repayments: BorrowingRepository

    public func callAsFunction() throws -> CashInHand {
        CashInHand(
            expenses: try expenses.all(), adjustments: try adjustments.all() + trips.homeCashMovements(),
            borrowings: try income.all(), repayments: try repayments.all(), deposits: try adjustments.deposits()
        )
    }
}

public enum CashError: Error, Equatable, Sendable {
    case amountMissingOrZero
    case notFound(Int64)

    public var message: String {
        switch self {
        case .amountMissingOrZero: "Enter an amount above 0"
        case .notFound: "That cash entry no longer exists."
        }
    }
}

public struct UpdateCashAdjustment: Sendable {
    let adjustments: CashAdjustmentRepository

    public func callAsFunction(_ id: Int64, amount: Money?, note: String, on date: CalendarDate) throws {
        guard let amount, amount != .zero else { throw CashError.amountMissingOrZero }
        let title = note.trimmed
        try adjustments.update(id, date: date, amount: amount, note: title.isEmpty ? "Cash added" : title)
    }
}

public struct DeleteCashAdjustment: Sendable {
    let adjustments: CashAdjustmentRepository

    public func callAsFunction(_ id: Int64) throws { try adjustments.delete(id) }
}

/// Cash that came in some other way, with a title for the list.
public struct AddCash: Sendable {
    let adjustments: CashAdjustmentRepository
    let clock: any DayClock

    public func callAsFunction(_ amount: Money?, note: String, on date: CalendarDate? = nil) throws {
        guard let amount, amount > .zero else { throw CashError.amountMissingOrZero }
        let title = note.trimmed
        try adjustments.add(date: date ?? clock.today(), amount: amount, note: title.isEmpty ? "Cash added" : title)
    }
}

public struct SetCashInHand: Sendable {
    let expenses: ExpenseRepository
    let adjustments: CashAdjustmentRepository
    let trips: TripRepository
    let income: IncomeRepository
    let repayments: BorrowingRepository
    let clock: any DayClock

    /// Records the difference as an adjustment, so the history still adds up.
    public func callAsFunction(to target: Money) throws {
        let current = CashInHand(
            expenses: try expenses.all(), adjustments: try adjustments.all() + trips.homeCashMovements(),
            borrowings: try income.all(), repayments: try repayments.all(), deposits: try adjustments.deposits()
        ).balance
        guard target != current else { return }
        try adjustments.add(date: clock.today(), amount: target - current, note: "Adjustment")
    }
}

/// Takes cash out of the bank to keep: the existing "Cash Withdrawal, kept as cash in hand" expense.
public struct WithdrawCash: Sendable {
    let add: AddExpense

    @discardableResult
    public func callAsFunction(_ amount: Money?, note: String, on date: CalendarDate? = nil) throws -> Expense {
        guard let amount, amount > .zero else { throw CashError.amountMissingOrZero }
        let title = note.trimmed
        return try add(NewExpense(
            date: date, description: title.isEmpty ? "Cash withdrawn" : title, amount: amount, category: "Miscellaneous",
            paymentMethod: .cashWithdrawal, keepAsCash: true
        ))
    }
}

/// Puts cash back in the bank: cash in hand goes down and left to spend goes up. Not income, not an expense.
public struct DepositCash: Sendable {
    let adjustments: CashAdjustmentRepository
    let clock: any DayClock

    public func callAsFunction(_ amount: Money?, note: String, on date: CalendarDate? = nil) throws {
        guard let amount, amount > .zero else { throw CashError.amountMissingOrZero }
        let title = note.trimmed
        try adjustments.addDeposit(date: date ?? clock.today(), amount: amount, note: title.isEmpty ? "Cash deposited" : title)
    }
}

public struct UpdateCashDeposit: Sendable {
    let adjustments: CashAdjustmentRepository

    public func callAsFunction(_ id: Int64, amount: Money?, note: String, on date: CalendarDate) throws {
        guard let amount, amount > .zero else { throw CashError.amountMissingOrZero }
        let title = note.trimmed
        try adjustments.updateDeposit(id, date: date, amount: amount, note: title.isEmpty ? "Cash deposited" : title)
    }
}

public struct DeleteCashDeposit: Sendable {
    let adjustments: CashAdjustmentRepository

    public func callAsFunction(_ id: Int64) throws { try adjustments.deleteDeposit(id) }
}
