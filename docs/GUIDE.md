# From zero to a live Roblox game

You need a computer (Windows or Mac). Roblox Studio does not run on phones. Menu names move around now and then; if one does not match, look for the closest name.

## 1. Accounts (start this first, checks can take time)
1. Make a free account at roblox.com. Use your real birth date.
2. Verify your email and turn on 2-Step Verification.
3. In account settings, complete the age check / ID verification. Creators 18+ need ID verification to publish publicly.

## 2. Play it on your computer
1. Install Roblox Studio from create.roblox.com and sign in.
2. Open `FeedYourVolcano.rbxl`. The world looks empty: that is normal, the island is built when the game starts.
3. Press **Play** (F5). Tap STOKE or press E, then run over the gems. Press **Stop** when done.
4. A yellow "[Save]" warning is normal until step 3 below.

## 3. Put it on Roblox (private)
1. **File > Publish to Roblox**, name it "Feed Your Volcano", and create it.
2. In the game's settings, under Security, turn on **Enable Studio Access to API Services**. Progress now saves in Studio too.
3. On create.roblox.com, open the game and set **maximum players per server to 8**. Small servers feel busy and make friends' volcanoes easy to see.
4. Play it from the Roblox app on your **phone**. Most players will be on phones.

## 4. Open it to everyone
1. On create.roblox.com, fill in the **content maturity questionnaire** honestly.
2. Add an icon and at least one thumbnail. Show a huge eruption with gems flying at the camera. This decides whether anyone clicks.
3. Set the game to **Public**.

New games are shown first to age-checked players 16 and over. Opening it to all ages has extra requirements (2-Step Verification, either a refundable 1,000 Robux fee or two months of Roblox Plus/Premium, and enough engaged players). Read the current rules before paying anything:
https://en.help.roblox.com/hc/en-us/articles/203313890-How-to-Publish-Public-Experiences-on-Roblox

## 5. Turn on the shop
In the game's **Monetization** page, create these. Prices are a starting point to test.

| Kind | Name | Price (Robux) |
|---|---|---|
| Pass | 2x Coins | 149 |
| Pass | Gem Magnet | 99 |
| Developer Product | Bag of Coins | 25 |
| Developer Product | Chest of Coins | 99 |

Each one gets an ID number. Send the four IDs to Claude, or paste them into `src/shared/Config.luau`. The Shop button stays hidden until at least one is set.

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
