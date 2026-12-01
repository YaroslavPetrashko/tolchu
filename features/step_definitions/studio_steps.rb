When("I fill in the market form with:") do |table|
  table.rows_hash.each do |field, value|
    if field == "Clip URL"
      input = find("input[name='market[video_url]']", visible: :all)
      if Capybara.current_driver == :rack_test
        input.set(value)
      else
        input.execute_script("this.value = arguments[0]; this.dispatchEvent(new Event('input', { bubbles: true }))", value)
      end
    else
      fill_in field, with: value
    end
  end
end

When("I choose a local composer video") do
  attach_file "market_clip", Rails.root.join("spec/fixtures/files/clip.mp4"), make_visible: true
end

When("I play the selected composer range") do
  find(".studio-stage__video-toggle[aria-label='Play clip']").click
end

When("I dismiss composer notifications") do
  all(".flash__close").each(&:click)
  expect(page).to have_no_css(".flash")
end

Then("the publish button should be muted") do
  expect(page).to have_css(".studio-composer__publish:not(.is-ready)")
end

Then("the video actions should be hidden") do
  expect(page).to have_no_css(".studio-composer__submit")
end

Then("the publish button should be highlighted") do
  expect(page).to have_css(".studio-composer__publish.is-ready")
end

Given("AI assistance fails") do
  Markets::Draft.define_singleton_method(:call) { |**| raise Markets::Draft::Unavailable }
end

Then("the camera should be recording") do
  expect(page).to have_css("dialog[open] video[aria-label='Live camera preview']")
  expect(page).to have_css("output[aria-label='Recording time']", text: /0:0[1-9]/)
end

Then("the recorded composer video should be ready") do
  expect(page).to have_no_css("dialog[open]")
  expect(page).to have_css(".studio-composer__stage.is-loaded")
  expect(find("video[aria-label='Clip preview']").evaluate_script("Number.isFinite(this.duration) && this.duration > 0")).to be(true)
  expect(find("input[name='market[clip]']", visible: :all).evaluate_script("this.files[0].name")).to start_with("recording-")
end

Given("camera permission is denied") do
  execute_script("navigator.mediaDevices.getUserMedia = () => Promise.reject(new DOMException('Denied', 'NotAllowedError'))")
end

When("I set the composer range from {float} to {float} seconds") do |first, last|
  expect(page).to have_css(".studio-composer__stage.is-loaded")
  [ [ "Select prediction cutoff", last ], [ "Select clip start", first ] ].each do |label, value|
    find("input[aria-label='#{label}']").execute_script("this.value = arguments[0]; this.dispatchEvent(new Event('input', { bubbles: true }))", value)
  end
end

When("I seek the composer clip to {float} seconds") do |seconds|
  find("input[aria-label='Scrub clip timeline']").execute_script("this.value = arguments[0]; this.dispatchEvent(new Event('input', { bubbles: true }))", seconds)
  expect(find("video[aria-label='Clip preview']").evaluate_script("this.currentTime")).to be_within(0.15).of(seconds)
end

Then("the composer range should remain from {float} to {float} seconds") do |first, last|
  expect(find("input[name='market[starts_at]']", visible: :all).value.to_f).to be_within(0.03).of(first)
  expect(find("input[name='market[freeze_at]']", visible: :all).value.to_f).to be_within(0.03).of(last)
end

Then("the composer should freeze at the selected cutoff of {float} seconds") do |seconds|
  expect(page).to have_css(".studio-composer__stage.is-frozen")
  expect(find("video[aria-label='Clip preview']").evaluate_script("this.currentTime")).to be_within(0.05).of(seconds)
end

When("I seek the composer clip to its end and press play") do
  video = find("video[aria-label='Clip preview']")
  video.execute_script("this.currentTime = this.duration")
  expect(video).to satisfy { |element| element.evaluate_script("this.currentTime >= this.duration - 0.05") }
  find(".studio-stage__video-toggle").click
end

When("I submit the composer with an invalid clip URL") do
  execute_script(<<~JS)
    document.querySelector('input[name="market[clip]"]').value = ""
    const input = document.querySelector('input[name="market[video_url]"]')
    input.value = 'not a playable clip'
  JS
