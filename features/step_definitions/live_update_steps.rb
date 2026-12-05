module LiveUpdateHelpers
  def as_live_viewer(name, &block)
    Capybara.using_session("live-#{name}", &block)
  end

  def live_card
    find("#market_#{@live_market.id}")
  end
end

World(LiveUpdateHelpers)

Given("two signed-in viewers and a guest are watching a live clip") do
  creator = find_or_create_user("LiveCreator")
  @live_market = post_market(creator:, question: "A live prediction?", outcomes: %w[Yes No])
  @live_market.update_columns(video_url: "#{TEST_CLIP}?clip=#{@live_market.id}", freeze_at: 1)
  @live_users = { "first" => find_or_create_user("LiveFirst"), "second" => find_or_create_user("LiveSecond") }
  @live_users.each do |name, user|
    as_live_viewer(name) do
      visit new_session_path
      submit_sign_in(user.email_address, TolchuWorld::DEFAULT_PASSWORD)
      expect(page).to have_current_path(root_path)
      expect(page).to have_css("#market_#{@live_market.id}[data-live-market-connected='true']", wait: 10)
    end
  end
  as_live_viewer("guest") do
    visit root_path
    expect(page).to have_css("#market_#{@live_market.id}[data-live-market-connected='true']", wait: 10)
  end
end

When("the first live viewer drafts an invalid stake") do
  as_live_viewer("first") do
    input = live_card.find('input[name="stake"]', visible: :all)
    input.send_keys(TolchuWorld::SELECT_ALL, :backspace, "1.5")
  end
end

When("the {word} live viewer predicts {string} for {int} credits") do |name, label, amount|
  as_live_viewer(name) do
    within(live_card) do
      find("li.bet-pad__section", text: label).find("input[type=radio]", visible: :all).send_keys(:space)
      find('input[name="stake"]', visible: :all).send_keys(TolchuWorld::SELECT_ALL, :backspace, amount.to_s)
      find("button.bet-pad__button").send_keys(:enter)
    end
    expect(live_card).to have_css(".bet-pill__pick", exact_text: label)
  end
end

Then("every live viewer should see a pool of {int} credits") do |amount|
  %w[first second guest].each do |name|
    as_live_viewer(name) { expect(live_card).to have_css(".clip-card__pool strong", exact_text: "#{amount} credits", wait: 10) }
  end
end

Then("the first live viewer should keep the invalid draft and focus") do
  as_live_viewer("first") do
    input = live_card.find('input[name="stake"]', visible: :all)
    expect(input.value).to eq("1.5")
    expect(input.evaluate_script("document.activeElement === this")).to be(true)
  end
end

Then("each live viewer should see only their own prediction controls") do
  as_live_viewer("first") do
    expect(live_card).to have_css("form.bet-pad--live")
    expect(live_card).to have_no_css(".bet-pill")
  end
  as_live_viewer("second") { expect(live_card).to have_css(".bet-pill__pick", exact_text: "Yes") }
  as_live_viewer("guest") do
    expect(live_card).to have_link("Sign in to predict")
    expect(live_card).to have_no_css(".bet-pill, form.bet-pad--live")
    expect(page).to have_no_css("#wallet-balance", visible: :all)
  end
end

When("the creator locks the watched live clip") do
  expect(Markets::Lock.call(market: @live_market.reload)).to be_success
end

Then("every live viewer should see betting locked") do
  %w[first second guest].each do |name|
    as_live_viewer(name) do
      expect(page).to have_css("#market_#{@live_market.id}.clip-card--locked", wait: 10)
      expect(live_card).to have_no_css("form.bet-pad--live:not(.bet-pad--practice)")
    end
  end
end

When("the creator resolves the watched live clip as {string}") do |label|
  winner = @live_market.outcomes.find_by!(label:)
  expect(Markets::Resolve.call(market: @live_market.reload, winning_outcome_id: winner.id)).to be_success
end

Then("the {word} live viewer should see a {word} prediction and their current balance") do |name, status|
  as_live_viewer(name) do
    expect(page).to have_css("#market_#{@live_market.id}.clip-card--#{status}", wait: 10)
    expect(page).to have_css("#wallet-balance", exact_text: @live_users.fetch(name).reload.balance.to_fs(:delimited), visible: :all)
  end
end

Then("the live guest should get a practice round without any private balance, pick or result") do
  as_live_viewer("guest") do
    expect(page).to have_css("#market_#{@live_market.id}.clip-card--resolved.clip-card--practice", wait: 10)
    expect(live_card).to have_css("form.bet-pad--practice")
    expect(live_card).to have_no_css(".bet-pill, .outcome--winner, .outcome__winner", visible: :all)
    expect(page).to have_no_css("#wallet-balance", visible: :all)
  end
