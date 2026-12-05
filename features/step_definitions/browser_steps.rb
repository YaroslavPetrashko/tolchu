# Steps for @javascript scenarios. They never use `travel`: it moves Ruby's clock, not the browser's.

TEST_CLIP = "/test-clips/clip.mp4".freeze # 3 seconds long, see spec/fixtures/files

Given("{string} posted a playable clip {string} with outcomes {string} and {string} that freezes at {float} second(s)") do |creator, question, first, second, freeze_at|
  market = post_market(creator: find_or_create_user(creator), question:, outcomes: [ first, second ])
  market.update_columns(video_url: "#{TEST_CLIP}?clip=#{market.id}", freeze_at:)
end

Given("the clip for {string} has no freeze point") do |question|
  market_named(question).update_columns(freeze_at: 0)
end

Given("the clip for {string} has a freeze point of {float} second(s)") do |question, freeze_at|
  market_named(question).update_columns(freeze_at:)
end

Given("betting has closed on {string}") do |question|
  result = Markets::Lock.call(market: market_named(question))
  raise result.error if result.failure?
end

Then("{string} should not take bets") do |question|
  within(card_for(question)) do
    expect(page).to have_content("Locked · practice round, no credits")
    expect(page).to have_css("form.bet-pad--practice")
    expect(page).to have_no_css("form.bet-pad--live:not(.bet-pad--practice)")
    expect(page).to have_no_button("Place bet")
  end
end

Then("the clip for {string} should loop back after its ending") do |question|
  expect(page).to have_css("article.clip-card[data-clip-loops]", text: question, wait: 10)

  card = card_for(question)
  video = card.find("video")
  expect(card["data-clip-looped-at"].to_f).to be_within(0.15).of(video.evaluate_script("this.duration"))
  expect(page).to have_css("article.clip-card:not(.is-paused)", text: question)
end

Then("the clip for {string} should loop back after its ending again") do |question|
  card = card_for(question)
  loops = card["data-clip-loops"]
  expect(page).to have_css("article.clip-card[data-clip-loops]:not([data-clip-loops='#{loops}'])", text: question, wait: 10)
  expect(card["data-clip-looped-at"].to_f).to be_within(0.15).of(card.find("video").evaluate_script("this.duration"))
end

When("I open the feed and keep it open") do
  visit root_path
  execute_script("window.tolchuSamePage = true")
end

Then("the page should not have reloaded") do
  expect(evaluate_script("window.tolchuSamePage")).to be(true)
end

Then("the clip for {string} should loop back at {float} second(s)") do |question, freeze_at|
  expect(page).to have_css("article.clip-card[data-clip-loops]", text: question, wait: 10)

  card = card_for(question)
  expect(card["data-clip-looped-at"].to_f).to be_within(0.15).of(freeze_at)
  expect(card.find("video").evaluate_script("this.paused")).to be(false)
end

Then("the clip for {string} should keep looping without showing past {float} second(s)") do |question, freeze_at|
  card = card_for(question)
  video = card.find("video")
  loops = card["data-clip-loops"]
  # Longer than one pass of the setup, so the samples cover a whole loop.
  times = Array.new(30) { sleep 0.05; video.evaluate_script("this.currentTime") }
  expect(times.max).to be <= freeze_at + 0.15
  expect(page).to have_css("article.clip-card[data-clip-loops]:not([data-clip-loops='#{loops}'])", text: question, wait: 10)
  expect(video.evaluate_script("this.paused")).to be(false)
end

Then("betting on {string} should close on screen when the countdown runs out") do |question|
  expect(page).to have_css("article.clip-card--locked", text: question, wait: 12)
  within(card_for(question)) do
    expect(page).to have_content("Locked · practice round, no credits")
    expect(page).to have_no_css("form.bet-pad--live:not(.bet-pad--practice)")
  end
end

When("I raise my stake on {string} to {int} credits with the arrow keys") do |question, stake|
  button = card_for(question).find("button.bet-pad__button")
  current = button.find(".bet-pad__stake").text.to_i
  (stake - current).times { button.send_keys(:arrow_up) }
end

Then("the bet button on {string} should show a stake of {int}") do |question, stake|
  within(card_for(question)) { expect(page).to have_css("button.bet-pad__button .bet-pad__stake", exact_text: stake.to_s) }
end

Then("{string} on {string} should show {string} at {string}") do |outcome, question, wins, odds|
  section = card_for(question).find("li.bet-pad__section", text: outcome)
  expect(section).to have_css(".outcome__wins", exact_text: wins)
  expect(section).to have_css(".outcome__odds", exact_text: odds)
end

