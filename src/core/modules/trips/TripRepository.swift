import Foundation
import GRDB

final class TripRepository: Sendable {
    private let database: AppDatabase

    init(database: AppDatabase) {
        self.database = database
    }

    // MARK: people and groups

    func people(of tripID: Int64) throws -> [Person] {
        try database.writer.read { db in
            try Row.fetchAll(db, sql: "SELECT id, name FROM trip_person WHERE trip_id = ? ORDER BY id", arguments: [tripID])
                .map { Person(id: $0["id"], tripID: tripID, name: $0["name"]) }
        }
    }

    func addPerson(_ name: String, to tripID: Int64) throws -> Person {
        try database.writer.write { db in
            try db.execute(sql: "INSERT INTO trip_person (trip_id, name) VALUES (?, ?)", arguments: [tripID, name])
            return Person(id: db.lastInsertedRowID, tripID: tripID, name: name)
        }
    }

    func deletePerson(_ id: Int64) throws {
        try database.writer.write { db in
            try db.execute(sql: "DELETE FROM trip_person WHERE id = ?", arguments: [id])
            try db.execute(sql: "DELETE FROM trip_group_member WHERE participant_id = ?", arguments: [id])
        }
    }

    func groups(of tripID: Int64) throws -> [TripGroup] {
        try database.writer.read { db in
            let members = try Row.fetchAll(db, sql: """
                SELECT group_id, participant_id FROM trip_group_member
                JOIN trip_group ON trip_group.id = group_id WHERE trip_id = ?
                """, arguments: [tripID])
            return try Row.fetchAll(db, sql: "SELECT id, name FROM trip_group WHERE trip_id = ? ORDER BY id", arguments: [tripID])
                .map { row in
                    let id: Int64 = row["id"]
                    return TripGroup(
                        id: id, tripID: tripID, name: row["name"],
                        members: Set(members.filter { ($0["group_id"] as Int64) == id }.map { Participant(stored: $0["participant_id"]) })
                    )
                }
        }
    }

    func saveGroup(id: Int64?, tripID: Int64, name: String, members: Set<Participant>) throws {
        try database.writer.write { db in
            let groupID: Int64
            if let id {
                try db.execute(sql: "UPDATE trip_group SET name = ? WHERE id = ?", arguments: [name, id])
                try db.execute(sql: "DELETE FROM trip_group_member WHERE group_id = ?", arguments: [id])
                groupID = id
            } else {
                try db.execute(sql: "INSERT INTO trip_group (trip_id, name) VALUES (?, ?)", arguments: [tripID, name])
                groupID = db.lastInsertedRowID
            }
            for member in members {
                try db.execute(
                    sql: "INSERT INTO trip_group_member (group_id, participant_id) VALUES (?, ?)", arguments: [groupID, member.storedID]
                )
            }
        }
    }

    func deleteGroup(_ id: Int64) throws {
        try database.writer.write { db in try db.execute(sql: "DELETE FROM trip_group WHERE id = ?", arguments: [id]) }
    }

    // MARK: tags

    func customTags() throws -> [String] {
        try database.writer.read { db in try String.fetchAll(db, sql: "SELECT name FROM trip_tag ORDER BY rowid") }
    }

    func addTag(_ name: String) throws {
        try database.writer.write { db in try db.execute(sql: "INSERT OR IGNORE INTO trip_tag (name) VALUES (?)", arguments: [name]) }
    }

    func deleteTag(_ name: String) throws {
        try database.writer.write { db in try db.execute(sql: "DELETE FROM trip_tag WHERE name = ?", arguments: [name]) }
    }

    // MARK: trips

