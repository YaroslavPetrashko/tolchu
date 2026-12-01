# Steps for the desktop feed. Scenarios tagged @desktop run in a laptop-sized window; the rest keep the phone size.

PHONE_WINDOW = [ 430, 932 ].freeze
DESKTOP_WINDOW = [ 1280, 800 ].freeze
LONG_QUESTION = ("Does the kid on the scooter clear all nine stairs, clip the last-second rail, bail halfway " \
                 "down, or pull off something nobody has ever seen?").freeze

Before("@desktop") { page.current_window.resize_to(*DESKTOP_WINDOW) }
After("@desktop") { page.current_window.resize_to(*PHONE_WINDOW) }

module DesktopFeed
  def box(element)
    element.evaluate_script("this.getBoundingClientRect().toJSON()")
  end

  def framed_card(question)
    card = find("#market_#{market_named(question).id}")
    card.execute_script('this.scrollIntoView({ block: "start", behavior: "instant" })')
    expect(card).to match_css(".is-in-view")
    card
  end

  # Polls until the block holds, for movement that Capybara's own matchers cannot wait on (a smooth scroll).
  def settled
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + Capybara.default_max_wait_time
    until (held = yield) || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
      sleep 0.05
    end
    held
  end
end
World(DesktopFeed)

Given("{string} posted a playable clip with a 140-character question") do |creator|
  expect(LONG_QUESTION.length).to eq(140)
  post_market(creator: find_or_create_user(creator), question: LONG_QUESTION, outcomes: [ "Clears", "Bails" ])
    .update_columns(video_url: TEST_CLIP, freeze_at: 1.0)
end

Then("the clip for {string} should fit within the feed viewport") do |question|
  frame = box(framed_card(question).find("video"))
  viewport = box(find(".feed"))
  expect(frame["top"]).to be >= viewport["top"]
  expect(frame["bottom"]).to be <= viewport["bottom"]
  expect(frame["width"]).to be >= 240
  expect(frame["height"]).to be >= 300
end

Then("the bet pad for {string} should sit beside its clip without overlapping it") do |question|
  card = framed_card(question)
  clip = box(card.find("video"))
  pad = box(card.find(".bet-pad", match: :first))
  expect(pad["left"]).to be > clip["right"]
  inset = evaluate_script("Math.min(28, Math.max(12, innerHeight * 0.03))")
  expect(pad["bottom"]).to be_within(1).of(clip["bottom"] - inset)
  expect(pad["right"]).to be <= evaluate_script("window.innerWidth")
end

Then("the question {string} should sit beside its clip above the prediction panel") do |question|
  card = framed_card(question)
  clip = box(card.find("video"))
  heading = box(card.find(".clip-card__heading"))
  byline = box(card.find(".clip-card__byline"))
  title = box(card.find(".clip-card__question"))
  pad = box(card.find(".bet-pad", match: :first))
  expect(title["left"]).to be > clip["right"]
  inset = evaluate_script("Math.min(28, Math.max(12, innerHeight * 0.03))")
  expect(heading["top"]).to be_within(1).of(clip["top"] + inset)
  expect(byline["top"]).to be_within(1).of(heading["top"])
  expect(byline["bottom"]).to be <= title["top"]
  expect(title["bottom"]).to be < pad["top"]
end

Then("the feed should credit {string} to {string} beside the question") do |question, byline|
  card = framed_card(question)
  credit = card.find(".clip-card__byline", text: byline)
  expect(box(credit)["left"]).to be_within(0.5).of(box(card.find(".clip-card__question"))["left"])
end

