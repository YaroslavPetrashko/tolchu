After("@mobile_account_focus") do
  page.current_window.resize_to(*@navigation_window_size) if @navigation_window_size
end

Given("I use a phone-sized navigation window") do
  @navigation_window_size = page.current_window.size
  page.current_window.resize_to(*PHONE_WINDOW)
end

When("I open the mobile navigation with Enter") do
  find(".app-menu-handle").send_keys(:enter)
  expect(page).to have_css('.app-menu-handle[aria-expanded="true"]', visible: :all)
  expect(page).to have_css(".app-nav .app-nav__item:focus")
end

When("I open Account with Enter") do
  find(".app-account").send_keys(:enter)
  expect(page).to have_css(".account-menu[open]")
  expect(page).to have_css(".account-menu :focus")
end

When("I send Escape to the focused navigation control") do
  page.driver.browser.action.send_keys(:escape).perform
end

Then("Account should close with focus on its mobile navigation button") do
  expect(page).to have_no_css(".account-menu[open]")
  expect(page).to have_css('.app-account[aria-expanded="false"]:focus')
  expect(page).to have_css('.app-menu-handle[aria-expanded="true"]', visible: :all)
  expect(find(".app-nav").evaluate_script("this.inert")).to be(false)
end

Then("the mobile menu handle should have keyboard focus") do
  expect(page).to have_css(".app-menu-handle:focus")
end
