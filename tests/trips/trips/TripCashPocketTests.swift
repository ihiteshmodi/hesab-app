import Foundation
import Testing
@testable import HisaabCore

/// Scenarios from tests/trips/trips/trip-cash-pockets.feature.
struct TripCashPocketTests {
    private let october = CalendarDate.YearMonth(year: 2026, month: 10)
    private let day12 = day("2026-10-12")

    private func pocket(_ b: Bali, _ currency: String) throws -> TripCashPocket? {
        try b.summary().pockets.first { $0.currency == currency }
    }

    /// USD 1,000 for 83,000 rupees, of which USD 500 became IDR 7,500,000.
    private func holdingIDR() throws -> Bali {
        let b = try bali()
        try b.app.recordTripCashWithdrawal(b.trip.id, currency: "USD", rupeesPaid: .rupees(83_000), received: .rupees(1_000), on: day12)
        try b.app.recordTripCashExchange(b.trip.id, from: "USD", gave: .rupees(500), to: "IDR", got: .rupees(7_500_000), on: day12)
        return b
    }

    @Test func withdrawingUSDBeforeTheTripFillsAUSDPocketAndCountsInTheLedgerEntry() throws {
        let b = try bali()

        try b.app.recordTripCashWithdrawal(b.trip.id, currency: "usd", rupeesPaid: .rupees(83_000), received: .rupees(1_000), on: day12)

        #expect(try pocket(b, "USD")?.cash.balance == .rupees(1_000))
        #expect(try pocket(b, "USD")?.rupeeCost == .rupees(83_000))
        #expect(try pocket(b, "IDR")?.cash.balance == .zero)
        #expect(try ledgerEntry(b.app, named: "Bali trip expenses", in: october) == .rupees(83_000))
    }

    @Test func withdrawingTheTripCurrencyFillsTripCash() throws {
        let b = try bali()

        try b.app.recordTripCashWithdrawal(b.trip.id, rupeesPaid: .rupees(5_300), received: .rupees(1_000_000), on: day12)

        let cash = try b.summary().cash
        #expect(cash.balance == .rupees(1_000_000))
        #expect(cash.lines.first?.kind == .withdrawn)
        #expect(try ledgerEntry(b.app, named: "Bali trip expenses", in: october) == .rupees(5_300))
    }

    @Test func exchangingUSDForIDRMovesCashAndItsCostWithoutTouchingTheLedger() throws {
        let b = try holdingIDR()

        #expect(try pocket(b, "USD")?.cash.balance == .rupees(500))
        #expect(try pocket(b, "USD")?.rupeeCost == .rupees(41_500))
        #expect(try pocket(b, "IDR")?.cash.balance == .rupees(7_500_000))
        #expect(try pocket(b, "IDR")?.rupeeCost == .rupees(41_500))
        #expect(try ledgerEntry(b.app, named: "Bali trip expenses", in: october) == .rupees(83_000))
        #expect(try b.summary().pockets.map(\.currency) == ["IDR", "USD"])
    }

    @Test func theSameExchangeWorksForAnotherPair() throws {
        let b = try bali()
        try b.app.recordTripCashWithdrawal(b.trip.id, currency: "USD", rupeesPaid: .rupees(66_000), received: .rupees(800), on: day12)

        try b.app.recordTripCashExchange(b.trip.id, from: "USD", gave: .rupees(800), to: "VND", got: .rupees(20_000_000), on: day12)

        #expect(try pocket(b, "USD")?.cash.balance == .zero)
        #expect(try pocket(b, "VND")?.cash.balance == .rupees(20_000_000))
        #expect(try pocket(b, "VND")?.rupeeCost == .rupees(66_000))
    }

    @Test func anExchangeCannotGiveMoreThanThePocketHolds() throws {
        let b = try holdingIDR()

        let error = #expect(throws: TripError.self) {
            try b.app.recordTripCashExchange(b.trip.id, from: "USD", gave: .rupees(600), to: "IDR", got: .rupees(9_000_000))
        }

