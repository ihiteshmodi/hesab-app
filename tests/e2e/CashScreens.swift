import XCTest

/// Page object for the cash screens, shared by the cash UI tests and the cash screenshot tour.
/// Specs: tests/budget/expenses/refunds.feature, tests/budget/cash-in-hand/cash-transfers.feature,
/// tests/trips/trips/trip-refunds.feature, tests/trips/trips/trip-cash-pockets.feature.
@MainActor
struct CashScreens {
    let app: XCUIApplication

    static func launch() -> CashScreens {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        return CashScreens(app: app)
    }

    // MARK: generic

    func type(_ field: XCUIElement, _ text: String) {
        XCTAssertTrue(field.waitForExistence(timeout: 20), "no field \(field.identifier)")
        for _ in 0..<3 {
            field.tap()
            if app.keyboards.firstMatch.waitForExistence(timeout: 3) { break }
        }
        field.typeText(text)
    }

    func replace(_ field: XCUIElement, with text: String) {
        XCTAssertTrue(field.waitForExistence(timeout: 20), "no field \(field.identifier)")
        let current = field.value as? String ?? ""
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count) + text)
    }

    func tap(_ id: String, timeout: TimeInterval = 20) {
        let button = app.buttons[id]
        XCTAssertTrue(button.waitForExistence(timeout: timeout), "no button \(id)")
        button.tap()
    }

    func goBack() {
        let back = app.buttons["BackButton"]
        XCTAssertTrue(back.waitForExistence(timeout: 20), "no back button")
        back.tap()
    }

    func closeSheet() {
        let cancel = app.buttons["Cancel"]
        if cancel.waitForExistence(timeout: 3) { cancel.tap() } else if app.buttons["doneButton"].exists { app.buttons["doneButton"].tap() }
    }

    func selectTab(_ name: String) { tap("tab-\(name)") }

    func dismissKeyboard() {
        let done = app.descendants(matching: .any)["keyboardDoneButton"]
        if done.waitForExistence(timeout: 2) { done.tap(); return }
        let key = app.keyboards.buttons["Return"]
        if key.exists, key.isHittable { key.tap() }
    }

    var leftToSpend: String { app.staticTexts["leftToSpend"].label }

    // MARK: Cash in hand

    func openCashInHand() {
        tap("cashInHandTile")
        XCTAssertTrue(app.staticTexts["cashBalance"].waitForExistence(timeout: 20))
    }

    var cashBalance: String { app.staticTexts["cashBalance"].label }

    func addCash(_ amount: String, title: String) {
        tap("addCashButton")
        type(app.textFields["addCashAmountField"], amount)
        type(app.textFields["addCashTitleField"], title)
        tap("saveAddCashButton")
        XCTAssertTrue(cashLine(title).waitForExistence(timeout: 20))
    }

    func withdrawCash(_ amount: String, title: String) {
        tap("withdrawCashButton")
        type(app.textFields["cashMoveAmountField"], amount)
        type(app.textFields["cashMoveTitleField"], title)
        tap("saveCashMoveButton")
        XCTAssertTrue(cashLine(title).waitForExistence(timeout: 20))
    }

    func depositCash(_ amount: String, title: String) {
        tap("depositCashButton")
        type(app.textFields["cashMoveAmountField"], amount)
        type(app.textFields["cashMoveTitleField"], title)
        tap("saveCashMoveButton")
        XCTAssertTrue(cashLine(title).waitForExistence(timeout: 20))
    }

    func cashLine(_ text: String) -> XCUIElement {
        app.buttons.matching(identifier: "cashLineRow").matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    // MARK: expenses paid in cash

    func addCashExpense(_ title: String, amount: String) {
        tap("addMenu")
        tap("addExpenseButton")
        type(app.textFields["amountField"], amount)
        type(app.textFields["descriptionField"], title)
        dismissKeyboard()
        tap("categoryPicker")
        tap("Transport")
        tap("paymentPicker")
        tap("Cash")
        tap("saveExpenseButton")
        XCTAssertTrue(app.descendants(matching: .any)["expenseRow"].firstMatch.waitForExistence(timeout: 20))
    }

    func openFirstExpense() {
        let row = app.descendants(matching: .any)["expenseRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
    }

    func markExpenseRefundable() { tap("markRefundableButton") }

    func recordExpenseRefund(_ amount: String) {
        type(app.textFields["receivedField"], amount)
        tap("recordReceivedButton")
    }

    // MARK: trips

    func openTripsTab() { selectTab("Trips") }

    func newForeignTrip(_ name: String, currency: String = "IDR", rate: String = "0.0053") {
        tap("newTripButton")
        let picker = app.buttons["tripCategoryPicker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 20), "no category picker")
        if picker.label.hasSuffix("Choose") {
            picker.tap()
            tap("Home & Utilities")
        }
        type(app.textFields["tripNameField"], name)
        tap("tripCurrencyPicker")
        tap(currency)
        type(app.textFields["tripRateField"], rate)
        tap("saveTripButton")
        let row = app.descendants(matching: .any)["tripRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
    }

    func openTripCash() {
        tap("Balances")
        let link = app.descendants(matching: .any)["tripCashLink"]
        XCTAssertTrue(link.waitForExistence(timeout: 20))
        link.tap()
        XCTAssertTrue(app.staticTexts["tripCashScreenBalance"].waitForExistence(timeout: 20))
    }

    var tripCashBalance: String { app.staticTexts["tripCashScreenBalance"].label }

    func withdrawTripCash(rupees: String, received: String, currency: String? = nil) {
        tap("tripWithdrawCashButton")
        type(app.textFields["tripWithdrawRupeesField"], rupees)
        type(app.textFields["tripWithdrawReceivedField"], received)
        if let currency { replace(app.textFields["tripWithdrawCurrencyField"], with: currency) }
        tap("saveTripWithdrawButton")
        XCTAssertTrue(app.buttons["tripWithdrawCashButton"].waitForExistence(timeout: 20))
    }

    func exchangeTripCash(gave: String, got: String) {
        tap("tripExchangeCashButton")
        type(app.textFields["tripExchangeGaveField"], gave)
        type(app.textFields["tripExchangeGotField"], got)
        tap("saveTripExchangeButton")
        XCTAssertTrue(app.buttons["tripExchangeCashButton"].waitForExistence(timeout: 20))
    }

    func addTripCashExpense(_ title: String, amount: String) {
        tap("Expenses")
        tap("addTripEntryButton")
        type(app.textFields["tripExpenseTitleField"], title)
        type(app.textFields["tripExpenseAmountField"], amount)
        app.segmentedControls["tripPaidWithPicker"].buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cash'")).firstMatch.tap()
        tap("saveTripExpenseButton")
        XCTAssertTrue(app.descendants(matching: .any)["tripExpenseRow"].firstMatch.waitForExistence(timeout: 20))
    }

    func openFirstTripExpense() {
        let row = app.descendants(matching: .any)["tripExpenseRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
    }

    func markTripExpenseRefundable() {
        app.swipeUp()
        tap("markTripRefundableButton")
    }

    func recordTripExpenseRefund(_ amount: String) {
        type(app.textFields["tripReceivedField"], amount)
        dismissKeyboard()
        tap("recordTripReceivedButton")
    }
}
