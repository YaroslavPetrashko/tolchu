@javascript
Feature: Keep the newest wallet balance across clip updates
  As a fan with several clips open
  I want delayed updates to preserve my newest wallet balance
  So that the menu and betting limits agree with the credits I can spend

  Background:
    Given a creator "WalletCreator" exists
    And "WalletCreator" posted a playable clip "First wallet clip?" with outcomes "Yes" and "No" that freezes at 1.0 second
    And "WalletCreator" posted a playable clip "Second wallet clip?" with outcomes "Yes" and "No" that freezes at 1.0 second
    And I am signed in as "walletfan"

  Scenario Outline: An older card reply cannot undo a newer wallet update
    Given my balance is <initial> credits
    When I open the wallet ordering feed
    And I hold the card reply for "First wallet clip?"
    And my wallet changes to <latest> credits through "Second wallet clip?"
    And I release the held wallet reply
    Then the balance in my menu should have updated to <latest> credits
    And both wallet clip pads should allow at most <latest> credits

    Examples:
      | initial | latest |
      | 0       | 50     |
      | 50      | 0      |

  Scenario: A queued wallet render checks the balance at render time
    Given my balance is 0 credits
    When I open the wallet ordering feed
    And I queue the wallet render for "First wallet clip?"
    And my wallet changes to 50 credits through "Second wallet clip?"
    And I release the queued wallet render
    Then the balance in my menu should have updated to 50 credits
    And both wallet clip pads should allow at most 50 credits

  Scenario: A restored wallet node keeps the latest observed credits
    Given my balance is 0 credits
    When I open the wallet ordering feed
    And I save the wallet node before its update
    And my wallet changes to 50 credits through "Second wallet clip?"
    And I restore the saved wallet node
    Then the balance in my menu should have updated to 50 credits
    And both wallet clip pads should allow at most 50 credits

  Scenario: Returning through Turbo restores the newest credits before pads connect
    Given my balance is 0 credits
    When I open the wallet ordering feed
    And I queue the wallet render for "First wallet clip?"
    And I leave the feed through Turbo navigation
    And my wallet changes to 50 credits through "Second wallet clip?"
    And I return to the cached wallet feed
    Then the restored wallet pages should all show 50 credits before rendering
    When I release the queued wallet render
    Then the balance in my menu should have updated to 50 credits
    And both wallet clip pads should allow at most 50 credits

  Scenario: A reply from a previous login cannot replace another viewer's wallet
    Given my balance is 0 credits
    When I open the wallet ordering feed
    And I hold the card reply for "First wallet clip?"
    And I sign in as another wallet viewer
    And I release the held wallet reply
    Then the balance in my menu should have updated to 1,000 credits
    And both wallet clip pads should allow at most 100 credits
