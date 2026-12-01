module WalletOrderingHelpers
  def render_wallet_reply(script)
    page.evaluate_async_script(<<~JS)
      const done = arguments[arguments.length - 1];
      import("@hotwired/turbo-rails").then(({ Turbo }) => {
        #{script}
        requestAnimationFrame(() => requestAnimationFrame(() => done(true)));
      }).catch((error) => done(error.message));
    JS
  end
end

World(WalletOrderingHelpers)

When("I open the wallet ordering feed") do
  visit root_path
  execute_script("window.walletOrderingPage = true")
  %w[First Second].each do |name|
    expect(card_for("#{name} wallet clip?")).to have_css(".bet-pad--live.is-enhanced")
  end
end

When("I hold the card reply for {string}") do |question|
  result = page.evaluate_async_script(<<~JS, card_market_path(market_named(question), context: "feed"))
    const done = arguments[arguments.length - 1];
    fetch(arguments[0], { headers: { Accept: "text/vnd.turbo-stream.html" } })
      .then((response) => response.text()).then((html) => {
        sessionStorage.setItem("heldWalletReply", html);
        done(true);
      }).catch((error) => done(error.message));
  JS
  expect(result).to be(true)
end

When("my wallet changes to {int} credits through {string}") do |amount, question|
  difference = amount - current_user.balance
  if difference.positive?
    current_user.wallet.credit!(difference, kind: :refund)
  else
    current_user.wallet.debit!(-difference, kind: :stake)
  end
  result = page.evaluate_async_script(<<~JS, card_market_path(market_named(question), context: "feed"))
    const done = arguments[arguments.length - 1];
    const path = arguments[0];
    import("@hotwired/turbo-rails").then(async ({ Turbo }) => {
      const response = await fetch(path, { headers: { Accept: "text/vnd.turbo-stream.html" } });
      Turbo.renderStreamMessage(await response.text());
      requestAnimationFrame(() => requestAnimationFrame(() => done(true)));
    }).catch((error) => done(error.message));
  JS
  expect(result).to be(true)
  expect(page).to have_css("#wallet-balance", exact_text: amount.to_fs(:delimited), visible: :all)
end

When("I release the held wallet reply") do
  expect(render_wallet_reply('Turbo.renderStreamMessage(sessionStorage.getItem("heldWalletReply"))')).to be(true)
end

When("I queue the wallet render for {string}") do |question|
  step %(I hold the card reply for "#{question}")
  result = render_wallet_reply(<<~JS)
    const hold = (event) => {
      if (event.target.getAttribute("target") !== "wallet-balance") return;
      document.removeEventListener("turbo:before-stream-render", hold);
      const render = event.detail.render;
      event.detail.render = (stream) => { window.releaseWalletRender = () => render(stream); };
    };
    document.addEventListener("turbo:before-stream-render", hold);
    Turbo.renderStreamMessage(sessionStorage.getItem("heldWalletReply"));
  JS
  expect(result).to be(true)
  expect(evaluate_script("typeof window.releaseWalletRender")).to eq("function")
end

When("I release the queued wallet render") do
  expect(render_wallet_reply("window.releaseWalletRender()")).to be(true)
end

When("I save the wallet node before its update") do
  execute_script('window.savedWalletNode = document.getElementById("wallet-balance").cloneNode(true)')
end

When("I restore the saved wallet node") do
  expect(render_wallet_reply('document.getElementById("wallet-balance").replaceWith(window.savedWalletNode)')).to be(true)
end

When("I return to the cached wallet feed") do
  execute_script(<<~JS)
    window.walletPageAmounts = [];
    document.addEventListener("turbo:before-render", (event) => {
      const wallet = event.detail.newBody.querySelector("#wallet-balance");
      if (wallet) window.walletPageAmounts.push(Number(wallet.dataset.walletBalanceAmountValue));
    });
  JS
  page.go_back
  expect(page).to have_current_path(root_path)
  expect(page).to have_css("article.clip-card", count: 2)
end

Then("the restored wallet pages should all show {int} credits before rendering") do |amount|
  amounts = evaluate_script("window.walletPageAmounts")
  expect(amounts).not_to be_empty
  expect(amounts.uniq).to eq([ amount ])
end

When("I sign in as another wallet viewer") do
  user = find_or_create_user("nextwalletfan")
  step "I open the account menu"
  click_button "Sign out"
  expect(page).to have_current_path(root_path)
  expect(page).to have_no_css(".app-nav .app-balance", visible: :all)
  expect(page).to have_link("Sign in", visible: :all)
  step "I open the account menu"
  within('dialog[open]') { click_link "Sign in" }
  expect(page).to have_current_path(new_session_path)
  submit_sign_in(user.email_address, TolchuWorld::DEFAULT_PASSWORD)
  expect(page).to have_current_path(root_path)
  expect(page).to have_no_link("Sign in", exact: true)
  expect(evaluate_script("window.walletOrderingPage")).to be(true)
  @current_user = user
end

Then("both wallet clip pads should allow at most {int} credits") do |amount|
  revision = current_user.ledger_entries.maximum(:id) || 0
  expect(page).to have_css(%(#wallet-balance[data-wallet-balance-amount-value="#{current_user.balance}"][data-wallet-balance-revision-value="#{revision}"]), visible: :all)
  %w[First Second].each do |name|
    form = card_for("#{name} wallet clip?").find("form.bet-pad--live")
    expect(form).to have_css(%(input[name="stake"][max="#{amount}"]), visible: :all)
    expect(form).to have_css("button.bet-pad__button:#{amount.zero? ? 'disabled' : 'enabled'}")
  end
end
