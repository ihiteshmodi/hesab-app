import Foundation
import Testing
@testable import HisaabCore

/// Scenarios from tests/trips/trips/trip-plan-refunds.feature.
struct TripPlanRefundTests {
    private struct Lakshwadeep {
        let app: BudgetApp
        let trip: Trip

        func plan() throws -> TripPlan { try app.tripSummary(trip.id).plan }

        @discardableResult
        func planned(_ name: String, _ rupees: Int, tag: String = "", category: String = "") throws -> TripPlanItem {
            try app.addTripPlanItem(trip.id, NewTripPlanItem(description: name, amount: .rupees(rupees), tag: tag, category: category))
        }

        @discardableResult
        func paid(_ item: TripPlanItem, for rupees: Int? = nil) throws -> TripExpense {
            try app.markTripPlanItemPaid(item.id, PlanItemPayment(amount: rupees.map { .rupees($0) }))
        }

        func refund(_ expense: TripExpense, _ rupees: Int) throws {
            try app.markTripExpenseRefundable(expense.id)
            try app.recordTripExpenseReceived(expense.id, .rupees(rupees))
        }
    }

    private func started(currency: String? = nil, rate: String? = nil) throws -> Lakshwadeep {
        let app = try makeApp()
        let trip = try app.createTrip(NewTrip(
            name: "Lakshwadeep", currency: currency, rate: rate.flatMap { Decimal(string: $0) }, category: "Lifestyle"
        ))
        try app.startTrip(trip.id)
        return Lakshwadeep(app: app, trip: trip)
    }

    @Test func aFullyRefundedFlightStaysListedButNoLongerCounts() throws {
        let l = try started()
        try l.planned("Lakscuba course", 75_000)
        try l.planned("Flight - goa to agatti", 8_000)
        let back = try l.planned("Flights - agatti to goa", 6_012)
        try l.planned("Flights - agatti to goa", 13_638)
        let expense = try l.paid(back)

        try l.refund(expense, 6_012)

        let plan = try l.plan()
        #expect(plan.plannedTotal == .rupees(96_638))
        #expect(plan.pendingTotal == .rupees(96_638))
        #expect(plan.items.contains { $0.id == back.id })
        #expect(plan.refundedItemIDs == [back.id])
    }

    @Test(arguments: [
        (planned: 6_012, paid: 6_012, received: 5_000, counts: 1_012),
        (planned: 8_000, paid: 7_500, received: 500, counts: 7_000),
        (planned: 6_012, paid: 6_012, received: 0, counts: 6_012),
        (planned: 8_000, paid: 7_500, received: 0, counts: 8_000),
    ])
    func aSettledRefundCountsOnlyWhatWasLost(planned: Int, paid: Int, received: Int, counts: Int) throws {
        let l = try started()
        let expense = try l.paid(try l.planned("Jacket", planned), for: paid)

        try l.refund(expense, received)

        #expect(try l.plan().plannedTotal == .rupees(counts))
        #expect(try l.plan().refundedItemIDs.isEmpty)
    }

    @Test func aRefundNotReceivedYetStillCounts() throws {
        let l = try started()
        let expense = try l.paid(try l.planned("Flight", 6_012))

        try l.app.markTripExpenseRefundable(expense.id)

        #expect(try l.plan().plannedTotal == .rupees(6_012))
        #expect(try l.plan().refundedItemIDs.isEmpty)
    }

    @Test func undoingARefundCountsTheItemAgain() throws {
        let l = try started()
        let expense = try l.paid(try l.planned("Flight", 6_012))
        try l.refund(expense, 6_012)

        try l.app.undoTripExpenseSettlement(expense.id)

        #expect(try l.plan().plannedTotal == .rupees(6_012))
        #expect(try l.plan().refundedItemIDs.isEmpty)
    }

    @Test func onlyTheRefundedPartOfAnItemDropsOut() throws {
        let l = try started()
        let resort = try l.app.addTripPlanItem(l.trip.id, NewTripPlanItem(
            description: "Resort", amount: nil,
            payments: [NewTripPlanPayment(label: "Advance", amount: .rupees(4_000)), NewTripPlanPayment(label: "Balance", amount: .rupees(6_000))]
        ))
        let advance = try #require(resort.payments.first { $0.label == "Advance" })
        let expense = try l.app.markTripPlanPaymentPaid(advance.id)

        try l.refund(expense, 4_000)

        let plan = try l.plan()
        #expect(plan.plannedTotal == .rupees(6_000))
        #expect(plan.refundedPartIDs == [advance.id])
        #expect(plan.refundedItemIDs.isEmpty)
    }

    @Test func anItemIsRefundedOnceEveryPartIs() throws {
        let l = try started()
        let resort = try l.app.addTripPlanItem(l.trip.id, NewTripPlanItem(
            description: "Resort", amount: nil,
            payments: [NewTripPlanPayment(label: "Advance", amount: .rupees(4_000)), NewTripPlanPayment(label: "Balance", amount: .rupees(6_000))]
        ))

        for part in resort.payments {
            let expense = try l.app.markTripPlanPaymentPaid(part.id)
            try l.app.markTripExpenseRefundable(expense.id)
            try l.app.recordTripExpenseReceived(expense.id, expense.amount)
        }

        #expect(try l.plan().plannedTotal == .zero)
        #expect(try l.plan().refundedItemIDs == [resort.id])
        #expect(try l.app.tripSummary(l.trip.id).stillToPay == .zero)
    }

    @Test func aCategoryOrTagWithOnlyRefundedItemsDropsOutOfTheBreakdowns() throws {
        let l = try started()
        try l.planned("Course", 75_000, tag: "dive", category: "Lifestyle")
        let expense = try l.paid(try l.planned("Flight", 6_012, tag: "return", category: "Transport"))

        try l.refund(expense, 6_012)

        let plan = try l.plan()
        #expect(plan.byCategory.map(\.category) == ["Lifestyle"])
        #expect(plan.byTag.map(\.tag) == ["dive"])
        #expect(plan.categoryProgress.map(\.category) == ["Lifestyle"])
    }

    @Test func theLegsOfARefundedItemAreRefunded() throws {
        let l = try started()
        let back = try l.planned("Flight back", 6_012)
        let onward = try l.planned("Flight there", 8_000)
        let returning = try l.app.addTripLeg(back.id, NewTripLeg(from: "Agatti", to: "Goa"))
        let going = try l.app.addTripLeg(onward.id, NewTripLeg(from: "Goa", to: "Agatti"))

        try l.refund(try l.paid(back), 6_012)

        #expect(try l.plan().isRefunded(returning))
        #expect(try !l.plan().isRefunded(going))
    }

    @Test func aRupeeRefundOnAForeignTripCountsTheLossInTheTripCurrency() throws {
        let l = try started(currency: "IDR", rate: "0.0053")
        let expense = try l.paid(try l.planned("Villa", 1_000_000))

        try l.refund(expense, 2_650)

        #expect(try l.plan().plannedTotal == .rupees(500_000))
        #expect(try l.plan().plannedTotalHome == .rupees(2_650))
    }
}
