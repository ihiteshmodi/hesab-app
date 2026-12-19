Feature: Withdraw and deposit cash
  As someone who moves money between the bank and a wallet
  I want to record a withdrawal or a deposit from Cash in hand
  So that cash in hand and what is left in the bank are both right

  # Withdraw cash is the existing "Cash Withdrawal, kept as cash in hand" expense, started from Cash in hand.
  # Deposit cash is its own entry: not income and not an expense.

  Background:
    Given today is 2026-10-30
    And cash in hand shows 0
    And "Left to spend" shows 20,000

  Scenario: Priya withdraws cash from the Cash in hand screen
    When she taps "Withdraw cash" and enters 5,000
    Then cash in hand shows 5,000 with a "Cash withdrawn" line of +5,000
    And "Left to spend" shows 15,000
    And Activity lists a "Cash Withdrawal" expense of 5,000

  Scenario: Priya deposits spare cash into the bank
    Given she holds 5,000 in cash and "Left to spend" shows 15,000
    When she taps "Deposit cash" and enters 2,000
    Then cash in hand shows 3,000 with a "Cash deposited" line of -2,000
    And "Left to spend" shows 17,000

  Scenario: A deposit is not income and not spending
    Given Priya deposited 2,000
    When she opens Activity and Reports
    Then income and "Spent this month" do not include the 2,000

  Scenario: A deposit can be changed or deleted
    Given Priya deposited 2,000
    When she deletes the deposit
    Then cash in hand rises by 2,000 and "Left to spend" falls by 2,000

  Scenario: A deposit larger than the cash held still saves, with a warning
    Given she holds 1,000 in cash
    When she deposits 1,500
    Then cash in hand shows -500
    And she sees "You have spent 500 more cash than you have recorded."

  Scenario Outline: An amount must be above zero
    When Priya tries to <action> with <amount>
    Then she sees "Enter an amount above 0"

    Examples:
      | action        | amount |
      | withdraw cash | 0      |
      | deposit cash  | 0      |
      | deposit cash  | empty  |
