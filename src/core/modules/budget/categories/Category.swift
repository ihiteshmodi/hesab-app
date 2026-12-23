public struct SubCategoryNode: Equatable, Sendable {
    public let id: Int64
    public let name: String
}

public struct CategoryNode: Equatable, Sendable {
    public let id: Int64
    public let name: String
    public let colour: String
    public let icon: String
    public let subCategories: [SubCategoryNode]

    public init(id: Int64, name: String, colour: String, icon: String, subCategories: [SubCategoryNode]) {
        self.id = id
        self.name = name
        self.colour = colour
        self.icon = icon
        self.subCategories = subCategories
    }
}

public struct NewCategory: Sendable {
    public var name: String
    public var colour: String
    public var icon: String

    public init(name: String, colour: String = "blue", icon: String = "tag") {
        self.name = name
        self.colour = colour
        self.icon = icon
    }
}

/// A parent with an optional sub-category; `subCategory` is empty when only the parent was chosen.
public struct CategoryChoice: Hashable, Sendable {
    public let category: String
    public let subCategory: String
}

/// How many entries are filed under a category or sub-category, by kind.
public struct CategoryUse: Equatable, Sendable {
    public let expenses: Int
    public let bills: Int
    public let trips: Int
    public let tripExpenses: Int
    public let planItems: Int

    public var total: Int { expenses + bills + trips + tripExpenses + planItems }
}

/// What moving a sub-category to another category will change, worked out before anything is touched.
public struct SubCategoryMove: Equatable, Sendable {
    public let name: String
    public let from: String
    public let to: String
    /// The target's spelling when it already has this sub-category, so the two will be combined.
    public let combinesWith: String?
    public let use: CategoryUse
    /// Net of refunds, as reports count it.
    public let expenseTotal: Money

    public var message: String {
        func counted(_ count: Int, _ one: String, _ many: String, _ detail: String = "") -> String? {
            count == 0 ? nil : "\(count) \(count == 1 ? one : many)\(detail)"
        }
        let moving = [
            counted(use.expenses, "expense", "expenses", " (\(IndianMoneyFormat.string(expenseTotal)))"),
            counted(use.bills, "bill", "bills"),
            counted(use.trips, "trip", "trips"),
            counted(use.tripExpenses, "trip entry", "trip entries"),
            counted(use.planItems, "plan item", "plan items"),
        ].compactMap { $0 }
        var lines = [
            moving.isEmpty
                ? "Nothing is filed under it, so only the sub-category moves to \(to)."
                : "\(Self.listed(moving)) will move to \(to).",
        ]
        if let combinesWith { lines.append("\(to) already has \(combinesWith), so the two will be combined.") }
        lines.append("This cannot be undone.")
        return lines.joined(separator: "\n")
    }

    /// "a", "a and b", "a, b and c".
    private static func listed(_ items: [String]) -> String {
        guard let last = items.last, items.count > 1 else { return items.joined() }
        return "\(items.dropLast().joined(separator: ", ")) and \(last)"
    }
}

public enum CategoryError: Error, Equatable, Sendable {
    case nameMissing
    case nameTaken(String)
    case subCategoryTaken(parent: String, existing: String)
    case notFound(Int64)
    case inUse(name: String, use: CategoryUse, isParent: Bool)

    public var message: String {
        switch self {
        case .nameMissing: "Enter a name"
        case .nameTaken(let name): "A category called \(name) already exists"
        case .subCategoryTaken(let parent, let existing): "\(parent) already has an \(existing)"
        case .notFound: "That category no longer exists."
        case .inUse(let name, let use, let isParent):
            "\(Self.users(use)) \(name). Move them to another \(isParent ? "category" : "sub-category") first."
        }
    }

    private static func users(_ use: CategoryUse) -> String {
        let one = use.total == 1
        if use.total == use.expenses { return "\(use.total) expense\(one ? " uses" : "s use")" }
        return "\(use.total) \(one ? "entry uses" : "entries use")"
    }
}