    func trips() throws -> [Trip] {
        try database.writer.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM trip ORDER BY id").map(Self.trip)
        }
    }

    private static func trip(_ row: Row) throws -> Trip {
        Trip(
            id: row["id"], name: row["name"], currency: row["currency"],
            rate: (row["rate"] as String?).flatMap { Decimal(string: $0) }, ledgerName: row["ledger_name"],
            category: row["category"], subCategory: row["sub_category"],
            paymentMethod: PaymentMethod(
                name: row["payment_name"], source: PaymentMethod.Source(rawValue: row["payment_source"]) ?? .bank
            ),
            endDate: try (row["end_date"] as String?).map { try CalendarDate(isoString: $0) },
            startDate: try (row["start_date"] as String?).map { try CalendarDate(isoString: $0) }, isSettled: row["settled"],
            isPlanning: row["planning"]
        )
    }

    func trip(_ id: Int64) throws -> Trip {
        let found = try database.writer.read { db in try Row.fetchOne(db, sql: "SELECT * FROM trip WHERE id = ?", arguments: [id]) }
        guard let found else { throw TripError.notFound(id) }
        return try Self.trip(found)
    }

    func insert(_ new: NewTrip, name: String, ledgerName: String) throws -> Trip {
        let id = try database.writer.write { db -> Int64 in
            try db.execute(sql: """
                INSERT INTO trip (name, currency, rate, ledger_name, category, sub_category, payment_name, payment_source, end_date, planning, start_date)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """, arguments: [
                    name, new.currency, new.rate.map { "\($0)" }, ledgerName, new.category, new.subCategory,
                    new.paymentMethod.name, new.paymentMethod.source.rawValue, new.endDate?.isoString, new.isPlanning,
                    new.startDate?.isoString,
                ])
            return db.lastInsertedRowID
        }
        return try trip(id)
    }

    func update(_ id: Int64, _ new: NewTrip, name: String, ledgerName: String) throws {
        try database.writer.write { db in
            try db.execute(sql: """
                UPDATE trip SET name = ?, currency = ?, rate = ?, ledger_name = ?, category = ?, sub_category = ?,
                    payment_name = ?, payment_source = ?, end_date = ?, start_date = ? WHERE id = ?
                """, arguments: [
                    name, new.currency, new.rate.map { "\($0)" }, ledgerName, new.category, new.subCategory,
                    new.paymentMethod.name, new.paymentMethod.source.rawValue, new.endDate?.isoString, new.startDate?.isoString, id,
                ])
        }
    }

    func startTrip(_ id: Int64) throws {
        try database.writer.write { db in
            try db.execute(sql: "UPDATE trip SET planning = 0 WHERE id = ?", arguments: [id])
            guard db.changesCount > 0 else { throw TripError.notFound(id) }
        }
    }

    // MARK: plan

    func planItems(of tripID: Int64) throws -> [TripPlanItem] {
        try database.writer.read { db in
            let rows = try Row.fetchAll(db, sql: "SELECT * FROM trip_plan_item WHERE trip_id = ? ORDER BY id", arguments: [tripID])
            return try rows.map { try Self.assemble(db, $0) }
        }
    }

    func planItem(_ id: Int64) throws -> TripPlanItem {
        let item = try database.writer.read { db -> TripPlanItem? in
            guard let row = try Row.fetchOne(db, sql: "SELECT * FROM trip_plan_item WHERE id = ?", arguments: [id]) else { return nil }
            return try Self.assemble(db, row)
        }
        guard let item else { throw TripError.planItemNotFound(id) }
        return item
    }

    private static func assemble(_ db: Database, _ row: Row) throws -> TripPlanItem {
        let id: Int64 = row["id"]
        let name: String = row["description"]
        let payments = try Row.fetchAll(db, sql: "SELECT * FROM trip_plan_payment WHERE item_id = ?", arguments: [id]).map(payment)
            .sorted { ($0.dueDate ?? CalendarDate.farFuture, $0.id) < ($1.dueDate ?? CalendarDate.farFuture, $1.id) }
        let legs = try Row.fetchAll(db, sql: "SELECT * FROM trip_leg WHERE item_id = ? ORDER BY id", arguments: [id]).map { try leg($0, itemName: name) }
        return TripPlanItem(
            id: id, tripID: row["trip_id"], description: name, enteredAmount: Money(paise: row["amount_paise"]),
            tag: row["tag"], category: row["category"], subCategory: row["sub_category"], note: row["note"],
            dueDate: try (row["due_date"] as String?).map { try CalendarDate(isoString: $0) }, paidExpenseID: row["trip_expense_id"],
            payments: payments, legs: legs
        )
    }

    private static func payment(_ row: Row) throws -> TripPlanPayment {
        TripPlanPayment(
            id: row["id"], itemID: row["item_id"], label: row["label"], amount: Money(paise: row["amount_paise"]),
            dueDate: try (row["due_date"] as String?).map { try CalendarDate(isoString: $0) }, paidExpenseID: row["trip_expense_id"]
        )
    }

    private static func leg(_ row: Row, itemName: String) throws -> TripLeg {
        TripLeg(
            id: row["id"], itemID: row["item_id"], itemName: itemName, mode: TravelMode(rawValue: row["mode"]) ?? .other,
            from: row["from_place"], to: row["to_place"], carrier: row["carrier"], number: row["number"],
            departure: try (row["departure_date"] as String?).map { try CalendarDate(isoString: $0) },
            departureMinutes: row["departure_minutes"],
            arrivalDate: try (row["arrival_date"] as String?).map { try CalendarDate(isoString: $0) },
            arrivalMinutes: row["arrival_minutes"], isBooked: row["booked"]
        )
    }

    /// Saves the item with its parts and legs in one step, and returns its id.
    func addPlanItem(
        tripID: Int64, description: String, amount: Money, tag: String, category: String, subCategory: String, note: String,
        dueDate: CalendarDate?, payments: [NewTripPlanPayment], legs: [NewTripLeg]
    ) throws -> Int64 {
        try database.writer.write { db in
            let sub = try CategoryRepository.canonicalSub(db, category: category, subCategory) ?? ""
            try db.execute(sql: """
                INSERT INTO trip_plan_item (trip_id, description, amount_paise, tag, category, sub_category, note, due_date)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """, arguments: [tripID, description, amount.paise, tag, category, sub, note, dueDate?.isoString])
            let id = db.lastInsertedRowID
            for part in payments { try Self.insert(db, part, into: id) }
            for leg in legs { try Self.insert(db, leg, into: id) }
            return id
        }
    }

    func updatePlanItem(
        _ id: Int64, description: String, amount: Money, tag: String, category: String, subCategory: String, note: String,
        dueDate: CalendarDate?
    ) throws {
        try database.writer.write { db in
            let sub = try CategoryRepository.canonicalSub(db, category: category, subCategory) ?? ""
            try db.execute(sql: """
                UPDATE trip_plan_item SET description = ?, amount_paise = ?, tag = ?, category = ?, sub_category = ?, note = ?, due_date = ?
                WHERE id = ?
                """, arguments: [description, amount.paise, tag, category, sub, note, dueDate?.isoString, id])
            guard db.changesCount > 0 else { throw TripError.planItemNotFound(id) }
        }
    }

    func deletePlanItem(_ id: Int64) throws {
        try database.writer.write { db in
            try db.execute(sql: "DELETE FROM trip_plan_item WHERE id = ?", arguments: [id])
            guard db.changesCount > 0 else { throw TripError.planItemNotFound(id) }
        }
    }

    func setPlanItemExpense(_ id: Int64, _ expenseID: Int64?) throws {
        try database.writer.write { db in
            try db.execute(sql: "UPDATE trip_plan_item SET trip_expense_id = ? WHERE id = ?", arguments: [expenseID, id])
        }
    }

    // MARK: plan parts

    private static func insert(_ db: Database, _ part: NewTripPlanPayment, into itemID: Int64) throws {
        try db.execute(sql: """
            INSERT INTO trip_plan_payment (item_id, label, amount_paise, due_date) VALUES (?, ?, ?, ?)
            """, arguments: [itemID, part.label, part.amount?.paise ?? 0, part.dueDate?.isoString])
    }

    func addPayment(_ part: NewTripPlanPayment, to itemID: Int64) throws -> Int64 {
        try database.writer.write { db in
            try Self.insert(db, part, into: itemID)
            return db.lastInsertedRowID
        }
    }

    func payment(_ id: Int64) throws -> TripPlanPayment {
        let row = try database.writer.read { db in try Row.fetchOne(db, sql: "SELECT * FROM trip_plan_payment WHERE id = ?", arguments: [id]) }
        guard let row else { throw TripError.paymentNotFound(id) }
        return try Self.payment(row)
    }

    func updatePayment(_ id: Int64, _ part: NewTripPlanPayment) throws {
        try database.writer.write { db in
            try db.execute(sql: """
                UPDATE trip_plan_payment SET label = ?, amount_paise = ?, due_date = ? WHERE id = ?
                """, arguments: [part.label, part.amount?.paise ?? 0, part.dueDate?.isoString, id])
            guard db.changesCount > 0 else { throw TripError.paymentNotFound(id) }
        }
    }

    func deletePayment(_ id: Int64) throws {
        try database.writer.write { db in
            try db.execute(sql: "DELETE FROM trip_plan_payment WHERE id = ?", arguments: [id])
            guard db.changesCount > 0 else { throw TripError.paymentNotFound(id) }
        }
    }

    func setPaymentExpense(_ id: Int64, _ expenseID: Int64?) throws {
        try database.writer.write { db in
            try db.execute(sql: "UPDATE trip_plan_payment SET trip_expense_id = ? WHERE id = ?", arguments: [expenseID, id])
        }
    }

    // MARK: travel legs

    private static func insert(_ db: Database, _ leg: NewTripLeg, into itemID: Int64) throws {
        try db.execute(sql: """
            INSERT INTO trip_leg (
                item_id, mode, from_place, to_place, carrier, number, departure_date, departure_minutes, arrival_date, arrival_minutes, booked
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, arguments: [
                itemID, leg.mode.rawValue, leg.from, leg.to, leg.carrier, leg.number, leg.departure?.isoString, leg.departureMinutes,
                leg.arrivalDate?.isoString, leg.arrivalMinutes, leg.isBooked,
            ])
    }

    func addLeg(_ leg: NewTripLeg, to itemID: Int64) throws -> Int64 {
        try database.writer.write { db in
            try Self.insert(db, leg, into: itemID)
            return db.lastInsertedRowID
        }
    }

    func leg(_ id: Int64) throws -> TripLeg {
        let found = try database.writer.read { db -> TripLeg? in
            guard let row = try Row.fetchOne(db, sql: """
                SELECT trip_leg.*, trip_plan_item.description AS item_name FROM trip_leg
                JOIN trip_plan_item ON trip_plan_item.id = item_id WHERE trip_leg.id = ?
                """, arguments: [id]) else { return nil }
            return try Self.leg(row, itemName: row["item_name"])
        }
        guard let found else { throw TripError.legNotFound(id) }
        return found
    }

    func updateLeg(_ id: Int64, _ leg: NewTripLeg) throws {
        try database.writer.write { db in
            try db.execute(sql: """
                UPDATE trip_leg SET mode = ?, from_place = ?, to_place = ?, carrier = ?, number = ?, departure_date = ?,
                    departure_minutes = ?, arrival_date = ?, arrival_minutes = ?, booked = ? WHERE id = ?
                """, arguments: [
                    leg.mode.rawValue, leg.from, leg.to, leg.carrier, leg.number, leg.departure?.isoString, leg.departureMinutes,
                    leg.arrivalDate?.isoString, leg.arrivalMinutes, leg.isBooked, id,
                ])
            guard db.changesCount > 0 else { throw TripError.legNotFound(id) }
        }
    }

    func deleteLeg(_ id: Int64) throws {
        try database.writer.write { db in
            try db.execute(sql: "DELETE FROM trip_leg WHERE id = ?", arguments: [id])
            guard db.changesCount > 0 else { throw TripError.legNotFound(id) }
        }
    }

    func setSettled(_ id: Int64, _ settled: Bool) throws {
        try database.writer.write { db in
            try db.execute(sql: "UPDATE trip SET settled = ? WHERE id = ?", arguments: [settled, id])
            guard db.changesCount > 0 else { throw TripError.notFound(id) }
        }
    }

    func delete(_ id: Int64) throws {
        try database.writer.write { db in try db.execute(sql: "DELETE FROM trip WHERE id = ?", arguments: [id]) }
    }

    func linkedExpenseID(_ tripID: Int64) throws -> Int64? {
        try database.writer.read { db in
            try Int64.fetchOne(db, sql: "SELECT expense_id FROM trip WHERE id = ?", arguments: [tripID])
        }
    }

    func setLinkedExpense(_ tripID: Int64, _ expenseID: Int64?) throws {
        try database.writer.write { db in
            try db.execute(sql: "UPDATE trip SET expense_id = ? WHERE id = ?", arguments: [expenseID, tripID])
        }
    }

    // MARK: expenses

    func expenses(of tripID: Int64) throws -> [TripExpense] {
        try database.writer.read { db in
            let shares = try Row.fetchAll(db, sql: """
                SELECT trip_share.trip_expense_id, participant_id, trip_share.amount_paise FROM trip_share
                JOIN trip_expense ON trip_expense.id = trip_share.trip_expense_id WHERE trip_expense.trip_id = ?
                """, arguments: [tripID])
            let withReceipt = Set(try Int64.fetchAll(db, sql: """
                SELECT expense_id FROM trip_receipt JOIN trip_expense ON trip_expense.id = expense_id WHERE trip_id = ?
                """, arguments: [tripID]))
            return try Row.fetchAll(db, sql: "SELECT * FROM trip_expense WHERE trip_id = ? ORDER BY id", arguments: [tripID]).map { row in
                let id: Int64 = row["id"]
                var mine: [Participant: Money] = [:]
                for share in shares where (share["trip_expense_id"] as Int64) == id {
                    mine[Participant(stored: share["participant_id"])] = Money(paise: share["amount_paise"])
                }
                let refundState: String = row["refund_state"] ?? "none"
                let receivedPaise: Int = row["received_paise"] ?? 0
                let refund: RefundState = switch refundState {
                case "pending": .pending
                case "settled": .settled(received: Money(paise: receivedPaise))
                default: .notRefundable
                }
                return TripExpense(
                    id: id, tripID: tripID, description: row["description"], date: try CalendarDate(isoString: row["date"]),
                    amount: Money(paise: row["amount_paise"]), paidBy: Participant(stored: row["paid_by"]),
                    paidWith: ExpensePayment(rawValue: row["paid_with"]) ?? .bank, shares: mine,
                    paidInHome: (row["paid_in_home_paise"] as Int?).map { Money(paise: $0) },
                    tag: row["tag"], category: row["category"], subCategory: row["sub_category"], note: row["note"],
                    hasReceipt: withReceipt.contains(id), refund: refund,
                    paymentMethod: (row["payment_name"] as String?).flatMap { name in
                        (row["payment_source"] as String?).flatMap(PaymentMethod.Source.init).map { PaymentMethod(name: name, source: $0) }
                    },
                    shop: row["shop"] ?? "", spentFor: row["spent_for"] ?? ""
                )
            }
        }
    }

    func tripID(ofExpense id: Int64) throws -> Int64 {
        try database.writer.read { db in
            guard let value = try Int64.fetchOne(db, sql: "SELECT trip_id FROM trip_expense WHERE id = ?", arguments: [id]) else {
                throw TripError.notFound(id)
            }
            return value
        }
    }

    func saveExpense(
        id: Int64?, tripID: Int64, description: String, date: CalendarDate, amount: Money, paidBy: Participant,
        paidWith: ExpensePayment, shares: [Participant: Money], paidInHome: Money?, tag: String, category: String,
        subCategory: String, note: String, paymentMethod: PaymentMethod?, shop: String, spentFor: String
    ) throws -> TripExpense {
        let savedID = try database.writer.write { db -> Int64 in
            let subCategory = try CategoryRepository.canonicalSub(db, category: category, subCategory) ?? ""
            let shop = try EntityRepository.canonical(db, shop) ?? ""
            let savedID: Int64
            if let id {
                try db.execute(sql: """
                    UPDATE trip_expense SET description = ?, date = ?, amount_paise = ?, paid_by = ?, paid_in_home_paise = ?,
                        paid_with = ?, tag = ?, category = ?, sub_category = ?, note = ?, payment_name = ?, payment_source = ?,
                        shop = ?, spent_for = ? WHERE id = ?
                    """, arguments: [
                        description, date.isoString, amount.paise, paidBy.storedID, paidInHome?.paise, paidWith.rawValue, tag,
                        category, subCategory, note, paymentMethod?.name, paymentMethod?.source.rawValue, shop, spentFor, id,
                    ])
                try db.execute(sql: "DELETE FROM trip_share WHERE trip_expense_id = ?", arguments: [id])
                savedID = id
            } else {
                try db.execute(sql: """
                    INSERT INTO trip_expense (
                        trip_id, description, date, amount_paise, paid_by, paid_in_home_paise, paid_with, tag, category, sub_category, note,
                        payment_name, payment_source, shop, spent_for
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """, arguments: [
                        tripID, description, date.isoString, amount.paise, paidBy.storedID, paidInHome?.paise, paidWith.rawValue, tag,
                        category, subCategory, note, paymentMethod?.name, paymentMethod?.source.rawValue, shop, spentFor,
                    ])
                savedID = db.lastInsertedRowID
            }
            for (participant, share) in shares {
                try db.execute(sql: """
                    INSERT INTO trip_share (trip_expense_id, participant_id, amount_paise) VALUES (?, ?, ?)
                    """, arguments: [savedID, participant.storedID, share.paise])
            }
            return savedID
        }
        return try expenses(of: tripID).first { $0.id == savedID }!
    }

    func deleteExpense(_ id: Int64) throws {
        try database.writer.write { db in try db.execute(sql: "DELETE FROM trip_expense WHERE id = ?", arguments: [id]) }
    }

    func setExpenseRefund(_ id: Int64, _ refund: RefundState) throws {
        let (state, receivedPaise): (String, Int) = switch refund {
        case .notRefundable: ("none", 0)
        case .pending: ("pending", 0)
        case .settled(let received): ("settled", received.paise)
        }
        try database.writer.write { db in
            try db.execute(
                sql: "UPDATE trip_expense SET refund_state = ?, received_paise = ? WHERE id = ?",
                arguments: [state, receivedPaise, id]
            )
            guard db.changesCount > 0 else { throw TripError.notFound(id) }
        }
    }

    func receipt(of expenseID: Int64) throws -> Data? {
        try database.writer.read { db in
            try Data.fetchOne(db, sql: "SELECT image FROM trip_receipt WHERE expense_id = ?", arguments: [expenseID])
        }
    }

    func setReceipt(_ image: Data?, of expenseID: Int64) throws {
        try database.writer.write { db in
            guard let image else {
                try db.execute(sql: "DELETE FROM trip_receipt WHERE expense_id = ?", arguments: [expenseID])
                return
            }
            try db.execute(
                sql: "INSERT OR REPLACE INTO trip_receipt (expense_id, image) VALUES (?, ?)", arguments: [expenseID, image]
            )
        }
    }

    // MARK: settlements and cash

    func settlements(of tripID: Int64) throws -> [TripSettlement] {
        try database.writer.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM trip_settlement WHERE trip_id = ? ORDER BY id", arguments: [tripID]).map {
                TripSettlement(
                    id: $0["id"], tripID: tripID, personID: $0["person_id"], date: try CalendarDate(isoString: $0["date"]),
                    direction: SettlementDirection(rawValue: $0["direction"]) ?? .theyPaidMe,
                    method: SettlementMethod(rawValue: $0["method"]) ?? .bank, received: Money(paise: $0["amount_paise"]),
                    cleared: Money(paise: $0["cleared_paise"]), writtenOff: Money(paise: $0["written_off_paise"])
                )
            }
        }
    }

    func tripID(ofSettlement id: Int64) throws -> Int64 {
        try database.writer.read { db in
            guard let value = try Int64.fetchOne(db, sql: "SELECT trip_id FROM trip_settlement WHERE id = ?", arguments: [id]) else {
                throw TripError.notFound(id)
            }
            return value
        }
    }

    func addSettlement(
        tripID: Int64, personID: Int64, date: CalendarDate, direction: SettlementDirection, method: SettlementMethod,
        received: Money, cleared: Money, writtenOff: Money
    ) throws -> TripSettlement {
        try database.writer.write { db in
            try db.execute(sql: """
                INSERT INTO trip_settlement
                    (trip_id, person_id, date, amount_paise, direction, method, cleared_paise, written_off_paise)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """, arguments: [
                    tripID, personID, date.isoString, received.paise, direction.rawValue, method.rawValue, cleared.paise, writtenOff.paise,
                ])
            return TripSettlement(
                id: db.lastInsertedRowID, tripID: tripID, personID: personID, date: date, direction: direction, method: method,
                received: received, cleared: cleared, writtenOff: writtenOff
            )
        }
    }

    func deleteSettlement(_ id: Int64) throws {
        try database.writer.write { db in
            try db.execute(sql: "DELETE FROM trip_settlement WHERE id = ?", arguments: [id])
            guard db.changesCount > 0 else { throw TripError.notFound(id) }
        }
    }

    func cashAdjustments(of tripID: Int64) throws -> [CashAdjustment] {
        try database.writer.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM trip_cash_adjustment WHERE trip_id = ? ORDER BY id", arguments: [tripID]).map {
                CashAdjustment(
                    id: $0["id"], date: try CalendarDate(isoString: $0["date"]), amount: Money(paise: $0["amount_paise"]),
                    note: $0["note"]
                )
            }
        }
    }

    func addCashAdjustment(tripID: Int64, date: CalendarDate, amount: Money) throws {
        try database.writer.write { db in
            try db.execute(sql: """
                INSERT INTO trip_cash_adjustment (trip_id, date, amount_paise, note) VALUES (?, ?, ?, 'Adjustment')
                """, arguments: [tripID, date.isoString, amount.paise])
        }
    }

    func withdrawals(of tripID: Int64) throws -> [TripCashWithdrawal] {
        try database.writer.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM trip_cash_withdrawal WHERE trip_id = ? ORDER BY id", arguments: [tripID]).map {
                TripCashWithdrawal(
                    id: $0["id"], date: try CalendarDate(isoString: $0["date"]), currency: $0["currency"],
                    rupees: Money(paise: $0["rupees_paise"]), received: Money(paise: $0["received_paise"])
                )
            }
        }
    }

    func addWithdrawal(tripID: Int64, date: CalendarDate, currency: String, rupees: Money, received: Money) throws {
        try database.writer.write { db in
            try db.execute(sql: """
                INSERT INTO trip_cash_withdrawal (trip_id, date, currency, rupees_paise, received_paise) VALUES (?, ?, ?, ?, ?)
                """, arguments: [tripID, date.isoString, currency, rupees.paise, received.paise])
        }
    }

    func tripID(ofWithdrawal id: Int64) throws -> Int64 {
        try database.writer.read { db in
            guard let value = try Int64.fetchOne(db, sql: "SELECT trip_id FROM trip_cash_withdrawal WHERE id = ?", arguments: [id]) else {
                throw TripError.notFound(id)
            }
            return value
        }
    }

    func deleteWithdrawal(_ id: Int64) throws {
        try database.writer.write { db in
            try db.execute(sql: "DELETE FROM trip_cash_withdrawal WHERE id = ?", arguments: [id])
            guard db.changesCount > 0 else { throw TripError.notFound(id) }
        }
    }

    func exchanges(of tripID: Int64) throws -> [TripCashExchange] {
        try database.writer.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM trip_cash_exchange WHERE trip_id = ? ORDER BY id", arguments: [tripID]).map {
                TripCashExchange(
                    id: $0["id"], date: try CalendarDate(isoString: $0["date"]), fromCurrency: $0["from_currency"],
                    gave: Money(paise: $0["from_paise"]), toCurrency: $0["to_currency"], got: Money(paise: $0["to_paise"])
                )
            }
        }
    }

    func addExchange(tripID: Int64, date: CalendarDate, from: String, gave: Money, to: String, got: Money) throws {
        try database.writer.write { db in
            try db.execute(sql: """
                INSERT INTO trip_cash_exchange (trip_id, date, from_currency, from_paise, to_currency, to_paise) VALUES (?, ?, ?, ?, ?, ?)
                """, arguments: [tripID, date.isoString, from, gave.paise, to, got.paise])
        }
    }

    func tripID(ofExchange id: Int64) throws -> Int64 {
        try database.writer.read { db in
            guard let value = try Int64.fetchOne(db, sql: "SELECT trip_id FROM trip_cash_exchange WHERE id = ?", arguments: [id]) else {
                throw TripError.notFound(id)
            }
            return value
        }
    }

    func deleteExchange(_ id: Int64) throws {
        try database.writer.write { db in
            try db.execute(sql: "DELETE FROM trip_cash_exchange WHERE id = ?", arguments: [id])
            guard db.changesCount > 0 else { throw TripError.notFound(id) }
        }
    }

    /// Rupee notes that moved through trips, as movements of the main Cash in Hand.
    func homeCashMovements() throws -> [CashAdjustment] {
        try database.writer.read { db in
            var movements: [CashAdjustment] = []
            let settlements = try Row.fetchAll(db, sql: """
                SELECT s.id, s.date, s.amount_paise, s.direction, t.name AS trip, p.name AS person
                FROM trip_settlement s JOIN trip t ON t.id = s.trip_id
                LEFT JOIN trip_person p ON p.id = s.person_id
                WHERE s.method = 'cash_home' OR (s.method = 'cash_trip' AND t.currency IS NULL)
                """)
            for row in settlements {
                let received = (row["direction"] as String) == SettlementDirection.theyPaidMe.rawValue
                let who = (row["person"] as String?) ?? "Someone"
                movements.append(CashAdjustment(
                    id: row["id"], date: try CalendarDate(isoString: row["date"]),
                    amount: Money(paise: received ? row["amount_paise"] : -(row["amount_paise"] as Int)),
                    note: received ? "\(row["trip"] as String): \(who) paid me in cash" : "\(row["trip"] as String): paid \(who) in cash"
                ))
            }
            let expenses = try Row.fetchAll(db, sql: """
                SELECT e.id, e.date, e.amount_paise, e.description, t.name AS trip, e.refund_state, e.received_paise
                FROM trip_expense e JOIN trip t ON t.id = e.trip_id
                WHERE t.currency IS NULL AND e.paid_by = 0 AND e.paid_with = 'cash'
                """)
            for row in expenses {
                movements.append(CashAdjustment(
                    id: row["id"], date: try CalendarDate(isoString: row["date"]),
                    amount: Money(paise: -(row["amount_paise"] as Int)), note: "\(row["trip"] as String): \(row["description"] as String)"
                ))
                let received: Int = row["received_paise"] ?? 0
                if (row["refund_state"] as String?) == "settled", received > 0 {
                    movements.append(CashAdjustment(
                        id: row["id"], date: try CalendarDate(isoString: row["date"]), amount: Money(paise: received),
                        note: "\(row["trip"] as String): refund received for \(row["description"] as String)"
                    ))
                }
            }
            return movements
        }
    }
}
