Then("{string} should be a practice round with the result hidden") do |question|
  card = card_for(question)
  expect(card[:class].split).to include("clip-card--practice")
  expect(card).to have_text("Practice round · no credits")
  expect(card).to have_css("form.bet-pad--practice[action$='/practice']")
  expect(card).to have_no_css(".outcome--winner, .outcome__winner", visible: :all)
end

Then("{string} should not be a practice round") do |question|
  card = card_for(question)
  expect(card[:class].split).not_to include("clip-card--practice")
  expect(card).to have_no_css("form[action$='/practice']", visible: :all)
end

Then("my practice pick {string} on {string} should read {string}") do |outcome, question, verdict|
  status = { "Called it" => "won", "Missed" => "lost", "Pending" => "pending" }.fetch(verdict)
  expect(page).to have_css("article.clip-card--practice.clip-card--#{status}", text: question)
  within(card_for(question)) do
    expect(page).to have_css(".bet-pill__pick", exact_text: outcome)
    expect(page).to have_css(".bet-pill__stake", exact_text: "Practice")
    expect(page).to have_css(".bet-pill__odds", exact_text: verdict)
    expect(page).to have_no_css("form.bet-pad--live", visible: :all)
  end
end

# Stands in for the live update: asks the server for the card again through its own refresh link.
When("I reload the practice card for {string}") do |question|
  card_for(question).execute_script(<<~JS)
    fetch(this.dataset.liveMarketUrlValue, { headers: { Accept: "text/vnd.turbo-stream.html" } })
      .then((response) => response.text()).then((html) => Turbo.renderStreamMessage(html))
  JS
end

Then("{string} should still have {int} predictions and {int} credits in the pool") do |question, bets, pool|
  expect(market_named(question).reload).to have_attributes(bets_count: bets, total_pool: pool)
  expect(Bet.where(market: market_named(question)).count).to eq(bets)
end
