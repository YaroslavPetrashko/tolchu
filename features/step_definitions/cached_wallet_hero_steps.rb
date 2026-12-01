When("I leave the wallet for the feed through Turbo") do
  visit wallet_path
  expect(page).to have_css(".wallet-hero__balance", text: "50 credits", normalize_ws: true)
  execute_script("window.walletHeroNavigation = true")
  open_app_navigation
  within('.app-nav') { click_link "Watch", exact: true }
  expect(page).to have_current_path(root_path)
  expect(evaluate_script("window.walletHeroNavigation")).to be(true)
end

When("I return to the cached wallet page") do
  execute_script(<<~JS)
    window.restoredWalletHeroes = [];
    document.addEventListener("turbo:before-render", (event) => {
      const hero = event.detail.newBody.querySelector(".wallet-hero__balance");
      if (hero) window.restoredWalletHeroes.push(hero.textContent.replace(/\\s+/g, " ").trim());
    });
  JS
  page.go_back
  expect(page).to have_current_path(wallet_path)
  expect(page).to have_css(".wallet-hero__balance")
  expect(evaluate_script("window.walletHeroNavigation")).to be(true)
end

Then("every restored wallet hero should show {int} credits before rendering") do |amount|
  amounts = evaluate_script("window.restoredWalletHeroes")
  expect(amounts).not_to be_empty
  expect(amounts.uniq).to eq([ "#{amount.to_fs(:delimited)} credits" ])
end

Then("the wallet page and menu should show {int} credits") do |amount|
  expect(page).to have_css(".wallet-hero__balance", exact_text: "#{amount.to_fs(:delimited)} credits", normalize_ws: true)
  expect(find(".wallet-hero__unit").text(:all).strip).to eq("credits")
  expect(page).to have_css(%(#wallet-balance[data-wallet-balance-amount-value="#{amount}"]), visible: :all)
  revision = current_user.ledger_entries.maximum(:id) || 0
  expect(page).to have_css(%(#wallet-balance[data-wallet-balance-revision-value="#{revision}"]), visible: :all)
end

When("I sign in as the next wallet hero viewer") do
  user = find_or_create_user("NextHeroFan", balance: 7)
  step "I open the account menu"
  click_button "Sign out"
  expect(page).to have_current_path(root_path)
  expect(page).to have_no_css(".app-nav .app-balance", visible: :all)
  step "I open the account menu"
  within('dialog[open]') { click_link "Sign in" }
  expect(page).to have_current_path(new_session_path)
  submit_sign_in(user.email_address, TolchuWorld::DEFAULT_PASSWORD)
  expect(page).to have_current_path(root_path)
  @current_user = user
  open_app_navigation
  within('.app-nav') { click_link "Wallet" }
  expect(page).to have_current_path(wallet_path)
  expect(evaluate_script("window.walletHeroNavigation")).to be(true)
end
