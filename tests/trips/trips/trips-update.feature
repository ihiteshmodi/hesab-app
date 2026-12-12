Feature: Trips update, December 2026
  As someone who plans and pays for trips
  I want to see what is still to pay, fix amounts, search quickly and pay with the right card
  So that the trip, the card bills and the reports all tell the truth

  Background:
    Given the home currency is INR

  # F1 Still to pay

  Scenario: Still to pay is what the plan has not paid yet
    Given a started trip "Spiti Trip" with plan items "Group trip" 38,849 in parts 10,000 and 28,849 and "Train" 6,477
    And "Train" is paid
    Then the Trips list shows still to pay 38,849

  Scenario: Nothing paid means everything is still to pay
    Given a started trip with one plan item of 45,000 and nothing paid
    Then still to pay is 45,000

  Scenario: Everything paid shows zero
    Given a started trip whose only plan item is paid
    Then still to pay is 0

  Scenario: A trip with no plan shows no still to pay
    Given a started trip with no plan items
    Then the Trips list shows only net cost so far

  Scenario: A trip still in planning keeps showing planned
    Given a trip in planning with plan items totalling 45,000
    Then the Trips list shows planned 45,000

  # F2 Edit the amount

  Scenario: An equal split follows the new amount
    Given "Fuel" 3,000 split equally between Me and Nisho
    When I change the amount to 3,600 and save
    Then the shares are 1,800 and 1,800

  Scenario: A custom split rescales in the same proportions
    Given "Dinner" 3,000 split Me 2,000 and Nisho 1,000
    When I change the amount to 3,600 and save
    Then the shares are 2,400 and 1,200

  Scenario: Shares always add up to the amount
    Given "Snacks" 100 split Me 50 and Nisho 50
    When I change the amount to 101 and save
    Then the shares add up to 101

  Scenario: A refused save shows its message at the top of the form
    Given I am editing an expense
    When I clear the title and save
    Then the message is shown at the top of the form

  # F3 Search stays smooth

  Scenario: Search shows the first 50 matches but totals all of them
    Given 120 expenses that match "a"
    When I search for "a"
    Then 50 results are shown with "Show more"
    And the total counts all 120

  Scenario: Show more reveals the next results
    Given 120 expenses that match "a"
    When I tap "Show more"
    Then 100 results are shown

  Scenario: Typing waits for a pause before searching
    When I type "a", "ab", "abc" within a quarter of a second
    Then only one search runs, for "abc"

  # F4 Card bills read trip expenses

  Scenario: A trip expense is paid with a chosen card
    Given a trip whose payment is UPI
    When I add "Tent" 4,000 paid with card "UniCard"
    Then the UniCard bill includes 4,000 on the day it was spent
    And the UPI bill does not

  Scenario: The trip keeps one line on Activity
    Given "Spiti Trip" has expenses on UniCard and on UPI
    Then Activity shows one "Spiti Trip expenses" line for the trip's bank and card money

  Scenario: Card bills follow each expense's own date
    Given UniCard closes on the 8th
    And I spent 3,000 on 5 Dec, 5,000 on 7 Dec and 2,000 on 11 Dec on a trip with UniCard
    Then the bill closing 8 Dec has 8,000 and the next bill has 2,000

  Scenario: The trip's single line is not counted twice on a card bill
    Given a trip expense of 4,000 on UniCard and the trip's single line of 4,000
    Then the UniCard bill shows 4,000, not 8,000

  Scenario: A refund goes back to the card it was paid with
    Given "Tent" 4,000 paid with UniCard and marked refundable
    When I record 4,000 received
    Then the UniCard bill drops by 4,000

  Scenario: Existing expenses keep the trip's payment method
    Given an expense saved before this update on a trip paid with UPI
    Then it is paid with UPI until I edit it

  # F5 Shop and Spent for

  Scenario: A trip expense has a shop and a person it was for
    When I add "Saree" 2,500 with Shop "Nisha Chemist" and Spent for "Nishita Didi"
    Then the Nishita Didi report shows 2,500 from the trip
    And the trip still has one entry

  Scenario: Picking a known shop fills category and payment from last use
    Given I bought at "Monginis" before, in category "Food" paid with "UniCard"
    When I pick "Monginis" on a trip expense
    Then category "Food" and payment "UniCard" are filled in and can be changed

  Scenario: Reports by shop count a trip expense once
    Given a trip expense of 2,500 at "Nisha Chemist"
    Then the report by shop shows 2,500 for "Nisha Chemist" and the trip's single line is not added again
