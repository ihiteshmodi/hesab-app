import Foundation

extension TripBook {
    /// The bank and card money of a bank-side trip as the payments it was really made of: every expense I paid on its own
    /// date and card, every bank settlement on its own date. They add up to `ledgerAmount`, the one line the trip has in the
    /// main ledger, so card bills and reports can look inside the trip without counting it twice.
    func bankPayments(lineID: Int64) -> [Expense] {
        let category = trip.category
        let subCategory = trip.subCategory.nilIfEmpty
        var payments = expenses.filter { $0.paidBy == .me && $0.paidWith == .bank }.map { expense in
            Expense(
                id: lineID, date: expense.date, description: "\(trip.name) · \(expense.description)", amount: home(of: expense),
                category: category, subCategory: subCategory, entity: expense.shop.nilIfEmpty, spentFor: expense.spentFor.nilIfEmpty,
                tags: [], paymentMethod: expense.paymentMethod ?? trip.paymentMethod, notes: expense.note, refund: .notRefundable,
                keptAsCash: false, foreign: nil
            )
        }
        for settlement in settlements where settlement.method == .bank {
            let name = name(of: .person(settlement.personID))
            let paidThem = settlement.direction == .iPaidThem
            payments.append(Expense(
                id: lineID, date: settlement.date, description: "\(trip.name) · " + (paidThem ? "I paid \(name)" : "\(name) paid me"),
                amount: paidThem ? settlement.received : .zero - settlement.received, category: category, subCategory: subCategory,
                entity: nil, spentFor: nil, tags: [], paymentMethod: trip.paymentMethod, notes: "", refund: .notRefundable,
                keptAsCash: false, foreign: nil
            ))
        }
        return payments
    }
}

/// Every expense as the payment methods, cards and people behind it see it: a bank-side trip's single main-ledger line is
/// replaced by the trip's own payments. Activity and category reports keep reading the one line.
struct PaymentExpenses: Sendable {
    let store: TripStore

    func all() throws -> [Expense] {
        var kept = try store.expenses.all()
        var inside: [Expense] = []
        for trip in try store.trips.trips() where trip.paymentMethod.source == .bank {
            guard let line = try store.trips.linkedExpenseID(trip.id) else { continue }
            kept.removeAll { $0.id == line }
            inside += try store.book(trip.id).bankPayments(lineID: line)
        }
        return kept + inside
    }
}
