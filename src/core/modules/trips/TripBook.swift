import Foundation

public extension TripExpense {
    /// What the whole expense originally cost in the home currency: the card's own charge when given, else the trip rate.
    func grossHome(in trip: Trip) -> Money {
        if let paidInHome { return paidInHome }
        guard trip.currency != nil, let rate = trip.rate else { return amount }
        return TripBook.rounded(Decimal(amount.paise) * rate)
    }

    /// Cash spent abroad is refunded in the trip currency (the notes handed back); every other refund is in the home currency.
    func refundsInTripCurrency(in trip: Trip) -> Bool { trip.currency != nil && paidWith == .cash }

    var settledAmount: Money? {
        if case .settled(let received) = refund { return received }
        return nil
    }

    /// The refund received, re-expressed when an edit moves the expense between cash abroad and everything else.
    func refundReceived(convertedToTripCurrency toTrip: Bool, in trip: Trip) -> Money? {
        guard let received = settledAmount else { return nil }
        guard toTrip != refundsInTripCurrency(in: trip), let rate = trip.rate, rate > 0 else { return received }
        let value = toTrip ? Decimal(received.paise) / rate : Decimal(received.paise) * rate
        return TripBook.rounded(value)
    }

    /// What the expense costs in the home currency after any settled refund.
    func netHome(in trip: Trip) -> Money {
        if refundsInTripCurrency(in: trip), case .settled = refund, let rate = trip.rate {
            return TripBook.rounded(Decimal(netAmount(in: trip).paise) * rate)
        }
        let gross = grossHome(in: trip)
        guard case .settled(let received) = refund else { return gross }
        return received >= gross ? .zero : gross - received
    }

    /// What the expense costs in the trip currency after any settled refund.
    func netAmount(in trip: Trip) -> Money {
        if refundsInTripCurrency(in: trip), case .settled(let received) = refund {
            return received >= amount ? .zero : amount - received
        }
        guard case .settled(let received) = refund, received > .zero else { return amount }
        let net = netHome(in: trip)
        guard net > .zero else { return .zero }
        guard trip.currency != nil else { return net }
        let gross = grossHome(in: trip)
        guard gross > .zero else { return .zero }
        return TripBook.rounded(Decimal(amount.paise) * Decimal(net.paise) / Decimal(gross.paise))
    }

    /// Each participant's share after any settled refund, scaled with largest-remainder so shares always sum to `netAmount`.
    func netShares(in trip: Trip) -> [Participant: Money] {
        let target = netAmount(in: trip)
        if target == amount { return shares }
        if target == .zero || amount <= .zero { return shares.mapValues { _ in .zero } }
        let ordered = shares.keys.sorted { $0.storedID < $1.storedID }
        let denominator = Int64(amount.paise)
        let numeratorScale = Int64(target.paise)
        var result: [Participant: Money] = [:]
        var remainders: [(who: Participant, rem: Int64)] = []
        var assigned = 0
        for who in ordered {
            let original = Int64(shares[who]?.paise ?? 0)
            let floorPaise = Int((original * numeratorScale) / denominator)
            let rem = (original * numeratorScale) % denominator
            result[who] = Money(paise: floorPaise)
            remainders.append((who, rem))
            assigned += floorPaise
        }
        let leftover = max(0, target.paise - assigned)
        for item in remainders.sorted(by: { ($0.rem, -$0.who.storedID) > ($1.rem, -$1.who.storedID) }).prefix(leftover) {
            result[item.who] = (result[item.who] ?? .zero) + Money(paise: 1)
        }
        return result
    }
}

/// Everything about one trip, with every total worked out from the entries rather than stored.
struct TripBook {
    let trip: Trip
    let people: [Person]
    let groups: [TripGroup]
    let expenses: [TripExpense]
    let settlements: [TripSettlement]
    let cashAdjustments: [CashAdjustment]
    let planItems: [TripPlanItem]

    private var isForeign: Bool { trip.currency != nil }