end

Then("the composer clip should restart near {float} seconds") do |seconds|
  expect(page).to have_css("video[aria-label='Clip preview']") do |video|
    video.evaluate_script("!this.paused && this.currentTime >= #{seconds} && this.currentTime < #{seconds + 1}")
  end
end

Then("the feed preview should show {string} without publishing") do |question|
  expect(page).to have_css("dialog[open] .clip-card__question", text: question)
  expect(Market.where(question:)).not_to exist
  expect(page).to have_css("dialog[open] fieldset[disabled]")
  find("dialog[open] button[aria-label='Close preview']").click
  expect(page).to have_no_css("dialog[open]")
end

When("I drop a local video onto the composer") do
  data = Base64.strict_encode64(File.binread(Rails.root.join("spec/fixtures/files/clip.mp4")))
  execute_script(<<~JS, data)
    const bytes = Uint8Array.from(atob(arguments[0]), c => c.charCodeAt(0));
    const transfer = new DataTransfer();
    transfer.items.add(new File([bytes], "dropped.mp4", { type: "video/mp4" }));
    document.querySelector(".studio-composer__stage").dispatchEvent(new DragEvent("drop", { bubbles: true, dataTransfer: transfer }));
  JS
end

Then("the local composer video should be ready") do
  expect(page).to have_css(".studio-composer__stage.is-loaded")
  expect(find("video[aria-label='Clip preview']")["src"]).to start_with("blob:")
  expect(find("input[name='market[video_url]']", visible: :all).value).to eq("")
  expect(page).to have_button("Change video")
end

When("I seal outcome {int} as the answer") do |number|
  choose "sealed_answer_#{number - 1}"
end

Then("the composer should show {int} outcome fields") do |count|
  expect(page).to have_css(".studio-composer__outcome", count:)
end

When("I add another outcome") do
  find("[data-studio-composer-target~='addOutcomeButton']").click
end

Then("the composer should not allow another outcome") do
  expect(page).to have_no_css("[data-studio-composer-target~='addOutcomeButton']:not([disabled])")
end

Then("outcome {int} should be sealed as the answer") do |number|
  expect(page).to have_checked_field("sealed_answer_#{number - 1}")
end

Then("no outcome should be sealed as the answer") do
  expect(page).to have_no_css("input[name='market[sealed_answer]']:checked", visible: :all)
end

Then("outcome {int} should still contain {string}") do |number, label|
  expect(page).to have_field("Outcome #{number}", with: label)
end

When("I scrub the composer clip to {float} seconds") do |seconds|
  expect(page).to have_css(".studio-composer__stage.is-loaded")
  find("input[aria-label='Select prediction cutoff']").execute_script(<<~JS, seconds)
    this.value = arguments[0]
    this.dispatchEvent(new Event('input', { bubbles: true }))
  JS
end

Then("the composer should use a paused freeze frame at {float} seconds") do |seconds|
  expect(find("input[name='market[freeze_at]']", visible: :all).value.to_f).to be_within(0.05).of(seconds)
  video = find("video[aria-label='Clip preview']")
  expect(video.evaluate_script("this.paused")).to be(true)
  expect(video.evaluate_script("this.currentTime")).to be_within(0.15).of(seconds)
  expect(page).to have_no_field("Freeze the clip at (seconds)")
  expect(page).to have_no_button("Use current frame")
end

When("I play the composer clip past {float} seconds") do |seconds|
  find(".studio-stage__video-toggle[aria-label='Play clip']").click
  expect(page).to have_css("video[aria-label='Clip preview']") { |video|
    video.evaluate_script("!this.paused && this.currentTime >= #{seconds}")
  }
end

When("I pause the composer clip and remember its frame") do
  find(".studio-stage__video-toggle[aria-label='Pause clip']").click
  video = find("video[aria-label='Clip preview']")
  expect(video.evaluate_script("this.paused")).to be(true)
  @composer_freeze_frame = video.evaluate_script("this.currentTime")
end

When("I test the remembered composer frame") do
  find("[data-studio-composer-target~='testFreezeButton']").click
end

