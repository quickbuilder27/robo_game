# Review record: Tickle the Dragon, version 2

## What was reviewed

| Stage | What was done | Result |
|---|---|---|
| Developer | Strict type check of all code against Roblox's own definitions | No errors |
| Tester | Five automated test suites (`tests/`): game maths, a full play session, cheating and crowds, save outages, every button and panel | All pass |
| Visual tester | Screens drawn from the real game code at phone, tall phone and desktop sizes (`tools/preview`) | Problems found and fixed, see below |
| Senior reviewer | Re-read of saving, purchases, and everything a player can send to the server | Problems found and fixed |
| Director | Is it clear, funny and worth coming back to? Is it original? | Concept changed from the volcano game |

**Not covered:** these checks ran outside Roblox. Real feel, sound, speed on old phones and Roblox's live saving service can only be checked by playing it: that is Step 4 of the guide.

## Changes in version 2, after the first playtest in Studio

| Reported | Cause | Fix |
|---|---|---|
| Only footsteps, no music | There was no music. Effects used old built-in files | Four songs, a chase song for Old Grumble, a music button, real sneezes, chimes. Songs that won't load are skipped |
| The view is from the character's eyes, not from behind | Not reproduced. The opening view had been lowered to eye level and nothing solid on the map pushes the camera in | Higher view from behind. A guard runs after Roblox's camera and keeps it outside the character, and the character visible |
| Look at animations too | Only the dragon's head moved | Wings and tail move, and flap hard on a sneeze |

## Why the volcano game was dropped
Roblox already has "Raise A Volcano!", with heat, eruptions, a Mega Volcano and a collect-and-sell loop. Roblox's Community Standards prohibit content confusingly similar to other creators', and lookalikes are no longer prioritised for recommendations.

## Originality and copyright
- All models are built from simple shapes by our own code. No downloaded models, images, meshes or music.
- Music is from APM Music, which Roblox has licensed for use in Roblox games. Sound effects are free assets by Roblox and Pro Sound Effects in Roblox's library. The ids are in `src/shared/Config.luau`. On 2 January 2027 Roblox's library listed every one of them as public, free and approved.
- The store pictures are drawn from the game's own models. The font (Fredoka One) is open source and available in Roblox.
- Web searches found no Roblox game about tickling or sneezing dragons. Nearest matches: "Sneeze Simulator" (spreading a virus, no dragon) and a small web demo called "Sneeze the dragon". Nothing was taken from either.
- This is a careful check, not legal advice, and no one can promise that nobody will ever complain. Search Roblox for "Tickle the Dragon" yourself before publishing, because Roblox's own catalogue could not be searched from here.

## Roblox rules
- **Paid random items:** none. Nothing bought with Robux is random or changes luck. There is no coin pack, because coins can buy luck. Real odds are shown to players anyway.
- **Birds** are bought with coins earned in the game, and players see exactly what they get.
- **Purchases** use Roblox's own purchase window. The shop is off.
- **Player data:** only game progress, stored against the Roblox user ID. No chat, typing or uploads in the game.
- **Honest store page:** the pictures and description show only things that are in the game.

## Answers for the longer content questionnaire
Answer from the questions as you see them. For this version: no violence, no blood, no fear or horror, no crude humour beyond cartoon sneezing, no gambling, no paid random items, no alcohol or drugs, no romance, no strong language, no free-form building or drawing, no trading, not a social hangout, no links outside Roblox.
