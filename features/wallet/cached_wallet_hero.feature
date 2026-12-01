@javascript
Feature: Keep the wallet page balance current on return
  As a fan returning to my wallet
  I want the page balance and menu to show the same accepted wallet snapshot
  So that cached navigation does not show credits I have already spent

  Background:
    Given a creator "HeroCreator" exists
    And "HeroCreator" posted a playable clip "Wallet hero clip?" with outcomes "Yes" and "No" that freezes at 1.0 second
    And I am signed in as "HeroFan"
    And my balance is 50 credits

  Scenario Outline: Returning to the wallet reconciles its cached balance before rendering
    When I leave the wallet for the feed through Turbo
    And my wallet changes to <amount> credits through "Wallet hero clip?"
    And I return to the cached wallet page
    Then every restored wallet hero should show <amount> credits before rendering
    And the wallet page and menu should show <amount> credits

    Examples:
      | amount |
      | 30     |
      | 70     |

  Scenario: A new login starts its own wallet page balance
    When I leave the wallet for the feed through Turbo
    And my wallet changes to 30 credits through "Wallet hero clip?"
    And I sign in as the next wallet hero viewer
    Then the wallet page and menu should show 7 credits
