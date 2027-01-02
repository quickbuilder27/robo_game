# From zero to a live Roblox game

You need a computer (Windows or Mac). Roblox Studio does not run on phones. Menu names move around now and then; if one does not match, look for the closest name.

## 1. Accounts (start this first, checks can take time)
1. Make a free account at roblox.com. Use your real birth date.
2. Verify your email and turn on 2-Step Verification.
3. In account settings, complete the age check / ID verification. Creators 18+ need ID verification to publish publicly.

## 2. Play it on your computer
1. Install Roblox Studio from create.roblox.com and sign in.
2. Open `FeedYourVolcano.rbxl`. You will see an empty island with an orange pad: the volcanoes appear when the game starts.
3. Press **Play** (F5). Choose Play, not **Run**: Run starts the game without your character. Tap STOKE or press E, then run over the gems. Press **Stop** when done.
4. A yellow "[Save]" warning is normal until step 3 below.

## 3. Put it on Roblox (private)
1. **File > Publish to Roblox**, name it "Feed Your Volcano", and create it.
2. In the game's settings, under Security, turn on **Enable Studio Access to API Services**. Progress now saves in Studio too.
3. On create.roblox.com, open the game and set **maximum players per server to 8**. Small servers feel busy and make friends' volcanoes easy to see.
4. Play it from the Roblox app on your **phone**. Most players will be on phones.

5. Work through this checklist before going public. If anything fails, stop and tell Claude what you saw.
   - [ ] The volcano erupts by itself within about 25 seconds, and sooner when you tap.
   - [ ] Running over gems adds coins, and the number at the top goes up.
   - [ ] Buying an upgrade takes away the right number of coins.
   - [ ] Claim the daily gift. It cannot be claimed again the same day.
   - [ ] Leave, wait a minute, rejoin. Your coins and upgrades are still there.
   - [ ] Evolve once. The volcano looks different and bigger.
   - [ ] Play with a friend (Studio's Test tab can also start a local server with 2 players). You each get a volcano and cannot take each other's gems.
   - [ ] All buttons are easy to press on a phone.
   - [ ] In Studio, **View > Output** shows no red text.

## 4. Open it to everyone
Launch with the shop **off** (it already is). With nothing for sale, there can be no payment problems while you find out whether people like the game.

1. On create.roblox.com, fill in the **content maturity questionnaire** honestly.
2. Add an icon and at least one thumbnail. Show a huge eruption with gems flying at the camera. This decides whether anyone clicks.
3. Set the game to **Public**.

New games are shown first to age-checked players 16 and over. Opening it to all ages has extra requirements (2-Step Verification, either a refundable 1,000 Robux fee or two months of Roblox Plus/Premium, and enough engaged players). Read the current rules before paying anything:
https://en.help.roblox.com/hc/en-us/articles/203313890-How-to-Publish-Public-Experiences-on-Roblox

## 5. Turn on the shop
Do this after a week or so without problems. In the game's **Monetization** page, create these. Prices are a starting point to test.

| Kind | Name | Price (Robux) |
|---|---|---|
| Pass | 2x Coins | 149 |
| Pass | Gem Magnet | 99 |

Each one gets an ID number. Send both IDs to Claude, or paste them into `src/shared/Config.luau`. The Shop button stays hidden until at least one is set.

Test each purchase in Studio first: purchases made there are simulated and cost no Robux.

The game can also sell packs of coins, but leave those off. Bought coins could buy luck upgrades that change random gem odds, and Roblox has special rules for that: https://create.roblox.com/docs/production/monetization/paid-random-items

## 6. Updating the game
Open the new `.rbxl`, then **File > Publish to Roblox As** and pick your **existing** game. Player progress is kept. Then use **Restart servers** on the dashboard so everyone gets the update.

Anything you change inside Studio is overwritten by the next file, so ask for changes in `src/` instead.

## 7. Weekly check-in
Copy these from the dashboard's Analytics page:

| Number | What it tells us |
|---|---|
| Onboarding funnel (Joined, First eruption, First gem, First upgrade, First rebirth) | Where new players give up |
| Average session length | Whether the first 10 minutes are fun |
| Day 1 and Day 7 retention | Whether people come back |
| Icon/thumbnail click rate | Whether the picture works |
| Paying users and revenue | Whether the shop is worth it |

Fix them in that order. Do not spend on ads until people come back the next day.
