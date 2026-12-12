import Foundation
import Testing
@testable import HisaabCore

/// Scenarios from tests/trips/trips/trips-update.feature: paying a trip expense with a chosen card,
/// card bills reading the trip's own expenses, and shop / spent for on trip expenses.
struct TripCardPaymentTests {
    private let october = CalendarDate.YearMonth(year: 2026, month: 10)
    private let november = CalendarDate.YearMonth(year: 2026, month: 11)

    /// A trip paid with UPI, a UniCard that closes on the 8th, and a friend called Nisho.
    private struct Spiti {
        let app: BudgetApp
        let trip: Trip
        let uni: Card
        let nisho: Person

        @discardableResult
        func spend(
            _ title: String, _ rupees: Int, on date: String, with method: PaymentMethod? = nil, shop: String = "",
            spentFor: String = "", split: SplitMethod = .equal([.me])
        ) throws -> TripExpense {
            try app.addTripExpense(trip.id, NewTripExpense(
                description: title, date: day(date), amount: .rupees(rupees), split: split, paymentMethod: method,
                shop: shop, spentFor: spentFor
            ))
        }

        func bill(_ month: CalendarDate.YearMonth) throws -> Money {
            try #require(try app.cardBills(for: month).lines.first { $0.card == uni }).bill
        }
    }

    private func spiti(method: PaymentMethod = .upi) throws -> Spiti {
        let app = try makeApp()
        let uni = try app.addCard(NewCard(name: "UniCard", dueDay: 8))
        let trip = try app.createTrip(NewTrip(
            name: "Spiti Trip", category: "Lifestyle", subCategory: "Vacation", paymentMethod: method, endDate: day("2026-10-12")
        ))
        return Spiti(app: app, trip: trip, uni: uni, nisho: try app.addPerson(trip.id, "Nisho"))
    }

    // MARK: paid with a chosen card

    @Test func aTripExpenseCanBePaidWithAChosenCard() throws {
        let s = try spiti()

        let tent = try s.spend("Tent", 4_000, on: "2026-10-07", with: .bank("UniCard"))

        #expect(tent.paymentMethod == .bank("UniCard"))
        #expect(try s.bill(october) == .rupees(4_000))
    }

    @Test func anExpenseWithNoChosenMethodUsesTheTripsMethodAndIsNotCountedTwice() throws {
        let s = try spiti(method: .bank("UniCard"))

        try s.spend("Dinner", 1_500, on: "2026-10-07")
        try s.spend("Taxi", 500, on: "2026-10-07", with: .upi)

        #expect(try s.bill(october) == .rupees(1_500))
    }

    @Test func cardBillsFollowEachExpensesOwnDate() throws {
        let s = try spiti()

        try s.spend("Camp", 3_000, on: "2026-10-05", with: .bank("UniCard"))
        try s.spend("Guide", 5_000, on: "2026-10-07", with: .bank("UniCard"))
        try s.spend("Taxi", 2_000, on: "2026-10-11", with: .bank("UniCard"))

        #expect(try s.bill(october) == .rupees(8_000))
        #expect(try s.bill(november) == .rupees(2_000))
    }

    @Test func theTripKeepsOneLineInTheMainLedger() throws {
        let s = try spiti()
        try s.spend("Camp", 3_000, on: "2026-10-05", with: .bank("UniCard"))
        try s.spend("Taxi", 2_000, on: "2026-10-11")

        let lines = try s.app.monthBudget(for: october).expenses.filter { $0.description == "Spiti Trip expenses" }

        #expect(lines.map(\.amount) == [.rupees(5_000)])
    }

    @Test func aRefundGoesBackToTheCardItWasPaidWith() throws {
        let s = try spiti()
        let tent = try s.spend("Tent", 4_000, on: "2026-10-07", with: .bank("UniCard"))
        try s.app.markTripExpenseRefundable(tent.id)

        try s.app.recordTripExpenseReceived(tent.id, .rupees(4_000))

        #expect(try s.bill(october) == .zero)
    }

    @Test func moneyAFriendPaysBackByBankLowersTheTripsCardBill() throws {
        let s = try spiti(method: .bank("UniCard"))
        try s.spend("Dinner", 2_000, on: "2026-10-07", split: .equal([.me, .person(s.nisho.id)]))

        try s.app.recordTripSettlement(
            s.trip.id, personID: s.nisho.id, .theyPaidMe, .rupees(1_000), method: .bank, on: day("2026-10-08")
        )

        #expect(try s.bill(october) == .rupees(1_000))
    }