Then("my balance should remain in the floating navigation") do
  balance = box(find(".app-nav #wallet-balance"))
  expect(balance["right"]).to be < box(find(".feed"))["left"]
  expect(page).to have_no_css(".app-header")
  expect(find(".app-brand")).to have_css(".app-brand__time")
  expect(find(".app-nav").evaluate_script("getComputedStyle(this).borderRightWidth")).to eq("0px")
  primary = box(find(".app-nav__item", match: :first))
  [ find(".app-balance"), find(".app-account") ].each do |control|
    bounds = box(control)
    expect(bounds["left"]).to be_within(1).of(primary["left"])
    expect(bounds["width"]).to be_within(1).of(primary["width"])
    expect(bounds["height"]).to be_within(1).of(primary["height"])
    expect(box(control.find("svg"))["left"]).to be_within(1).of(box(find(".app-nav__item svg", match: :first))["left"])
  end
  expect(box(find(".app-brand"))["bottom"]).to be < primary["top"]
  expect(box(find(".app-nav__account"))["top"]).to be > box(all(".app-nav__item").last)["bottom"]
end

Then("the prediction panel should stay anchored and fade between clips") do
  first, second = all("article.clip-card")
  caption = first.find(".clip-card__details")
  original = box(caption)
  pad = first.find(".bet-pad", match: :first)
  original_pad = box(pad)
  original_video = box(first.find("video"))
  expect(caption.evaluate_script("getComputedStyle(this).transitionDuration")).to include("0.18s")
  page.execute_script('document.documentElement.style.scrollSnapType = "none"; window.scrollTo(0, document.querySelector(".feed").clientHeight / 4)')
  expect(settled { box(first.find("video"))["top"] < original_video["top"] - 100 }).to be(true)
  expect(box(caption)["top"]).to be_within(1).of(original["top"])
  expect(box(pad)["top"]).to be_within(1).of(original_pad["top"])
  page.execute_script('window.scrollTo(0, document.querySelector(".feed").clientHeight); document.documentElement.style.scrollSnapType = ""')
  expect(second).to have_css(".clip-card__details", visible: :visible)
  expect(settled { second.find(".clip-card__details").evaluate_script("getComputedStyle(this).opacity") == "1" }).to be(true)
  expect(first).to have_no_css(".clip-card__details", visible: :visible)
  expect(first).to have_no_css(".bet-pad", visible: :visible)
  expect(box(second.find(".bet-pad", match: :first))["top"]).to be_within(1).of(original_pad["top"])
  expect(box(first)["bottom"]).to be <= evaluate_script('parseFloat(getComputedStyle(document.documentElement).scrollPaddingTop)') + 1
end

Then("the empty session should not show a net result") do
  expect(page).to have_no_css("#session-strip .session-bar__net")
end

Then("reduced motion should disable caption animation and the ambient backdrop") do
  page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-reduced-motion", value: "reduce" } ])
  expect(find(".clip-card.is-in-view .clip-card__details").evaluate_script("getComputedStyle(this).transitionDuration")).to eq("0s")
  expect(page).to have_no_css(".clip-card__ambient", visible: :visible)
ensure
  page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [])
end

Then("the 140-character question should be shown in full, clear of its clip") do
  card = framed_card(LONG_QUESTION)
  title = card.find(".clip-card__question")
  expect(title[:class]).to include("clip-card__question--long")
  expect(title.evaluate_script("this.scrollHeight <= this.clientHeight + 1")).to be(true)
  expect(box(title)["left"]).to be > box(card.find("video"))["right"]
  expect(box(title)["bottom"]).to be < box(card.find(".bet-pad", match: :first))["top"]
end

Then("the account menu should offer {string} and {string}") do |link, button|
  expect(page).to have_css('.app-account[aria-expanded="true"]')
  within(".account-menu[open]") do
    expect(page).to have_link(link, visible: :visible)
    expect(page).to have_button(button, visible: :visible)
    expect(page).to have_no_link("Wallet", visible: :visible)
  end
end

When("I follow {string} in the app navigation") do |label|
  destination = find(".app-nav").find_link(label)[:href]
  within(".app-nav") { click_link label }
  expect(page).to have_current_path(destination)
end

When("I open Wallet through the navigation balance") do
  find(".app-nav .app-balance").click
  expect(page).to have_current_path(wallet_path)
