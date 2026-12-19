import Charts
import HisaabCore
import SwiftUI
import UIKit

struct TripExpenseDetailScreen: View {
    let model: BudgetViewModel
    let tripID: Int64
    let expenseID: Int64
    let onEdit: (TripExpense) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var errorMessage: String?

    var body: some View {
        if let summary = model.tripSummary(tripID), let expense = summary.expenses.first(where: { $0.id == expenseID }) {
            let trip = summary.trip
            CardScreen {
                CardPanel {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            CardCaption(expense.paidBy == .me ? "Paid by me" : "Paid by \(name(expense.paidBy, summary))")
                            Spacer()
                            if case .pending = expense.refund { StatusPill(text: "Pending", tone: .orange) }
                        }
                        Text(model.tripText(expense.amount, trip)).font(.title.bold()).monospacedDigit()
                        if case .settled = expense.refund {
                            Text("Costs now \(model.tripText(expense.netAmount(in: trip), trip))")
                                .foregroundStyle(Theme.secondary)
                        }
                        if let charge = expense.paidInHome {
                            Text("card charged \(IndianMoneyFormat.string(charge))").foregroundStyle(Theme.secondary)
                        } else if trip.currency != nil {
                            Text(expense.paidWith == .cash ? "paid in cash" : "≈ \(IndianMoneyFormat.string(expense.grossHome(in: trip)))")
                                .foregroundStyle(Theme.secondary)
                        }
                    }
                    Chart(shares(expense, trip: trip), id: \.who) { item in
                        BarMark(x: .value("Share", max(item.paise, 0))).foregroundStyle(by: .value("Person", item.name))
                    }
                    .chartXAxis(.hidden)
                    .frame(height: 36)
                }
                CardGroup(header: "Who owes what") {
                    ForEach(shares(expense, trip: trip), id: \.who) { item in
                        CardRow(title: item.name) {
                            VStack(alignment: .trailing) {
                                Text(model.tripText(Money(paise: item.paise), trip)).monospacedDigit()
                                if trip.currency != nil {
                                    Text("≈ \(IndianMoneyFormat.string(TripValue.home(Money(paise: item.paise), trip, charge: expense)))")
                                        .font(.footnote).foregroundStyle(Theme.secondary)
                                }
                            }
                        }
                    }
                }
                if expense.categoryText != nil || !expense.tag.isEmpty || !expense.note.isEmpty || expense.paymentMethod != nil
                    || !expense.shop.isEmpty || !expense.spentFor.isEmpty {
                    CardGroup(header: "Details") {
                        if let method = expense.paymentMethod {
                            CardRow(title: "Paid with") { Text(method.name).foregroundStyle(Theme.secondary) }
                        }
                        if !expense.shop.isEmpty {
                            CardRow(title: "Shop") { Text(expense.shop).foregroundStyle(Theme.secondary) }
                        }
                        if !expense.spentFor.isEmpty {
                            CardRow(title: "Spent for") { Text(expense.spentFor).foregroundStyle(Theme.secondary) }
                        }
                        if let category = expense.categoryText {
                            CardRow(title: "Category") { Text(category).foregroundStyle(Theme.secondary) }
                        }
                        if !expense.tag.isEmpty {
                            CardRow(title: "Tag") { Text(expense.tag).foregroundStyle(Theme.secondary) }
                        }
                        if !expense.note.isEmpty { Text(expense.note).rowPadding() }
                    }
                }
                TripExpenseRefundSection(model: model, trip: trip, expense: expense, errorMessage: $errorMessage)
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(Theme.red).padding(.horizontal, 18)
                        .accessibilityIdentifier("tripDetailError")
                }
                if expense.hasReceipt, let data = model.tripReceipt(expense.id), let image = UIImage(data: data) {
                    CardGroup(header: "Receipt") {
                        Image(uiImage: image).resizable().scaledToFit().accessibilityIdentifier("receiptImage")
                    }
                }
            }
            .cardNavigation(expense.description)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Edit") { onEdit(expense); dismiss() }.accessibilityIdentifier("editTripExpenseButton")
                }
            }
        } else {
            Color.clear.frame(height: 1).onAppear { dismiss() }
        }
    }

    private struct ShareItem { let who: Participant; let name: String; let paise: Int }

    private func shares(_ expense: TripExpense, trip: Trip) -> [ShareItem] {
        guard let summary = model.tripSummary(tripID) else { return [] }
        return expense.netShares(in: trip).map { ShareItem(who: $0.key, name: name($0.key, summary), paise: $0.value.paise) }
            .sorted { $0.who.hashValue < $1.who.hashValue }
            .sorted { ($0.name == "Me" ? 0 : 1, $0.name) < ($1.name == "Me" ? 0 : 1, $1.name) }
    }

    private func name(_ who: Participant, _ summary: TripSummary) -> String {
        switch who {
        case .me: "Me"
        case .person(let id): summary.members.first { $0.id == id }?.name ?? "Someone"
        }
    }
}

