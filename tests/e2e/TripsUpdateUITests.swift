import XCTest

/// The December 2026 trips update: changing the amount of a trip expense saves, and the expense form offers
/// the card, a shop and who it was for. Scenarios in tests/trips/trips/trips-update.feature.
final class TripsUpdateUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func type(_ field: XCUIElement, _ text: String) {
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText(text)
    }

    @MainActor
    private func replace(_ field: XCUIElement, with text: String) {
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        let current = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        field.typeText(text)
    }

    @MainActor
    func testChangingTheAmountOfATripExpenseSavesAndTheFormOffersShopAndSpentFor() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        let tripsTab = app.buttons["tab-Trips"]
        XCTAssertTrue(tripsTab.waitForExistence(timeout: 20))
        tripsTab.tap()
        app.buttons["newTripButton"].tap()
        type(app.textFields["tripNameField"], "Spiti Trip")
        app.buttons["saveTripButton"].tap()
        let row = app.descendants(matching: .any)["tripRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        let expenses = app.buttons["Expenses"]
        if expenses.waitForExistence(timeout: 10) { expenses.tap() }

        app.buttons["addTripEntryButton"].tap()
        type(app.textFields["tripExpenseTitleField"], "Fuel")
        type(app.textFields["tripExpenseAmountField"], "3000")
        XCTAssertTrue(app.textFields["tripShopField"].exists, "no shop field on a trip expense")
        XCTAssertTrue(app.textFields["tripSpentForField"].exists, "no spent for field on a trip expense")
        app.buttons["saveTripExpenseButton"].tap()

        let saved = app.descendants(matching: .any)["tripExpenseRow"].firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 20))
        saved.tap()
        app.buttons["editTripExpenseButton"].tap()
        replace(app.textFields["tripExpenseAmountField"], with: "3600")
        app.buttons["saveTripExpenseButton"].tap()

        XCTAssertFalse(app.staticTexts["tripExpenseError"].waitForExistence(timeout: 3), "the new amount was refused")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS '3,600'")).firstMatch.waitForExistence(timeout: 20),
            "the new amount is not shown"
        )
    }
}
