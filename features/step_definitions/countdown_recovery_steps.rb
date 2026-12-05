module CountdownRecoveryHelpers
  def watch_countdown(question, failures: 0, unavailable: false, delay: 0, stalled: false)
    visit root_path
    card = card_for(question)
    expect(card).to have_css(".bet-pad--live.is-enhanced", visible: :all)
    card.execute_script('this.dataset.controller = this.dataset.controller.replace("live-market", "")')
    execute_script(<<~JS, card["data-countdown-refresh-url-value"], failures, unavailable, delay, stalled)
      window.tolchuSamePage = true;
      const state = window.countdownRecovery = {
        requests: 0, submissions: 0, aborts: 0, reopened: false,
        failures: arguments[1], unavailable: arguments[2], delay: arguments[3], stalled: arguments[4]
      };
      const cardPath = new URL(arguments[0], location.href).pathname;
      const cardId = document.querySelector(`article[data-countdown-refresh-url-value="${arguments[0]}"]`).id;
      let closed = false;
      new MutationObserver(() => {
        const card = document.getElementById(cardId);
        if (card?.classList.contains("is-locked")) closed = true;
        if (closed && card?.querySelector(".bet-pad--live:not(.bet-pad--practice) button:enabled")) state.reopened = true;
      }).observe(document.body, { childList: true, subtree: true, attributes: true, attributeFilter: ["class", "disabled"] });
      const originalFetch = window.fetch.bind(window);
      document.addEventListener("submit", (event) => {
        if (event.target.matches("form.bet-pad--live:not(.bet-pad--practice)")) state.submissions += 1;
      }, true);
      window.fetch = async (input, options) => {
        const url = input instanceof Request ? input.url : input;
        if (new URL(url, location.href).pathname !== cardPath) return originalFetch(input, options);
        state.requests += 1;
        document.documentElement.dataset.countdownRequests = state.requests;
        if (state.stalled) {
          return new Promise((resolve, reject) => {
            options.signal.addEventListener("abort", () => {
              state.aborts += 1;
              document.documentElement.dataset.countdownAborts = state.aborts;
              reject(new DOMException("Aborted", "AbortError"));
            }, { once: true });
          });
        }
        if (state.failures > 0) {
          state.failures -= 1;
          throw new TypeError("Simulated lost connection");
        }
        if (state.unavailable) return new Response("Unavailable", { status: 503 });
        const response = await originalFetch(input, options);
        if (state.delay) {
          if ((await response.clone().text()).includes('data-countdown-live-value="true"')) state.delayedOpen = true;
          await new Promise((resolve) => setTimeout(resolve, state.delay));
        }
        return response;
      };
    JS
  end

  def reconnect_countdown(question, **timestamps)
    execute_script(<<~JS, card_for(question), timestamps.transform_keys(&:to_s))
      const card = arguments[0];
      const replacement = card.cloneNode(true);
      for (const [name, value] of Object.entries(arguments[1])) replacement.setAttribute(name, value);
      card.replaceWith(replacement);
    JS
  end
end

World(CountdownRecoveryHelpers)

Given("I have a prediction on {string}") do |question|
  predict!(user: current_user, market: market_named(question), outcome: "Yes", stake: 10)
end

When("I draft stake {string} on {string} for {string}") do |stake, outcome, question|
  card = card_for(question)
  card.find("li.bet-pad__section", text: outcome).find("input[type=radio]", visible: :all).send_keys(:space)
  execute_script(<<~JS, card, stake)
    const input = arguments[0].querySelector('input[name="stake"]');
    input.value = arguments[1];
    input.dispatchEvent(new Event("input", { bubbles: true }));
    arguments[0].querySelector("button.bet-pad__button").focus();
    window.countdownDraftCard = arguments[0];
  JS
end

When("another fan adds {int} credits on {string} for {string}") do |stake, outcome, question|
  predict!(user: find_or_create_user("other_countdown_fan"), market: market_named(question), outcome:, stake:)
end

