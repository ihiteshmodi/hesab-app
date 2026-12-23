import GRDB

/// The category lists, and the text on other entries that refers to them by name.
final class CategoryRepository: Sendable {
    /// Every table that files its rows under a category by name.
    private static let filedTables = ["expense", "bill", "trip", "trip_expense", "trip_plan_item"]

    private let database: AppDatabase

    init(database: AppDatabase) {
        self.database = database
    }

    /// The saved spelling of a sub-category typed on an expense, saving it under its category first when it is new.
    /// A category that is not in the list (old imported data) is left alone.
    static func canonicalSub(_ db: Database, category: String, _ name: String?) throws -> String? {
        guard let trimmed = name?.trimmed, !trimmed.isEmpty else { return nil }
        guard let parentID = try Int64.fetchOne(db, sql: "SELECT id FROM category WHERE name = ?", arguments: [category]) else {
            return trimmed
        }
        if let saved = try String.fetchOne(
            db, sql: "SELECT name FROM sub_category WHERE category_id = ? AND name = ? COLLATE NOCASE", arguments: [parentID, trimmed]
        ) {
            return saved
        }
        try db.execute(sql: "INSERT INTO sub_category (category_id, name) VALUES (?, ?)", arguments: [parentID, trimmed])
        return trimmed
    }

    func all() throws -> [CategoryNode] {
        try database.writer.read { db in
            let subs = try Row.fetchAll(db, sql: "SELECT id, category_id, name FROM sub_category ORDER BY id")
            return try Row.fetchAll(db, sql: "SELECT id, name, colour, icon FROM category ORDER BY id").map { row in
                let id: Int64 = row["id"]
                return CategoryNode(
                    id: id, name: row["name"], colour: row["colour"], icon: row["icon"],
                    subCategories: subs.filter { ($0["category_id"] as Int64) == id }
                        .map { SubCategoryNode(id: $0["id"], name: $0["name"]) }
                )
            }
        }
    }

    func parent(_ id: Int64) throws -> CategoryNode {
        guard let found = try all().first(where: { $0.id == id }) else { throw CategoryError.notFound(id) }
        return found
    }

    func addParent(_ new: NewCategory, name: String) throws -> CategoryNode {
        try database.writer.write { db in
            try db.execute(
                sql: "INSERT INTO category (name, colour, icon) VALUES (?, ?, ?)", arguments: [name, new.colour, new.icon]
            )
            return CategoryNode(id: db.lastInsertedRowID, name: name, colour: new.colour, icon: new.icon, subCategories: [])
        }
    }

    func addSub(parentID: Int64, name: String) throws -> SubCategoryNode {
        try database.writer.write { db in
            try db.execute(sql: "INSERT INTO sub_category (category_id, name) VALUES (?, ?)", arguments: [parentID, name])
            return SubCategoryNode(id: db.lastInsertedRowID, name: name)
        }
    }

    func renameParent(_ id: Int64, to name: String) throws {
        let old = try parent(id).name
        try database.writer.write { db in
            try db.execute(sql: "UPDATE category SET name = ? WHERE id = ?", arguments: [name, id])
            for table in Self.filedTables {
                try db.execute(sql: "UPDATE \(table) SET category = ? WHERE category = ?", arguments: [name, old])
            }
        }
    }

    func renameSub(_ id: Int64, to name: String) throws {
        let (parentName, old) = try owner(of: id)
        try database.writer.write { db in
            try db.execute(sql: "UPDATE sub_category SET name = ? WHERE id = ?", arguments: [name, id])
            try Self.refile(db, from: (parentName, old), to: (parentName, name))
        }
    }

    func merge(_ id: Int64, into targetID: Int64) throws {
        let from = try owner(of: id)
        let to = try owner(of: targetID)
        try database.writer.write { db in
            try Self.refile(db, from: from, to: to)
            try db.execute(sql: "DELETE FROM sub_category WHERE id = ?", arguments: [id])
        }
    }

    func move(_ id: Int64, to parent: CategoryNode) throws {
        let from = try owner(of: id)
        try database.writer.write { db in
            try db.execute(sql: "UPDATE sub_category SET category_id = ? WHERE id = ?", arguments: [parent.id, id])
            try Self.refile(db, from: from, to: (parent.name, from.name))
        }
    }

    /// What the expenses under a sub-category cost after refunds.
    func expenseTotal(parent: String, sub: String) throws -> Money {
        try database.writer.read { db in
            Money(paise: try Int.fetchOne(db, sql: """
                SELECT SUM(amount_paise - CASE refund_state WHEN 'settled' THEN received_paise ELSE 0 END)
                FROM expense WHERE category = ? AND sub_category = ? COLLATE NOCASE
                """, arguments: [parent, sub]) ?? 0)
        }
    }

