public enum RefundState: Equatable, Sendable {
    case notRefundable
    case pending
    case settled(received: Money)
}

public enum RefundError: Error, Equatable, Sendable {
    case paidBySomeoneElse
    case paidBySomeoneElseNeedsUnmarkingFirst
    case notRefundable
    case settlementMustBeUndoneFirst
    case receivedNegative
    case receivedMoreThan(Money)

    public var message: String {
        switch self {
        case .paidBySomeoneElse: "Only expenses you paid for can be refunded."
        case .paidBySomeoneElseNeedsUnmarkingFirst: "Unmark it as refundable first. Only expenses you paid for can be refunded."
        case .notRefundable: "Mark it as refundable first."
        case .settlementMustBeUndoneFirst: "Undo the settlement first."
        case .receivedNegative: "Enter an amount of 0 or more"
        case .receivedMoreThan(let amount): "Received can't be more than \(IndianMoneyFormat.plain(amount))"
        }
    }
}

/// The refund lifecycle: not refundable, pending, settled. Each arrow is one method; the others throw.
extension Expense {
    func markedRefundable() throws -> Expense {
        guard refund == .notRefundable else { return self }
        return with(refund: .pending)
    }

    func receiving(_ received: Money) throws -> Expense {
        guard refund != .notRefundable else { throw RefundError.notRefundable }
        guard received >= .zero else { throw RefundError.receivedNegative }
        guard received <= amount else { throw RefundError.receivedMoreThan(amount) }
        return with(refund: .settled(received: received))
    }

    func settlementUndone() -> Expense {
        guard case .settled = refund else { return self }
        return with(refund: .pending)
    }

    func unmarked() throws -> Expense {
        if case .settled = refund { throw RefundError.settlementMustBeUndoneFirst }
        return with(refund: .notRefundable)
    }

    /// An edit keeps the refund state, but may not break its rules.
    func edited(to edit: Expense) throws -> Expense {
        if case .settled(let received) = refund, received > edit.amount { throw RefundError.receivedMoreThan(edit.amount) }
        return edit.with(refund: refund)
    }

    private func with(refund: RefundState) -> Expense {
        Expense(
            id: id, date: date, description: description, amount: amount, category: category,
            subCategory: subCategory, entity: entity, spentFor: spentFor, tags: tags,
            paymentMethod: paymentMethod, notes: notes, refund: refund, keptAsCash: keptAsCash, foreign: foreign
        )
    }
}

extension TripExpense {
    func markedRefundable() throws -> TripExpense {
        guard paidBy == .me else { throw RefundError.paidBySomeoneElse }
        guard refund == .notRefundable else { return self }
        return with(refund: .pending)
    }

    func receiving(_ received: Money, max: Money) throws -> TripExpense {
        guard refund != .notRefundable else { throw RefundError.notRefundable }
        guard received >= .zero else { throw RefundError.receivedNegative }
        guard received <= max else { throw RefundError.receivedMoreThan(max) }
        return with(refund: .settled(received: received))
    }

    func settlementUndone() -> TripExpense {
        guard case .settled = refund else { return self }
        return with(refund: .pending)
    }

    func unmarked() throws -> TripExpense {
        if case .settled = refund { throw RefundError.settlementMustBeUndoneFirst }
        return with(refund: .notRefundable)
    }

    /// `received` and `newMax` are in the unit the refund will have after the edit.
    func validateEdit(paidBy newPaidBy: Participant, received: Money?, newMax: Money) throws {
        if refund != .notRefundable, newPaidBy != .me { throw RefundError.paidBySomeoneElseNeedsUnmarkingFirst }
        if let received, received > newMax { throw RefundError.receivedMoreThan(newMax) }
    }

    private func with(refund: RefundState) -> TripExpense {
        TripExpense(
            id: id, tripID: tripID, description: description, date: date, amount: amount, paidBy: paidBy,
            paidWith: paidWith, shares: shares, paidInHome: paidInHome, tag: tag, category: category,
            subCategory: subCategory, note: note, hasReceipt: hasReceipt, refund: refund,
            paymentMethod: paymentMethod, shop: shop, spentFor: spentFor, cashCostHome: cashCostHome
        )
    }

    func valued(atCashCost cost: Money) -> TripExpense {
        TripExpense(
            id: id, tripID: tripID, description: description, date: date, amount: amount, paidBy: paidBy,
            paidWith: paidWith, shares: shares, paidInHome: paidInHome, tag: tag, category: category,
            subCategory: subCategory, note: note, hasReceipt: hasReceipt, refund: refund,
            paymentMethod: paymentMethod, shop: shop, spentFor: spentFor, cashCostHome: cost
        )
    }
}
