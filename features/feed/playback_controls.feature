@javascript
Feature: Simple video playback controls
  Background:
    Given a creator "StuntLab" exists
    And "StuntLab" posted a playable clip "Will the trick land?" with outcomes "Yes" and "No" that freezes at 1.0 second

  Scenario: The setup loops on its own without revealing the ending
    When I go to the feed
    Then the clip for "Will the trick land?" should loop back at 1.0 second
    And the clip "Will the trick land?" should keep playing with no replay control
    And the clip for "Will the trick land?" should keep looping without showing past 1.0 second

  Scenario: A deliberate pause survives scrolling away and back
    Given "StuntLab" posted a playable clip "Another trick?" with outcomes "Yes" and "No" that freezes at 1.0 second
    When I go to the feed
    And I pause the clip "Will the trick land?"
    And I scroll from "Will the trick land?" to "Another trick?" and back
    Then the clip "Will the trick land?" should remain deliberately paused

  Scenario: Sound toggles independently from playback
    When I go to the feed
    Then the clip for "Will the trick land?" should loop back at 1.0 second
    When I toggle sound for "Will the trick land?"
    Then the clip "Will the trick land?" should be unmuted and still playing

  Scenario: A revealed ending loops without flashing the playback control
    Given "Will the trick land?" has been settled as "Yes"
    And I am signed in as "StuntLab"
    When I go to the feed
    Then the clip for "Will the trick land?" should loop back after its ending
    And the clip "Will the trick land?" should keep playing with no replay control
    And the playback indicator for "Will the trick land?" should stay hidden through the next loop

  Scenario: Pause feedback fades while the pointer stays on the video
    Given "Will the trick land?" has been settled as "Yes"
    When I go to the feed
    Then the pause indicator for "Will the trick land?" should fade while still hovered
    And the clip "Will the trick land?" should have no playback text overlay

  Scenario: Paused feedback fades and pointer movement does not reveal it
    When I go to the feed
    And I pause the clip "Will the trick land?"
    Then the paused indicator for "Will the trick land?" should fade and ignore pointer movement