    /// A trip-currency amount at the trip rate, in the home currency.
    func homeValue(_ amount: Money) -> Money {
        guard isForeign, let rate = trip.rate else { return amount }
        return Self.rounded(Decimal(amount.paise) * rate)
    }

    /// What the whole expense cost in the home currency after any settled refund.
    func home(of expense: TripExpense) -> Money {
        expense.netHome(in: trip)
    }

    /// One person's share in the home currency, in proportion to what the expense cost.
    func homeShare(of expense: TripExpense, _ who: Participant) -> Money {
        let currentShares = expense.netShares(in: trip)
        guard isForeign else { return currentShares[who] ?? .zero }
        let currentAmount = expense.netAmount(in: trip)
        guard let share = currentShares[who], currentAmount > .zero else { return .zero }
        return Self.rounded(Decimal(share.paise) * Decimal(home(of: expense).paise) / Decimal(currentAmount.paise))
    }

    static func rounded(_ value: Decimal) -> Money {
        var input = value
        var output = Decimal()
        NSDecimalRound(&output, &input, 0, .plain)
        return Money(paise: NSDecimalNumber(decimal: output).intValue)
    }

    func name(of who: Participant) -> String {
        switch who {
        case .me: "Me"
        case .person(let id): people.first { $0.id == id }?.name ?? "Someone"
        }
    }

    func balance(with personID: Int64) -> Money {
        let who = Participant.person(personID)
        var owes = Money.zero
        for expense in expenses {
            let shares = expense.netShares(in: trip)
            if expense.paidBy == .me { owes = owes + (shares[who] ?? .zero) }
            if expense.paidBy == who { owes = owes - (shares[.me] ?? .zero) }
        }
        for settlement in settlements where settlement.personID == personID {
            owes = settlement.direction == .theyPaidMe ? owes - settlement.cleared : owes + settlement.cleared
        }
        return owes
    }

    /// Money moved by a settlement in the home currency: rupees as given, trip cash at the trip rate.
    private func homeAmount(of settlement: TripSettlement) -> Money {
        settlement.method == .cashTrip ? homeValue(settlement.received) : settlement.received
    }

    /// Only bank and card money: what I paid by card or bank, plus what I paid friends by bank, minus what they paid me by bank.
    var ledgerAmount: Money {
        var total = Money.zero
        for expense in expenses where expense.paidBy == .me && expense.paidWith == .bank { total = total + home(of: expense) }
        for settlement in settlements where settlement.method == .bank {
            total = settlement.direction == .iPaidThem ? total + settlement.received : total - settlement.received
        }
        return total
    }

    /// Bank and cash together, so cash I spent or was handed counts inside the trip.
    var netCost: Money {
        var total = Money.zero
        for expense in expenses where expense.paidBy == .me {
            total = total + (expense.paidWith == .bank ? home(of: expense) : homeValue(expense.netAmount(in: trip)))
        }
        for settlement in settlements {
            let value = homeAmount(of: settlement)
            total = settlement.direction == .iPaidThem ? total + value : total - value
        }
        return total
    }