Then("the countdown should have completed an open recovery") do
  # Wait for Turbo's stream render, rather than passing on the original draft before the reply.
  expect(settled do
    evaluate_script("document.getElementById('wallet-balance') !== window.countdownOriginalWallet")
  end).to be(true)
end

When("I background and resume the countdown tab {int} times") do |count|
  count.times do
    steps "When I background the countdown tab\nAnd I resume the countdown tab\nThen the countdown should have completed an open recovery"
  end
end

When("my countdown session ends in another tab") do
  current_user.sessions.destroy_all
end

Then("the countdown card for {string} should offer sign in") do |question|
  expect(card_for(question)).to have_link("Sign in to predict")
  expect(card_for(question)).to have_no_css("form.bet-pad--live")
end

Then("my draft stake {string} on {string} for {string} should retain keyboard focus") do |stake, outcome, question|
  card = card_for(question)
  expect(card.find('input[name="stake"]', visible: :all).value).to eq(stake)
  expect(card.find("li.bet-pad__section", text: outcome).find("input[type=radio]", visible: :all)).to be_checked
  expect(card.find("form.bet-pad--live")).to be_visible
  expect(evaluate_script("document.activeElement === window.countdownDraftCard.querySelector('button.bet-pad__button')")).to be(true)
  expect(evaluate_script("window.countdownDraftCard.isConnected")).to be(true)
end

Then("the recovered pool for {string} should contain {int} credits") do |question, amount|
  expect(card_for(question)).to have_css(".clip-card__pool strong", exact_text: "#{amount} credits")
end

When("I watch the countdown for {string}") do |question|
  watch_countdown(question)
end

When("I watch {string} with slow card refresh replies") do |question|
  watch_countdown(question, delay: 2200)
end

When("I watch {string} with a delayed open recovery") do |question|
  watch_countdown(question, delay: 4200)
end

Then("countdown recovery should never have reopened the closed pad") do
  expect(evaluate_script("window.countdownRecovery.delayedOpen")).to be(true)
  expect(evaluate_script("window.countdownRecovery.reopened")).to be(false)
end

When("the countdown for {string} will lock in {int} seconds") do |question, seconds|
  market = market_named(question)
  market.update_columns(locks_at: seconds.seconds.from_now)
  reconnect_countdown(question,
    "data-countdown-locks-at-value": market.locks_at.iso8601(3),
    "data-countdown-server-now-value": Time.current.iso8601(3))
  expect(card_for(question)).to have_css("button.bet-pad__button:enabled")
end

When("the countdown viewport is {int} pixels wide and {int} pixels tall") do |width, height|
  page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width:, height:, deviceScaleFactor: 1, mobile: false)
  expect(evaluate_script("[window.innerWidth, window.innerHeight]")).to eq([ width, height ])
end

