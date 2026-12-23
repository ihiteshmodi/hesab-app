/// The Expenses list of a trip, with the "hide refunded" choice applied.
public struct TripExpenseList: Equatable, Sendable {
    public let shown: [TripExpense]
    /// How many expenses cost nothing; the button to hide or show them is only offered above 0.
    public let refundedCount: Int
}

public struct TripPlanRow: Equatable, Sendable {
    /// Whole, with every part, so its amount and editing are unaffected by what is hidden.
    public let item: TripPlanItem
    public let shownParts: [TripPlanPayment]
}

/// The Plan list of a trip and its travel legs, with the "hide refunded" choice applied.
public struct TripPlanList: Equatable, Sendable {
    public let rows: [TripPlanRow]
    public let itinerary: [TripLeg]
    /// Refunded items, plus refunded parts of items that are not wholly refunded.
    public let refundedCount: Int
}

public extension TripSummary {
    func expenseList(hidingRefunded: Bool) -> TripExpenseList {
        let refunded = Set(expenses.filter { $0.isFullyRefunded(in: trip) }.map(\.id))
        return TripExpenseList(
            shown: hidingRefunded ? expenses.filter { !refunded.contains($0.id) } : expenses, refundedCount: refunded.count
        )
    }

    func planList(hidingRefunded: Bool) -> TripPlanList {
        let hiddenItems = hidingRefunded ? plan.refundedItemIDs : []
        let hiddenParts = hidingRefunded ? plan.refundedPartIDs : []
        let rows = plan.items.filter { !hiddenItems.contains($0.id) }
            .map { item in TripPlanRow(item: item, shownParts: item.payments.filter { !hiddenParts.contains($0.id) }) }
        let partsOfOtherItems = plan.items.filter { !plan.refundedItemIDs.contains($0.id) }
            .flatMap(\.payments).filter { plan.refundedPartIDs.contains($0.id) }
        return TripPlanList(
            rows: rows, itinerary: plan.itinerary.filter { !hiddenItems.contains($0.itemID) },
            refundedCount: plan.refundedItemIDs.count + partsOfOtherItems.count
        )
    }
}
