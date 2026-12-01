@javascript
Feature: Predict with a floating directional pad
  Background:
    Given a creator "PadCreator" exists
    And I am signed in as "padfan"

  @desktop
  Scenario: The circle follows a drag and returns when cancelled
    Given "PadCreator" posted a playable prediction with 3 outcomes
    When I open the feed and keep it open
    And I drag the prediction circle upward without releasing
    Then the prediction circle should follow my drag
    When I cancel the circle drag
    Then the prediction circle should return without placing a bet
    And "padfan" should have 1,000 credits

  @desktop
  Scenario Outline: Returning a drag to the center preserves the stake
    Given "PadCreator" posted a playable prediction with <count> outcomes
    When I open the feed and keep it open
    And I drag the prediction circle upward without releasing
    And I return the prediction circle to the center and release
    Then the prediction circle should return without placing a bet
    And the bet button on "Which way does it go?" should show a stake of 10
    And "padfan" should have 1,000 credits
    When I tap the prediction circle
    Then the bet button on "Which way does it go?" should show a stake of 11

    Examples:
      | count |
      | 3     |
      | 4     |

  @desktop
  Scenario Outline: Flicking among three and four floating outcomes
    Given "PadCreator" posted a playable prediction with <count> outcomes
    When I open the feed and keep it open
    And I flick the bet button toward "<pick>" on "Which way does it go?"
    Then the card for "Which way does it go?" should show my pending bet of 10 credits on "<pick>"
    And "padfan" should have 990 credits

    Examples:
      | count | pick    |
      | 3     | Up      |
      | 3     | Right   |
      | 4     | Upper L |
      | 4     | Lower R |
