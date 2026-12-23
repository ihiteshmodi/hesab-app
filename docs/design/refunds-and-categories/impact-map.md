# Refunded trip entries and moving sub-categories (December 2026)

Approved by the owner on 2026-12-23 (plan v1, decisions D1–D8).

## Vision
A trip shows only what it really costs, and each kind of spending lives under one category.

## Role → goal → feature
| Role | Goal (pain → benefit) | Feature | Spec |
|---|---|---|---|
| Trip planner (owner) | A refunded flight inflates Planned → Planned is the real cost | F1 Refunded plan items stop counting | [trip-plan-refunds.feature](../../../tests/trips/trips/trip-plan-refunds.feature) |
| Trip planner | Returned purchases clutter the lists → see only real spending | F2 Hide refunded | [trip-hide-refunded.feature](../../../tests/trips/trips/trip-hide-refunded.feature) |
| Anyone tidying categories | The same sub-category sits under two categories → one place | F3 Move a sub-category | [move-sub-category.feature](../../../tests/budget/categories/move-sub-category.feature) |

## Decisions
- Fully refunded plan items stay listed, greyed, and count 0. A part refund counts only the loss.
- The hide button starts off and remembers the choice. Only sub-categories move (not whole categories), past entries included.
- D1 One button and one choice for both the Expenses and the Plan list.
- D2 The choice applies to all trips.
- D3 Once money comes back, the plan counts what was really paid minus the refund.
- D4 Travel legs of a fully refunded item are greyed and hidden with the button.
- D5 Rename and merge also update trips, trip expenses and plan items.
- D6 Delete is refused while a bill, trip, trip expense or plan item uses the category.
- D7 Moving warns that it cannot be undone; no automatic copy.
- D8 `PLAN.md` stays local (git-ignored).

## Rule: what a plan item counts

```mermaid
stateDiagram-v2
    [*] --> Estimate : planned
    Estimate --> Estimate : paid, or refund pending
    Estimate --> Loss : refund received above 0
    Loss --> Loss : received amount corrected
    Loss --> Estimate : settlement undone, or received set to 0
```
`Estimate` = the planned amount. `Loss` = really paid minus received; 0 means fully refunded (greyed, hideable).
Items with parts apply the rule to each part and add them up.

## Facts from the 2026-12-23 database
- Lakshwadeep: Planned 1,02,650, Still to pay 96,638. One refunded flight of 6,012.
- Fully refunded trip expenses: 13 on Spiti (4,101), 1 on Lakshwadeep (6,012).
- Lifestyle / Clothing: 38 expenses (35,186.79) and 3 trip expenses. Personal / Clothing: 6 trip expenses.
- No schema change is needed.