    /// Bills and trips may hold a sub-category in other capitals than the saved one, so it is matched without case.
    private static func refile(_ db: Database, from: (parent: String, name: String), to: (parent: String, name: String)) throws {
        for table in filedTables {
            try db.execute(
                sql: "UPDATE \(table) SET category = ?, sub_category = ? WHERE category = ? AND sub_category = ? COLLATE NOCASE",
                arguments: [to.parent, to.name, from.parent, from.name]
            )
        }
    }

    func deleteParent(_ id: Int64) throws {
        _ = try parent(id)
        try database.writer.write { db in try db.execute(sql: "DELETE FROM category WHERE id = ?", arguments: [id]) }
    }

    func deleteSub(_ id: Int64) throws {
        _ = try owner(of: id)
        try database.writer.write { db in try db.execute(sql: "DELETE FROM sub_category WHERE id = ?", arguments: [id]) }
    }

    func use(parent: String, sub: String? = nil) throws -> CategoryUse {
        try database.writer.read { db in
            func count(_ table: String) throws -> Int {
                guard let sub else {
                    return try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \(table) WHERE category = ?", arguments: [parent]) ?? 0
                }
                return try Int.fetchOne(
                    db, sql: "SELECT COUNT(*) FROM \(table) WHERE category = ? AND sub_category = ? COLLATE NOCASE", arguments: [parent, sub]
                ) ?? 0
            }
            return CategoryUse(
                expenses: try count("expense"), bills: try count("bill"), trips: try count("trip"),
                tripExpenses: try count("trip_expense"), planItems: try count("trip_plan_item")
            )
        }
    }

    /// Newest use first, each pair once.
    func recentChoices(limit: Int) throws -> [CategoryChoice] {
        try database.writer.read { db in
            let rows = try Row.fetchAll(db, sql: """
                SELECT category, sub_category FROM expense
                WHERE sub_category IS NOT NULL AND sub_category <> ''
                ORDER BY date DESC, id DESC
                """)
            var seen = Set<CategoryChoice>()
            var result: [CategoryChoice] = []
            for row in rows {
                let choice = CategoryChoice(category: row["category"], subCategory: row["sub_category"])
                if seen.insert(choice).inserted { result.append(choice) }
                if result.count == limit { break }
            }
            return result
        }
    }

    func latestChoice(forDescription text: String) throws -> CategoryChoice? {
        try choice("""
            SELECT category, COALESCE(sub_category, '') AS sub FROM expense
            WHERE lower(trim(description)) = lower(trim(?)) ORDER BY date DESC, id DESC LIMIT 1
            """, [text])
    }

    func commonChoice(forEntity name: String) throws -> CategoryChoice? {
        try choice("""
            SELECT category, COALESCE(sub_category, '') AS sub FROM expense WHERE entity = ? COLLATE NOCASE
            GROUP BY category, sub ORDER BY COUNT(*) DESC, MAX(date) DESC LIMIT 1
            """, [name.trimmed])
    }

    func search(_ text: String) throws -> [CategoryChoice] {
        let pattern = "%\(text.trimmed)%"
        return try database.writer.read { db in
            let parents = try Row.fetchAll(db, sql: "SELECT name FROM category WHERE name LIKE ? ORDER BY id", arguments: [pattern])
            let subs = try Row.fetchAll(db, sql: """
                SELECT category.name AS parent, sub_category.name AS sub FROM sub_category
                JOIN category ON category.id = sub_category.category_id
                WHERE sub_category.name LIKE ? ORDER BY sub_category.id
                """, arguments: [pattern])
            return parents.map { CategoryChoice(category: $0["name"], subCategory: "") }
                + subs.map { CategoryChoice(category: $0["parent"], subCategory: $0["sub"]) }
        }
    }

    func owner(of subID: Int64) throws -> (parent: String, name: String) {
        try database.writer.read { db in
            guard let row = try Row.fetchOne(db, sql: """
                SELECT category.name AS parent, sub_category.name AS sub FROM sub_category
                JOIN category ON category.id = sub_category.category_id WHERE sub_category.id = ?
                """, arguments: [subID]) else { throw CategoryError.notFound(subID) }
            return (row["parent"], row["sub"])
        }
    }

    private func choice(_ sql: String, _ arguments: [String]) throws -> CategoryChoice? {
        try database.writer.read { db in
            try Row.fetchOne(db, sql: sql, arguments: StatementArguments(arguments))
                .map { CategoryChoice(category: $0["category"], subCategory: $0["sub"]) }
        }
    }
}
