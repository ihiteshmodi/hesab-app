Feature: Move a sub-category to another category
  As someone whose categories have overlapping sub-categories
  I want to move a sub-category under another category, with everything filed under it
  So that each kind of spending lives in one place

  # Category names are stored on expenses, bills, trips, trip expenses and trip plan items.
  # Moving, renaming, merging and deleting must treat all five the same way.
  # Moving changes past entries too, changes no amount, and cannot be undone.

  Scenario: Moving into a category that has the same sub-category combines them
    Given "Lifestyle" / "Clothing" has 38 expenses of 35,186.79 and 3 trip expenses
    And "Personal" / "Clothing" has 6 trip expenses
    When I move "Lifestyle" / "Clothing" to "Personal"
    Then all 38 expenses and 9 trip expenses are under "Personal" / "Clothing"
    And "Lifestyle" has no "Clothing" and "Personal" has exactly one
    And past month reports show that spending under "Personal"
    And every amount and "Left to spend" are unchanged

  Scenario: Moving into a category without that sub-category keeps the name
    Given "Personal" has no "Rented Clothing & Accesories"
    When I move "Lifestyle" / "Rented Clothing & Accesories" to "Personal"
    Then it is listed under "Personal" and its entries follow

  Scenario: Bills, trips and plan items move too
    Given a bill, a trip and a trip plan item filed under "Lifestyle" / "Clothing"
    When I move it to "Personal"
    Then all of them show "Personal" / "Clothing"

  Scenario: Names that differ only in capitals are combined
    Given "Personal" already has "clothing"
    When I move "Lifestyle" / "Clothing" to "Personal"
    Then the entries use the spelling "clothing"

  Scenario: I am told what will change before it happens
    When I choose "Move to category…" on "Lifestyle" / "Clothing" and pick "Personal"
    Then I see how many expenses (with their total), bills, trip entries and plan items will move
    And that "Personal" already has "Clothing" so the two will be combined
    And that this cannot be undone

  Scenario: Cancelling changes nothing
    When I cancel that confirmation
    Then every entry and both "Clothing" sub-categories stay as they were

  Scenario: The current category is not offered
    When I choose "Move to category…" on "Lifestyle" / "Clothing"
    Then every other category is offered and "Lifestyle" is not

  # --- Renaming and merging reach trips as well ---

  Scenario: Renaming a category or sub-category updates trips too
    Given trip expenses, plan items and a trip under "Lifestyle" / "Vacation"
    When I rename "Vacation" to "Holidays", then "Lifestyle" to "Leisure"
    Then they all show "Leisure" / "Holidays"

  Scenario: Merging two sub-categories updates trips too
    Given trip expenses under "Transport" / "Cab"
    When I merge "Cab" into "Ride share"
    Then they show "Ride share"

  # --- Delete is refused while anything uses the name ---

  Scenario Outline: A category used only by bills or trips cannot be deleted
    Given no expense uses "Lifestyle" / "Clothing" but one <user> does
    When I try to delete "Clothing"
    Then I see "1 entry uses Clothing. Move them to another sub-category first."
    And nothing is deleted

    Examples:
      | user           |
      | bill           |
      | trip           |
      | trip expense   |
      | trip plan item |
