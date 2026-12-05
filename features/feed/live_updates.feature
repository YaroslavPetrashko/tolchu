@javascript
Feature: Public market changes reach every open viewer
  As a bettor or guest watching a clip
  I want fresh pools and results without losing my draft
  So that I can predict with current information and see my own outcome

  Scenario: Another bettor changes the pool without changing my input or sharing private state
    Given two signed-in viewers and a guest are watching a live clip
    When the first live viewer drafts an invalid stake
    And the second live viewer predicts "Yes" for 20 credits
    Then every live viewer should see a pool of 20 credits
    And the first live viewer should keep the invalid draft and focus
    And each live viewer should see only their own prediction controls

  Scenario: Early locks and results reach bettors and guests with personal payouts
    Given two signed-in viewers and a guest are watching a live clip
    When the first live viewer predicts "Yes" for 10 credits
    And the second live viewer predicts "No" for 20 credits
    And the creator locks the watched live clip
    Then every live viewer should see betting locked
    When the creator resolves the watched live clip as "Yes"
    Then the first live viewer should see a won prediction and their current balance
    And the second live viewer should see a lost prediction and their current balance
    And the live guest should get a practice round without any private balance, pick or result

  Scenario: Cancellation updates both bettors' refunds
    Given two signed-in viewers and a guest are watching a live clip
    When the first live viewer predicts "Yes" for 10 credits
    And the second live viewer predicts "No" for 20 credits
    And the creator cancels the watched live clip
    Then both live bettors should see refunded predictions and their current balances
    And the live guest should see a cancelled clip without any private balance or pick

  Scenario: A reconnect catches up on updates missed while disconnected
    Given two signed-in viewers and a guest are watching a live clip
    When the second live viewer disconnects from market updates
    And the first live viewer predicts "Yes" for 10 credits
    And the second live viewer reconnects to market updates
    Then every live viewer should see a pool of 10 credits

  Scenario: A delayed open-card response cannot undo an early lock
    Given two signed-in viewers and a guest are watching a live clip
    When the first live viewer holds an old live-card response
    And the creator locks the watched live clip
    And the first live viewer releases the old live-card response
    Then every live viewer should see betting locked
    And the first live viewer should have made only two live-card requests

  Scenario: Failed live refreshes stop and offer a usable retry
    Given two signed-in viewers and a guest are watching a live clip
    When live-card requests fail for the first live viewer
    And the second live viewer predicts "Yes" for 20 credits
    Then the first live viewer should get a live-update retry after three attempts
    When live-card requests recover and the first live viewer retries
    Then every live viewer should see a pool of 20 credits
