import XCTest

/// Screenshot tour of the refund and sub-category move screens on a scratch copy of real data.
/// Skipped unless /tmp/hisaab-tour-enabled and /tmp/hisaab-real.sqlite exist. Never moves anything: the move is cancelled.
/// Run with: TOUR=1 scripts/run-ui-tests.sh RefundsAndMoveTourUITests
final class RefundsAndMoveTourUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
        try XCTSkipUnless(FileManager.default.fileExists(atPath: "/tmp/hisaab-tour-enabled"), "screen tour is off")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: "/tmp/hisaab-real.sqlite"), "no database copy to tour")
    }

    @MainActor
    func testTourRefundsAndMoveScreens() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-database", "/tmp/hisaab-real.sqlite"]
        app.launch()
        XCTAssertTrue(app.staticTexts["leftToSpend"].waitForExistence(timeout: 60))

        app.buttons["tab-Trips"].tap()
        openTrip(app, containing: "Lakshwadeep")
        app.buttons["Plan"].tap()
        attach(app, "lakshwadeep-plan")
        goBack(app)

        openTrip(app, containing: "Spiti")
        app.buttons["Expenses"].firstMatch.tap()
        attach(app, "spiti-expenses")
        let hide = app.buttons["hideRefundedButton"]
        if hide.waitForExistence(timeout: 5) {
            hide.tap()
            attach(app, "spiti-expenses-hidden")
        }
        goBack(app)

        app.buttons["tab-Activity"].tap()
        app.buttons["profileButton"].tap()
        app.buttons["categoriesLink"].tap()
        let clothing = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ AND label == %@", "subCategoryRow", "Rented Clothing & Accesories")).firstMatch
        if clothing.waitForExistence(timeout: 10) {
            clothing.press(forDuration: 1.5)
            app.buttons["Move to category…"].tap()
            attach(app, "move-target-picker")
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier == %@ AND label == %@", "moveTargetRow", "Personal")).firstMatch.tap()
            attach(app, "move-confirmation")
            app.alerts.buttons["Cancel"].tap()
        }
    }

    @MainActor
    private func openTrip(_ app: XCUIApplication, containing name: String) {
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "tripRow", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "no trip \(name)")
        row.tap()
    }

    @MainActor
    private func goBack(_ app: XCUIApplication) {
        let back = app.buttons["BackButton"]
        if back.waitForExistence(timeout: 10) { back.tap() }
    }

    @MainActor
    private func attach(_ app: XCUIApplication, _ name: String) {
        Thread.sleep(forTimeInterval: 0.9)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
