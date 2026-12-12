import Foundation
import GRDB
import Testing
@testable import HisaabCore

/// The owner's own export, kept in the git-ignored output/ folder. These run only where that file exists,
/// so every schema change is proved against real data before it ships.
struct RealDatabaseTests {
    /// The newest budget-*.sqlite in output/, so a newer export is picked up without editing this file.
    private static let export: URL = {
        let output = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("output")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: output.path)) ?? []
        let newest = names.filter { $0.hasPrefix("budget-") && $0.hasSuffix(".sqlite") }.sorted().last ?? "budget-missing.sqlite"
        return output.appendingPathComponent(newest)
    }()

    private static var present: Bool { FileManager.default.fileExists(atPath: export.path) }

    @Test(.enabled(if: RealDatabaseTests.present))
    func searchingOneLetterOnTheRealExportIsFastAndOnlyDrawsAPage() throws {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("real-\(UUID().uuidString).sqlite")
        try FileManager.default.copyItem(at: Self.export, to: scratch)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let app = BudgetApp(database: try AppDatabase.inMemory(), clock: FixedDayClock(date: day("2026-12-12")))
        try app.confirmImport(try app.prepareImport(scratch), keepingPreviousIn: FileManager.default.temporaryDirectory)
        _ = try app.searchExpenses("a")

        let started = ContinuousClock.now
        let results = try app.searchExpenses("a")
        let elapsed = ContinuousClock.now - started

        #expect(results.matchCount > 1_000)
        #expect(results.showing(first: 50).groups.flatMap(\.expenses).count == 50)
        #expect(elapsed < .milliseconds(300))
    }
    @Test(.enabled(if: RealDatabaseTests.present))
    func theRealExportRestoresIntoTheCurrentSchemaWithEveryEntryKept() throws {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("real-\(UUID().uuidString).sqlite")
        try FileManager.default.copyItem(at: Self.export, to: scratch)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let app = BudgetApp(database: try AppDatabase.inMemory(), clock: FixedDayClock(date: day("2026-11-23")))

        let source = try DatabaseQueue(path: scratch.path)
        let expenseRows = try source.read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM expense") ?? 0 }
        let incomeRows = try source.read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM income_entry") ?? 0 }

        let preview = try app.prepareImport(scratch)
        try app.confirmImport(preview, keepingPreviousIn: FileManager.default.temporaryDirectory)

        #expect(preview.backupEntries == expenseRows + incomeRows)
        #expect(try app.spendingBreakdown(.allTime, by: .category).expenses.count == expenseRows)
        // Every screen's data loads on the migrated file.
        _ = try app.monthBudget()
        _ = try app.cardBills()
        _ = try app.trips()
        _ = try app.payoutSchemes().sorted(by: .maturity)
        _ = try app.upcomingIncome()
        _ = try app.searchIncome("a")
        // Looking inside the trips must not change what was spent.
        let byCategory = try app.spendingBreakdown(.allTime, by: .category).total
        #expect(try app.spendingBreakdown(.allTime, by: .paymentMethod).total == byCategory)
        #expect(try app.spendingBreakdown(.allTime, by: .entity).total == byCategory)
        #expect(try app.spendingBreakdown(.allTime, by: .spentFor).total == byCategory)
    }
}
