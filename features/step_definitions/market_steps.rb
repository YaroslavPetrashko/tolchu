Given("{string} posted {string} with outcomes {string} and {string}") do |creator, question, first, second|
  post_market(creator: find_or_create_user(creator), question:, outcomes: [ first, second ])
end

Given("{string} posted {string} that locks in {int} minute(s)") do |creator, question, minutes|
  post_market(creator: find_or_create_user(creator), question:, locks_in: minutes.minutes)
end

Given("I posted {string} with outcomes {string} and {string}") do |question, first, second|
  post_market(creator: current_user, question:, outcomes: [ first, second ])
end

Given("{string} locks in {int} minute(s)") do |question, minutes|
  market_named(question).update_columns(locks_at: minutes.minutes.from_now)
end

Given("{string} locks in {int} second(s)") do |question, seconds|
  market_named(question).update_columns(locks_at: seconds.seconds.from_now)
end

Given("I have locked betting on {string}") do |question|
  result = Markets::Lock.call(market: market_named(question))
  raise result.error if result.failure?
end

Given("{string} has been settled as {string}") do |question, outcome|
  settle!(market_named(question), outcome)
end

When("{string} is settled as {string}") do |question, outcome|
  settle!(market_named(question), outcome)
end

Given("{string} has been cancelled") do |question|
  result = Markets::Cancel.call(market: market_named(question))
  raise result.error if result.failure?
end

Given("{string} uses the exact same clip URL as {string}") do |question, original|
  market_named(question).update_columns(video_url: market_named(original).video_url)
end

When("I go to the feed focused on {string}") do |question|
  visit root_path(focus: market_named(question).id)
end

Then("the clip used by {string} should appear exactly once in the feed") do |question|
  url = market_named(question).video_url
  videos = all("article.clip-card video", visible: :all)
  expect(videos.count { |video| video[:src] == url }).to eq(1)
end

Then("the market {string} should be marked {string}") do |question, phase|
  css_phase = { "Live" => "open", "Locked" => "locked", "Settled" => "resolved" }.fetch(phase)
  expect(card_for(question)[:class].split).to include("clip-card--#{css_phase}")
end

Then("the market {string} should show {string} as the winner") do |question, outcome|
  within(card_for(question)) { expect(page).to have_css("li.outcome--winner", text: outcome) }
end

Then("the market {string} should show my {word} bet of {credits} credits on {string}") do |question, status, stake, outcome|
  within(card_for(question)) do
    pill = find(".bet-pill--#{status}")
    expect(pill).to have_css(".bet-pill__pick", exact_text: outcome)
    expect(pill.find(".bet-pill__stake").text(:all).delete("◎").squish).to eq("#{helpers.number_with_delimiter(stake)} credits")
  end
end

Then("the market {string} should say {string}") do |question, text|
  within(card_for(question)) { expect(page).to have_content(text) }
end

Then("the market {string} should show my payout multiplier as {string}") do |question, multiple|
  expect(card_for(question)).to have_css(".bet-pill__odds", exact_text: multiple)
end

Then("the market {string} should have {credits} credits in the pool from {int} prediction(s)") do |question, amount, count|
  within(card_for(question)) do
    expect(find(".clip-card__pool")).to have_text("#{helpers.credits(amount)} in the pool · #{helpers.pluralize(count, 'prediction')}")
  end
end

Then("the market {string} should show {string} with {int}% of the pool") do |question, outcome, share|
  within(card_for(question)) do
    expect(find("li.outcome", text: outcome)).to have_css(".outcome__share", exact_text: "#{share}%")
  end
end

Then("the market {string} should offer {string}") do |question, link|
  within(card_for(question)) { expect(page).to have_link(link) }
end

Then("the market {string} should not offer a {string} button") do |question, button|
  within(card_for(question)) { expect(page).to have_no_button(button) }
end

Then("the feed should include {string} with outcomes {string}") do |question, outcomes|
  visit root_path
  within(card_for(question)) do
    outcomes.split(",").map(&:strip).each { |label| expect(page).to have_css("li.outcome", text: label) }
  end
end