/// Sheet wrapper so Pending Refunds and paid Plan parts can open any trip expense directly.
struct TripExpenseDetailSheet: View {
    let model: BudgetViewModel
    let tripID: Int64
    let expenseID: Int64
    @Environment(\.dismiss) private var dismiss
    @State private var editing: TripExpense?

    var body: some View {
        NavigationStack {
            TripExpenseDetailScreen(model: model, tripID: tripID, expenseID: expenseID) { editing = $0 }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }.accessibilityIdentifier("doneButton")
                    }
                }
        }
        .sheet(item: $editing) { expense in
            if let summary = model.tripSummary(tripID) {
                TripExpenseSheet(model: model, summary: summary, editing: expense) {}
            }
        }
    }
}

extension TripExpense: @retroactive Identifiable {}

/// Shared refund controls for a trip expense, used on the Trip Expense page and inside paid Plan items.
struct TripExpenseRefundSection: View {
    let model: BudgetViewModel
    let trip: Trip
    let expense: TripExpense
    @Binding var errorMessage: String?
    @State private var receivedText = ""
    @FocusState private var focused: Bool

    private var footerText: String? {
        guard trip.currency != nil, expense.refund != .notRefundable else { return nil }
        if inTripCurrency { return "Enter the cash that came back, in \(trip.currency ?? "")." }
        return "Enter what came back in \(model.preferences.homeCurrency), matching your card or bank statement."
    }

    private var inTripCurrency: Bool { expense.refundsInTripCurrency(in: trip) }

    private func refundText(_ money: Money) -> String {
        inTripCurrency ? model.tripText(money, trip) : IndianMoneyFormat.string(money)
    }

    var body: some View {
        CardGroup(header: "Refund", footer: footerText) {
            switch expense.refund {
            case .notRefundable:
                action("Mark as Refundable") { errorMessage = model.markTripExpenseRefundable(expense.id) }
                    .accessibilityIdentifier("markTripRefundableButton")
            case .pending:
                if trip.currency != nil {
                    CardRow(title: "Expected back", titleColor: Theme.secondary) {
                        Text(inTripCurrency ? model.tripText(expense.amount, trip) : IndianMoneyFormat.string(expense.grossHome(in: trip)))
                            .monospacedDigit()
                    }
                }
                receivedField
                action("Record Received") { record() }
                    .accessibilityIdentifier("recordTripReceivedButton")
                action("Unmark as Refundable") { errorMessage = model.unmarkTripExpenseRefundable(expense.id) }
                    .accessibilityIdentifier("unmarkTripRefundableButton")
            case .settled(let received):
                CardRow(title: "Received", titleColor: Theme.secondary) {
                    Text(refundText(received)).monospacedDigit()
                }
                receivedField
                action("Change Received Amount") { record() }
                action("Undo Settlement") { errorMessage = model.undoTripExpenseSettlement(expense.id) }
                    .accessibilityIdentifier("undoTripSettlementButton")
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focused = false }.accessibilityIdentifier("keyboardDoneButton")
            }
        }
    }

    private var receivedField: some View {
        TextField(
            trip.currency == nil ? "Amount received" : "Amount received (\(inTripCurrency ? trip.currency ?? "" : model.preferences.homeCurrency))",
            text: $receivedText
        )
        .keyboardType(.decimalPad)
        .focused($focused)
        .rowPadding()
        .accessibilityIdentifier("tripReceivedField")
    }

    private func record() {
        errorMessage = model.recordTripExpenseReceived(expense.id, amountText: receivedText)
        if errorMessage == nil { receivedText = "" }
    }

    private func action(_ title: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) { Text(title).foregroundStyle(Theme.blue).rowPadding() }
            .buttonStyle(.plain)
    }
}

