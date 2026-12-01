@javascript
Feature: Compose a prediction beside the clip
  Background:
    Given I am signed in as "StuntLab"
    When I go to the new market page
    And I dismiss composer notifications

  Scenario: Choose a local video and publish it
    When I choose a local composer video
    Then the local composer video should be ready
    When I scrub the composer clip to 1.2 seconds
    And I fill in the market form with:
      | Question  | Will the uploaded clip land? |
      | Outcome 1 | Yes                         |
      | Outcome 2 | No                          |
    And I seal outcome 1 as the answer
    And I press "Publish market"
    Then I should see "Your market is live!"
    And my studio should list "Will the uploaded clip land?" as "Live"

  Scenario: Drop a video onto the preview
    When I drop a local video onto the composer
    Then the local composer video should be ready
    When I scrub the composer clip to 1.2 seconds
    Then the composer should use a paused freeze frame at 1.2 seconds

  Scenario: Add only the outcome fields needed and seal an answer inline
    Then the composer should show 2 outcome fields
    When I fill in the market form with:
      | Outcome 1 | Sticks it |
      | Outcome 2 | Wipes out |
    And I seal outcome 1 as the answer
    Then outcome 1 should be sealed as the answer
    When I add another outcome
    Then the composer should show 3 outcome fields
    When I fill in the market form with:
      | Outcome 3 | Bails before takeoff |
    And I seal outcome 3 as the answer
    Then outcome 3 should be sealed as the answer
    When I fill in the market form with:
      | Outcome 3 | |
    Then no outcome should be sealed as the answer
    When I add another outcome
    Then the composer should show 4 outcome fields
    And the composer should not allow another outcome

  Scenario: Validation keeps an added outcome and the sealed answer
    When I choose a local composer video
    When I fill in the market form with:
      | Question  | Will she stick the landing? |
      | Outcome 1 | Sticks it                  |
      | Outcome 2 | Wipes out                  |
    And I add another outcome
    And I fill in the market form with:
      | Outcome 3 | Bails before takeoff |
    And I seal outcome 3 as the answer
    And I submit the composer with an invalid clip URL
    And I press "Publish market"
    Then I should see "Clip URL must be an HTTPS link or a root-relative path to a video file"
    And the composer should show 3 outcome fields
    And outcome 3 should still contain "Bails before takeoff"
    And outcome 3 should be sealed as the answer

  Scenario: Scrubbing selects the freeze frame directly
    When I choose a local composer video
    And I scrub the composer clip to 1.2 seconds
    Then the composer should use a paused freeze frame at 1.2 seconds

  Scenario: Fullscreen retains playback controls and the chosen freeze frame
    When I choose a local composer video
    And I enter fullscreen in the composer
    Then the fullscreen composer should keep its player controls available
    When I play and pause the composer clip using the video surface
    And I unmute the composer clip using its overlay
    And I scrub the composer clip to 1.2 seconds
    Then the composer should use a paused freeze frame at 1.2 seconds
    When I exit fullscreen in the composer
    Then the composer should use a paused freeze frame at 1.2 seconds
    And the composer clip should remain unmuted

  Scenario: Seeking does not change the selected prediction cutoff
    When I choose a local composer video
    And I set the composer range from 0.4 to 1.8 seconds
    And I seek the composer clip to 1.2 seconds
    Then the composer range should remain from 0.4 to 1.8 seconds

  Scenario: Play stops at the selected prediction cutoff
    When I choose a local composer video
    And I set the composer range from 0.4 to 1.8 seconds
    And I play the selected composer range
    Then the composer should freeze at the selected cutoff of 1.8 seconds

  Scenario: Play at the end restarts the clip from the selected start
    When I choose a local composer video
    And I set the composer range from 0.4 to 1.8 seconds
    And I seek the composer clip to its end and press play
    Then the composer clip should restart near 0.4 seconds

  Scenario: Preview reflects the draft without publishing it
    When I choose a local composer video
    And I fill in the market form with:
      | Question  | Will the preview land? |
      | Outcome 1 | Yes                    |
      | Outcome 2 | No                     |
    And I set the composer range from 0.4 to 1.8 seconds
    And I press "Preview as a viewer"
    Then the feed preview should show "Will the preview land?" without publishing

  @composer_ai
  Scenario: AI drafts a clip before publishing with the chosen window
    When I choose a local composer video
    And I press "Draft with AI"
    Then I should see "Draft ready."
    And outcome 1 should be sealed as the answer
    And the composer range should remain from 0.0 to 1.8 seconds
    When I press "Publish market"
    Then I should see "Your market is live!"
    Then my studio should list "Will the AI clip land?" as "Live"

  Scenario: Record a clip and use it in the editor
    When I press "Record video"
    Then the camera should be recording
    When I press "Stop recording"
    Then the recorded composer video should be ready
    When I fill in the market form with:
      | Question  | Will the recorded clip land? |
      | Outcome 1 | Yes                          |
      | Outcome 2 | No                           |
    And I seal outcome 1 as the answer
    And I press "Publish market"
    Then I should see "Your market is live!"

  Scenario: Denied camera permission leaves uploads available
    Given camera permission is denied
    When I press "Record video"
    Then I should see "Camera or microphone access was blocked"
    When I choose a local composer video
    Then the local composer video should be ready

  Scenario: Publish highlight follows draft completeness
    Then the video actions should be hidden
    When I choose a local composer video
    Then the publish button should be muted
    When I fill in the market form with:
      | Question  | Will it land? |
      | Outcome 1 | Yes           |
      | Outcome 2 | No            |
    Then the publish button should be muted
    When I seal outcome 1 as the answer
    Then the publish button should be highlighted
    When I fill in the market form with:
      | Outcome 1 | |
    Then the publish button should be muted

  @composer_ai
  Scenario: Failed AI requests show an error only after trying
    Given AI assistance fails
    Then I should not see "AI unavailable"
    When I choose a local composer video
    And I press "Draft with AI"
    Then I should see "AI unavailable. Try again later."
    And the composer should show 2 outcome fields
