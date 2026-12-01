When("I fill in the market form with:") do |table|
  table.rows_hash.each { |field, value| fill_in field, with: value }
end

When("I lock betting on {string} from my studio") do |question|
  visit studio_markets_path
  within(studio_card_for(question)) { click_button "Lock betting now" }
end

When("I declare {string} as the result of {string}") do |outcome, question|
  visit studio_markets_path
  within(studio_card_for(question)) do
    select outcome, from: "What happened?"
    click_button "Declare result"
  end
end

When("I cancel {string} from my studio") do |question|
  visit studio_markets_path
  within(studio_card_for(question)) { click_button "Cancel market" }
end

Then("my studio should list {string} as {string}") do |question, badge|
  visit studio_markets_path
  within(studio_card_for(question)) { expect(page).to have_css(".badge", exact_text: badge) }
end

Then("my studio should show a reward of {credits} credits for {string}") do |amount, question|
  visit studio_markets_path
  within(studio_card_for(question)) do
    expect(find(".settlement div", text: "Your reward").find("dd")).to have_text(helpers.credits(amount))
  end
end

Then("I should be able to declare the result of {string}") do |question|
  within(studio_card_for(question)) { expect(page).to have_button("Declare result") }
end

Then("I should not be able to declare the result of {string}") do |question|
  within(studio_card_for(question)) do
    expect(page).to have_no_button("Declare result")
    expect(page).to have_button("Lock betting now")
  end
end

Then("{string} should no longer accept predictions") do |question|
  sign_in_as(find_or_create_user("latecomer"))
  visit root_path
  within(card_for(question)) do
    expect(page).to have_content("Locked")
    expect(page).to have_no_button("Place bet")
  end
end

When("I upload the clip {string}") do |file|
  attach_file "market[video]", Rails.root.join("spec/fixtures/files", file)
end

When("I mark outcome {int} as what happens") do |number|
  choose "market_sealed_answer_#{number - 1}"
end

Given("the AI drafts every clip as {string} with {string} and {string}, where {string} happens") do |question, first, second, answer|
  outcomes = [ first, second ]
  stub_draft(
    available?: -> { true },
    call: ->(duration:, **) { { freeze_at: duration / 2, question:, outcomes:, answer: outcomes.index(answer) } },
    review: ->(freeze_at:, **) { (@draft_reviews = @draft_reviews.to_i + 1) && { freeze_at: } }
  )
end

When("the AI has checked the pause point") do
  page.document.synchronize { raise Capybara::ExpectationNotMet, "No review yet" unless @draft_reviews.to_i.positive? }
  sleep 0.3
end

When("I add the clip {string} on the upload screen") do |file|
  execute_script("document.getElementById('market_video').classList.remove('visually-hidden')")
  attach_file "market[video]", Rails.root.join("spec/fixtures/files", file)
end

Then("the draft should ask {string} with {string} marked as what happens") do |question, answer|
  expect(page).to have_field("Question", with: question, wait: 10)
  row = find_field(with: answer).ancestor(".composer__outcome")
  expect(row).to have_css(".composer__answer:checked", visible: :all)
  expect(page).to have_css(".composer__frames span", minimum: 1)
end

When("I play the clip and pause it past the cutoff") do
  video = find(".composer__video")
  video.click(x: 10, y: 10)
  expect(page).to have_css(".composer.is-playing")
  sleep 0.6
  video.click(x: 10, y: 10)
  expect(page).to have_no_css(".composer.is-playing")
end

When("I snap the cutoff to where it paused") do
  find(".composer__snap").click
end

Then("the cutoff should be where the clip paused") do
  paused_at = evaluate_script("document.querySelector('.composer__video').currentTime")
  expect(find_field("market[freeze_at]", type: :hidden).value.to_f).to be_within(0.1).of(paused_at)
  expect(page).to have_no_css(".composer__snap", visible: :visible, wait: 2)
end

When("I preview the market") do
  find(".composer__eye").click
end

Then("the preview should ask {string} with outcomes {string} and {string}") do |question, first, second|
  within(".composer__preview .clip-card") do
    expect(page).to have_css(".clip-card__question", text: question)
    expect(page).to have_css(".outcome__label", text: first)
    expect(page).to have_css(".outcome__label", text: second)
  end
end

When("I close the preview") do
  find(".composer__preview-close").click
  expect(page).to have_no_css(".composer__preview .clip-card")
end

Then("I should be on my studio with {string} live") do |question|
  expect(page).to have_current_path(studio_markets_path)
  expect(studio_card_for(question)).to have_css(".badge--open")
end
