Given("{string} posted a playable prediction with {int} outcomes") do |creator, count|
  labels = count == 3 ? [ "Up", "Left", "Right" ] : [ "Upper L", "Upper R", "Lower L", "Lower R" ]
  market = post_market(creator: find_or_create_user(creator), question: "Which way does it go?", outcomes: labels)
  market.update_columns(video_url: "#{TEST_CLIP}?clip=#{market.id}", freeze_at: 1.0)
end

When("I drag the prediction circle upward without releasing") do
  button = card_for("Which way does it go?").find("button.bet-pad__button")
  @circle_start = box(button)
  browser = page.driver.browser
  browser.action.move_to(button.native).click_and_hold
         .pause(device: browser.action.pointer_inputs.first, duration: 0.06)
         .move_by(0, -60, duration: 0.02).perform
end

Then("the prediction circle should follow my drag") do
  card = card_for("Which way does it go?")
  expect(card).to have_css(".bet-pad.is-dragging.is-aiming .is-aimed", text: "Up")
  expect(box(card.find("button.bet-pad__button"))["top"]).to be < @circle_start["top"] - 20
end

When("I cancel the circle drag") do
  button = card_for("Which way does it go?").find("button.bet-pad__button")
  button.execute_script("this.dispatchEvent(new PointerEvent('pointercancel', { bubbles: true }))")
  page.driver.browser.action.release.perform
end

When("I return the prediction circle to the center and release") do
  page.driver.browser.action.move_by(0, 60, duration: 0.05).release.perform
end

When("I tap the prediction circle") do
  card_for("Which way does it go?").find("button.bet-pad__button").click
end

Then("the prediction circle should return without placing a bet") do
  card = card_for("Which way does it go?")
  expect(card).to have_css("form.bet-pad--live:not(.is-dragging):not(.is-aiming)")
  expect(settled { (box(card.find("button.bet-pad__button"))["top"] - @circle_start["top"]).abs < 1 }).to be(true)
  expect(market_named("Which way does it go?").bets.count).to eq(0)
end
