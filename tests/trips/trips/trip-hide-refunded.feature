Feature: Hide refunded entries in a trip
  As someone with many returned purchases on a trip
  I want to hide entries that cost me nothing
  So that the trip lists show only what I actually spent

  # "Fully refunded" means the refund is settled and the net cost is 0.
  # One button and one remembered choice for all trips, on both the Expenses and the Plan list.
  # Hiding never changes a total, a balance or the main ledger.

  Scenario: Everything is shown until I ask to hide
    Given the trip "Spiti" has 13 fully refunded expenses
    When I open it for the first time
    Then every expense is listed and a "Hide refunded" button is offered

  Scenario: Hiding removes only fully refunded expenses
    Given "Spiti" has a fully refunded "Winter gloves", a part refunded "Sweater",
      a "Snow shoes" refund pending and a normal "Parking"
    When I tap "Hide refunded"
    Then "Winter gloves" is not listed
    And "Sweater", "Snow shoes" and "Parking" are listed
    And the button reads "Show refunded (1)"
    And My expenses, Total, Net cost so far and the main ledger amount are unchanged

  Scenario: The choice is remembered for every trip
    Given I tapped "Hide refunded" on "Spiti"
    When I open "Lakshwadeep", or restart the app and open any trip
    Then fully refunded entries are still hidden

  Scenario: The same button hides refunded rows on the Plan list
    Given a plan with a fully refunded "Flights - agatti to goa" with a travel leg
    When I tap "Hide refunded"
    Then the item and its leg are not listed
    And Planned and Still to pay are unchanged

  Scenario: Only the refunded part of a plan item is hidden
    Given "Resort" has a fully refunded "Advance" and an unpaid "Balance"
    When refunded entries are hidden
    Then "Resort" and "Balance" are listed and "Advance" is not

  Scenario: No button when nothing is refunded
    Given a trip with no fully refunded entry
    Then no "Hide refunded" button is shown, whatever the remembered choice

  Scenario: A trip where everything is refunded says so
    Given every expense of a trip is fully refunded and refunded entries are hidden
    Then the list says that all entries are refunded and offers "Show refunded"