    @Test func aMethodIsOnlyKeptForMyCardAndBankPayments() throws {
        let s = try spiti()

        let cash = try s.app.addTripExpense(s.trip.id, NewTripExpense(
            description: "Chai", date: day("2026-10-07"), amount: .rupees(100), paidWith: .cash, split: .equal([.me]),
            paymentMethod: .bank("UniCard")
        ))
        let theirs = try s.app.addTripExpense(s.trip.id, NewTripExpense(
            description: "Lunch", date: day("2026-10-07"), amount: .rupees(300), paidBy: .person(s.nisho.id),
            split: .equal([.me]), paymentMethod: .bank("UniCard")
        ))

        #expect(cash.paymentMethod == nil)
        #expect(theirs.paymentMethod == nil)
        #expect(try s.bill(october) == .zero)
    }

    @Test func aMethodCanBeChangedLaterAndBackToTheTripsOwn() throws {
        let s = try spiti()
        let tent = try s.spend("Tent", 4_000, on: "2026-10-07", with: .bank("UniCard"))

        try s.app.updateTripExpense(tent.id, NewTripExpense(
            description: "Tent", date: day("2026-10-07"), amount: .rupees(4_000), split: .equal([.me])
        ))

        #expect(try s.bill(october) == .zero)
    }

    @Test func aCardUsedByATripExpenseCannotBeDeleted() throws {
        let s = try spiti()
        try s.spend("Tent", 4_000, on: "2026-10-07", with: .bank("UniCard"))

        let error = #expect(throws: CardError.self) { try s.app.deleteCard(s.uni.id) }

        #expect(error == .hasExpenses(name: "UniCard", count: 1))
    }

    // MARK: reports

    @Test func theReportByPaymentMethodSplitsTheTripByCardAndKeepsTheTotal() throws {
        let s = try spiti()
        try s.spend("Camp", 3_000, on: "2026-10-05", with: .bank("UniCard"))
        try s.spend("Taxi", 2_000, on: "2026-10-11")

        let report = try s.app.spendingBreakdown(.allTime, by: .paymentMethod)

        #expect(report.rows.map(\.name) == ["UniCard", "UPI"])
        #expect(report.rows.map(\.amount) == [.rupees(3_000), .rupees(2_000)])
        #expect(report.total == .rupees(5_000))
    }

    @Test func theReportByCategoryStillShowsOneLineForTheTrip() throws {
        let s = try spiti()
        try s.spend("Camp", 3_000, on: "2026-10-05", with: .bank("UniCard"))
        try s.spend("Taxi", 2_000, on: "2026-10-11")

        let report = try s.app.spendingBreakdown(.allTime, by: .category)

        #expect(report.expenses.map(\.description) == ["Spiti Trip expenses"])
        #expect(report.total == .rupees(5_000))
    }

    // MARK: shop and spent for

    @Test func aTripExpenseCanHaveAShopAndAPersonItWasFor() throws {
        let s = try spiti()

        let saree = try s.spend("Saree", 2_500, on: "2026-10-07", shop: "Nisha Chemist", spentFor: "Nishita Didi")

        #expect(saree.shop == "Nisha Chemist")
        #expect(saree.spentFor == "Nishita Didi")
        #expect(try s.app.tripSummary(s.trip.id).expenses.count == 1)
    }

    @Test func theReportsBySpentForAndShopSeeTheTripExpenseOnce() throws {
        let s = try spiti()
        try s.spend("Saree", 2_500, on: "2026-10-07", shop: "Nisha Chemist", spentFor: "Nishita Didi")
        try s.spend("Taxi", 2_000, on: "2026-10-11")

        let forWhom = try s.app.spendingBreakdown(.allTime, by: .spentFor)
        let shops = try s.app.spendingBreakdown(.allTime, by: .entity)

        #expect(forWhom.rows.map(\.name) == ["Nishita Didi", "Me"])
        #expect(forWhom.rows.map(\.amount) == [.rupees(2_500), .rupees(2_000)])
        #expect(forWhom.total == .rupees(4_500))
        #expect(shops.rows.first { $0.name == "Nisha Chemist" }?.amount == .rupees(2_500))
        #expect(shops.total == .rupees(4_500))
    }

    @Test func aShopOnATripExpenseKeepsTheSpellingOfAKnownShop() throws {
        let s = try spiti()
        try s.app.addExpense(NewExpense(
            date: day("2026-10-01"), description: "Cough syrup", amount: .rupees(80), category: "Health", entity: "Nisha Chemist"
        ))

        let saree = try s.spend("Saree", 2_500, on: "2026-10-07", shop: "nisha chemist")

        #expect(saree.shop == "Nisha Chemist")
    }
}
