import XCTest

/// Walks the screens changed by the December 2026 trips update on a scratch copy of real data: the Trips list with
/// "still to pay", the trip expense form, an expense being edited, and Search with a long list.
/// Skipped unless /tmp/hisaab-tour-enabled and /tmp/hisaab-real.sqlite exist.
/// Run with: TOUR=1 scripts/run-ui-tests.sh TripsUpdateTourUITests
final class TripsUpdateTourUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
        try XCTSkipUnless(FileManager.default.fileExists(atPath: "/tmp/hisaab-tour-enabled"), "screen tour is off")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: "/tmp/hisaab-real.sqlite"), "no database copy to tour")
    }

    @MainActor
    private func attach(_ name: String) {
        Thread.sleep(forTimeInterval: 0.9)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func launchReal() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-database", "/tmp/hisaab-real.sqlite"]
        app.launch()
        XCTAssertTrue(app.staticTexts["leftToSpend"].waitForExistence(timeout: 60))
        return app
    }

    @MainActor
    func testTripsListShowsStillToPay() {
        let app = launchReal()
        app.buttons["tab-Trips"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["tripRow"].firstMatch.waitForExistence(timeout: 20))
        attach("01-trips-list-still-to-pay")
    }

    @MainActor
    func testTripExpenseFormAndEdit() {
        let app = launchReal()
        app.buttons["tab-Trips"].tap()
        let row = app.descendants(matching: .any)["tripRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        let expenses = app.buttons["Expenses"]
        if expenses.waitForExistence(timeout: 10) { expenses.tap() }
        attach("02-trip-expenses")

        let add = app.buttons["addTripEntryButton"]
        if add.waitForExistence(timeout: 10) {
            add.tap()
            XCTAssertTrue(app.textFields["tripExpenseTitleField"].waitForExistence(timeout: 10))
            attach("03-new-trip-expense-form")
            app.buttons["Cancel"].tap()
        }

        let first = app.descendants(matching: .any)["tripExpenseRow"].firstMatch
        if first.waitForExistence(timeout: 10) {
            first.tap()
            attach("04-trip-expense-detail")
            let edit = app.buttons["editTripExpenseButton"]
            if edit.waitForExistence(timeout: 10) {
                edit.tap()
                XCTAssertTrue(app.textFields["tripExpenseAmountField"].waitForExistence(timeout: 10))
                attach("05-edit-trip-expense-form")
            }
        }
    }

    @MainActor
    func testSearchStaysSmoothAndShowsAPage() {
        let app = launchReal()
        app.buttons["tab-Search"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText("a")
        XCTAssertTrue(app.buttons["searchShowMore"].waitForExistence(timeout: 20), "no Show more after typing one letter")
        attach("06-search-one-letter-first-page")
    }
}
