import XCTest

/// Cash on a foreign trip: one pocket per currency, and a cash refund returns to the trip-currency pocket.
/// Spec: tests/trips/trips/trip-cash-pockets.feature, tests/trips/trips/trip-refunds.feature.
final class TripCashUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testWithdrawingUSDAndExchangingItShowsBothPocketsAndTheirRupeeCost() {
        let screens = CashScreens.launch()
        let app = screens.app
        screens.openTripsTab()
        screens.newForeignTrip("Bali trip")
        screens.openTripCash()

        screens.withdrawTripCash(rupees: "83000", received: "1000", currency: "USD")
        XCTAssertTrue(app.staticTexts["USD 1,000"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["₹83,000.00"].exists)
        XCTAssertEqual(screens.tripCashBalance, "IDR 0")

        screens.exchangeTripCash(gave: "500", got: "7500000")

        XCTAssertEqual(screens.tripCashBalance, "IDR 7,500,000")
        XCTAssertTrue(app.staticTexts["USD 500"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["₹41,500.00"].exists)

        screens.goBack()
        screens.tap("Expenses")
        XCTAssertEqual(app.staticTexts["tripLedgerAmount"].label, "₹83,000.00")
        screens.selectTab("Activity")
        XCTAssertEqual(screens.leftToSpend, "−₹83,000.00")
    }

    @MainActor
    func testARefundOnATripCashExpenseRaisesTripCashInTheTripCurrency() {
        let screens = CashScreens.launch()
        let app = screens.app
        screens.openTripsTab()
        screens.newForeignTrip("Bali trip")
        screens.openTripCash()
        screens.withdrawTripCash(rupees: "5300", received: "1000000")
        screens.goBack()
        screens.addTripCashExpense("Taxi", amount: "400000")

        screens.openFirstTripExpense()
        screens.markTripExpenseRefundable()
        screens.recordTripExpenseRefund("200000")
        XCTAssertTrue(app.staticTexts["IDR 200,000"].waitForExistence(timeout: 20))
        screens.goBack()

        screens.openTripCash()
        XCTAssertEqual(screens.tripCashBalance, "IDR 800,000")
        XCTAssertTrue(app.staticTexts["Refund received: Taxi"].waitForExistence(timeout: 20))
    }
}
