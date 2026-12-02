import XCTest

/// Walks the new Trip Refund screens (Trip Expenses, Pending Refunds, Trip Plan items & parts, and Backup Load my data)
/// on a scratch copy of real data. Skipped unless /tmp/hisaab-tour-enabled and /tmp/hisaab-real.sqlite exist.
/// Run with: TOUR=1 scripts/run-ui-tests.sh TripRefundsTourUITests
final class TripRefundsTourUITests: XCTestCase {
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
    private func launchReal(extraArgs: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-database", "/tmp/hisaab-real.sqlite"] + extraArgs
        app.launch()
        XCTAssertTrue(app.staticTexts["leftToSpend"].waitForExistence(timeout: 60))
        return app
    }

    @MainActor
    private func openOrCreateStartedTrip(_ app: XCUIApplication) {
        let tripsTab = app.buttons["tab-Trips"]
        XCTAssertTrue(tripsTab.waitForExistence(timeout: 20))
        tripsTab.tap()

        let existing = app.descendants(matching: .any)["tripRow"].firstMatch
        if existing.waitForExistence(timeout: 5) {
            existing.tap()
            let start = app.buttons["startTripButton"]
            if start.waitForExistence(timeout: 2) {
                start.tap()
                let expensesSegment = app.buttons["Expenses"]
                if expensesSegment.waitForExistence(timeout: 5) { expensesSegment.tap() }
            }
            return
        }

        app.buttons["newTripButton"].tap()
        let nameField = app.textFields["tripNameField"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 15))
        nameField.tap()
        nameField.typeText("Goa Trip")
        app.buttons["saveTripButton"].tap()
        XCTAssertTrue(existing.waitForExistence(timeout: 15))
        existing.tap()
    }

    @MainActor
    func testTripExpenseRefundAndPendingRefundsFlow() {
        let app = launchReal()
        openOrCreateStartedTrip(app)

        let expensesPane = app.buttons["Expenses"]
        if expensesPane.waitForExistence(timeout: 5) { expensesPane.tap() }

        let add = app.buttons["addTripEntryButton"]
        if add.waitForExistence(timeout: 10) {
            add.tap()
            let title = app.textFields["tripExpenseTitleField"]
            if title.waitForExistence(timeout: 10) {
                title.tap()
                title.typeText("Travel Jacket")
                let amount = app.textFields["tripExpenseAmountField"]
                amount.tap()
                amount.typeText("2500")
                app.buttons["saveTripExpenseButton"].tap()
            }
        }

        let firstExpense = app.descendants(matching: .any)["tripExpenseRow"].firstMatch
        if firstExpense.waitForExistence(timeout: 10) {
            firstExpense.tap()
            app.swipeUp()
            attach("01-trip-expense-refund-card")

            let mark = app.buttons["markTripRefundableButton"]
            if mark.waitForExistence(timeout: 10) {
                mark.tap()
                attach("02-trip-expense-pending-state")
            }

            let back = app.buttons["BackButton"]
            if back.waitForExistence(timeout: 10) {
                back.tap()
                attach("03-trip-expenses-list-with-pending-pill")
            }
        }

        let activityTab = app.buttons["tab-Activity"]
        if activityTab.waitForExistence(timeout: 10) {
            activityTab.tap()
            attach("04-activity-pending-refunds-tile")

            let tile = app.buttons["pendingRefundsTile"]
            if tile.waitForExistence(timeout: 10) {
                tile.tap()
                attach("05-pending-refunds-screen-with-trip-item")

                let travelRow = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Travel Jacket'")).firstMatch
                if travelRow.waitForExistence(timeout: 10) {
                    travelRow.tap()
                    app.swipeUp()
                    let field = app.textFields["tripReceivedField"]
                    if field.waitForExistence(timeout: 10) {
                        field.tap()
                        field.typeText("2000")
                        let done = app.descendants(matching: .any)["keyboardDoneButton"]
                        if done.waitForExistence(timeout: 3) { done.tap() }
                        let record = app.buttons["recordTripReceivedButton"]
                        if record.waitForExistence(timeout: 5) { record.tap() }
                        attach("06-trip-expense-settled-from-pending-refunds")
                    }
                }
            }
        }
    }

    @MainActor
    func testTripPlanPaidItemAndPartRefundFlow() {
        let app = launchReal()
        openOrCreateStartedTrip(app)

        let planSegment = app.buttons["Plan"]
        if planSegment.waitForExistence(timeout: 10) { planSegment.tap() }

        let addPlan = app.buttons["addPlanItemButton"]
        if addPlan.waitForExistence(timeout: 10) {
            addPlan.tap()
            let name = app.textFields["planItemNameField"]
            if name.waitForExistence(timeout: 10) {
                name.tap()
                name.typeText("Flight Ticket")
                let amount = app.textFields["planItemAmountField"]
                amount.tap()
                amount.typeText("4200")
                app.buttons["savePlanItemButton"].tap()
            }
        }

        let toggles = app.buttons.matching(identifier: "planPaidToggle")
        let unpaidToggle = toggles.matching(NSPredicate(format: "label == 'Not paid'")).firstMatch
        if unpaidToggle.waitForExistence(timeout: 10) {
            unpaidToggle.tap()
            let confirmPaid = app.buttons["confirmPlanPaidButton"]
            if confirmPaid.waitForExistence(timeout: 10) { confirmPaid.tap() }
        }

        let flightRow = app.staticTexts["Flight Ticket"]
        if flightRow.waitForExistence(timeout: 10) {
            flightRow.tap()
            attach("07-plan-item-sheet-with-refund-section")

            let mark = app.buttons["markTripRefundableButton"]
            if mark.waitForExistence(timeout: 10) {
                mark.tap()
                attach("08-plan-item-sheet-pending-refund")
            }

            let saveDone = app.buttons["savePlanItemButton"]
            if saveDone.waitForExistence(timeout: 5) { saveDone.tap() }
            attach("09-plan-tab-with-refund-pending-row")
        }
    }

    @MainActor
    func testBackupLoadMyDataScreen() {
        let app = launchReal(extraArgs: ["-ui-bundled-database", "/tmp/hisaab-real.sqlite"])
        app.buttons["profileButton"].tap()
        let backup = app.buttons["backupLink"]
        if backup.waitForExistence(timeout: 15) {
            backup.tap()
            attach("10-backup-screen-load-my-data")

            let loadButton = app.buttons["loadMyDataButton"]
            if loadButton.waitForExistence(timeout: 10) {
                loadButton.tap()
                attach("11-backup-load-my-data-confirmation")
            }
        }
    }
}
