Feature: A refunded plan item stops counting
  As someone tracking what a trip will cost
  I want money that came back to leave the planned total
  So that Planned shows only what the trip really costs me

  # A refunded item stays listed, greyed. What an item (or part) counts in the plan:
  #   not paid, paid, or refund pending -> the planned amount (as before)
  #   settled with nothing received     -> the planned amount
  #   settled with money received       -> what was really paid minus what came back (0 when all of it did)
  # Planned, planned by category and by tag, and the "planned and spent" bars use this amount.
  # Still to pay does not change: a paid item was never part of it.

  Scenario: A fully refunded flight no longer counts in Planned
    Given a started trip "Lakshwadeep" planned with "Lakscuba course" 75,000, "Flight - goa to agatti" 8,000,
      "Flights - agatti to goa" 6,012 and a second "Flights - agatti to goa" 13,638
    And I ticked the 6,012 flight as paid by card
    When I record 6,012 received on it
    Then Planned is 96,638 and Still to pay is 96,638
    And the 6,012 flight is still listed, greyed, as "Refunded" and counts 0

  Scenario: A part refund counts only what I lost
    Given I ticked a planned "Flight" of 6,012 as paid for 6,012
    When I record 5,000 received on it
    Then "Flight" counts 1,012 in Planned

  Scenario: A part refund uses the price really paid, not the estimate
    Given I ticked a planned "Jacket" of 8,000 as paid for 7,500
    When I record 500 received on it
    Then "Jacket" counts 7,000 in Planned

  Scenario: A refund not received yet still counts
    Given I ticked a planned "Flight" of 6,012 as paid
    When I mark it as refundable
    Then Planned still includes 6,012

  Scenario: Settling a refund with nothing received still counts
    Given a pending refund on the paid plan item "Flight" of 6,012
    When I record 0 received on it
    Then Planned still includes 6,012

  Scenario: Undoing a refund counts the item again
    Given the fully refunded 6,012 flight
    When I undo the settlement
    Then Planned includes 6,012 again

  Scenario: Only the refunded part of an item drops out
    Given a started trip with "Resort" in two parts, "Advance" 4,000 and "Balance" 6,000
    And I ticked "Resort · Advance" as paid
    When I record 4,000 received on it
    Then "Resort" counts 6,000 in Planned
    And the "Advance" part is greyed as "Refunded" and "Balance" is not

  Scenario: A category or tag with only refunded items drops out of the breakdowns
    Given the only plan item tagged "return" in "Transport" is a fully refunded flight
    Then "Planned by category" and "Planned by tag" show no row for them

  Scenario: Flight legs of a fully refunded item are shown as refunded
    Given the fully refunded flight has a travel leg "Agatti → Goa"
    Then the leg is greyed as "Refunded" under Travel