        #expect(error?.message == "You only hold USD 500")
        #expect(try pocket(b, "USD")?.cash.balance == .rupees(500))
    }

    @Test func aCashExpenseIsValuedAtWhatItsCashCost() throws {
        let b = try holdingIDR()

        let dinner = try b.app.addTripExpense(b.trip.id, NewTripExpense(
            description: "Dinner", date: day12, amount: .rupees(450_000), paidWith: .cash, split: .equal([.me])
        ))

        let summary = try b.summary()
        #expect(summary.expenses.first { $0.id == dinner.id }?.grossHome(in: b.trip) == .rupees(2_490))
        #expect(summary.totalSpentHome == .rupees(2_490))
        #expect(try pocket(b, "IDR")?.cash.balance == .rupees(7_050_000))
        #expect(try ledgerEntry(b.app, named: "Bali trip expenses", in: october) == .rupees(83_000))
    }

    @Test func cashWithNoRecordedCostIsValuedAtTheTripRate() throws {
        let b = try bali()
        try b.app.setTripCash(b.trip.id, to: .rupees(1_000_000))

        let taxi = try b.app.addTripExpense(b.trip.id, NewTripExpense(
            description: "Taxi", date: day12, amount: .rupees(400_000), paidWith: .cash, split: .equal([.me])
        ))

        #expect(try b.summary().expenses.first { $0.id == taxi.id }?.grossHome(in: b.trip) == .rupees(2_120))
    }

    @Test func aCardExpenseIsNotValuedAtTheCostOfCash() throws {
        let b = try holdingIDR()

        let hotel = try b.iPaid("Hotel", idr: 450_000, date: "2026-10-13")

        #expect(try b.summary().expenses.first { $0.id == hotel.id }?.grossHome(in: b.trip) == .rupees(2_385))
        let charged = try b.iPaid("Spa", idr: 450_000, card: 2_520, date: "2026-10-13")
        #expect(try b.summary().expenses.first { $0.id == charged.id }?.grossHome(in: b.trip) == .rupees(2_520))
    }

    @Test func aCashRefundReturnsTheCashAndItsCostToThePocket() throws {
        let b = try holdingIDR()
        let dinner = try b.app.addTripExpense(b.trip.id, NewTripExpense(
            description: "Dinner", date: day12, amount: .rupees(450_000), paidWith: .cash, split: .equal([.me])
        ))
        try b.app.markTripExpenseRefundable(dinner.id)

        try b.app.recordTripExpenseReceived(dinner.id, .rupees(450_000))

        #expect(try pocket(b, "IDR")?.cash.balance == .rupees(7_500_000))
        #expect(try pocket(b, "IDR")?.rupeeCost == .rupees(41_500))
    }

    @Test func deletingAWithdrawalRemovesTheCashAndTheRupeesItCounted() throws {
        let b = try bali()
        try b.app.recordTripCashWithdrawal(b.trip.id, currency: "USD", rupeesPaid: .rupees(83_000), received: .rupees(1_000), on: day12)
        let id = try #require(try pocket(b, "USD")?.cash.lines.first?.withdrawalID)

        try b.app.deleteTripCashWithdrawal(id)

        #expect(try pocket(b, "USD") == nil)
        #expect(try ledgerEntry(b.app, named: "Bali trip expenses", in: october) == nil)
    }

    @Test func deletingAnExchangeReturnsTheCashToItsPocket() throws {
        let b = try holdingIDR()
        let id = try #require(try pocket(b, "IDR")?.cash.lines.first?.exchangeID)

        try b.app.deleteTripCashExchange(id)

        #expect(try pocket(b, "USD")?.cash.balance == .rupees(1_000))
        #expect(try pocket(b, "IDR")?.cash.balance == .zero)
    }

    @Test func aHomeCurrencyTripHasNoPockets() throws {
        let g = try goa()

        let error = #expect(throws: TripError.self) {
            try g.app.recordTripCashWithdrawal(g.trip.id, rupeesPaid: .rupees(1_000), received: .rupees(1_000))
        }

        #expect(error?.message == "This trip is in your home currency, so it uses your main Cash in Hand.")
        #expect(try g.app.tripSummary(g.trip.id).pockets.isEmpty)
    }

    @Test(arguments: [(Int?.none, 1_000), (0, 1_000), (83_000, 0)])
    func withdrawalAmountsMustBeAboveZero(rupees: Int?, received: Int) throws {
        let b = try bali()

        let error = #expect(throws: TripError.self) {
            try b.app.recordTripCashWithdrawal(
                b.trip.id, currency: "USD", rupeesPaid: rupees.map { .rupees($0) }, received: .rupees(received)
            )
        }

        #expect(error?.message == "Enter an amount above 0")
    }

    @Test func exchangeAmountsMustBeAboveZeroAndCurrenciesDiffer() throws {
        let b = try holdingIDR()

        let zero = #expect(throws: TripError.self) {
            try b.app.recordTripCashExchange(b.trip.id, from: "USD", gave: .zero, to: "IDR", got: .rupees(1))
        }
        let same = #expect(throws: TripError.self) {
            try b.app.recordTripCashExchange(b.trip.id, from: "USD", gave: .rupees(1), to: "usd", got: .rupees(1))
        }

        #expect(zero?.message == "Enter an amount above 0")
        #expect(same?.message == "Choose two different currencies")
    }
}
