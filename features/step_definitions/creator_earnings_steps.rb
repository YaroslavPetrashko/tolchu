Then("my creator earnings total should be {credits} credits") do |amount|
  expect(find("#creator-earnings-total").text(:all)).to eq(helpers.credits(amount))
  expect(page).to have_css("#creator-earnings-total .credit-amount svg")
end
