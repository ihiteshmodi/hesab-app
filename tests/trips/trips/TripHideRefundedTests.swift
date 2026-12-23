import Foundation
import Testing
@testable import HisaabCore

/// Scenarios from tests/trips/trips/trip-hide-refunded.feature.
struct TripHideRefundedTests {
    private func trip(_ app: BudgetApp, _ name: String) throws -> Trip {
        let trip = try app.createTrip(NewTrip(name: name, category: "Lifestyle"))
        try app.startTrip(trip.id)
        return trip
    }

    @discardableResult
    private func spend(_ app: BudgetApp, _ trip: Trip, _ name: String, _ rupees: Int) throws -> TripExpense {
        try app.addTripExpense(trip.id, NewTripExpense(
            description: name, date: day("2026-10-12"), amount: .rupees(rupees), split: .equal([.me])
        ))
    }

    private func refund(_ app: BudgetApp, _ expense: TripExpense, _ rupees: Int) throws {
        try app.markTripExpenseRefundable(expense.id)
        try app.recordTripExpenseReceived(expense.id, .rupees(rupees))
    }

    /// One fully refunded, one part refunded, one pending and one normal expense.
    private func spiti() throws -> (app: BudgetApp, trip: Trip) {
        let app = try makeApp()
        let spiti = try trip(app, "Spiti")
        try refund(app, try spend(app, spiti, "Winter gloves", 500), 500)
        try refund(app, try spend(app, spiti, "Sweater", 1_200), 200)
        try app.markTripExpenseRefundable(try spend(app, spiti, "Snow shoes", 900).id)
        try spend(app, spiti, "Parking", 100)
        return (app, spiti)
    }

    @Test func everythingIsShownUntilIAskToHide() throws {
        let s = try spiti()

        let list = try s.app.tripSummary(s.trip.id).expenseList(hidingRefunded: try s.app.preferences().hideRefunded)

        #expect(list.shown.count == 4)
        #expect(list.refundedCount == 1)
    }

    @Test func hidingRemovesOnlyFullyRefundedExpenses() throws {
        let s = try spiti()

        let list = try s.app.tripSummary(s.trip.id).expenseList(hidingRefunded: true)

        #expect(Set(list.shown.map(\.description)) == ["Sweater", "Snow shoes", "Parking"])
        #expect(list.refundedCount == 1)
    }

    @Test func hidingChangesNoTotalOrLedgerAmount() throws {
        let s = try spiti()
        let before = try s.app.tripSummary(s.trip.id)

        try s.app.updatePreferences { $0.hideRefunded = true }

        #expect(try s.app.tripSummary(s.trip.id) == before)
    }

    @Test func theChoiceIsRememberedAfterARestart() throws {
        let database = try AppDatabase.inMemory()
        let clock = FixedDayClock(date: day("2026-10-30"))
        try BudgetApp(database: database, clock: clock).updatePreferences { $0.hideRefunded = true }

        #expect(try BudgetApp(database: database, clock: clock).preferences().hideRefunded)
    }

    @Test func aRefundedPlanItemAndItsLegAreHidden() throws {
        let app = try makeApp()
        let lakshwadeep = try trip(app, "Lakshwadeep")
        let back = try app.addTripPlanItem(lakshwadeep.id, NewTripPlanItem(description: "Flights - agatti to goa", amount: .rupees(6_012)))
        try app.addTripLeg(back.id, NewTripLeg(from: "Agatti", to: "Goa"))
        let onward = try app.addTripPlanItem(lakshwadeep.id, NewTripPlanItem(description: "Flight - goa to agatti", amount: .rupees(8_000)))
        try app.addTripLeg(onward.id, NewTripLeg(from: "Goa", to: "Agatti"))
        try refund(app, try app.markTripPlanItemPaid(back.id), 6_012)

        let list = try app.tripSummary(lakshwadeep.id).planList(hidingRefunded: true)

        #expect(list.rows.map(\.item.id) == [onward.id])
        #expect(list.itinerary.map(\.from) == ["Goa"])
        #expect(list.refundedCount == 1)
    }

    @Test func onlyTheRefundedPartOfAPlanItemIsHidden() throws {
        let app = try makeApp()
        let goa = try trip(app, "Goa")
        let resort = try app.addTripPlanItem(goa.id, NewTripPlanItem(
            description: "Resort", amount: nil,
            payments: [NewTripPlanPayment(label: "Advance", amount: .rupees(4_000)), NewTripPlanPayment(label: "Balance", amount: .rupees(6_000))]
        ))
        let advance = try #require(resort.payments.first { $0.label == "Advance" })
        try refund(app, try app.markTripPlanPaymentPaid(advance.id), 4_000)

        let list = try app.tripSummary(goa.id).planList(hidingRefunded: true)

        #expect(list.rows.map(\.shownParts).map { $0.map(\.label) } == [["Balance"]])
        #expect(list.rows.first?.item.amount == .rupees(10_000))
        #expect(list.refundedCount == 1)
    }

    @Test func aPartlyPaidItemWhoseEveryPartIsRefundedCountsOnce() throws {
        let app = try makeApp()
        let goa = try trip(app, "Goa")
        let resort = try app.addTripPlanItem(goa.id, NewTripPlanItem(
            description: "Resort", amount: nil,
            payments: [NewTripPlanPayment(label: "Advance", amount: .rupees(4_000)), NewTripPlanPayment(label: "Balance", amount: .rupees(6_000))]
        ))
        for part in resort.payments {
            let expense = try app.markTripPlanPaymentPaid(part.id)
            try app.markTripExpenseRefundable(expense.id)
            try app.recordTripExpenseReceived(expense.id, expense.amount)
        }

        let list = try app.tripSummary(goa.id).planList(hidingRefunded: true)

        #expect(list.rows.isEmpty)
        #expect(list.refundedCount == 1)
    }

    @Test func nothingIsOfferedOrHiddenWhenNothingIsRefunded() throws {
        let app = try makeApp()
        let goa = try trip(app, "Goa")
        try spend(app, goa, "Parking", 100)
        try app.addTripPlanItem(goa.id, NewTripPlanItem(description: "Hotel", amount: .rupees(500)))

        let summary = try app.tripSummary(goa.id)

        #expect(summary.expenseList(hidingRefunded: true).shown.count == 1)
        #expect(summary.expenseList(hidingRefunded: true).refundedCount == 0)
        #expect(summary.planList(hidingRefunded: true).rows.count == 1)
        #expect(summary.planList(hidingRefunded: true).refundedCount == 0)
    }

    @Test func aTripWithEverythingRefundedHasNothingLeftToShow() throws {
        let app = try makeApp()
        let goa = try trip(app, "Goa")
        try refund(app, try spend(app, goa, "Gloves", 500), 500)

        let list = try app.tripSummary(goa.id).expenseList(hidingRefunded: true)

        #expect(list.shown.isEmpty)
        #expect(list.refundedCount == 1)
    }
}