/// What a trip-currency amount is worth in rupees at the trip rate, or at the expense's own card charge.
enum TripValue {
    static func home(_ money: Money, _ trip: Trip, charge expense: TripExpense? = nil) -> Money {
        guard let rate = trip.rate else { return money }
        var exact: Decimal
        if let expense {
            let currentAmount = expense.netAmount(in: trip)
            let currentHome = expense.netHome(in: trip)
            if currentAmount > .zero {
                exact = Decimal(money.paise) * Decimal(currentHome.paise) / Decimal(currentAmount.paise)
            } else {
                exact = 0
            }
        } else {
            exact = Decimal(money.paise) * rate
        }
        var rounded = Decimal()
        NSDecimalRound(&rounded, &exact, 0, .plain)
        return Money(paise: NSDecimalNumber(decimal: rounded).intValue)
    }
}

extension TripSettlement: @retroactive Identifiable {}

struct PersonStatementScreen: View {
    let model: BudgetViewModel
    let tripID: Int64
    let personID: Int64
    let onSettle: (Int64) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var errorMessage: String?
    @State private var editingPayment: TripSettlement?

    var body: some View {
        if let summary = model.tripSummary(tripID), let page = model.tripStatement(tripID, personID) {
            let trip = summary.trip
            CardScreen {
                CardPanel {
                    HStack {
                        Text(page.owesMe >= .zero ? "Still owes me" : "I still owe").font(.headline)
                        Spacer()
                        VStack(alignment: .trailing) {
                            Text(model.tripText(page.owesMe < .zero ? .zero - page.owesMe : page.owesMe, trip)).font(.headline).monospacedDigit()
                                .foregroundStyle(page.owesMe > .zero ? Theme.green : page.owesMe < .zero ? Theme.red : Theme.secondary)
                                .accessibilityIdentifier("statementBalance")
                            if trip.currency != nil {
                                Text("≈ \(IndianMoneyFormat.string(page.owesMeHome < .zero ? .zero - page.owesMeHome : page.owesMeHome))")
                                    .font(.footnote).foregroundStyle(Theme.secondary)
                            }
                        }
                    }
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(Theme.red) }
                section("Entries they owe me for", page.lines.filter { $0.kind == .iPaid }, trip)
                section("What I owe them for", page.lines.filter { $0.kind == .theyPaid }, trip)
                section("Payments", page.lines.filter { $0.kind == .payment }, trip, deletable: true)
            }
            .cardNavigation(page.person.name)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Settle") { onSettle(personID); dismiss() }.accessibilityIdentifier("statementSettleButton")
                }
            }
            .sheet(item: $editingPayment) { payment in
                TripTransferSheet(model: model, summary: summary, personID: personID, editing: payment) {}
            }
        } else {
            Text("That person is no longer in this trip.").foregroundStyle(Theme.secondary)
        }
    }

    @ViewBuilder private func section(_ title: String, _ lines: [StatementLine], _ trip: Trip, deletable: Bool = false) -> some View {
        if !lines.isEmpty {
            CardGroup(header: title, footer: deletable ? "Tap a payment to change it. Touch and hold it to undo it." : nil) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    CardRow(title: line.title, subtitle: line.date.shortTitle) {
                        Text((line.amount > .zero ? "+ " : "− ") + model.tripText(line.amount < .zero ? .zero - line.amount : line.amount, trip))
                            .monospacedDigit()
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard deletable, let id = line.settlementID else { return }
                        editingPayment = model.tripSummary(tripID)?.settlements.first { $0.id == id }
                    }
                    .contextMenu {
                        if deletable, let id = line.settlementID {
                            Button("Undo", systemImage: "arrow.uturn.backward", role: .destructive) {
                                errorMessage = model.deleteTripSettlement(id)
                            }
                        }
                    }
                    .accessibilityIdentifier("statementLine")
                }
            }
        }
    }
}

