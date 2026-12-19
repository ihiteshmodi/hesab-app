# PLAN: cash expenses can be refunded

Spec: [refunds.feature](tests/budget/expenses/refunds.feature), [trip-refunds.feature](tests/trips/trips/trip-refunds.feature).
Design and decisions D1–D4: [cash-refunds-impact-map.md](docs/design/budget-app/cash-refunds-impact-map.md).
Out of scope (owner dropped them): "hide refunded" filter, refund to a different method.
Run one agent at a time; each takes the first unchecked task.

- [ ] T1: Main app. Allow `Expense.markedRefundable()` and `edited(to:)` for cash (remove `cashCannotBeRefunded` / `cashNeedsUnmarkingFirst` for expenses). Replace the two old cash tests in `tests/budget/expenses/RefundTests.swift` with tests from the new scenarios (mark, switch UPI→cash keeps refund). `swift test` + simulator build. No schema change.
- [ ] T2: Main app. `CashInHand` adds a "Refund received" line (+received) for settled cash expenses; undo removes it; Left to spend unchanged. New `CashLine.Kind` case, tests in `tests/budget/cash-in-hand/CashInHandTests.swift` and `RefundTests.swift`; show the line in `src/app/modules/budget/cash-in-hand`. No schema change.
- [ ] T3: Trips. Allow `TripExpense.markedRefundable()` and `validateEdit` for cash (paid by me only). Replace old cash tests in `tests/trips/trips/TripRefundTests.swift` (lines ~196 and ~237). Check the main-ledger entry stays unchanged for cash trip expenses and a home-currency trip changes no cash balance.
- [ ] T4: Trips. `TripBook.cash` adds a "Refund received" line (+trip-currency share) for settled cash expenses on foreign trips; undo removes it. New `TripCashLine.Kind` case, tests, and the line in the trip cash view (`src/app/modules/trips`). No schema change.
- [ ] T5: README: update the refunds paragraph (cash is now refundable and returns to cash). Plain message commit.
- [ ] UI-GATE: Screenshot tour (cash expense detail with "Mark as refundable", Cash in hand with the refund line, trip cash with the refund line) → Lavish gallery for the owner to mark → fix only marked ones → one acceptance UI test (mark a cash expense refundable, record received, see Cash in hand rise) → full simulator suite → check this box. Runs only after T1–T5 are done.
