# Week 1 AI spike: results (24 December 2026)

**Decision input:** Apple's cloud model is good enough to *write* the Coach review once our own code has found the problems. It is not good enough to find them itself. The on-device model is not good enough for either.

## What was tested

- Five of Eduard's already reviewed matches: four Turbo, one Ranked; one win, four losses.
- Two inputs. *Facts*: the match's numbers next to Eduard's own medians on that hero and mode. *Facts + findings*: the same, plus two or three conclusions marked GOOD or PROBLEM.
- The findings were written by hand from the match data and the existing reviews. The stats engine that would produce them does not exist yet, so the test shows how well the model writes from good findings, not how good our findings will be.
- Benchmarks were Eduard's own history, not OpenDota's.
- On-device: 30 runs through the app's framework plus 20 through Apple's `fm` tool; another 30 used findings without the GOOD/PROBLEM labels. Cloud: 20 runs through `fm`, about 3 seconds each.
- No fresh Claude run was made (PLAN.md asked for one). The existing written reviews are the comparison.
- Outputs were checked by reading them against the match data. There was no blind scoring.

## What came out

| | On-device | Cloud, facts only | Cloud, facts + findings |
|---|---|---|---|
| Facts right | No: wrong death counts, called early items late | Mostly: said Broodmother killed him 6 times (it was 5) in both runs | Yes, no wrong number found in 10 reviews |
| Finds the real problem | No | Partly: missed the absent Black King Bar and the harmful Ghost Scepter | Yes, because it was given |
| Advice | Repeats the stats | Vague | Sound and tied to the problem, but adds little Dota knowledge |
| Finished | 2 runs ran away (one filled with timestamps, one overflowed) | 10 of 10 | 10 of 10 |

## What this means for Coach

- Build the stats engine and rules first. They must produce the findings, including Dota-specific ones such as "Ghost Scepter raises magic damage taken".
- Label each finding GOOD or PROBLEM. Without labels the on-device model listed early items as mistakes.
- The prompt still needs work: the cloud model repeats too many numbers and falls back on "adjust positioning".
- Limits: the cloud model has a daily limit per person, shared with their other Apple Intelligence use. Apple does not publish the number. 20 requests in a minute went through. The app needs a "try again tomorrow" state.
- Access: the app needs Apple's approval (a Private Cloud Compute entitlement), which requires the Small Business Program. `fm` only works by hand in Terminal, so it cannot power the app.

## Running it again

1. `python3 build-cases.py && python3 build-prompts.py`
2. `xcrun swift run-on-device.swift cases.json > results-on-device.json`
3. By hand in the Terminal app: `/bin/zsh run-cloud.sh`

## The reviews side by side

First (most predictable) run of each, with findings given.

### Vengeful Spirit turbo loss (9035681840)

**Existing review's advice:** Buy Black King Bar by 14:00 and use Nether Swap to pull an ally out of danger, not only to save yourself.

**Cloud:** You died 10 times, with 5 deaths between 10:00 and 17:00, and bought only damage items after 12:14, which contributed to the loss in 26:47 despite normal farming.

- Good: You maintained normal farm for Vengeful Spirit with 1,085 gold per minute, matching your median of 1,076 across 36 games.
- Good: You dealt 24,534 hero damage, slightly above your median of 24,105 on Vengeful Spirit across 36 games.
- Fix: You died 10 times, exceeding your median of 8 deaths on Vengeful Spirit across 36 games, including 5 deaths between 10:22 and 16:52.
- Fix: You never bought Black King Bar, and every item after Aghanim’s Scepter at 12:14 (Butterfly at 18:00, Daedalus at 19:20, Hydra’s Breath at 22:42, Satanic at 26:30) was damage-focused.
- Next: Buy Black King Bar in future matches on Vengeful Spirit, especially before 12:14, instead of relying solely on damage items like Butterfly or Daedalus.
- Next: Reduce deaths by prioritizing survival between 10:00 and 17:00, targeting the pattern seen with Ogre Magi, Lifestealer, Enchantress, Sniper, and Viper.
- Next: Balance item purchases on Vengeful Spirit by integrating survivability items alongside damage items like Dragon Lance or Aghanim’s Scepter, rather than only damage items post-12:14.

**On-device:** The loss was driven by 10 deaths compared to your usual 8, with five occurring between 10:00 and 17:00, and never buying Black King Bar despite relying on damage items.

- Good: Last hits: 127 (median: 126)
- Good: Hero damage: 24,534 (median: 24,105)
- Fix: Deaths: 10 (median: 8)
- Fix: Never bought Black King Bar; items after 12:14 were all damage items
- Next: Buy Black King Bar before 12:14.
- Next: Reduce deaths to below 10.
- Next: Avoid deaths between 10:00 and 17:00.

### Riki turbo loss (9036988369)

**Existing review's advice:** After two early deaths to Axe, leave the lane and farm elsewhere, and buy Power Treads before 5:00.