struct TripCashScreen: View {
    let model: BudgetViewModel
    let tripID: Int64
    @State private var setting = false
    @State private var withdrawing = false
    @State private var exchanging = false
    @State private var errorMessage: String?

    private func text(_ money: Money, _ currency: String, _ trip: Trip) -> String {
        currency == trip.currency ? model.tripText(money, trip) : "\(currency) \(IndianMoneyFormat.plain(money))"
    }

    private func lineRow(_ line: TripCashLine, currency: String, trip: Trip) -> some View {
        CardRow(title: line.description, subtitle: line.date.shortTitle) {
            VStack(alignment: .trailing) {
                Text((line.amount >= .zero ? "+ " : "− ") + text(line.amount < .zero ? .zero - line.amount : line.amount, currency, trip))
                    .monospacedDigit()
                Text(text(line.runningBalance, currency, trip)).font(.footnote).foregroundStyle(Theme.secondary).monospacedDigit()
            }
        }
        .contextMenu {
            if let id = line.withdrawalID {
                Button("Delete Withdrawal", systemImage: "trash", role: .destructive) { errorMessage = model.deleteTripCashWithdrawal(id) }
            }
            if let id = line.exchangeID {
                Button("Delete Exchange", systemImage: "trash", role: .destructive) { errorMessage = model.deleteTripCashExchange(id) }
            }
        }
    }

    var body: some View {
        if let summary = model.tripSummary(tripID) {
            let trip = summary.trip
            CardScreen {
                CardPanel {
                    VStack(alignment: .center, spacing: 4) {
                        CardCaption("Cash in hand (\(trip.currency ?? ""))")
                        Text(model.tripText(summary.cash.balance, trip)).font(.largeTitle.bold()).monospacedDigit()
                            .accessibilityIdentifier("tripCashScreenBalance")
                        Text("≈ \(IndianMoneyFormat.string(TripValue.home(summary.cash.balance, trip))) at the trip rate").foregroundStyle(Theme.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    if let warning = summary.cash.warning { Text(warning).foregroundStyle(Theme.orange) }
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(Theme.red).padding(.horizontal, 18) }
                CardGroup(header: "Where it went") {
                    if summary.cash.lines.isEmpty {
                        Text("Nothing yet. Withdraw cash, set what you are holding, or take cash from a friend.").foregroundStyle(Theme.secondary).rowPadding()
                    }
                    ForEach(Array(summary.cash.lines.enumerated()), id: \.offset) { _, line in
                        lineRow(line, currency: trip.currency ?? "", trip: trip)
                    }
                }
                ForEach(Array(summary.pockets.dropFirst()), id: \.currency) { pocket in
                    CardGroup(header: "\(pocket.currency) cash", footer: "Exchange it into \(trip.currency ?? "the trip currency") to spend it.") {
                        CardRow(title: "Holding") {
                            Text(text(pocket.cash.balance, pocket.currency, trip)).monospacedDigit()
                        }
                        CardRow(title: "Cost in \(model.preferences.homeCurrency)") {
                            Text(IndianMoneyFormat.string(pocket.rupeeCost)).monospacedDigit()
                        }
                        ForEach(Array(pocket.cash.lines.enumerated()), id: \.offset) { _, line in
                            lineRow(line, currency: pocket.currency, trip: trip)
                        }
                    }
                }
                Button("Withdraw Cash") { withdrawing = true }.buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("tripWithdrawCashButton")
                Button("Exchange Cash") { exchanging = true }.buttonStyle(GreyButtonStyle(tint: Theme.blue))
                    .accessibilityIdentifier("tripExchangeCashButton")
            }
            .cardNavigation("Trip Cash")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Set Cash", systemImage: "pencil") { setting = true }.accessibilityIdentifier("setTripCashButton")
                }
            }
            .sheet(isPresented: $setting) { SetTripCashSheet(model: model, tripID: tripID) }
            .sheet(isPresented: $withdrawing) { TripWithdrawCashSheet(model: model, tripID: tripID, tripCurrency: trip.currency ?? "") }
            .sheet(isPresented: $exchanging) {
                TripExchangeCashSheet(
                    model: model, tripID: tripID, tripCurrency: trip.currency ?? "",
                    heldCurrency: summary.pockets.dropFirst().first?.currency ?? ""
                )
            }
        }
    }
}

