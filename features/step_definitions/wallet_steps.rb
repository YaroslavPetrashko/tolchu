Then("I should see my prediction on {string} marked {string}") do |question, status|
  within(find(".ledger__entry", text: question)) do
    label, amount = status.split(" ", 2)
    expect(page).to have_css(".ledger__status", exact_text: label, visible: :all)
    expect(page).to have_css(".ledger__net", text: amount) if amount
  end
end

Then("my receipt on {string} should show {int} credits staked and {int} credits returned") do |question, stake, returned|
  within(find(".ledger__entry", text: question)) do
    expect(page).to have_css(".ledger__call", text: "#{helpers.credits(stake)} staked")
    expect(page).to have_css(".ledger__return", text: helpers.credits(returned))
    expect(page).not_to have_css("details")
  end
end
