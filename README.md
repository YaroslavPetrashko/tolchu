# Tolchu: know what happens next? Bet on it.

Tolchu embeds **parimutuel micro-betting** in a feed of short video clips. Each clip loops up to the moment right before the
action ("Will the free throw go in?"). You flick one button toward one of 2–4 outcomes, betting locks before the
play, and the card turns green or red once it settles. All stakes go into one shared pool. Correct predictions
split it in proportion to their stakes, minus a flat 5% house fee, so **the house never bets against you**.
Creators turn their own clips into markets and earn a share of the fee that grows with how contested the pool is.

> Tolchu uses free play-money credits. Every account starts with 1,000.

| | |
|---|---|
| **Live app (Heroku)** | https://tolchu-24414638a003.herokuapp.com |
| **Code (GitHub)** | https://github.com/YaroslavPetrashko/tolchu |

## Team

| Name | UNI |
|---|---|
| Yaroslav Petrashko | yp2849 |
| Bailey Kornegay | bk2909 |
| Sherniyaz Bolat | sb5389 |
| Jack Bhalla | jsb2302 |

## Try it in two minutes

Demo accounts (password for all: `password123`):

| Email | Role |
|---|---|
| `fan@tolchu.app` | Bettor with one pending, one won, and one lost prediction |
| `stuntlab@tolchu.app` | Creator of the stunt clips (corgi, bowling, pool jump, horse jump and more) |
| `courtvision@tolchu.app` | Creator of the basketball clips, with one market locked early that settles itself on its sealed answer |

1. **Sign up** (or use `fan@tolchu.app`). New accounts get 1,000 credits.
2. **Scroll the feed.** Each clip plays up to its freeze point and loops back, with its question at the top. Under it, the bet pad
   shows each outcome with `×1.86` (what each credit pays if it wins), its share of the pool, and what your current
   stake would win. The ring around the round button drains as the lock approaches.
3. **Place a bet:** flick the round button toward an outcome. Tap it to change the stake by 1, or hold it to ramp
   The **− / +** buttons change the stake immediately and choose the direction for holding the circle; the circle turns coral in −. Max 100 per market.
   On a keyboard, Tab to an outcome,
   use the arrow keys on the button for the stake, and press Enter.
4. **Watch it settle.** The card shows a countdown and a pill with your pick, stake and multiplier. Tap the pencil
   to change your bet before the lock. Betting closes at the server's deadline; the next card refresh, page visit
   or scheduled sweep settles a sealed result. The card then shows your result and updated balance.
   A segment in the session bar at the top lets you jump back to that clip.
   The settled pill's multiplier shows the actual payout per credit: ×0.00 for a lost prediction.
5. **Navigate with the labeled icons:** bottom tabs on phones and a visible side rail on desktop. Wallet holds
   your balance and prediction history; Studio holds your clips and the Post a clip action. Floating navigation keeps
   your balance and Account menu available across pages; Account contains How it works and Sign out. Desktop uses the green timer-ring Tolchu wordmark and an aligned sidebar with a faint vertical divider, without a top bar.
6. **Post your own market** from **Create** in navigation. Choose/drop a video, or use **Record video** to capture up to 60 seconds with your camera and microphone. Drag the thumbnail strip’s left/right handles to set the start and prediction cutoff; each handle shows its time. Click, drag or scroll inside the strip to inspect frames without changing those bounds. The darkened tail stays hidden from bettors until the result. Play stops at the selected cutoff and restarts from the selected start when pressed again. Seek beyond the cutoff to inspect the reveal. The eye button previews the market with the feed’s player and prediction pad without publishing. Publish stays muted until the required fields and answer are complete. Start with two outcomes, use **+ Add outcome** for up to four, and select the circle beside the ending that actually happens.
   Playback, sound and fullscreen controls sit on the preview; fullscreen keeps the timeline and freeze test available.
   You can also drop a video onto the preview or tap it to open your device’s video picker. Uploads accept MP4, WebM and MOV files up to 100 MB and stay selected after form validation errors. Local uploads live in `storage/` through Active Storage; hosted deployments need a persistent storage service.
   The answer is sealed for automatic settlement after betting closes. Older markets without a sealed answer
   (like *"Does #67 finish at the rim?"*) are settled by hand from Studio. Studio also shows your creator earnings.
   Desktop places the video beside prediction and publishing options; mobile stacks them. Betting windows and optional context stay editable. With `ANTHROPIC_API_KEY` set on the server, **Draft with AI** sends sampled clip frames to Anthropic and suggests the question, outcomes, sealed answer and cutoff. Without a key, manual editing remains available. Studio pairs each market with its pool split and available actions; phase filters help find markets needing a result.