/// Cash drawn for a trip: the rupees paid and the foreign cash received, both as seen on the receipt.
private struct TripWithdrawCashSheet: View {
    let model: BudgetViewModel
    let tripID: Int64
    let tripCurrency: String
    @Environment(\.dismiss) private var dismiss
    @State private var currency: String
    @State private var rupeesText = ""
    @State private var receivedText = ""
    @State private var date = Date()
    @State private var errorMessage: String?

    init(model: BudgetViewModel, tripID: Int64, tripCurrency: String) {
        self.model = model
        self.tripID = tripID
        self.tripCurrency = tripCurrency
        _currency = State(initialValue: tripCurrency)
    }

    var body: some View {
        NavigationStack {
            CardScreen {
                CardGroup(footer: "The rupees count in this trip's line in your main ledger, so Left to spend goes down.") {
                    TextField("Currency you received", text: $currency).textInputAutocapitalization(.characters).rowPadding()
                        .accessibilityIdentifier("tripWithdrawCurrencyField")
                    TextField("Rupees paid", text: $rupeesText).keyboardType(.decimalPad).rowPadding()
                        .accessibilityIdentifier("tripWithdrawRupeesField")
                    TextField("Cash received", text: $receivedText).keyboardType(.decimalPad).rowPadding()
                        .accessibilityIdentifier("tripWithdrawReceivedField")
                    FieldRow("Date") { DatePicker("Date", selection: $date, displayedComponents: .date).labelsHidden() }
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(Theme.red).padding(.horizontal, 18) }
            }
            .cardNavigation("Withdraw Cash")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        errorMessage = model.recordTripCashWithdrawal(
                            tripID, currency: currency, rupeesText: rupeesText, receivedText: receivedText, on: CalendarDate(date)
                        )
                        if errorMessage == nil { dismiss() }
                    }
                    .accessibilityIdentifier("saveTripWithdrawButton")
                }
            }
        }
    }
}

/// One currency changed into another by hand: what I gave and what I got.
private struct TripExchangeCashSheet: View {
    let model: BudgetViewModel
    let tripID: Int64
    @Environment(\.dismiss) private var dismiss
    @State private var from: String
    @State private var to: String
    @State private var gaveText = ""
    @State private var gotText = ""
    @State private var date = Date()
    @State private var errorMessage: String?

    init(model: BudgetViewModel, tripID: Int64, tripCurrency: String, heldCurrency: String) {
        self.model = model
        self.tripID = tripID
        _from = State(initialValue: heldCurrency)
        _to = State(initialValue: tripCurrency)
    }

    var body: some View {
        NavigationStack {
            CardScreen {
                CardGroup(footer: "Nothing changes in your bank. The rupees the cash cost move to the new currency.") {
                    TextField("Currency I gave", text: $from).textInputAutocapitalization(.characters).rowPadding()
                        .accessibilityIdentifier("tripExchangeFromField")
                    TextField("Amount I gave", text: $gaveText).keyboardType(.decimalPad).rowPadding()
                        .accessibilityIdentifier("tripExchangeGaveField")
                    TextField("Currency I got", text: $to).textInputAutocapitalization(.characters).rowPadding()
                        .accessibilityIdentifier("tripExchangeToField")
                    TextField("Amount I got", text: $gotText).keyboardType(.decimalPad).rowPadding()
                        .accessibilityIdentifier("tripExchangeGotField")
                    FieldRow("Date") { DatePicker("Date", selection: $date, displayedComponents: .date).labelsHidden() }
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(Theme.red).padding(.horizontal, 18) }
            }
            .cardNavigation("Exchange Cash")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        errorMessage = model.recordTripCashExchange(
                            tripID, from: from, gaveText: gaveText, to: to, gotText: gotText, on: CalendarDate(date)
                        )
                        if errorMessage == nil { dismiss() }
                    }
                    .accessibilityIdentifier("saveTripExchangeButton")
                }
            }
        }
    }
}

