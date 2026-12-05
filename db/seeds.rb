# Demo data for local development and the Heroku deployment.
#
#   bin/rails db:seed              # locally
#   heroku run bin/rails db:seed   # production
#
# Safe to re-run: it does nothing if the demo creators already exist.
# The first live clip in the feed locks 5 minutes after seeding; the second and every other live clip get
# the full 10-minute window (no betting window runs longer than ten), so the second clip opens on 10:00. Each settles itself on its sealed answer the moment it locks.
# To get fresh live markets, run `bin/rails db:seed:replant`.
# Everything goes through the real services (User.register, Betting::PlaceBet,
# Markets::Lock/Resolve), so balances, pools, and the ledger stay consistent.
#
# Clips are free stock footage from Mixkit (https://mixkit.co/license/#videoFree),
# streamed from their CDN. Correct answers are noted per clip so the demo
# creators can settle markets truthfully.

DEMO_PASSWORD = "password123".freeze

if User.exists?(username: "StuntLab")
  puts "Demo data already loaded. Skipping."
  return
end

def demo_user(username)
  User.register(username:, email_address: "#{username.downcase}@tolchu.app", password: DEMO_PASSWORD).tap do |user|
    raise "Could not create #{username}: #{user.errors.full_messages.to_sentence}" unless user.persisted?
  end
end

def clip(id)
  "https://assets.mixkit.co/videos/#{id}/#{id}-720.mp4"
end

def post_market(creator:, question:, clip_id:, freeze_at:, outcomes:, closes_in:, description: nil, answer: nil)
  creator.created_markets.create!(
    question:, description:, video_url: clip(clip_id), freeze_at:, locks_at: closes_in.from_now,
    outcomes_attributes: outcomes.map { |label| { label: } }, sealed_answer_label: answer
  )
end

def bet!(user, market, outcome, stake)
  result = Betting::PlaceBet.call(user:, market:, outcome_id: market.outcomes.find_by!(label: outcome).id, stake:)
  raise "Seed bet failed: #{result.error}" if result.failure?
end

def settle!(market, winner)
  Markets::Lock.call(market:)
  result = Markets::Resolve.call(market: market.reload, winning_outcome_id: market.outcomes.find_by!(label: winner).id)
  raise "Seed settlement failed: #{result.error}" if result.failure?
end

ActiveRecord::Base.transaction do
  stunt_lab = demo_user("StuntLab")
  court_vision = demo_user("CourtVision")
  fan = demo_user("fan")
  crowd = %w[alice bob carol dan erin frank grace].map { |name| demo_user(name) }
  alice, bob, carol, dan, erin, frank, grace = crowd

  # --- Live markets (open for betting) ------------------------------------
  # The feed lists live clips by deadline, then by age: the corgi comes first, then the jumper with
  # the full ten minutes on its timer, then the other ten-minute clips in the order they're posted.

  corgi = post_market(
    creator: stunt_lab, question: "Does the corgi catch the ball?", clip_id: 45868, freeze_at: 2.6,
    outcomes: [ "Snags it", "Runs right past it" ], closes_in: 5.minutes, answer: "Runs right past it"
  )
  bet!(alice, corgi, "Snags it", 40)
  bet!(bob, corgi, "Runs right past it", 25)
  bet!(grace, corgi, "Snags it", 20)

  # Answer: Buckets (the pull-up drops clean through the net).
  jumper = post_market(
    creator: court_vision, question: "Will #67's pull-up jumper drop?", clip_id: 44468, freeze_at: 3.1,
    outcomes: [ "Buckets", "Brick", "Blocked" ], closes_in: 10.minutes, answer: "Buckets",
    description: "One-on-one, defender closing out hard."
  )
  bet!(alice, jumper, "Buckets", 60)
  bet!(bob, jumper, "Brick", 40)
  bet!(carol, jumper, "Blocked", 25)
  bet!(dan, jumper, "Buckets", 30)
  bet!(fan, jumper, "Brick", 20)

  bowling = post_market(
    creator: stunt_lab, question: "Strike, or pins left standing?", clip_id: 49117, freeze_at: 4.5,
    outcomes: [ "Strike", "Pins left standing" ], closes_in: 10.minutes, answer: "Pins left standing"
  )
  bet!(carol, bowling, "Strike", 35)
  bet!(frank, bowling, "Pins left standing", 30)

  dunk = post_market(
    creator: court_vision, question: "Does he throw it down?", clip_id: 2285, freeze_at: 6.0,
    outcomes: [ "Dunks it", "Lays it in", "Misses" ], closes_in: 10.minutes, answer: "Dunks it"
  )
  bet!(dan, dunk, "Dunks it", 45)
  bet!(erin, dunk, "Lays it in", 25)
  bet!(grace, dunk, "Misses", 15)

  swish = post_market(
    creator: court_vision, question: "Nothing but net?", clip_id: 13733, freeze_at: 0.8,
    outcomes: [ "Swish", "Rims out" ], closes_in: 10.minutes, answer: "Swish"
  )
  bet!(alice, swish, "Rims out", 30)
  bet!(frank, swish, "Swish", 30)

  wall_flip = post_market(
    creator: stunt_lab, question: "Does he land the flip off the wall?", clip_id: 21756, freeze_at: 2.0,
    outcomes: [ "Lands on his feet", "Crashes down" ], closes_in: 10.minutes, answer: "Lands on his feet"
  )
  bet!(bob, wall_flip, "Lands on his feet", 50)
  bet!(carol, wall_flip, "Crashes down", 20)

  # --- Locked early (settles itself on its sealed answer at the next page load) --

  # Answer: Scores.
  drive = post_market(
    creator: court_vision, question: "Does #67 finish at the rim?", clip_id: 44465, freeze_at: 4.3,
    outcomes: [ "Scores", "Misses", "Gets blocked" ], closes_in: 10.minutes, answer: "Scores"
  )
  bet!(carol, drive, "Scores", 50)
  bet!(frank, drive, "Gets blocked", 40)
  bet!(grace, drive, "Misses", 10)
  Markets::Lock.call(market: drive)

  # --- Settled markets ------------------------------------------------------

  # Answer: Feet first.
  pool_jump = post_market(
    creator: stunt_lab, question: "Feet first or head first?", clip_id: 23078, freeze_at: 2.8,
    outcomes: [ "Feet first", "Head first", "Chickens out" ], closes_in: 10.minutes
  )
  bet!(fan, pool_jump, "Feet first", 50)
  bet!(alice, pool_jump, "Head first", 40)
  bet!(bob, pool_jump, "Chickens out", 30)
  bet!(carol, pool_jump, "Feet first", 25)
  settle!(pool_jump, "Feet first")

  # Answer: Clears it clean.
  horse = post_market(
    creator: stunt_lab, question: "Clean round or knocked rail?", clip_id: 45835, freeze_at: 3.6,
    outcomes: [ "Clears it clean", "Knocks a rail", "Refuses the jump" ], closes_in: 10.minutes
  )
  bet!(fan, horse, "Knocks a rail", 30)
  bet!(dan, horse, "Clears it clean", 60)
  bet!(erin, horse, "Refuses the jump", 10)
  settle!(horse, "Clears it clean")
end

puts "Seeded #{User.count} users and #{Market.count} markets."
puts "Demo logins (password: #{DEMO_PASSWORD}): fan@tolchu.app, stuntlab@tolchu.app, courtvision@tolchu.app"
