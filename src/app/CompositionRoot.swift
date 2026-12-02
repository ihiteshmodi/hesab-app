import Foundation
import HisaabCore

/// Environment checks and wiring live here and nowhere else.
enum CompositionRoot {
    static func makeApp() -> BudgetApp {
        do {
            let arguments = ProcessInfo.processInfo.arguments
            let database = try openDatabase(arguments)
            let app = BudgetApp(database: database, clock: SystemDayClock())
            // The in-memory test database starts empty, so a test asks for the lock to be on from the first screen.
            if arguments.contains("-ui-testing"), arguments.contains("-ui-app-lock") { try app.updatePreferences { $0.appLock = true } }
            if arguments.contains("-ui-testing"), arguments.contains("-ui-demo-data") { DemoData.seed(app) }
            if arguments.contains("-ui-testing"), arguments.contains("-ui-extras") { DemoData.seedExtras(database) }
            if arguments.contains("-ui-testing"), arguments.contains("-ui-hide-balances") { try app.updatePreferences { $0.hideBalances = true } }
            return app
        } catch {
            // Without its database the app has nothing to show, so stop rather than run on empty data.
            fatalError("Could not open the Hisaab database: \(error)")
        }
    }

    /// A UI test starts from an empty in-memory database, or from a scratch copy of a file named after `-ui-database`
    /// (so a screenshot run can use real data without ever touching the real file).
    private static func openDatabase(_ arguments: [String]) throws -> AppDatabase {
        guard arguments.contains("-ui-testing") else { return try AppDatabase.file(at: try databaseFileURL()) }
        guard let flag = arguments.firstIndex(of: "-ui-database"), flag + 1 < arguments.count else { return try AppDatabase.inMemory() }
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("ui-\(UUID().uuidString).sqlite")
        try FileManager.default.copyItem(at: URL(fileURLWithPath: arguments[flag + 1]), to: copy)
        return try AppDatabase.file(at: copy)
    }

    private static func databaseFileURL() throws -> URL {
        try dataFolder().appendingPathComponent("hisaab.sqlite")
    }

    /// Where the copy of the previous data goes before a restore.
    static func backupsFolder() throws -> URL {
        let folder = try dataFolder().appendingPathComponent("Backups", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// A personal `budget-*.sqlite` shipped inside a local `.ipa`, or staged via `-ui-bundled-database` in UI tests.
    static func bundledBackupURL() -> URL? {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-ui-testing") {
            guard let flag = arguments.firstIndex(of: "-ui-bundled-database"), flag + 1 < arguments.count else { return nil }
            return URL(fileURLWithPath: arguments[flag + 1])
        }
        return BundledBackup.latest(in: Bundle.main.resourceURL)
    }

    private static func dataFolder() throws -> URL {
        let folder = try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Hisaab", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
