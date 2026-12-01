@javascript
Feature: Simple video playback controls
  Background:
    Given a creator "StuntLab" exists
    And "StuntLab" posted a playable clip "Will the trick land?" with outcomes "Yes" and "No" that freezes at 1.0 second

  Scenario: The playback surface replays the setup without revealing the ending
    When I go to the feed
    Then the clip for "Will the trick land?" should freeze at 1.0 second
    And the clip "Will the trick land?" should have one integrated replay control
    When I replay the clip for "Will the trick land?"
    Then the clip for "Will the trick land?" should freeze at 1.0 second

  Scenario: A deliberate pause survives scrolling away and back
    Given "StuntLab" posted a playable clip "Another trick?" with outcomes "Yes" and "No" that freezes at 1.0 second
    When I go to the feed
    Then the clip for "Will the trick land?" should freeze at 1.0 second
    When I replay and immediately pause "Will the trick land?"
    And I scroll from "Will the trick land?" to "Another trick?" and back
    Then the clip "Will the trick land?" should remain deliberately paused

  Scenario: Sound toggles independently from playback
    When I go to the feed
    Then the clip for "Will the trick land?" should freeze at 1.0 second
    When I toggle sound for "Will the trick land?"
    Then the clip "Will the trick land?" should be unmuted and frozen

  Scenario: The same playback surface replays a revealed ending
    Given "Will the trick land?" has been settled as "Yes"
    When I go to the feed
    Then the clip for "Will the trick land?" should play through to the end
    And the clip "Will the trick land?" should have one integrated replay control
    When I replay the clip for "Will the trick land?"
    Then the clip for "Will the trick land?" should play through to the end

  Scenario: Pause feedback fades while the pointer stays on the video
    Given "Will the trick land?" has been settled as "Yes"
    When I go to the feed
    Then the pause indicator for "Will the trick land?" should fade while still hovered
    And the clip "Will the trick land?" should have no playback text overlay

  Scenario: Paused feedback fades and pointer movement does not reveal it
    When I go to the feed
    Then the clip for "Will the trick land?" should freeze at 1.0 second
    When I replay and immediately pause "Will the trick land?"
    Then the paused indicator for "Will the trick land?" should fade and ignore pointer movement
