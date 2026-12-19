Feature: Track refunds on trip expenses and paid plan items
  As someone buying bookings and gear for a trip
  I want to mark trip items as refundable and record what comes back
  So that Pending Refunds, friend splits, trip totals, and Left to spend stay accurate

  # States: not refundable, pending, settled (received in home currency, 0 up to home charge).
  # Paid plan items and paid plan parts share the refund state of the trip expense they created.

  Scenario: Marking a trip expense refundable puts it in Pending Refunds without changing totals yet
    Given an open trip "Goa weekend" where I paid 3,000 by card for "Hotel"
    When I mark "Hotel" as refundable
    Then "Hotel" is pending a refund
    And "Pending Refunds" lists "Goa weekend · Hotel" for 3,000
    And the Activity pending refunds count is 1 with 3,000 still to come
    And the trip's main ledger entry is still 3,000

  Scenario: A paid Plan item and a paid Plan part can be refunded and tracked
    Given a started trip "Goa weekend" with a planned "Jacket" for 2,500 and a two-part "Resort" ("Advance" 4,000, "Balance" 6,000)
    And I ticked "Jacket" and "Resort · Advance" as paid by card
    When I mark both paid items as refundable and record 2,500 received on "Jacket"
    Then "Jacket" is settled with 0 net cost
    And "Resort · Advance" remains in "Pending Refunds" for 4,000
    And the trip's main ledger entry is 4,000

  Scenario: Recording a partial refund lowers trip cost and raises Left to spend
    Given a pending 3,000 card expense "Flight" on "Goa weekend"
    When I record 2,700 received on "Flight"
    Then "Flight" leaves "Pending Refunds"
    And the trip's My expenses, Net cost so far, and main ledger entry become 300
    And "Left to spend" rises by 2,700

  Scenario: A full refund on the only trip expense removes the main ledger entry
    Given a pending 2,000 card expense "Visa fee" on "Goa weekend"
    When I record 2,000 received on "Visa fee"
    Then the trip's main ledger entry disappears
    And the trip's My expenses and Net cost so far are 0

  Scenario: Settling a refund on a split expense lowers everyone's share proportionally
    Given an open trip "Goa weekend" with Ana where I paid 3,000 by card for "Villa" split equally
    And I marked "Villa" as refundable
    When I record 1,000 received on "Villa"
    Then the net cost of "Villa" is 2,000
    And my share is 1,000 and Ana owes me 1,000
    And the trip's main ledger entry is 2,000

  Scenario: Foreign-currency trip refunds are entered in rupees and scale trip-currency amounts
    Given an open trip "Bali trip" in IDR at 0.0053 where I paid IDR 400,000 by card charged at 2,150 rupees for "Hotel"
    When I mark "Hotel" as refundable
    Then "Pending Refunds" lists "Bali trip · Hotel" for 2,150
    When I record 2,150 rupees received on "Hotel"
    Then "Hotel" has 0 net cost in both IDR and rupees

  Scenario: A cash trip expense I paid can be marked refundable
    Given on "Goa weekend" I paid 600 in cash for "Taxi"
    When I mark "Taxi" as refundable
    Then "Taxi" is pending a refund
    And "Pending Refunds" lists "Goa weekend · Taxi" for 600
    And the trip's main ledger entry does not change because cash never moved Left to spend

  Scenario: A refund on a foreign trip cash expense comes back into Trip cash
    Given an open trip "Bali trip" in IDR at 0.0053 with Trip cash of IDR 1,000,000
    And I paid IDR 400,000 in cash for "Taxi"
    When I mark "Taxi" as refundable and record IDR 200,000 received
    Then "Taxi" has a net cost of IDR 200,000
    And Trip cash shows IDR 800,000 with a "Refund received" line of +IDR 200,000 for "Taxi"
    And "Left to spend" does not change

  # Cash abroad is paid and refunded in the trip currency, so the amount is typed in it, not in rupees.
  Scenario: A foreign trip cash refund is typed in the trip currency and Trip cash rises by exactly that
    Given I paid IDR 123,457 in cash for "Taxi" on "Bali trip"
    When I mark "Taxi" as refundable and record IDR 100,001 received
    Then Trip cash rises by exactly IDR 100,001 and "Taxi" has a net cost of IDR 23,456
    When I try to record IDR 123,458 received
    Then I see "Received can't be more than 1,23,457"

  Scenario: Undoing a cash refund takes it back out of Trip cash
    Given the settled cash refund on "Taxi" above
    When I undo the settlement
    Then "Taxi" is pending and Trip cash shows IDR 600,000

  Scenario: A cash refund on a home-currency trip comes back into Cash in hand
    Given an open trip "Goa weekend" where I paid 600 in cash for "Taxi" and Cash in hand shows 400
    When I mark "Taxi" as refundable and record 600 received
    Then "Taxi" has 0 net cost
    And Cash in hand shows 1,000
    And the trip's main ledger entry and "Left to spend" do not change

  Scenario: Only expenses I paid can be marked refundable
    Given on "Goa weekend" Ana paid 1,000 for "Lunch"
    When I try to mark "Lunch" as refundable
    Then I see "Only expenses you paid for can be refunded."

  Scenario: Invalid refund transitions and amounts are refused
    Given a pending 1,200 card expense "Ferry" on "Goa weekend"
    When I try to record 1,500 received on "Ferry"
    Then I see "Received can't be more than 1,200"
    When I record 800 received and try to unmark it without undoing settlement
    Then I see "Undo the settlement first."
    When I undo the settlement and unmark it
    Then "Ferry" is not refundable and costs 1,200
