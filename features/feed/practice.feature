@javascript
Feature: Practice on clips that already have a result
  As someone scrolling past a clip whose betting has closed
  I want to make a free pick and see if I was right
  So that I can practice and have fun without risking credits

  Background:
    Given a creator "StuntLab" exists
    And "StuntLab" posted a playable clip "Will he land the kickflip?" with outcomes "Lands it" and "Bails" that freezes at 1.0 second
    And "alice" has predicted "Lands it" with 60 credits on "Will he land the kickflip?"
    And "bob" has predicted "Bails" with 40 credits on "Will he land the kickflip?"
    And "Will he land the kickflip?" has been settled as "Lands it"

  Scenario: A guest calls a settled clip right
    When I open the feed and keep it open
    Then "Will he land the kickflip?" should be a practice round with the result hidden
    And the clip for "Will he land the kickflip?" should loop back at 1.0 second
    When I pick "Lands it" on "Will he land the kickflip?" and press Enter on the bet button
    Then my practice pick "Lands it" on "Will he land the kickflip?" should read "Called it"
    And the clip for "Will he land the kickflip?" should loop back after its ending
    And the page should not have reloaded

  Scenario: A missed practice pick costs a signed-in fan nothing
    Given I am signed in as "fan"
    When I open the feed and keep it open
    Then "Will he land the kickflip?" should be a practice round with the result hidden
    When I flick the bet button toward "Bails" on "Will he land the kickflip?"
    Then my practice pick "Bails" on "Will he land the kickflip?" should read "Missed"
    And "fan" should have 1,000 credits
    And "Will he land the kickflip?" should still have 2 predictions and 100 credits in the pool

  Scenario: A fan who really bet sees their result instead of a practice round
    Given I am signed in as "alice"
    When I go to the feed
    Then "Will he land the kickflip?" should not be a practice round

  Scenario: A locked clip takes a practice pick that waits for the result and never pays
    Given "StuntLab" posted a playable clip "Does the board flip?" with outcomes "Flips" and "Slides" that freezes at 1.0 second
    And "alice" has predicted "Flips" with 60 credits on "Does the board flip?"
    And betting has closed on "Does the board flip?"
    And I am signed in as "fan"
    When I open the feed and keep it open
    Then "Does the board flip?" should not take bets
    When I pick "Flips" on "Does the board flip?" and press Enter on the bet button
    Then my practice pick "Flips" on "Does the board flip?" should read "Pending"
    And the clip for "Does the board flip?" should loop back at 1.0 second
    When "Does the board flip?" is settled as "Flips"
    And I reload the practice card for "Does the board flip?"
    Then my practice pick "Flips" on "Does the board flip?" should read "Called it"
    And "fan" should have 1,000 credits
    And "Does the board flip?" should still have 1 predictions and 60 credits in the pool