end

When("I press Escape") do
  page.send_keys :escape
end

Then("the account menu should be closed") do
  expect(page).to have_no_css(".account-menu[open]")
  expect(page).to have_css('.app-account[aria-expanded="false"]')
  expect(page.evaluate_script('document.activeElement.matches(".app-account")')).to be(true)
end

Then("{string} should be the active app destination") do |label|
  expect(page).to have_css('.app-nav a[aria-current="page"]', text: label)
end

When("I step to the next clip") do
  expect(page).to have_css("article.clip-card", count: 2)
  find('button[aria-label="Next clip"]').click
end

Then("the second clip should fill the feed") do
  expect(page).to have_css("article.clip-card", count: 2)
  second = all("article.clip-card")[1]
  viewport_top = evaluate_script('parseFloat(getComputedStyle(document.documentElement).scrollPaddingTop)')
  expect(settled { (box(second)["top"] - viewport_top).abs <= 1 }).to be(true)
end

Then("the desktop feed should use native page scrolling") do
  expect(evaluate_script("window.scrollY")).to be > 0
  expect(find(".feed").evaluate_script("this.scrollTop")).to eq(0)
  expect(find(".feed").evaluate_script("getComputedStyle(this).overflowY")).to eq("visible")
end

When(/^I scroll down over the (left feed margin|right feed margin|question panel|prediction panel|video)$/) do |area|
  expect(page).to have_css("article.clip-card.is-in-view")
  main = box(find(".app-main"))
  x, y = case area
  when "left feed margin" then [ main["left"] + 4, evaluate_script("innerHeight / 2") ]
  when "right feed margin" then [ main["right"] - 4, evaluate_script("innerHeight / 2") ]
  else
    selector = { "question panel" => ".clip-card__question", "prediction panel" => ".bet-pad", "video" => "video" }.fetch(area)
    bounds = box(find("article.clip-card.is-in-view").find(selector, match: :first))
    [ bounds["left"] + bounds["width"] / 2, bounds["top"] + bounds["height"] / 2 ]
  end
  height = find(".feed").evaluate_script("this.clientHeight")
  page.driver.browser.execute_cdp("Input.dispatchMouseEvent", type: "mouseWheel", x:, y:, deltaX: 0, deltaY: height)
end

Then("the session marker should keep its clip's details out of sight") do
  expect(page).to have_css("#session-strip a.session-tile--pending")
  expect(page).to have_no_css("#session-strip .session-card", visible: :visible)
end

When("I hover the session marker") do
  find("#session-strip a.session-tile").hover
end

Then("a card under the session bar should say {string}, {string} and {string}") do |status, question, pick|
  card = find("#session-strip .session-card", visible: :visible)
  expect(card.find(".session-card__status").text).to eq(status)
  expect(card.find(".session-card__question").text).to eq(question)
  expect(card.find(".session-card__pick").text).to eq(pick)
  expect(box(card)["top"]).to be > box(find("#session-strip a.session-tile"))["bottom"]
  expect(box(card)["right"]).to be <= evaluate_script("window.innerWidth")
end

Then("the app navigation should show {string}, {string} and {string} in a left rail") do |*labels|
  nav = find(".app-nav")
  expect(nav.all("a.app-nav__item").map(&:text)).to eq(labels)
  bounds = box(nav)
  expect(bounds["left"]).to eq(0)
  expect(bounds["height"]).to be_within(1).of(evaluate_script("window.innerHeight"))
  expect(bounds["width"]).to eq(104)
  nav.all("a.app-nav__item").each do |link|
    icon = box(link.find("svg"))
    label = box(link.find("span"))
    expect(icon["bottom"]).to be <= label["top"]
    expect(icon["left"] + icon["width"] / 2).to be_within(1).of(label["left"] + label["width"] / 2)
  end
  expect(nav).to have_css("a.app-balance[href='#{wallet_path}']", visible: :visible)
end