private struct SetTripCashSheet: View {
    let model: BudgetViewModel
    let tripID: Int64
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            CardScreen {
                CardGroup {
                    TextField("Cash you are holding", text: $text).keyboardType(.decimalPad).accessibilityIdentifier("setTripCashField")
                        .rowPadding()
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(Theme.red) }
            }
            .cardNavigation("Set Trip Cash")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        errorMessage = model.setTripCash(tripID, text: text)
                        if errorMessage == nil { dismiss() }
                    }
                    .accessibilityIdentifier("saveTripCashButton")
                }
            }
        }
    }
}

struct TripInsightsScreen: View {
    let model: BudgetViewModel
    let tripID: Int64

    private struct Owed: Identifiable { let id: Int64; let name: String; let paise: Int }

    var body: some View {
        if let summary = model.tripSummary(tripID) {
            let trip = summary.trip
            CardScreen {
                CardGroup(header: "Who owes me") {
                    let owed = summary.balances.filter { $0.owesMe > .zero }.map { Owed(id: $0.person.id, name: $0.person.name, paise: $0.owesMe.paise) }
                    if owed.isEmpty { Text("Nobody owes you anything.").foregroundStyle(Theme.secondary).rowPadding() }
                    Chart(owed) { item in
                        BarMark(x: .value("Owes", item.paise), y: .value("Person", item.name)).foregroundStyle(Theme.green)
                    }
                    .chartXAxis(.hidden)
                    .frame(height: CGFloat(max(owed.count, 1)) * 36)
                    .padding(18)
                    ForEach(owed) { item in
                        CardRow(title: item.name) { Text(model.tripText(Money(paise: item.paise), trip)).monospacedDigit() }
                    }
                }
                CardGroup(header: "Spend by category") {
                    if summary.spendByCategory.isEmpty { Text("No expenses yet.").foregroundStyle(Theme.secondary).rowPadding() }
                    Chart(summary.spendByCategory, id: \.category) { item in
                        SectorMark(angle: .value("Spend", item.amount.paise), innerRadius: .ratio(0.55))
                            .foregroundStyle(by: .value("Category", item.category.isEmpty ? "No category" : item.category))
                    }
                    .frame(height: 180)
                    .padding(18)
                    ForEach(summary.spendByCategory, id: \.category) { item in
                        CardRow(title: item.category.isEmpty ? "No category" : item.category) {
                            Text(model.tripText(item.amount, trip)).monospacedDigit()
                        }
                    }
                }
                // Tags are optional now that line items have categories, so a donut of "Untagged" would say nothing.
                if summary.spendByTag.contains(where: { !$0.tag.isEmpty }) {
                    CardGroup(header: "Spend by tag") {
                        Chart(summary.spendByTag, id: \.tag) { item in
                            SectorMark(angle: .value("Spend", item.amount.paise), innerRadius: .ratio(0.55))
                                .foregroundStyle(by: .value("Tag", item.tag.isEmpty ? "Untagged" : item.tag))
                        }
                        .frame(height: 180)
                        .padding(18)
                        ForEach(summary.spendByTag, id: \.tag) { item in
                            CardRow(title: item.tag.isEmpty ? "Untagged" : item.tag) {
                                Text(model.tripText(item.amount, trip)).monospacedDigit()
                            }
                        }
                    }
                }
                CardGroup(header: "Paid vs share") {
                    ForEach(summary.totals, id: \.participant) { total in
                        CardRow(
                            title: name(total.participant, summary),
                            subtitle: "paid \(model.tripText(total.paid, trip)) · share \(model.tripText(total.share, trip))"
                        )
                    }
                }
            }
            .cardNavigation("Insights")
        }
    }

    private func name(_ who: Participant, _ summary: TripSummary) -> String {
        switch who {
        case .me: "Me"
        case .person(let id): summary.members.first { $0.id == id }?.name ?? "Someone"
        }
    }
}

struct TripPeopleScreen: View {
    let model: BudgetViewModel
    let tripID: Int64
    @State private var newName = ""
    @FocusState private var nameFocused: Bool
    @State private var editingGroup: GroupDraft?
    @State private var errorMessage: String?