## Features in this iteration

- Accounts: sign up (1,000 starting credits), sign in/out, protected pages
- Countdown recovery: returning from a background tab preserves unfinished stakes, selected outcomes, and open prediction editors while refreshing the pool and server deadline.
- Clip feed: one card per screen, live markets closing soonest first, then markets awaiting a result, then recent
  results. Each clip loops back before the action (at its halfway mark if the creator set no freeze point) and loops
  through the ending once settled, so the feed never sits on a stopped video. Each exact clip URL appears once; **Load more clips** continues in pages of 12.
  The feed includes the 12 most recent results. A session-bar link can still open an older prediction.
- Fast results: no betting window runs longer than 10 minutes. Studio offers 1–10 minutes, the model rejects any
  later deadline, and a migration closes markets that were already open with a longer window 10 minutes after it runs.
- Practice rounds: a settled clip stays playable for guests and for fans who did not bet on it. The result stays
  hidden and the clip keeps looping the setup until they pick; the card then shows whether the pick was right, what
  that stake would have paid, and the ending. Nothing is saved and no credits move. Fans who really bet see their
  result, and creators see the result of their own clips.
- Bet pad: flick to bet, tap or hold to set the stake, live multipliers and payout estimates,
  a draining lock ring, and review screens with mint or red status accents alongside your pick, stake and multiplier.
  Invalid stake drafts survive wallet updates and reconnects; controls respect available credits.
- Directional pads group outcomes with faint outlines and transparent backgrounds around a translucent stake circle. Aiming adds a soft mint edge and light tint to the target while fading the other outcomes. The circle and timer ring follow directional drags; closed markets retain a muted status circle. Pool percentages describe the crowd's stakes.
- Betting: one prediction per market (changeable until the lock), 1–100 credit stake cap, atomic wallet debit,
  hard server-side lock (bets are refused the instant a market locks, even from a stale page), creators can't bet
  on their own clips. Feedback returns to the relevant clip, including clips reached through **Load more**.
- Sealed results: creators seal the real answer when posting; settlement rejects a different answer and pays
  after the lock through bounded page requests or the scheduled sweep
- Live updates: committed pool changes, early locks, results and cancellations reach open cards through
  Action Cable. Each viewer fetches their own controls and wallet; public messages contain no personal state.
- Session bar: one segment per bet since sign-in (four at a time, with looping arrows), the session's net result,
  and a small spark burst when it goes up
- Shared navigation across pages: icon-and-label mobile tabs, a visible desktop rail, and compact balance/account controls.
- Desktop feed uses surrounding space for context and prediction controls; narrower windows use a compact composition with safe space for mobile navigation.
- On desktop, only videos scroll; the active question and prediction controls stay anchored and fade between clips. Scrolling over the surrounding margins or prediction panel also scrolls the feed. Sessions with zero net results hide the session net indicator, including while all predictions are pending.
- SVG playback controls integrate pause and resume in one video interaction, with independent sound control. Clips loop on their own and never play past the prediction freeze point before the result.
- Parimutuel settlement: 5% rake (capped at the losing side so winners never lose money), pro-rata payouts
  rounded down, full refunds with no fee when there's no contest, creator reward of up to 50% of the rake
  scaled by the pool's *contest score*
- Creator studio: post a market with a sealed answer, lock betting early, declare results for older markets,
  cancel and refund, and see ledger-backed lifetime and per-market creator earnings. Markets page 25 at a time.
- Wallet: one receipt per prediction, showing the call, stake, returned credits, net result, date and balance after activity. Credit icons label amounts; title color and result symbols distinguish wins and losses. Bonuses and creator rewards remain individual activity items.
  Menu and Wallet page balances stay synchronized through cached navigation. Activity pages contain 50
  prediction receipts or standalone credits; summary statistics cover all history.
- How-it-works explainer for first-time bettors

Continuation links expire after one hour. Market lifecycle changes can move clips between phases while you
browse; reload the feed for fresh ordering.

## Running locally

**Prerequisites:** Ruby 3.4.13 (see `.ruby-version`; `rbenv install 3.4.13`), PostgreSQL 14+, Bundler.

No local Postgres? Run it in Docker and point Rails at it:

```sh
docker run -d --name tolchu-pg -p 5432:5432 -e POSTGRES_PASSWORD=postgres postgres:16
export PGHOST=localhost PGUSER=postgres PGPASSWORD=postgres   # fish: set -Ux PGHOST localhost (and so on)
```

Add `--pids-limit -1` to `docker run` if the container exits with `fork: Resource temporarily unavailable`
(rootless Podman). After a reboot, `docker start tolchu-pg`.

