Feature: Trip cash in several currencies
  As someone carrying cash on a foreign trip
  I want to record each withdrawal and exchange with the amounts I actually saw
  So that I know what cash I hold in each currency and what it really cost me in rupees

  # Foreign trips only. A home-currency trip uses the main Cash in hand and its Withdraw and Deposit buttons.
  # One pocket per currency. The trip-currency pocket is the one expenses are paid from and refunds return to.
  # I type every amount; nothing is calculated for me.

  Background:
    Given today is 2026-10-30
    And an open trip "Bali trip" in IDR at 0.0053 with no cash recorded

  Scenario: Priya withdraws USD in India before the trip
    When she records a withdrawal on "Bali trip": paid 83,000 rupees, got USD 1,000
    Then "Bali trip" shows a USD pocket of 1,000 and an IDR pocket of 0
    And the trip's main ledger entry is 83,000
    And "Left to spend" falls by 83,000

  Scenario: Priya withdraws the trip currency directly
    When she records a withdrawal: paid 5,300 rupees, got IDR 1,000,000
    Then Trip cash in IDR shows 1,000,000 with a "Cash withdrawn" line of +IDR 1,000,000
    And the trip's main ledger entry is 5,300

  Scenario: Priya exchanges USD into the local currency in Bali
    Given a USD pocket of 1,000 that cost 83,000 rupees
    When she exchanges: gave USD 500, got IDR 7,500,000
    Then the USD pocket shows 500 and the IDR pocket shows 7,500,000
    And the trip's main ledger entry does not change
    And "Left to spend" does not change

  Scenario Outline: The same exchange works in any currency pair
    Given a <from> pocket of <held>
    When she exchanges: gave <from> <gave>, got <to> <got>
    Then the <from> pocket shows <left> and the <to> pocket shows <got>

    Examples:
      | from | held  | gave | to  | got        | left |
      | USD  | 1,000 | 500  | IDR | 7,500,000  | 500  |
      | USD  | 800   | 800  | VND | 20,000,000 | 0    |

  Scenario: An exchange cannot give more than the pocket holds
    Given a USD pocket of 500
    When she tries to exchange USD 600 for IDR 9,000,000
    Then she sees "You only hold USD 500"
    And nothing changes

  Scenario: A cash expense is paid from the trip-currency pocket and valued at what that cash cost
    Given the IDR pocket holds 7,500,000 that came from USD 500 which cost 41,500 rupees
    When she pays IDR 450,000 in cash for "Dinner"
    Then the IDR pocket shows 7,050,000
    And "Dinner" costs 2,490 rupees in the trip totals
    And the trip's main ledger entry does not change

  Scenario: Cash with no recorded cost is valued at the trip rate
    Given Priya typed her cash in with "Set Cash" as IDR 1,000,000
    When she pays IDR 400,000 in cash for "Taxi"
    Then "Taxi" costs 2,120 rupees in the trip totals

  Scenario: A card expense is not valued at the cost of cash
    Given the IDR pocket holds cash that cost 0.0053 rupees per rupiah on average
    When she pays IDR 450,000 by card for "Hotel" and the trip rate is 0.0055
    Then "Hotel" costs 2,475 rupees until she enters what the card really charged
    When she enters that the card charged 2,520 rupees
    Then "Hotel" costs 2,520 rupees

  Scenario: A cash refund returns to the trip-currency pocket
    Given a settled IDR 400,000 cash expense with IDR 200,000 received
    Then the IDR pocket includes a "Refund received" line of +IDR 200,000

  Scenario: Deleting a withdrawal removes the cash and the rupees it counted
    Given a withdrawal of USD 1,000 for 83,000 rupees
    When Priya deletes it
    Then the USD pocket shows 0 and the trip's main ledger entry falls by 83,000

  Scenario: A home-currency trip has no pockets
    Given an open trip "Goa weekend" in the home currency
    When Priya opens its cash
    Then she sees "This trip is in your home currency, so it uses your main Cash in Hand."

  Scenario Outline: Amounts must be above zero
    When Priya tries to record a <entry> with <field> of 0
    Then she sees "Enter an amount above 0"

    Examples:
      | entry      | field          |
      | withdrawal | rupees paid    |
      | withdrawal | cash received  |
      | exchange   | amount given   |
      | exchange   | amount got     |