After("@countdown_viewport") { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

When("I watch {string} with its first card refresh failing") do |question|
  watch_countdown(question, failures: 1)
end

When("I watch {string} while card refreshes are unavailable") do |question|
  watch_countdown(question, unavailable: true)
end

When("I watch {string} with a stalled card refresh") do |question|
  watch_countdown(question, stalled: true)
end

When("{string} expires before its countdown connects") do |question|
  market = market_named(question)
  market.update_columns(locks_at: 1.second.ago)
  # Deliver an open card after its deadline, rather than calling the controller's lock method.
  reconnect_countdown(question,
    "data-countdown-locks-at-value": market.locks_at.iso8601(3),
    "data-countdown-server-now-value": Time.current.iso8601(3))
  expect(card_for(question)).to have_css(".bet-pad--live button:disabled")
end

Then("the recovered countdown for {string} should show the locked card") do |question|
  expect(page).to have_css("article.clip-card--locked", text: question, wait: 12)
  expect(card_for(question)).to have_no_css("form.bet-pad--live:not(.bet-pad--practice)")
  expect(card_for(question)).to have_content("Locked · practice round, no credits")
end

Then("the countdown should have requested the card {int} time(s)") do |count|
  expect(evaluate_script("window.countdownRecovery.requests")).to eq(count)
end

Then("{string} should offer a countdown retry after {int} attempts") do |question, count|
  within(card_for(question)) do
    expect(page).to have_css(".bet-pad__hint.is-visible", text: "Couldn't update this market.", wait: 10)
    expect(page).to have_button("Retry update", disabled: false)
  end
  expect(evaluate_script("window.countdownRecovery.requests")).to eq(count)
end

Then("the countdown should stop requesting the card") do
  before = evaluate_script("window.countdownRecovery.requests")
  sleep 2.2
  expect(evaluate_script("window.countdownRecovery.requests")).to eq(before)
end

When("card refreshes become available and I retry {string}") do |question|
  execute_script("window.countdownRecovery.unavailable = false")
  within(card_for(question)) { click_button "Retry update" }
end

When("I watch {string} with my device clock offset by {int} minutes") do |question, minutes|
  watch_countdown(question)
  execute_script(<<~JS, minutes)
    const originalNow = Date.now.bind(Date);
    const offset = arguments[0] * 60_000;
    Date.now = () => originalNow() + offset;
  JS
  reconnect_countdown(question)
end

Then("the countdown for {string} should still allow betting") do |question|
  expect(card_for(question)[:class].split).not_to include("is-locked")
  expect(card_for(question)).to have_css("button.bet-pad__button:enabled")
end

When("I background the countdown tab") do
  execute_script(<<~JS)
    window.countdownOriginalWallet = document.getElementById("wallet-balance");
    Object.defineProperty(document, "hidden", { configurable: true, get: () => true });
    document.dispatchEvent(new Event("visibilitychange"));
  JS
end

When("{string} expires on the server while I am away") do |question|
  # The browser's monotonic clock has not advanced to this deadline, as after device sleep.
  market_named(question).update_columns(locks_at: 1.second.ago)
end

When("I resume the countdown tab") do
  execute_script(<<~JS)
    Object.defineProperty(document, "hidden", { configurable: true, get: () => false });
    document.dispatchEvent(new Event("visibilitychange"));
  JS
end

When("I leave the feed through Turbo navigation") do
  step "I open the account menu"
  click_link "How it works"
  expect(page).to have_current_path(how_it_works_path)
end

When("I return to the cached feed") do
  page.go_back
  expect(page).to have_current_path(root_path)
end

When("I select {string} on {string} before countdown closure") do |outcome, question|
  card_for(question).find("li.bet-pad__section", text: outcome).find("input[type=radio]", visible: :all).send_keys(:space)
end

Then("every live betting control on {string} should be disabled") do |question|
  expect(card_for(question)).to have_no_css(".bet-pad--live :is(button, input, select, textarea):enabled", visible: :all)
end

When("I try Enter and Space on {string} after countdown closure") do |question|
  page.driver.browser.action.send_keys(:enter).send_keys(:space).perform
  # Also exercise the custom handler directly through DOM events on the disabled button.
  execute_script(<<~JS, card_for(question))
    const button = arguments[0].querySelector("button.bet-pad__button");
    for (const key of ["Enter", " "]) button.dispatchEvent(new KeyboardEvent("keydown", { key, bubbles: true }));
  JS
end

Then("the countdown page should not have submitted a bet") do
  expect(evaluate_script("window.countdownRecovery.submissions")).to eq(0)
  expect(current_user.bets.count).to eq(0)
end

When("I remove {string} before its scheduled refresh") do |question|
  execute_script("arguments[0].remove()", card_for(question))
end

Then("the countdown should not request the removed card") do
  sleep 1.2
  expect(evaluate_script("window.countdownRecovery.requests")).to eq(0)
end

When("I remove {string} during its card refresh") do |question|
  expect(page).to have_css("html[data-countdown-requests='1']", visible: :all)
  execute_script("arguments[0].remove()", card_for(question))
end

Then("the removed card refresh should be aborted without retrying") do
  expect(page).to have_css("html[data-countdown-aborts='1']", visible: :all)
  sleep 1.2
  expect(evaluate_script("window.countdownRecovery.requests")).to eq(1)
end
