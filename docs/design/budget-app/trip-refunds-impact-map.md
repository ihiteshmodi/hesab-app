# Trip Refunds — Impact Map & State Machine

## Vision
Track pending and received refunds on trip purchases (whether added in **Expenses** or paid from **Plan**) with the same three-step lifecycle as the rest of Hisaab, keeping **Pending Refunds**, friend splits, and **Left to spend** accurate.

## Role → Goal → Capabilities → Features
- **Who:** Trip owner buying flights, stays, gear, or shared bookings by card or bank.
- **Why:** Cancelled or returned trip items previously had no way to wait in **Pending Refunds** or return money to **Left to spend** without deleting or manually faking amounts.
- **What:**
  1. Mark any card/bank trip expense paid by `Me` (including paid **Plan** items and paid **Plan** parts) as refundable.
  2. Show pending trip refunds in **Pending Refunds** (`"<Trip> · <Item>"`) and count them in Activity's red **Pending refunds** badge and *Still to come back* total (in ₹).
  3. Record received refund in ₹ (home currency), lowering the item's net cost, scaling split shares proportionally when shared with friends, and updating trip totals + the single main-ledger trip entry (**Left to spend**).
  4. Correct received amounts, undo settlements back to pending, or unmark pending items.

## State Machine (`TripExpense.refund: RefundState`)

```mermaid
stateDiagram-v2
    [*] --> notRefundable
    notRefundable --> pending : markTripExpenseRefundable (only paidBy == .me && paidWith == .bank)
    pending --> notRefundable : unmarkTripExpenseRefundable
    pending --> settled : recordTripExpenseReceived (0 <= received <= grossHome)
    settled --> settled : recordTripExpenseReceived (0 <= received <= grossHome)
    settled --> pending : undoTripExpenseSettlement
```

### Forbidden Transitions & Invariants
- `notRefundable → pending` is forbidden when `paidWith == .cash` (`"Cash expenses can't be refunded."`) or `paidBy != .me` (`"Only expenses you paid for can be refunded."`).
- `notRefundable → settled` is forbidden (`"Mark it as refundable first."`).
- `settled → notRefundable` is forbidden (`"Undo the settlement first."`).
- `received < 0` (`"Enter an amount of 0 or more"`) and `received > grossHome` (`"Received can't be more than <grossHome>"`) are forbidden.
- Editing an expense while `refund != .notRefundable` cannot switch `paidWith` to `.cash` or `paidBy` away from `.me`, and while `.settled(received)` cannot lower `grossHome` below `received`.
- Split invariant: when `.settled(received)` lowers net trip-currency cost from `amount` to `netAmount`, participant shares scale proportionally via largest-remainder distribution so shares always sum to `netAmount` (and `0` on a full refund).
