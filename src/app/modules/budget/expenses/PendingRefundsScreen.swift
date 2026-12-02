import HisaabCore
import SwiftUI

private enum OpenedPendingRefund: Identifiable {
    case expense(Int64)
    case tripExpense(tripID: Int64, expenseID: Int64)

    var id: String {
        switch self {
        case .expense(let id): "expense-\(id)"
        case .tripExpense(let tripID, let expenseID): "trip-\(tripID)-\(expenseID)"
        }
    }
}

struct PendingRefundsScreen: View {
    let model: BudgetViewModel
    @State private var opened: OpenedPendingRefund?

    var body: some View {
        CardScreen {
            if let pending = model.pendingRefunds {
                if pending.items.isEmpty {
                    CardPanel {
                        Text("Nothing pending. Refunds you are waiting for appear here.")
                            .foregroundStyle(Theme.secondary)
                    }
                } else {
                    CardGroup {
                        CardRow(title: "Still to come back") {
                            Text(IndianMoneyFormat.string(pending.stillToCome)).monospacedDigit()
                        }
                    }
                    CardGroup {
                        ForEach(Array(pending.items.enumerated()), id: \.offset) { _, item in
                            Button { open(item.target) } label: {
                                CardRow(title: item.title, subtitle: item.date.shortTitle) {
                                    Text(IndianMoneyFormat.string(item.amountHome)).monospacedDigit()
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .cardNavigation("Pending Refunds")
        .sheet(item: $opened) { target in
            switch target {
            case .expense(let id):
                ExpenseDetailSheet(model: model, expenseID: id)
            case .tripExpense(let tripID, let expenseID):
                TripExpenseDetailSheet(model: model, tripID: tripID, expenseID: expenseID)
            }
        }
    }

    private func open(_ target: PendingRefundItem.Target) {
        switch target {
        case .expense(let id): opened = .expense(id)
        case .tripExpense(let tripID, let expenseID): opened = .tripExpense(tripID: tripID, expenseID: expenseID)
        }
    }
}
