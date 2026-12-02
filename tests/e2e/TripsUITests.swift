import XCTest

/// Trips: one journey in the home currency (split, settle in full) and one in a foreign currency (cash stays out of the ledger).
/// Spec: tests/trips/trips/trips.feature.
final class TripsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testSplittingAVillaAndSettlingInFullForOneRupeeLess() {
        let app = launchApp()
        selectTab(app, "Trips")
        newTrip(app, name: "Goa weekend")
        app.descendants(matching: .any)["tripRow"].firstMatch.tap()
        addPerson(app, "Ana")

        let add = app.buttons["addTripEntryButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 20))
        add.tap()
        type(app.textFields["tripExpenseTitleField"], "Villa")
        type(app.textFields["tripExpenseAmountField"], "5622")
        app.buttons["saveTripExpenseButton"].tap()

        XCTAssertTrue(app.staticTexts["tripMyExpenses"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.staticTexts["tripMyExpenses"].label, "₹2,811.00")
        XCTAssertEqual(app.staticTexts["tripLedgerAmount"].label, "₹5,622.00")

        app.buttons["Balances"].tap()
        app.buttons["settleUpButton"].tap()
        let full = app.switches["settleInFullToggle"]
        XCTAssertTrue(full.waitForExistence(timeout: 20))
        full.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        type(app.textFields["transferAmountField"], "2810")
        XCTAssertTrue(app.descendants(matching: .any)["transferEffect"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["transferDatePicker"].exists)
        saveTransfer(app)

        XCTAssertTrue(app.staticTexts["tripWrittenOff"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.staticTexts["tripWrittenOff"].label, "₹1.00")
        app.buttons["Expenses"].tap()
        XCTAssertEqual(app.staticTexts["tripLedgerAmount"].label, "₹2,812.00")
    }

    @MainActor
    func testCashFromAFriendInTheTripCurrencyStaysOutOfTheLedger() {
        let app = launchApp()
        selectTab(app, "Trips")
        app.buttons["newTripButton"].tap()
        chooseTripCategory(app)
        type(app.textFields["tripNameField"], "Bali trip")
        app.buttons["tripCurrencyPicker"].tap()
        app.buttons["IDR"].tap()
        type(app.textFields["tripRateField"], "0.0053")
        app.buttons["saveTripButton"].tap()
        app.descendants(matching: .any)["tripRow"].firstMatch.tap()
        addPerson(app, "Raj")

        let add = app.buttons["addTripEntryButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 20))
        add.tap()
        type(app.textFields["tripExpenseTitleField"], "Dinner")
        type(app.textFields["tripExpenseAmountField"], "400000")
        type(app.textFields["tripExpenseCardField"], "2150")
        app.buttons["saveTripExpenseButton"].tap()
        XCTAssertTrue(app.staticTexts["tripLedgerAmount"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.staticTexts["tripLedgerAmount"].label, "₹2,150.00")

        app.buttons["Balances"].tap()
        app.buttons["settleUpButton"].tap()
        app.buttons["Cash IDR"].tap()
        type(app.textFields["transferAmountField"], "150000")
        saveTransfer(app)

        XCTAssertTrue(app.staticTexts["tripCashBalance"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.staticTexts["tripCashBalance"].label, "IDR 150,000")
        app.buttons["Expenses"].tap()
        XCTAssertEqual(app.staticTexts["tripLedgerAmount"].label, "₹2,150.00")
    }

    @MainActor
    func testAGroupSelectsItsPeopleInTheSplit() {
        let app = launchApp()
        selectTab(app, "Trips")
        newTrip(app, name: "Goa weekend")
        app.descendants(matching: .any)["tripRow"].firstMatch.tap()
        openPeople(app)
        addPersonOnScreen(app, "Ana")
        addPersonOnScreen(app, "Raj")
        app.buttons["newGroupButton"].tap()
        type(app.textFields["groupNameField"], "Daily people")
        app.buttons["groupMember-Me"].tap()
        app.buttons["groupMember-Ana"].tap()
        app.buttons["saveGroupButton"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["groupRow"].waitForExistence(timeout: 20))
        goBack(app)

        let add = app.buttons["addTripEntryButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 20))
        add.tap()
        type(app.textFields["tripExpenseTitleField"], "Lunch")
        type(app.textFields["tripExpenseAmountField"], "900")
        app.buttons["groupChip-Daily people"].tap()
        app.buttons["saveTripExpenseButton"].tap()

        XCTAssertTrue(app.staticTexts["tripMyExpenses"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.staticTexts["tripMyExpenses"].label, "₹450.00")
    }

    @MainActor
    func testTheTripsTabSitsFifthAndSearchSixth() {
        let app = launchApp()

        let labels = ["Activity", "Bills", "Portfolio", "Reports", "Trips", "Search"]
        let frames = labels.map { app.buttons["tab-\($0)"].frame.minX }
        XCTAssertEqual(frames, frames.sorted())
        XCTAssertTrue(app.buttons["tab-Trips"].waitForExistence(timeout: 20))
    }

    @MainActor
    func testRefundingAPaidTripPlanItemUpdatesPendingRefundsAndTripLedger() {
        let app = launchApp()
        selectTab(app, "Trips")
        newTrip(app, name: "Goa weekend")
        app.descendants(matching: .any)["tripRow"].firstMatch.tap()

        app.buttons["Plan"].tap()
        let addPlan = app.buttons["addPlanItemButton"]
        XCTAssertTrue(addPlan.waitForExistence(timeout: 20))
        addPlan.tap()
        type(app.textFields["planItemNameField"], "Jacket")
        type(app.textFields["planItemAmountField"], "2500")
        app.buttons["savePlanItemButton"].tap()

        let toggle = app.buttons["planPaidToggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 20))
        toggle.tap()
        let confirmPaid = app.buttons["confirmPlanPaidButton"]
        XCTAssertTrue(confirmPaid.waitForExistence(timeout: 20))
        confirmPaid.tap()

        app.staticTexts["Jacket"].tap()
        let mark = app.buttons["markTripRefundableButton"]
        XCTAssertTrue(mark.waitForExistence(timeout: 20))
        mark.tap()
        app.buttons["savePlanItemButton"].tap()

        selectTab(app, "Activity")
        let badge = app.staticTexts["pendingRefundsTileBadge"]
        XCTAssertTrue(badge.waitForExistence(timeout: 20))
        XCTAssertEqual(badge.label, "1")
        app.buttons["pendingRefundsTile"].tap()

        let pendingRow = app.staticTexts["Goa weekend · Jacket"]
        XCTAssertTrue(pendingRow.waitForExistence(timeout: 20))
        pendingRow.tap()
        type(app.textFields["tripReceivedField"], "2000")
        let done = app.descendants(matching: .any)["keyboardDoneButton"]
        if done.waitForExistence(timeout: 5) { done.tap() }
        app.buttons["recordTripReceivedButton"].tap()
        app.buttons["doneButton"].tap()

        goBack(app)
        selectTab(app, "Trips")
        let row = app.descendants(matching: .any)["tripRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        XCTAssertTrue(app.staticTexts["tripMyExpenses"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.staticTexts["tripMyExpenses"].label, "₹500.00")
        XCTAssertEqual(app.staticTexts["tripLedgerAmount"].label, "₹500.00")
    }

    // MARK: helpers

    @MainActor
    private func saveTransfer(_ app: XCUIApplication) {
        // With the decimal keyboard up the sheet's toolbar is hidden from XCUITest, so put the keyboard away first.
        let done = app.descendants(matching: .any)["keyboardDoneButton"]
        if done.waitForExistence(timeout: 5) { done.tap() }
        let save = app.descendants(matching: .any)["saveTransferButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 20), "the Save button never appeared")
        save.tap()
    }

    /// The form starts with a category already chosen; only pick one when it shows "Choose".
    @MainActor
    private func chooseTripCategory(_ app: XCUIApplication) {
        XCTAssertTrue(app.textFields["tripNameField"].waitForExistence(timeout: 20), "the trip form never opened")
        let picker = app.buttons["tripCategoryPicker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 20), "no category picker")
        guard picker.label.hasSuffix("Choose") else { return }
        picker.tap()
        let option = app.buttons["Home & Utilities"]
        XCTAssertTrue(option.waitForExistence(timeout: 20), "the category menu has no Home & Utilities")
        option.tap()
    }

    @MainActor
    private func newTrip(_ app: XCUIApplication, name: String) {
        app.buttons["newTripButton"].tap()
        chooseTripCategory(app)
        type(app.textFields["tripNameField"], name)
        app.buttons["saveTripButton"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["tripRow"].waitForExistence(timeout: 20))
    }

    @MainActor
    private func addPerson(_ app: XCUIApplication, _ name: String) {
        openPeople(app)
        addPersonOnScreen(app, name)
        goBack(app)
    }

    @MainActor
    private func goBack(_ app: XCUIApplication) {
        let back = app.buttons["BackButton"]
        XCTAssertTrue(back.waitForExistence(timeout: 20), "no back button")
        back.tap()
    }

    @MainActor
    private func openPeople(_ app: XCUIApplication) {
        let people = app.buttons["tripPeopleButton"]
        XCTAssertTrue(people.waitForExistence(timeout: 20))
        people.tap()
    }

    @MainActor
    private func addPersonOnScreen(_ app: XCUIApplication, _ name: String) {
        let field = app.textFields["newPersonField"]
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText(name)
        app.buttons["confirmAddPersonButton"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch.waitForExistence(timeout: 20))
    }

    @MainActor
    private func type(_ field: XCUIElement, _ text: String) {
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText(text)
    }

    @MainActor
    private func selectTab(_ app: XCUIApplication, _ name: String) {
        let tab = app.buttons["tab-\(name)"]
        XCTAssertTrue(tab.waitForExistence(timeout: 20), "no tab called \(name)")
        tab.tap()
    }

    @MainActor
    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        return app
    }
}
