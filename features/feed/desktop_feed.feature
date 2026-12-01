@javascript
Feature: Watch the feed on a computer
  As a fan on a laptop
  I want the video beside its question and prediction controls
  So that the clip stays clear and the controls use the space on my computer

  Background:
    Given a creator "StuntLab" exists
    And "StuntLab" posted a playable clip "Will he land the kickflip?" with outcomes "Lands it" and "Bails" that freezes at 1.0 second

  @desktop
  Scenario: The prediction panel sits beside the video
    Given I am signed in as "fan"
    When I open the feed and keep it open
    Then the clip for "Will he land the kickflip?" should fit within the feed viewport
    And the bet pad for "Will he land the kickflip?" should sit beside its clip without overlapping it
    And the empty session should not show a net result

  @desktop
  Scenario: The question and creator sit beside the clip
    Given I am signed in as "fan"
    When I open the feed and keep it open
    Then the question "Will he land the kickflip?" should sit beside its clip above the prediction panel
    And the feed should credit "Will he land the kickflip?" to "@StuntLab asks" beside the question
    And my balance should remain in the floating navigation

  @desktop
  Scenario: Only videos scroll while the prediction panel fades between clips
    Given "StuntLab" posted a playable clip "Does the board flip?" with outcomes "Flips" and "Slides" that freezes at 1.0 second
    When I open the feed and keep it open
    Then the prediction panel should stay anchored and fade between clips

  @desktop
  Scenario: Reduced motion disables the ambient backdrop
    When I open the feed and keep it open
    Then reduced motion should disable caption animation and the ambient backdrop

  @desktop
  Scenario: A question at the length limit still fits
    Given "StuntLab" posted a playable clip with a 140-character question
    And I am signed in as "fan"
    When I open the feed and keep it open
    Then the 140-character question should be shown in full, clear of its clip

  @desktop
  Scenario: Desktop navigation is visible without hover
    Given I am signed in as "fan"
    When I open the feed and keep it open
    Then the app navigation should show "Watch", "Create" and "Studio" in a left rail
    When I open Wallet through the navigation balance
    Then I should be on my wallet

  @desktop
  Scenario: Account holds secondary actions
    Given I am signed in as "fan"
    When I open the feed and keep it open
    And I open the account menu
    Then the account menu should offer "How it works" and "Sign out"
    When I press Escape
    Then the account menu should be closed

  @desktop
  Scenario: Navigation is consistent outside the feed
    Given I am signed in as "fan"
    When I open the feed and keep it open
    And I follow "Studio" in the app navigation
    Then the app navigation should show "Watch", "Create" and "Studio" in a left rail
    And "Studio" should be the active app destination

  @desktop
  Scenario: Stepping to the next clip with the arrow buttons
    Given "StuntLab" posted a playable clip "Does the board flip?" with outcomes "Flips" and "Slides" that freezes at 1.0 second
    When I go to the feed
    And I step to the next clip
    Then the second clip should fill the feed

  @desktop
  Scenario Outline: Scrolling around the video advances the feed
    Given "StuntLab" posted a playable clip "Does the board flip?" with outcomes "Flips" and "Slides" that freezes at 1.0 second
    When I open the feed and keep it open
    And I scroll down over the <area>
    Then the second clip should fill the feed
    And the desktop feed should use native page scrolling

    Examples:
      | area              |
      | left feed margin  |
      | right feed margin |
      | question panel    |
      | prediction panel  |
      | video             |

  @desktop
  Scenario: Hovering a session marker shows which clip it goes back to
    Given I am signed in as "fan"
    When I open the feed and keep it open
    And I flick the bet button toward "Lands it" on "Will he land the kickflip?"
    Then the card for "Will he land the kickflip?" should show my pending bet of 10 credits on "Lands it"
    And the session marker should keep its clip's details out of sight
    When I hover the session marker
    Then a card under the session bar should say "Pending", "Will he land the kickflip?" and "Your pick: Lands it · ◎ 10"

  Scenario: Mobile uses labeled icon tabs below the prediction controls
    Given I am signed in as "fan"
    When I open the feed and keep it open
    Then the navigation should not cover any control on "Will he land the kickflip?"
    When I tap the mobile menu handle
    Then the app navigation should show labeled icon tabs at the bottom
