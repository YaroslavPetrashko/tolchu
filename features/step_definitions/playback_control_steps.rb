Then("the clip {string} should have one integrated replay control") do |question|
  card = card_for(question)
  expect(card).to have_css("button.clip-playback[aria-label='Replay clip']", count: 1)
  expect(card).to have_no_css(".clip-card__controls button[aria-label='Replay clip']")
end

When("I replay and immediately pause {string}") do |question|
  card = card_for(question)
  card.find("button.clip-playback[aria-label='Replay clip']").click
  card.find("button.clip-playback[aria-label='Pause clip']").click
  expect(card).to have_css("button.clip-playback[aria-label='Play clip']")
end

When("I scroll from {string} to {string} and back") do |first, second|
  card_for(second).execute_script("this.scrollIntoView({behavior: 'instant', block: 'start'})")
  expect(page).to have_no_css("article.is-in-view", text: first)
  card_for(first).execute_script("this.scrollIntoView({behavior: 'instant', block: 'start'})")
  expect(page).to have_css("article.is-in-view", text: first)
end

Then("the clip {string} should remain deliberately paused") do |question|
  card = card_for(question)
  expect(card).to have_css("button.clip-playback[aria-label='Play clip']")
  video = card.find("video")
  before = video.evaluate_script("this.currentTime")
  sleep 0.3
  expect(video.evaluate_script("this.paused")).to be(true)
  expect(video.evaluate_script("this.currentTime")).to eq(before)
end

When("I toggle sound for {string}") do |question|
  card_for(question).find("button[aria-label='Unmute clip']").click
end

Then("the clip {string} should be unmuted and frozen") do |question|
  card = card_for(question)
  expect(card).to have_css("button[aria-label='Mute clip'][aria-pressed='true']")
  expect(card[:class].split).to include("is-frozen")
  expect(card.find("video").evaluate_script("this.muted")).to be(false)
end

Then("the pause indicator for {string} should fade while still hovered") do |question|
  card = card_for(question)
  control = card.find(".clip-playback[aria-label='Pause clip']")
  control.hover
  symbol = control.find(".clip-playback__symbol")
  expect(settled { symbol.evaluate_script("getComputedStyle(this).opacity") == "1" }).to be(true)
  expect(settled { symbol.evaluate_script("getComputedStyle(this).opacity") == "0" }).to be(true)
  expect(control.evaluate_script("this.matches(':hover')")).to be(true)
  expect(control["aria-label"]).to eq("Pause clip")
end

Then("the clip {string} should have no playback text overlay") do |question|
  expect(card_for(question)).to have_no_css(".clip-playback__hint")
end

Then("the paused indicator for {string} should fade and ignore pointer movement") do |question|
  control = card_for(question).find(".clip-playback[aria-label='Play clip']")
  symbol = control.find(".clip-playback__symbol")
  expect(settled { symbol.evaluate_script("getComputedStyle(this).opacity") == "0" }).to be(true)
  control.hover
  control.execute_script("this.dispatchEvent(new PointerEvent('pointermove', { bubbles: true }))")
  expect(control[:class].split).not_to include("is-active")
  expect(symbol.evaluate_script("getComputedStyle(this).opacity")).to eq("0")
  expect(card_for(question).find("video").evaluate_script("this.paused")).to be(true)
end