```sh
git clone git@github.com:YaroslavPetrashko/tolchu.git
cd tolchu
bin/setup --skip-server   # installs gems, prepares databases, and seeds a newly created database
bin/dev                   # http://localhost:3000
```

For an existing checkout, run `bundle install` and `bin/rails db:prepare` after pulling changes. This applies
migrations without resetting existing users, predictions or ledgers.

The demo's first live clip locks 5 minutes after seeding; the second and the rest open on the full 10-minute timer (no betting window runs longer than 10 minutes). Sealed results
settle on requests or the scheduled sweep after that deadline. Re-running `bin/rails db:seed` skips existing demo
creators and does not refresh expired markets. `bin/rails db:seed:replant` wipes the local data and reloads fresh
demo markets while `bin/dev` keeps running. Never run it against a shared or production database.

New clip URLs must use HTTPS with a valid host, or a single-slash root-relative path such as
`/test-clips/clip.mp4`. Plain HTTP, protocol-relative URLs, credentials and backslashes are rejected.
Signed HTTPS query strings are supported. Older records can still be locked, settled or refunded without
re-running publication validation.

Each exact clip URL can be published only once across all creators, including after a market is resolved or cancelled. Existing duplicate markets retain their history. This checks URLs, not video contents: another hosting URL or query string is treated as a different URL.

To try the gestures, use Chrome's device mode (Ctrl+Shift+M) or a phone on the same Wi-Fi:
`bin/rails server -b 0.0.0.0`, then open `http://<your-laptop-ip>:3000`.

On macOS, if `bundle install` fails to link native gems with `unknown architecture arm64e.x1-macos`, point
the compiler at the 26.x SDK: `export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk`.

## Testing

RSpec and Cucumber default to `RAILS_ENV=test`; their helpers reject other values before loading Rails.
Use a disposable test database connection, separate from development and production. If `DATABASE_URL` is
set, it must point to that test database; setting `RAILS_ENV=test` alone does not change its target.

Browser scenarios tagged `@javascript` require Chrome or Chromium and a compatible ChromeDriver.
Selenium Manager needs network access if it must obtain a driver. Set `SE_CHROME_PATH` to the intended
browser executable when multiple browsers are installed. Other scenarios use Rack without a browser.

On a new, empty test database, prepare the schema without loading demo seeds:

```sh
RAILS_ENV=test bin/rails db:create db:schema:load
```

Run the full suites sequentially for a fresh merged report; avoid concurrent focused runs writing to the
same coverage directory. Use the finished run's output for example counts and coverage figures.

```sh
bundle exec rspec                      # unit, request and real PostgreSQL concurrency specs
bundle exec cucumber --format progress # user stories, including real browser scenarios
bin/coverage-check                     # merged RSpec + Cucumber coverage gate
xdg-open coverage/index.html           # Linux; use open on macOS
RAILS_ENV=test bin/ci                  # full checks using the dedicated test connection
```

`bin/bundler-audit` refreshes its advisory database before checking dependencies and requires network access.
For an explicit offline check, use `bin/bundler-audit check --no-update`; cached advisories may miss newer vulnerabilities.

CI fails when merged line coverage drops below 90%. `bin/coverage-check` runs the same check locally after both
suites; set `MIN_LINE_COVERAGE` to try another threshold.

`bin/ci` runs setup, RuboCop, Brakeman, gem/import-map vulnerability audits, both suites and the coverage gate.
Its setup prepares the selected database and clears logs/tempfiles. A local pass does not establish hosted
CI approval or deployed-code parity; record evidence for the exact release candidate.

`bin/bundler-audit` refreshes its advisory database before checking dependencies and requires network access.
For an explicit offline check, use `bin/bundler-audit check --no-update`; cached advisories may miss newer vulnerabilities.

### User stories (Cucumber)

