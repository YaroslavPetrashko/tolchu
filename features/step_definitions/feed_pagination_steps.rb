Given("there are {int} distinct continuation clips") do |count|
  creator = find_or_create_user("ContinuationCreator")
  count.times do |index|
    create(:market, creator:, question: "Continuation clip #{index + 1}?",
                    locks_at: (300 + index).seconds.from_now,
                    video_url: "/test-clips/clip.mp4?continuation=#{index}")
  end
end

Then("the feed should contain {int} continuation clip(s)") do |count|
  expect(page).to have_css("article.clip-card", count:)
end

Then("each continuation clip should appear only once") do
  ids = all("article.clip-card").map { |card| card[:id] }
  urls = all("article.clip-card video").map { |video| video[:src] }
  expect(ids.uniq.size).to eq(ids.size)
  expect(urls.uniq.size).to eq(urls.size)
end

When("the feed continuation link expires") do
  execute_script('document.querySelector("a[rel=next]").href = arguments[0]', root_path(cursor: "expired"))
end

Given("my wallet becomes {int} credits outside the continuation feed") do |amount|
  difference = amount - current_user.balance
  if difference.positive?
    current_user.wallet.credit!(difference, kind: :refund)
  elsif difference.negative?
    current_user.wallet.debit!(-difference, kind: :stake)
  end
end

When("I leave an invalid stake draft in the first continuation clip") do
  recovery_stake("Continuation clip 1?").send_keys(TolchuWorld::SELECT_ALL, :backspace, "1.5")
end

Then("the latest wallet should budget all {int} continuation clips at {int} credits") do |count, amount|
  expect(page).to have_css("#wallet-balance[data-wallet-balance-amount-value='#{amount}']", visible: :all)
  expect(page).to have_css(".bet-pad--live input[name=stake][max='#{amount}']", count:, visible: :all)
  expect(page).to have_css(".bet-pad--live .bet-pad__button:#{amount.zero? ? 'disabled' : 'enabled'}", count:, visible: :all)
  wallet = find("#wallet-balance", visible: :all)
  expect(wallet.text(:all)).to eq(amount.to_fs(:delimited))
  expect(wallet["data-wallet-balance-revision-value"]).to eq(current_user.ledger_entries.maximum(:id).to_s)
end

Then("the first continuation clip should retain its invalid draft") do
  expect(recovery_stake("Continuation clip 1?").value).to eq("1.5")
end
