import Foundation

/// Cash on a foreign trip, one pocket per currency, each remembering what its cash cost in the home currency.
/// Withdrawals add cash and its cost, exchanges carry the cost to the new pocket, and spending takes out an average share of it.
extension TripBook {
    private struct PocketState {
        var units = Money.zero
        var cost = Money.zero
        var lines: [TripCashLine] = []
    }

    private enum Entry {
        case adjustment(CashAdjustment)
        case withdrawal(TripCashWithdrawal)
        case exchange(TripCashExchange)
        case friend(TripSettlement)
        case expense(TripExpense)
    }

    private struct Dated {
        let date: CalendarDate
        let rank: Int
        let id: Int
        let entry: Entry
    }

    /// Pockets in the trip currency first, then the others by currency code, and what each cash expense cost.
    var cashLedger: (pockets: [TripCashPocket], expenseCost: [Int64: Money]) {
        guard let tripCurrency = trip.currency else { return ([], [:]) }
        var states: [String: PocketState] = [tripCurrency: PocketState()]
        var costs: [Int64: Money] = [:]

        var entries: [Dated] = cashAdjustments.map { Dated(date: $0.date, rank: 0, id: Int($0.id), entry: .adjustment($0)) }
        entries += withdrawals.map { Dated(date: $0.date, rank: 0, id: Int($0.id), entry: .withdrawal($0)) }
        entries += exchanges.map { Dated(date: $0.date, rank: 1, id: Int($0.id), entry: .exchange($0)) }
        entries += settlements.filter { $0.method == .cashTrip }.map { Dated(date: $0.date, rank: 1, id: Int($0.id), entry: .friend($0)) }
        entries += expenses.filter { $0.paidBy == .me && $0.paidWith == .cash }.map {
            Dated(date: $0.date, rank: 2, id: Int($0.id), entry: .expense($0))
        }
        entries.sort { ($0.date, $0.rank, $0.id) < ($1.date, $1.rank, $1.id) }

        func add(_ currency: String, units: Money, cost: Money, date: CalendarDate, text: String, kind: TripCashLine.Kind,
                 withdrawalID: Int64? = nil, exchangeID: Int64? = nil) {
            var state = states[currency, default: PocketState()]
            state.units = state.units + units
            state.cost = state.cost + cost
            state.lines.append(TripCashLine(
                kind: kind, date: date, description: text, amount: units, runningBalance: state.units,
                withdrawalID: withdrawalID, exchangeID: exchangeID
            ))
            states[currency] = state
        }

        /// Takes `units` out of a pocket and returns the home-currency cost of them: an average share of what the pocket holds,
        /// with cash that has no recorded cost valued at the trip rate (only the trip currency has a rate).
        func take(_ currency: String, _ units: Money) -> Money {
            var state = states[currency, default: PocketState()]
            let held = state.units
            var value = Money.zero
            if held > .zero {
                let covered = min(units, held)
                value = TripBook.rounded(Decimal(state.cost.paise) * Decimal(covered.paise) / Decimal(held.paise))
                if units > held, currency == tripCurrency { value = value + homeValue(units - held) }
            } else if currency == tripCurrency {
                value = homeValue(units)
            }
            state.cost = max(.zero, state.cost - value)
            states[currency] = state
            return value
        }

        for item in entries {
            switch item.entry {
            case .adjustment(let adjustment):
                if adjustment.amount >= .zero {
                    add(tripCurrency, units: adjustment.amount, cost: homeValue(adjustment.amount), date: adjustment.date, text: adjustment.note, kind: .adjustment)
                } else {
                    _ = take(tripCurrency, .zero - adjustment.amount)
                    add(tripCurrency, units: adjustment.amount, cost: .zero, date: adjustment.date, text: adjustment.note, kind: .adjustment)
                }
            case .withdrawal(let withdrawal):
                add(
                    withdrawal.currency, units: withdrawal.received, cost: withdrawal.rupees, date: withdrawal.date,
                    text: "Cash withdrawn for \(IndianMoneyFormat.string(withdrawal.rupees))", kind: .withdrawn, withdrawalID: withdrawal.id
                )
            case .exchange(let exchange):
                let moved = take(exchange.fromCurrency, exchange.gave)
                add(
                    exchange.fromCurrency, units: .zero - exchange.gave, cost: .zero, date: exchange.date,
                    text: "Exchanged for \(exchange.toCurrency) \(IndianMoneyFormat.plain(exchange.got))", kind: .exchangedOut, exchangeID: exchange.id
                )
                add(
                    exchange.toCurrency, units: exchange.got, cost: moved, date: exchange.date,
                    text: "Exchanged from \(exchange.fromCurrency) \(IndianMoneyFormat.plain(exchange.gave))", kind: .exchangedIn, exchangeID: exchange.id
                )
            case .friend(let settlement):
                let who = name(of: .person(settlement.personID))
                if settlement.direction == .theyPaidMe {
                    add(tripCurrency, units: settlement.received, cost: homeValue(settlement.received), date: settlement.date, text: "\(who) paid me", kind: .receivedFromFriend)
                } else {
                    _ = take(tripCurrency, settlement.received)
                    add(tripCurrency, units: .zero - settlement.received, cost: .zero, date: settlement.date, text: "Paid \(who)", kind: .paidToFriend)
                }
            case .expense(let expense):
                let value = take(tripCurrency, expense.amount)
                costs[expense.id] = value
                add(tripCurrency, units: .zero - expense.amount, cost: .zero, date: expense.date, text: expense.description, kind: .expense)
                let refunded = expense.amount - expense.netAmount(in: trip)
                if refunded > .zero, expense.amount > .zero {
                    let back = TripBook.rounded(Decimal(value.paise) * Decimal(refunded.paise) / Decimal(expense.amount.paise))
                    add(tripCurrency, units: refunded, cost: back, date: expense.date, text: "Refund received: \(expense.description)", kind: .refundReceived)
                }
            }
        }

        let others = states.keys.filter { $0 != tripCurrency }.sorted()
        let pockets = ([tripCurrency] + others).map { currency -> TripCashPocket in
            let state = states[currency] ?? PocketState()
            let warning = state.units < .zero
                ? "You have spent \(IndianMoneyFormat.plain(.zero - state.units)) more cash than you have recorded."
                : nil
            return TripCashPocket(
                currency: currency, cash: TripCash(balance: state.units, warning: warning, lines: state.lines), rupeeCost: state.cost
            )
        }
        return (pockets, costs)
    }

    var pockets: [TripCashPocket] { cashLedger.pockets }

    /// The same book with each cash expense carrying what its cash cost, so every total reads one value.
    func valuingCash() -> TripBook {
        guard isForeign else { return self }
        let costs = cashLedger.expenseCost
        var valued = TripBook(
            trip: trip, people: people, groups: groups, expenses: expenses.map { costs[$0.id].map($0.valued(atCashCost:)) ?? $0 },
            settlements: settlements, cashAdjustments: cashAdjustments, planItems: planItems
        )
        valued.withdrawals = withdrawals
        valued.exchanges = exchanges
        return valued
    }
}