    var body: some View {
        if let summary = model.tripSummary(tripID) {
            CardScreen {
                if let errorMessage { Text(errorMessage).foregroundStyle(Theme.red).accessibilityIdentifier("peopleError") }
                CardGroup(header: "In this trip", footer: summary.members.isEmpty ? nil : "Touch and hold a person to remove them.") {
                    ForEach(summary.members, id: \.id) { person in
                        Text(person.name)
                            .rowPadding()
                            .contextMenu {
                                Button("Remove", systemImage: "person.badge.minus", role: .destructive) {
                                    errorMessage = model.deletePerson(tripID, person.id)
                                }
                            }
                            .accessibilityIdentifier("personRow")
                    }
                    // Typed in place, not in an alert, so several people can be added one after another.
                    HStack {
                        TextField("Add a person", text: $newName)
                            .focused($nameFocused)
                            .submitLabel(.next)
                            .onSubmit(add)
                            .accessibilityIdentifier("newPersonField")
                        Button("Add", action: add)
                            .buttonStyle(AddPillStyle())
                            .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                            .accessibilityIdentifier("confirmAddPersonButton")
                    }
                    .rowPadding()
                }
                CardGroup(
                    header: "Groups",
                    footer: "A group picks these people in one tap when you split an expense. The amounts are set on each expense."
                        + (summary.groups.isEmpty ? "" : " Touch and hold a group to delete it.")
                ) {
                    ForEach(summary.groups, id: \.id) { group in
                        Button { editingGroup = GroupDraft(group) } label: {
                            CardRow(title: group.name, subtitle: names(group.members, summary))
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Delete", systemImage: "trash", role: .destructive) { errorMessage = model.deleteTripGroup(group.id) }
                        }
                        .accessibilityIdentifier("groupRow")
                    }
                    Button { editingGroup = GroupDraft(nil) } label: { Text("New Group").rowPadding() }.accessibilityIdentifier("newGroupButton")
                }
            }
            .cardNavigation("People")
            .sheet(item: $editingGroup) { GroupSheet(model: model, summary: summary, draft: $0) }
        }
    }

    private func add() {
        guard !newName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        errorMessage = model.addPerson(tripID, newName)
        if errorMessage == nil { newName = "" }
        nameFocused = true
    }

    private func names(_ members: Set<Participant>, _ summary: TripSummary) -> String {
        let order = [Participant.me] + summary.members.map { Participant.person($0.id) }
        return order.filter { members.contains($0) }.map { who in
            switch who {
            case .me: "Me"
            case .person(let id): summary.members.first { $0.id == id }?.name ?? "Someone"
            }
        }.joined(separator: ", ")
    }
}

struct GroupDraft: Identifiable {
    let id: Int64
    let name: String
    let members: Set<Participant>

    init(_ group: TripGroup?) {
        id = group?.id ?? 0
        name = group?.name ?? ""
        members = group?.members ?? []
    }
}

private struct GroupSheet: View {
    let model: BudgetViewModel
    let summary: TripSummary
    let draft: GroupDraft
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var members: Set<Participant> = []
    @State private var errorMessage: String?

    private var participants: [Participant] { [.me] + summary.members.map { Participant.person($0.id) } }

    var body: some View {
        NavigationStack {
            CardScreen {
                CardGroup {
                    TextField("Group name", text: $name).accessibilityIdentifier("groupNameField").rowPadding()
                }
                CardGroup(header: "Who is in it") {
                    ForEach(participants, id: \.self) { who in
                        let title: String = {
                            switch who {
                            case .me: "Me"
                            case .person(let id): summary.members.first { $0.id == id }?.name ?? "Someone"
                            }
                        }()
                        Button {
                            if members.contains(who) { members.remove(who) } else { members.insert(who) }
                        } label: {
                            CardRow(title: title) {
                                if members.contains(who) { Image(systemName: "checkmark").foregroundStyle(Theme.blue) }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("groupMember-\(title)")
                    }
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(Theme.red).accessibilityIdentifier("groupError") }
            }
            .cardNavigation(draft.id == 0 ? "New Group" : "Edit Group")
            .onAppear {
                name = draft.name
                members = draft.members
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        errorMessage = model.saveTripGroup(summary.trip.id, id: draft.id == 0 ? nil : draft.id, name: name, members: members)
                        if errorMessage == nil { dismiss() }
                    }
                    .accessibilityIdentifier("saveGroupButton")
                }
            }
        }
    }
}