| Feature file | Story |
|---|---|
| `features/accounts/sign_up.feature` | Sign up and get 1,000 starting credits, with validation for duplicates and weak passwords |
| `features/accounts/sign_in.feature` | Sign in/out, wrong password, protected pages redirect and return |
| `features/feed/clip_player.feature` | In a real browser: the clip loops back before the action (or at its halfway mark when no freeze point is set), keeps looping the setup once betting closes, loops through the ending once settled, betting closes at zero, the stake estimate updates, flick and keyboard bets land in place |
| `features/feed/desktop_feed.feature` | Desktop layout, long questions, dock navigation, clip stepping, session hover cards and the phone fallback |
| `features/feed/countdown_recovery.feature` | Server-based countdowns, bounded retries, background/cache recovery, and disabled betting after lock |
| `features/feed/settlement_wallet.feature` | Winnings and refunds update the menu balance without leaving the feed |
| `features/feed/wallet_ordering.feature` | Delayed replies and cached pages cannot overwrite a newer wallet snapshot |
| `features/feed/live_updates.feature` | Two bettors and a guest receive public pool and lifecycle changes with their own controls and balances |
| `features/feed/pagination.feature` | Load more clips without repeats, recover expired links, and keep wallet budgets current |
| `features/feed/practice.feature` | In a real browser: free practice picks on settled clips, with the result hidden until the pick, no credits moved and no bet saved |
| `features/feed/browse_feed.feature` | Scroll clips with question, outcomes, and pool split. Ordering, locked and settled states, guests |
| `features/betting/place_bet.feature` | Placing a prediction, stake cap, insufficient credits, one bet per market, hard lock, no self-betting |
| `features/betting/pad_recovery.feature` | Recover from invalid input and lost connections, honor available credits across loaded cards, and reuse a stake when editing |
| `features/betting/payouts.feature` | Pro-rata payouts, fee cap, no-contest refunds, creator reward scaled by contest score |
| `features/studio/create_market.feature` | Creators post a clip market with a sealed answer, with validation |
| `features/studio/settle_market.feature` | Lock before the play, declare the result, auto-lock, cancel and refund, only manage your own markets |
| `features/studio/sealed_result.feature` | Pay the published sealed answer on the next refresh after the deadline or an early lock |
| `features/studio/creator_earnings.feature` | Lifetime and per-market creator rewards match the ledger and stay private to their creator |
| `features/wallet/track_predictions.feature` | Pending and settled predictions, a ledger entry for every credit movement |
| `features/learn/how_it_works.feature` | Plain-English explainer of the parimutuel model |

## How it's built

Rails 8.1 · Ruby 3.4 · PostgreSQL · Hotwire (Turbo + Stimulus) · Propshaft and import maps, with no Node build step.

| Piece | Where |
|---|---|
| Parimutuel math (pure Ruby, exhaustively tested) | `app/models/parimutuel.rb`, `app/models/parimutuel/settlement.rb` |
| Every credit movement (row lock + ledger entry) | `app/models/wallet.rb`, `app/models/ledger_entry.rb` |
| Placing and changing a bet atomically | `app/services/betting/place_bet.rb`, `app/services/betting/change_bet.rb` |
| Market lifecycle: lock, resolve, settle sealed answers, cancel | `app/services/markets/` |
| Feed ordering and the session bar | `app/models/market_feed.rb`, `app/models/session_strip.rb` |
| Public invalidation and viewer-specific refresh | `app/channels/market_updates_channel.rb`, `app/javascript/controllers/live_market_controller.js` |
| Bet pad, card and menu views | `app/views/markets/`, `app/views/layouts/_account_sheet.html.erb` |
| Flick-to-bet, countdown ring, session bar, sparks, menu | `app/javascript/controllers/` |

**Invariants the tests enforce:** every user's `balance` equals the sum of their ledger entries; credits are
never created or destroyed by settlement (payouts + creator reward + house take = pool); a winner never gets
back less than their stake; a market settles at most once.

## Deployment (Heroku)

The deployment configuration uses Heroku's Ruby buildpack and Postgres. Migrations run in the release phase
(`Procfile`); `app.json` describes review apps. The owner must confirm the actual app, release SHA and service
configuration before deployment.

`GET /up` checks that Rails boots. Sealed markets are also processed by `bin/rails markets:lock_expired`:
the task locks expired markets, settles in batches of 100, continues past failed records, then exits nonzero
with their IDs. Configure and verify its scheduler separately. Page requests settle at most 10 due markets;
a show/card request considers only that clip, and Studio considers only the creator's markets. There is no
dedicated worker guaranteeing payment at the exact deadline.

## Current scope

AI-generated bets are described in [the proposal](https://github.com/YaroslavPetrashko/tolchu/blob/main/docs/ai-generated-bets.md). This editor uses public clip URLs;
client-side freezing does not prevent downloading
the ending before lock, and sealing an answer does not prevent a creator from knowing it.

## Contributing

We work issue by issue, with one branch and one PR each, and every PR needs one approving review. Labels encode the
type of work, the area of the product, and the urgency against course deadlines.
See [CONTRIBUTING.md](CONTRIBUTING.md).

Planned work (real-time odds, clip uploads, leaderboards, review apps, Lighthouse CI, and more) is tracked in
[GitHub Issues](https://github.com/YaroslavPetrashko/tolchu/issues).

## Credits

Demo clips are free stock footage from [Mixkit](https://mixkit.co/license/#videoFree), streamed from their CDN.
