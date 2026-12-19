import XCTest

/// Cash expenses can be refunded, and cash moves between the bank and the wallet.
/// Spec: tests/budget/expenses/refunds.feature, tests/budget/cash-in-hand/cash-transfers.feature.
final class CashUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testARefundOnACashExpenseComesBackIntoCashInHand() {
        let screens = CashScreens.launch()
        let app = screens.app
        screens.openCashInHand()
        screens.addCash("1000", title: "Wallet")
        screens.goBack()
        let leftBefore = screens.leftToSpend
        screens.addCashExpense("Auto ride", amount: "500")

        screens.openFirstExpense()
        screens.markExpenseRefundable()
        screens.recordExpenseRefund("300")
        XCTAssertTrue(app.staticTexts["₹200.00"].waitForExistence(timeout: 20))
        app.buttons["doneButton"].tap()

        XCTAssertEqual(screens.leftToSpend, leftBefore)
        screens.openCashInHand()
        XCTAssertEqual(screens.cashBalance, "₹800.00")
        XCTAssertTrue(screens.cashLine("Refund received: Auto ride").waitForExistence(timeout: 20))
    }

    @MainActor
    func testWithdrawingCashRaisesCashInHandAndLowersLeftToSpend() {
        let screens = CashScreens.launch()
        screens.openCashInHand()

        screens.withdrawCash("5000", title: "ATM run")

        XCTAssertEqual(screens.cashBalance, "₹5,000.00")
        screens.goBack()
        XCTAssertEqual(screens.leftToSpend, "−₹5,000.00")
    }

    @MainActor
    func testDepositingCashLowersCashInHandAndRaisesLeftToSpendUntilTheDepositIsDeleted() {
        let screens = CashScreens.launch()
        screens.openCashInHand()
        screens.withdrawCash("5000", title: "ATM run")

        screens.depositCash("2000", title: "Spare cash")

        XCTAssertEqual(screens.cashBalance, "₹3,000.00")
        screens.goBack()
        XCTAssertEqual(screens.leftToSpend, "−₹3,000.00")

        screens.openCashInHand()
        screens.cashLine("Spare cash").tap()
        screens.tap("deleteCashDepositButton")
        XCTAssertFalse(screens.cashLine("Spare cash").waitForExistence(timeout: 3))
        XCTAssertEqual(screens.cashBalance, "₹5,000.00")
        screens.goBack()
        XCTAssertEqual(screens.leftToSpend, "−₹5,000.00")
    }
}
