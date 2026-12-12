# Trips update (December 2026)

Approved by the owner on 2026-12-12 (plan v1, decisions D1–D9, then "option 2" for card bills).

## Vision
Trips show what is still to pay, edit cleanly, search stays fast, and a trip expense knows which card paid it and who it was for, with one entry per expense.

## Role → goal → feature
| Role | Goal (pain → benefit) | Feature |
|---|---|---|
| Trip planner (owner) | Cannot see what is pending without opening the plan → "still to pay" on the Trips list | F1 Still to pay |
| Trip planner | Wrong amount means delete and re-enter → edit the amount | F2 Edit trip expense amount |
| Anyone searching | The app freezes while typing → smooth typing | F3 Search stays smooth |
| Card user on a trip | Card bills ignore which card paid → bills match the card statement | F4 Card bills read trip expenses |
| Card user on a trip | Refund lands on the wrong account → refund returns to the card it was paid with | F4 |
| Shopper for someone | Trip purchases for Nisho are invisible in Nisho's report → one entry, visible everywhere | F5 Shop and Spent for |

## Decisions (all approved)
- D1 Trips list shows net cost so far + still to pay (started trips with a plan). Planning trips keep "planned".
- D2 Equal splits stay equal when the amount changes; custom splits rescale in the same proportions.
- D3 Search shows 50 results, then "Show more"; the total counts all matches.
- D4 Each trip expense has its own "paid with" (default: the trip's method).
- D5 No bulk "move all expenses to…" button; existing expenses are edited one by one.
- D6 A refund goes back to the source the expense was paid with.
- D7/D8 Shop and Spent for are optional fields on the trip expense; one Spent for per expense; still one entry.
- D9 Shop autofill (category, paid with from last use) works on the trip form too.
- Card bills (option 2): the main ledger keeps ONE line per trip, so category reports show one line per trip.
  Card bills, Ledgers and reports by payment method read the trip's own expenses by the date and card of each expense.
  The trip's single line is left out of those so nothing is counted twice.

## Open guesses
- The trip line shows the trip's main payment method; a "Multiple" label when more than one method was used (display only).
- The existing 21 trip expenses keep the trip's method until edited.
