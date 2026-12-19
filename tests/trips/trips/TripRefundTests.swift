import Foundation
import Testing
@testable import HisaabCore

/// Scenarios from tests/trips/trips/trip-refunds.feature.
struct TripRefundTests {
    private let october = CalendarDate.YearMonth(year: 2026, month: 10)

    @discardableResult
    private func cardExpense(_ g: Goa, _ name: String = "Hotel", rupees: Int = 3_000, split: SplitMethod = .equal([.me])) throws -> TripExpense {
        try g.app.addTripExpense(g.trip.id, NewTripExpense(
            description: name, date: day("2026-10-12"), amount: .rupees(rupees), split: split
        ))
    }

    private func reloaded(_ app: BudgetApp, _ tripID: Int64, _ expenseID: Int64) throws -> TripExpense {
        try #require(try app.tripSummary(tripID).expenses.first { $0.id == expenseID })
    }

    // MARK: pending state and Pending Refunds integration

    @Test func markingATripExpenseRefundableListsItInPendingRefundsWithoutChangingTotalsYet() throws {
        let g = try goa()
        let hotel = try cardExpense(g, "Hotel", rupees: 3_000)

        try g.app.markTripExpenseRefundable(hotel.id)

        let saved = try reloaded(g.app, g.trip.id, hotel.id)
        #expect(saved.refund == .pending)
        let pending = try g.app.pendingRefunds()
        #expect(pending.items == [
            PendingRefundItem(
                target: .tripExpense(tripID: g.trip.id, expenseID: hotel.id),
                date: day("2026-10-12"), title: "Goa weekend · Hotel", amountHome: .rupees(3_000)
            )
        ])
        #expect(pending.stillToCome == .rupees(3_000))
        #expect(try g.app.monthBudget(for: october).pendingRefundsEverywhere == PendingRefundTotal(count: 1, stillToCome: .rupees(3_000)))
        #expect(try ledgerEntry(g.app, named: "Goa weekend expenses", in: october) == .rupees(3_000))
        #expect(try g.app.tripSummary(g.trip.id).myShare == .rupees(3_000))
    }

    @Test func pendingRefundsMergesRegularAndTripItemsOldestFirst() throws {
        let g = try goa()
        let tripJacket = try g.app.addTripExpense(g.trip.id, NewTripExpense(
            description: "Jacket", date: day("2026-10-15"), amount: .rupees(1_800), split: .equal([.me])
        ))
        let earlierOrder = try g.app.addExpense(NewExpense(
            date: day("2026-10-05"), description: "Train ticket", amount: .rupees(700), category: "Transport"
        ))

        try g.app.markTripExpenseRefundable(tripJacket.id)
        try g.app.markRefundable(earlierOrder.id!)

        let pending = try g.app.pendingRefunds()
        #expect(pending.items.map(\.title) == ["Train ticket", "Goa weekend · Jacket"])
        #expect(pending.stillToCome == .rupees(2_500))
        #expect(try g.app.monthBudget(for: october).pendingRefundsEverywhere == PendingRefundTotal(count: 2, stillToCome: .rupees(2_500)))
    }

    // MARK: settling partial, full, and zero refunds

    @Test func aPartialRefundLowersTripTotalsAndGivesBackLeftToSpend() throws {
        let g = try goa()
        let flight = try cardExpense(g, "Flight", rupees: 3_000)
        try g.app.markTripExpenseRefundable(flight.id)
        let before = try g.app.monthBudget(for: october).leftToSpend

        try g.app.recordTripExpenseReceived(flight.id, .rupees(2_700))

        let saved = try reloaded(g.app, g.trip.id, flight.id)
        #expect(saved.refund == .settled(received: .rupees(2_700)))
        #expect(try g.app.pendingRefunds().items.isEmpty)
        let summary = try g.app.tripSummary(g.trip.id)
        #expect(summary.myShare == .rupees(300))
        #expect(summary.totalSpent == .rupees(300))
        #expect(summary.netCost == .rupees(300))
        #expect(summary.ledgerAmount == .rupees(300))
        #expect(try ledgerEntry(g.app, named: "Goa weekend expenses", in: october) == .rupees(300))
        #expect(try g.app.monthBudget(for: october).leftToSpend - before == .rupees(2_700))
    }

    @Test func aFullRefundOnTheOnlyTripExpenseRemovesTheMainLedgerEntry() throws {
        let g = try goa()
        let visa = try cardExpense(g, "Visa fee", rupees: 2_000)
        try g.app.markTripExpenseRefundable(visa.id)

        try g.app.recordTripExpenseReceived(visa.id, .rupees(2_000))

        let summary = try g.app.tripSummary(g.trip.id)
        #expect(summary.myShare == .zero)
        #expect(summary.netCost == .zero)
        #expect(summary.ledgerAmount == .zero)
        #expect(try ledgerEntry(g.app, named: "Goa weekend expenses", in: october) == nil)
    }

    @Test func aZeroRefundClosesPendingWithoutChangingTheCost() throws {
        let g = try goa()
        let ferry = try cardExpense(g, "Ferry", rupees: 800)
        try g.app.markTripExpenseRefundable(ferry.id)

        try g.app.recordTripExpenseReceived(ferry.id, .zero)

        #expect(try reloaded(g.app, g.trip.id, ferry.id).refund == .settled(received: .zero))
        #expect(try g.app.pendingRefunds().items.isEmpty)
        #expect(try g.app.tripSummary(g.trip.id).myShare == .rupees(800))
    }

    // MARK: paid Plan items and paid Plan parts

    @Test func paidPlanItemsAndPaidPlanPartsShareRefundsWithTheirTripExpenses() throws {
        let app = try makeApp()
        let trip = try app.createTrip(NewTrip(name: "Goa weekend", category: "Lifestyle", isPlanning: true))
        let jacket = try app.addTripPlanItem(trip.id, NewTripPlanItem(description: "Jacket", amount: .rupees(2_500), category: "Shopping - Wants"))
        let resort = try app.addTripPlanItem(trip.id, NewTripPlanItem(
            description: "Resort", amount: nil, category: "Lifestyle",
            payments: [NewTripPlanPayment(label: "Advance", amount: .rupees(4_000)), NewTripPlanPayment(label: "Balance", amount: .rupees(6_000))]
        ))
        try app.startTrip(trip.id)
        let jacketExpense = try app.markTripPlanItemPaid(jacket.id, PlanItemPayment(date: day("2026-10-10"), paidWith: .bank))
        let advanceExpense = try app.markTripPlanPaymentPaid(resort.payments[0].id, PlanItemPayment(date: day("2026-10-11"), paidWith: .bank))

        try app.markTripExpenseRefundable(jacketExpense.id)
        try app.markTripExpenseRefundable(advanceExpense.id)
        try app.recordTripExpenseReceived(jacketExpense.id, .rupees(2_500))

        #expect(try reloaded(app, trip.id, jacketExpense.id).refund == .settled(received: .rupees(2_500)))
        let pending = try app.pendingRefunds()
        #expect(pending.items.map(\.title) == ["Goa weekend · Resort · Advance"])
        #expect(pending.stillToCome == .rupees(4_000))
        let summary = try app.tripSummary(trip.id)
        #expect(summary.ledgerAmount == .rupees(4_000))
        #expect(summary.plan.paidTotal == .rupees(4_000))
    }

    // MARK: split expenses and foreign-currency trips

    @Test func settlingARefundOnASplitExpenseScalesEveryShareProportionally() throws {
        let g = try goa()
        let villa = try cardExpense(g, "Villa", rupees: 3_000, split: .equal([.me, .person(g.ana.id), .person(g.dev.id)]))
        try g.app.markTripExpenseRefundable(villa.id)

        try g.app.recordTripExpenseReceived(villa.id, .rupees(900))

        let summary = try g.app.tripSummary(g.trip.id)
        #expect(summary.totalSpent == .rupees(2_100))
        #expect(summary.myShare == .rupees(700))
        #expect(summary.balances.first { $0.person == g.ana }?.owesMe == .rupees(700))
        #expect(summary.balances.first { $0.person == g.dev }?.owesMe == .rupees(700))
        #expect(summary.ledgerAmount == .rupees(2_100))
        #expect(try g.app.tripPersonStatement(g.trip.id, g.ana.id).lines.first?.amount == .rupees(700))
    }

    @Test func foreignCurrencyTripRefundsUseRupeesForPendingAndReceivedAndScaleTripAmounts() throws {
        let b = try bali()
        let hotel = try b.iPaid("Hotel", idr: 400_000, card: 2_150)

        try b.app.markTripExpenseRefundable(hotel.id)
        #expect(try b.app.pendingRefunds().stillToCome == .rupees(2_150))

        try b.app.recordTripExpenseReceived(hotel.id, .rupees(1_075))
        let half = try b.summary()
        #expect(half.ledgerAmount == .rupees(1_075))
        #expect(half.totalSpent == .rupees(200_000))
        #expect(half.myShare == .rupees(50_000))
        #expect(try b.owes(b.ana) == .rupees(50_000))

        try b.app.recordTripExpenseReceived(hotel.id, .rupees(2_150))
        let full = try b.summary()
        #expect(full.ledgerAmount == .zero)
        #expect(full.totalSpent == .zero)
        #expect(try b.owes(b.ana) == .zero)
    }

    // MARK: undo, unmark, and forbidden transitions

    @Test func settlementCanBeCorrectedUndoneAndUnmarked() throws {
        let g = try goa()
        let ferry = try cardExpense(g, "Ferry", rupees: 1_200)
        try g.app.markTripExpenseRefundable(ferry.id)
        try g.app.recordTripExpenseReceived(ferry.id, .rupees(800))

        try g.app.recordTripExpenseReceived(ferry.id, .rupees(1_000))
        #expect(try g.app.tripSummary(g.trip.id).myShare == .rupees(200))

        try g.app.undoTripExpenseSettlement(ferry.id)
        #expect(try reloaded(g.app, g.trip.id, ferry.id).refund == .pending)
        #expect(try g.app.pendingRefunds().stillToCome == .rupees(1_200))
        #expect(try g.app.tripSummary(g.trip.id).myShare == .rupees(1_200))

        try g.app.unmarkTripExpenseRefundable(ferry.id)
        #expect(try reloaded(g.app, g.trip.id, ferry.id).refund == .notRefundable)
        #expect(try g.app.pendingRefunds().items.isEmpty)
    }

    @Test func aCashTripExpenseIPaidCanBeMarkedRefundableWithoutMovingTheLedgerEntry() throws {
        let g = try goa()
        try cardExpense(g, "Hotel", rupees: 3_000)
        let taxi = try g.app.addTripExpense(g.trip.id, NewTripExpense(
            description: "Taxi", date: day("2026-10-12"), amount: .rupees(600), paidWith: .cash, split: .equal([.me])
        ))
        let ledgerBefore = try ledgerEntry(g.app, named: "Goa weekend expenses", in: october)

        try g.app.markTripExpenseRefundable(taxi.id)

        #expect(try reloaded(g.app, g.trip.id, taxi.id).refund == .pending)
        #expect(try g.app.pendingRefunds().items.map(\.title) == ["Goa weekend · Taxi"])
        #expect(try g.app.pendingRefunds().stillToCome == .rupees(600))
        #expect(try ledgerEntry(g.app, named: "Goa weekend expenses", in: october) == ledgerBefore)
    }

    @Test func aCashRefundOnAHomeCurrencyTripComesBackIntoMainCashInHand() throws {
        let g = try goa()
        try g.app.setCashInHand(to: .rupees(1_000))
        try cardExpense(g, "Hotel", rupees: 3_000)
        let taxi = try g.app.addTripExpense(g.trip.id, NewTripExpense(
            description: "Taxi", date: day("2026-10-12"), amount: .rupees(600), paidWith: .cash, split: .equal([.me])
        ))
        let ledgerBefore = try ledgerEntry(g.app, named: "Goa weekend expenses", in: october)
        let cashAfterSpending = try g.app.cashInHand().balance

        try g.app.markTripExpenseRefundable(taxi.id)
        try g.app.recordTripExpenseReceived(taxi.id, .rupees(600))

        #expect(try reloaded(g.app, g.trip.id, taxi.id).netAmount(in: g.trip) == .zero)
        #expect(try g.app.cashInHand().balance == cashAfterSpending + .rupees(600))
        #expect(try g.app.tripSummary(g.trip.id).cash.lines.isEmpty)
        #expect(try ledgerEntry(g.app, named: "Goa weekend expenses", in: october) == ledgerBefore)

        try g.app.undoTripExpenseSettlement(taxi.id)

        #expect(try g.app.cashInHand().balance == cashAfterSpending)
    }

    @Test func aCashRefundOnAForeignTripComesBackIntoTripCashAndUndoTakesItOut() throws {
        let b = try bali()
        try b.app.setTripCash(b.trip.id, to: .rupees(1_000_000))
        let taxi = try b.app.addTripExpense(b.trip.id, NewTripExpense(
            description: "Taxi", date: day("2026-10-12"), amount: .rupees(400_000), paidWith: .cash, split: .equal([.me])
        ))
        let ledgerBefore = try ledgerEntry(b.app, named: "Bali trip expenses", in: october)

        try b.app.markTripExpenseRefundable(taxi.id)
        try b.app.recordTripExpenseReceived(taxi.id, .rupees(200_000))

        let summary = try b.summary()
        #expect(summary.expenses.first { $0.id == taxi.id }?.netAmount(in: b.trip) == .rupees(200_000))
        #expect(summary.cash.balance == .rupees(800_000))
        let refundLine = summary.cash.lines.first { $0.kind == .refundReceived }
        #expect(refundLine?.kind == .refundReceived)
        #expect(refundLine?.amount == .rupees(200_000))
        #expect(refundLine?.description == "Refund received: Taxi")
        #expect(try ledgerEntry(b.app, named: "Bali trip expenses", in: october) == ledgerBefore)

        try b.app.undoTripExpenseSettlement(taxi.id)

        #expect(try b.summary().cash.balance == .rupees(600_000))
        #expect(!(try b.summary().cash.lines.contains { $0.kind == .refundReceived }))
    }

    @Test func aForeignCashRefundIsTypedInTripCurrencyAndComesBackExactly() throws {
        let b = try bali()
        try b.app.setTripCash(b.trip.id, to: .rupees(1_000_000))
        let taxi = try b.app.addTripExpense(b.trip.id, NewTripExpense(
            description: "Taxi", date: day("2026-10-12"), amount: .rupees(123_457), paidWith: .cash, split: .equal([.me])
        ))
        try b.app.markTripExpenseRefundable(taxi.id)

        let tooMuch = #expect(throws: RefundError.self) { try b.app.recordTripExpenseReceived(taxi.id, .rupees(123_458)) }
        #expect(tooMuch?.message == "Received can't be more than 1,23,457")

        try b.app.recordTripExpenseReceived(taxi.id, .rupees(100_001))

        #expect(try b.summary().cash.balance == .rupees(1_000_000 - 123_457 + 100_001))
        #expect(try b.summary().expenses.first { $0.id == taxi.id }?.netAmount(in: b.trip) == .rupees(23_456))
    }

    @Test func switchingAForeignCardRefundToCashKeepsItsWorthInTripCurrency() throws {
        let b = try bali()
        let dinner = try b.iPaid("Dinner", idr: 400_000, card: 2_120)
        try b.app.markTripExpenseRefundable(dinner.id)
        try b.app.recordTripExpenseReceived(dinner.id, .rupees(1_060))

        try b.app.updateTripExpense(dinner.id, NewTripExpense(
            description: "Dinner", date: day("2026-10-12"), amount: .rupees(400_000), paidWith: .cash, split: .equal([.me])
        ))

        let saved = try #require(try b.summary().expenses.first { $0.id == dinner.id })
        #expect(saved.refund == .settled(received: .rupees(200_000)))
        #expect(saved.netAmount(in: b.trip) == .rupees(200_000))
    }

    @Test func aTripExpenseAFriendPaidCannotBeMarkedRefundable() throws {
        let g = try goa()
        let lunch = try g.app.addTripExpense(g.trip.id, NewTripExpense(
            description: "Lunch", amount: .rupees(1_000), paidBy: .person(g.ana.id), split: .equal([.me, .person(g.ana.id)])
        ))

        let error = #expect(throws: RefundError.self) { try g.app.markTripExpenseRefundable(lunch.id) }

        #expect(error?.message == "Only expenses you paid for can be refunded.")
    }

    @Test func invalidRefundTransitionsAndAmountsAreRefused() throws {
        let g = try goa()
        let ferry = try cardExpense(g, "Ferry", rupees: 1_200)

        let notMarked = #expect(throws: RefundError.self) { try g.app.recordTripExpenseReceived(ferry.id, .rupees(100)) }
        #expect(notMarked?.message == "Mark it as refundable first.")

        try g.app.markTripExpenseRefundable(ferry.id)
        let negative = #expect(throws: RefundError.self) { try g.app.recordTripExpenseReceived(ferry.id, .rupees(-50)) }
        #expect(negative?.message == "Enter an amount of 0 or more")

        let tooMuch = #expect(throws: RefundError.self) { try g.app.recordTripExpenseReceived(ferry.id, .rupees(1_500)) }
        #expect(tooMuch?.message == "Received can't be more than 1,200")

        try g.app.recordTripExpenseReceived(ferry.id, .rupees(800))
        let unmarkSettled = #expect(throws: RefundError.self) { try g.app.unmarkTripExpenseRefundable(ferry.id) }
        #expect(unmarkSettled?.message == "Undo the settlement first.")
    }

    @Test func editingARefundableTripExpensePreservesRefundAndEnforcesInvariants() throws {
        let g = try goa()
        let ferry = try cardExpense(g, "Ferry", rupees: 1_200)
        try g.app.markTripExpenseRefundable(ferry.id)
        try g.app.recordTripExpenseReceived(ferry.id, .rupees(900))

        let toCash = try g.app.updateTripExpense(ferry.id, NewTripExpense(
            description: "Ferry", amount: .rupees(1_200), paidWith: .cash, split: .equal([.me])
        ))
        #expect(toCash.refund == .settled(received: .rupees(900)))

        let toFriend = #expect(throws: RefundError.self) {
            try g.app.updateTripExpense(ferry.id, NewTripExpense(
                description: "Ferry", amount: .rupees(1_200), paidBy: .person(g.ana.id), split: .equal([.me])
            ))
        }
        #expect(toFriend?.message == "Unmark it as refundable first. Only expenses you paid for can be refunded.")

        let belowReceived = #expect(throws: RefundError.self) {
            try g.app.updateTripExpense(ferry.id, NewTripExpense(description: "Ferry", amount: .rupees(700), split: .equal([.me])))
        }
        #expect(belowReceived?.message == "Received can't be more than 700")

        let updated = try g.app.updateTripExpense(ferry.id, NewTripExpense(
            description: "Fast ferry", amount: .rupees(1_200), split: .equal([.me])
        ))
        #expect(updated.refund == .settled(received: .rupees(900)))
    }
}