**Cloud:** You lost in 22:48 as Riki, dying 10 times (7 to Axe, 5 before 10:00) and contributing only 17% to kills, despite solid farming.

- Good: You secured 101 last hits, exceeding your median of 96 on Riki.
- Good: You dealt 13,565 hero damage, close to your median of 13,788 on Riki.
- Fix: You died 7 times to Axe, with 5 deaths before 10:00, repeatedly returning to the losing lane.
- Fix: Your kill participation was only 17%, with 1 assist compared to your median of 10 on Riki.
- Fix: Power Treads were bought late at 6:49, slowing early mobility and survival against Axe.
- Next: You must avoid the losing lane against Axe and reposition before 10:00 to prevent the 7 deaths.
- Next: You should coordinate earlier team fights or ganks to raise kill participation above 17% and match your median of 10 assists on Riki.
- Next: You need to buy Power Treads earlier than 6:49 to improve early survival and escape Axe.

**On-device:** The combination of multiple deaths to Axe and low kill participation resulted in a loss despite decent last hit and hero damage output.

- Good: Last hits: 101 (median: 96)
- Good: Hero damage: 13,565 (median: 13,788)
- Fix: Axe killed the player 7 times, 5 in lane before 10:00, and the player kept returning to the same losing lane.
- Fix: Power Treads bought at 6:49 were too late.
- Next: Avoid returning to the same lane where Axe is active.
- Next: Buy Power Treads earlier.
- Next: Increase kill participation.

### Muerta turbo win (9033934486)

**Existing review's advice:** Repeat this item order, and keep out of Shadow Fiend’s Requiem range before 17:00.

**Cloud:** You secured the win in 21:33 with Muerta by outperforming your usual economy and building damage, despite dying three times.

- Good: Your gold per minute of 1,684 and building damage of 10,720 were far above your medians of 1,318 and 5,312.
- Good: You bought Mjollnir at 10:39 and Black King Bar at 15:34, which were early compared to typical timings.
- Fix: You died 3 times, and all 3 deaths (at 8:54, 11:22, and 16:14) were to Shadow Fiend.
- Fix: Your kill participation was 46%, which is lower than your usual assists median of 8.
- Next: You should adjust positioning or item usage against Shadow Fiend to prevent the deaths at 8:54, 11:22, and 16:14.
- Next: You should coordinate earlier to improve kill participation from 46% and match your median assists of 8.
- Next: You should maintain the early item timings, such as Mjollnir at 10:39 and Black King Bar at 15:34, while monitoring Shadow Fiend threats.

**On-device:** Excellent game: gold per minute and building damage far above this player's usual, and only 3 deaths.

- Good: Gold per minute 1,684 (above median 1,318)
- Good: Building damage 10,720 (above median 5,312)
- Fix: 3 deaths at 8:54, 11:22, 16:14 to Shadow Fiend
- Fix: Mjollnir at 10:39 and Black King Bar at 15:34 were late
- Next: Buy Mjollnir earlier than 10:39
- Next: Buy Black King Bar earlier than 15:34
- Next: Avoid dying to Shadow Fiend

### Warlock turbo loss (9035282149)

**Existing review's advice:** Target Ogre Magi first with Fatal Bonds and Upheaval, and skip Ghost Scepter against his magic damage.

**Cloud:** You lost in 25:38 as Warlock, dying 6 of 7 times to Ogre Magi and buying Ghost Scepter, which increased the magic damage you took from Ogre Magi.

- Good: You placed 7 Observer and 8 Sentry wards, showing strong vision control.
- Good: You achieved 75 last hits, exceeding your median of 43 on Warlock.
- Fix: You died 7 times, with 6 of those deaths caused by Ogre Magi (9:25, 11:10, 13:00, 17:12, 23:33, 25:17).
- Fix: You bought Ghost Scepter at 12:28, increasing magic damage taken from Ogre Magi.
- Next: Avoid buying Ghost Scepter at 12:28 next match; choose items that reduce magic damage from heroes like Ogre Magi.
- Next: Prioritize countering Ogre Magi specifically, given 6 of 7 deaths (9:25, 11:10, 13:00, 17:12, 23:33, 25:17) came from this hero.
- Next: Maintain your warding pattern (7 Observer, 8 Sentry) but pair it with defensive adjustments against Ogre Magi's magic damage.

**On-device:** The match loss was primarily due to being killed six times by Ogre Magi, with the wrong item choice contributing to the damage taken.

- Good: 7 wards placed
- Good: 13 assists
- Fix: Ghost Scepter was used when Ogre Magi deals mainly magic damage
- Fix: Ogre Magi killed the player 6 of 7 times
- Next: Replace Ghost Scepter with a different item
- Next: Reduce deaths against Ogre Magi
- Next: Review item choices for magic damage scenarios

### Witch Doctor ranked loss (9121449580)