    var cash: TripCash {
        struct Movement { let kind: TripCashLine.Kind; let date: CalendarDate; let text: String; let amount: Money; let order: Int }
        guard isForeign else { return TripCash(balance: .zero, warning: nil, lines: []) }
        var movements = cashAdjustments.map { Movement(kind: .adjustment, date: $0.date, text: $0.note, amount: $0.amount, order: Int($0.id)) }
        for settlement in settlements where settlement.method == .cashTrip {
            let who = name(of: .person(settlement.personID))
            let received = settlement.direction == .theyPaidMe
            movements.append(Movement(
                kind: received ? .receivedFromFriend : .paidToFriend, date: settlement.date,
                text: received ? "\(who) paid me" : "Paid \(who)",
                amount: received ? settlement.received : .zero - settlement.received, order: Int(settlement.id)
            ))
        }
        for expense in expenses where expense.paidBy == .me && expense.paidWith == .cash {
            movements.append(Movement(kind: .expense, date: expense.date, text: expense.description, amount: .zero - expense.amount, order: Int(expense.id)))
            let refunded = expense.amount - expense.netAmount(in: trip)
            if refunded > .zero {
                movements.append(Movement(kind: .refundReceived, date: expense.date, text: "Refund received: \(expense.description)", amount: refunded, order: Int(expense.id)))
            }
        }
        let rank: (TripCashLine.Kind) -> Int = { $0 == .adjustment ? 0 : $0 == .expense ? 2 : $0 == .refundReceived ? 3 : 1 }
        movements.sort { ($0.date, rank($0.kind), $0.order) < ($1.date, rank($1.kind), $1.order) }
        var running = Money.zero
        let lines = movements.map { movement -> TripCashLine in
            running = running + movement.amount
            return TripCashLine(kind: movement.kind, date: movement.date, description: movement.text, amount: movement.amount, runningBalance: running)
        }
        return TripCash(
            balance: running,
            warning: running < .zero ? "You have spent \(IndianMoneyFormat.plain(.zero - running)) more cash than you have recorded." : nil,
            lines: lines
        )
    }

    func statement(for personID: Int64) -> PersonStatement? {
        guard let person = people.first(where: { $0.id == personID }) else { return nil }
        let who = Participant.person(personID)
        var lines: [StatementLine] = []
        for expense in expenses {
            let shares = expense.netShares(in: trip)
            if expense.paidBy == .me, let share = shares[who] {
                lines.append(StatementLine(kind: .iPaid, date: expense.date, title: expense.description, amount: share, expenseID: expense.id, settlementID: nil))
            }
            if expense.paidBy == who, let share = shares[.me] {
                lines.append(StatementLine(kind: .theyPaid, date: expense.date, title: expense.description, amount: .zero - share, expenseID: expense.id, settlementID: nil))
            }
        }
        for settlement in settlements where settlement.personID == personID {
            let received = settlement.direction == .theyPaidMe
            lines.append(StatementLine(
                kind: .payment, date: settlement.date, title: received ? "Paid me" : "I paid",
                amount: received ? .zero - settlement.cleared : settlement.cleared, expenseID: nil, settlementID: settlement.id
            ))
        }
        lines.sort { ($0.date, $0.expenseID ?? 0, $0.settlementID ?? 0) < ($1.date, $1.expenseID ?? 0, $1.settlementID ?? 0) }
        let owes = balance(with: personID)
        return PersonStatement(person: person, owesMe: owes, owesMeHome: homeValue(owes), lines: lines)
    }

    private static func byCategory(_ amounts: [(category: String, amount: Money)]) -> [CategorySpend] {
        var totals: [String: Money] = [:]
        for item in amounts { totals[item.category, default: .zero] = totals[item.category, default: .zero] + item.amount }
        return totals.map { CategorySpend(category: $0.key, amount: $0.value) }.sorted { ($1.amount, $0.category) < ($0.amount, $1.category) }
    }

    private func progress() -> [CategoryProgress] {
        guard !planItems.isEmpty else { return [] }
        let planned = Dictionary(uniqueKeysWithValues: Self.byCategory(planItems.map { ($0.category, $0.amount) }).map { ($0.category, $0.amount) })
        let spent = Dictionary(uniqueKeysWithValues: Self.byCategory(expenses.map { ($0.category, $0.netAmount(in: trip)) }).map { ($0.category, $0.amount) })
        return Set(planned.keys).union(spent.keys)
            .map { CategoryProgress(category: $0, planned: planned[$0] ?? .zero, spent: spent[$0] ?? .zero) }
            .sorted { (max($1.planned, $1.spent), $0.category) < (max($0.planned, $0.spent), $1.category) }
    }