When("I test the currently playing composer frame") do
  @composer_freeze_frame = evaluate_script(<<~JS)
    (() => {
      const video = document.querySelector('video[aria-label="Clip preview"]')
      const point = video.currentTime
      document.querySelector('[data-studio-composer-target~="testFreezeButton"]').click()
      return point
    })()
  JS
end

When("I test the currently playing composer frame twice before it rewinds") do
  @composer_freeze_frame = evaluate_script(<<~JS)
    (() => {
      const video = document.querySelector('video[aria-label="Clip preview"]')
      const point = video.currentTime
      const button = document.querySelector('[data-studio-composer-target~="testFreezeButton"]')
      button.click()
      button.click()
      return point
    })()
  JS
end

Then("the composer should replay from the beginning before freezing at the remembered frame") do
  expect(page).to have_css("video[aria-label='Clip preview']") { |video|
    video.evaluate_script("!this.paused && this.currentTime > 0 && this.currentTime < 0.7")
  }
  expect(page).to have_css(".studio-composer__stage.is-frozen")
  video = find("video[aria-label='Clip preview']")
  expect(video.evaluate_script("this.paused")).to be(true)
  expect(video.evaluate_script("this.currentTime")).to be_within(0.03).of(@composer_freeze_frame)
  expect(find("input[name='market[freeze_at]']", visible: :all).value.to_f).to be_within(0.03).of(@composer_freeze_frame)
end

When("I enter fullscreen in the composer") do
  expect(page).to have_css(".studio-composer__stage.is-loaded")
  find(".studio-stage__viewport button[aria-label='Enter fullscreen']").click
end

Then("the fullscreen composer should keep its player controls available") do
  expect(page).to have_css(".studio-stage:fullscreen")
  within(".studio-stage:fullscreen") do
    expect(page).to have_css(".studio-stage__viewport button[aria-label='Play clip']")
    expect(page).to have_css(".studio-stage__viewport button[aria-label='Unmute clip']")
    expect(page).to have_css(".studio-stage__viewport button[aria-label='Exit fullscreen']")
    expect(page).to have_css("input[aria-label='Scrub clip timeline']")
    expect(page).to have_css("input[aria-label='Select clip start']")
    expect(page).to have_css("input[aria-label='Select prediction cutoff']")
  end
end

When("I play and pause the composer clip using the video surface") do
  surface = find(".studio-stage__video-toggle[aria-label='Play clip']")
  expect(surface).to have_no_css("svg")
  surface.click
  expect(page).to have_css(".studio-stage__video-toggle[aria-label='Pause clip']")
  expect(find("video[aria-label='Clip preview']").evaluate_script("this.paused")).to be(false)
  surface.click
  surface.send_keys(:space)
  expect(page).to have_css(".studio-stage__video-toggle[aria-label='Pause clip']")
  surface.send_keys(:enter)
  expect(page).to have_css(".studio-stage__viewport button[aria-label='Play clip']")
  expect(find("video[aria-label='Clip preview']").evaluate_script("this.paused")).to be(true)
end

When("I unmute the composer clip using its overlay") do
  find(".studio-stage__viewport button[aria-label='Unmute clip']").click
  expect(page).to have_css(".studio-stage__viewport button[aria-label='Mute clip'][aria-pressed='true']")
  expect(find("video[aria-label='Clip preview']").evaluate_script("this.muted")).to be(false)
end

When("I exit fullscreen in the composer") do
  find(".studio-stage__viewport button[aria-label='Exit fullscreen']").click
  expect(page).to have_no_css(".studio-stage:fullscreen")
  expect(page).to have_css(".studio-stage__viewport button[aria-label='Enter fullscreen']")
end

Then("the composer clip should remain unmuted") do
  expect(page).to have_css(".studio-stage__viewport button[aria-label='Mute clip'][aria-pressed='true']")
  expect(find("video[aria-label='Clip preview']").evaluate_script("this.muted")).to be(false)
end

Given("another creator already published clip URL {string}") do |url|
  create(:market, creator: find_or_create_user("OriginalClipCreator"), video_url: url)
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
    expect(find(".settlement div", text: "Your reward").find("dd").text(:all)).to eq(helpers.credits(amount))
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
