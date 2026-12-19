Feature: Track refunds and reimbursements
  As someone who sometimes pays first and gets money back later
  I want to record how much actually came back
  So that I see my true spend without extra "loss" entries

  # Net amount = amount - received.
  # States: not refundable, pending, settled (received 0 up to amount).

  Background:
    Given today is 2026-10-30

  Scenario: Priya marks an order as refundable
    Given Priya added a 600 order
    When she marks it as refundable
    Then it is pending
    And its net amount is 600
    And "Pending refunds" shows 1 expense for 600

  Scenario: Priya marks an old expense as refundable weeks later
    Given a normal 1,250 expense from three weeks ago
    When she opens it and chooses "Mark as Refundable"
    Then it is pending
    And she can then record the amount received

  Scenario: A full refund brings the net to zero
    Given a pending 2,000 order
    When Priya records 2,000 received
    Then the order is settled
    And its net amount is 0

  Scenario: A partial refund leaves the difference as the cost
    Given a pending 1,200 train ticket
    When Priya records 900 received
    Then the ticket is settled
    And its net amount is 300
    And "Left to spend" rises by 900
    And no separate loss entry is needed

  Scenario: A refund that never comes is closed with nothing received
    Given a pending 600 order
    When Priya records 0 received
    Then the order is settled
    And its net amount is 600

  Scenario: Summary across several refundable expenses
    Given these refundable expenses this month
      | description  | amount | received |
      | Train ticket | 1,200  | 900      |
      | Order A      | 2,000  | 2,000    |
      | Order B      | 600    | -        |
    When Priya opens the refunds summary
    Then pending shows 1 expense with 600 still to come back
    And settled shows 2 expenses with 2,900 received
    And "Spent this month" for these three is 900

  Scenario: A pending refund from an earlier month stays visible
    Given a pending 600 order from September
    When Priya views October
    Then "Pending refunds" still includes it

  Scenario: Priya views only the pending refunds, across all months
    Given pending refunds of 600 from September and 300 from October
    When she opens "Pending Refunds"
    Then she sees both, oldest first
    And the total still to come back shows 900
    And she can record the received amount from that list

  Scenario: Nothing is pending
    Given no refunds are pending
    When she opens "Pending Refunds"
    Then she sees "Nothing pending. Refunds you are waiting for appear here."

  # Cash expenses follow the same lifecycle as every other expense (pending, settled, undo, unmark).
  # The refund comes back as cash: Cash in hand rises by the received amount, Left to spend does not move.

  Scenario: Priya marks a cash expense as refundable
    Given a 500 expense paid with "Cash"
    When Priya marks it as refundable
    Then it is pending
    And "Pending refunds" shows 1 expense for 500

  Scenario: A pending cash refund shows everywhere other pending refunds show
    Given a pending 500 expense paid with "Cash" and a pending 600 order paid by card
    When Priya opens Activity
    Then the "Pending refunds" tile shows a red 2
    When she opens "Pending Refunds"
    Then she sees both and 1,100 still to come back
    And she can record the received amount on the cash one from that list

  Scenario: A refund on a cash expense comes back into Cash in hand
    Given Cash in hand shows 1,000 after a pending 500 expense paid with "Cash"
    When Priya records 300 received
    Then the expense is settled and its net amount is 200
    And Cash in hand shows 1,300 with a "Refund received" line of +300 for that expense
    And "Left to spend" does not change

  Scenario: A full refund on a cash expense puts all the cash back
    Given Cash in hand shows 1,000 after a pending 500 expense paid with "Cash"
    When Priya records 500 received
    Then the expense has net amount 0
    And Cash in hand shows 1,500

  Scenario: Undoing a cash refund takes the cash back out
    Given a settled 500 cash expense with 300 received, Cash in hand showing 1,300
    When Priya undoes the settlement
    Then the expense is pending
    And Cash in hand shows 1,000 and the "Refund received" line is gone

  Scenario: A cash refund cannot exceed the amount
    Given a pending 500 expense paid with "Cash"
    When Priya records 600 received
    Then she sees "Received can't be more than 500"
    And Cash in hand does not change

  Scenario: A refundable expense can be switched to cash and the refund follows the new method
    Given a settled 500 expense paid by "UPI" with 300 received
    When Priya changes its payment method to "Cash"
    Then the expense stays settled with 300 received
    And Cash in hand includes a "Refund received" line of +300

  Scenario: A refund on a ledger-paid expense goes back to that ledger
    Given a pending 500 expense paid from the Neighbor ledger which shows 27,500
    When Priya records 500 received
    Then the Neighbor ledger shows 28,000

  Scenario: Priya corrects the amount received
    Given a settled 1,200 ticket with 900 received
    When she changes the received amount to 1,000
    Then its net amount is 200

  Scenario: Priya undoes a settlement
    Given a settled 1,200 ticket with 900 received
    When she undoes the settlement
    Then the ticket is pending
    And its net amount is 1,200

  Scenario: Priya unmarks a pending expense
    Given a pending 600 order
    When she unmarks it as refundable
    Then it is a normal expense with net amount 600

  Scenario: Received money cannot exceed the amount
    Given a pending 1,200 ticket
    When Priya records 1,300 received
    Then she sees "Received can't be more than 1,200"
    And the ticket stays pending

  Scenario: Received money cannot be negative
    Given a pending 1,200 ticket
    When Priya records -100 received
    Then she sees "Enter an amount of 0 or more"

  Scenario: Money cannot be received on a normal expense
    Given a 1,200 ticket that is not marked refundable
    Then she cannot record received money on it
    And she is offered "Mark as refundable"

  Scenario: An old expense stays open after its refund changes
    Given a pending 1,200 ticket from two months ago, opened from Pending Refunds
    When Priya records 1,200 received, unmarks it, or edits its date
    Then the open expense still shows the ticket as it is now, not a blank screen

  Scenario: An expense that was deleted elsewhere is closed instead of shown blank
    Given an expense is open on screen
    When it no longer exists
    Then the screen closes by itself

  Scenario: The Pending refunds tile carries a red counter of how many refunds are still to come
    Given two orders are marked refundable and not yet received
    When she opens Activity
    Then the "Pending refunds" tile shows a red 2 in its top corner
    When she records one as received
    Then the red counter reads 1

