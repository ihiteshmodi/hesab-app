import Foundation
import Testing
@testable import HisaabCore

/// Changing the amount of a shared expense: equal splits stay equal, custom splits keep their proportions.
struct TripSplitRescaleTests {
    private let me = Participant.me
    private let nisho = Participant.person(1)

    @Test func anEqualSplitIsRecognised() {
        #expect(TripSplit.isEqual([me: .rupees(1_500), nisho: .rupees(1_500)]))
        #expect(TripSplit.isEqual([me: Money(paise: 5_001), nisho: Money(paise: 5_000)]))
    }

    @Test func aCustomSplitIsNotEqual() {
        #expect(!TripSplit.isEqual([me: .rupees(2_000), nisho: .rupees(1_000)]))
    }

    @Test func aCustomSplitKeepsItsProportionsWhenTheAmountGrows() {
        let shares = TripSplit.rescaled([me: .rupees(2_000), nisho: .rupees(1_000)], to: .rupees(3_600))

        #expect(shares == [me: .rupees(2_400), nisho: .rupees(1_200)])
    }

    @Test func rescaledSharesAlwaysAddUpToTheNewAmount() {
        let shares = TripSplit.rescaled([me: .rupees(50), nisho: .rupees(50)], to: .rupees(101))

        #expect(shares.values.reduce(.zero, +) == .rupees(101))
    }

    @Test func aSplitOfNothingCannotBeRescaled() {
        #expect(TripSplit.rescaled([me: .zero], to: .rupees(100)) == [me: .rupees(100)])
    }

    @Test func aRescaledSplitSavesThroughTheNormalEdit() throws {
        let g = try goa()
        let dinner = try g.app.addTripExpense(g.trip.id, NewTripExpense(
            description: "Dinner", amount: .rupees(3_000),
            split: .exact([.me: .rupees(2_000), .person(g.ana.id): .rupees(1_000)])
        ))

        let edited = try g.app.updateTripExpense(dinner.id, NewTripExpense(
            description: "Dinner", amount: .rupees(3_600),
            split: .exact(TripSplit.rescaled(dinner.shares, to: .rupees(3_600)))
        ))

        #expect(edited.amount == .rupees(3_600))
        #expect(edited.shares == [.me: .rupees(2_400), .person(g.ana.id): .rupees(1_200)])
    }
}