**Existing review's advice:** Against Broodmother, stay near your team and buy Glimmer Cape before Force Staff: you were caught alone repeatedly. Keep placing Observers even after they get removed; you stopped at 9:33.

**Cloud:** You lost the match in 30:54 as Witch Doctor, dying 10 times after 10:00 with 5 deaths to Broodmother and failing to sustain vision or defensive items.

- Good: You secured 44 last hits, exceeding your median of 39 on Witch Doctor.
- Good: You bought Magic Stick at −1:29 and upgraded it to Magic Wand at 1:11, establishing early sustain.
- Fix: You died 10 times, including 5 to Broodmother, and were dead for 6:10 (20% of the game) after 10:00.
- Fix: You stopped placing Observer Wards after 9:33, leaving the map unobserved for the rest of the 30:54 match.
- Fix: You bought Force Staff at 20:35 and Glimmer Cape at 27:33, only after 4 deaths had already occurred.
- Next: Prioritize defensive items like Force Staff or Glimmer Cape before the 4th death, rather than waiting until 20:35 or 27:33.
- Next: Continue placing Observer Wards after 9:33 throughout the 30:54 duration, replacing those removed within 90 seconds.
- Next: Adjust positioning and awareness against Broodmother and other threats to prevent the 10 deaths and 6:10 downtime.

**On-device:** The match loss was primarily due to 5 deaths to Broodmother and stopping Observer Wards after 9:33.

- Good: 10 assists and 44 last hits
- Good: 262 gold per minute
- Fix: 10 deaths after 10:00, 5 to Broodmother
- Fix: stopped placing Observer Wards after 9:33
- Next: Place Observer Wards before 9:33
- Next: Get defensive items before 10:00
- Next: Avoid 5 deaths to Broodmother

# Round 2: the same matches with much more context

Eduard asked whether more context would give better advice. **Partly. It adds real Dota knowledge, but the model still does not reliably find the main problem by itself, and it makes more mistakes.** The stats engine is still needed.

## What was added

- The full match from OpenDota: both teams, item timings, lane, what the player owned at each death, damage taken by type and source. Downloaded for this test only; the tracker data is unchanged.
- What the player's and enemies' abilities do, and what 96 commonly bought items do (OpenDota constants).
- About 11,500 tokens per match, inside the cloud model's 32K. Too big for the on-device model.
- A stricter instruction text, so round 1 and round 2 differ in more than context.

Three versions, two runs each: data alone; data + `coach-notes.md` (one general page, hand-written, same for all matches); data + the match's key problems from round 1.

## What came out

| Match and main lesson | Data alone | + general notes | + key problems |
|---|---|---|---|
| Witch Doctor: no answer to Broodmother | Found, and suggested Ghost Scepter against her physical damage (2 of 2) | Found (2 of 2) | Force Staff and Glimmer Cape (as given) |
| Vengeful Spirit: no Black King Bar | Missed (0 of 2) | Missed (0 of 2) | Yes (2 of 2) |
| Warlock: Ghost Scepter made Ogre Magi's damage worse | Missed (0 of 2) | Missed (0 of 2) | Yes (2 of 2) |
| Riki: kept going back to Axe's lane | Named Axe, not the lane (0 of 2) | Same (0 of 2), although the notes say to change something after two early deaths | Yes (2 of 2 as a mistake, 1 of 2 as an action) |
| Muerta win: repeat it, watch Shadow Fiend | Shadow Fiend, yes | Yes | Yes |

New kinds of error:

- **Counting.** Without the key problems it said Axe killed him 6 times (it was 7) and Ogre Magi 5 times (it was 6), in all 8 of those runs. The deaths were listed, but no totals were given. Our code should always supply totals.
- **Impossible purchases.** Black King Bar (4,050 gold) before 7:22 for Riki, whose whole net worth at 10:00 was 4,652; Aeon Disk (3,000) before 5:25 or 5:39.
- **Mixed-up abilities.** Bloodseeker's Blood Rite credited to Shadow Fiend; Ghost Scepter said to block Sniper's Assassinate, which is magical.
- **Nonsense comparisons.** "You beat your median gold per minute by 1,684" (1,684 was the total). This also happened once with the key problems given.

## What this means for Coach

- Code finds the problems, does all counting, and checks which items were affordable at that time.
- Give the model item and ability facts, but only for the few that matter in that match. The Witch Doctor result shows they help.
- One general page of notes made little difference. Hand-written upkeep should go into rules in code, not a longer prompt.
- Item and ability descriptions are not in the app's bundled data yet; `scripts/update-game-data.sh` would need to add them.
- A smaller, filtered context has not been tested. Test it when the stats engine can produce it.

## Running round 2 again

`python3 -I build-prompts-round2.py <OpenDota matches folder> <OpenDota constants folder>`, then by hand in Terminal: `/bin/zsh run-cloud.sh prompts-round2`. All 30 answers are in `results-pcc-round2/`.