    func plan() -> TripPlan {
        let pending = planItems.reduce(Money.zero) { $0 + $1.pendingAmount }
        let planned = planItems.reduce(Money.zero) { $0 + $1.amount }
        let paid = planItems.flatMap(\.paidExpenseIDs).compactMap { id in expenses.first { $0.id == id }?.netAmount(in: trip) }
            .reduce(Money.zero) { $0 + $1 }
        var byTag: [String: Money] = [:]
        for item in planItems { byTag[item.tag, default: .zero] = byTag[item.tag, default: .zero] + item.amount }
        return TripPlan(
            items: planItems, plannedTotal: planned, plannedTotalHome: homeValue(planned), pendingTotal: pending,
            pendingTotalHome: homeValue(pending), paidTotal: paid,
            itinerary: planItems.flatMap(\.legs).sorted {
                ($0.departure ?? CalendarDate.farFuture, $0.departureMinutes ?? 0, $0.id) < ($1.departure ?? CalendarDate.farFuture, $1.departureMinutes ?? 0, $1.id)
            },
            byTag: byTag.map { TagSpend(tag: $0.key, amount: $0.value) }.sorted { ($1.amount, $0.tag) < ($0.amount, $1.tag) },
            byCategory: Self.byCategory(planItems.map { ($0.category, $0.amount) }), categoryProgress: progress()
        )
    }

    func summary() -> TripSummary {
        let members = people.sorted { $0.name.lowercased() < $1.name.lowercased() }
        let balances = members.map { person -> PersonBalance in
            let owes = balance(with: person.id)
            return PersonBalance(person: person, owesMe: owes, owesMeHome: homeValue(owes))
        }
        var bank = Money.zero, cashHome = Money.zero, cashTrip = Money.zero, cost = Money.zero, gain = Money.zero
        for settlement in settlements {
            let sign = settlement.direction == .theyPaidMe ? 1 : -1
            switch settlement.method {
            case .bank: bank = bank + Money(paise: sign * settlement.received.paise)
            case .cashHome: cashHome = cashHome + Money(paise: sign * settlement.received.paise)
            case .cashTrip: cashTrip = cashTrip + Money(paise: sign * settlement.received.paise)
            }
            if settlement.writtenOff > .zero { cost = cost + settlement.writtenOff }
            if settlement.writtenOff < .zero { gain = gain + (.zero - settlement.writtenOff) }
        }

        var byTag: [String: Money] = [:]
        for expense in expenses { byTag[expense.tag, default: .zero] = byTag[expense.tag, default: .zero] + expense.netAmount(in: trip) }
        let spendByTag = byTag.map { TagSpend(tag: $0.key, amount: $0.value) }
            .sorted { ($1.amount, $0.tag) < ($0.amount, $1.tag) }

        let everyone = [Participant.me] + people.map { Participant.person($0.id) }
        let totals = everyone.map { who in
            ParticipantTotal(
                participant: who, paid: expenses.filter { $0.paidBy == who }.reduce(.zero) { $0 + $1.netAmount(in: trip) },
                share: expenses.reduce(.zero) { $0 + ($1.netShares(in: trip)[who] ?? .zero) }
            )
        }
        return TripSummary(
            trip: trip, members: members, groups: groups, expenses: expenses.sorted { ($0.date, $0.id) > ($1.date, $1.id) },
            settlements: settlements, balances: balances, totalSpent: expenses.reduce(.zero) { $0 + $1.netAmount(in: trip) },
            myShare: expenses.reduce(.zero) { $0 + ($1.netShares(in: trip)[.me] ?? .zero) }, totalSpentHome: expenses.reduce(.zero) { $0 + home(of: $1) },
            myShareHome: expenses.reduce(.zero) { $0 + homeShare(of: $1, .me) }, ledgerAmount: ledgerAmount, netCost: netCost,
            receivedBankHome: bank, receivedCashHome: cashHome, receivedCashTrip: cashTrip, writtenOffHome: homeValue(cost),
            extraReceivedHome: homeValue(gain), cash: cash, spendByTag: spendByTag,
            spendByCategory: Self.byCategory(expenses.map { ($0.category, $0.netAmount(in: trip)) }), totals: totals, plan: plan()
        )
    }
}

extension CalendarDate {
    /// Sorts "no date" after every real one.
    static let farFuture = try! CalendarDate(year: 9_999, month: 12, day: 31)
}