# A real pointer flick: press the round button, move fast toward the outcome's side, let go.
When("I flick the bet button toward {string} on {string}") do |outcome, question|
  card = card_for(question)
  direction = card.find("li.bet-pad__section", text: outcome)["data-dir"]
  right, down = { "l" => [ -90, 0 ], "r" => [ 90, 0 ], "u" => [ 0, -90 ],
                  "ul" => [ -65, -65 ], "ur" => [ 65, -65 ], "dl" => [ -65, 65 ], "dr" => [ 65, 65 ] }.fetch(direction)

  # The pad measures speed against a sample at least 30 ms old, and starts changing the stake
  # after a 250 ms hold, so: press, wait 60 ms, move 90 px in one go, let go.
  browser = page.driver.browser
  browser.action
         .move_to(card.find("button.bet-pad__button").native)
         .click_and_hold
         .pause(device: browser.action.pointer_inputs.first, duration: 0.06)
         .move_by(right, down, duration: 0.02)
         .release
         .perform
end

When("I pick {string} on {string} and press Enter on the bet button") do |outcome, question|
  card = card_for(question)
  # The radios are visually hidden but still reachable by keyboard, which is the point of this path.
  card.find("li.bet-pad__section", text: outcome).find("input[type=radio]", visible: :all).send_keys(:space)
  card.find("button.bet-pad__button").send_keys(:enter)
end

When("I press Enter on the bet button for {string} without picking an outcome") do |question|
  card_for(question).find("button.bet-pad__button").send_keys(:enter)
end

Then("the card for {string} should show my pending bet of {int} credits on {string}") do |question, stake, outcome|
  within(card_for(question)) do
    pill = find(".bet-pill--pending")
    expect(pill).to have_css(".bet-pill__pick", exact_text: outcome)
    expect(pill.find(".bet-pill__stake").text.squish).to eq("◎ #{stake} credits")
  end
end

# The balance sits in the pull-up menu, which is closed here; the bet response updates it in place.
Then("the balance in my menu should have updated to {credits} credits") do |amount|
  expect(page).to have_css("#wallet-balance", exact_text: amount.to_fs(:delimited), visible: :all)
end

Then("the market {string} should hint {string}") do |question, hint|
  within(card_for(question)) { expect(page).to have_css(".bet-pad__hint.is-visible", text: hint) }
end

Then("the mobile navigation should be collapsed") do
  expect(page).to have_css('button.app-menu-handle[aria-label="Show menu"][aria-expanded="false"]')
  expect(page).to have_no_css(".app-nav", visible: true)
  expect(find(".app-nav", visible: :all).evaluate_script("this.inert")).to be true
end

When("I tap the mobile menu handle") do
  find(".app-menu-handle").click
end

When("I tap the video outside the menu") do
  first(".clip-playback").click
end

When("I scroll the mobile feed") do
  find(".feed").evaluate_script("this.scrollBy(0, this.clientHeight)")
end

Then("the app navigation should show labeled icon tabs at the bottom") do
  expect(page).to have_no_css(".app-menu-handle", visible: true)
  expect(page).to have_css(".app-nav", style: { transform: "matrix(1, 0, 0, 1, 0, 0)" })
  nav = find(".app-nav")
  bounds = nav.evaluate_script("this.getBoundingClientRect().toJSON()")
  expect(bounds["bottom"]).to be_within(1).of(page.evaluate_script("window.innerHeight - 12"))
  expect(bounds["width"]).to be_within(1).of(page.evaluate_script("window.innerWidth - 24"))
  expect(nav.all("a.app-nav__item").map(&:text)).to eq([ "Watch", "Wallet", "Create", "Studio" ])
  create = nav.find_link("Create").evaluate_script("this.getBoundingClientRect().toJSON()")
  expect(create["left"] + create["width"] / 2).to be_within(1).of(page.evaluate_script("window.innerWidth / 2"))
  nav.all("a.app-nav__item").each do |link|
    expect(link).to have_css("svg")
    expect(link.evaluate_script("this.getBoundingClientRect().height")).to be >= 44
  end
end

Then("the navigation should not cover any control on {string}") do |question|
  tab = find(".app-menu-handle").evaluate_script("this.getBoundingClientRect().toJSON()")
  controls = card_for(question).all("button, a, input", minimum: 1).map { |control| control.evaluate_script("this.getBoundingClientRect().toJSON()") }
  covered = controls.select do |box|
    box["width"].positive? && box["left"] < tab["right"] && box["right"] > tab["left"] && box["top"] < tab["bottom"] && box["bottom"] > tab["top"]
  end
  expect(covered).to be_empty
end

Then("the menu should offer {string}") do |link|
  expect(page).to have_css(".app-nav a", text: link)
end

Then("the timer on the clip for {string} should count down from at most {int}:{int}") do |question, minutes, seconds|
  timer = card_for(question).find(".clip-card__controls .clip-timer")
  to_seconds = ->(text) { text.split(":").map(&:to_i).then { |m, s| m * 60 + s } }
  first = to_seconds.call(timer.text)
  expect(first).to be_between(minutes * 60 + seconds - 15, minutes * 60 + seconds)
  expect(settled { to_seconds.call(timer.text) < first }).to be(true)
end
