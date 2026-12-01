Feature: Continue the clip feed
  As someone browsing more than one screen of predictions
  I want to load the next clips without losing my place
  So that every clip stays reachable

  Scenario: The continuation link works without JavaScript
    Given there are 13 distinct continuation clips
    When I go to the feed
    Then the feed should contain 12 continuation clips
    When I follow "Load more clips"
    Then the feed should contain 1 continuation clip
    And I should see "Continuation clip 13?"

  @javascript
  Scenario: Loading more appends clips and keeps the existing cards
    Given there are 13 distinct continuation clips
    When I go to the feed
    Then the feed should contain 12 continuation clips
    When I follow "Load more clips"
    Then the feed should contain 13 continuation clips
    And each continuation clip should appear only once

  @javascript
  Scenario: An expired continuation offers a full feed reload
    Given there are 13 distinct continuation clips
    When I go to the feed
    And the feed continuation link expires
    And I follow "Load more clips"
    Then I should see "This feed link expired or is invalid."
    When I follow "Reload feed"
    Then the feed should contain 12 continuation clips
    And I should see "Load more clips"

  @javascript
  Scenario Outline: Continuation refreshes wallet budgets without changing an invalid draft
    Given I am signed in as "continuationfan"
    And my wallet becomes <before> credits outside the continuation feed
    And there are 13 distinct continuation clips
    When I go to the feed
    And I leave an invalid stake draft in the first continuation clip
    And my wallet becomes <after> credits outside the continuation feed
    And I follow "Load more clips"
    Then the feed should contain 13 continuation clips
    And the latest wallet should budget all 13 continuation clips at <after> credits
    And the first continuation clip should retain its invalid draft

    Examples:
      | before | after |
      | 20     | 37    |
      | 80     | 0     |
