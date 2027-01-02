# Put your game on Roblox

You need a Windows or Mac computer. Roblox changes its menus now and then; if a name doesn't match, look for the closest one.

## Step 1. Get your account ready (10 minutes, plus waiting)
1. On roblox.com, sign in and open **Settings**.
2. Add and verify your **email**, and turn on **2-Step Verification**.
3. Do the **age check / ID verification**. People 18 and over need it before a game can be public.

## Step 2. Try the game (5 minutes)
1. Open **Roblox Studio** and sign in.
2. Open the file `TickleTheDragon.rbxl`. You should see an island with a big purple dragon.
3. Press **Play** (F5). Not "Run": Run starts the game without your character.
4. Tap **TICKLE!** or press **E** until your dragon sneezes. Run over the treasure.
5. Press **Stop**.

A yellow message that starts with `[Save]` is normal at this point.

## Step 3. Upload it, still private (5 minutes)
1. In Studio, choose **File > Publish to Roblox**.
2. Name it **Tickle the Dragon** and press **Create**. Only you can play it for now.
3. Open the game's settings in Studio, choose **Security**, and turn on **Enable Studio Access to API Services**. Progress now saves.
4. Publish once more with **File > Publish to Roblox**.

## Step 4. Check these before anyone else plays
Play it on your computer, then from the Roblox app on your phone.

- [ ] I see my whole character from behind, with the dragon ahead. Holding the right mouse button turns the view; the mouse wheel zooms.
- [ ] I hear cheerful music, and the **Music** button (top left) turns it off and on.
- [ ] I hear a click when I tickle, a funny sneeze, a ping for treasure and a chime when I buy something.
- [ ] The dragon sneezes by itself in about 25 seconds, and sooner when I tickle.
- [ ] Running over treasure adds coins.
- [ ] Buying an upgrade takes the right number of coins.
- [ ] I claim the daily gift, and cannot claim it twice.
- [ ] I leave, wait one minute, and join again. My coins are still there.
- [ ] After about 4 minutes, Old Grumble sneezes in the middle.
- [ ] The buttons are easy to press on my phone.
- [ ] In Studio, **View > Output** shows no red text while I play.

If there is no sound, check your computer's volume, then look in **View > Output** for yellow lines starting with `[Sound]`.

If one fails, stop and send Claude a screenshot. You can also invite up to 10 Roblox friends as **early testers** before the game is public.

## Step 5. Make the page look good
On create.roblox.com, open your game:
1. Add the icon and the two thumbnails from the `store` folder.
2. Copy the name and description from `store/LISTING.md`.
3. Set the **server size to 8 players**. The game copes with more, but 8 feels best.

## Step 6. Go public
1. Find the **publish / audience settings** and choose players **16 and over**.
2. Roblox asks whether the game contains age-restricted content. For this game the honest answer is **no**. If it shows you a longer questionnaire, the answers are in `docs/REVIEW.md`.
3. Set the game to **Public**. Done!

Share the link with friends first. The first real players tell us what to improve.

Reaching players under 16 has extra conditions, which can include a refundable fee. Wait until the game does well, and read the current rules before paying:
https://en.help.roblox.com/hc/en-us/articles/203313890-How-to-Publish-Public-Experiences-on-Roblox

## Updating the game later
Open the new file, choose **File > Publish to Roblox As**, and pick your **existing** game. Players keep their progress. Changes you make by hand in Studio are replaced by the next file, so ask for them instead.

## Changing the music
Pick a song on https://create.roblox.com/store/audio (by **APMOfficial** is safest), copy the number in its link, and send it to Claude. Roblox's music licence covers the game and videos of it being played, not other uses.

## Every week
Send Claude these numbers from your game's **Analytics** page: the onboarding funnel, average session time, Day 1 and Day 7 retention, and how often people click your icon.

## Later: turn on the shop
Keep the shop off until the game has run for a week without problems. Then, on the **Monetization** page, create two passes: **2x Coins** (try 149 Robux) and **Treasure Magnet** (try 99 Robux). Send Claude the two ID numbers. Test purchases inside Studio cost nothing.

## If Roblox asks you to delete a player's data
Roblox sometimes sends a "right to erasure" message with a player's ID number. This is a legal duty, so don't ignore it. The game keeps two records per player: `player_<ID>` in the data store `DragonSave_v1`, and `<ID>` in the ordered data store `TopHunters_v1`. Delete both, or ask Claude for the exact steps.
