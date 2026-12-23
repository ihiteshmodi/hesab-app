import XCTest

/// Refunded plan items stop counting in Planned, and "Hide refunded" hides only fully refunded trip entries.
/// Specs: tests/trips/trips/trip-plan-refunds.feature, tests/trips/trips/trip-hide-refunded.feature.
final class TripRefundPlanUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testAFullyRefundedPlanItemNoLongerCountsInPlanned() {
        let app = launchApp()
        selectTab(app, "Trips")
        newTrip(app, name: "Lakshwadeep")
        app.descendants(matching: .any)["tripRow"].firstMatch.tap()

        app.buttons["Plan"].tap()
        app.buttons["addPlanItemButton"].tap()
        type(app.textFields["planItemNameField"], "Flight - goa to agatti")
        type(app.textFields["planItemAmountField"], "2500")
        app.buttons["savePlanItemButton"].tap()

        let planned = app.staticTexts["tripPlannedTotal"]
        XCTAssertTrue(planned.waitForExistence(timeout: 20))
        XCTAssertEqual(planned.label, "₹2,500.00")

        let toggle = app.buttons["planPaidToggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 20))
        toggle.tap()
        app.buttons["confirmPlanPaidButton"].tap()

        app.staticTexts["Flight - goa to agatti"].tap()
        app.buttons["markTripRefundableButton"].tap()
        app.buttons["savePlanItemButton"].tap()

        selectTab(app, "Activity")
        app.buttons["pendingRefundsTile"].tap()
        app.staticTexts["Lakshwadeep · Flight - goa to agatti"].tap()
        type(app.textFields["tripReceivedField"], "2500")
        dismissKeyboard(app)
        app.buttons["recordTripReceivedButton"].tap()
        app.buttons["doneButton"].tap()
        goBack(app)

        selectTab(app, "Trips")
        app.descendants(matching: .any)["tripRow"].firstMatch.tap()
        app.buttons["Plan"].tap()
        XCTAssertTrue(app.staticTexts["tripPlannedTotal"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.staticTexts["tripPlannedTotal"].label, "₹0.00")
    }

    @MainActor
    func testHideRefundedHidesOnlyTheFullyRefundedExpense() {
        let app = launchApp()
        selectTab(app, "Trips")
        newTrip(app, name: "Spiti")
        app.descendants(matching: .any)["tripRow"].firstMatch.tap()

        addTripExpense(app, title: "Winter gloves", amount: "1000")
        addTripExpense(app, title: "Parking", amount: "200")

        let gloves = tripExpenseRow(app, containing: "Winter gloves")
        XCTAssertTrue(gloves.waitForExistence(timeout: 20))
        gloves.tap()
        app.buttons["markTripRefundableButton"].tap()
        type(app.textFields["tripReceivedField"], "1000")
        dismissKeyboard(app)
        app.buttons["recordTripReceivedButton"].tap()
        goBack(app)

        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "tripExpenseRow").count, 2)
        let hide = app.buttons["hideRefundedButton"]
        XCTAssertTrue(hide.waitForExistence(timeout: 20))
        XCTAssertEqual(hide.label, "Hide refunded")
        hide.tap()

        XCTAssertEqual(app.buttons["hideRefundedButton"].label, "Show refunded (1)")
        XCTAssertFalse(tripExpenseRow(app, containing: "Winter gloves").exists)
        XCTAssertTrue(tripExpenseRow(app, containing: "Parking").exists)
    }

    // MARK: helpers

    @MainActor
    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        return app
    }

    @MainActor
    private func selectTab(_ app: XCUIApplication, _ name: String) {
        let tab = app.buttons["tab-\(name)"]
        XCTAssertTrue(tab.waitForExistence(timeout: 20), "no tab \(name)")
        tab.tap()
    }

    @MainActor
    private func goBack(_ app: XCUIApplication) {
        let back = app.buttons["BackButton"]
        XCTAssertTrue(back.waitForExistence(timeout: 20))
        back.tap()
    }

    @MainActor
    private func type(_ field: XCUIElement, _ text: String) {
        XCTAssertTrue(field.waitForExistence(timeout: 20), "no field \(field.identifier)")
        field.tap()
        field.typeText(text)
    }

    @MainActor
    private func dismissKeyboard(_ app: XCUIApplication) {
        let done = app.descendants(matching: .any)["keyboardDoneButton"]
        if done.waitForExistence(timeout: 3) { done.tap() }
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
    private func addTripExpense(_ app: XCUIApplication, title: String, amount: String) {
        let add = app.buttons["addTripEntryButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 20))
        add.tap()
        type(app.textFields["tripExpenseTitleField"], title)
        type(app.textFields["tripExpenseAmountField"], amount)
        app.buttons["saveTripExpenseButton"].tap()
    }

    @MainActor
    private func tripExpenseRow(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "tripExpenseRow")
            .matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
}
