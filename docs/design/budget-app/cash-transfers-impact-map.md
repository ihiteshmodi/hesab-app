# Cash withdrawals, deposits and trip cash pockets (delta)

Requested 2026-12-19. Status: **owner approved D1–D10 on 2026-12-19 (D8 with the card rule below). No code yet.**

## Vision
Cash moving between the bank and my wallet is entered in one obvious place, and on a foreign trip the cash I carry (in one or
more currencies) is tracked with what I really paid for it.

## Already in the app (not new)
A "Cash Withdrawal" payment method with "Keep as cash in hand" in the expense form: bank/Left to spend goes down, Cash in hand goes up.

## Role → goal → feature
| Role | Goal (pain → benefit) | Feature |
|---|---|---|
| Owner at home | Withdrawing cash is buried in the expense form, and there is no way to put cash back in the bank → both are one tap on Cash in hand | F1 Withdraw and deposit cash (main app) |
| Owner abroad, before and during a trip | Trip cash can only be typed as a total, with no record of the rupees paid or of a second currency → every withdrawal and exchange is recorded with both amounts I actually saw | F2 Trip cash pockets: withdraw and exchange |

## Rules
- Main app: Withdraw cash = the existing kept-as-cash withdrawal expense. Deposit cash = new entry that is **not income and not an expense**.
- Deposit: Cash in hand goes down, Left to spend goes up by the same amount.
- Trips: only foreign trips have trip cash. Home-currency trips keep using the main Cash in hand (and its Withdraw/Deposit buttons).
- A foreign trip has one cash pocket per currency. Expenses are paid from, and refunds return to, the **trip-currency** pocket. Other currencies are holdings that are exchanged into it.
- Trip withdrawal: I enter the rupees I paid and the foreign cash I got. The rupees count as bank money leaving (the trip's ledger line, so Left to spend goes down).
- Exchange: I enter what I gave (pocket A) and what I got (pocket B). The rupee ledger does not move.
- No formulas for the owner: every amount is typed, never calculated by me for the owner.

## Decisions (agent's, need owner OK)
| ID | Decision | Confidence |
|---|---|---|
| D1 | "Withdraw cash" button creates the existing kept-as-cash withdrawal expense (also shows in Activity) | high |
| D2 | "Deposit cash" is its own entry: cash down, Left to spend up, not in income or spending reports; can be changed or deleted | high |
| D3 | A deposit larger than the cash held is allowed and shows the same warning as overspent cash (unrecorded cash is common) | medium |
| D4 | Trip withdraw/exchange exist for foreign trips only | high |
| D5 | Only the trip-currency pocket is spendable; USD (or any other) pocket is a holding you exchange | medium |
| D6 | Trip withdrawal: rupees paid are counted in the trip's single ledger line | high |
| D7 | Rupee cost follows the cash: an exchange moves a proportional part of the rupee cost to the new pocket | medium |
| D8 | A cash expense is valued in rupees at that pocket's rupee cost per unit (falls back to the trip rate for cash typed in with Set Cash). **Card expenses are unchanged**: valued at the trip rate until the owner enters what the card really charged (per expense) or edits the trip rate later | approved |
| D9 | Putting leftover foreign cash back into the bank (trip deposit) is out of scope for now | medium |
| D10 | "Set Cash" stays as a correction, on the trip-currency pocket | high |

## Open guesses
- D9: is a trip deposit (leftover cash back into the bank) wanted soon?
