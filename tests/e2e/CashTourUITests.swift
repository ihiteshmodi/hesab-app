import XCTest

/// Walks the cash screens added with cash refunds, withdrawals, deposits and trip cash pockets, on a fresh empty database,
/// and keeps a screenshot of each as an attachment of the result bundle. Skipped unless /tmp/hisaab-tour-enabled exists.
/// Run with: TOUR=1 scripts/run-ui-tests.sh CashTourUITests
final class CashTourUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
        try XCTSkipUnless(FileManager.default.fileExists(atPath: "/tmp/hisaab-tour-enabled"), "screen tour is off")
    }

    @MainActor
    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.9)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testMainCashTour() {
        let screens = CashScreens.launch()
        let app = screens.app
        screens.openCashInHand()
        screens.addCash("1000", title: "Wallet")
        screens.goBack()
        screens.addCashExpense("Auto ride", amount: "500")

        screens.openFirstExpense()
        app.swipeUp()
        shot("01-cash-expense-detail-mark-as-refundable")
        screens.markExpenseRefundable()
        screens.recordExpenseRefund("300")
        app.buttons["doneButton"].tap()

        screens.openCashInHand()
        shot("02-cash-in-hand-refund-received-line")
        app.swipeUp()
        shot("03-cash-in-hand-withdraw-and-deposit-buttons")

        screens.tap("withdrawCashButton")
        shot("04-withdraw-cash-sheet")
        screens.type(app.textFields["cashMoveAmountField"], "5000")
        screens.type(app.textFields["cashMoveTitleField"], "ATM run")
        screens.tap("saveCashMoveButton")

        screens.tap("depositCashButton")
        shot("05-deposit-cash-sheet")
        screens.type(app.textFields["cashMoveAmountField"], "2000")
        screens.type(app.textFields["cashMoveTitleField"], "Spare cash")
        screens.tap("saveCashMoveButton")

        screens.cashLine("Spare cash").tap()
        XCTAssertTrue(app.buttons["deleteCashDepositButton"].waitForExistence(timeout: 20))
        shot("06-deposit-line-open-for-editing")
    }

    @MainActor
    func testTripCashTour() {
        let screens = CashScreens.launch()
        let app = screens.app
        screens.openTripsTab()
        screens.newForeignTrip("Bali trip")
        screens.openTripCash()

        screens.tap("tripWithdrawCashButton")
        shot("07-trip-withdraw-cash-sheet")
        app.buttons["Cancel"].tap()
        screens.withdrawTripCash(rupees: "83000", received: "1000", currency: "USD")

        screens.tap("tripExchangeCashButton")
        shot("08-trip-exchange-cash-sheet")
        app.buttons["Cancel"].tap()
        screens.exchangeTripCash(gave: "500", got: "7500000")
        screens.goBack()

        screens.addTripCashExpense("Taxi", amount: "400000")
        screens.openFirstTripExpense()
        screens.markTripExpenseRefundable()
        shot("09-trip-cash-expense-refund-form-in-trip-currency")
        screens.recordTripExpenseRefund("200000")
        screens.goBack()

        screens.openTripCash()
        shot("10-trip-cash-refund-received-line")
        app.swipeUp()
        shot("11-trip-cash-usd-section")
    }
}
