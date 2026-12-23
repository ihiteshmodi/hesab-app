import XCTest

/// Moving a sub-category to another category. Spec: tests/budget/categories/move-sub-category.feature.
final class SubCategoryMoveUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testMovingASubCategoryFilesItUnderTheNewCategoryAndHidesTheCurrentOne() {
        let app = launchApp()
        openCategories(app)

        let clothing = row(app, "subCategoryRow", "Clothing")
        XCTAssertTrue(clothing.waitForExistence(timeout: 20))
        clothing.press(forDuration: 1.5)
        app.buttons["Move to category…"].tap()

        XCTAssertTrue(app.navigationBars["Move Clothing to"].waitForExistence(timeout: 20))
        XCTAssertFalse(row(app, "moveTargetRow", "Lifestyle").exists)
        row(app, "moveTargetRow", "Personal").tap()

        XCTAssertTrue(app.alerts["Move Clothing to Personal?"].waitForExistence(timeout: 20))
        app.alerts.buttons["Move"].tap()

        XCTAssertTrue(row(app, "subCategoryRow", "Clothing").waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Personal"].exists)
    }

    @MainActor
    func testCancellingTheMoveChangesNothing() {
        let app = launchApp()
        openCategories(app)

        let clothing = row(app, "subCategoryRow", "Clothing")
        XCTAssertTrue(clothing.waitForExistence(timeout: 20))
        clothing.press(forDuration: 1.5)
        app.buttons["Move to category…"].tap()
        row(app, "moveTargetRow", "Personal").tap()

        XCTAssertTrue(app.alerts["Move Clothing to Personal?"].waitForExistence(timeout: 20))
        app.alerts.buttons["Cancel"].tap()

        XCTAssertTrue(row(app, "subCategoryRow", "Clothing").waitForExistence(timeout: 20))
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
    private func openCategories(_ app: XCUIApplication) {
        let profile = app.buttons["profileButton"]
        XCTAssertTrue(profile.waitForExistence(timeout: 20))
        profile.tap()
        let link = app.buttons["categoriesLink"]
        XCTAssertTrue(link.waitForExistence(timeout: 20))
        link.tap()
    }

    /// Finds an element by accessibility identifier and visible label, whatever its element type.
    @MainActor
    private func row(_ app: XCUIApplication, _ identifier: String, _ label: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ AND label == %@", identifier, label))
            .firstMatch
    }
}
