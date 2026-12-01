@javascript @mobile_account_focus
Feature: Dismiss nested mobile menus with the keyboard
  Background:
    Given I am signed in as "fan"
    And I use a phone-sized navigation window
    When I go to the feed

  Scenario: Escape dismisses Account before the mobile navigation
    When I open the mobile navigation with Enter
    And I open Account with Enter
    And I send Escape to the focused navigation control
    Then Account should close with focus on its mobile navigation button
    When I send Escape to the focused navigation control
    Then the mobile navigation should be collapsed
    And the mobile menu handle should have keyboard focus

  Scenario: Escape dismisses mobile navigation without Account
    When I open the mobile navigation with Enter
    And I send Escape to the focused navigation control
    Then the mobile navigation should be collapsed
    And the mobile menu handle should have keyboard focus
