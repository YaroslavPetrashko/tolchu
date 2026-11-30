Feature: Post a market from a clip
  As a creator who films exciting moments
  I want to turn a clip into a "what happens next?" market
  So that my viewers can bet on it and I earn a share of the fee

  Background:
    Given I am signed in as "StuntLab"
    And I am on my studio
    When I follow "New market"

  Scenario: Publishing a market
    When I upload the clip "clip.mp4"
    And I fill in the market form with:
      | Question  | Will she stick the landing? |
      | Outcome 1 | Sticks it                   |
      | Outcome 2 | Wipes out                   |
      | Outcome 3 | Bails before takeoff        |
    And I mark outcome 1 as what happens
    And I press "Post"
    Then I should see "Your market is live! Betting closes 10 minutes from now."
    And my studio should list "Will she stick the landing?" as "Live"
    And the feed should include "Will she stick the landing?" with outcomes "Sticks it, Wipes out, Bails before takeoff"

  Scenario: A market needs at least two outcomes
    When I fill in the market form with:
      | Question  | Will she stick the landing?      |
      | Outcome 1 | Sticks it                        |
    And I press "Post"
    Then I should see "Outcomes must have between 2 and 4 options (you have 1)"

  Scenario: A market needs a clip
    When I fill in the market form with:
      | Question  | Will she stick the landing? |
      | Outcome 1 | Sticks it                   |
      | Outcome 2 | Wipes out                   |
    And I mark outcome 1 as what happens
    And I press "Post"
    Then I should see "Clip can't be blank"

  Scenario: Outcomes have to be different from each other
    When I fill in the market form with:
      | Question  | Will she stick the landing?      |
      | Outcome 1 | Sticks it                        |
      | Outcome 2 | sticks it                        |
    And I press "Post"
    Then I should see "Outcomes must all be different"

  Scenario: A market needs a question
    When I fill in the market form with:
      | Outcome 1 | Sticks it                        |
      | Outcome 2 | Wipes out                        |
    And I press "Post"
    Then I should see "Question can't be blank"