end

When("the creator cancels the watched live clip") do
  expect(Markets::Cancel.call(market: @live_market.reload)).to be_success
end

Then("both live bettors should see refunded predictions and their current balances") do
  %w[first second].each do |name|
    step %(the #{name} live viewer should see a refunded prediction and their current balance)
  end
end

Then("the live guest should see a cancelled clip without any private balance or pick") do
  as_live_viewer("guest") do
    expect(page).to have_css("#market_#{@live_market.id}.clip-card--cancelled", wait: 10)
    expect(live_card).to have_no_css(".bet-pill, form.bet-pad--live")
    expect(page).to have_no_css("#wallet-balance", visible: :all)
  end
end

When("the second live viewer disconnects from market updates") do
  as_live_viewer("second") do
    live_card.execute_script('window.Stimulus.getControllerForElementAndIdentifier(this, "live-market").subscription.consumer.disconnect()')
    expect(page).to have_no_css("#market_#{@live_market.id}[data-live-market-connected='true']")
  end
end

When("the second live viewer reconnects to market updates") do
  as_live_viewer("second") do
    live_card.execute_script('window.Stimulus.getControllerForElementAndIdentifier(this, "live-market").subscription.consumer.connect()')
    expect(page).to have_css("#market_#{@live_market.id}[data-live-market-connected='true']", wait: 10)
  end
end

When("the first live viewer holds an old live-card response") do
  as_live_viewer("first") do
    live_card.execute_script(<<~JS)
      const original = window.fetch;
      window.liveCardRequests = 0;
      window.fetch = (...args) => original(...args).then((response) => {
        if (!String(args[0]).includes('/card')) return response;
        window.liveCardRequests += 1;
        if (window.liveCardRequests !== 1) return response;
        return new Promise((resolve) => {
          window.releaseOldLiveReply = () => resolve(response);
          window.liveReplyHeld = true;
        });
      });
      window.Stimulus.getControllerForElementAndIdentifier(this, 'live-market').schedule();
    JS
    expect(page).to have_css("#market_#{@live_market.id}")
    Timeout.timeout(5) { sleep 0.02 until evaluate_script("window.liveReplyHeld === true") }
  end
end

When("the first live viewer releases the old live-card response") do
  as_live_viewer("first") do
    expect(live_card).to have_css(".bet-pad--live input:disabled", visible: :all)
    execute_script("window.releaseOldLiveReply()")
  end
end

Then("the first live viewer should have made only two live-card requests") do
  as_live_viewer("first") { expect(evaluate_script("window.liveCardRequests")).to eq(2) }
end

When("live-card requests fail for the first live viewer") do
  as_live_viewer("first") do
    execute_script(<<~JS)
      const original = window.fetch;
      window.liveFailures = { requests: 0, unavailable: true };
      window.fetch = (...args) => {
        const url = args[0] instanceof Request ? args[0].url : args[0];
        if (String(url).includes('/card') && window.liveFailures.unavailable) {
          window.liveFailures.requests += 1;
          return Promise.resolve(new Response('Unavailable', { status: 503 }));
        }
        return original(...args);
      };
    JS
  end
end

Then("the first live viewer should get a live-update retry after three attempts") do
  as_live_viewer("first") do
    expect(live_card).to have_button("Retry live update", disabled: false, wait: 10)
    bounds = live_card.evaluate_script(<<~JS)
      (() => {
        const retry = this.querySelector('.live-update-retry').getBoundingClientRect();
        const hint = this.querySelector('.bet-pad__hint').getBoundingClientRect();
        const caption = this.querySelector('.clip-card__caption').getBoundingClientRect();
        return { top: retry.top, bottom: retry.bottom, hintTop: hint.top, captionTop: caption.top, left: retry.left, right: retry.right, width: innerWidth };
      })()
    JS
    expect(bounds.fetch("top")).to be >= 0
    expect(bounds.fetch("bottom")).to be < bounds.fetch("hintTop")
    expect(bounds.fetch("bottom")).to be < bounds.fetch("captionTop")
    expect(bounds.fetch("left")).to be >= 0
    expect(bounds.fetch("right")).to be <= bounds.fetch("width")
    page.save_screenshot(Rails.root.join("tmp/live-retry-mobile.png"))
    expect(evaluate_script("window.liveFailures.requests")).to eq(3)
    sleep 1.1
    expect(evaluate_script("window.liveFailures.requests")).to eq(3)
  end
end

When("live-card requests recover and the first live viewer retries") do
  as_live_viewer("first") do
    execute_script("window.liveFailures.unavailable = false")
    live_card.find_button("Retry live update").click
  end
end
