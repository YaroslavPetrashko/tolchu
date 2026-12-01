Feature: Creator earnings
  As a creator
  I want to see rewards credited by my markets
  So that I can tell what I earned from the house fee

  Scenario: Settled rewards appear in my earnings total and on their market
    Given I am signed in as "StuntLab"
    And I posted "Will this earn a reward?" with outcomes "Lands" and "Bails"
    And "alice" has predicted "Lands" with 100 credits on "Will this earn a reward?"
    And "bob" has predicted "Bails" with 100 credits on "Will this earn a reward?"
    And "Will this earn a reward?" has been settled as "Lands"
    When I go to my studio
    Then my creator earnings total should be 5 credits
    And my studio should show a reward of 5 credits for "Will this earn a reward?"
    And I should see "Rewards already credited to your wallet"

  Scenario: A new creator has no rewards yet
    Given I am signed in as "NewCreator"
    When I go to my studio
    Then my creator earnings total should be 0 credits
    And I should see "No creator rewards yet"
