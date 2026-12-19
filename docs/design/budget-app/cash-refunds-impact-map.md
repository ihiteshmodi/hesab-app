# Cash refunds (delta)

Requested 2026-12-19. Scope cut by the owner to this one change. The other two asks (a "hide refunded" filter, and
a refund to a different method than the original) are **not** in scope and not approved.

## Vision
A cash expense can wait for a refund like any other expense, and the refund comes back as cash.

## Role → goal → feature
| Role | Goal (pain → benefit) | Feature |
|---|---|---|
| Owner, paying in cash | Cannot mark a cash purchase as refundable → pending and received refunds are tracked like card ones | F1 Cash expenses are refundable (main app) |
| Owner, on a foreign trip | Same, and trip cash is wrong after a refund → refund lands back in Trip cash | F2 Cash trip expenses are refundable |

## Rules (what changes)
- Removed: "Cash expenses can't be refunded." and "Unmark it as refundable first. Cash expenses can't be refunded."
- Unchanged: only expenses I paid can be refunded; received is 0 up to the full amount; undo, unmark and correct work the same.
- Refund method is the original method. For cash that means Cash in hand rises (main app) or Trip cash rises (foreign trip).
- Left to spend does not move for cash refunds, because cash never moved it.

## Decisions (agent's, need owner OK)
| ID | Decision | Confidence |
|---|---|---|
| D1 | Cash in hand shows the refund as its own line "Refund received" dated on the expense's date (no refund date is stored today) | medium |
| D2 | Foreign trip: refund is typed in rupees (as today); Trip cash rises by the same share of the trip-currency amount (received ÷ rupee charge × trip-currency amount) | medium |
| D3 | Home-currency trips use the main Cash in hand, so a cash refund there raises Cash in hand by the received amount (corrected: the first version wrongly left it unchanged) | high |
| D4 | Switching a refundable expense to cash is now allowed; the refund follows the new method | high |

## Open guesses
- Is the refund line fine dated on the expense date (D1), or should it be the day the refund was recorded? (Needs a new date field.)
