@javascript
Feature: Draft a market from a clip on the upload screen
  As a creator with a clip
  I want the market drafted for me as soon as I add it
  So that posting takes one look and one tap

  Scenario: The AI drafts the market and Post publishes it
    Given the AI drafts every clip as "Will it land?" with "Lands it" and "Bails", where "Lands it" happens
    And I am signed in as "StuntLab"
    When I go to the new market page
    And I add the clip "clip.mp4" on the upload screen
    Then the draft should ask "Will it land?" with "Lands it" marked as what happens
    When I play the clip and pause it past the cutoff
    And I snap the cutoff to where it paused
    Then the cutoff should be where the clip paused
    When I preview the market
    Then the preview should ask "Will it land?" with outcomes "Lands it" and "Bails"
    When I close the preview
    And the AI has checked the pause point
    And I press "Post"
    Then I should be on my studio with "Will it land?" live
