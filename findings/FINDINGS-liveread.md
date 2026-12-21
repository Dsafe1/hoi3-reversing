# Short reads of the running game, 2026-11-10

Read through the Cheat Engine bridge, the method of `FINDINGS-balancing.md`. A new 1936 game was run for 36 hours, then
`Ireland1941_07_16_07.hoi3` was loaded and run for 3. Addresses are rvas unless marked VA. *Confirmed* here means seen in
the running game.

## 1. The generator is not re-seeded in play (confirmed)

The record and `FINDINGS-landbattle.md` section 3 said every hour starts a fresh stream. It does not, in single player:

- `ReseedGlobalRandom` (`0x6A2ED0`) was hit **no times** in 36 hours of a new game, with a breakpoint on its entry.
- `g_random_draws` (`0x134DA8C`) ran on from 7,771 to 25,530 over those hours, and the saves' `count` runs on as well
  (132,951 to 133,091 over one hour of January 1936; 20,622,004 to 20,623,449 over five of 1940).
- The dword at `0x134DA94` held 86 throughout: the figure `ReseedGlobalRandom` passes to the initialiser (`mov eax,[0x174DA94]`
  VA, then `0xAA2BF0` with the state array in ecx). This is the generator's real seed. The state array at `0x1310F80` is
  not a seed, whatever its record name says.

`RunHourlyTick`'s store of the seed and zeroing of the draws (VA `0x681C3E`-`0x681C79`) is a path single-player does not
reach. `SnapshotRandomState` pushes the draws and that seed into the hour's tick payload each hour, and this path takes them
back. That it is the multiplayer resynchronisation (a reader placed it under "Games out of sync") was **not checked**.

**How many draws.** An ordinary hour made 57 to 175 in the first days. The midnight of 2 January made 14,241, all between the
start of `RunHourlyPass` and the first `ProcessAI` of that hour.

**Replaying an hour** therefore needs the state array and its index (`0x1310F80`, `0x1311940`), dumped live at the start of
the hour. A save cannot supply them.

## 2. The order of the hour (confirmed)

Logged for 36 hours at `RunHourlyPass`, `ProcessAI` and the one execute site of the command queue (`0x689940`):

    CHourlyTickCommand runs -> RunHourlyPass -> the daily pass, on a new day -> ProcessAI x102 -> the commands posted, then the next tick

- **The AI runs after every pass of the hour**, the daily pass included: its 102 entries always came after the hour's draws
  were made. That agrees with the static reading, `CGameState::RunAIPass` being called from `CInGameIdler::Update`, a frame
  after the tick.
- **All 102 countries run in a different order each hour** (36 different orders in 36 hours), the TBB workers of
  `ProcessAIFunctor`. The first few to enter vary, for example `---`, `YEM`, `REB`.
- **The commands they post run after all 102 passes**, before the next tick: 4,264 executed, the last of each hour a
  `CHourlyTickCommand`. Their serials are nearly in order but not quite (34 of 37 hours have a swap, 1275 before 1274), the
  mark of posting from several threads.
- **Neither the AI passes nor the commands drew on the game's generator.** Every one of the 17,759 draws in the log came
  between `RunHourlyPass` and the first `ProcessAI`. A sample of 36 early hours of 1936; the claim is about those.

A loaded game's generator is left alone: at the moment `Ireland1938_08_03_14.hoi3` stands loaded and paused, `g_random_draws` is 2 and
`0x134DA94` is 0, whatever the save's `seed` and `count` say.

## 3. A unit's figures (confirmed)

`CUnit +0xC8` set beside the unit's brigades' `CSubUnit +0x58` definitions, 80 units of 2 or more brigades: **soft, hard, air
attack, defensiveness, air defence, width, strength, supply, fuel and officers are the sum; toughness is twice the sum; piercing
is the best brigade's; softness is the mean, truncated.** 80 of 80 on each.

## 4. List orders only memory holds (confirmed for a new game)

Paused on 2 January 1936 at 12:00, with nothing changed hands yet:

- `CCountry +0xCF0` (owned), `+0xD00` (controlled), `+0xD10` (cores) and `+0xD80` (naval bases) are **in province-number order**
  for every country of 2 or more: 76, 76, 90 and 40 of them.
- `CMapProvince +0x2B8` (the units in a province) is **in order of arrival**, at the end as a unit comes. A headquarters
  the AI makes in the first hours stands after the divisions already there, so the list is neither by id nor by order of battle:
  province 1964 holds its theatre, Eastern Command, Home Counties Area, 12th Division, London District, 1st London Division and
  then the new 2nd Army Group.

The factions held one member each on that date, so that list was not tested.

## 5. Italy's organisation in 1941 (confirmed)

`CCountry +0xD90`'s entry 70 (`LAND_ORGANISATION`) for Italy is 50. It comes from one of its two `CTriggeredModifier`s at
`+0x658`; the file's only land-organisation entry that fits a country in that state is `veteran_army` (`land_battles_fought =
250`, `land_organisation = 0.05`), and the save gives Italy 251. Entries 71 and 72 (air and naval organisation) are 0, so the
5% is not on every kind of brigade, as was thought. The ratio is 1400, at its cap. The save check's 44.100 against 42.000 is
this modifier.

## 6. The AI's attack odds (confirmed)

`CAIUnit::EstimateAttackOdds` read at both of its value exits (`0x4D9E02`, `0x4D9E1E`) with its arguments, 232 calls, 16 July
1941 08:00 to 10:00, Germany and the Soviet Union. Each side's `D` is `toughness (theirs: defensiveness) x +0xF0 x +0xF8`, which
is `combat_defend_product` and `landing_defend_scale`, read at VA `0x7E9C34` in the live base.

Set beside OpenHOI3 from the same save, unit list for unit list: 81 estimates compare, and every one lies within 11%, half of them
within 4%. Germany's single-unit estimates are within 0.5% with one exception of 1.7%. The Soviet Union's stand about 4% high, by
a term not found. Of the other 151 calls, 18 repeat one already compared and 133 have a list of units OpenHOI3 did not try, its candidates coming in another order or its picks differing (the cause was not traced).

## 7. A land battle's hour, against OpenHOI3 (confirmed)

The first hour of `Ireland1938_08_03_14.hoi3`, loaded and run in both. The generator's whole state (the 624 words at `0x1310F80`, the index at
`0x1311940`, the draws) dumped at the entry of `CCombat::Tick` (`0x16EBE0`) for every battle, and put into OpenHOI3 at the same point; each battle's
fronts and reserves, then `CLandCombatant::FireUnit` (`0x16ADC0`) with its unit, the side's stream `*random`, the draws and the unit's four products, then
each brigade after the hour.

- Battle at 5597 and at 7510: **every figure the same** - the fronts and reserves, the streams `x`, the draws at every shot, and all brigades' strength and
  organisation to the thousandth.
- Battle at 5638: the same, but for one brigade of unit 4658, 26.789/22.065 against 26.804/22.154. The unit's product was the same, but the enemy's
  (850/1700 against 848/1698) was not: **experience, which is rolled in the unit's hour before the battles**, on draws not restored here.
- The modifiers on every unit, read off `CUnit +0xDC`: 6 experience, 8 territorial pride, 10 dug in, 1 leader, 5 stacking, 14 river, 18 combined arms,
  25 terrain, 26 weather, 27 night, 17 several battles. China's 8, +200, is the triggered modifier `desperate_defence` (`lost_national = 0.3`), which a load
  had been testing before the count that answers it; the rest are as OpenHOI3 makes them.
- A bombing is not yet the original's: from one generator, OpenHOI3 draws 33 and 75 where the original drew 32 and 86 (a third, 73, agrees).
- **Not shown**: the first front of a new battle, a reserve coming up, tactics chosen. No battle both games had going needed them: the two new ones (7511, 5596)
  came of a move only the original's AI made.

## 8. Controlling the running game from outside (confirmed)

Two bytes of `CInGameIdler`, written from Cheat Engine with the game in single player. **Pause**: `+0x12D8` = 1. **Unpause**: `+0x12D9` = 1 and `+0x12D8` = 0, what
`CInGameIdler::Unpause` stores. To stop on an exact hour, a breakpoint on `RunHourlyPass` (`0x282630`) sets the pause when the tick reaches the target; that hour
then finishes and no other starts. **Save**: `+0xAB0` = 1, the autosave request, which is honoured while paused: `autosave.hoi3` was written within ten seconds,
dated 1938.8.3.16 and complete.

That save's `seed` is -1514471307 and its `count` 885. `seed` in a save is **the first word of the generator's state array** (`0x1310F80`), which the paused game
held at the same value with its draws at 885, and not the figure the generator was made from (`0x134DA94`).

## 9. A land bombing's hour, against OpenHOI3 (confirmed)

The hour after the save of section 8, `CCombat::Tick` dumping the generator for each battle, `CBomberCombatant::FireUnit` and `CSubUnit::BombProvince` logged. Three
land bombings both games had going: at 5639, 5596 and 7514, seven wings in all. With two things mended in OpenHOI3 every wing's products and list of targets, every
draw up to the next battle, each wing's and each bombed unit's strength and organisation after the hour, and the province's goods and buildings are the same.

- **Mission efficiency**, modifier 7 on each wing (+200 here): OpenHOI3 had no name for the bombing orders, so a country's efficiency at them was never added.
- **An air group that has flown off its carrier**: section 4 of `FINDINGS-organisation.md` is right that room is then the air base of the province the carrier is in. Two
  carrier groups over China got their organisation back at a quarter, because the carrier was at sea with no air base; OpenHOI3 treated any group of a carrier as uncrowded.

A fourth bombing, at 5637, began only in the original: an order only its AI gave.

## 10. A battle in the air, against OpenHOI3 (confirmed)

No save held a battle in the air with both sides still in it, so the game was run on from `Ireland1936_02_02_04.hoi3` and stopped by itself on the first one, over
province 4475, and saved. Logged for the hour after: the generator at `CCombat::Tick`, each side at `CAirCombatant::Attack` (`0x16D750`) and each `CAirCombatant::PickTarget`
(`0x16D620`). **Every product, every draw of both sides, and every wing's strength and organisation after the hour are the same**, with no change to OpenHOI3's rules.

**The first attempt differed, and the difference is a load's.** A wing's remembered target (`CSubUnit +0xB8`/`+0xBC`, with `+0xC0`) is not in a save, so a game going on keeps
it and a game loaded picks again, spending two draws a wing, as the original's load does by `FINDINGS-savedbattle.md`, A.6. Carried across by hand for the test, it
matches.

## 11. A battle at sea, against OpenHOI3 (confirmed)

The game was run on from `Ireland1937_11_02_21.hoi3` to the first battle with ships on both sides, six Japanese against one Chinese in sea zone 11927, and saved. Logged for
the hour after, its third: the generator at `CCombat::Tick`, each side at `CNavalCombatant::Attack` (`0x167930`) with every ship's products, strength, organisation
and distance (`CSubUnit +0xC8`), and each `CSubUnit::PickTarget` (`0x1675D0`). **Every figure and every draw is the same**, and every ship after the hour, with no change to OpenHOI3's rules.

**The hour before differed for reasons of a load, not of a rule.** A load draws every ship up afresh about 100 out (`FINDINGS-savedbattle.md`, A.6, in the original and in OpenHOI3), so
a saved `current_distance` of 12 came up as 122 and two ships out of reach shot nothing. For the test each ship's target, distance and experience were carried across
by hand; experience because the roll for it comes before the battles, on draws not restored here.

**Not shown**: a battle's first hour, and breaking off.

## 12. A save started with nobody at the machine, and what a load runs before its first hour (confirmed)

Read and tried in the running game on 2026-11-10, the window behind everything else. `probes/hoi.lua`, `probes/hoiseries.lua` and `probes/game.ps1` are the working copy.

**A front-end button is its handler called on the main thread.** Input cannot be fed in: the DirectInput read (`CDirectInputMouse::Poll`, `0x74E780`) is not called at all with the window in the background, and a posted window message is ignored. A breakpoint at the top of `CFrontEnd::Update` (`0x2EDD60`) sets EIP to a small stub (`pushad`, `pushfd`, the arguments, `mov ecx, this`, the call, `popfd`, `popad`, `jmp` back to the top of `Update`). The view is `views[n]` from the frame's own ECX. In order: `CFrontEndState::OnSinglePlayerButton` on view 0, `CGameSetup::OnSavedGamesTab` on view 3, `CSavegameItem::OnClicked` on the row, wait for `load_pending` clear and `save_loaded` set, `CGameSetup::OnPlay` on view 3. A row is found by the table its `OnClicked` sits in and carries its file name at `+0x28`. From the main menu to a game standing paused at its hour took under 30 seconds on a save of 1941. `game_speed` (`+0xBEC`) written from outside is honoured at once: index 0 advances no hour, 2 about one a second, 4 about fifty.

**A breakpoint callback that returns 1 must continue the thread itself**, or the game stands frozen at the breakpoint. Cheat Engine's Lua state outlives the game, so what points into the old process has to be made again after a relaunch.

**Two AI passes before the first hour.** Counted on `Ireland1941_07_16_07` from before Play until the game stood paused: `ProcessAI` 204 times for 102 countries, every one at the save's own tick, two a country; `CAIUnit::Tick` 192 times for 96 agents, so each agent ticks in both; `CAIUnit_ManageLandUnits` 96 times, once an agent. **Every agent exists when the first pass begins.** `unit_pass_done` reads 0 and `theatres_changed` 1 at the first pass and 1 and 0 at the second, as the record's step 5 of `ProcessAI` says for a loaded game. Which pass runs the land block was not logged; that a new agent's full pass falls in the first is inferred from the agent's rule.

So a save written after entering already holds those passes' orders: set beside the save it was loaded from, the same units carry 167 new ways, by unit name, none of them walked. **The units' numbers change on a load**, so two saves either side of one are matched by country, name and level.

**Not shown**: where the agents are made before the first pass; a new game's count, only a load's was taken.

## 13. The order a load leaves the units in, and the garrison step (confirmed)

Read on 2026-11-10, on the game standing paused after a load of `Ireland1941_07_16_07`, and set beside OpenHOI3's first pass on the same save.

**A country's unit list after a load is the save's tree walked children first.** `CCountry +0xBAC`, read whole for every country, against the save: 65 of 71 countries the same, and the other six the same but for the units waiting to be placed, which the save lists at the end. So divisions come before their corps, a corps before its army. Everything built on the list follows it: `CAIUnit +0x11C` (land units) and `+0x12C` (committed divisions) are that order. In Chile the same positions are filled by the units taken in this order, so a different order gives every division a different province. That a unit made in play goes on the end is inferred: none was made between the load and the read.

**`CAIUnit_FillGarrisons`' candidate test**, on the listing:

- Each target wants the number of garrison divisions over the targets, the first remainder ones one more; that number is the vector's size, not the split's count.
- A candidate is judged by where it is **bound** - its destination, or where it stands with none. That province must be in the target's area (or the target's area be a focus area), not be the target, not be held by an enemy, the rebels or under an undeclared war, and not be threatened.
- Unless the target is threatened, where that province is itself a target of the list and scores above nought, the candidate is passed over when `have(target) + (1, none at a depot) >= standing(there) - (1, none where the target scores more or is a depot)`.
- Least squared distance x 16, in single precision, doubled for a role 5 army leaving a higher-scored target; a tie goes to the earlier unit; only one that can reach the target.
- The pick takes one off `have` where it was bound for a target, or off `have` and `standing` where it stood in one with no destination, and counts as sent whatever `MoveUnit` answers.

**`CountUnitsAtPositions`' callers**: the line passes every committed division, garrisons included; the garrison step its garrison divisions and any land unit; the reserve its held-back divisions and any land unit. A unit standing in a record and bound for a province no enemy holds is counted nowhere.

Set against the original's first pass on that save, with the order and the garrison step as read: of the 167 land units the original gave a way, 57 the same way in OpenHOI3 where it was 35; 77 ways the original did not give where it was 140.

**Not shown**: the rest of the 110 the original gave and OpenHOI3 does not match, most of them the Soviet Union's and Germany's; the allies' half of the count, which OpenHOI3 does not make.

## 14. The line's numbers and where headquarters go (confirmed unless marked)

Set beside OpenHOI3's first pass on `Ireland1941_07_16_07`, with the positions of the Soviet agents read from memory.

**`CAIUnit +0x13C` is the committed divisions before the reserve.** Smolensk's held 133, of which 110 are `+0x12C` and 23 `+0x15C`. The split of garrison and line, the allied-soil budget and the garrison vector are all made from it, so the reserve still counts: 133 less 31 garrisons is the 102 the line's wants add up to. With that, all 25 of Smolensk's wants agree.

**A region's `+0x6D` is `ai_prio` in `map/region.txt`** (inferred; the writer was not found). Each province of a marked region scores 100 more, by the province's scale. Mod-able. With it all 11 of Moskva's scores and wants agree.

**`army_combat_value`** counts a country's own units and what it has lent, and not what is lent to it. Manchukuo holds 94096 where counting every unit it has gives 2003691, Japanese units being on loan to it. The record already said so; OpenHOI3 did not.

**The area sum of the split** adds an area's size once per front-worthy front province. The list of areas the routine builds goes unread.

**`CAIUnit_PickProvinceAmongSubordinates`**, against the listing, as the record has it: a child's neighbours are candidates whether or not the child's own province could be reached, and where any child is no garrison the garrisons are left out of the mean. The sum and mean are in single precision. Corps then armies are walked, so each sees where the one below it has just been sent.

**Not shown**: the Far East agent's hold list, 21 where OpenHOI3 has 27.

## 15. The hold list (confirmed)

Every agent's hold list read from memory on the game standing paused after a load of `Ireland1941_07_16_07`, 96 agents, set beside OpenHOI3's: 87 the same, province, score and order, from 54.

- **A subject skips only its puppets' focus areas.** `isSubject` jumps past that block to the theatre's provinces, not past both. Bhutan and Iraq, both vassals, have lists; OpenHOI3 had none.
- **A province can come twice.** The set the objectives and focus provinces go into is asked of the puppets' and the theatre's provinces and not added to. Nanning HQ holds five provinces twice.
- **A rounded score** is `fistp`, so a half goes to the even.
- **The ships in a port's score** are those of the fleets based there, at sea or not.
- **A loaded theatre's `+0x60`** is its own provinces and then its fronts', though a save writes the fronts first. Two positions of one score keep that order.

- **Military access is in a save's pair block**, `military_access=yes`, after `threat`. The Soviet Union's status towards Sinkiang holds it, so Sinkiang is a friend and adds nothing to the threat its neighbouring provinces are scored by. OpenHOI3 dropped the key. With it the Soviet Far East's 21 agree, and 87 of the 96 lists.

**Not shown**: the other nine lists.

## 16. The reserve (confirmed)

`CAIUnit::ManageSubordinates` on the listing, and the three counts of the Soviet Union's and Germany's agents set beside OpenHOI3's: all agree.

- **A division held back by the test goes on `+0x13C` too.** The held-back branch joins the push and goes on to the second push, so `+0x13C` is every division that passed through.
- **At war a division already held back stays held back.** The branch at `0x8B27BA` takes it before any figure is read; the bar for its return further down is dead code.
- **The detach's frontier test was recorded the wrong way round.** Bound for a frontier province a division is passed over where a land battle is on there, or where **fewer than** two land units of more than one brigade stand: `jl` at `0x8B3017`. `FINDINGS-power.md` said `>= 2`, and corrected there.
- A plan's power ratio of nought for them is -1, the lowest bar but one; a negative one is 1.

On the save of July 1941, entering: of the 167 land units the original gave a way, OpenHOI3 gives 88 the same.

**The line's carry** leaves out a position scoring under 1.0 where the scores come to 1.0 or more, as the share does (`0x8C9480`). The Soviet Far East's wants agree with it.

## 17. Which division goes where (confirmed)

`CAIUnit_FillLinePositions`, the send and the pull, on the listing.

- **The send walks the positions in list order.** A position with a want and under its cap, where the division stands, is taken at once. A division bound for a target province away from the hostile routes looks only at positions beside one.
- **The key** is have/want x 100, with the excess over 1 counted again; at war the distance from where the division is **bound** x (have/want + 0.1), x 0.66 for a land battle; less 50 x the terrain figure; then x 0.66 at a depot and beside a hostile route. The order matters: the terrain comes between the multiplications. All single precision.
- **There is no test of have against want** in the send, only have against cap.
- **The pull's fill of the short position is worked out once**, so pulling a division to it does not raise the bar for the next.
- A candidate bound for its own depot under a blocking order is passed over, and the allied-soil budget applies to the pull too.
- `CAIUnit_SendReservesToPosition` sends the nearest fit division, one at a time while the position is short.

On the save of July 1941, entering: of the 167 land units the original gave a way, OpenHOI3 gives 107 the same.

## 18. The fronts on entering, and a division's role (confirmed unless marked)

- **Every theatre's fronts are made again as a loaded game is entered.** Set beside the save it was loaded from, the save written after entering has the same provinces in other orders of fronts and of provinces in them. The agent's area is walked from the fronts, so positions of one score come in that order. Which routine does it was not read. OpenHOI3 remaking its fronts alone puts all 17 of Germany's Ob.kdo positions and their wants at the running game's; running the whole refresh instead moved divisions between theatres and was worse.
- **`CArmy::ClassifyRole` averages the brigade's own softness and speed**, technology in them, and not the type's base figures: 1,324 of 1,327 divisions agree with the running game that way, against 1,289.

**Not shown**: why the reserve of the two largest agents differs by four and two divisions, the rest of their committed lists being the running game's in order.

## 19. Which divisions are held back (confirmed)

`CAIUnit::ManageSubordinates`' detach, on the listing, the committed and held-back lists of all 96 agents read from memory and set beside OpenHOI3's: 95 the same in order.

- **The counter is keyed by where a division stands.** It is read for the province a candidate is bound for and subtracted on a frontier; each division held back by the test or detached adds one to the province it stands in. `FINDINGS-power.md` had it per destination.
- **Below stance 3 the first brigade is not looked at.** The militia +2 and mountain -2 sit behind the stance-3 branch; the other branch jumps past them.
- Many candidates tie, at 2.005 for a whole Panzer division in the line, so the counter is what decides among them.

**Not shown**: the Soviet Smolensk agent's one division that differs.

## 20. Calling off (confirmed)

Phase 3 of `CAIUnit_ManageLandUnits`, on the listing.

- **A land battle always answers that it may be left.** So a defender falling back is called off a losing defence as one that is not.
- **A support attack is stood down when every attacker of its battle has an order that is neither a plain move nor none.** Slot 24 of the order is the test; `FINDINGS-moving.md` had "a blocking order".

**Not shown**: the attack itself, set beside the running game's over hours.

## 21. Who counts at a position, and who is a garrison (confirmed)

Read on 2026-11-10 on the game standing paused after a load of `Ireland1941_07_16_07`, with every key of Germany's line and all 96 agents' garrison marks read from memory.

- **`CAIUnit::CountUnitsAtPositions` counts allies.** For the line, with focus areas and the frontier at war, each other country on `non_hostile_countries` that controls the first province of a focus area has its whole unit list counted the same way. Germany's first position differed by these. With them, all 86 keys the send works out for `Ob.kdo. des Heeres` agree with OpenHOI3's.
- **The garrison targets are kept in descending score.** Both rounds insert through `CList_InsertByDescendingScore`, so a province let in by the second round stands in its place by score, not at the end. Of equals the earlier stays first.
- **A division is taken for a garrison by the agent's frontier, not the country's war.** Soviet tank and motorised divisions are garrisons in Moskva's agent, which borders no fighting.
- **It belongs to a block by where it stands or where it is bound**, and the neighbours looked at for a prepared war are its destination's, or where it stands with none.
- **The garrison step's distance is from where the candidate is bound**, as its other tests are.
- With these, 92 of the 96 agents mark the same divisions as the running game, and on that save OpenHOI3 gives 133 of the original's 167 land ways the same, where it gave 111, and 14 more go to the same province by another road.

**Not shown**: why twelve long Soviet redeployments out of the north take a road 3% longer than OpenHOI3's. Each differs from its first step, the two roads being all Soviet land with no battle on either. Refusing any one province of OpenHOI3's road does not give the original's. Seventy-seven other redeployments on that save agree step for step.

**Not built and not settled**: the test of `CAIUnit_SplitGarrisonAndLine` on CEU3AI `+0x2C`, which read 1 on the Soviet Union, so the walk it guards did not run there.

## 22. Hour by hour after entering, and the strategies (confirmed unless marked)

Read on 2026-11-10 by loading `Ireland1941_07_16_07` hands off, writing a save each hour for 48 hours, and logging the running game.

- **Every country's strategy is made again as a saved game is entered.** `CAIStrategy::Rebuild` is called 100 times at the save's own tick, every country but `---` and REB. `FINDINGS-aistrategy.md` had a loaded strategy kept until the first midnight, and is corrected there. At that midnight only countries owning no province reach the function, and each bails. No agent's `SetArea` runs at it either.
- **Each agent's `SetArea` runs twice on entering**: 192 calls for 96 agents, all at the save's tick.
- **Two runs of the original from one save differ.** After entering they agree on 294 of 298 ways. Over the next six hours, of the 69 land orders one run gave, the other gave 54 the same, and it gave 13 of its own. Nothing was changed between the runs but the breakpoints. In one run Germany attacked province 1750 in the first hour, at stance 2; in the other it did not, though the logged decision for 1750 in the run that did not was odds 1.395 on entering and 1.889 at each of the next two hours, against a bar of 3.0.
- **The attack set beside the running game's.** Germany's theatre goes to stance 3 at the fourteenth hour in both, and its attacks that hour are 1750, 2102 and 1577 in both, with 1395 too in the original: nine divisions in the original, ten in OpenHOI3, eight of them the same. The weights of the 20 target provinces agree in order, and within 1.1 in value.

So on a save of OpenHOI3's own loading the yardstick for hours after entering is the original against itself, not an exact match. Six hours: OpenHOI3 gives 44 of the 73 land orders the same and 20 of its own, against 54 of 69 and 13 between two runs of the original.

**Not shown**: what gave Germany's attack on 1750 in the first hour of that one run, it not being the attack decision logged in the other. And why OpenHOI3 gives 164 orders over 48 hours that the original does not, at least some of which follow a province changing hands at another hour.

## 23. The reserve's ring and the garrison step's records (confirmed)

Read on 2026-11-10 on the running game after a load of `Ireland1941_07_16_07`, from the orders the original gave Italy's Libyan divisions and OpenHOI3 did not: 108 of them in 45 hours, seven divisions sent between 9422 and 5626 every three hours.

- **The moves are the reserve's.** `CEU3AI::MoveUnit` logged with its return address: every one returns into `CAIUnit_PlaceReserves`.
- **The second ring holds only provinces in a real area.** `CAIUnit::RebuildAreaNeighbourProvinces` asks each province's owner area its slot 0 before anything else. Read from memory after entering: Italy's Libyan ring is 9422 and 5626, where five desert provinces out of every supply network would otherwise join it. With them, OpenHOI3 sent the reserve into the desert.
- **The ring's counts are `CountUnitsAtPositions`'**, so a division standing in one ring province and bound for another counts in neither. The busy test is the order's slot 24 alone, so a division on its way is looked at, and it is never sent where it is already bound. Over its room, it goes to the other province, and back again the next pass.
- **The garrison step keeps one record a target.** The hold list names 5484 twice, so the targets do too, and the second record wants a garrison while the first has one. The original sends the Friuli division to it on entering, and that move is why the reserve does not run then. A province is looked up as its last record.
- With these, on that save: entering 136 of the original's 173 land ways the same; six hours after, 53 of 73 against 54 of 69 between two runs of the original; 48 hours, 147 of 299.

**Not shown**: why OpenHOI3 still gives 178 orders over 48 hours that the original does not. Germany's and the Soviet Union's are the most, about two dozen each.

## 24. Falling back from a losing defence (confirmed)

Read on 2026-11-10 on the listing of `CAIUnit_FallBackFromLosingDefences`, with the moves logged with their return address after a fresh load of `Ireland1941_07_16_07`.

- **It ran at the second hour** in the logged run: Soviet 129, 112 and 108 out of 2390, to 2333, 2509 and 2449. The battle's share was 0.774. In the run whose saves the comparison uses it did not, so the comparison counted it as OpenHOI3's alone.
- **The defenders are sent from the back of the side's list.** They are gathered front to back and popped from the end, one to each scored neighbour in turn.
- **A river is a crossing as well as a river edge**, and only across one is a neighbour's holder asked whether it is at war with the country.
- **What keeps the defenders in is a friendly land unit standing beside the province and bound for it**, any country the agent's may operate in. `FINDINGS-moving.md`'s "nobody bound into the province" read as anyone anywhere.
- **A neighbour is scored only where the country may operate in it**: its own side, or a co-belligerent not at war with it.
- **The defenders are not filtered by owner**: an ally's division on the side is sent too. *Not built in OpenHOI3*, which sends only its own.
- The reserve's outnumbered test counts the idle divisions of any country it may operate in, not only its own.

With them OpenHOI3 sends the same three divisions to the same three provinces. Set against the other run's saves, 48 hours give 147 of 299 the same.

## 25. The fleets after entering (confirmed)

Read on 2026-11-10 on the running game after a load of `Ireland1941_07_16_07`: OpenHOI3 gave 24 fleet orders on entering that the original did not, 14 of them American, 7 British.

- **A war nobody declared counts as a war.** `CCountry +0xACD`, the undeclared-war flag, reads 1 for the United States and Germany. `CAIUnit_ManageNavalUnits` keeps a patrol, an escort and a raid when the country is at war or in an undeclared war. So the original keeps the American Pacific patrols at peace for 48 hours, where OpenHOI3 sent every one home. `CAIUnit::Tick`'s land pass every third hour also asks both, as its record already said.
- **The later naval phases run only on a forced pass.** After the split and merge, a pass that is not forced ends: the survey of enemy fleets, the per-fleet raids and rebases, the patrols and the intercepts wait for the agent's full pass or a replan of its fleets, at war as at peace. The British naval body was seen reaching the merge every hour and nothing after it. OpenHOI3 ran them every hour at war, sending British fleets out of port on patrol.
- With both: 7 fleet orders on entering that the original did not give, down from 24; over 48 hours 111 of the original's 159 fleet orders the same and 140 of OpenHOI3's own, down from 176; land 149 of 299 and 162 of its own, down from 190.

**Not shown**: the patrol's centre is drawn with the C runtime's `rand()` of whichever thread runs the AI, which OpenHOI3 does not repeat, so which fleet patrols where cannot be set beside the original's.

## 26. The air rebase on entering (confirmed)

Read on 2026-11-10 on the running game after a load of `Ireland1941_07_16_07`: OpenHOI3 rebased 18 air groups on entering that the original left where they were.

- **The rebase runs on entering**, with the pass forced. Brazil's three air bases are on all three of its lists at 10000 each, nothing to measure against, as OpenHOI3 has them.
- **What decides is the crowding.** A candidate's wings are those of every air unit on the list of its air base object, and the original's lists hold air groups nested under a headquarters as well as at the top. OpenHOI3 counted only top-level units, so a full base looked empty. Brazil's 7848, with four wings, looked like room for three more.
- With the count mended: on entering, the original's 5 air orders all the same and 4 of OpenHOI3's own, down from 18.

**Not shown**: why OpenHOI3 still sends three British groups and an Omani one a long way on entering, the RAF's strategic bomber command among them.

## 27. The air base lists and the air triage (confirmed)

Read on 2026-11-10 on the running game after a load of `Ireland1941_07_16_07`, for the four air groups OpenHOI3 still sent on entering: the RAF's strategic and Far East commands, its 11th Air wing, and an Omani dive bomber group.

- **Only the country's own air bases are held to the agent's theatre.** Its overlord's and its puppets' go on the lists wherever they lie. The United Kingdom's Home and Far East lists both carry Singapore (Iraq's) and an Omani base, and Oman's carries every British air base in the world. On the Far East list Singapore, the Far East groups' own base, scores best, so they stay; OpenHOI3's list lacked it and sent them to China.
- **The triage has two pairs of thresholds, each used for strength and organisation alike.** At air stance 2 a wing under 0.5 of either is unfit, and one under 0.75 of either damaged or tired; otherwise 0.7 and 0.85; halved for a carrier's or interceptor group. A group with any wing damaged or tired, idle at its own base, rests, so it is not a candidate for the rebase. `FINDINGS-reorganise.md` read the pair as strength and organisation, and is corrected there. The RAF's strategic bomber command has a wing at 0.53 strength, so it rests; OpenHOI3 sent it to the Shetlands.
- With both: on entering, the original's 5 air orders all the same and none of OpenHOI3's own; over 48 hours, 15 of the original's 24 the same and 11 of OpenHOI3's own, down from 20.

## 28. A land battle's hour, roll for roll (confirmed)

Read on 2026-11-10 on the running game after a load of `Ireland1941_07_16_07`, with a save every hour and, at the start of every battle's `CCombat::Tick`, the generator, each sub unit's remembered target, distance and experience, the fronts, reserves and tactics written out. OpenHOI3 loaded each hour's save, put in the generator dumped before each battle, played one hour and was set beside the next save and the log. Each land unit's shot (`CLandCombatant::FireUnit`) was logged with its side's stream and its two products, and each tactic pick (`CCombatant::PickTactic`) with its three arguments.

- **One aggressiveness serves the whole pick, and only the attacker is given it.** `CCombat::PickTactics` (`0x56E9B0`) keeps one local: the attacker's highest-ranked leader's unit's aggressiveness, then **overwritten by the defender's** where the defender has such a leader. Every branch then passes that local to the attacker's `PickTactic` and **nought to the defender's**. So the attacker picks with the defender's commander's aggressiveness when there is one, and the defender never with its own. Read on the instructions, and the twelve picks logged agree. `CCombat::PickTactics`' record said each side picked with its own.
- **Combined arms counts every brigade's group.** `CUnit::RebuildDefinition` marks `CUnit +0x1D0[unit_group]` after either path of its loop, the reduced one included (`FINDINGS-unitdef.md`, step 4), so a broken support brigade still counts towards the combined-arms bonus. OpenHOI3 counted only the brigades that count towards the unit, and gave Soviet 15465 no combined arms where the original gave it 200.
- With both, and sections 29 and 31, the land battles of four series of hourly saves (hours 875 to 948, 950 to 997, 999 to 1058 and 1067 to 1126 of the clock's last digits) are the original's in nearly every hour that can be played again. What is left is the first hour of a battle or bombing, whose making draws before the battles; battles beside a bombing only one game made, which is the AI's air orders and not the battle; and two single hours **not shown**: in battle 1529 at hour 958 and battle 2571 at hour 1107, one unit's single shot falls the other way, every figure and formula of it read the same in both games.

## 29. A broken support brigade and its unit's terrain (confirmed)

Read on 2026-11-10 on the same series. In battle 2572 the defender's product fell from 1702 to 1513 at hour 945. The save showed its engineer brigade's organisation down to 0.912 the hour before and 0 after.

- **A support brigade below one organisation or a tenth of strength drops out of every adjuster of its unit, and still divides it.** `FINDINGS-unitdef.md` has the rule: `CUnit::RebuildDefinition` takes such a brigade on its reduced path, which adds only softness, and `CSubUnitDefinition::Divide` divides every `CUnitAdjuster` by the whole count of brigades. The engineers' terrain defence went with them, 12.5% of the unit's figure, and the live modifier list for the unit lost its terrain entry. Seen live; it agrees with the reading and adds nothing to it.
- OpenHOI3 averaged each adjuster over every brigade, broken or not. With the rule, battle 2572 is the same in every hour of the series.

## 30. The province's fire at bombers at sea (confirmed)

Read on 2026-11-10 on a later series of the same game, with a breakpoint inside `StaticAntiAirTerm` just after it makes `n = guns + units x 1.5`, writing `n`, its two parts and every unit on the province's list.

- **The friend test counts military access.** `CUnitList_SumFriendlyAirAttack` calls `CCountry::IsFriend(owner, controller, 1)`, includeMilitaryAccess set.
- **In a province nobody holds, every unit of a country with no overlord counts.** A sea zone's controller is the null tag, id 0. `CCountry::IsFriend` compares ids, and its second test asks whether the asker's overlord is the other: a country with no overlord has the null tag for one, id 0, so the test holds for it. In sea zone 11448 at tick 60808036 the list held a British fleet (43.5 air attack), two British carrier air groups (4.5 each), a British fleet with none and three Italian fleets (2.0 between them), and `n` was 81.75, every one of them times 1.5. So **bombers at sea are fired at by their own side's ships and by themselves**. The original's, and it looks like a slip: the null tag was not meant to be anybody's friend.
- **A carrier's air group is on the province's list** with its carrier (525 and 527 above), as `CUnit::EnterProvince` puts it there (`FINDINGS-transport.md`).
- OpenHOI3 asked only alliances and factions and counted nobody at sea. With all three, the bombing of 11448 is the same in each of its hours. One earlier bombing at sea, of 10568, still fires a few shots fewer than the original's: its list was not logged, so which unit is missing is **not shown**.
- The ground bombings of 4549 and 3903, and every bombing of land units logged on land, are the original's in every hour after the first.

## 31. Encirclement (confirmed)

Read on 2026-11-10 on the running game: in battle 2571 the two Soviet defenders fired at 0.9 of what OpenHOI3 made of them, hour after hour. Their modifier lists, read off `CUnit +0xDC` while the battle went on, held id 3 at -0.1 beside id 4, envelopment, at -0.1: `BM_ENCIRCLEMENT_PENALTY`.

- **The penalty is put on as `FINDINGS-aihelpers.md` reads `ProvinceIsEncircled`**: a defender in a province whose owner area is of one province, not land with only sea beside it, and with no neighbouring area held by a friend of the unit's owner (`CCountry::IsFriend`, military access counted). `ENCIRCLED_PENALTY` times one and the `encirclement_bonus` trait, never below nothing. In the list it comes after envelopment.
- OpenHOI3 had not built it. With it, battle 2571 is the original's in every hour of the series but one (section 28).

**Not shown**: why six hours of air battles in the first two series still differ, all over the sea south of Italy with the British wing 578 in them. Those series logged no air fire. The fourth, logged with each side's wings and pending damage as it began to shoot, had two air battles, and both are the original's in every hour after their first.

## 32. Where a land unit may stand, and the railway roads (confirmed)

Read on 2026-11-10 on the running game. On entering the save of 16 July 1941, twelve Soviet divisions in the far north (provinces 45, 144 and 222) were sent west by a road ours did not take: the original's 292.8 km long and on infrastructure 6 most of the way, Murmansk's railway, ours 242.2 km over land of 1 and 2.

- **The original's own route search gave the railway road.** Every Soviet `CPathFind::Find` was logged with its finder, start and goal, and the road `SetUnitPath` handed over, over 36 hours of a series: one search from 59 to 88 with `CVerySafePathFind` returned the railway road. So the road is a finder's, and not some other planner's. Its step cost is the edge's distance alone (`CPathFind::StepCost`, read again), and its estimate, square root, edge order and open list are ours.
- **Its search never adds a province with one level of infrastructure.** Each province taken and added was logged inside `Find` for 89 Soviet very safe searches over 48 hours. From 47 to 658 it never added 73, 109, 58, 90, 61 or 93, which each have one level, and added all sixteen of two levels or more that it reached.
- **That is `CArmy::MayStandIn`'s owner-area test**, which `FINDINGS-movement.md` had left unread: the province's owner area answers slot 0, `ReturnTrue` for a `COwnerArea` and `ReturnFalse` for the `CNullOwnerArea` (`FINDINGS-aihelpers.md`). A province is in an area only when somebody holds it and it has more than one level of infrastructure built (OpenHOI3's `supply.md`, section 2). So **no land unit stands in, or passes through, land with one level of infrastructure or none**, whoever asks.
- OpenHOI3 let a land unit through any held land. With the rule, 57 of the 60 very safe searches logged give the original's road, the other three being units the check could not place at the search's start. On entering, the original's land orders are given the same 150 of 167 (136 before), 97 of 110 and 65 of 73. Over the 48 hours after entering, 155 of the original's 299 the same, 2 by another road where there were 11.
- It answers `FINDINGS-redeploy.md`'s third question: a redeploying unit keeps to the railways because the poor land beside them is closed to it, which is why changing the step cost changed nothing there.

**Not shown**: what the rest of OpenHOI3's own land orders over the 48 hours are. About 130 in the first 45 hours, Soviet 37, German 23, Italian 17 and Slovak 10, many of them headquarters moved, and a burst of 47 at the 46th hour that follows province 2390 changing hands in OpenHOI3 an hour before the original, a battle the series run does not restore the generator for.

## 33. Headquarters pulled in among their subordinates (confirmed)

Read on 2026-11-11 on the running game, for OpenHOI3's headquarters orders that the original does not give. A breakpoint at the start of `CAIUnit_PickProvinceAmongSubordinates` wrote each headquarters with every child's number, place, goal (`CUnit +0x2CC`) and garrison mark (`+0x2C9`), and one just after its call in `CAIUnit_PullHeadquartersIn` the province chosen, over three series of hourly saves (about 60 hours). OpenHOI3 played each hour from the save before and wrote the same.

- **The choice is the original's wherever its inputs are.** Of the choices both games made in the scheduled hours of Germany, the Soviet Union and Italy, every one made on the same children - the same places, goals and garrison marks - was the same, 72 of them; every one that differed, 25, had children that differed. The listing of the pick, read again end to end, is the record's: the mean `CMap::DistanceBetweenProvinces` to each land child's goal or place (garrisons left out where any child is none), skipped at 0, 6 off for the start, 1000 on bordering foreign land, 100000 on with `MaxInfrastructure` (`CMapProvince +0x5C`) under 200, the least under 100000.
- **"Destination" there is `CUnit::GetMovementDestinationProvince`, `+0x2CC`**, which `CEU3AI::MoveUnit` sets in the same pass: the children the land block has just sent count at their new goals. So a headquarters' move follows its divisions' orders of that hour, and OpenHOI3's own headquarters orders are mostly its own division orders seen one level up. A first comparison that took the end of each child's path for its goal had shown 18 differing choices on "the same" children; with `+0x2CC` there were none.
- **The garrison marks are kept from hour to hour and not saved**, so a game loaded from a save starts with none; a comparison that loads every hour's save cannot have the original's.
- OpenHOI3 read effective infrastructure for the 100000 and did not ask `CMapProvince::CanUnitReach` before the move or look at a headquarters in a battle it may leave; all three are as the original now. Over the 48 hours after entering they change OpenHOI3's own orders by one.

## 34. A garrison is picked by its strength, not its organisation (confirmed)

Read on 2026-11-11 on the running game. A breakpoint in `CAIUnit_SplitGarrisonAndLine`'s pick of a garrison, just after the call `FINDINGS-moving.md` read as the organisation share, wrote each candidate with the mean distance + 10, the score before that factor and the figure the call returned, 51 candidates over eight hours.

- **The figure is the division's mean strength share.** The call is `[vftable + 0x64]`, slot 25, which the record already names `GetMeanStrengthShare`; slot 26 is the organisation. On the save of the hour before, OpenHOI3's strength share was the original's figure for every candidate - 966 for Slovakia's 1. Pesi divize, whose organisation share is 670, and 926 for the SS-Verfügungstruppe, whose organisation is 378 - and its garrison rating agreed for all 39 it could place.
- So the pick is (10 x rating + (mean + 10) / 5) x 0.75 on a front x (1.5 - strength share): a worn-down division is one that has lost men, not one that has lost organisation. The arithmetic is in single and double precision, the mean's + 10 added only where the operations area is not empty.
- OpenHOI3 had used the organisation share, after this write-up's prose. Changed, on entering the three saves the original's land orders are given the same 153 of 167 (150 before), 95 of 110 (97) and 63 of 73 (65).

**Not shown**: why Japan's garrisons on the save of 16 July 1941 still go out in another order. OpenHOI3 marks the three Rikusentai and three infantry divisions at 5315 and sends 60 Nippon and the infantry first, as its committed list orders them; the original sends 60 Nippon and the three Rikusentai. Either the original's list of garrisons is ordered otherwise or it marks other divisions; its list on entering was not read.

## 35. The order the garrisons go out in (confirmed on the listing)

Read on 2026-11-11 on the listing, for Japan's garrisons on entering the save of 16 July 1941: OpenHOI3 marked the right divisions at 5315 - the three Rikusentai, then 60 Nippon - but sent two infantry divisions out where the original sent the Rikusentai.

- **The fill goes through a vector the split hands it, in the split's order.** `CAIUnit_FillGarrisons` copies its second argument and walks that, a tie in distance to the earlier. `CAIUnit_SplitGarrisonAndLine` fills it in two parts: walking the committed vector, each division with a garrison brigade (marked, at 0x4C7BE2) and each still marked from before and still in land the country holds (0x4C7BD2), in committed order; then, per region group, each one dropped is erased from it (0x4C89AE, `0x4ECDA0`) and each new pick appended as it is made (0x4C8E20). OpenHOI3 had walked the committed list for the marked divisions, which puts the new picks in committed order instead of the order they were picked in.
- **The pick compares in single and double precision.** `RateUnitAsGarrison`'s fill is each brigade's strength over its most as a single; the score is `(float)(rating x 10 + (float)(mean10 / 5))`, x 0.75 on a front, x (1.5 - share / 1000), compared as doubles, strictly. Japan's 7 and 10 Rikusentai are 29.995 and 29.973 strong: in thousandths of a share they tie and the earlier wins; as the original computes it the weaker rates higher, and goes first.
- With both, Japan's four garrisons from 5315 go where the original sends them, and on entering the three saves the land orders are the same 155 of 167 (153 before), 96 of 110 (95) and 67 of 73 (63). Over the 48 hours after entering, 158 of the original's 299 (155).

**Not shown**: Bulgaria's garrisons on the same save go to other targets - 4368 in the original, 4123, 4870, 5107 and 5077 in OpenHOI3 - which is the target list, made from the hold list, and not the order.

## 36. A province named twice on the hold list is two garrison targets (confirmed on the listing)

Read on 2026-11-11 on the listing, for Bulgaria's garrisons on entering the save of 16 July 1941: OpenHOI3 sent a second garrison to 4123, which already had one, where the original sent one to 4368 and two to 4555.

- **The top-up skips a record, not a province.** Round two of `CAIUnit_SplitGarrisonAndLine` (0x4C8190 to 0x4C82F8) walks the hold list +0x17C while the targets number fewer than the garrisons; each node's data is a pointer to a hold record, kept at [ebp+0C]. Where CEU3AI +0x2C is set it goes straight to 0x4C82D9, which walks the targets list comparing each node's data with that pointer (`cmp [eax],ecx` at 0x4C82E5) and calls `CList_InsertByDescendingScore` (0x4C82F8) only where none matches. So a record already taken is passed over, and a second record of the same province is not.
- Bulgaria's hold list names 4368, 4555 and 4870 twice. With both records of each taken, the 17 garrisons have 17 targets and each wants one: 4123 wants no second, 4368's second record takes the 9-ta Plevenska, and 4555's two take the 11-va zapasna and the 1-va Sofiiska - as the original does. OpenHOI3 had skipped a province already listed and made 15 targets, so the first two wanted two each.
- On entering the three saves the land orders are the same 160 of 167 (155 before), 96 of 110 and 67 of 73.

## 37. Slovakia's line: an ally's front taken in a war, and the allied-soil test (confirmed on the listing)

Read on 2026-11-11 on the listing, for Slovakia on entering the save of 16 July 1941: the original sent the 1. and 2. Pesi divize and the 1st Corps fifteen provinces east to the Soviet front, OpenHOI3 kept them at home.

- **The area.** Slovakia's one theatre faces only Germany and Hungary, yet its plan's area of operations is a front of Germany's against the Soviet Union - the same 17 provinces, 1306 to 2701 - before entering and after. `CAIUnit::SetArea` takes it through `AreaMayWidenFrontSearch`'s last arm, which the record already had whole (`FINDINGS-subdivide.md`, section 6, step 9): an area beside the focus area, of more than five provinces, held by a country we are at war with, the side we fight on led by a country nobody plays. OpenHOI3 had built only the subject and faction-leader arms. With the whole function, Slovakia's area and powers are the original's, 72.410 against 611.674.
- **The position cap** (`CAIUnit_GetPositionCap`, 0x4BF350, on the listing): the fort is the province's level in thousandths cut to whole levels (0x4BF5DC, `10624DD3`, `sar 6`), times two, cut by three (0x4BF5EF) - a level-1 fort takes nothing off. As the record has it.
- **The allied-soil test** (`CAIUnit_IsMoveFromHomeAreaToAlliedSoil`, 0x4C77C0, read whole): false unless the target's controller is neither us (0x4C77CF) nor id 0 nor `REB`, and is `IsSameSide` or a co-belligerent (`CDiplomacyStatus +0x58`) not `IsEnemyTag`. Then d = `CUnit::GetMovementDestinationProvince`, or the unit's own province with none (0x4C784C). With d ours, true where d's area is the acting capital's area (0x4C7874); otherwise, with d held by an enemy (`CCountry::IsEnemy`, 0x4C7895), true where the province the unit stands in is ours and in that area (0x4C78C2). **It asks where the unit is bound, not where it stands.** Its two callers are both in `CAIUnit_FillLinePositions`: the send (0x4C9E67) and the pull (0x4CA3FB); the send asks it only with the budget spent (0x4C9E57). OpenHOI3 had asked whether the unit stood in the capital's area and the target was not ours. The 1. Pesi divize stands at 3030, Hungary's, bound for 2830, Slovakia's: the send passes over every position, and it draws its second-ring province, 1574, as the original sends it - the same draw that gives the 2. Pesi divize 1575.
- On entering the three saves the land orders are the same 163 of 167 (160 before), 96 of 110 and 67 of 73.

## 38. A reserve's strength share is of its reduced most (confirmed)

Read on 2026-11-11 on the running game, for Germany on entering the save of 3 August 1938: the original sent 32., 28., 1. and 3. (mot) Infanterie-Division and three more of its divisions to positions, OpenHOI3 left them standing and sent the 3. Panzer-Division instead.

- **The split's counts were the same.** Logged at the end of its front loop and after the garrison count (`CAIUnit_SplitGarrisonAndLine`, 0x4C802A and 0x4C80BA) a day later: the Ob.kdo. des Heeres 24 front provinces, 23 enemies, area sum 4176, strong 5, 26 garrisons of 50; OB West 22, 30, 2909, 13 garrisons of 30 - OpenHOI3's figures, and on entering the same front lists and hold counts (logged at the function's entry). The enemy count asks `CCountry::IsFriend(owner, true)` of each land unit on a front-worthy province (0x4C7FF5) - military access making a friend.
- **The garrisons picked were not.** Logged at the pick's comparison (0x4C8DE9, the candidate's score in xmm1) and the mark (0x4C8E31): the original marked the 3. Panzer-Division, 31.539143, over the 11. and 21. Infanterie-Division, 24.954571 and 25.364914, where OpenHOI3 scored those two 37.406952 and 38.022057. They are reserve divisions, each brigade at 22.489 of a most of 22.497, the save's `highest`, which the reserve penalty holds under the type's figure - and the strength share is **of that reduced most**: `CUnit::GetMeanStrengthShare` calls slot 12, `CSubUnit::GetMaxStrength`, with both flags nought (0x1C6F6D), as `GetUnitAverageStrengthAndOrganisation` and `CAIUnit::RateUnitAsGarrison` already had it in the record. So a reserve at its ceiling counts as whole: 0.9996, not 0.75. OpenHOI3 had divided by the type's full strength. With the reduced most, all 63 German candidates' scores are the original's to six places, and the 3. Panzer-Division is marked as there.
- On entering the three saves the land orders are the same 165 of 167, 106 of 110 (96 before) and 69 of 73 (67).

## 39. A loaded game's agents are bound in its first pass and run their land block in the second (confirmed)

Read on 2026-11-11 on the running game, entering the save of 3 August 1938, 14:00 - Italy's own hour A6 (its id is 8), so both passes before the first hour are full passes for its agents and section 12's count of one land block an agent needed explaining. Breakpoints on `ProcessAI`, `CAIUnit::Tick` and `CAIUnit::PositionLandUnits` (the land block's first call), logging Italy's calls in order with a running count of `ProcessAI`:

- `ProcessAI` runs for Italy twice, the 9th call and the 187th, its theatres not marked dirty either time.
- **In the first pass Italy's two agents tick with no unit** - `CAIUnit +0x64` nought - so each returns at the tick's row 6 and runs no land block. **In the second they tick bound to Cdo. Sup. Metropolitana and Cdo. Sup. Africa, `full_pass_pending` set, and each runs the land block and `CAIUnit_FillLinePositions` once.** So the agents a load has made before its first pass are unbound then, and the first pass's unit step binds them; the land block comes in the second pass, whatever the hour. Section 12's "that a new agent's full pass falls in the first is inferred" is wrong: it falls in the second.
- OpenHOI3 had bound them as it made them, so a country entered on its own A6 hour ran its land block in both passes, and the second pass's garrison fill sent Italy's garrisons out where the original sent none. Made unbound, on entering the three saves the land orders are the same 165 of 167, 106 of 110 and 73 of 73, with those ours gave alone 5, 4 and 2 (6, 14 and 2 before); over the 48 hours after the save of July 1941, 211 of the original's 299 (163).

## 40. The attack on 1750: the same save entered twice, two answers (confirmed; the cause is not)

Read on 2026-11-11 on the running game, for the German attacks on 1750 that the series of July 1941 has the original give in its first hour and OpenHOI3 not. Logged in `CAIUnit_ManageLandUnits`: each target's phase-one score where it is written (0x4D6716), the odds at both calls of `CAIUnit::EstimateAttackOdds` (0x4D73A8, 0x4D78E8), and at the bar (0x4D798C) the friendly region groups `[ebp-0xAC]`, the odds and the stance.

- **The weights are OpenHOI3's.** Every German target scored on entering and in the first hour has the score OpenHOI3 gives it - 1750 447.435883, 1869 600.0 - so 1750 is no blitz and its bar is the stance 2 one.
- **The bars are the record's**: 3.0 at stance 2, 1.1 at 4, 1.5 otherwise (0x4D7966, the constants at 0x162DC88, 0x151A2F0, 0x16279AC), 0.8 to call off, both 0.2 and 0.01 where the friendly neighbours fall in more than one region group or the port flag is set. The region groups are counted over the target's land neighbours by an edge not of kind 3, held by a country on our side or a co-belligerent not our enemy, each owner area's region group (+0x6C) once - OpenHOI3's `SharedBoundary`.
- **Two runs, one save, two attacks.** Entering `Ireland1941_07_16_07` the first time, 1750's odds climbed 0.618, 1.080, 1.662, 1.890 as four units were added, and `CEU3AI::MoveUnit` was called for the 81. Infanterie-Division to 1750 from the attack (0x4D7AB3); entering it again, the odds at the bar were 1.395 with one region group, and the attack sent the 3. Gvardejskaya Strelkovaya into 1749 instead and nothing into 1750. The series' run, a third, has the 11., 81. and 57. bound for 1750 after the first hour. So the original's attacks on entering vary from run to run, and an attack that OpenHOI3 does not give is not necessarily a rule it lacks. What differs between the runs - the units each candidate set holds, or a draw in the odds - was not read.

**Likely, from section 2**: neither the AI passes nor their commands draw on the game's generator, so a generator left unrestored by a load cannot be it on entering, where no battle has been fought. What section 2 also shows is that the 102 countries' passes run on TBB workers **in a different order each hour**, and the AI writes some unit fields on the spot (a stood-down unit's destination is zeroed at once, `CUnit::AIStandDown`). The two runs fit that: in one the Soviet line fill sent the 117. Strelkovaya into 1750, in the other the Soviet attack took the 3. Gvardejskaya out of it into 1749 - so whether Germany's pass saw what 1750 would hold depends on which thread came first. Inference, not read.

## 41. Which friend each test asks, and which way round (confirmed on the listing)

Read on 2026-11-11 on the running game, for the six places in OpenHOI3 still counting only a country and its faction as a friend. Every call of `CCountry::IsFriend` (`0xEF7C0`, 75 call sites) was listed with the function it sits in and the access flag it pushes; the two places that do not call it were read where they decide.

- **`IsFriend` is not symmetric** - an alliance is read from the other country's record towards this one, military access from this one's towards the other - so which country asks matters. With military access counting (flag 1) at all of these:
  - `CCountry::MayEnterProvince` (`0xEFAE6`): the walking country asks of the province's controller and owner.
  - `CNavy::MayStandIn` (`0x1CEF1E`): the fleet's country asks of the port's controller.
  - `CRebaseOrder::MayBeGiven` (`0x19B25E`) and `CRebaseAirOrder::MayBeGiven` (`0x195D4D`): **the province's controller asks of the unit's country**, as the record already said.
  - `CUnit::HasFriendlyHoldIn` (`0x1C00CA`): **the standing land unit's country asks of the moving unit's**.
  - `CUnitStatusEntry::Update` (`0x359824`), the row's `unitbase`: **the supplying province's controller asks of the unit's owner**.
- **A beaten unit's way** (`CUnit::FindRetreatProvince`): a neighbour scores 1000 where the unit's owner controls it or `CCountry::CanOperateIn` (`0xEFA00`) answers yes - on one side with it, or a co-belligerent that is not its enemy - not `IsFriend`.
- **A patrol's shadow** (`CPatrolOrder::UpdateShadow`, `0x19D08E`) lets a fleet go when its country is of the patrol's real faction, or when **its** record towards the patrol's country answers `CDiplomacyStatus::HasFriendlyAgreement` (`0x64A680`, read whole): an alliance (+0x14), military access (+0x4C), a vassal bond with either at either end (`0x648A80`, `0x648AD0`), or a guarantee either way (`0x648730`, `0x648760`).

OpenHOI3 had the rebase orders, the hold test and the panel's capital asked the other way round, and all six by its own country-and-faction rule. Made the original's, on entering the three saves and over the 48 hours of July 1941 nothing changed (165 of 167, 106 of 110, 73 of 73; 211 of 299), nor the march check (301 of 301).

## 42. A fleet carrying a transport patrols nothing (confirmed on the listing)

Read on 2026-11-11 on the running game, for the seven fleet orders OpenHOI3 gave on entering the save of July 1941 that the original did not - four British, one each American, Greek and Canadian - the same in two runs of the original.

- **The free fleets.** Phase 7 of `CAIUnit_ManageNavalUnits`, per ready fleet, after the raid or the rebase, counts its ships with `CountShipsByRole` and goes on **only where it holds no transport** (`cmp [esp+0xA0], 1`, `jnl` past the rest, 0x4D3146): then its power is added to +0x280 unless its order is a rebase, a convoy raid or 0x6E9, and it goes on the free list (`[esp+0x154]`, appended at 0x4D3222) where it is not busy or its order is a patrol (0x42E) or 0x6E8. The patrol (phase 8) and the intercept (phase 9) take their fleets only from that list. **So a fleet with a transport in it is neither counted nor sent on a patrol or an intercept.**
- Logged on entering: the original reaches the patrol phase for the Home Command, Middle East and East Africa theatres, forced, and the British fleets OpenHOI3 sent out - each with a destroyer screen and a transport - get nothing. The Soviet Moskva HQ's free list on entering held eleven fleets and its patrol took the Red Banner Baltic Fleet.
- **The patrol's centre is the C runtime's `rand()` on the thread that ran** (FINDINGS-agents.md, D): the original's patrol of that fleet is centred on 10508, the Finnish Coast, behind the Baltic strait (10517) Germany's hold of the blocker (1482) closes to the Soviet Union - so its fleet at Port Vladimir finds no way and stands, the "0.916 all day" of FINDINGS-navalmissions.md; OpenHOI3's draw is 11393 in the Barents Sea, and its fleet sails. A different draw, not a different rule.
- OpenHOI3 had counted only the power behind the transport test. With the free list behind it too, the fleet orders it gave on entering that the original did not are 1 (7 before) on the save of July 1941 and none (2) on that of August 1938.

## 43. The sealift on entering: its flag, the embark port's order, and the tally by destination (confirmed)

Read on 2026-11-11 on the running game, for Australia's 1st Cavalry Division and Transport Flotilla, which the original sends to Cairns on entering the save of July 1941 in both runs and OpenHOI3 left standing.

- **It runs on entering.** `CAIUnit::AssignAreaTargetsAndSealift` was logged with `ProcessAI` on entering the save of April 1936: called once for each of Italy's two agents, after the second of its two passes, with `reassign_areas_now` (`CAIUnit +0x5C`) set - the constructor's seed - so not only at the daily hour. OpenHOI3 ran it only at the daily hour.
- **The embark port** (`CAIUnit_PickEmbarkPort`) walks the area's provinces in their order, as the record says, keeping the first of equal means. With the cavalry inland at Orange every port is as far, so the first, Cairns (7831), wins; OpenHOI3 walked the area's ports largest naval base first and took Sydney.
- **The embark tally** that keeps a plan's embark and debark: in step 4, the area compared with the embark's is that of **the unit's destination** (`CUnit::GetMovementDestinationProvince`, 0x4C5625), or of its province with none (0x4C5630), stored at `[esp+0x48]` (0x4C5680) and set beside embark's area at 0x4C59B7. Italy's III Corpo d'Armata dell'A.O.I. in April 1936, at 9807 and on its way to 9767, keeps the Africa command's embark 9767 and debark 5511; OpenHOI3 asked where the unit stood, cleared the pair, and voted another that shipped the 7a Divisione CCNN Cirene.
- The keep-or-release logged at the same time (after 0x4C584E): every Italian division of the Africa command with its saved `target` 5511 may still be shipped; the I Corpo's 9767, in its own region group, may not.
- With the three, entering the saves gives 166 of 167, 106 of 110 and 73 of 73, Australia's division and flotilla as the original's. **Not shown**: why the original sends no transport to Italy's Metropolitana embark (10731) on entering July 1941 where OpenHOI3 sends its 2nd Navy.

## 44. Entering also places provinces into theatres (confirmed in part)

Read on 2026-11-11 on the running game, for three theatre headquarters - China's Beiping HQ, Mongolia's Nungnain Sum HQ and Britain's East Africa Command Theatre - that OpenHOI3 marched on entering the save of July 1941 and the original left standing.

- **Slot 82's pick on entering** (logged after the call of `CAIUnit_PickCommandProvince` at 0x4C0775): for every British, Chinese and Mongol theatre agent, nine in all, the province picked is the one its headquarters stands in, each agent bound with its ops area (+0x90) filled and its theatre id set - so the path is `CTheatre_PickHQProvince`.
- **`CTheatre_PickHQProvince`'s scores** (logged at its comparison, 0xB0EEB): 7519 scores 253 against 5707's 257, 7338 63 against 4980's 71, 9889 498 against 9890's 549 - the mean distance to the theatre's front provinces and the factors as the record has them, and OpenHOI3's figures to the unit for every province both scored. **OpenHOI3 never scored 7519, 7338 or 9889: none was in its theatre.**
- **The theatre's own provinces grow on entering.** Beiping's theatre lists 124 provinces of its own in the save and 134 in the save the original wrote straight after entering, 7519 among the ten; its fronts are those it had. So entering places the provinces a country holds that no theatre of its has, as `RefreshTheatreProvinces` does, and not only remakes the fronts as section 18 had it. Which routine does it on entering was not read.
- With the refresh's placing, dropping, stamping, areas and fronts done on entering - its agents' and headquarters' upkeep left out - the land orders OpenHOI3 gave on entering the save of July 1941 that the original did not are 1 (5 before), the three headquarters and the 54a Divisione 'Napoli' among those gone; over the 48 hours after it, 212 of the original's 299 (211).

## 45. A change of stance releases the reserve (confirmed)

Read on 2026-11-11 on the running game, for Japan's Zhengzhou HQ on entering the save of August 1938, the same in two runs: the original held seven divisions back, OpenHOI3 six, and the 36. Hoheishidan, free in OpenHOI3, attacked 7528.

- **Two sorts on entering**, logged where `CAIUnit::ManageSubordinates` marks a division held back - by the test (0x4B298B, which is also the path of one already held) and by the reserve's detach (0x4B3243): the first marks the 20. by the test and the 13., 10., 19. and 9. by the detach; the second marks the 20. by the test again and then the 13., 10., 19., 9., 7. and 36. by the detach. The four of the first sort come to the second unmarked, and neither slot 69 (0x4D5510) nor the recall (0x4B2CAC) touched them.
- **What clears them is `CAIUnit::SetPlanStance`** (slot 77, the write at 0x4C386A), as the record already said: on a stance posted, every division on the held-back vector has its mark cleared and the vector is emptied. The agent's first sort runs at stance 3 as it is bound; the stance pass then posts 2, the reserve is released, and the second sort decides it again at stance 2 - the committed count c / 5 rather than c / 7, seven held rather than five. The scan of the image for writes to +0x2C8 finds eight, these and the line's reserve call (0x4CAC7B) and the two observer slots.
- OpenHOI3 had posted the stance without releasing the reserve, so its second sort kept the first sort's four held and counted them out of c. With the release, Zhengzhou's held-back divisions are the original's seven in order, and on entering the save the land orders are the same 107 of 110 (106), those OpenHOI3 gave alone 2 (4); over the 48 hours after the save of July 1941, 215 of 299 (212).

## 46. The AI's model caches are never initialised, so a loaded unit's first estimate is a matter of luck (confirmed)

Read on 2026-11-11 on the running game, after entering Ireland1938_08_03_14 gave Japan's 11. Hoheishidan odds of -1.358562 on 9381 where OpenHOI3 gave 4.621, and the 2 'Sendai' 2.210562 on 5596 where OpenHOI3 gave 2.777.

- **The negative odds are the attacker's weight going negative.** Logged at the comparison of their damage with nought (0x4D9D7B): our soft-attack sum (the stack slot multiplied by the defenders' softness) was -0.2392 and our hard -0.0874 against the defender's 0.1761 and 0.0336, softness 1.0 and defensiveness term 0 on both sides, so ourDamage / theirDamage = -0.2392 / 0.1761. `strength * organisation * (engagement + model)` is negative when the attack model term falls below -1, and the record's `their damage <= 0 -> 50` is the only guard; nothing clamps our side. On 5596 the defender's defensiveness term was 21.86 and the figures reproduce 2.2106 exactly.
- **The model term was missing its cached half.** Logged at the return of the attack helper (0x4D95A6; the float comes back in XMM0): for both Japanese units the cache `CUnit +0x2DC` read 0.0 with its dirty byte `+0x2E0` clear, so the helper used 0.0 for combined arms, experience, the leader, dissent, supplies and the difficulty, and only the per-target half counted.
- **Nothing sets those bytes on a load.** Over a load and entering of Ireland1941_07_16_07, CUnit::CheckOrderAndCombat (0x1BA313, the only writer of the dirty bytes found by scanning the image for byte, dword, SIB and vector stores to +0x2D4..+0x2E0) was not called once, and `CUnit::CUnit` (0x1B5010) touches none of the four fields. Logged at the attack helper's cache test (0x4D8C92), each unit's first look: 36 units had a **junk** dirty byte - 0x77, 0xB9, 0x3D, 0x1C, ... with junk beside it in the cache (0xFFFFDC8A and the like, the defence pair one less) - and so computed the real cached half; 17 had **zero** memory and so used 0.0; 23 were first looked at on worker threads the debug-register breakpoint did not reach, and carried a computed value by the time a hooked thread saw them. The split differs between runs: one run of the 1941 save had the 207. and 209. Infanterie-Division at 0.0 and the 95. computed (0.515), the next the reverse (0.613 for both, the 95. at 0.0).
- So **the first estimate after a load uses the unit's real cached half or nothing**, by what the allocator left in memory - a fault of the original, and the likeliest cause of the two answers on 1750 in section 40. After the unit's first hour (CheckOrderAndCombat sets both dirty bytes at its top, every hour, for every unit) it is the real value again. OpenHOI3 always counts the real value: it cannot reproduce uninitialised memory, and the real value is what three quarters of the 1941 units used. A trial with the half counted as nought for every loaded unit gave 110 of 110 land orders on entering the August 1938 save and 16 ways OpenHOI3 alone gave on entering July 1941, where counting it gives 107 of 110 and 1.

## 47. A headquarters trespassing on the move is left on its way (confirmed)

Read on 2026-11-11 on the running game entering Germany1936_04_20_03, where OpenHOI3 halted Guangxi's 2nd Corps in 5836 and the original left it marching to 5802.

- Logged after `CAIUnit_PickProvinceAmongSubordinates` returns in `CAIUnit_PullHeadquartersIn` (0x4CC3F9): `CGX 2nd Corps at 5836 trespassing 1: pick 5802 against 5802`. The corps stands in Chinese-held land its owner may not enter (`CUnit +0x1A8`), and the pick answers its destination at once, as the record has it; the pull-in then compares that with what it holds in EBX and does nothing.
- What EBX holds, on the listing: `0x7AAF00(unit)` - the destination, null where the unit is not moving (0x4CC38E); a moving unit goes straight to the pick with it; a standing one is tested (a child under full reach at 0x4CC3B7, `+0x1A8` at 0x4CC3C3, the front at 0x4CC3CF/0x4CC3E0) and EBX is then the unit's own province `+0x130` (0x4CC3E9). So a target equal to where the unit is going, or standing, is left alone, as OpenHOI3 had it.
- OpenHOI3 had no trespassing mark. With it asked as the unit stands - the original makes the mark again every hour and at a change of pact - the corps is left on its way, and the standing test takes trespassing too.

## 48. A land unit the sealift has claimed is on no list but land (confirmed)

Read on 2026-11-11 on the running game, entering Germany1936_04_20_03 and Ireland1941_07_16_07.

- Logged at the top of `CAIUnit_PullHeadquartersIn`'s loop over `+0x14C` (0x4CC367), for Italy: Cdo. Sup. Africa's list has II, I and IV Corpo dell'A.O.I., the Corpo Eritreo and Libico, the Armata dell'A.O.I., the 1st Army and the 1st Army Group - and **not III Corpo d'Armata dell'A.O.I.**, which stands under the Armata with no agent of its own (`+0x198` null) and carries the sealift's target 5511 (`CArmy +0x2E8`, read live); OpenHOI3 had it on the list and pulled it from its way to 9767 to 9749. For Britain in 1941 East Africa Command's list has the 5th, 6th and 9th Corps, the 4th Army, the 3rd Corps and the 6th Army Group and **not the 7th Army**, target 9578, bound for the embark 9664.
- On the listing of slot 78 (`CAIUnit::ManageSubordinates`): every land unit is pushed onto `+0x11C` at 0x4B230E, unconditionally, and slot 86 is asked at 0x4B2705, after it; a unit it claims gets `+0x2C8` cleared (0x4B2714) and goes on no further list. So a claimed headquarters is not pulled in, and **still counts** where slot 80 cuts its list to `+0x11C` minus `+0x14C`.
- That count made one more province on Britain's East Africa hold list in OpenHOI3, which the original's has too: read live from the agent (`+0x17C` head, `+0x180` tail, `+0x184` count 8; nodes `{record, prev, next}`; records `{province, 0, score as a float, 0, flag, flag}`, the two flags 1 for every province but 10004, which Britain holds and Italy owns, and Yemen's 9768): 10066 174, 10635 132, 10195 132, 9752 132, 10004 55, 9427 55, 9786 34, **9768 33**. OpenHOI3's eighth is 9664, 33: it never considers Yemen's 9768, which the original's theatre provinces evidently hold, considered before 9664, so with the scores equal 9664 is the one cut. Why the original's East Africa theatre holds a Yemeni province was not read.

## 49. The recall from the reserve is in single precision (confirmed)

Read on 2026-11-11 on the running game entering Ireland1941_07_16_07, where OpenHOI3 sent the Soviet 18. Tankovaya Diviziya from 1354 to 1487 and the original left it standing, the same in two runs.

- Read live after entering: the 18. Tankovaya is held back (`+0x2C8` 1), and Smolensk HQ's 23 held-back divisions are, in the country's unit order, the 29. 'Sibirskaya', the 18. Tankovaya, the 206., 100., 159., 73. Strelkovaya and on; OpenHOI3 held the 115. Strelkovaya in its place.
- OpenHOI3's second sort held 26 by the test, against a surplus of 21, and recalled three - the 10. Tankovaya, the 70. Strelkovaya and the 18. Tankovaya - each scoring 1999 thousandths, the first of equals winning.
- On the listing of slot 78's recall (0x4B2B70-0x4B2C12): each held-back division's shares come from `GetUnitAverageStrengthAndOrganisation` (0x1C7250) as floats; one under organisation 0.33f (0x120A958) or strength 0.75f (0x13179A8) is passed over; the score is strength + organisation added in double and stored as a float, + 1.0 where `CArmy +0x2FC` is 8; the best is kept on a strict `comisd` against a float starting at nought. So two divisions near full strength are told apart by their float shares, which thousandths cannot do. With the recall in single precision OpenHOI3's 23 are the original's in order, and the 18. Tankovaya stays.

## 50. The sealift weighs a unit by its rebuilt definition, so a worn headquarters weighs nothing (confirmed)

Read on 2026-11-11 on the running game entering Ireland1941_07_16_07, where OpenHOI3 sent Italy's 2nd Navy from 4487 to the Metropolitana's embark 10731 and the original left it in port, in both runs.

- Logged at the top of `CAIUnit::AssignAreaTargetsAndSealift`'s sending loop (0x4C71E3): `Cdo. Sup. Metropolitana: troops 0.000 capacity 0.000`, so no transport is sent. The plan is embark 10731, debark 4768 in both saves, and the 4a Armata waits at 10731 with `CArmy +0x2E8` = 4768, not aboard - the only unit there bound for debark. The 2nd Navy is on the agent's transport list (`+0xEC`) with the 29th Navy, as in OpenHOI3.
- Its definition (`CUnit +0xC8`) is all but empty: `+0x104` 50, `+0x108` 3000, `+0x124` 1000 and nothing else, transport weight `+0x10C` nought; the VII Corpo d'Armata's, with the same kind of headquarters brigade, has weight 10000, officers, defensiveness and toughness. The 4a Armata's one brigade is an `hq_brigade` at organisation 0.000. That is `CUnit::RebuildDefinition`'s reduced path as the record has it: a land unit's brigade of no combat width at under 1.000 organisation adds its softness alone. So the sealift's weight, the definition's transport weight / 1000 truncated per unit, is nought for it, and the troops it counts are nought.
- OpenHOI3 weighed the sealift's units by every brigade's transport weight. Weighed as the brigades that count towards the unit are, the 4a Armata weighs nought and the 2nd Navy stays in port.

## 51. A loaded join_air is dead to the AI (confirmed)

Read on 2026-11-11 on the running game entering Ireland1938_08_03_14, where the original gave Italy's 5th Comando Aerosiluranti 'Eolo' (2850, at its base 5138) a `join_air` onto the 2nd Squadra Aerea (2844) at 5445, and OpenHOI3 gave nothing.

- In the save the 2nd Squadra Aerea is the one joining: `join_air` with `target` 2850 written twice, COrder's pair and the join's own. In the save the original writes after entering, the 2nd Squadra Aerea's order is gone and the Eolo holds a `join_air` onto 2844.
- Logged in `CAIUnit_ManageAirUnits`' triage where a group under order type 0x717 has its target looked up by COrder's id pair (+0x10/+0x14, the call at 0x4CDAD8, its answer at 0x4CDAE0): `2nd Squadra Aerea: target id 0 type 0 -> 00000000`. The join is dead and called off, and the regrouping then pairs the Eolo, of one wing, with the 2nd Squadra Aerea.
- Why the pair is nought: `CJoinAirOrder::LoadKey` takes every `target` key into the join's own reference (+0x80), as the record already had it, so COrder's +0x10/+0x14 are never set by a load - and the triage asks those. The order would still merge, `CJoinAirOrder::IsActive` reading +0x80; it is the AI that sees it dead. A join_fleet's COrder target is loaded by `COrder::LoadKey`, so it is not affected.
- OpenHOI3 kept the loaded target where the AI looks. With the join_air's order target set only when the order is given, the triage calls the loaded one off and the Eolo is sent to join, as the original's.

## 52. A puppet's focus area is held province by province (confirmed)

Read on 2026-11-11 on the listing of slot 80 (`CAIUnit::RebuildHoldProvinces`), after section 48 found Yemen's 9768 eighth on Britain's East Africa hold list entering July 1941, where OpenHOI3 had 9664.

- Yemen is Britain's puppet (`vassal` ENG/YEM in the save), and its five-province area holding 9768 is one of the East Africa agent's focus areas (`+0x338`). Yemen's army and headquarters stand in 9750 and 9808, inside that area.
- The puppet arm walks the area **province by province** (0x4B3F70-0x4B4084): a province already listed is passed over; then over the puppet's unit list (`CCountry +0xBAC`), for each land unit (slot 15): one standing in the province (`+0x130`, 0x4B3FD2) or whose path's last node (`+0x13C`, 0x4B3FE7) is the province skips **that province**; the rest are scored (0x4B4200) and kept at 0.1 and above. So one Yemeni unit in 9750 keeps 9750 off the list and leaves 9768 on it.
- OpenHOI3 skipped the whole area where any of the puppet's land units stood or was bound in it. Province by province, the British 3rd Corps is pulled in to 9597 entering July 1941, as the original's; the agents check from the start save to 4 January 1936 is unchanged.

## 53. Whose `rand()` a patrol's centre is drawn on (measured)

Read on 2026-11-12 on the running game entering Ireland1941_07_16_07, for the two fleet orders still apart: Britain's 23rd Navy, patrolling round 10582 in the original and 10586 in OpenHOI3, and the Soviet Red Banner Baltic Fleet, standing in the original and sailing in OpenHOI3. Both runs of the original agree on both.

- Logged after the C runtime's `rand()` (0x797F3F - written 0x7A7F3F here until section 112 corrected it: `holdrand = holdrand * 214013 + 2531011` in the thread's data at +0x14, bits 16-30) returns in `CAIUnit_ManageNavalUnits`' patrol phase (0x4D33EB), with |V|, the thread's data block (ECX) and V, for every agent that drew: twenty draws on five threads. Four blocks start at 41 and go on 18467, 6334 - a fresh thread's stream, seed 1 - one of them serving France's and Italy's agents, the others agents of countries not identified. The main thread's block serves, in this order, Germany's Berlin and Trondheim HQs, Britain's Home Command, Middle East Command, a one-province agent and East Africa Command, the Soviet Union's Smolensk and Moskva HQs and the United States' three theatres, and its stream is far on: Berlin HQ drew 13030 from a held 0x32E6E0C2.
- Britain's Middle East Command drew 1229 over V = 10583 10584 10573 10585 10586 10582: 1229 % 6 = 5, the centre 10582, the 23rd Navy's patrol. Moskva HQ drew 20857 over V = 10507 11396 10508 11393 10509: 20857 % 5 = 2, the centre 10508 - the Finnish Coast, behind the Baltic strait closed to the Soviet Union - so the Baltic Fleet given the patrol finds no way and stands, as section 42 had it.
- So which countries draw on the main thread and where its stream stands are what decide the two, and the main thread's stream carries every `rand()` it has made since the process began. Two fresh launches entering the same save gave the same two orders; nothing a game could carry reproduces the stream.

## 54. Which joining unit supports instead of marching (measured)

Read on 2026-11-12 on the running game, for the attacks the 48 hours after Ireland1941_07_16_07 differ on: OpenHOI3 had a third German division at 1576 marching on 1577 and a sixth attacker on 2102 where the original's saves show them standing, and lone British divisions attacking broken Italian defenders - the 12th at 5506 in the 14th hour, the 4th at 5484 the hour it reached 5485 - where the original's held back for the whole 48 hours.

- Logged in `CAIUnit_ManageLandUnits` for Germany's and Britain's agents, the save loaded and run 31 hours: each target's first odds (0x4D73A8, `[ebp-0x1C]`), each unit joined (0x4D78E8: the unit `[ebp-0x24]`, where it stands, the flag in `bl`, the odds after `[ebp-0x40]` and before `[ebp-0x1C]`) and the decision (0x4D7963: stance `[ebp-0x38]`, the friendly region groups `[ebp-0xAC]`, may attack `[ebp-0x1D]`, the odds, the second list's count `[ebp-0xBC]` and the attackers' `[ebp-0x50]`).
- The flag is the one FINDINGS-aiconsumer.md calls `mustStay`, and as that write-up warns the name is the wrong way round: a unit flagged 0 goes on the second list (0x4D7880-0x4D78C4), and the second list's units get the `support_attack` order while the rest march. At the 14th hour, 1577: the 31. and 183. Infanterie-Division at 1576 flagged 1, the 212. flagged 0, odds 1.390, 2.201, 2.418, two of three free to march - so the 212. supports, which is what the save shows as a division standing. 2102: SS-Verfügungstruppe, the 168., the 3. Panzer-Division and the 197. all flagged 1. 5506: the 12th 'Eastern' Division alone, flagged 0, odds 50 (the defenders two Italian headquarters at nought organisation) - one attacker and one on the second list, `movable.count < attackers.count` false, no attack; the same every three hours, and at the 29th hour the 4th Infantry Division, just arrived at 5485, offered 5506 and flagged 0 too.
- The flag, read off 0x4D764E-0x4D7852: 1 unless the unit's `ai_uncovered_enemy_neighbours` (`CUnit +0x2BC`) is above nought and its province's `supply_depot_id` (`+0x48`) is not nought - a province that **draws on** a depot, not one that is a depot, which FINDINGS-aiconsumer.md's pseudocode put as "has a supply depot". Then it walks the units of the province (`+0x2B8`) for a stand-in, which sets the flag to 1: a land unit (slot 15) of a country with an id, not the rebels; of the agent's own country, or else one whose `CDiplomacyStatus` (our `+0xE28` by its id) has `co_belligerent` (`+0x58`) set and no `war` (`+0x20`), neither tag `REB`; in no battle (`+0x11C`); not the unit itself; not refused by the agent's slot 86; its slot 9's `+0x2FC` not nought; bound nowhere (`CUnit_GetPendingDestinationProvince`); and **not already in the attackers list** (`[ebp-0x58]`, walked at 0x4D779E). With no stand-in, the flag is 1 where the unit's province is on the agent's `target_area_provinces` (`+0x1CC`, 0x4D7823), else 0.
- So of three units in one province the first two joined each have a stand-in in the units not yet joined and march, and the last supports; and a lone unit flagged 0 never attacks.
- OpenHOI3 had it as a depot province where the original asks for a supplied one, counted units already joined as stand-ins, and with a stand-in or none answered the target-area test the wrong way round. Mended there, the 48 hours give 221 of the original's 299 land orders the same where 214, and 110 of OpenHOI3's alone where about 142; the three entering saves are unchanged but for two orders of OpenHOI3's alone gone in August 1938.

## 55. The AI's per-unit combat modifiers, with their caches fresh (measured)

Read on 2026-11-12 on the running game, 31 hours after loading Ireland1941_07_16_07, for section 6's Soviet estimates that stood about 4% apart from OpenHOI3's - read then in the first hours after a load, where section 46 later found each unit's cached half uninitialised.

- `AICombatEstimateAttackValue` logged at its one call (0x4D95A1: the unit in ECX, the target, `ownBrigades` and `ownProvinceCount` at `[esp]`, `[esp+4]`, `[esp+8]`) and its answer after (0x4D95A6: XMM0, a float - the caller widens it with `cvtss2sd` at 0x4D95B1), keyed by ESP since the AI runs on several threads; `AICombatEstimateDefenceValue` the same at 0x4D9A2D/0x4D9A32 (the unit in EAX, the crowding less three a province at `[esp]` and the enemy's provinces at `[esp+4]`, signed - -1 and -2 occur). The game saved at 14:00 and the attackers logged in the 15:00 pass; saved at 17:00 and the defenders logged in the 18:00 pass.
- Set beside OpenHOI3's on each save as loaded (its `OpenHOI3.SaveCheck load ... model=`): the Soviet Union's 83 attackers' modifiers all the same, Germany's 100 all the same but where crowded, and there each 0.050 higher in the original. Germany's land doctrines give `unit_cooperation` 0.05, which both helpers take off the stacking as `country->technology_status->free_stacking_allowance` (FINDINGS-aihelpers.md); OpenHOI3 had left it out. With it, and the country taken as the lender's for a lent unit as the helpers do, 100 of 100 and 83 of 83 attackers, and 56, 53 and 21 defenders of Germany, the Soviet Union and Italy, 130 of 130 - every value to the thousandth.
- So nothing is missing from the per-unit modifier once the cache is fresh; the 4% of section 6 was, most likely, cached halves still nought in those first hours (inferred - it was not logged again in the first hours).
- The land battle's crowding takes `free_stacking_allowance` off too (FINDINGS-combatmods.md, BM_DIVISION_PENALTY), which OpenHOI3 had also left out and now takes off. That one was not logged here: over these 48 hours it changes nothing in OpenHOI3's run.

## 56. A new game's first air regrouping: who is a candidate, and what asks for a regroup (measured)

Read on 2026-11-12 on the running game, from a new game of the 1936 bookmark started as Germany with nobody at the machine (`probes/hoi.lua`'s `hoiNewGame`: Single Player, CGameSetup::OnProvinceClicked with Berlin, CGameSetup::OnPlay) and saved every hour to 4 January 12:00 (`hoiSeries`). The question was OpenHOI3's 4 January check: Japan seven air units where the save has six, Italy nine where it has ten, and Italy's three intercepts ending an hour early.

- **A new game's agents, as a load's (section 39).** Logged on `CAIUnit::Tick`, `CAIUnit_ManageAirUnits` and the write of `full_pass_pending` in `CAIUnit::SetArea` (0x4BBA17), for Japan (id 6) and Italy (id 8): nothing ticks while the game is entered; at 01:00 each agent ticks with no unit and is bound at the end of the pass - SetArea, full_pass_pending set; at 02:00 the full pass, the air body called with `force` 1 and every agent's `regroup_air_pending` still the constructor's 1; at 03:00 no force.
- **Attaching an air unit sets `regroup_air_pending`.** At 03:00 the Kwantung Army's flag was 1 again though its 02:00 regroup had cleared it (gate 0x4CE64F with 1, hinge 0x4CEDA8 with 0) and nothing in the air body had set it. A write breakpoint on the agent's +0x88 caught the writer: `CUnit_AttachToParent` at 0x1B9A0A. After the child is hung under its parent, the nearest agent above (`CUnit_FindNearestAgent`, 0x1B6E60) is asked its slot 65 - true for a unit agent - and given `replan_subordinates` (+0x86) = 1 (0x1B99F6); then, where the child answers CUnit slot 17 (`IsAir`), `regroup_air_pending` (+0x88) = 1 (0x1B9A0A). A scan for `mov byte [reg+0x88], 1` finds it beside the three in the air body - 0x4CEA1D and 0x4CEA30 in the split, and **0x4CEC0F in the merge**, which the record did not list - and the constructor's seed. So Japan's two Zerosen groups, orphans attached under the Kwantung Army at 02:00, are regrouped at 03:00: 1 Zerosen joins 2 Zerosen (logged at 0x4CEC0F: the group `[ebp-0x28]`, the partner `[ebp-0x3C]`), and at 04:00 the pair joins 3 Zerosen at 4691.
- **At peace every group is the triage's candidate.** At 0x4CDBCB the triage tests the country's `at_war` (+0xACC) and `in_undeclared_war` (+0xACD); with both clear, or with no base (+0x98), a group not joining a live partner goes straight onto the candidate list (0x4CE0EC) - no test of strength, organisation, rest or order. Only a country at war has its groups' wings measured (strength share against `[ebp-0x118]` and `[ebp-0x9C]`, organisation share against `[ebp-0x40]` and `[ebp-0x1C]`): an unfit busy group called off (0x4CDF76), a damaged or tired idle group at its own base left resting (0x4CE003), a blocked or fighting one passed over (0x4CE03B, 0x4CE062), the rest listed (0x4CE087).
- **The split and the merge walk the triage's candidates** (`[ebp-0xD0]`, taken into EDI at 0x4CE148), each passed over in a battle (+0x11C), away from its own base (`CUnit_IsAtOwnBase`), under a blocking order (`UnitHasBlockingOrder`) or on the handled list - no test of fitness of its own. A partner is any group of the agent's air list (+0xFC) not handled, neither with strategic attack above 50.
- So Japan, at peace, merges its bombers at the full pass of 12:00 though they landed at half their organisation (40 to 20 at 05:00 and 06:00); Italy, at war with Ethiopia, does not join Aeronautica AOI to the 1st Air wing at 15:00: the regroup walk logged at 0x4CE6C4, 0x4CE6E6 and 0x4CEA46 takes up the 3rd Air wing and the 4th Squadra Aerea and not AOI, whose tactical wing alone, its interceptor split off at 14:00 and with it the halving of the bars, rests.
- OpenHOI3 had neither: an attach set only replan-subordinates, and the regroup walked every air group with a fitness test of its own. With both built, its 4 January check against this new game's save of the hour gives air units 101 of 101 countries and the Italian intercepts' end hours 3 of 3; against the maintainer's save of the same hour Italy's count is the save's and Japan's 7 to 6 and the intercepts' hour are that game's own. The three entering saves and the 48 hours after July 1941 are unchanged.

## 57. A new game's fleet regrouping: a fleet that split is handled, and a fleet just sent is not ready (confirmed)

Read on 2026-11-12 on the running game's code beside section 56's hourly saves of a new game. At its third hour OpenHOI3's fleet counts were the original's for 99 of 101 countries; the two apart were New Zealand (two fleets where the original has one) and Canada (three where it has four).

- **Canada.** At the second hour both split two transports off the Canadian Transport Fleet; OpenHOI3 then had the Royal Canadian Navy, a lone destroyer, join the transport fleet, and the original left it alone. In `CAIUnit_ManageNavalUnits`' split and merge (0x4D19F6), each fleet walked is passed over when retreating (+0x158), in a battle (+0x11C), with no ship (+0x40), already on the handled vector (0x4D1A39), under a blocking order (`UnitHasBlockingOrder`, 0x4D1A9A) or away from its own base (`CUnit_IsAtOwnBase`, 0x4D1AA7); after its split loop, where a ship went (`[esp+0x1F]`), the fleet is pushed onto the handled vector (`std::vector_pushBackByAddress` at 0x4D1D29, the vector at `[esp+0x68]`) - so it is no partner for a later fleet's merge, though it goes on to look for one itself. The merge then asks no transport left by the split's count (`[esp+0xA0]`, 0x4D1D37) and **fewer than 6 ships by the fleet's own count** (+0x40, 0x4D1D45), the ships split off still aboard until their commands run. The Canadian Transport Fleet (5174) is walked before the Royal Canadian Navy (5176), splits, and is handled; the destroyer finds no partner.
- **New Zealand.** At the second hour the sealift sends HM New Zealand Navy, five transports, to the embark port 7990; the original keeps it whole, OpenHOI3 split a transport off. `CAIUnit::AssignAreaTargetsAndSealift` sends a transport fleet by `CEU3AI::MoveUnit(fleet, embark, 0, 0, 0, 0)` at 0x4C7396, and it runs before `CAIUnit_ManageNavalUnits` in the tick (row 18); `UnitHasBlockingOrder` reads the destination +0x2CC, which OpenHOI3 takes the AI's move to write at once (FINDINGS-moving.md A.4c). OpenHOI3's sealift had posted a bare move command, leaving no such mark, and its regroup asked the path.
- With the split fleet handled, the ship count as it stands, a fleet bound anywhere not ready, and the sealift's send made the AI's own move: the third hour's fleet counts 101 of 101 and every division where the original has it, 908 of 908; the 84th hour's fleets 99 of 101 (98); the three entering saves, the 48 hours after July 1941 and the maintainer's save of 4 January unchanged.

## 58. The attack's candidates: a garrison standing still is one (measured)

Read on 2026-11-12 on the running game, in a new game's second hour, for Italy's attack on 9987 in Ethiopia: the original sends the 6a Divisione CCNN Tevere and the Divisione Libia, OpenHOI3 had sent only Tevere - Libia was picked a garrison in the same hour, and its attack passed garrisons over.

- Logged in one run, in order: the garrison pick in `CAIUnit_SplitGarrisonAndLine` (0x4C8E31, `mov byte [eax+0x2C9], 1`), each unit joining an attack (0x4D78E8) with its `ai_garrison` (+0x2C9) at that moment, and each decision (0x4D7963). Libia is picked for Cdo. Sup. Africa, and three lines later added to the attack on 9987 **with +0x2C9 = 1**.
- The candidate gathering, read on the listing: `CUnit_GetPendingDestinationProvince` at 0x4D6C73; **with none it jumps to 0x4D6D1D**, past the test of the destination's controller (`IsEnemy`, 0x4D6CD3), the garrison test (0x4D6CE0) and the walk for the nearest agent above the unit (0x4D6CEC-0x4D6D17). So those three apply only to a unit already bound somewhere; a unit standing still is a candidate whether it is a garrison or another agent's - the latter scored / 10 (FINDINGS-aiconsumer.md has the score). FINDINGS-aiconsumer.md's pseudocode had the three unconditional.
- The candidate list is kept **ascending** by the score at +0x2B8: the walk at 0x4D7166 inserts a new candidate before the first whose score is greater (`ja` at 0x4D7186), equals after. FINDINGS-aiconsumer.md had "descending"; OpenHOI3 already took the lowest first.
- Built in OpenHOI3: neutral on every check it has - the three entering saves, the 48 hours after July 1941, both 4 January comparisons. At the new game's second hour Libia now joins the attack on 9987 as the original's does; Tevere, scored above it there, is then turned away as enough, where the original sends both - the original's Tevere is first, which its score at +0x2B8 would make so only bound somewhere already (/ 5) or with another neighbour count; not followed further here.

## 59. Italy's second hour in a new game: the dead end's sea, the sealift's records, and the AI's own generator (measured)

Read on 2026-11-12 on the running game, a new game's second hour, for Cdo. Sup. Africa and Cdo. Sup. Metropolitana, whose orders were the original's but for an attack on 9807, the line, and the sealift's targets.

- **The targets.** Each target record logged as `CAIUnit_ManageLandUnits` makes it (0x4D66E4: the province `[ebp-0x28]`, the weight `[ebp-0x18]`): 9959 501.84, 9979 550.00, 9987 503.46, 9825 129.33, 9785 238.53 - OpenHOI3's five to the thousandth, and no 9807, which OpenHOI3 also listed at 190.48.
- **The dead end's sea**, read on the listing (0x4D6104-0x4D625C): walking the single approach e's edges (kind 3 left out, simulated provinces only), a sea province counts only where p's template has its coast flag (+0xA0) and **p has an edge to that same sea province** (the count in EBX, 0x4D61C7); a land neighbour counts where `CCountry::CanOperateIn` answers for its controller; the rule goes on only with fewer than 3 of those and no shared sea (0x4D624C, 0x4D6259). FINDINGS-aiconsumer.md had "a sea-edge count via p->tmpl->+0xA0"; OpenHOI3 had counted any sea beside e. 9807 is inland behind Eritrea's coast, its single approach 9767 on the coast: no shared sea, the cul-de-sac is redundant, and below stance 3 it is dropped - so Pusteria is not sent.
- **Every AI move**, logged at `CEU3AI::MoveUnit`'s entry with its caller: the line (`CAIUnit_FillLinePositions` +0x13D3 and +0x1A6A), the headquarters pulled in, the sealift (+0x2DC6 for 23 Marzo to the embark port 9767, +0x302B for the 19a Squadra di Marina), the agent's own unit, and the attack (+0x22C3). The line's second call sends Tevere to 9960 before the attack, which is why the attack scores it a fifth and takes it first for 9987; not built in OpenHOI3 yet.
- **The sealift's targets**, logged at the fill's write of `CArmy +0x2E8` (0x4C6484: the unit in EAX, the province in ESI): Cacciatori delle Alpi to 4658 (Olbia), Livorno to 4171 (Zadar), 23 Marzo to 5138 (Rodos), 2a Divisione Eritrea to 10731 (Dodecanese). OpenHOI3 had the first two swapped and seven divisions for Xarardheere in Somaliland. Two things: the records of the country's own areas, read on the listing at 0x4C5AD7-0x4C5B4B - **a new record whose deficit equals the head's and whose area has more provinces (+0x2C) than the head's goes in front** (0x4C5AF1), otherwise the sorted insert `0x4DD740`, as FINDINGS-moving.md F.5 had and OpenHOI3 had not built; and FINDINGS-moving.md F.5 step 4's rule that no enemy area beside the candidate's own may touch the target area, with the +50 for each sibling anchored there, which OpenHOI3 also lacked - Eritrea's enemy neighbour Ethiopia touches Somaliland.
- **The AI's own generator.** The convoy raid's draw (`MT19937Next` at 0x4D2BBF) and the invasion ranking's (0x496A0B) both pass the game state's +0x124 (`mov eax,[g_CCurrentGameState]; add eax,0x124`), and `MT19937Next` keeps its 624 words and its index (+0x9C0) in the object it is handed - so that generator is a second stream beside the static one at 0x1310F80 that battles and espionage draw on, as the record's entries for the trading roll, the AI's answer to an offer, the ministers' countdowns, the foreign minister's scopes, `CAIIntel` and `GetAIRand` already said. The patrol's centre is the C runtime's `rand` (section 53). OpenHOI3 had one generator for all of it, so a change to the AI moved every later roll - the Spanish Civil War, one run, had broken out by 4 January.
- Built in OpenHOI3: the dead end's shared sea, the records' head rule, the enemy-area rule and siblings, and the AI's own generator. In the new game's second hour Italy's targets are the original's, its sealift's targets the original's but for 1a Divisione Eritrea where the original sends the 2a, and 23 Marzo marched to the embark port; at the third hour 103 of 106 plans have the original's embark and debark (99); at 4 January 102 of 106 (97), and no civil war in Spain.

## 60. Italy's line in a new game's second hour: the send's reach is the areas' (measured)

Read on 2026-11-13 on the running game, a new game of the 1936 bookmark started again (`probes/hoi.lua`'s `hoiNewGame`) and run to its second hour, for Cdo. Sup. Africa, whose line OpenHOI3 filled otherwise: the original sends four Eritrean divisions to 9734 and the 29a Divisione 'Piemonte' to 9980 and pulls the 6a Divisione CCNN Tevere to 9960, where OpenHOI3 sent two to 9734 and Piemonte to 10003 and pulled nobody.

- **What was logged**: every `CEU3AI::MoveUnit` (0x49A840) whose return address lies in `CAIUnit_FillLinePositions`, the unit's name (`CUnit +0x16C`) and the province (its id is the second argument), with the fill's position list as it stood. The list is the fill's second argument (`[ebp+0xC]`): a chain whose node holds the record at +0 and the next node at +8; a record holds its province at +0 (a `CMapProvince*`, id at +0xD0), the want at +0xC, the have at +0x10, the standing at +0x14 and the cap at +0x18. At the pull's call (0x4CA945) the unit is in EDI, the target province in ESI and the target's record at `[ebp-0x50]`.
- **Before the send** the records stood (want/have/standing/cap) 9767 5/5/5/5, 10003 2/1/1/5, 9960 1/0/0/5, 9734 1/0/0/5, 9980 1/0/0/5, 9995 1/2/2/5, 9749 1/7/7/5. The send (+0x13D3) took the 32a 'Marche', 19a 'Venezia', 24a 'Pinerolo' and 27a 'Brescia' to 9734, its have going 1 to 4 at a want of 1, and Piemonte to 9980; the pull (+0x1A6A) took Tevere from 9995 to 9960.
- **So the send's reach refuses 9960 and 9980 to the divisions in Eritrea**, though both were empty and by far the lowest key (the distance times have/want + 0.1, about 80 against 9734's 125 to 350): no land of Italy's joins Eritrea's areas to Somalia's, Ethiopia lying between. That is `CMapProvince::CanUnitReach`'s answer for a land unit, the areas joined and no way sought, as `FINDINGS-balancing.md` read it - for the send as for the pull. OpenHOI3 asked the safe way, which went through thinly held Ethiopian land: it chose 9960 for Venezia and 9980 for Pinerolo, its very safe move then found no way and posted nothing, and both positions counted filled, so the pull had nothing to fill.
- Built in OpenHOI3: the send's and the pull's reach asked by areas. The second hour's line is then the original's move for move, and the attack on 9987 takes Tevere first as the original's; on 4 January 857 of 908 divisions stand where the save has them (854) and 450 of 542 are bound for its province (447); entering and the 48 hours after July 1941 are unchanged.

## 61. The sealift's score: single precision, and the area of operations asked where a division is anchored (measured)

Read on 2026-11-13 on the running game, the same new game's second hour as section 60, for Cdo. Sup. Africa's sealift, which OpenHOI3 filled with the 1a Divisione Eritrea for the Dodecanese where the original takes the 2a.

- **What was logged**: each candidate at the fill's comparison in `CAIUnit::AssignAreaTargetsAndSealift` (0x4C63E6, before `comisd` at 0x4C63F6): the unit at `[esp+0x5C]`, the best score so far, a single at `[esp+0x54]` (the candidate's own is a single at `[esp+0x3C]`, in XMM0 at that point), and the province the x0.25 test asks of the agent's area of operations (`[esp+0x28]`, a `CMapProvince*`, looked up in the agent's +0x90/+0x94 vector at 0x4C63B0-0x4C63D4). x2 for a garrison is `mulsd` by a constant at 0x4C63A6, x0.25 at 0x4C63DA, both through double and back to a single.
- **The best so far**, for Rodos: 16.751 after the 32a 'Marche', 54.254 after the 4a CCNN '3 Gennaio', 434.042 after the 1a CCNN '23 Marzo'; for the Dodecanese: 54.004, 54.005, then 69.005 after the 1a Divisione Eritrea, which the 2a beat. Worked back through the score of `FINDINGS-moving.md` F.5 (surplus + the rating + twice the rating for an area with no neighbour, x0.25 or x2), the ratings are 70.007 for 23 Marzo and about 90.0067 for the 1a Eritrea: `RateUnitAsGarrison`'s mean strength share is a single, about 0.9999, where OpenHOI3 had it in thousandths (0.999), giving 70.070 and 90.090 to both Eritrean divisions alike - a tie the first in the list won. With the rating as the garrison pick already has it in single precision (section 35) and the score kept as a single, the 2a scores 69.0068 to the 1a's 69.0045.
- **The x0.25 asks where the division is anchored**, not where it stands: Marche, at 9721 and just sent to 9734 by the line, was quartered (16.751), and the province asked for it was not 23 Marzo's, which stands at 9721 too and was not quartered. F.5 step 5 has "if it stands on an ops-area province".
- Built in OpenHOI3: both. The second hour's sealift is then the original's, the Dodecanese's division the 2a Divisione Eritrea; entering, 4 January and the 48 hours after July 1941 are unchanged.

## 62. The sealift's debark vote: the hash map's walk, and what varies from run to run (measured)

Read on 2026-11-13 on the running game over three runs of the same new game, each to its second hour, where the plans' embark and debark are first chosen. OpenHOI3's 4 January check had four plans otherwise: Britain's Army of India, Japan's Imperial General Headquarters, Republican Spain's Madrid HQ and Australia's Home Forces Command.

- **What was logged**: the vote's walk in `CAIUnit::AssignAreaTargetsAndSealift` (0x4C6BF6: the target in EDX, its votes in ESI, the best so far in EDI - `cmp esi, edi; jle`, and only then the tried list at `[esp+0xA0]`, so a target already tried keeps its place and is passed over at the walk); each vote as it goes in (0x4C6BB8, just after the map's subscript `0x4DD0A0` - the map on the stack at `[esp+0xE8]`, `EDI` pointing at it, the key at `[esp+0x18]`, the target `CArmy +0x2E8` of the unit), with the map's list in its order from the sentinel at `[esp+0xEC]` (node +0 the next, +8 the key, +0xC the votes); and `CAIUnit_PickEmbarkPort`'s comparison (0x4C3C3C: the port in EBX, the best mean a single at `[ebp-0x1C]`; the mean is each naval distance / 1000 summed as singles and divided by the count of troops). **The AI runs countries on more than one thread**: the walks of two countries interleave in a log, and are told apart by where the best so far starts again from nought.
- **The walk's order**: in a run, Australia's votes went in as 6509, 6536, 10328, 10262, 10302, 6518, 6582, 6545, 6439 and the list read 6509, 6536, 10328, 6518, 6582, 10262, 10302, 6545, 6439. That is the runtime's `stdext::hash_map<int>`: the key scrambled by `hash_compare` - xor 0xDEADBEEF, `ldiv` by 127773, 16807 x rem - 2836 x quot, plus 2147483647 where below nought - and put in one of eight buckets by its low three bits; a key whose bucket is empty goes to the end of the list, any other into its bucket's run in ascending order (6536 and 10328 share bucket 1; 6518, 6582, 10262 and 10302 bucket 7). Another run's Australian walk, 6431, 6439, 5905, 5920, 6536, 6422, 10302, 6467, fits the same rule (6431 and 6439 bucket 0, 5920 and 6536 bucket 1, 6422 and 10302 bucket 7), as do Spain's, Britain's and Italy's. **Every count was 1** but Japan's five for Sapporo, so the first in the walk is the debark.
- **What varies between runs**: Australia's targets were 6509 ... 6439 in one run and 6431 ... 6467 in another; Spain's votes went in 9590, 9569, 5002 in one run - 9590 its debark - and 9569 first in another, as the hourly saves' run has it; the Dutch East Indies' second division was given 7780 (Ambon) in one run and 7744 (Mankowari) in another; and Japan's port pick saw only 10653 in one run where the hourly saves' run has 10651. So of the four plans the 4 January check had apart, three are the original's own run-to-run spread; OpenHOI3 matches one run or another on each.
- Built in OpenHOI3: the vote walks the hash map's order (`CStdHashMap`), a tried target kept in place. Australia's debark is then the hourly saves' 6431; the Dutch East Indies', 6420 there, becomes 6380, its second target being Tarakan where both runs of the original had another; entering and the 48 hours after July 1941 are unchanged.

## 63. Two runs of one new game to 4 January, and the sealift's boarding and sailing in one pass (measured)

Read on 2026-11-13. The new game of section 62's last run was taken on unwatched to 4 January 12:00 and saved, a second run beside the hourly saves' first; OpenHOI3's new game was then set beside both. **Where the two runs agree and OpenHOI3 does not, the difference is OpenHOI3's; where they disagree, it is the original's own spread.**

- **Shared by both runs**, with the same examples in each: the United States' fleets (42 here, 44 in both) and Republican Spain's (6, 5); Britain's Army of India plan (5762 and 9961 in both), with the 4th and 8th Indian divisions bound for 5762 and Ceylon Command's place; five Soviet divisions' places and ways; two British air units' bases the other way round and one Japanese; and the theatres' power figures. **Apart between the runs**: Australia's debark (6431 in one, 6509 in the other) - beside section 62's Spain, the Dutch East Indies and Japan's port.
- **The Army of India**: the 1st Transport Ship Squadron leaves Madras at the second hour in both games and is in Colombo by 2 January about 12:00 in both. The original's Ceylon Command is aboard at 3 January 09:00 - the theatre's pass - and the squadron's path to debark is set in the same hour (the hourly saves: aboard at 18:00 by the save's count, `path` 12050 ... at once, at sea at 20:00 of the save's count), so the load and the order to sail go out in one pass and the load runs first. OpenHOI3 boarded at that pass and sailed only at the next, a day later, its sailing waiting for passengers already aboard. With the plan cleared once nobody bound for debark was left at embark, the original chose 5762 and 9961 the day before OpenHOI3 could.
- Built in OpenHOI3: a fleet at embark taking troops aboard in the pass sails in the same pass. Ceylon Command is then where both runs have it on 1 January 20:00 and 4 January 12:00, the Army of India's plan is the original's, and on 4 January 453 of 542 divisions are bound for the hourly saves' province (449); entering and the 48 hours after July 1941 are unchanged. The original's own step after boarding - `0x4D4D40` (unload or merge) else `0x4D42D0` (the sailing), `FINDINGS-moving.md` F.7 step 6 - is still not read; this is what its result is in one case.

## 64. The naval body's rebase: a base outside the theatre, the commander's area and distance (measured, read on the listing)

Read on 2026-11-13 on the running game, a new game's first eleven hours, for the United States' fleets, one fewer in OpenHOI3 from 2 January in both runs of section 63: the 2nd USN Submarine Fleet, one submarine based at Manila, sails for Honolulu (5825) in the original from the eleventh hour and is merged into another fleet in OpenHOI3.

- **Who orders it**: `CEU3AI::IssueUnitOrder` (0x49ABD0) logged with its caller, the rebase token 0x6DE: all 62 rebases of the first eleven hours come from the naval body's rebase (the call at 0x4D313C), the submarine fleet's among them at 1936.1.1.11, to 5825.
- **The step's entry, read on the listing (0x4D2D8B-0x4D2EFA)**, which `FINDINGS-airnaval4.md` had as "skipped for any fleet holding a submarine, and skipped when the current port is not overcrowded": a fleet whose order blocks (slot 0x60) is passed over; a fleet on a vector at `[esp+0x244]` goes straight to the scoring (not followed); then, with the agent's theatre at `[esp+0x80]`: **a fleet with no base, or whose base province's theatre (`CMapProvince +0x380/+0x384`) is not the agent's theatre (`CTheatre +8/+0xC`, compared by `CObjectId_Differs` at 0x4D2E25), goes to the scoring whatever it holds**. Only past that does a submarine aboard (the count at `[esp+0x9C]`) end it; then a fleet whose base has no province, or whose base province lies in another area than its commander's province (`CUnit +0x1E0` -> `+0x130` -> `+0x2B4`), goes to the scoring; and otherwise only where its base is crowded (ships based there and arriving above level / 1000 + 2).
- **The scoring (0x4D2F07-0x4D3141)**: over the theatre's ports (`CTheatre +0x94`), each in the **commander's area**; the score is the distance from the port to the **commander's province** + 10.0 (a single), + 2000 x the ships over the port's level, x 0.75 for the fleet's own base, the least that `CMapProvince::CanUnitReach(port, fleet, 0, 0)` answers for winning. A fleet sent is added to its new port's arrivals and **taken off its old base's**. The record's comment said "DistanceBetweenProvinces(candidate, fleetParentProvince)" and OpenHOI3 had measured from the base instead, filtered by the base's area, and never subtracted the departure.
- Manila is the Philippines', in no theatre of the United States, so the submarine fleet is rebased to the Pacific Theater's port nearest its commander - Honolulu.
- Built in OpenHOI3: all of it. The United States' fleets are then the original's at every hour to 4 January; on 4 January 858 of 908 divisions stand where the save has them (856); entering is unchanged; over the 48 hours after July 1941 two fleet orders that were OpenHOI3's alone become the original's and two others of a British fleet's mission are new.

## 65. France's transport fleet: an empty transport's order cancelled, its fuel, and a join that catches a moving fleet (measured, read on the listing)

Read on 2026-11-13 on the running game, a new game's first fourteen hours, for France's fleets - one more in OpenHOI3 from 2 January in both runs of section 63: a light cruiser ordered to join the Flotte générale de transport, which in the original it caught and in OpenHOI3 chased to the end.

- **The hourly saves**: the transport fleet, rebasing from 4229 to Bordeaux (3479), **loses its rebase order at 1 January 13:00**, mid-voyage, and sails on with no order; at 2 January 00:00 its fuel is 0.191 and its supplies 0.855, and it then crawls - about 2 of movement an hour - so that it stands at 10562 until after 2 January 12:00, where the cruiser has joined it by then. The United States' submarine fleet of section 64 keeps its rebase order all the way.
- **Who cancels it**: `CEU3AI::MoveUnit` and `IssueUnitOrder` logged for that fleet: at 1936.1.1.13 the naval body issues the order token 0x18D (`none`, at 0x4D19A8) and then `MoveUnit(fleet, its base, 0, 0, 0, 0)` (0x4D19BD).
- **The step, read on the listing (0x4D14E5-0x4D19C2)**, over each fleet: one whose order does not block (slot 0x60) is passed over while it moves (`+0x2CC`), so a fleet the AI moved with no order is never turned back here; one whose order blocks goes to the checks at 0x4D1628. A `join_fleet` (0x6E5) is set aside with the fleet it joins. **Then any fleet holding a transport (a ship whose definition's +0x30 is set), carrying nothing (`+0x2EC`) and with `+0x2CA` clear is cancelled, whatever its order** (0x4D1822-0x4D1854); then a convoy raid (0x6E9) or escort (0x6E8) away from war or an undeclared war, an escort whose convoy no longer resolves, a patrol (0x42E) at peace; then, for a fleet not moving, an order standing at its base (`0xF1DC30`) or an intercept (0x6E6). **The cancel is an order of `none` and a plain move to the base**, which leaves the fleet no order. OpenHOI3 cancelled only an empty fleet's `transport` order, and by giving it a rebase to its base.
- **The fuel**: with no rebase order the fleet draws on its base, Bordeaux, and not on the capital as a rebasing fleet does (`FINDINGS-supplypass.md`, which had this) - OpenHOI3, still under its rebase, drew 1.000 on Paris. With the cancel built OpenHOI3 draws 0.191 at 2 January 00:00, the original's figure.
- **The join**: `CJoinFleetOrder::IsActive` merges as soon as the two fleets stand in the same province, the record's own account; OpenHOI3 also wanted the other fleet standing still, so a fleet joining one under way at sea never caught it.
- Built in OpenHOI3: all three. Every country's fleet count is then the original's at 2 January 12:00 and 4 January 12:00 - 101 of 101 against the hourly saves, the United States, France, Italy and Spain among them - and every theatre's fleets 106 of 106; entering and the 48 hours after July 1941 unchanged. `+0x2CA` (`ai_pass_scratch`) is still unexplained: clear in every case seen.

## 66. The air rebase's crowding leaves out a carrier's air groups (measured)

Read on 2026-11-13 off the hourly saves of a new game, for Britain's air units, two of which stood at each other's base on 4 January in OpenHOI3 in both runs of section 63.

- **The first new-game pass rebases them all**, every listed base at peace scoring the same 10,000, so the crowding and the groups' order decide. The original's 03:00 save: the 1st, 2nd and 3rd Fighter Wings and the 1st Tactical Wing to Scapa Flow (604, an air base of level 4), the 2nd Tactical Wing and RAF Strategic Bomber Command to 1127. OpenHOI3 took the same groups in the same order but found 604 crowded from the second group on - 3 wings counted based there - and sent the next three to 1127, which left 1127 crowded for the bombers, sent to 1521.
- **The 3 wings at Scapa Flow are the carriers' air groups** of the fleets based there (the Home Fleet's among them): no air unit of the save has `base=604` but on a carrier. For the original to send four groups of a wing each to 604 it can have counted at most 2 there before the fourth, so it counts none of them: a carrier's air group is on its carrier's list, not the air base's - consistent with section 26's "every air unit based at a base", the base being the airfield's own list.
- Built in OpenHOI3: a carrier's air group left out of the airfield's count. Every British air group then has the original's base and place at 03:00; on 4 January 60 of 61 air units stand where the hourly saves have them (58) and 58 of 59 where the played save has them (56); entering and the 48 hours after July 1941 unchanged. *Measured*, not read on the listing.

## 67. A join_air beyond its range turns home: `CJoinAirOrder::IsActive` read on the listing (confirmed)

Read on 2026-11-13 on the running game and off the hourly saves of a new game, for Japan's air units: on 4 January OpenHOI3 had one fewer, the 4. Nihon Koukuujieitai having merged into the 5th, and the 3rd at 5020 where the original's is at 4691.

- **The hourly saves**: at 1 January 23:00 the 4. Nihon Koukuujieitai (2222, one naval bomber wing, based at 4986) is given a `join_air` onto the 5th (2224) at 4691, `time=2`. At 2 January 00:00 it is at 11922 and its fuel falls to 0.074; at 01:00 at 11919, two provinces short; **at 02:00 the order is gone and its path runs home** (11918 4943 4986), where it lands at 04:00. The 5th and the other groups at 4691 have no order throughout. At 12:00 it, and not the 3rd, is the group rebased to 5020. A second new game did the same: at 03:00 the group stood at 4943 on its way home, fuel 0.074.
- **Nothing in the AI ends it**: `CEU3AI::MoveUnit` and `IssueUnitOrder` logged for the group from 1 January 00:00 to 2 January 03:00 caught only the rebase of 02:00 on 1 January (`IssueUnitOrder` token 0x574, caller 0x4CE5A0). The order ends itself.
- **`CJoinAirOrder::IsActive` (0x197BB0), read on the listing**: the unit (`order +0x08`) with no base (`+0x98`) answers false at once (`je 0x197D0C`), **without** `COrder::OrderReturnToBase`; the target (`+0x80`) not resolving, under a `join_air` itself (slot 16 == 0x717), or holding no brigades (`+0x40 regiments_count`), goes to 0x197D06: `OrderReturnToBase(order)` and false; a target standing in the unit's province (`+0x130` equal) is merged (`CUnit_MergeInto` at 0x197C4D, the unit queued for removal) and false - **the target's movement is not asked**; otherwise **`CAirOrder::IsActive` (0x18A5E0) decides** (0x197CE9): true goes on, false answers false, again without the join's own return - the base test's own return, ordered where the unit is beyond its range, is what turns the group home. The record had every failed test returning home.
- **Which test fired**: the group's targets all had brigades and no order and the base was there, so it is `CAirOrder::IsActive`'s range test - the naval bomber beyond its range from 4986 at 11919, not yet at 11922. *Inferred* from the elimination; the range figure itself was not read off the running game.
- Built in OpenHOI3: a join_air asks the air order's test while on its way, merges whatever the target is doing, and a target with no wings or a missing base ends it. The group then turns at 02:00, lands at 04:00 and is rebased to 5020 at 12:00, hour for hour with the original. **The fuel differs**: OpenHOI3's group holds 0.132 from midnight where the original's holds 0.074 - not followed up here.

## 68. The hold list's weekly rebuild falls on the 1st, 8th, 15th, 22nd and 29th (confirmed)

Read on 2026-11-13 on the running game, a new game's first twelve hours, for Britain's East Africa Command Theatre, whose Tanganyikan Colonial Army OpenHOI3 sent from 10066 to 10012 on 1 January at 09:00 and the original left where it stood, in the hourly saves of both runs.

- **The original's land block at 09:00 runs only the garrison fill**: `CAIUnit_FillLinePositions` (0x4C8EE0) was never called for the agent at 02:00 or 09:00; `CAIUnit_UnitMayLeave` was asked of the five divisions from `CAIUnit_FillGarrisons` (caller 0x4CB35A) and `CAIUnit_MayShipUnitToArea` (0x4C42D1) alone. So its line count was nought; OpenHOI3's was one.
- **The split's inputs, read at `CAIUnit_SplitGarrisonAndLine` (0x4C7AB0) on 2 and 3 January at 09:00**: five committed divisions on +0x13C and +0x12C, none held back - the 7th Indian Infantry, given to the theatre by the balancing while still in Karachi, among them, as OpenHOI3 has it - ten positions, eight front provinces and **five hold provinces**: 10066 at 160, 10130 at 134, and 9752, 9908 and 10635 (Mauritius) at 132. OpenHOI3 held four, its list cut to the four divisions the theatre had when it was first made at 02:00. With five holds every division is a garrison and the line is nought.
- **Why the original's list has five**: slot 80 (`CAIUnit::RebuildHoldProvinces`, 0x4B3A50) ran for the agent at 02:00 with `hold_provinces_built` (+0x82) clear - five land units, one not a division - and again at 09:00 with it **set** and nothing threatened (+0x1E4 = 0) - eight land units, three not divisions - so the third arm of the tick's gate: a full pass on a day the test passes. The test (0x4B0A71-0x4B0A84) is `Date_DayOfMonth(tick) % 7 == 0`, and `Date_DayOfMonth` (0x4C5C0) counts **from nought**: the 1st, 8th, 15th, 22nd and 29th. OpenHOI3 had taken the day of the month as written, so the 7th, 14th, 21st and 28th. The tick's other weekly test, the area's at 01:00, already counted the day of the year from nought.
- Built in OpenHOI3. On 4 January against the hourly saves 883 of 908 divisions stand where the original's do (871 before), 894 move or stay as its do (869) and 474 of 541 are bound for its province (454); against the played save 870, 893 and 473 of 542. Entering the three saves and the 48 hours after July 1941 unchanged. What differs on 4 January now is all the Soviet Union's.

## 69. The peace-time +20 is spread in single precision, and a line with no share gives every position one (confirmed)

Read on 2026-11-13 on the running game, for Czechoslovakia's Praha HQ: its 10. and 6. divize, sent at 1 January 02:00 to 2632 and 2889 in both the original and OpenHOI3, are stopped where they stand at 2 January 05:00 in the original's hourly saves of both runs and march on in OpenHOI3's.

- **Who stops them**: `CEU3AI::MoveUnit` logged for the two at 2 January 05:00 - each moved to the province it stands in (3030, 2825) with `(0, 1, 1, 0)`, from `CAIUnit_FillLinePositions` (caller 0x4CA94A).
- **The positions at the end of the line fill** (its `ret 0x14`, 0x4CA9BD), 3 January 05:00: line 23, 35 positions, and **every one wanting 1** - the scores 90 (13 of them), 80 (3), 70 (4), 50, 40, 30 (9) and 10 (4). That is the record's step (D): step (B) gave nothing, so every position wants one. Where a division stands on a position that wants one it is taken at once, so the two stop. OpenHOI3 handed out 23 and kept their positions wanted.
- **Why nothing was given**: +0x34C, read at the fill's entry, is the plain sum of the position scores - 2090 for Praha, 975 for Warszawa, 560 for Wien - so the divisor is the record's. The sum is what differs: OpenHOI3's came to 2070, and 23 x 90 = 2070 gives the best positions one each where the original's 2090 gives none. Nine provinces' scores differed by 20 each way, and the original had one more province with +20.
- **The spread of the +20, on the listing** (0x4BD2B4-0x4BD2E8 and 0x4BDAA5-0x4BDB33 in `CAIUnit::ScoreOpsAreaProvinces`): the fraction is `(float)((double)(float)(m mod n) / (double)(float)n)`, m the committed count (+0x130 - +0x12C) and n the area's provinces; per province the carry is `(float)((double)carry + (double)fraction)`, and where `carry >= 1.0f` (comiss with 1.0f at 0x206DBAC in the running image) it becomes `(float)((double)carry - 1.0)` and the score gains 20.0. OpenHOI3 held the fraction in thousandths - 714 for 25 of 35 - which reaches 25 only after 35.02 provinces, so it gave 24 and placed them differently.
- Built in OpenHOI3. On 4 January against the hourly saves 889 of 908 divisions stand where the original's do (883 before), 899 move or stay as its do (894) and 489 of 541 are bound for its province (474); against the played save 876, 898 and 488 of 542. Entering the three saves and the 48 hours after July 1941 unchanged.

## 70. The garrison dropped is scored by the garrison targets, 1 where it stands on none (confirmed)

Read on 2026-11-13 on the running game, for Poland's Warszawa HQ: at 1 January 10:00 the original sends its 9 Dywizja Piechoty from 1626 toward 1868 and leaves the 55 D. Piechoty (Rezerwowa) at 2158, sending it to 1928 two days later; OpenHOI3 did the reverse, in the hourly saves of both runs.

- **The split at 10:00**, read at `CAIUnit_SplitGarrisonAndLine`'s entry and return: the 9th, the 15th (both at 1626) and the 55th Reserve (at 2158) come in marked (+0x2C9) among 23 divisions, the marks of 02:00 kept; the garrison vector handed back holds the 55th Reserve and the 15th. **The 9th was dropped**, and so went to the line. OpenHOI3 dropped the 55th Reserve.
- **The drop, on the listing (0x4C8896-0x4C89B9)**: over the block's marked divisions in order, one holding a brigade of the garrison type is passed over; the score starts at **1.0** (the float at 0x206DBAC in the running image) and walks the **garrison targets** - the fourth argument, not the hold list - taking the score of each record whose province is where the division is bound (`CUnit_GetPendingDestinationProvince`) or else where it stands, so the last such record wins; +1000.0 with militia and +500.0 with police (doubles at 0x1F5A300 and 0x1F5A538, by the brigade types at the database's +0x54 and +0x4C); the least, from 10,000,000.0 (0x1F5A7CC) and strictly below, is unmarked (+0x2C9 = 0) and erased from both vectors. Neither 1626 nor 2158 being a target at 10:00, all three scored 1 and the first, the 9th, went. OpenHOI3 scored by the whole hold list with nought for a province not on it, where 1626 scored high and 2158 nought.
- Built in OpenHOI3. On 4 January against the hourly saves 892 of 908 divisions stand where the original's do (889 before), 902 move or stay as its do (899) and 499 of 541 are bound for its province (489); against the played save 879, 901 and 498 of 542. Entering the three saves unchanged; the 48 hours after July 1941 still 201 orders the same, one Soviet order taking another way and one more of OpenHOI3's alone.

## 71. The garrison dropped leaves both vectors by a swap with the last; Australia's sealift areas vary with the run (confirmed)

Read on 2026-11-13 on the running game, a new game of the 1936 bookmark (`probes/hoi.lua`'s `hoiNewGame`), for two differences both of the original's hourly-save runs had from OpenHOI3 on 4 January: China's 28. and 31. Jun, and Australia's 1st and 4th Australian Divisions.

- **China's Yan'an HQ at 1 January 15:00**, read at `CAIUnit_SplitGarrisonAndLine`'s entry and return, with every `CEU3AI::MoveUnit` for a Chinese unit: the marked divisions come in as 4. Jun (7410), 30. and 31. Jun (5335), 27. and 28. Jun (7391), in that order among fifteen; the targets are 7417, 7398 and 7410, and the garrison vector handed back reads **4. Jun, 27. Jun, 31. Jun** - the 30. and the 28. dropped. All four but the 4. stand on no target and score 1 (section 70), so a first-of-equals walk over a list closing up in order would drop the 30. and then the 31. The garrison fill (caller 0x4CB751) then sends the 4. to 7417, the 27. to 7398 and the 31. to 7410; OpenHOI3 dropped the 31. and sent the 28. to 7410.
- **Why, on the listing**: both removals of the dropped division (0x4C89A2 from the block's list at `[ebp-0x2C]`, 0x4C89AE from the garrison vector, the third argument) are `Vector_SwapRemoveValue` (0x4DCDA0), which writes the last entry over the one found and pops the last. 4, 30, 31, 27, 28 losing the 30. reads 4, 28, 31, 27, so the next first of equals is the 28.; losing it reads 4, 27, 31 - the vector logged. The record had that helper's callers as eight, all in `CAIUnit_ManageNavalUnits`; six are, and these two are the split's.
- **Australia's sealift is the original's own spread.** The fill's comparison (0x4C63E6) and its target writes (0x4C6484) logged at the second hour: the same ten candidates in the same order as OpenHOI3's, every score equal (9, then 208 down to 202), the first of each taken - but the areas came in as 6439, 6467, 10328, 5905, 10302, 6422, 5920, 6431, a third order beside the two runs of section 62. The debark became 6431, the 6th Military District's target, and the embark 10476 beside it; in both hourly-save runs it was the 1st Australian Division's, with the embark 7989. So which division goes to the sea varies with the run, and OpenHOI3's choice of the 4th and 7831 is one of the original's possible ones. The 2nd Australian Division, also listed (for 10328 here), keeps the redeployment to 8007 the line gave it the same pass, in the original as in OpenHOI3.
- Built in OpenHOI3: the drop's two removals by a swap with the last. On 4 January against the hourly saves 896 of 908 divisions stand where the original's do (892 before), 905 move or stay as its do (902) and 529 of 541 are bound for its province (499); against the played save 883, 904 and 528 of 542. Entering the three saves unchanged; the 48 hours after July 1941 still 201 orders the same, and two fewer of OpenHOI3's alone.

## 72. The naval body's handled fleets leave the ready vector by a swap with the last (confirmed)

Read on 2026-11-13 on the running game, a new game of the 1936 bookmark, for Japan's 7. Hoheishidan, which both hourly-save runs send from 4986 to 5478 at 1 January 12:00 and OpenHOI3 left where it stood.

- **The noon split**, read at `CAIUnit_SplitGarrisonAndLine`'s entry and return for the Imperial General Headquarters: 28 targets, and the garrison vector handed back without the **52. Hoheishidan** (on target 5543), the 5. Pacific Garrison Guards moved into its place (section 71's swap); the garrison fill (caller 0x4CB751) then sends the 7. Hoheishidan to 5478. OpenHOI3 dropped the 7., standing on target 4986.
- **The hold list's scores** (+0x17C, records {province, 0, score float}), read at the agent's next split: 5346 111, 5478 103, **4986 97**, 5218 97, 5425 94, **5543 85**. OpenHOI3 had 5346 115, 5218 105 and 4986 85 - tied with 5543, the first of equals the 7. Every other score agreed. The differences, +4, +8 and -12, are `CAIUnit_ProvinceHoldValue`'s 2 a ship based at the port (section 15): the transport fleets' bases.
- **The bases** come from the naval body's rebase at the second hour (section 64): the original's 14., 16. and 20. Kaigun to 5346, 19. to 5218 and 18. to 4986 - the bases its naval body sends them home to when it cancels their orders at noon (`MoveUnit` from 0x4D19BD). OpenHOI3 sent the 18. to 5346 and the 20. to 5218: the same scores in another order of fleets, 5346 reaching its level of 10 with the 18.
- **Why, on the listing (0x4D2039-0x4D2072)**: phase 6 walks the handled fleets' vector (`[esp+0x68]`-`[esp+0x6C]`) in the order they went on it and takes each out of the ready vector (`[esp+0xB0]`) by `Vector_SwapRemoveValue` (0x4DCDA0), the last ready fleet moved into its place each time. The ports of phase 7 are handed out in the order that leaves. OpenHOI3 took them out keeping the ready fleets' order.
- Built in OpenHOI3. The second hour's rebases and the noon split are then the original's for Japan, the 7. Hoheishidan sent to 5478; on 4 January 906 of 908 divisions move or stay as the hourly saves' (905) and 530 of 541 are bound for their province (529); against the played save 905 and 529 of 542. **Britain's fleet count is one over both hourly runs on 4 January** from then on (36 against 35): at 1 January 11:00 OpenHOI3's Far East Command, with troops listed for the sea, takes the 3rd Transport Ship Squadron, which the original hands East Africa Command. That is so with the old order too; only its lasting to 4 January is new. Entering the three saves unchanged; the 48 hours after July 1941 still 201 orders the same.

## 73. The transport gather's taken list is each agent's own; a joining fleet re-aimed by something not yet read (confirmed, and an open question)

Read on 2026-11-13 on the running game, a new game of the 1936 bookmark, for Britain's fleets, which from 1 January 11:00 parted from both hourly-save runs in OpenHOI3 once section 72 was built.

- **The gather at 11:00** (`CEU3AI_GatherTransportsForTheatres`), logged at its calls of `CAIUnit_SumTransportCapacity` (from 0x490E2D) and at the winner (0x491203, the fleet in EDI): the Army of India (port 6005, tonnage 63), **Far East Command (6394, 25), which takes the 3rd Transport Ship Squadron at 2078**, and **East Africa Command (10130, 35), which takes the same squadron again**. The attach commands run in order, so East Africa keeps it, as both hourly runs have it.
- **On the listing**: the list of fleets taken (`[ebp-0x4C]`, a list whose nodes hold the fleet at +0 and the next at +8, walked at 0x490F95-0x490FAD) is emptied at 0x490E30, right after each agent's capacity is summed - so it keeps one agent from taking a fleet twice and nothing more. A fleet another agent took is still its old agent's until the command runs, so it passes the test that its agent is not the taker. The record had "not moved already this pass" across the pass, and OpenHOI3 had built it so: Far East kept the squadron.
- **A joining fleet's re-aim, not read**: the 47th Navy, a light cruiser split off at Madras (6320) and given a join to the 1st Transport Ship Squadron as the two sail past each other, keeps its first path through 1 January in both hourly runs and in this one - it reaches 12102 and 12338 without a new one - and at 2 January 00:00, reaching 12350, has a path of one step to 11323, where the squadron stands; reaching 11323 after the squadron has gone on, it stays there with none, and never merges (still apart at 2 January 16:00). No `CEU3AI::MoveUnit` and no `IssueUnitOrder` was logged for it from 1 January 13:00 to 2 January 02:00, so the re-aim is not the AI's; `CJoinFleetOrder::IsActive` as the record reads it moves nothing. OpenHOI3 re-aims a join every hour at the target's place and merges the two by 1 January 22:00, which leaves Britain one fleet over both hourly runs on 4 January.
- Built in OpenHOI3: the taken list made again for each agent. Britain's fleets under each theatre are then the hourly saves' at 1 January 12:00 to 21:00, and part at 22:00 over the 47th Navy. The 4 January figures and entering are unchanged; the 48 hours after July 1941 still 201 orders the same.

## 74. A province's terrain is counted round its text point, which without a `text_position` is two pixels south of the centre (confirmed)

Read on 2026-11-13 on the running game, a new game of the 1936 bookmark, after Japan's 2. Independent Mixed Brigade and 1 Moukogo Kiheishidan were sent to each other's line positions by OpenHOI3 at the second hour: `CAIUnit::GetUnitTerrainModifier` logged for both gave the brigade's definition (`CUnit +0xC8`) the same adjuster, terrain 5 (plains), defence 166, at 8636 and 8748, where OpenHOI3 had 8636 forest.

- **Every province's terrain, read off the game**: the category id of each `CProvinceTemplate` (`CMap +0x2A60`, `+0xC` -> `+8`; `g_CMap` at rva 0x168557C) for all 14,168 provinces - the categories' order in `terrain.txt`, 0 ocean to 10 arctic. OpenHOI3's differed in 94 provinces, and **92 of those have no `text_position` in `positions.txt`**.
- **The count, read again on the listing** (rva 0x8A94D-0x8AE11; `FINDINGS-movement.md` section 8 gives the same block as 0x48A94D-0x48AE11, virtual addresses): x from the truncated text point's x - 10 and y from its y - 10, 20 of each (0x8ABB7-0x8AC8A); a pixel counts where the province raster (`CMap +0x20E0`) holds the province, by the category (`[ebx + index*4 + 0x2220]` -> `+0xC` -> `+8`) of the terrain raster's index (`CMap +0x20E4`); the strictly highest count wins (0x8ACA4-0x8ACBA), the first declared of equals; land on a water category takes the first that is not. That is section 8's rule. The point is the template's text position (`+0x3C`/`+0x40`, `cvttss2si` at 0x8AA3C/0x8AA41) - which, where the file gives none, is the bounding-box centre with y less 2.0, as the record's +0x40 already said. OpenHOI3 counted round the centre itself.
- With the point moved two pixels south, OpenHOI3's terrain is the running game's in all 14,168 provinces, and `OpenHOI3.SaveCheck weather` - whose 48 and 49 land provinces apart were each "agreeing given another terrain" - agrees in every province's eight figures in both pairs of saves. The near-map name is still drawn at the label, which keeps its own point.
- **The template's text position is not always the file's**: for 1692 provinces it reads otherwise in the running game (Porsangerhalvoya 3107, 2099 against the file's 3094.8, 2096.1; others at sixteenths, 3098.4375), so something writes `+0x3C`/`+0x40` after the terrain is counted. Not followed; the terrain is counted before it.
- Built in OpenHOI3. On 4 January 897 of 908 divisions stand where the hourly saves have them (896) and 533 of 541 are bound for their province (530); against the played save 884 and 532 of 542. Entering the three saves unchanged, the supply pass's 184 of 234 networks and every convoy unchanged, the map cache byte for byte.

## 75. A unit already redeploying is redeployed again; the 1 Moukogo's lag is the weather (confirmed, and measured)

Read on 2026-11-13 off the hourly saves and the listing, for five divisions both hourly-save runs had bound for the same province as OpenHOI3 on 4 January but standing elsewhere on the way.

- **The United States' 43rd 'Winged Victory' NG Division and 1st Cavalry Division**: both are re-aimed at 1 January 11:00 in both games - the 43rd from 3793 to 8080, the cavalry from 8080 to 3533 - while already under a strategic redeployment. In the hourly saves the order stays `strategic_redeployment` and the march goes on (the 43rd reaches 4083 at 21:00). OpenHOI3 posted a plain move: the unit lost its order, stood at nought progress for a day, and was redeployed only at the next day's pass - a day behind on 4 January.
- **On the listing**, `CEU3AI_ShouldRedeployStrategically` (0x499E50-0x499F37) asks the unit's province (land, +0xD4 -> +0x22), trespassing (+0x1A8), its battles (+0x11C), the target against its province and its neighbours, and the distance against max_speed (`CUnit +0xC8` -> `+0x108`) / 1000 x 0.25 x 200 or 600 - **and not the unit's order**. OpenHOI3's copy also answered no for a unit already redeploying, which was nobody's reading. Taken out.
- **Japan's 1 Moukogo Kiheishidan**, bound for 8748 in both games, marches 7234 to 7184 at 0.3 an hour in both until 3 January 10:00; then OpenHOI3 has a weather front over 7234 - precipitation 0.8 and climbing, the temperature below nought by 13:00 - and its pace falls to thousandths, while the hourly saves have only the temperature there and keep 0.3 to arrive at 3 January 03:00 the next day. The `march` check agrees in what an hour adds to every marching division from a save's state (400 of 400), so it is the new game's weather, whose fronts are born on the generator's draws, that parts - not the march.
- Built in OpenHOI3: the order clause taken out. On 4 January 901 of 908 divisions stand where the hourly saves have them (897) and 888 of 908 where the played save has them (884); moved or not and bound unchanged; entering unchanged; the 48 hours after July 1941 still 201 orders the same, and two fewer of OpenHOI3's alone.

## 76. An inactive plan's powers: refilled at midnight and by the plan commands, over each brigade's own maxima (confirmed)

Read on 2026-11-13 and 14 on the running game, new games of the 1936 bookmark, for the plans' `our_power`: on 4 January OpenHOI3 had 0 for 60 theatres - Denmark's, Estonia's, Australia's and most small countries' - where the hourly saves have the AI's figure, under one (Copenhagen HQ 0.188, Home Forces Command 0.606).

- **`CAIUnit::UpdatePlanPower` logged** (entry, agent in ECX; the plan at `CUnit +0x27C`/`+0x280`, active at `+0x204`): Australia's history theatre holds 59.093 and is inactive at its first call (01:00), and posts 0.606; Denmark's Copenhagen HQ, made by the AI as the game is entered, holds 0 and is inactive at its first call (01:00), works out 0.188 and posts nothing - the same whole number - and holds **77.195** at its next call (09:00), when it posts 0.188. The hourly saves have 77.195 from the 01:00 save.
- **Who writes 77.195**: data breakpoints on the HQ's `+0x27C` and `+0x204` from 02:00 caught only the 09:00 writes (the active byte by `CUnitPlan::SetActive` from `CSetPlanAttributesCommand`, then 0.188); so it is written inside the 01:00 hour, after the bind. `CUnit::UpdatePlanForceNeeds` logged for the HQ: called at midnight (2 January 00:00) from `CUnit::UpdateDaily` (return 0x1BB32B), whose caller is **`RunCountryDailyPass`** (return 0xDB293) - the caller the record did not have, which settles the "daily" - and an hour later from `CUnit::RefreshPlanForceNeeds` (return 0x1BD73C) under `Session::PumpCommands`: that is, from a command's execution. The record's callers of RefreshPlanForceNeeds are `CSetPlanForcesCommand`, `CSetPlanAttributesCommand` (a stance change) and `CSetPlanOpsAreaCommand`. The agent's bind posts the area before the activation, so the area command runs on a plan still inactive and refills it; the activation follows.
- **The gate, read on the listing (0x1BD429-0x1BD4C9)**: up `+0x1E0` to the top; where the top's plan is active and its `oob_level` (`+0x1F4`) is 0, nothing; otherwise, with no province list, the unit's own plan's powers are zeroed and `ComputePlanWantedSubUnits` writes them and its `min`. The record's account.
- **Each brigade's worth, on the listing (0x4E2175-0x4E229B)**: combat value x (strength `+0x5C` / slot 12, `CSubUnit::GetMaxStrength`) x (organisation `+0x60` / `CSubUnit::GetMaxOrganisation` 0x1AB700), each with no flags, in thousandths truncated, -1 over a zero. So a reserve brigade is whole at its reduced strength - Ireland's at 7.5 of 30 and its headquarters at 2.0 of 10, the penalty a quarter - and its organisation is set against its ceiling. OpenHOI3 had divided by the types' bare `max_strength` and `default_organisation`, which put Ireland's whole order of battle at 0.863, under one.
- Built in OpenHOI3: the refill each midnight and from the three commands, with the record's gate, over the brigades' own maxima. On 4 January the plans' own power is the hourly saves' in 93 of 106 theatres (44 before) and the enemy's in 97 (90); the 13 left are the AI's sums of division power, a few tenths apart. The divisions' figures, entering and the 48 hours after July 1941 unchanged.

## 77. A joining fleet is aimed again at midnight; the handled list puts the fleet joined first; three differences that are the original's spread (confirmed, and measured)

Read on 2026-11-14 on the running game, new games of the 1936 bookmark, for Britain's fleets - one over both hourly-save runs in OpenHOI3 on 4 January - and three divisions both runs had elsewhere than OpenHOI3.

- **The 47th Navy's way**: a light cruiser split off at Madras and joining the 1st Transport Ship Squadron as the two sail past each other keeps its first way through 1 January, is aimed at 11323 (where the squadron stands) at 2 January 00:00, at Madras (6320) at 3 January 00:00, and merges there by noon. A data breakpoint on its path count (`CUnit +0x140`) at 2 January 00:00 caught the path emptied (`CList_FreeAndClear`) and given (`SetUnitPath`) under 0x19C123 <- 0x19C210 <- `CUnit::UpdateDaily` (return 0x1BB086, just after its call of the order's slot 23) <- `RunCountryDailyPass`.
- **On the listing**: 0x19C140, in `CJoinFleetOrder`'s vftable (0x11C6E84, which its constructor at 0x19C220 writes) at slot 23, is **`CJoinFleetOrder::RunDaily`**: it resolves the fleet to join (+0x48/+0x4C); where it exists and the joiner's path ends (its last node, or nought with no path) elsewhere than that fleet's province (+0x130), it calls 0x19BFA0, which finds a way from the joiner's province to the other's (0x1F12B0), gives it with `SetUnitPath(unit, way, 1)` and writes the province to the order's +0xC. The record had slot 23 filled only by the reserve orders (`CReserveOrder::RunDaily`, `CAirReserveOrder::RunDaily`); `COrder`'s and `CNavalOrder`'s own slot 23 is 0x6BF890. `CJoinFleetOrder::IsActive`, hourly, aims nothing. OpenHOI3 aimed a joining fleet again every hour and merged the two by 1 January 22:00.
- **The handled list's order**, read at phase 6 (0x4D2039 and 0x4D2074; ready at `[esp+0xB0]`, handled at `[esp+0x68]`) for Home Command at 1 January 09:00: the ready vector in creation order as OpenHOI3's, and the handled vector with **the fleet joined before its joiner** in every pair - "1st Destroyer Squadron, HMS Argus", "2nd Navy, 1st Navy", "14th Navy, 7th Navy" - in phase 4 and in the merge alike. After the removals the ready vector reads Home Fleet, 27th, 2nd Submarine Squadron, 26th, 24th, 22nd, Reserve Fleet, 28th, 25th, 23rd, 21st Navy, and the rebases (`IssueUnitOrder` token 0x6DE from 0x4D3141, logged) go 27th, 26th, 24th, 22nd, 28th, 25th, 23rd, 21st. OpenHOI3 put the joiner first, which swapped every pair of the eight light cruisers' ports.
- **The original's own spread**: its new game's weather is not the same from run to run - the two hourly-save runs' provinces differ in their weather in 7,240 of 14,168 on 4 January - so Japan's 1 Moukogo Kiheishidan and Italy's 1a Divisione 'Superga', marching at both runs' pace in OpenHOI3 until a front of OpenHOI3's crosses their provinces (precipitation from 3 January 10:00 at 7234, 1 January 12:00 at 4039), stand where they do by the weather and not by the march. And the Dutch East Indies' second sealift target (`CArmy +0x2E8`, logged at 0x4C6484) came out 6434 in a third run, after 7780 and 7744 in two others (section 62), each moving the plan's debark and embark: the IIe Divisie 'Java's place follows it.
- Built in OpenHOI3: a joining fleet aimed again only at midnight, and the fleet joined first on the handled list. On 4 January every country's fleets are the hourly saves' (101 of 101) and every theatre's (106 of 106); divisions, entering and the 48 hours after July 1941 unchanged.

## 78. The naval score weighs a ship once; own fleets are handed out within the enemy's reach (confirmed)

Read on 2026-11-14 on the listing, for the plans' `min` - OpenHOI3 had 96 of 106 on 4 January against the hourly saves, every miss at index 39, the naval bomber, more negative than the save's (Home Command -5 against -3, the Imperial General Headquarters -7 against -4).

- **The weight, in `CAIUnit_ComputePlanForces`** (enemy fleets at 0x4B5BF2-0x4B5C29, the country's own at 0x4B5E38-0x4B5E63): per brigade, where the definition's type is the heavy cruiser's, +0.07 (or -0.07); **else** where its `is_capital` byte (+0x2F) is set, 0.15; **else** where it is not the submarine (enemy) or the transport ship (own), 0.02. One of the three. `heavy_cruiser.txt` carries `capital = yes`, so OpenHOI3, which added all three, counted a heavy cruiser 0.24 and any capital ship 0.17.
- **The hand-out of own fleets, in `CEU3AI_AssignSeaTargetsToAgents`**: the enemy's fleets (0x48C91D) and the country's own (0x48D340) both skip a port more than 2000.0 away (`comisd dist, 2000.0; ja`), so 2000 itself counts, and both need the ports' naval base levels to come to 1.0 or more (0x48C988, 0x48D3AB) - the record's account. OpenHOI3 applied neither test to its own fleets and left 2000 out for the enemy's.
- **Japan's Kwantung Army**, the one plan still apart (interceptors and tactical bombers 7 against the hourly save's 5): read at `CAIUnit_ComputePlanForces` on the running game, its agent held 124 brigades and a need (+0x354) of 57, 58 and 56 divisions at its passes of 2, 3 and 4 January - 7 each time, OpenHOI3's figure - and that run's save and the second hourly run both have 7. The first hourly run's 5 is its own.
- Built in OpenHOI3: both. On 4 January the plans' `min` is the hourly saves' in 105 of 106 and the played save's in 106 of 106; nothing else moved.

## 79. A lent unit is counted for its officers by neither country (confirmed, and measured)

Read on 2026-11-14 on the running game and off the hourly saves, for the plans' own power - 13 theatres apart in both runs on 4 January, CONUS East among them (4.950 against 5.104).

- **The sums at each pass**, logged at `CAIUnit::UpdatePlanPower` once both are made (0x4B50B3, the agent in ESI; +0x35C, +0x360, +0x358): CONUS East 7.563 and 6.203 on 1 January as OpenHOI3's, then **5.104 against OpenHOI3's 4.950** at 2 January 05:00 over the same 14 divisions; Bordeaux HQ 16.715 / 2.641 against 16.709 / 2.655, its enemy power falling to 1.735 on 4 January (OpenHOI3 2.200), which crosses a whole number and is posted.
- **Why CONUS East**: every US division's organisation in the hourly saves stands about 3% above OpenHOI3's (the 26th 'Yankee' NG Division 8.793 against 8.540 at 2 January 05:00). OpenHOI3's ceiling fell from 8.776 to 8.522 at 1 January 09:00, its officer ratio from 1.003 to 0.974, as its officer need rose 300 for the three armies (1st, 2nd and 3rd Army, a headquarters brigade each) its AI makes then. The original has the same three armies by 08:00 and its 26th's organisation reads 8.776, **8.932** (06:00), 8.776 (noon): its ceiling rose about 3% between the third and the eighth hour and fell back. That is the United States lending the Phillippine Force (three brigades, 300 officers) to the Philippines at the third hour and **no longer counting it**, until the armies' 300 bring the need back. OpenHOI3 went on counting a lent unit for its lender.
- **On the record**, `CCountry::RecountUnitTotals` makes its three passes over the country's own units with no expeditionary owner, the units of its faction's members lent to it, and its units waiting to be placed - so a unit lent to a country outside the lender's faction is counted by neither, as the Philippines' own brigades also show, their organisation unmoved by the lending. **Corrected in section 107**: the second pass counts the units in the faction's other members' lists that this country lent them - the lender counts, within its faction, and the host never. The conclusion here, that a unit lent outside the lender's faction is counted by neither, stands.
- Built in OpenHOI3: the officer need and the land brigades in service counted so. The 26th's organisation is then the hourly saves' at 06:00, noon and 2 January 05:00 (8.932, 8.776, 8.793); on 4 January the plans' own power is the hourly saves' in 96 of 106 theatres (93), the rest the AI's sums still a little apart; divisions and entering unchanged.

## 80. The AI promotes a leader for a leaderless theatre, and the unit's organisation pays (confirmed)

Read on 2026-11-14 on the running game and off the hourly saves, for France's enemy power at Paris - 0.021 in both runs on 4 January against OpenHOI3's 0.030 - and at Strasbourg.

- **The term apart**: of Paris's two front provinces, 2137 holds Belgium's Commandement côtier, the same in both (organisation 8.268), and 2429 holds **Luxembourg's Force Publique**, its theatre headquarters - organisation 20.061 in the save against OpenHOI3's 32.910.
- **Why**: in the hourly saves its organisation climbs to 31.396 at 2 January 03:00 and is **halved** at 04:00 (15.724, half of the hour's 31.448), as it is given leader 400002, Felix Bourbon-Parma - `leader=` appears on it in the 04:00 save and not before. Read on the running game on 4 January: the unit's `oob_level` (+0x1F4) is 0, a theatre, and its leader (+0x12C) holds **rank 4** - where his history gives 1 and then 2 on one date. `CUnit::MayTakeLeader` asks the exact rank 4 for a theatre, so OpenHOI3's leader pass found nobody fit (every fit nought) and its organisation was never halved.
- **The promotion is `CEU3AI_PromoteLeadersForCommands`**, as the record reads it: at the country's hour + 16 the leaderless headquarters counted by level and, from the corps up to the theatre, the first free land leader promoted by (4 - rank) - max(level - 1, 0) ranks - Felix from 2 to 4 at 1 January 12:00, Luxembourg's hour + 16 - and at the hour + 8 of the next day the leader pass, finding him fit, puts him on with both costs (`CAssignLeaderCommand(unit, leader, 1)`), the organisation halved. OpenHOI3 had not built the promotion, and its command moved a leader one rank only.
- Built in OpenHOI3: the promotion, and the command a number of ranks. On 4 January the enemy power is the hourly saves' in 99 of 106 theatres (97 before), Paris and Strasbourg among them; divisions, entering and the 48 hours after July 1941 unchanged.

## 81. Three last differences on 4 January: a fuel pool, a played run and the sealift's run-to-run spread (measured)

Read on 2026-11-14 off the hourly saves, the played save and OpenHOI3's traces; nothing new read in the executable.

- **Japan's air groups at 4986**: their fuel received on 2 January is 0.074 and 0.060 in the hourly saves (2. Nihon Koukuujieitai, two tactical bombers; 4 Zerosen no Hikodan, one interceptor) and 0.072 and 0.058 in OpenHOI3 - unequal in both, by `CUnit::ConsumeSuppliesAndFuel`'s share truncated to thousandths of the need, which OpenHOI3 builds - and 0.129/0.128 against 0.125/0.124 on the 3rd, 0.165/0.164 against 0.159 on the 4th. Worked back from the 18. Kaigun's share at the same draw (0.103 against 0.099, its ask 5.242 of a need of 19.024), the province held about 1.962 fuel before the midnight draws in the original and 1.909 in OpenHOI3: the difference is in what the daily pass leaves in the province, not in the draw. Both the fleet and the 4. Nihon Koukuujieitai are moving at that midnight in both games, so both burn what they are given.
- **Italy's three intercepts** end at 1936.1.6.5 and .6 in the played save and an hour earlier in OpenHOI3 - as in both hourly-save runs, which OpenHOI3 matches 3 of 3. The played run's own.
- **The four plans whose embark or debark differ** - Australia's, the Dutch East Indies', Japan's Imperial General Headquarters' and Republican Spain's - all turn on the order the sealift's areas come in, which differs from run to run (sections 62 and 71): Spain's votes went in 9590, 9569, 5002 in one run and 9569 first in another, OpenHOI3's in 5002, 9569, 9590, so its debark is 5002 where a run taking that area first would have it; Japan's port was 10653 in a watched run, OpenHOI3's, and 10651 and 5966 in the hourly runs; Australia's and the Dutch cases are sections 71 and 77.

## 82. A command is scored by how far the unit is beyond *it*, and a unit with a sealift target keeps its commander (confirmed)

Read on 2026-11-14 on the running game and off the listing, for the first difference the July 1941 series showed once three runs of the original were set beside one another: OpenHOI3 moving headquarters - Italy's Gruppo d'Armata Ovest 22 provinces at the first 14:00, and corps and armies of Canada, Spain, China, Brazil, Argentina and the United States - where none of the three runs moved them.

- **Three runs of the original** from `Ireland1941_07_16_07.hoi3`, saved hourly for 48 hours, give each other the same new way for 228 land units and another for 18, and one alone gives a way 105 times. A difference of OpenHOI3's is taken as its own only where every run agrees.
- **What moved the army group**: at Italy's hour + 3 (11:00) OpenHOI3's `OrganiseCommands` put the 2nd Army and 2a Armata, both directly under the theatre Cdo. Sup. Metropolitana, under Gruppo d'Armata Ovest, which then walked to them. In all three runs they stay under the theatre for the 48 hours; read on the running game on 19 July at 11:00, `CAIUnit::AssignToNearestCommand` is handed both in its army list and attaches neither.
- **Why**: each carries `target=5445` (written after its brigades, below the unit's header), and the function's first test skips a unit whose `CArmy +0x2E8` is above 0, or whose parent's is (0x4C27D8-0x4C2805) - in the record, not built in OpenHOI3.
- **The score, off the listing** (0x4C29B3-0x4C2B73): for each candidate K, `beyond` = (distance(U's destination or place, K's destination or place) - reach(K)) x 1000 (0x4C29F1-0x4C2ABC); score = (float)distance(U's place, K's place) (`+0x130`, not the destinations), + beyond / 1000.0 where beyond > 0, x 0.85 where K is U's parent, single precision, the least strictly under 1000000.0 (constants at 0x120A598, 0x120A300 and 0x120A9D0: 1000000.0, 1000.0 and 0.85). **The added term is U's distance beyond K's reach**; OpenHOI3 had added K's own distance beyond *its* parent's, which the record's "over_K where K's own over is above 0" read as. At n = 5 a unit beyond its parent's reach may go only while its `ai_garrison` (`+0x2C9`) is clear (0x4C2AD8).
- The same pass moved 1a Divisione Eritrea from VI Corpo d'Armata to Corpo d'Armata Celere on 19 July at 11:00 in the original - the move OpenHOI3 made on the 16th; the reorganisation was otherwise empty for Italy, Canada and Spain.
- Built in OpenHOI3: the target skip, the score and the garrison test. The 48 hours after July 1941: of the moves no run of the original makes, 112 to 88 against two runs and 84 against three; Italy's, Canada's, Spain's, China's, Brazil's, Argentina's and the United States' gone. On 4 January the own power the hourly saves' in 99 of 106 theatres (96 before), the enemy power in 101 (99); entering the three saves unchanged.

## 83. A province changing hands sets off a full pass for every friend near, in the same hour (confirmed)

Read on 2026-11-14 on the running game and off the listing, for the second difference the three runs of the July 1941 series agreed on: at 17 July 12:00 every run gives Bulgaria's divisions in Serbia new places and moves the headquarters of Bulgaria, Britain, Iraq, Germany and Italy, and OpenHOI3 gave none of it.

- **What happened at 12:00**: Barce (5485) passed from Italy to Britain, in OpenHOI3 as in the original. Reproduced on the running game - the save reloaded, 28 hours run, `CEU3AI::MoveUnit` logged at 12:00 - the eight moves come from `CAIUnit_FillLinePositions` (0x4CA2B3: Bulgaria's three divisions) and `CAIUnit_PullHeadquartersIn` (0x4CC42E: the five headquarters), the second run only on an agent's full pass.
- **Why those agents had a full pass**: the capture marks the two countries' theatres; `CAIStrategy::RefreshTheatreProvinces` ends with `CAIStrategy_TellFriendsOfTheatres` (0x4AC390), read whole: nothing unless our country's `province_count` (`+0xD08`) is at least 1; then for each country of our `non_hostile_countries` (`+0xF98`) other than ourselves whose `ai` (`+0x1D8`) is set and whose `province_count` is above nought, `CEU3AI_MarkAgentsNearTheatres` (0x48C090) with our tag. That walks the friend's unit agents (`+0x40`): each whose unit (slot 74) has `oob_level` 0 gets `area_dirty` (`+0x87`) = 1 where any of our theatres (`CCountry +0x570`) is connected to the agent's theatre (CAIUnit::GetArea, 0x4BBAE0) - `CTheatre_IsConnectedTo` (0xB0710), our theatre in EDI and theirs pushed: an area in both `+0x84` lists, or both headquarters resolving and `CMapProvince::CanUnitReach(their headquarters' province, our headquarters, 1, 1)`. Italy's theatres reach Bulgaria's and Iraq's headquarters overland.
- **And why in the same hour**: `CAIUnit::Tick` asks for the full pass - `hour == A6`, or `full_pass_pending` (`+0x84`) - at 0x4B09D2-0x4B09EA, **after** row 1's `SetArea` (0x4B08BE), slot 85 and the A9 focus areas; `SetArea` sets `full_pass_pending` (0x4BBA17). So an agent marked `area_dirty` sets its area at the top of its next tick and that same tick is a full pass. OpenHOI3 had asked for it first thing in the tick, so a marked agent's full pass came an hour late, and it had never told the friends.
- Built in OpenHOI3: the friends told at the end of a theatre build and refresh, and the full pass asked after the area. The 48 hours after July 1941: the moves every run of the original gives and OpenHOI3 did not, 12 to 5, and the same 208 to 215; Bulgaria's divisions and its 1-va Armija at 12:00 as the original's. Britain's three headquarters still differ: OpenHOI3's pull-in finds them bound where the original re-aims them. Entering the three saves and the 4 January check unchanged.
- **Not a fault**: in OpenHOI3 Sinkiang then joins the Comintern at 17 July 18:00, the Soviet Union's invitation accepted, and its agent, told by its new friends' refresh, moves its divisions; no run of the original makes a faction offer between 12:00 and 20:00 (`CFactionAction` slot 17 and `Apply` watched on the running game). Majors invite in the install's `ForeignMinister_HandlePeace`, which `ForeignMinister_Tick` runs on `math.random(10) == 1`, so the invitation is the draw's.

## 84. Two runs of a new game to 31 January, and the AI's fleets held to no range (confirmed, read on the listing)

Read on 2026-11-14. Two runs of the original from a new game (Germany played) were saved daily to 31 January 1936, and OpenHOI3's new game set beside both on days 7, 14 and 30. The two runs give the same place to 902 of 908 divisions on day 7, 889 on day 14 and 856 of 892 on day 30; a place both share and OpenHOI3 misses is OpenHOI3's.

- **France's two sealifts, in both runs**: the Division de Tonkin is aboard by 7 January and at Luganville (6610) by day 14; the 85e and 182e Divisions d'Infanterie d'Afrique go from Alger to Nice by day 7. OpenHOI3's divisions waited at their ports.
- **The transport sent while under way**: France's Flotte generale de transport, rebased from Toulon to Bordeaux and on its way there on 2 January (`path` to 3479 in the save), has a path to Alger the next day in both runs. In `CAIUnit::AssignAreaTargetsAndSealift`'s sending loop (0x4C7230-0x4C7372) a fleet is passed over where `Unit_GetAnchorProvince(fleet, 0)` - its destination or place - is embark (0x4C7244), or where **its order's slot 24 answers true and then** `UnitHasBlockingOrder` (0x4C725E-0x4C726B); then CanMoveTo, organisation >= 0.01, and the least ((1-org)+(1-strength))x2+1 times the sea distance / 1000. So a fleet on a plain way is sent. OpenHOI3 had passed over any fleet under way.
- **Range is the player's, not the commands'**: Bordeaux to Alger is 2375 by sea, the fleet's range 2000. `CEU3AI::MoveUnit` posts a `CMoveCommand` once slot 35 accepts the province, and `CMoveCommand::RouteUnit` (its slot 6, the execute) asks no range; `CSetOrderCommand`'s slot 14 (0x1E2A90), which its execute asks first, asks only that the unit and the province resolve and that a fleet or wing (slots 17 and 16) has a base (+0x98) - no range either. `COrder::IsTargetInRange`'s twelve callers are the orders' own tests, the order windows, `CUnit::OrderToProvince` (the right click), the air intercept's hour and `CAIUnit_ManageNavalUnits`. So the AI's moves and orders go anywhere; OpenHOI3's commands had held a fleet to its range from base whoever sent it.
- **The sailing** (`0x4D42D0`, called with the agent and the first idle transport in embark's port where `0x4D4D40(agent)` answers false), read as far as its decision: it needs a positive count at the fleet's `+0x2EC` and a plan with both embark and debark; it tallies, over the agent's land units (`+0x11C`) whose `target` is debark and whose anchor is in embark's area, all their brigades and those aboard (`CArmy +0x300`), whether any not aboard would still fit the transports' room, and the least hours any not aboard that fits this fleet needs to reach embark (its march speed, or the strategic-redeployment speed under that order). **Everyone aboard: it sails.** Otherwise, with one who would fit, it waits unless the fleet cannot reach debark (then nothing) or that one is further off than a threshold (0x120A4C8); with none who fits, it sails where the fleet can reach debark. To sail it issues `CEU3AI::IssueUnitOrder` with `transport` (0x3A8), or `invasion` (0x3A5) where debark's area calls for it (0x4D4C89-0x4D4D19), for debark. The branch for a fleet that cannot reach debark (escorts, 0x4D470F on) is not read.
- Built in OpenHOI3: a fleet passed over by the sending loop only where its order is a busy one and it is blocked; the AI's moves and fleet missions held to no range. On days 7, 14 and 30 the divisions placed as run E's went 889 to 892, 857 to 869 and 825 to 831, as run F's 889 to 890, 858 to 867 and 834 to 850; France's sealifts sail, the Alger fleet at 10566 on day 7 as in run E. Entering the three saves, 4 January and the 48 hours after July 1941 unchanged.

## 85. A war's start: the uncovered count leaves out the province attacked (confirmed, read on the listing)

Read on 2026-11-14. Two runs of the original from `Ireland1939_09_06_18.hoi3` - Germany six days into Poland - saved hourly for 48 hours: they give each other the same new way for 122 land units and one run alone gives one 34 times. OpenHOI3 gave 54 of those the same, 52 of its own alone and missed 54 that both runs gave, nearly all Germany's and Poland's.

- **At 21:00 on 6 September**, reproduced on the running game (the save reloaded, two hours run, `CEU3AI::MoveUnit`, `CEU3AI::IssueUnitOrder` and `CUnit::AIStandDown` logged for Germany and Poland): the 36. Infanterie-Division (mot) at 2269 attacks 2213 (0x4D7AB3) and the 6. Panzer-Division at 2154 supports it (`support_attack`, 0x4D7ADB). OpenHOI3 left both standing: both flagged to stay, so `movable < attackers` and no attack.
- **The flag's count**, `ai_uncovered_enemy_neighbours` (`CUnit +0x2BC`), written at 0x4D715A from the int at `[ebp-0x34]` that the loop 0x4D6EF0-0x4D7061 counts for the unit and the province it is offered (`[ebp-0x18]`): over the edges of the unit's province (`[ebp-0x24]`), not of kind 3, each neighbour whose template is simulated (+0x22), whose area answers its slot 0, and whose holder (+0x334) is an enemy (0x2F210) - **the province attacked is skipped** (0x4D6F69) - counts where `units_count` (+0x2C0, every unit standing there) plus the land units beside it stepping into it as their next province of the holder or its friends (`CollectUnitsMovingIntoProvince` with `enemiesOnly` 0, 0x4D6FA8) is at least 1, or where the unit's area holds one province and the neighbour's more than five (0x4D6FC1-0x4D6FDA); and is covered - not counted - where a land unit of the country standing in the unit's province is bound for it (0x4D6FE4-0x4D7023), or, at stance 4, any land unit of the country (`+0xBAC`, 0x4D702B-0x4D705F). OpenHOI3 had counted the province attacked, asked only for a land unit standing there, and taken any unit of the country bound there as covering it whatever the stance. So a lone neighbour - the one attacked - kept every unit beside it supporting.
- `target_area_provinces` (`CAIUnit +0x1CC`) was empty for both German agents at 21:00, read on the running game; it played no part.
- Built in OpenHOI3. The 48 hours after the 1939 save: the same as both runs 54 to 77, both runs' ways missed 54 to 33, OpenHOI3's alone 52 to 46. Entering the three saves, 4 January and the July 1941 series unchanged but for one German attack an hour later there.

## 86. A change of stance scores the area at the stance it leaves (confirmed, read on the running game)

Read on 2026-11-14, for the war start's next difference: at 21:00 on 6 September 1939 OpenHOI3's Oberkommando des Heeres pulled five divisions into the line (2570, 2700, 2701) and so placed no garrison or reserve that hour, where both runs of the original pulled none and placed both.

- **Entering a load, in both**: logged at `CEU3AI::UpdateUnitStances` and `CAIUnit::SetPlanStance` for Germany while the save was loaded - the first pass finds both agents bound with `front_coverage` (`+0x368`, the constructor's 0.0, 0x4AF9DE) nought, and posts stance 2 for OB West and the Oberkommando, whose saved stance is 4; the second, with coverage 1.000 and 0.931, posts 4 again. OpenHOI3 did the same.
- **What the scores are made at**: `SetPlanStance` calls `CAIUnit::ScoreOpsAreaProvinces` and `UpdatePlanAxis`, both of which read the plan's stance off the unit (`CUnit +0x208`) - and the new stance has only been posted (`CSetPlanAttributesCommand`). So the scores are made at the stance being left: after entering, the plan stands at 4 and its area is scored at 2 until the area is next set. Read on the running game at the end of `CAIUnit_FillLinePositions` (0x4CA9AA) at 21:00, the Oberkommando's positions are the stance-2 scoring's - 2701, 2700, 2327, 2503 and 2095 wanting 3 each - and nothing moves. OpenHOI3 had scored at the new stance, wanting 5 at 2570, 2701 and 2700.
- Built in OpenHOI3: the scores and the axis made at the plan's stance as it stands. The war start's 48 hours: OpenHOI3's ways alone 46 to 37, both runs' missed 33 to 31; the July 1941 series' ways no run gives 102 to 77. Entering the three saves and 4 January unchanged.
- Left over: positions of equal score come out in another order (OpenHOI3 2327, 2503, 2701, 2700; the original 2701, 2700, 2327, 2503), the insert at 0x4DD4B0 not read for equals.

## 87. A redeploying unit attacked goes round, out of the battle (measured)

Read on 2026-11-14 off both runs' saves of the war start, for Poland's 55. Dywizja Piechoty (Rezerwowa): at 20:00 on 6 September 1939 it stands at 2447 under a strategic redeployment (an attack delay counting) with the path 2570 2701; at 21:00 the German 20. Infanterie-Division (mot) has attacked 2447, and the battle there has **no defender** - the 55. stands at 2447 with the path 2508 2571 2701, 0.8 walked, and `retreat=yes`, in both runs.

- A battle is made only with a defender found (`CCombatManager::StartCombat`, FINDINGS-landbattle.md), so the 55. was in it and left within the hour: `CStrategicRedeploymentOrder::IsActive`'s step 3 - its next province (2570) an enemy's or fought over - cancels its movement and routes it again with the very safe finder from where it stands, the new path given through `SetUnitPath`, which takes a unit in a battle out of every battle that lets it go (a land battle always does) and marks it retreating where it was holding ground; step 4, "in a battle: false", then finds it in none and the order goes on.
- OpenHOI3 had given the new path without leaving the battle, so the division stayed a defender, and the AI's call-off then stood it down ("losing defence") - a stop where both runs show it going round. Also, Warszawa's garrison block counted that division only where it was bound (2701) and not where it stood (2447), marking the 13. Dywizja Piechoty a garrison as well and so keeping it out of the reserves until 00:00 - the record's "standing or heading there" (FINDINGS-moving.md, section A.3), which OpenHOI3 had read as the one or the other.
- Built in OpenHOI3, both. The war start's 48 hours: the same as both runs 78 to 85, another end 13 to 7; OpenHOI3's ways alone 36 to 48, the extras later in the 48 hours from states that have parted. Entering, 4 January and the July 1941 series unchanged.

## 88. A unit marching into a battle is not the AI's to move, and a battle with one side gone picks no tactic (confirmed, read on the running game)

Read on 2026-11-14, for the war start's next differences (`Ireland1939_09_06_18`, two runs saved hourly).

- **The march speeds were not the difference.** The `march` check of OpenHOI3 had built each division out of a new game's brigades and technology - right for a save of early 1936 and not for 1939 - and agreed on 45 of 61. Given the save loaded as a game it agrees on 57 to 60 of 55 to 61 an hour over seven hours: Poland's divisions are falling back (`retreat=yes`), a tenth faster, and the brigades are 1939's. Three are left unread: a Hungarian cavalry division in mountain mud, a German division of a headquarters brigade alone, and one hour of a German infantry division.
- **The pull-in of a headquarters attacking.** At 18:00 Poland's Armia Modlin stands at 1809 with the path 1749, attacking (`combat_hours` 115), and both runs keep it so for thirty hours. Logged on the running game in `CAIUnit_PullHeadquartersIn` after the pick (0x4CC3F9): `Armia Modlin at 1809: pick 1809 against 1749` - the pick is OpenHOI3's - and then `CMapProvince::CanUnitReach(1809)` true and `CEU3AI::MoveUnit(1809)` from 0x4CC42E with `+0x2CC` 1749, and **no** `CUnit::AIStandDown`: at 0x49A900 the unit's slot 35, `CUnit::CanMoveTo` (0x1C2BA0), answered 0 for 1809, and `MoveUnit` returns at its second gate. The clause is the record's "no where it has a path, battles, and a battle in the next province of its path": a unit marching into a battle cannot be sent anywhere, its own province included, so the AI neither halts nor re-routes it. OpenHOI3's AI move had no such gate and stood the headquarters down; its click test (`MayMoveTo`) lacked this clause and the one before it, "no where it has battles and its CanRetreatToProvince slot refuses the province" - slot 19, which **CArmy and CNavy share** (`CUnit::CanRetreatToProvince`, 0x1C5C60, read off both vftables on the running game; CAir's is its own, 0x1D0B30).
- **A battle with one side gone.** With the AI no longer re-sending its attackers, the German 20. Infanterie-Division (mot) walking into 2447 - whose defender, Poland's 55. reserve division, had gone round (section 87) - walked at full speed and ran its attack delay down 1.762 an hour, where the saves have 0.159 and 0.250 for its four battle hours: no tactic. The battle's sides in both runs' saves carry no `tactic=` key, where every other battle's do. `CCombat::PickTactics` (0x16E9DB, 0x16E9E8) and `CCombat::SumTacticEffects` (0x16EB1B, 0x16EB21) both ask each side's `+0x5C`, the count of `countries` (`CCombatant +0x54`, the countries still in the fight, made again as units leave) and not of `own_countries` (`+0x64`, kept). OpenHOI3 had asked the kept list.
- Built in OpenHOI3: the march check's `loaded` switch and the tactics' list. CanMoveTo's battle clauses were built whole in OpenHOI3's `MayMoveTo` separately, and on them MoveUnit's gate in the AI's move (`CAiMoves.Move`). The war start's 48 hours: with the tactics asked of the countries still in the fight, OpenHOI3's ways alone 36 to 32 and nothing else moved; with MoveUnit's gate as well (CanMoveTo asked before the AI's every move, waiting on OpenHOI3's whole CanMoveTo being built), the same as both runs 94 to 105, both runs' ways missed 24 to 14, OpenHOI3's alone 36 to 26. Entering the three saves, 4 January and the July 1941 series unchanged by either.

## 89. Britain's Royal Marines at the war's start: the staging areas, a friend's area reinforced, and boarding on arrival (confirmed, read on the running game)

Read on 2026-11-14, for the war start's British differences (`Ireland1939_09_06_18`): both runs send the 1st Royal Marines Division from Pembroke to Newcastle at 04:00 on 7 September and the 2nd from London at 09:00, both on strategic redeployments; OpenHOI3 sent neither.

- **Who sends them.** `CEU3AI::MoveUnit` logged for Britain: the 1st from `CAIInvasion::MarchLandForceToPort` (0x4A0357), two fleets to Newcastle from `CAIInvasion::SailAndIssueInvasionOrder` (0x4A0C9F); the 2nd from `CAIUnit::AssignAreaTargetsAndSealift` (0x4C7136) with the 5th Navy (0x4C739B). Read from memory at 05:00: Britain's ranked areas (`CEU3AI +0xC8`) one entry, France's main area, score -1926, distance 0; the failed list one; one `CAIInvasion`, objective 2422 Cherbourg, embarkation port and rendezvous 1255 Newcastle, land force the 1st Royal Marines alone, two fleets. Germany, France and Poland rank nothing.
- **The staging areas** (`CEU3AI_RankInvasionAreas`, read on the listing). Germany's capital area borders France's; France is Britain's friend at war with Germany, in its faction, not Poland - so the neighbour step marks Germany's area as touching Britain (failed) and France's as a staging area. After the cut to ten (0x496ACF-0x496B29): the areas of the priority provinces (`CEU3AI +0x118`, gathered at 0x495AFA-0x495C1E in first-seen order) held by a country `CCountry::IsSameSide` or co-belligerent (`CDiplomacyStatus +0x58`) and not `CCountry::IsEnemyTag`, rebels and an empty holder skipped, are added (0x496B42-0x496C22); then each staging area not failed: `AreaPair_SeaRouteOpen` from the capital's area or failed (0x496C6F-0x496CDD); one of our own needs 40 provinces of neighbour areas at war with us (rebels, or an undeclared war covering the neighbour's first province, counting) - 25 where one is its holder's acting capital area (0x496D1D-0x496E62); s = 500.0, or 10500.0 for a priority area (0x496E68-0x496E9A); k = max(fistp(s / 5.0), 5); the AI generator's draw inline (0x496F5A-0x496FBD: the tempering's two right shifts arithmetic and the remainder signed); s = float(s + draw % k) - 5 x provinces; x 2.0 where the area is its first province's holder's acting capital area (0x497026-0x49705F); fistp; inserted with distance 0 (0x49C240). France's area has 309 provinces: (500 + 82 - 1545) x 2 = -1926. The final cut (0x4970B2-0x497136): while more than one entry is left, the tail popped where its score is under the head's / 10, truncated.
- **A friend's area reinforced** (`CEU3AI::PlanAmphibiousInvasion`). France's area, holding Paris, is special for Britain in 1939: N capped at 5, the landing the port nearest London by distance x 3000 / naval level - Cherbourg. Only the 1st Royal Marines is a candidate: Britain's home area is its capital's, borders nothing hostile, but is well ported (`COwnerArea_IsWellPorted`), so its need is not halved and no other division is spare; the 2nd Royal Marines is not ready. OpenHOI3 had no neighbour step, no staging areas and no friendly branch, and halved the need without the well-ported test.
- **Boarding on arrival.** The 1st 'London' Division, under the sealift for Lerwick (417, `target`), reaches Newcastle at 06:00 and is aboard the 4th Navy in that hour; the fleet has its way at 07:00 and is at sea at 09:00. Logged: `CUnit::AdvanceMovement` tells the unit's own agent through `CAIUnit` slot 71 (0x4D5530, called at 0x1CB04C) on every entry into a province; slot 71 sets the agent's `reassign_areas_now` (+0x5C) where the unit has a target and now stands in its area, and otherwise - no path, not carried, standing on the plan's embark (`CUnit +0x284` of the agent's unit) - calls 0x4D4070, which posts a `CLoadUnitCommand` for the first fleet in the province that is the agent's own, can carry it and is on the agent's transport list (+0xEC), marking the fleet's `+0x2CA`. The load runs in the hour; `CNavy::AddCarried` tells the fleet's agent through slot 69 (0x1CF116), which clears the unit's `ai_held_back` and `ai_garrison` words and calls `CAIUnit_SailTransportOrWait` - logged with the carried count already 1 - which issues the transport order to 417 at once (0x4D4D2D). Its far threshold is the double at 0x120A4C8: 50.0 hours.
- **Released at sea.** At 09:00, Home Command's daily pass: the keep-or-release call of `CAIUnit_MayShipUnitToArea` (0x4C584E) answers 0 for the London division at sea (10539, carried) - its area is the null one, whose `AreaPair_SeaRouteOpen` has no port at war - so its target is cleared, Lerwick is short one again, and the 2nd Royal Marines is given it.
- Built in OpenHOI3, all of it; the sail is asked as the AI posts the load (ours: a command posted by another command waits a drain there). Britain's moves are the original's for the 48 hours; the July 1941 series' shared ways 186 to 215, its own alone 114 to 78; entering the three saves and 4 January unchanged. The staging draw shifts the AI generator, and with it Germany's foreign minister: a diplomacy change marks Germany's theatres and OpenHOI3 makes a western theatre (Euskirchen HQ) both runs never make in these 48 hours, which moves its western divisions - the war start's German ways alone 17 to 46; whether the original's own remake would make it is not known.

## 90. Germany's theatres made from nothing at the war's start, called on the running game (confirmed)

Read on 2026-11-14, for section 89's open question: OpenHOI3 made Germany two new western theatres 23 hours after `Ireland1939_09_06_18`, which both runs never make. The maintainer allowed the one call this needed.

- **What starts it in OpenHOI3**: Britain's foreign minister invites Australia into the Allies (proposed at hour 22, accepted at 23); Australia joins the Allies' wars, and each country whose war changes - Germany among them, gaining an enemy - has its strategy made again at once and, nobody playing it, its theatres made from nothing (`CAIStrategy::BuildTheatres` with its flag set). Both runs' saves keep Australia out of the Allies for the 48 hours. The invitation is the install's Lua: `ForeignMinister_Tick` runs `ForeignMinister_HandlePeace` only where `GetAIRand() % 7 == 0`, and there a major in a faction proposes `CFactionAction` to a country in none where it is selectable and `DiploScore_InviteToFaction` is over 50 (`script/ai_foreign_minister.lua`). So whether it comes is the AI generator's draw; section 89's staging draw moved OpenHOI3's.
- **The original's mark and its refresh**: Germany's `theatres_dirty` (`CCountry +0x580`) set at 19:00 on 7 September is cleared within the day, and Germany keeps its two theatres - the refresh, as the record has it for a marked country with theatres.
- **The original's build from nothing**: at hour 23, `CAIStrategy::BuildTheatres(&Germany's strategy, 1)` called once on the paused game (Cheat Engine's `executeCodeEx`, stdcall). Before: two theatres, ids 5 and 6. After: four - 6 and 5 kept by overlap, and two new, ids 1204 and 1205, neither hot, with 3 fronts and 1. Their two province lists, the saved one (`CTheatre +0x30`, count `+0x38`) and the one `CTheatre::AddProvince` fills (`+0x60`, count `+0x68`): 140/182, 84/103, 42/53, 29/31; areas 2, 1, 1, 1. **OpenHOI3's build at the same hour gives the same four theatres, the same fronts and hot marks, and `AllProvinces` 182, 103, 53 and 31** - the `+0x68` list's counts, theatre for theatre. Only the new ids differ (OpenHOI3's counter had run on through the other countries remade before Germany).
- So OpenHOI3's theatres made from nothing are the original's here, and the war start's German difference is the AI generator's draw on Britain's invitation, which neither run of the original made in its 48 hours.

## 91. The line's second-ring draw is seeded with the unit's own serial (confirmed, read on the listing)

Read on 2026-11-14, for the war start's last difference before its 22nd hour: entering `Ireland1939_09_06_18`, both runs send Guangxi's Duli Di'8 Shi to 7586 and Duli Di'25 Shi to 7553 and leave Duli Di'28 Shi at 5861; OpenHOI3 sent the 28th to the second ring (5866) - a line move, so the garrison step did not run.

- **The branch** (`CAIUnit_FillLinePositions`, 0x4CA1CF-0x4CA2B3): with no position for the division and it standing in none, and a second ring (`+0xA0`) not empty, a fresh MT19937 on the stack is seeded with the unit's `+0x14` (0x4CA1F7, the game's own seeding 0x6A2BF0, then the twist 0x6A2C80 with the index at nought) and its first word tempered inline - both right shifts arithmetic (0x4CA237, 0x4CA267) - and taken by the signed remainder of the ring's size (0x4CA26F); the ring province so drawn is passed over where it is null or the province the division is bound for or stands in (`[ebp-0x14]`, 0x4CA27F), else asked `CMapProvince::CanUnitReach(p, unit, 1, 1)` and, true, `CEU3AI::MoveUnit(unit, p, 0, 1, 1, 0)`, the line counted as moved (0x4CA2B3) whatever the move posts.
- **The seed is the save pair's serial**: Guangxi's Nanning HQ's ring, read from memory, is 5846 5866 7574 5861, OpenHOI3's the same in the same order; the 28th is `{ id=6200 type=4713 }` in the save, minted in play, and OpenHOI3 numbers type 4713 after the history's counter (11903). Seeded with 6200 the draw is index 3 - 5861, where it stands - so nothing moves and the garrisons go, both runs' moves; seeded with 11903 it is index 1, 5866.
- Built in OpenHOI3: the draw seeded with the original's serial (`CGameState.OriginalSerial`), the bound-or-standing and reach tests, and the line counted moved as the original's. The war start's 48 hours: every way to the 22nd hour the runs' own; entering, 4 January and the July 1941 series unchanged.

## 92. A headquarters at sea keeps its port and its divisions (confirmed, read on the running game)

Read on 2026-11-14, for the July 1941 series' Canadian difference: at 14:00 on 16 July OpenHOI3 pulled Canada's 1st Army Group, 1st Army and 3rd Corps towards 6666 and its 2nd Army and 1st Corps towards 6883; all three runs leave them on their ways to 8516.

- **The picks** (`CAIUnit_PickProvinceAmongSubordinates`, logged in `CAIUnit_PullHeadquartersIn` for Canada): the original's corps 20900 - OpenHOI3's 4th Corps - stands at sea (14045, then 11107) and keeps the 1st Candian Division (5167), 1535 and 7045 for the eight hours, its pick answering null; OpenHOI3's corps had lost them by 14:00, to the 3rd and 1st Corps, so their picks went south.
- **Why they moved in OpenHOI3**: `CAIUnit::AssignToNearestCommand` passes a division over where it or its commander has a target (`CArmy +0x2E8`), and the corps is `target=6996` in the save. Read from memory at 14:00 the original's corps still has 6996, carried and with no movement destination; OpenHOI3's had been released on entering ("may not be shipped") and never given back.
- **What the original does**: at entering its keep-or-release (`CAIUnit_MayShipUnitToArea` after 0x4C584E) answers 0 for the corps at sea too - the null area, no port at war (section 89) - and clears the target; the same pass's headquarters step then gives it back: every non-division with no target, not a theatre, is handed the port nearest the objectives of the area most of its land children stand in, **where that is not its own** - and a unit standing in no area has none of its own, so any area its children stand in will do. OpenHOI3 had passed over a headquarters standing in no area.
- Built in OpenHOI3. The July 1941 series' ways the runs never give 78 to 75, Canada's five gone; the war start's 105 to 110 the same as both runs, 14 to 9 missed, 56 to 45 alone; entering and 4 January unchanged.

## 93. The odds keep a finished battle's toughness, and a loaded battle's first odds are not repeatable (confirmed, read on the running game)

Read on 2026-11-14, for the July 1941 series' German difference: at noon on 16 July OpenHOI3 sent the 6th H Arm Division from 2332 into 2390; all three runs of the original (wb, wc, wd) keep it on its way to 2448.

- **The stale product, seen.** The attack on 2390 by the 58., 68., 69. and 30. Infanterie-Division, all four with the way {2390}, has ended by 10:00 in wc and wd, and in wb it is called off at entering. Logged at `CAIUnit_ManageLandUnits`' first odds for a target (0x4D73A8, `[ebp-1C]`) in wb, the original's odds for 2390 stay **10.15, 10.36 and 10.35** at 08:00, 09:00 and 12:00, with no battle at 2390 at any of those hours - so the four still count their toughness; at 4 the stance's enough-bar turns the 6th H Arm away. OpenHOI3, which counted toughness only for a unit fighting or with attack hours, fell from 10.37 to **2.80** once its battle ended, and the 6th H Arm, raising it to 3.16, went in. This is section 7 of FINDINGS-attackodds.md watched: `CUnit +0xF0`/`+0xF8` are written only by a combat tick and never cleared.
- **A loaded battle's first odds differ from load to load.** The same save, Ireland1941_07_16_07, loaded in four fresh processes, gives the entering pass's first odds for 2390 as **6.64** and **16.66** in two of them (logged), and calls the attack off in the other two (`CUnit::AIStandDown` from 0x4D7BCF, the cancel branch, which needs both odds under 0.8) - in one of those the attack on 1869 as well. The recorded runs: wb cancels 2390 and keeps 1869, wc and wd keep both. That is section 46's fault - each unit's cached model half is never initialised on a load, so its first estimate counts it or nought by what memory held - and not the products, which the constructor zeroes and no save key holds (the loader not read for them). OpenHOI3 keeps both attacks at entering, as two of the three recorded runs do.
- Built in OpenHOI3: a unit counts its last battle hour's product from its first battle hour on, kept when the battle ends, and none after a load until a battle works it out. Against the consensus of the July 1941 series' three runs, ours' ways alone 75 to 58, the shared 215 unchanged; at the war's start (Ireland1939_09_06_18, two runs) 110 to 113 the same, 9 to 6 missed, 45 to 42 alone; entering and 4 January unchanged.

## 94. Moving into a province means bound for it, not stepping into it (confirmed, read on the listing)

Read on 2026-11-14, for the July 1941 series' 5th H Arm Division: at 21:00 on 16 July all three runs of the original send it from 1306 into 1395 by a plain move - its way {1395} in the 21:00 save, no order block - and it joins the battle there at 22:00; OpenHOI3 gave it a support attack, so its way came an hour later.

- **Why ours made it stay**: its uncovered count found 1351, beside 1306, empty but with the holder's friend stepping in - the Soviet 5th Army, a headquarters defending at 1395 whose way is {1351 1396 1487 1530}.
- **What the original asks**: `CollectUnitsMovingIntoProvince` (the call at 0x4D6FA8 for the uncovered count) takes a unit's province as `provinces[*(unit +0x13C)]` where `+0x140` > 0 (`mov ecx,[esi+0x13C]; mov edx,[ecx]` at 0x4B1658-0x4B1663) - and `+0x13C` is the path list's **last** node (FINDINGS-movement.md: `+0x138` first node, `+0x13C` last, `+0x140` count). So it counts units whose way **ends** in the province. The 5th Army, bound for 1530, does not count, 1351 is covered, the 5th H Arm need not stay. The same collector answers the air triage's "airfield marched on" with enemies only.
- Built in OpenHOI3 for both. Against the July 1941 series' three runs ours' shared ways 215 to 216, its own 58 to 57, none 5 to 4; at the war's start 113 to 114 the same, 6 to 5 missed, 42 to 43 alone; entering and 4 January unchanged.

## 95. The hour walks a country's units in the order of its list, which is the save's tree on a load (confirmed, read on the running game)

Read on 2026-11-15, for the July 1941 series' 181. Infanterie-Division: at 21:00 on 16 July the original adds it to the attack on 1750 as a fourth unit - its odds going 0.74, 1.29, 1.99 and 2.26, logged at `CAIUnit_ManageLandUnits`' trial (0x4D78E8) - and, as it must stay, gives it a support attack; both runs then give it its way at 23:00 and its first hour of fighting at 24:00. OpenHOI3 gave the way at 22:00.

- **Why an hour**: the support attack's way comes from its order's hourly check, `CSupportAttackOrder::IsActive`, once a land battle is in the province; the battle at 1750 is started at 22:00 by the look ahead of the 81., 57. and 11. Infanterie-Division. `RunCountryHourlyPass` runs `CUnit::CheckOrderAndCombat` - the order's check first, then the look ahead and the march - unit by unit down `country->units` (`CCountry +0xBAC`). So whether the 181. finds the battle at 22:00 is a matter of who comes first in that list.
- **The list, read**: Germany's at 21:00, walked node by node (`{unit, ?, next}`, the unit's serial at `+0x14`): 255 units, the 181. 31st, the 11. 46th, the 81. 99th, the 57. 120th - so the 181. looks first, finds no battle, and waits an hour. **The order is the save's unit tree walked children first**: all 253 units the save holds stand in the list in exactly that order, and the two since - the 26th Air wing (23840) and the 214. Infanterie-Division (15154) - at its end, in that order. OpenHOI3 already kept that order for reinforcement and upgrades (savegame.md, section 5); its hour went by number.
- Built in OpenHOI3. Against the July 1941 series' three runs the 181. is gone and the rest reshuffled by battles whose rolls now fall otherwise: 216 the same, 59 alone, 4 none; at the war's start 109 the same, 12 missed, 45 alone - the misses a battle at 2213 that OpenHOI3 fights to its 28th hour where the original's was over before its 18th, a matter of the generator; entering and 4 January unchanged.

## 96. A tactic's weight is OpenHOI3's to the thousandth, and the pace through a battle at the war's start is the draw's (confirmed, read on the running game)

Read on 2026-11-15, for the war-start series' battle at 2213 (Ireland1939_09_06_18): OpenHOI3's lasts from the 4th hour to the 16th, its attackers walking 0.145 an hour and their attack delay running down 0.25 an hour; both runs of the original walk 0.35 and run down 1.76 and 1.51, and the 36. Infanterie-Division (mot) is in 2213 twelve hours later than in OpenHOI3. The saves name the tactics: the original's attacker took superior breakthrough (12) in one run and breakthrough (11) in the other, the defender basic defend (2) in both; OpenHOI3's attacker took basic attack (1), which adds no pace.

- **The weights, logged** at `CCombatant::PickTactic`'s store of each (0x164CAF, the tactic's number in ECX, the weight in EAX) when that battle picks at the 4th hour: the defender 2:15000 6:1000; the attacker, skill lead 2, aggressiveness 0, nothing favoured, 1:15000 3:10000 4:1500 8:10000 11:16000 12:3000 14:10000 - **OpenHOI3's weights tactic for tactic**. So a technology's tactic figure adds to the weight per level as OpenHOI3 has it, and the triggers hold alike - blitz among them, through `skill_advantage = 2`.
- **The listing agrees with the spec**: weight = the technology status's table (`+0x24`) at the tactic's index (`+0x80`) + `base` (`+0x88`); the favoured one times 1 + `INITIATIVE_PICK_COUNTER_ADVANTAGE_FACTOR` x `floor(skill difference x 1000 + 0.5)` / 1000 (0x164BE7-0x164C59, the constants 0.0005 and 1000); times 1 - `AGGRESSIVNESS_SELECTION_IMPACT` x the aggressiveness distance held to 0..1000.
- So the pace through the battle is the draw's: breakthrough is 16 of 65.5 there. The two original runs' picks over all 38 battles of the series' saves were 10 basic attack, 8 assault, 2 reckless assault, 6 shock, 5 breakthrough, 4 superior breakthrough and no blitz, each battle by its own weights. Nothing changed in OpenHOI3.

## 97. A finished unit's province is the first best in the area's own list (confirmed, read on the listing)

Read on 2026-11-15, for the July 1941 series' German 14th and 26th Corps: at 08:00 on 17 July OpenHOI3 pulled both towards 1485 after their children, among them the 214. Infanterie-Division bound for 1306; in all three runs that division stands at Danzig (1626), bound for 1747. It was a finished unit waiting in the save, and the original placed it at Danzig at 10:00 on 16 July in every run; OpenHOI3 placed it at Berlin.

- **The score ties**: Berlin 0 of local IC + 10 as the acting capital = 10; Danzig 0 + 2 x its land fort of 5 = 10. Strictly higher wins, so the first found keeps it.
- **What is walked** (`CEU3AI::DeployFinishedUnits`, 0x48BA65-0x48BB7F): the acting capital province's area (`CMapProvince +0x2B4`), its province list at `+0x24`, node by node (`{province, ?, next}`, next at `+8`); the score from the province modifier's `+0x80` (local IC, as a float over 1000), `+0x50` and `+0x58` (land and coastal forts, each truncated to whole levels and doubled), +10.0 where the province's id (`+0xD0`) is the country's acting capital (`+0xE24`); `comisd ... jna` keeps the first of equals. So Danzig, before Berlin in the area's list - the network's own order, found from the country's lowest-numbered province, depth first by edges - wins.
- Built in OpenHOI3: the placing walks the network's area. Against the July 1941 series' three runs ours' ways alone 59 to 57; the war's start, entering and 4 January unchanged.

## 98. A division a drop has claimed stays under its corps, and a corps all of whose children are in reach stays put (confirmed, read on the running game)

Read on 2026-11-15, for the July 1941 series' German 14th and 26th Corps, which OpenHOI3 pulled towards 1485 at 08:00 on 17 July and all three runs leave where they stand.

- **The pull-in, logged** at `CAIUnit_PullHeadquartersIn`'s take of each unit (0x4CC35E; the agent is the stack argument `[ebp+8]`, not ECX) and at its reach test (`CUnit::CommandReachFrom` called at 0x4CC3B2, the figure read at 0x4CC3B7): the 14th Corps at 1857, standing, not trespassing, its agent at war on the front - and **every child at full reach**: the 4. Gebirgsjäger at 1677, the 12. at 1622, the 1. Panzer at 2377 and the 24. at 1679, 1000 each. So it is not pulled in. The 26th Corps' 208. Infanterie-Division at 1800 is at 0, so the 26th is pulled in, and its pick answers 2041, where it stands. OpenHOI3's reach is the same figure for the same pairs.
- **What differed is the children.** OpenHOI3's 14th Corps had a fifth, the 1. Fallschirmjäger Division at Berlin (reach 878). In the save that division is aboard the 14th Air wing, its `parent` the 26th Corps and its `staging_province` 5138, and its parent stays the 26th Corps in every save of the run. OpenHOI3's daily ladder had moved it to the 14th. `CAIUnit::OrganiseCommands` (slot 85) sorts the subtree's land units into level lists **leaving out its own unit, one carried by a fleet (`CArmy +0x300`) and one slot 86 answers true for** - the sea lift's or a drop's claim, which a paratroop division with a staging province is - so the original never offers it to another corps. OpenHOI3 had left out the first two only.
- With the claim left out, the 26th Corps keeps it, has no room for the 214. Infanterie-Division, which goes to the 22nd Corps as in all three runs (section 97), and the 22nd's pick answers 2044, the original's. Against the July 1941 series' three runs ours' ways alone 57 to 54, the 14th and 26th Corps' orders of the 25th hour gone; the war's start, entering and 4 January unchanged.

## 99. A placed unit starts at no organisation (confirmed, read on the listing and the running game)

Read on 2026-11-15, for the July 1941 series' 214. Infanterie-Division: placed at Danzig at 10:00 on 16 July (section 97), all three runs send it to 1747 at noon by the reserve placing; OpenHOI3 sent it to 1306 by the line fill.

- **The line fill agrees in everything but the division.** Logged at `CAIUnit::CountUnitsAtPositions` (entry 0x4D9E30, thiscall: agent in ECX, the units vector, the records, anyLandUnit, withAllies on the stack; returns 0x4D9F91 and 0x4DA16B, the record list's nodes `{record, ?, next}`, a record's province pointer at +0, want +0xC, have +0x10, standing +0x14, cap +0x18), called at 0x4C93D5 **after the share and before the carry is handed out**: Oberkommando des Heeres' 17 positions have OpenHOI3's have and standing, and their shares are OpenHOI3's before the carry. Logged at `CAIUnit_FillLinePositions`' entry (0x4C8EE0, stdcall, the line count at [ESP+16] and the budget pointer at [ESP+20]): at 15:00 a line count of 89 and a budget of 59, OpenHOI3's; but 97 committed (+0x12C) and **21 held back** (+0x15C), where OpenHOI3 held back 20. The 214. is the one: held back by the original, committed by OpenHOI3 and sent to the short position.
- **Why it is held back**: its organisation. The saves have every brigade of it at 50 while it waits, **0 at 10:00**, the hour it is placed, then 0.186, 0.372 and 1.148 by 15:00; the commitment test holds back a division whose organisation share is under 0.3. `CUnitDeployment::DeployAt` (slot 9) sets each brigade's organisation (`CSubUnit +0x60`) at 0x17DCA1-0x17DCD7: to `CSubUnit::GetMaxOrganisation(brigade, 0, 1)`, never below 0, where the first byte of `GetCustomGameSettings()` is set, **else to 0**. That byte is 0 in this game (the singleton at 0x1685C1C read on the running game). Every placing goes through DeployAt, a join included (`CUnitDeployment::JoinUnit` calls slot 9 first).
- Built in OpenHOI3: a placed unit's brigades go to nought. The 214. is then held back at noon and sent to 1747 by the reserve placing, the original's way. Against the July 1941 series' three runs 216 to 218 the same, 54 to 53 alone, 4 to 2 missed; the war's start, entering and 4 January unchanged.

## 100. An invasion planned for an hour takes a division out of its theatre's lists, and an area's enemy strength is brigades weighed against friends (confirmed, read on the listing and the running game)

Read on 2026-11-15, for the July 1941 series' 173. Strelkovaya Diviziya: at 06:00 on 17 July Smolensk HQ's split hands back 31 garrisons including the 173. and drops nothing in every run of the original; OpenHOI3 dropped the 173. and sent it to 1577.

- **The 195. Strelkovaya Diviziya is the difference.** Logged at `CAIUnit_SplitGarrisonAndLine`'s entry (0x4C7AB0) for every agent: at 06:00 the 195. is in no agent's lists at all, `+0x11C` included (198 land units, 200 three hours later), and back in Smolensk's held-back list at 09:00. The save tree has it under the 17th Mechanised Corps, the 5th Army and the 1st Army Group of Smolensk HQ throughout. Logged at `CAIUnit_ManageSubordinates`' entry (0x4B1D10) and walking each unit's `+0x198` and `+0x1E0`: at 05:00 the 195.'s own `+0x198` points at an object that is not Smolensk's agent, and the walk (0x8B2211) passes over a unit whose nearest agent up the tree is another. By 06:00 the pointer is nought again.
- **That object is a `CAIInvasion`.** Logged at its constructor (0x49F920) and `AddUnit` (0x4A1680): at 04:00, the Soviet Union's hour, the planner makes one with objective 291, Trondheim, and adds the 195. (bound overland for 1991), the Pacific Fleet and the Red Banner Baltic Fleet. No `RemoveUnit` follows; the invasion is over within the hour and the pointer cleared with it. While it holds the division, Smolensk counts 147 committed and held back where OpenHOI3 counted 148, and so has no garrison over its targets to drop.
- **Why OpenHOI3 planned none: the spare.** The planner's candidates (`CEU3AI::PlanAmphibiousInvasion`, 0x8926D6-0x892756) keep the count and need for one area only - the previous unit's - and make them again with the current unit's agent whenever the area changes, counting off the candidates already taken from it each time. OpenHOI3 kept each area's figures from the first division met there, the Far Eastern Theatre's (need 73, have 27), so the capital's area had nothing spare for anyone; with the original's rule, 50 candidates, the original's own count logged at 0x492C22.
- **Then the enemy count.** `CountEnemyUnitsInArea` (0x8A8EF0) read whole: not a count of units but the enemies' brigades that can fight, in thirds, less a quarter of the brigades our friends bring against the area's holder there and in its enemy-held neighbours; doubled with no cut in an area of under 4 provinces and one port, at least 5 in a capital's area held by five or more, at most 10 unless asked otherwise. Logged at 0x492C22: Bornholm 2, Tromso's area 1, Hammerfest's 1, where OpenHOI3 counted units, headquarters among them - 1, 5 and 3 - and so skipped Tromso's area as too strongly held for the lift.
- **Then the ranking's score.** `CEU3AI_RankInvasionAreas` works in single precision, adds 30 for a province yielding crude oil, metal, energy or rare materials, and shares the sum by the whole twenties of the provinces walked (the counter stops at 61) only where those are more than one. OpenHOI3 left out the 30 and scaled an area of more than 20 provinces by 20 over its count, in integers, which put Hammerfest's area before Tromso's. Read at the function's return: Bornholm 70, Tromso's 31, Hammerfest's 10 - the order OpenHOI3 now gives (76, 35, 13; the draws are the generator's).
- Built in OpenHOI3: the spare's rule, the count (`CAreaEnemies`, also the enemy-area exit of an area's need and the friendly branch's neighbours, where OpenHOI3 had counted divisions and units), and the score. The Soviet Union then lands the 195. at Trondheim at 04:00 with one transport and one escort, as the original does, and Smolensk drops nothing at 06:00. Against the July 1941 series' three runs 218 to 219 the same, 2 to 1 missed, 53 alone; the war's start, entering and 4 January unchanged.

## 101. A halted division still answers its order's province, and the 78. and 117. Strelkovaya follow a point where the original's own runs part (confirmed, read on the listing and the running game)

Read on 2026-11-15, for the July 1941 series' 78. and 117. Strelkovaya Diviziya, which OpenHOI3 pulled to 1750 and 1577 at 10:00 on 17 July where no run of the original moves them, and for the 99. Strelkovaya Diviziya, which every run pulls from 144 to 619 at 06:00 and OpenHOI3 left.

- **The 78. and 117. are downstream of 06:00.** The three runs already disagree at 06:00 (hour 23): two send the 117. to 2390 and the 78. south, one sends neither; OpenHOI3 pulled the 117. to 2768. Logged on the running game at `CAIUnit::CountUnitsAtPositions` (section 99's probe, for Smolensk HQ) and `CEU3AI::MoveUnit` with its return address: Smolensk's fourteen line moves at 06:00 are OpenHOI3's, its 05:00 rebuild holds back the 108. Strelkovaya by the reserve's detach as OpenHOI3 does, and the pull's fullness test (0x4CA58C) and its pass (0x4CA758), logged for every candidate, take what OpenHOI3's test takes given the same counts. The counts are where the runs part: 2390 has two heading for it in the run probed and in the run saved as `wc`, OpenHOI3 three - the 176. Strelkovaya, which `wb` and `wc` have bound for 1395 at 05:00, `wd` for 2636, and OpenHOI3 for 2390 (where `wc` sends it an hour later). No rule of OpenHOI3's was found wrong there.
- **The 99. is a rule.** At 06:00 Moskva HQ's line, finding no position for it, sends the 99. (bound for 1589 on a strategic redeployment) to its second ring; the draw seeded by its number falls on 144, where it stands, so `CEU3AI::MoveUnit` stands it down: `CanMoveTo` yes (0x49A900), the halt test (0x49A920) and `CUnit::AIStandDown` (0x49A93E) reached with `+0x2CC` 1589, which reads 0 at its next move. Yet the pull's test for 619 sees it bound for **1589** (`[EBP-0x2C]` at 0x4CA758) and takes it without the fullness test, there being no position at 1589.
- **Why: `CUnit::GetMovementDestinationProvince` falls back to the order.** Read whole (0x89AF00): a support attack answers null; `+0x2CC` above 0 answers that province; with `+0x2CC` at 0, an order whose slot 24 says it is under way answers the order's own province (`COrder +0xC`). The stand-down zeroes `+0x2CC` at once but posts its null order as a command, so the redeployment is still the unit's order for the rest of the pass. OpenHOI3 answered "nowhere", hence the province it stands in, and the 99. stood in a position that, less itself, was no fuller than 619 (1.0 against 1.0).
- `MoveUnit`'s halt with `+0x2CC` at 0 asks `CUnit_HasHaltableOrder` (0x49AEC0, read whole): the order's slot 24, but never a support attack (0x4E5) or carrier protection (0x56C).
- Built in OpenHOI3: with no destination, a unit whose order is anything but none or a plain move answers the order's province (`CAgentUnits.Destination`). The 99. goes to 619 at 06:00 as in all three runs. Against the July 1941 series' three runs - on main after the later-starts commit, which had moved them to 189 the same and 104 alone - 190 the same, 25 other end, 109 alone, the changes after hour 32 all the same Soviet units an hour or two apart; the war's start, entering and 4 January unchanged. The reader's support-attack answer is not built in OpenHOI3 yet.
- **Built since, as two readers** (2026-11-15): OpenHOI3's one reader had stood for both `CUnit::GetMovementDestinationProvince` and `CUnit_GetPendingDestinationProvince` (0x49B010, which has no support-attack test). Given the support attack's null alone, Poland's attack on 1749 at the war's start lost the 30 Dywizja Piechoty, standing at 1808 on a support attack, from its attackers - `CAIUnit_ManageLandUnits` gathers them with the pending reader - fell to odds of 0.04 and was called off, which neither run does. Split, the pending reader for the attack and the line's step 6 and the movement reader for the callers this record names (the pull, the counts, the headquarters' places, the detach, the anchor, the embark tally, the invasion's march): the July series' "ours alone" 109 to 102, the war's start, entering and 4 January unchanged.

## 102. The line's remainder gives a position two for an entry on a unit's list, not for its dig-in (confirmed, read on the listing and the running game)

Read on 2026-11-15, for the July 1941 series' Iraqi 1. Infantry Division, which OpenHOI3 pulled from 5507 to 5463 at 12:00 on 17 July where both runs let it go on to 5485.

- **The positions are the original's.** At 12:00 the British 4th Infantry Division takes 5485, Britain's theatre changes and tells Iraq's (section 83); Iraq's Baghdad HQ makes its area again with the positions 5463, 5485 and 5552, as OpenHOI3's does. Logged at `CAIUnit::CountUnitsAtPositions` (section 99's probe, for Baghdad HQ): 5463 have 1 standing 1, 5485 have 2 standing 0, 5552 have 1 standing 1, and **every want 0** - the share gave nothing out, the line's score total being nought. At 15:00 the same, 5485 then have 3 standing 1.
- **The remainder, read on the listing** (`CAIUnit_FillLinePositions`, 0x4C93DA-0x4C943E): where nothing was given out, each record not at -1000 gets want 1; the province's units (`CMapProvince +0x2B8`) are walked and their `CUnit +0xC0` summed (0x4C9425); above 0, want 2. FINDINGS-moving.md A.4 step 4 has this, the field unnamed; OpenHOI3 had taken it for the dig-in, which is `CUnit +0x1C8`, and gave 5463 and 5552 two each, so 5463 was short and the 1. Iraqi, bound for 5485 (want 1, have 2), was pulled.
- **`CUnit +0xC0` is a list's count.** `CUnit::~CUnit` walks the nodes from `+0xB8` by `+8`, frees each and zeroes `+0xB8`, `+0xBC` and `+0xC0` together (0x1B58C4-0x1B58EE) - the CList shape, head, tail and count. `CUnit::CUnit` zeroes the count (0x1B50EE); `CUnit::LoadKey`, `SaveContents` and `AfterLoad` never touch it; a scan of `.text` for stores to `[reg+0xC0]` finds no other CUnit method, so it is filled through a list helper. What it holds was not found.
- **It is empty.** On the running game at 14:00 on 17 July 1941 every one of the 2,588 units on the map had `+0xC0` at 0 - the 2. Iraqi at dig-in 4000 and the 12th 'Eastern' at 2000 among them - and a write breakpoint on `+0xC0` of three units, two of them fighting, saw nothing in 24 hours. So in this game every position the remainder gives wants 1, none of Iraq's is short, and the pull's fullness test (0x4CA58C) was reached for neither Iraqi division.
- Built in OpenHOI3: the remainder gives every position 1. The 1. Iraqi marches on to 5485, as in both runs; against the July series' runs "ours alone" 125 to 124 on main after the usage commit, nothing else moved, the war's start, entering and 4 January unchanged.

## 103. The original's draws, recorded for a replay: who draws on the AI's generator and on `math.random`, and for whom (confirmed, read on the running game)

Done on 2026-11-15, because the July 1941 series kept moving by half whenever an unrelated OpenHOI3 commit shifted its Lua's shared `math.random`: Germany's foreign minister rolls `math.random(6)` before calling its allies in (Their Finest Hour's `ForeignMinister_Tick`), and its `GER.lua` calls Italy into the war against Mongolia once Paris is the Axis's - a roll the original's own runs cannot agree on, `math.random` being a thread's (FINDINGS-ministers.md A.5). So the original's draws were recorded, for OpenHOI3's savegame tool to play back (its `docs/replay.md`, section 9).

- **The recorder** is `probes/hoidraws.lua`, four hardware breakpoints and no more: the hour's pass (0x282630), where both generators are dumped - the game's (`g_random_seed`, as `hoiDumpGenerator` writes it) and the AI's (`CGameState +0x124`, its index and 624 words) - and `hoiRun`'s stop is kept, so `hoiseries.lua`'s hourly saves go on unchanged; `ProcessAI`'s entry (0x4894E0), with the country's tag from `CEU3AI +0x24`; `MT19937Next`'s entry (0x6A2B90) where EAX is the AI's state, with the index it draws at and its caller; and `lua5.1.dll+0x198B2`, the instruction after `math_random`'s call to MSVCR80's `rand()`, with EAX its value.
- **A draw belongs to the country whose `ProcessAI` runs on its thread.** Each worker's stack is its own, so a draw is filed under the latest `ProcessAI` entry of the hour whose stack pointer is above it and within a megabyte; the main thread, which joins the `parallel_for`, runs passes too. In 26 hours of the first trial every hour had its 102 entries, on about a dozen stacks.
- **The AI's generator, drawn on in a game hour** - callers resolved through the record: `CCurrentGameState_GetAIRand` (330 a day), `CAIForeignMinister::ExecuteDiploDecisions`' scope seed (72), `CAIForeignMinister::AnswerPendingOffers` (1), `CEU3AI_RankInvasionAreas` (55), and `CCountry::RunHourlyAITrade`'s two rolls (75 and 72). The last two callers were not in the record's list of the generator's users. All but the trade's come inside a country's `ProcessAI`; the trade's inside the hour's pass, whose country is `RunHourlyAITrade`'s stack argument (`[EBP+8]` at the draw's entry, `MT19937Next` not having touched EBP). **The index moved by exactly the draws logged** in 23 of 25 hours, the other two - each beside a pause - by one more; a value is worked out from the hour's dump and the index it drew at, so a missed draw moves no other.
- **The trade's rolls are few**: 4 to 8 draws an hour, so 2 to 4 countries rolling (a country draws once where its `% 6` hits, else twice), where `RunHourlyAITrade` runs for every country every hour; something before the roll returns for most. Not read. OpenHOI3 rolls for every country every hour, about 180 draws - an item for its queue.
- **`math.random`**: 689 draws in a day, the tech and production ministers' and the foreign minister's rolls.
- **Played back**, OpenHOI3's series against a recorded run (49 hourly saves, 07:00 16 July to 07:00 18 July 1941, the trading filed by country): 267 ways the same, 59 ours alone, 21 none, 6 at another end; without the draws, 186, 128, 27 and 81. A first recording, its trading unfiled, gave 252, 62, 27 and 14 against 167, 140, 38 and 88. Italy's join is gone with the roll, and what is left is the Soviet Union's and Germany's.
- `hoiseries.lua`'s save timed out twice, at 0:00 on 17 and on 18 July - the game's own autosave at midnight, it seems - and the series was resumed from the hour it stopped at; nothing was lost.
- **The AI's generator is raced.** At 01:00 on 17 July Japan's, the Soviet Union's and France's trading all entered `MT19937Next` at index 263 on three threads; Japan and the Soviet Union went on to their second draw and France did not, so one index gave different values - the generator is drawn on unlocked, and a value cannot be worked out from the index a draw entered at. `hoidraws.lua` therefore logs at the function's last store, `mov [edi+0x9C0], edx` (0x6A2BDC), the value returned in EAX, the state in EDI and the new index in EDX; OpenHOI3's playback takes the logged value where a recording has one.

## 104. Each country trades once a day, at the hour its place in the list gives it (confirmed, read on the listing and the running game)

Read on 2026-11-16, because the recording of section 103 had 4 to 8 trade-roll draws an hour where OpenHOI3 made about 180, and the record said `CCountry::RunHourlyAITrade` ran "once per country per hour".

- **The fan-out is a 24th of the countries.** `RunHourlyPass` builds the trade functor's `blocked_range` at 0x28297B-0x2829D9: `n = count / 24` (`imul` by 0x2AAAAAAB, `sar 2`, the sign added back - C's signed division), `begin = n x g_CurrentHourOfDay` (0x1685594, `(tick - 43800000) % 24`), `end = begin + n`, and at hour 23 `end = count`, the remainder going to the last hour. `count` is the countries' list the per-country functor also covers - the null country `---` first, then `common/countries.txt` in order, 102 in Their Finest Hour - so four countries an hour and ten at 23:00.
- **The body passes over two kinds** (`ProcessAITradeFunctor::operator()`, 0x27B160, read whole): a country whose tag is `REB` (+0xCA4), and one owning nothing (+0xCF8 not above 0); every other gets `CCountry::RunHourlyAITrade`, whose one-in-six and one-in-ten rolls follow.
- **Seen**: in the 48 hours recorded every trade-roll draw is of one hour of the day for its country, in the list's order - `ENG` and `GER` at 0:00 (`---` and `REB` before them passed over), `SOV`, `USA`, `JAP`, `FRA` at 1:00, `ITA` and `DEN` at 2:00 (`ICL` and `EST` own nothing in 1941), and on.
- **The record had it hourly** from a reading that stopped at the call; `RunHourlyAITrade`, `ProcessAITradeFunctor::operator()` and `SpawnProcessAITradeParallelFor` are revised. The player's automate-trade answers sit inside `RunHourlyAITrade`, so a player's trades offered are answered once a day too, at his country's hour.
- Built in OpenHOI3 (`CTradeAi`): each country trades at its hour of the day, the rebels and a country owning nothing passed over. Against the recording ours's draws beyond the original's fell from about 190 an hour to a handful, none of them the trade's; the units' orders, which no trade moves, are unchanged.

## 105. Where OpenHOI3 drew beyond the original: the patrol's centre and the invasion ranking's reach (confirmed, read on the running game)

Done on 2026-11-16 with section 103's playback, which names the method behind each draw OpenHOI3 makes and the original's run did not. Against the third July 1941 recording (each AI draw's value logged) the extra draws came from two places.

- **The patrol's centre** (`CNavalBody.Patrol`): one or two draws a day for nearly every country at sea. FINDINGS-moving.md D.2 already had the original drawing it on its worker thread's C runtime `rand()`, never the AI's generator; OpenHOI3 had drawn on the AI's, which moved every later AI draw of that country. Now drawn on a C runtime `rand()` made afresh for each patrol phase, seeded 1; its lists swap-removed as D.2 has it.
- **Italy's invasion ranking** (`CInvasionPlanner.Score`): 19 draws beyond the original's at each of Italy's daily passes. Logged on the running game at `CEU3AI_RankInvasionAreas` just after its draw (0x496A10), where the area being scored is `[esp+0x24]` (its first province `[[area+0x24]]+0xD0`, its count `+0x2C`): at 08:00 on 16 July 1941 Italy scores **five** areas - 5139, 5191 and 5359 of Britain, 5379 and 14154 of Greece - and Canada eleven beside them. OpenHOI3 scored 24 for Italy, the five among them, the rest Britain's home areas, Canada's, British East Africa's and a few French and Dutch.
- **Why: a friend's port counts only where an own port reaches it.** FINDINGS-moving.md E step 5 has the rule - a port in a fellow fighter's area counts only where one of our own ports reaches it within range, or it is in Britain's capital area - and OpenHOI3 had taken any fellow fighter's port. The capital's area was not the difference: Italy's touches Germany's, Switzerland's and Vichy France's, none at war with it, so its range is 5000 in both. With the rule built, OpenHOI3 scores the same five.
- **Judged with the draws, not without.** The patrol's change moved the war's start series without its draws to 108 the same and 52 ours alone, from 109 and 25 - every later AI draw of Germany's now landing elsewhere. So the war's start was recorded too (`wz`, 49 hourly saves from Ireland1939_09_06_18): played back with its draws, OpenHOI3 before and after both give 128 the same, 10 ours alone, 6 none, 1 at another end, where without the draws 110, 54 and 24.
- Left beyond the original: the ranking's staging step, a draw a day more for Italy, Britain, South Africa and Canada; a few answers to offers; some of Japan's Lua.
- **The staging step's draw was the recorder's blind spot, not OpenHOI3's.** The step draws inline (0x496F5A-0x496FBA), not through `MT19937Next`, so `hoidraws.lua` never saw it: in the third July recording the generator's index skips one at exactly Italy's two 08:00 rankings, right after its ranking draws, and in the war's start at 3:00, 5:00 and 8:00 - Britain's, South Africa's and Canada's ranking hours, the index beside each gap another thread's in the race. A scan of `.text` for the index's displacement (`CGameState +0xAE4`, MT19937's index +0x9C0 from the generator) finds no other reader but the constructor and `CGameState::LoadKey`. The recorder now logs that draw too, with a software breakpoint (int3) at 0x496FBC, after its last tempering step, the value in EAX - the four hardware breakpoints being taken. A fourth July recording (`wr4`) has no gap in any hour, and played back OpenHOI3's staging draws are no longer beyond the original's: they were right.

## 106. What a load draws before its first hour: the ministers made in the list's order, and two whole passes (confirmed, read on the listing and the running game)

Done on 2026-11-16, because section 103's playback left the first day of the Lua's draws unlike the original's run - Tanganyika's foreign minister working a day early in July 1941, and Nepal's, Switzerland's, New Zealand's, Canada's and Italy's at the war's start - where the recording begins only with the first hour.

- **The AI's generator is seeded once, at start-up, by the clock.** `CGameState::CGameState` (0x27D705-0x27D73D) calls `g_PlatformClock` slot 5 (`CHighPerfWinClock::GetSeconds`, the seconds since launch), truncates it toward nought (`fistp` under a control word with rounding 0xC00) and seeds the generator at `+0x124` with it (`MT19937Seed`, 0x27D733), the index at `+0xAE4` zeroed. Its one other seeding is `CGameState::LoadKey`'s `ai_seed`, which no save checked holds (FINDINGS-savegame.md). So after a load the AI's draws hang on how many whole seconds the process had run when its game state was made.
- **Found by its words.** The first hour's dump (`ai_<tick>.txt`) holds the generator after one twist, so the seed is the small number whose seeded and once-twisted words are those: **5** for all four recordings of 2026-11-15/16 - the game state made five seconds after launch each time.
- **The load makes every country's ministers, one draw each.** Recorded from the main menu through a load of `Ireland1941_07_16_07`: 505 draws on the AI's generator before the first `ProcessAI`, by caller in turns of five - `CAIForeignMinister::Enable` twice (the foreign and the production minister, whose slot 52 is the same body), `CAIEspionageMinister::Enable`, `CAITechMinister::Enable`, `CAIPoliticsMinister::Enable` - for 101 countries: the placeholder `---` first, then the list, the played Ireland, delegating nothing, without any. That is `CEU3AI::CreateMinisters`' order (+0x60 to +0x70). Every value is seed 5's in that order: 510 of 510 to entering's last.
- **Entering's two passes are whole passes, the ministers in them** (section 12 counted them; the record's `ProcessAI` step 6 ticks every minister). The first runs on the main thread, all 102 countries in the list's order; the second on the worker threads. Each minister counts down in both, a foreign minister spending its skip where it first reaches nought - so one drawn one or two hours at the load first works in the first or second hour played - and one whose hour of the day is the save's works in entering: at 07:00 on 16 July 1941, in the second pass, Holland's foreign minister (18th in the list, (18 + 13) % 24 = 7) drew `ExecuteDiploDecisions`' scope seed and six of the Lua's `math.random` - 41, 18467, 6334, 26500, 19169, 15724, a fresh thread's `rand()` - and Greece's politics minister (38th, (38 + 17) % 24 = 7) four `CCurrentGameState_GetAIRand`: the generator's draws 505 to 509.
- **Built in OpenHOI3**: a load makes every country's ministers in that order, the placeholder's five draws first (`CAutomation.MakeMinistersOfLoad`), and both entering passes are the hour's whole AI pass (`CTick.RunLoadAiPass`); the savegame tool's playback seeds ours's AI generator with the seed found and makes the load's ministers again. Played back, every first-day difference of a foreign minister's is gone, the July series' Lua differences down to Bulgaria's, Yugoslavia's and Japan's; the units' orders, which no minister moves at once, are unchanged - 233, 74, 43, 24 in July and 128, 10, 6, 1 at the war's start.
- **Not shown**: a new game's ministers - made by the same `CreateMinisters`, but their draws were not recorded.

## 107. A lent unit's officers are its lender's to count, within its faction; the host never counts them (confirmed, read on the listing and the running game)

Done on 2026-11-16, because Japan's tech minister on the first day after loading July 1941 picked six technologies in OpenHOI3 and one in the original. The script's `BalanceLeadershipSliders` gives no leadership to officers above a ratio of 1.39, and OpenHOI3's Japan stood at 1.400 where the original's, read on the game standing at the save's hour, is **1.188**: 67,003 officers over 56,360 required (`CCountry +0xD0`). Japan's own brigades in the save call for 38,270 by their types' `officers`, which was OpenHOI3's figure; the 18,090 more are the 52 units Japan had lent to Manchukuo and Mengkukuo.

- **The listing** (`CCountry::RecountUnitTotals`, 0x1004F0-0x1006EF): the first pass walks the country's own list (`+0xBAC`) and passes over any unit whose `+0x290` (the expeditionary owner, the lender) is set (0x100540); the second, where the country has a faction (`+0xD8`, its slot 7 true), walks the faction's members (`+0x28`, the tag at a node's `+4`), skips the country itself (`cmp ecx, [edi+0xCA8]`, 0x100614), and in each member's list (`+0xBAC`) counts every unit whose `+0x290` is set **and equal to this country's tag** (0x100656-0x10066A) - the units it lent them. A lent unit stands in its host's list, as the save writes it in the receiver's tree. So the host never counts it, the lender counts it where the host is of its faction, and nobody where it is not.
- **Measured on every country**: the officers each country's brigades call for, worked out from the save by this rule, are the running game's `+0xD0` for all 102 countries - Japan 56,360 (38,270 own, 15,640 lent to Manchukuo, 2,450 to Mengkukuo), Germany 60,300 (58,270 own, 2,030 lent to Slovakia), Britain 21,400 (310 lent to France), Manchukuo 2,460, Mengkukuo 500, Slovakia 1,100 and France 2,580 their own alone, the United States 15,300 without the Philippine Force (300, the Philippines in no faction with it) and the Philippines 1,790 without it. The host's counting, as the record had it, misses 7.
- **The record had the second pass the other way round** ("the units of its faction's members that are lent to it"), and section 79 built on it; its finding that a unit lent outside the lender's faction is counted by neither stands. `CCountry::RecountUnitTotals` and `CCountry +0xD0` are revised.
- **Built in OpenHOI3** (`COfficers`): the count takes the units in a country's own list not on loan to it and those it lent to a member of its faction. One hour on from each of the Ireland game's hourly saves the brigades' organisation agrees 5,533 of 5,607 (6 September 1939; 4,877 before), 5,986 of 6,024 (23 May 1940; 4,142) and 2,757 of 2,932 (16 July 1941; 2,027); Japan's extra research picks are gone from the July playback.

## 108. The scripts' first day after a load: where the original's ministers draw, and three things OpenHOI3 answered otherwise (confirmed, read on the running game)

Done on 2026-11-16, after sections 106 and 107, for the three first-day differences left in the July 1941 playback: Bulgaria's production minister drawing 17 times at 18:00 where OpenHOI3 drew once, Yugoslavia's 22 at 20:00 where OpenHOI3 drew none, and Japan's foreign minister making six rolls at 19:00 where OpenHOI3 made three. Each was the second day the same.

- **Where a script draws, seen**: `probes/hoiluawhere.lua`, loaded after `hoidraws.lua`, swaps its `math.random` hook (lua5.1.dll+0x198B2, inside `math_random`, the `lua_State` at `[EBP+8]`) for one that writes the Lua call stack, read off the state as Lua 5.1.4 lays it out for 32 bits: `L->ci` +0x14, `L->base_ci` +0x28, a `CallInfo` of 24 bytes with its `func` at +4 and `savedpc` at +0xC, a closure's `isC` at +6 and its `Proto` at +0x10, the `Proto`'s `code` +0xC, `lineinfo` +0x14 and `source` +0x20. Run from the save's hour to 21:00 on the game standing after a load of `Ireland1941_07_16_07`: Bulgaria's 17 are `BuildOtherUnits` (`ai_production_minister.lua` 1354 and 1619) called at line 1107, the branch for a country that may build no units; Yugoslavia's 22 are two calls of it, at lines 1091 and 1098, the branch for one that may; Japan's six are `ForeignMinister_Tick`'s rolls at lines 81 to 116.
- **The spare manpower is made as a saved game is entered.** Read off the running game after entering: Bulgaria's `CCountry +0x158` is -7.968, Yugoslavia's 2.768 (Germany 1,009.971, Japan 899.791). `CInGameIdler::Enter` calls `CCountry::UpdateManpowerAfterMobilising` for a loaded game (FINDINGS-savegame.md A.5); OpenHOI3 left the figure at nought until the first day's end, so both its countries took the branch for building no units. Made on entering, OpenHOI3's Yugoslavia has 2.768.
- **Undergrounds and the rules beside them compare whole IC.** `Underground_CanPlaceIn` (0x10829C), `CCountry_CanTrainUnderground` (0x109411, 0x109518) and `CCountry::GetRandomUnderGroundTarget` (0x1099D6) each `cmp dword [+0x60C], 0x64`; read on the running game, `+0x60C` is Germany's 197, Japan's 119, Italy's 69, Bulgaria's 26 and Yugoslavia's 5 - the provinces' IC summed, whole and unscaled, as the record has it (Germany's `+0x604` is 334). OpenHOI3 had taken the figure as thousandths, so its Bulgaria counted as large, found an ally's province held by an enemy, and built an underground on the first of `BuildOtherUnits`' eleven picks - which breaks the loop - where the original's found none and went on picking.
- **The null tag's country is the placeholder.** `CCountryTag::GetCountry` is `countries[id]` unchecked, and the list begins with `---`, so the null tag's country is a country. Their Finest Hour's `JAP.lua` (line 688) asks `CCurrentGameState.GetFaction("cominterm")` - misspelt; the faction is `comintern` - for its leader, which is the null tag (`CFaction::GetFactionLeader` with no members), then for that tag's country and its relation towards the Axis leader, which has no war. OpenHOI3 answered nil for the country, so Japan's war proposal failed there each time its one-in-four roll came up, and the tick ended before its last three rolls.
- **Built in OpenHOI3**: the spare manpower made on entering, the underground test on the whole base IC, and the placeholder country handed to a script. Played back against the July recording every first-day difference of the Lua is gone - Bulgaria's 17, Yugoslavia's 22 and Japan's six rolls the original's - and at the war's start Japan's too; the units' orders are unchanged.

## 109. Entering's first looks, and the game's generator before and inside the hour's battles (confirmed, read on the listing and the running game)

Done on 2026-11-16, for the unit orders the July 1941 playback still parted on. Most traced back to German and Soviet attacks on entering, which section 46 has as hanging on uninitialised memory, and from there to battles whose dice were not the original's.

- **Entering recorded, and the units' caches with it.** `hoi.lua`'s `hoiLoadSave` calls `hoiBeforePlay` between the load and Play; there `probes/hoimodelcache.lua` writes every unit's two AI combat-model caches (`CUnit +0x2D4`/`+0x2D8` defence and its dirty byte, `+0x2DC`/`+0x2E0` attack) and `hoidraws.lua` is armed, so entering's two passes are recorded. One load of `Ireland1941_07_16_07`: 2,577 units, 1,872 with both dirty bytes nought, nearly all holding 0.0, a few leftover bits, and a few **NaN** in the defence half.
- **A defender's NaN half makes the odds 50.** In `CAIUnit::EstimateAttackOdds` their damage is `comiss xmm1, xmm0; jbe` against nought (0x4D9D7B-0x4D9D7E) - the record's `their damage <= 0 -> 50.0f` arm - and an unordered compare sets the carry and zero flags, so a NaN damage takes it. In one run the German 28. Infanterie-Division in 2701 had dirty byte nought and defence half NaN, and the Soviet divisions in 2702 attacked 2701 on entering at those odds; handed the same halves, OpenHOI3 attacks too, and the two Slovak re-routings that followed are the original's.
- **The game's generator before the hour's battles, by caller.** `hoidraws.lua` with `hoiDrawsGameCallers` set moves `ProcessAI`'s breakpoint to an int3 and watches `g_random_index` (0x1311940) for writes, which every draw makes, inlined or not, logging the caller (`[ESP+8]` at MT19937Next's store, 0x6A2BE2 - Random at 0x6A2F80 tail-jumps into it) and each battle's start (`CCombat::Tick`, 0x16EBE0, int3). Over twelve hours of July 1941 every draw before the first battle is one of five callers: `CUnit::StartAttackDelay` (about 205 to 218 an hour), `ShouldStartNavalCombat` (106 to 154), `GrantCombatExperience` (about 30), the weather's `CWeatherManager::CreateFront` with `CWeatherFront::CWeatherFront` and, at a front's birth, `RandomThousandths`, and `ResolveConvoyRaid`. `probes/hoibattlegen.lua` logs the draw count and dumps the whole generator at each battle, for a run without the AI's draws.
- **What it showed**: set beside OpenHOI3 hour by hour on the same run, the attack delays, experience and weather were the original's to the draw, and only the sighting rolls were more - by 7 to 29 an hour. `ShouldStartNavalCombat` rolls `rand() % D` with D 1,000 where the looker `IsAir()` and 10,000 otherwise, and gives an air unit its surface detection whatever the target (the record's reading); OpenHOI3 rolled out of 10,000 for a bomber too. Mended, eleven of twelve hours' draws before the first battle are the original's and every battle's dice are, for eight hours.
- **Inside a battle**: a land battle's draws on the game's generator are its two dice (`CCombat::Tick`), one seed for each side's stream (`CLandCombatant::Attack`) and two for each shot (`CUnit::RollToHit`, at 0x1CD2A3 and 0x1CD339); the target and the chance at one more shot come from the side's own stream, and that chance is **two steps of it multiplied** - `(r1 x r2) % 100` against the shot's fraction in whole percent (0x16AF3B-0x16AF8F), as OpenHOI3 has it. At the ninth hour the battle in 2275 fires 47 shots in the original and 45 in OpenHOI3, with every unit's figures the same as the hour begins; not followed further.
- **Built in OpenHOI3**: the sighting roll out of 1,000 for an air unit; the playback's entering draws and first-look caches (`CGameState.FirstLookModel`, a defender's NaN carried as such); `battles=` writing the game generator's place at each battle each hour.

## 110. The line's pull counts its picks on a count of its own, and can pick one division twice (confirmed, read on the listing and the running game)

Done on 2026-11-16. Played back draw for draw against a twelve-hour recording of July 1941, OpenHOI3 gave every land order the original gave until 10:00 on the first day, when Smolensk HQ's pull for 2390 sent the 176. Strelkovaya Diviziya as its fourth division and the original did not.

- **The recording now says who gave each move.** `probes/hoiaimoves.lua` logs every `CEU3AI::MoveUnit` with the unit, the province, its flags, the caller's rva and the unit's `+0x2CC`. It is an int3, the four debug registers being `hoidraws.lua`'s, so a move made on another thread while one is being handled can go unlogged: entering logged 156 of the 171 land orders the save shows. A second recording of the same save (`wr10`, 2026-11-16) was made with it.
- **What it showed**: at 10:00 the pull (caller 0x4CA94A) moved the 124., the 111. and the 31. to 2390 and then **the 124. again**, its `+0x2CC` by then 2390. The 176. was given nothing.
- **Why, on the listing (0x4CA2C7-0x4CA975)**: the pull keeps its own count in `[ebp-0x24]`, set from the position's have (`+0x10`) at 0x4CA2F2. That count is the "has anybody" of the k term (`cmp [ebp-0x24],0` at 0x4CA554), goes up by one after each `MoveUnit` (0x4CA964), and the pick repeats while it is below the want (`jl` at 0x4CA96F). The record's `+0x10` is written beside it (0x4CA952) but does not steer the loop. No candidate test refuses a division whose destination is the position itself (0x4CA387-0x4CA4F3). The booking (0x4CA8F1-0x4CA91D) finds the candidate's own position record by walking the list and takes one off it, with no test against the position being filled. So a division already pulled here has itself as its other position. It passes the fullness test (the 124.: (3 - 1) / 4 against a fill of 1 / 4), stays the nearest, and its second pick takes one off the position and puts one back. The pick is spent.
- **The reserve step gets the count too**: `CAIUnit_SendReservesToPosition(agent, province, have, want)` is called with `[ebp-0x24]` as have (0x4CA977-0x4CA987).
- **OpenHOI3** passed over a division bound for the position and steered by the record's live have, so its fourth pick fell to the 176. With the original's count: against this recording, 268 of 268 land orders over twelve hours. Against the first one (`wr9`), where that slot went otherwise and the original sent the 176. to 1395, 269 of 269 over thirteen. The one order of OpenHOI3's alone in both is Tannu Tuva's 1ya Tunska Armiya at the second hour.
- **Read on the way, all on a separate run of the same save**: Smolensk HQ's `+0x13C` holds 133 at a continuing hour, 110 of them on `+0x12C` and 23 on `+0x15C`. That is section 16's "a division held back by the test goes on `+0x13C` too", seen live. `CAIUnit_SplitGarrisonAndLine` got n = 133, 37 hold provinces and 22 front provinces, and gave a garrison of 31 and a line of 102 on three passes running. At `CAIUnit_FillLinePositions`' entry the line was 102 and `+0x34C` was 1286.83, the plain sum of the 25 positions' scores (as section 69). The 23 on `+0x15C` are the 23 OpenHOI3 holds back, in its order.
- **A retreat writes `+0x2CC`** (seen, writer not found): at one hour all four retreating units in the game (the Soviet 45., 51. and 105. at 1630, and the Italian 3rd Corps at 5552) had `+0x2CC` equal to their path's last province. `CAIUnit::CountUnitsAtPositions` counted the three at 1630 nowhere, bound for land no enemy holds, so 1630 stood at nought. What would show it wrong: a retreating unit with `+0x2CC` nought, or one whose `+0x2CC` is not its path's end.
- **Two traps, both met here.** A probe at `CountUnitsAtPositions` sees the wants before the carry is handed out (section 99), so its wants summed to 79 where the line was 102. That was taken for a smaller line, and a "fix" that left the test-held divisions out of `+0x13C` was built on it. It broke entering (145 of 169) and is gone. And a probe on a live game reads **that** run, not a recorded one: the live game had 2390 standing 3 at 10:00, where the recording's three divisions there were already falling back. Ask a recording's question of the recording, or of a probe armed while it is made.
- **`hoidraws.lua`'s callers mode no longer moves `ProcessAI` to an int3** (section 109 said it did). On an int3, which is lifted while each hit is handled, passes the worker threads enter together went unlogged, and their draws were filed under the pass before. Germany's `destiny` decision draw was among them, in two recordings of 2026-11-16 made that way, which played back as OpenHOI3 never taking the decision. `ProcessAI` stays on a debug register and the hour's pass becomes the int3, which only the main thread runs.

## 111. The countries' passes race, and an ally's same-hour orders are seen or not by timing (confirmed, read on the running game)

Done on 2026-11-16. With section 110's pull mended, the one land order OpenHOI3 still gave alone in both July 1941 recordings was Tannu Tuva's 1ya Tunska Armiya, sent to 2390 at 09:00 on the first day. The original left it on the way to 2275 that it carried in the save.

- **Why OpenHOI3 sent it**: Kyzyl HQ's line uses the Smolensk front's positions and counts the Soviet divisions there as allies (`CAIUnit::CountUnitsAtPositions`' allies half, section 21). In that hour the Soviet AI orders the 108., 112. and 129. Strelkovaya out of 2390, a battle they are losing (caller 0x4D8505, in the original as in OpenHOI3). OpenHOI3 runs the countries one after another, the Soviet Union before Tannu Tuva. So Tuva's count saw the three bound for land no enemy holds, counted 2390 empty, and pulled its army in.
- **Why the original did not**: its passes run side by side under `tbb::parallel_for` (`FINDINGS-ai.md`), and `CEU3AI::MoveUnit` writes a unit's `+0x2CC` the moment it sends it (section 33). In that hour Tuva's pass began 43rd and the Soviet Union's 98th, by the order of the `ProcessAI` entries in `hoidraws.lua`'s log. Tuva counted the three standing.
- **How the passes fall**: over 72 recorded hours (`wr9`, `wr10`, `wr11`), the main thread runs the same six every hour: `---`, REB, Germany, Britain, the Soviet Union and the United States, the first six of the country list, so the Soviet pass starts only after Germany's and Britain's. Tannu Tuva's, on a worker thread, began before the Soviet Union's in 53 hours and after it in 19. Which country's count sees which ally's orders of the hour is a race, and two runs of one save can differ by it.
- **Built in OpenHOI3**: a line counting an ally's units reads where that country's AI had them bound as the hour's passes began; its own units as they are. Both July 1941 recordings then agree on every land order, 268 of 268 and 269 of 269, with none of OpenHOI3's alone.
- **Not shown**: whether any other step reads another country's same-hour AI orders. This count's allies half is the one cross-country read of `+0x2CC` the record names.

## 112. The AI's patrols end on their date, a fleetless agent draws no patrol, and the patrol's `rand()` recorded (confirmed, read on the running game)

Done on 2026-11-16, for the fleet orders of the July 1941 playback, once its land orders agreed.

- **A patrol ends when the hour reaches its last date.** The United States' 18th Navy and Cruiser Fleet 7 lay idle away from their bases from the load on, under patrols dated 9 July 11:00 to 16 July 11:00. At 11:00 on the 16th the original sent both home from phase 2 of `CAIUnit_ManageNavalUnits` (`probes/hoiaimoves.lua`, caller 0x4D0C18), and its next save has each with a new week's patrol (16 July 11:00 to 23 July 11:00) and the way home. So the order was over before the AI's pass of that hour, as `CNavalOrder::IsActive` reads (`death_date > the hour`), and the patrol phase handed out a new one. OpenHOI3 had never ended a naval order by date. With it, wr10's fleet orders go from 25 of 29 to 27.
- **Where a patrol goes rests on a `rand()` no state gives back.** Britain's 27th Navy, given a patrol at 09:00, was sent to 10573 by the original and to 10582 by OpenHOI3, from the same list. The centre is the C runtime's `rand()` (0x797F3F; section 53 printed it 0x7A7F3F) of the thread running the pass, and Britain's pass always runs on the main thread (section 111). A scan of the image for calls to it finds 29; the one in the AI's code is the patrol's, at 0x4D33E6.
- **Recorded, and handed over.** `hoidraws.lua` with `hoiDrawsPatrol` set logs every patrol draw at 0x4D33EB (`P <esp> <rand> <list size>`), the hour's pass going to a software breakpoint to free the debug register. In a recording made so (`wr13`, twelve hours from the July 1941 save) the first are 41, 18467, 6334, 26500 on one worker thread - a fresh thread's stream - and 39 in all.
- **An agent with no fleet draws none.** With the draws handed over, OpenHOI3 made 13 more at entering than the original, for Britain, the Soviet Union and Germany and for Belgium, Bulgaria, Iraq, Oman and Yemen. Those minors drew none in the original, and they have no fleets: `CAIUnit_ManageNavalUnits` returns at once when the agent's fleet list (`+0xDC`) is empty, as the record has it, so a fleetless agent reaches no patrol phase. OpenHOI3 ran the phase anyway and spent a draw on a round with no fleet. With the gate, OpenHOI3 makes every one of the original's 39 draws and one more (Portugal's, at the seventh hour), and wr13's fleet orders agree, 29 of 29.

## 113. A way round a known enemy stack: the route's step cost doubled (confirmed, read on the running game)

Done on 2026-11-16. The one air order the recording `wr13` still parted on: at 16:00 on the first day the Soviet 7th Air wing, done with four hours of ground attack on 1306, is told to return to its base at 1694.

- **The original's way**: by the save of 16:00 it has flown to 1579 (previous 1578, movement progress 4.100) with 1633, 1634 and 1694 to go. It went by Soviet-held 1351 and then 1396, 1487, 1530, 1578.
- **OpenHOI3's way** went by 1440, German-held with German divisions in it. There the wing was caught in a bombing and stayed.
- **Why**: `CPathFind::StepCost` charges a step into ground a hostile country holds 1.1 times its distance, or **2.0 times where the unit's owner knows that province at intelligence 2 or more and units stand in it** (the record's reading, unchanged). 1440 has German divisions and the Soviet Union knows it well, so the original's search pays double and goes round. OpenHOI3 had left the doubling for a time when intelligence was built, and charged 1.1.
- **With the doubling**: the wing flies home by 1351 and stands at 1579 with 4.100 of progress and the same three provinces to go, as the original's. wr13's air orders agree, 12 of 12, and the land orders of all three July recordings are unchanged.

## 114. The submarines' raid: the half test by whole division, and a relocation that finds no port raids anyway (confirmed, read on the listing and the running game)

Done on 2026-11-16. At 10:00 on 17 July 1941, in two recordings of the July 1941 save (`wr11`, `wr14`), the Soviet Union's submarine flotillas based at 782 (the 9th, 10th, 12th, 15th, 16th and 17th Navy) were given phase 7's orders: convoy raids at 10512 and 10516, and rebases to 906 and 986. OpenHOI3 relocated all six to 820.

- **Logged on the running game** (int3s, the Soviet pass running on the main thread): at the province counted as seen (0x4D26CF), at the end of the route walk (0x4D28B3) and at the draw (0x4D2B5B). The 9th Navy: **seen 21, candidates 10, and the draw reached**, its candidates 10515 10514 11455 10522 10521 10520 10512 10516 10517 10519 - OpenHOI3's own list and count, province for province. A flotilla of shorter range: seen 27, candidates 2, relocation, and then the draw as well.
- **The half test is `candidates >= seen / 2` in whole numbers** (0x4D28C4-0x4D28DA: `cdq; sub eax, edx; sar eax, 1; cmp ecx, eax; jnl` to the draw). So 10 of 21 raids. No candidates at all skips straight to the relocation (`je`). OpenHOI3 had `candidates x 2 < seen`, under which 10 of 21 relocates.
- **A relocation that finds no port raids anyway.** An empty tonnage map jumps to the draw (0x4D28FE), and so does a best port that is the fleet's own base (0x4D2A63). Only a rebase elsewhere ends the fleet's turn (`jmp` past the draw at 0x4D2B54). So the 27-seen flotilla, finding nothing better, raided.
- **The relocation's berths** (0x4D2947-0x4D29C1): the units its naval base holds, plus a per-port tally kept in the frame (`stdext::hash_map<int,int>` at `[esp+0x1A0]`, subscripted with HashMapIntInt_Subscript), plus the fleet's own ships (`+0x40`) where the port is not its base. Less the port's level (`+0x300 -> +0x20` / 1000), over nought, times 20 off a score of tonnage x 10, times 1.5 at its own base. A rebase adds the fleet's ships to the chosen port's tally and takes them off its base's (0x4D2A6D-0x4D2AD2). That is the shape of the surface rebase's tally, which OpenHOI3 already kept; it now shares it.
- **With the three**: the 9th, 10th and 13th Navy's orders at that hour are the original's in wr14 (with the half test alone, the 12th's too). Across the 48-hour recordings OpenHOI3's fleet orders alone fall from 20 to 15 (wr14) and 26 to 20 (wr11). Which of two equal ports a flotilla takes, and so which fleet gets which draw, still differs: the tonnage map is walked in its addresses' order (FINDINGS-moving.md, D.2, point 5), which no playback can repeat.

## 115. A neutral has no raided waters: only raids on a convoy of its own side count (confirmed, seen in the recordings)

Done on 2026-11-16. In the 48-hour recording `wr14`, OpenHOI3 drew patrol centres for Portugal, Turkey and Romania that the original never drew (their patrol draws are logged, section 112), and gave their fleets patrols the original did not.

- **The patrol's gate at peace** is `+0x28C > 0`, the agent's raided-convoy provinces (FINDINGS-moving.md, D.1 step 4). The record reads them off **the finished-battle list**: a naval convoy battle whose defender is a real country, not the rebels and on our side, ended within the month, given to each agent with a port within sea distance 2000 and an open sea route.
- **OpenHOI3 had its own rule** from before it kept a finished-battle list: every sea province on the country's or a co-belligerent's own convoy routes where *any* convoy had been attacked in the month. So neutral Portugal, whose routes cross the waters where Britain's convoys are raided, had raided waters and patrolled them.
- **With the record's rule**, built on OpenHOI3's finished-battle list, which keeps each raid's defender: the three countries draw no patrol centre in any of the 48 hours, as in the original, and OpenHOI3's fleet orders alone fall from 15 to 11 (`wr14`) and 20 to 17 (`wr11`).

## 116. A loaded game's first midnight carries nothing along a network: `last_pool` starts empty (confirmed, seen in a recording)

Done on 2026-11-16, with a recording that logs both the game generator's draws and the patrol draws (`wr15`, `hoidraws.lua` with both modes, the patrol's draw on an int3). Every battle's draw count was OpenHOI3's until 04:00 on 17 July 1941, when OpenHOI3 made 7 more naval sighting rolls than the original: Britain's 3rd Navy sighting Germany's 4th Navy, a one-submarine raider that in the original was still a province behind. The original's raider had crawled since midnight: at the midnight pass it received no fuel (0.821 to 0.000) and 83% of its supplies, from its base at 935, a Norwegian port Germany holds. OpenHOI3's filled it.

- **What the saves show**: over the first midnight after the load, the far end of the Narvik network (812) - 855, 898, 935, 938, 977, 979, 1018, 1054 - **gains nothing at all**. Their pools stand as they were but for what units draw, while `drawn` is made again exactly as OpenHOI3 makes it. On the second midnight they receive what OpenHOI3 had given them on the first: 935 +1.169 supplies and +0.462 fuel, 938 +0.133 and +0.906 against OpenHOI3's +0.118 and +0.891. The network's other provinces change only by what their units take and what is produced or landed there.
- **Why**: a province is offered no more than its nearer neighbour's `last_pool`, the pool as the pass last left it (the field's record). It is not saved. So in the original a loaded game starts with it empty, and the first midnight hands nothing on from one province to the next. OpenHOI3 had given a loaded province its current pool there, a night's head start.
- **With it empty**: every province of the Narvik network is the original's on both midnights, 935 included. The battles' draw counts agree to 10:00 on 17 July instead of 04:00, and OpenHOI3's land orders alone fall from 46 to 10 over the 48 hours of `wr15` and from 46 to 9 in `wr14`.
- **Against two saves of one game**, made without a load in between (`Germany1936_01_07_22` to `_01_08_02`), the old stand-in fits better - organisation four hours on 3,490 brigades against 3,442 - because there the original had its real figures. A load in OpenHOI3 is a load, so it takes the original's empty start.

## 117. A redeployed brigade gains STRAT_REDEP_ORG_LOSS less an hour, and never less than nothing; the reserve's pick logged (confirmed, a recording and the listing)

Done on 2026-11-18. After section 116 the battles' draws of `wr15` agreed to 10:00 on 17 July. The first draw missing there was one strategic redeployment's hourly restart of its attack delay: Germany's 17th Army, still redeploying in the original, had been given another way by OpenHOI3's headquarters pull-in two hours before. That pull-in followed a division, 169. Infanterie-Division, which OpenHOI3's reserve placement had sent elsewhere, and which OpenHOI3 had taken into the reserve when Ob.kdo. des Heeres's plan went from stance 2 to 3 at 18:00 on 16 July (the save's plan has stance 3 from that hour too). 169 was the fifteenth of fifteen picks, on a tie.

**The reserve's picks, logged.** `probes/hoiheldback.lua` - three int3s in CAIUnit::ManageSubordinates: 0x4B298B (a division held back by the test, unit in EBX), 0x4B2CAC (recalled, unit in EAX) and 0x4B3243 (taken into the reserve, unit in EAX), the agent at `[esp+0x14]`, and at the first pick of a pass of a named agent the committed vector +0x12C..+0x130 in order. Recorded beside the draws as `wr16`, 30 hours from the same load. At the stance change the original takes 153. Reserve, 95., 52., 45., 33., 83., 4., 32., 12., 24. and 143. - OpenHOI3's first eleven - then **22., 13., 72. and 46.**, where OpenHOI3 took 46., 5., 82. and 169. All of these stand at 999 thousandths of strength (the score's call at 0x4B303B is GetUnitAverageStrengthAndOrganisation, 0x1C7250, which does take whole thousandths: `strength * 1000 / most` as an integer, then a float over 1000.0), so the order is decided by organisation - and in OpenHOI3 22., 13. and 72. were at their ceiling while in the original they were still climbing.

**Why**: CSubUnit::RegainOrganisation (0x1ABB60), read on the listing. After `gain = morale * factor / 1000 * 200 / 1000`: where the brigade's slot 9 answers true and its unit (+0xB0) has an order whose slot 16 answers 0x5A4 (strategic redeployment), `gain -= STRAT_REDEP_ORG_LOSS` (military define +0x1EC) and **a gain under nought is set to nought** (`sub esi, [ecx+0x1EC]; jns; xor esi, esi`). Then the organisation is raised by it, held to the ceiling and to nought. So a redeployed brigade's hour never takes organisation away, not even with a factor of -1 for no supplies. All four divisions were on strategic redeployment in the save (`wr15/wr_60807871`): the original's 22. Infanterie-Division gains 0.080 a brigade an hour for eight hours and then 0.097, OpenHOI3's gave 0.100 and 0.117 - exactly STRAT_REDEP_ORG_LOSS, 0.02 in Their Finest Hour, apart. The step at 15:00 is Germany's org_regain going from 0.2 to 0.4 (`german_destiny`), in both; live, the original's org_regain is 0.4 and its officer ratio 1.191 the next day.

**With it**: the battles' draws of `wr15` agree to hour 33 instead of 27; its land orders are 459 of 467 the original's with 2 given by OpenHOI3 alone (454 and 10); organisation four hours on from `Germany1936_01_07_22` to `_01_08_02` is 3,642 of 4,072 brigades the save's (3,442).

## 118. Falling back: the stop at a way inside the area of operations ends the sending, and the ways are gone round only when none stops it (confirmed, a recording and the listing)

Done on 2026-11-18. With section 117 the battles' draws of `wr15` agreed to 16:00 on 17 July, where the original still had its land battle at 1809 and OpenHOI3 had none. At 15:00 (tick 60807903) CAIUnit_FallBackFromLosingDefences sent the defenders of 1809 away - the side's units in order 64., 125. and 119. Strelkovaya Diviziya (9651, 16651, 16192), sent from the back. The original's `aimove.txt` - an int3 on MoveUnit, reliable for the Soviet Union, whose AI runs on the main thread (section 110) - has 119. to 1810 and 125. to 1929 at that hour and **64. to 1810 only at the next**; OpenHOI3 sent all three at once, the third round to 1810 again.

**On the listing** (0x4D84C0-0x4D8536): the scored neighbours are a list, best first; each record holds the province, a float that is 10.0 for a neighbour inside the area of operations and 0 otherwise (0x4D83E4), and the score. The sending loop takes the list from its head, and at each record - where the flag at [ebp-0x12] says some neighbour lies outside the area - a record whose float is above 1.0 (`comiss [0x206DBAC]`, 1.0; `ja` to 0x4D8538) **leaves the function's whole sending**; otherwise it sends the defender at the back of the gathered list there with MoveUnit, takes it off, and goes to the next record. Only when it runs off the end of the list with defenders left (0x4D8532, `jg 0x4D84C0`) does it start again from the head. So where an inside neighbour follows the outside ones, at most as many defenders go as there are outside neighbours, and the rest wait for the next pass - which is what the 64. did. The record's "round the list again while defenders remain - stopping at the first ops-area candidate" had the stop inside the round; it is the end of it.

A live run of the same load (not the recording) also sent the 64. at tick 104, its +0x2CC nought until MoveUnit wrote 1810 (0x49AA9B): a write breakpoint hit only CEU3AI_RefreshUnitDestinations (0x49A800, the third step of the country's AI pass) every hour, setting every unit's +0x2CC from its path - the path's first stored province where it has one, nought where it has none - so the blocking test did not keep the 64. in.

**With it**: `wr15`'s land orders are 460 of 467 the original's, none given by OpenHOI3 alone (459 and 2), and the battles' dice agree to hour 37 (33).

## 119. A raid's convoy ship is never found again as a remembered target (confirmed, a recording and the listing)

Done on 2026-11-18. At 10:00 on 18 July (tick 60807908) Italy's 3rd Navy, patrolling round 11456, tries the convoys of 10571 and fights a French one, four ships against the convoy's one transport, five rounds. Both games reach the finding rolls at the hour's draw 325 and roll the same seven convoys (Britain's four, France's, Australia's and Canada's, in the province's convoy vector's order), and both fight - but in the second round the original's first raider makes **three** draws picking its target (CSubUnit::PickTarget's +0x1F0, +0x2CE, +0x2FB - the fresh pick's, the same three as in round one) where OpenHOI3 made two (the remembered target's `% 50` and the night's `% 100`, then kept it as another country's ship across the way).

**On the listing** (0x1675D0-0x1676E0): the remembered target is the pair at +0xB8/+0xBC, written from the target's own +8/+0xC when a pick is kept (0x167778); it is looked up through one of two registries chosen by the pair's first word against 0x1268 (`[0x23D57F0]` or `[0x23D57F4]`, the call at 0x1676D1), and a lookup that answers nothing goes straight to the fresh pick (`je 0x1677BB`). The convoy's throwaway fleet (ResolveConvoyRaid, byte +0x48 set) is evidently never put in those registries, so a raider's target among its ships is never found again and every round is a fresh pick. *Inferred* from the recording's draws and the lookup: the throwaway fleet's construction was not read for whether it registers.

**With it**: the battles' dice of `wr15` agree to hour 43 instead of 37.

## 120. The country's day runs one country at a time: its spies, then its revolt roll, then the next country's spies (confirmed, a recording)

Done on 2026-11-18. At midnight on 18 July (tick 60807912) the original raises a rising in 6151, a province Japan holds in Indochina (nationalism 19.17): a new division, `1st Japanese Nationalists`, stands there in the save after the hour, and its controller is REB. OpenHOI3 raised none. Both made the revolt roll's draws - 9,789 in the original, 9,788 in OpenHOI3 - but the original's began 798 draws into the hour, right after the hour's battles, and OpenHOI3's 1,144 in, after every country's espionage.

**The order, from the recording's draws**: after the battles the original draws two in CActiveMission_Construct and two RandomThousandths, then 926 for the first country's revolt roll (RunDailyRevoltRoll +0x33B for each province, +0x348 for the rare second gate), then the next country's spy draws - two CActiveMission_Construct, then RandomThousandths and CSpyPresence::CatchSpies in turn, thirteen in all - then that country's roll, and so on. So CCountry's daily pass runs whole for one country before the next, and a country's spies come before its own roll and after the previous country's. OpenHOI3 ran each step over every country in turn. With the stretch from the spies to the seats run a country at a time, its roll begins at draw 800 and a rising comes - in 6187, not 6151, since the spies' draws still differ.

**What is left**: each country's espionage draws differ in count and kind. The original makes two CActiveMission_Construct draws at the head of each country's stretch - a fresh CActiveMission's two CEventScopes, each, it is *inferred*, drawing its seed - and catches spies through CatchSpies and RandomThousandths pairs; OpenHOI3 draws only in its counter-espionage, 6 and 8 for the first two countries where the original draws 4 and 13. Which of the five callers of CActiveMission_Construct runs in the country's day was not read.

**With it**: `wr15`'s land orders are 463 of 467 the original's (460); the battles' dice still part at hour 43, where the rising's province decides who moves.

## 121. The country's day, settled: the mission's two draws, espionage only for a country with land or in exile, and spies placed in the day (confirmed, a recording, the listing and the running game)

Done on 2026-11-18, the rest of section 120.

- **The two draws are not CActiveMission_Construct's** - section 120 named them so because the recording's tool names a draw by the nearest recorded function below its return address, and the function they are in was not recorded. A breakpoint on CActiveMission_Construct over a midnight of the running game had no hit. They return to 0x5C7287 and 0x5C72FB, inside **0x5C7260**: a function that makes a mission's state afresh in place (edi), each of its two CEventScopes (at +0xC and +0x54) built on a `Random()` (0x6A2F80, the calls at 0x5C7282 and 0x5C72F6) and dated now. CCountry_UpdateActiveMission calls it at 0xEF3A2 on its no-mission path - which, with no mission file in Their Finest Hour, is every country's every day: 73 countries, 146 draws, at both midnights of `wr15`.
- **A country's espionage runs only where it owns a province or is a government in exile** (0xDB92B: `cmp [ebx+0xCF8], 0; jg` the call, else `cmp byte [ebx+0x95], 0; je` past it - the gate the trade step has). OpenHOI3 ran the spies of the annexed - Estonia, Latvia, Lithuania, Luxembourg, Austria, Czechoslovakia - whose presences abroad in the save still have technology and military weights: 50 technology draws and 230 military at that midnight against the original's 8 and 41.
- **Spies are placed in the country's own day**: Britain's free spies go from 0.880 to 0.022 at tick 60807912 as a spy is placed in Germany, and Germany's catches that midnight do not see it - Germany's day is before Britain's. OpenHOI3 placed every country's spies before any country's catches.

With the stretch from the shares of leadership to the seats run a country at a time, the annexed's spies idle and the two draws made, every country's stretch at that midnight has the original's draws: the revolt roll begins at draw 798, 9,789 draws as the original's, and the rising comes in 6151.

## 122. A province lost, answered; and the AI's strategic redeployment into an enemy's province (confirmed, a recording and the listing)

Done on 2026-11-18. After the rising of section 121 the original's Japan sends the 77th, 81st and 86th Hoheishidan from 6236, 5916 and 6245 to 6151 at the same midnight (`aimove.txt`: caller 0x4B13EF, inside CAIUnit::OnProvinceControllerChanged, MoveUnit with `safe` 0), and an hour later all three stand under `strategic_redeployment` to 6151 in the save - 233 redeploying units at tick 60807912, 236 at 60807913, the three the only new ones. OpenHOI3 had not built the response (FINDINGS-moving.md, A.4e, read 2026-11-03); built on that reading it sends the same three, in the same hour, to the same province.

**The redeployment into an enemy's province.** CAIUnit_CheckLandMarches turns the three plain marches into strategic redeployments at its next pass, though 6151 is the rebels'. The order goes through CEU3AI::IssueUnitOrder into 0x49AD00, which refuses only a unit falling back (+0x158) and builds a 0xA0-byte command by the constructor at 0x1E1E70 - whose vftable 0x11C901C names it **CSetOrderCommand** by its RTTI (the constructor writes the CCommand base table 0x11B4F74 first and overwrites it at 0x1E1EEC). Its slot 14, CSetOrderCommand::IsValid, asks only for the unit, a province and a fleet's or wing's base. So the AI's redeployment is not refused for an enemy's province at its end or on its way, as the player's click is. OpenHOI3's command had been asking the click's test.

**With both**: the three redeployments' hourly attack-delay draws are the original's at 10:00 on 18 July; `wr15`'s land orders are 466 of 467 the original's, none given by OpenHOI3 alone; `wr14` 465 and `wr11` 454 of theirs (464 and 452). The next draws to part are a sea province's sightings in that hour.

## 123. The sighting calls logged; what they settle and what they leave (a recording, open)

Done on 2026-11-18. After section 122 `wr15`'s draws first part at 10:00 on 18 July in a run of naval sighting rolls: the original makes 12 from the hour's draw 321, OpenHOI3 8. OpenHOI3's eight are France's two air wings aboard Béarn looking at their own 17th Navy at 12090 (five ships): five rolls for the first, and the second sights it on its third, a roll of 29 against a figure of 61.25 (ShouldStartNavalCombat's arithmetic as recorded, with the leader's 5% spotting).

**The probe**: `probes/hoisighting.lua`, an int3 on ShouldStartNavalCombat's entry logging each call's looker and looked-at (`[esp+4]`, `[esp+8]`), their province, the looked-at's ship count (+0x40) and the generator's draw count (+0x134DA8C, the gen_ dump's first figure), beside the draws. Recorded as `wr17`, 46 hours from the same load (a run of its own: its battles part from OpenHOI3's in the first hour).

**What it settles**: every sighting call of `wr17`'s first hour is OpenHOI3's, by looker, looked-at, province and draw position - 32 of 32 - the air wings looking at their own country's fleets among them; a call that sights stops at that roll and the next pair follows, as OpenHOI3 does; and at 10:00 on 18 July `wr17` has France's two wings at 12090 making 5 and 5 rolls with nobody else between Japan's redeployments and the next attack delays, which is OpenHOI3's structure.

**What it leaves**: which looker makes `wr15`'s other rolls in that hour. Not a Japanese one - every Japanese fleet and air unit is in port that hour, and no sighting is asked in a land province - and not France's 16th and 20th Navy, together in 14161, which is French land. The run would have to be recorded with this probe to say.

## 124. A support attack binds nothing for the rest of the pass (confirmed, a recording and the listing)

Done on 2026-11-18. `wr18` (48 hours from Ireland1941_07_16_07, with every probe of sections 103 to 123 armed) parts from OpenHOI3 at the load itself. In the original's first pass the Soviet Union attacks 1689 with the 45. 'Volynskaya', 51. and 128. Strelkovaya Diviziya and sends the 3. Gvardejskaya Strelk. Volnovakhskaya Div. from 1750 to 1749 - all four moves from CAIUnit_ManageLandUnits's attack (`aimove.txt`, caller 0x4D7AB3). OpenHOI3 joined the 3. Gvardejskaya to the attack on 1689 as a unit that must stay and support, and left 1749 with no candidate. With its cached attack half left over from the allocator (section 46: `caches.txt` gives its dirty byte 0 and 10584.29 in memory), its join lifts the odds on 1689 from 0.486 to 1369, and on 1749 alone to 4958. Either target takes it.

**The listing**: CEU3AI::CreateUnitOrder, the order factory behind CEU3AI::IssueUnitOrder, ends by writing the unit's pending destination, `unit->+0x2CC = provinceId` (0x49AEA2), and jumps over the store when the order type is 0x4E5 `support_attack` (`cmp [ebp+0C],0x4E5; je` at 0x49AE93). Every other AI order binds its unit at once for CUnit_GetPendingDestinationProvince. A support attack binds nothing until its CSetOrderCommand runs, so a unit just told to support one target is still a candidate for every later target of the same pass, and a join there moves it. OpenHOI3 had bound it at once.

**With it**: OpenHOI3 gives the original's four moves at the load. `wr18`'s land orders are 406 of 453 the original's (404 before), 73 given by OpenHOI3 alone (75), and its dice part at hour 13 instead of hour 1. `wr15` (466 of 467, dice to hour 43), `wr14` (465 of 484) and `wr11` (454 of 488) are unchanged.

## 125. A fleet under bombs is seen with no roll (confirmed, a recording, the listing and the running game)

Done on 2026-11-18. After section 124, `wr18`'s draws part at 20:00 on 16 July 1941 at the hour's draw 100: the original makes an experience draw and nine sighting rolls, OpenHOI3 six sighting rolls first. The six are the British 9th Air wing - HMS Hermes's air group, under carrier protection with its 27th Navy at 11449 - looking at its own fleet, as CCombatManager::StartBombing asks of every fleet in the province before it asks whether the fleet may be bombed. Until 19:00 the original rolled six for that call as OpenHOI3 does. From 20:00 it makes two calls for the pair and rolls nothing.

**What changed**: the Italian 3rd Comando Aerosiluranti 'Centauro', on a naval strike over 10574 and 11449, began a naval bombing of the 27th Navy at 11449 in the 19:00 hour, after the wing's look (the save of 20:00 holds it, `day=1`).

**The listing**: of ShouldStartNavalCombat's short-circuits to true, the second "in a battle" test (`cmp [ebx+0x110],0` at 0x31AA4) is theirs' **bombing**. That is the CUnit field FINDINGS-bombing.md reads as the unit's bombing, kept apart from its battles at +0x11C, which the test before it asks. The record had it as a second combat pointer.

**The running game**: a probe at 0x31A5E (the gates passed, before the intelligence test) on a load of the same save logged, for the 9th Air wing, intelligence 2 at 11449 every hour, no battles of the fleet's, no carried unit, the fog of war on - and from 20:00 theirs +0x110 holding a CCombat (RTTI) of kind 4. The same strike fell in that run.

**With it**: OpenHOI3 asks the fleet's bombing as well as its battles. On `wr19`, recorded the same evening with every probe (48 hours, 49 saves - `wr18` was damaged by the probe run), the same strike falls in the same hours, and hour 13's draws before its battles are all the original's, where without it OpenHOI3 makes the same six extra rolls at the hour's draw 97. `wr19` scores 466 of 469 land orders the original's with none given by OpenHOI3 alone, and its battles' dice agree to hour 45, with or without it, the playback putting the generator back at each battle.

## 126. A battle is started by the asker's order, not the found unit's: a raider found is fought (confirmed, a recording, the listing and the running game)

Done on 2026-11-18. Set beside `wr19` draw for draw, hour by hour (the playback puts the generator back at each battle, so the dice alone hide a shift before the battles), the first hour after section 125 whose draws part before its first battle is 07:00 on 17 July 1941 (tick 60807894): at the hour's draw 93 the original makes 15 sighting rolls, OpenHOI3 9. The six are the British 3rd Navy, on patrol, looking at the German 4th Navy, under `convoy_raid`, both in 11418: two calls of two rolls in that hour, then one call an hour while both stay (60807895 to 60807898), and again two on the hour the patrol reaches 11421 where the raider is (60807918). `wr18`'s own run has the same calls. OpenHOI3 made none in the hour of the meeting.

**The running game**: a probe on ShouldStartNavalCombat for the 3rd Navy on a load of the same save gave, at 60807894, two calls returning to 0x30866 - CCombatManager::StartCombat - with the 4th Navy as the unit found, and from 60807895 one an hour returning to 0x19D131, CPatrolOrder::UpdateShadow.

**The listing**: StartCombat asks, of each unit CUnit::CanEngage passes, the test the record had as DefenderAcceptsBattle (0x1CE000), with its own unit in EAX (`mov eax,[ebp+10]` at 0x307F9) and the unit found in EDI (`mov edi,ebx` at 0x307FC). The test reads the order of EAX's unit. So it is the **asker's** order that decides, not the found unit's, as the record and FINDINGS-seabattle.md, section 1, had it:

    the asker on patrol:   aggressive (stance 0)  -> yes
                           passive (stance 2)     -> no
                           otherwise              -> the found unit's GetPower < the asker's
    the asker raiding convoys or under transport  -> no
    anything else                                 -> yes

StartBombing calls it with the bomber in EAX and the target in EDI (0x3042D-0x30431): a bomber's mission is none of the three, so there it always says yes. The record's signature had the registers the other way round; the entry is renamed UnitMayStartBattleWith.

**So**: a raider or a transport starts no battle (ShouldStartNavalCombat's convoy-raid gate already says so for a raider), but one found by an enemy fleet is fought like any fleet; a patrol neither aggressive nor passive goes only for a fleet weaker than itself; and a bomber goes for a raider, a transport or a patrol it has found. OpenHOI3 had all three the other way.

**With it**: every hour of `wr19` but 41 and 45 to 48 agrees draw for draw before its first battle (hour 1 and the battles' own draws apart, which differ only by the names the comparison gives them). Land orders: `wr19` 466 of 469, `wr15` 466 of 467 and `wr14` 465 of 484 unchanged; fleets `wr14` 155 of 163 (152). `wr11`, whose dice part in its first hour, 451 of 488 land orders (454) and 142 of 167 fleets (145).

## 127. The paradrop planner stages an army at its target's air base, and a passenger aboard a plane walks (confirmed, a recording, the listing and the running game)

Done on 2026-11-18. Of the two hours section 126 left, **hour 41** (00:00 on 18 July 1941, tick 60807912) was no difference: its first five draws are two fronts born - `CWeatherManager::CreateFront` and the front's constructor, then `RandomThousandths` and the same two - and OpenHOI3 makes the same five in the same order, its heading draw sitting inside `CreateFront`, which the comparison had not mapped to the weather. **Hour 45** (04:00, tick 60807916) parts at its 55th draw, a run of 28 attack delays against 27: one more unit on a strategic redeployment, which redraws its attack delay every hour. It is the 1. Fallschirmjäger Division (save id 11357), which the original sent from Berlin (1861) to Oslo (812) at 03:00 by `CEU3AI::MoveUnit` from 0x4CCE1C, inside `CAIUnit_PlanParadrops` - a planner OpenHOI3 did not have. Its `staging_province` went from 5138 (Rhodes), as the save had it, to 812 in the same hour.

**The planner, read on the decompilation and checked on the listing** (0x4CC690 to 0x4CD86F). The record's account was right but for one word that matters: in step 1 each target is pushed onto one vector and **its nearest air base onto a second**, and step 2 walks **the second**, so an army's staging (`CArmy +0x2E4`) is the base, not the target - which is why the division was sent to German-held Oslo and why a staging is always a friendly air base. In order:

1. k = min(airborne armies `+0x16C`, air transports `+0x10C`); nothing where k is nought or the agent has no area. Down the weak-port list (`CEU3AI +0xD8`) while fewer than k targets: the target's nearest air base (`COwnerArea +0x58` of every area of every country on `non_hostile_countries`, the country itself first) by `CMap::DistanceBetweenProvinces`, an `int` from a first best of 1,000,000, strictly nearer; at war (`frontier_at_war`) another country's bases only where the target is on the headquarters' continent. Kept where distance x 1000 is within `range` of the first transport's cached definition (`CUnit +0xC8` -> `+0x148`).
2. Round the bases: each takes the nearest airborne army not aboard a fleet (`+0x300`), not holding ground and not given a base this pass - one whose destination (`GetMovementDestinationProvince`, else its province) is the base at once - by the float distance from the army's province, **+100000.0 where `CCountry_ProvincesConnectedByArea(country, base, army's province, true)` says no**, from 1e6f. The staging is written and `CSetAIParamCommand(army, its target +0x2E8, base)` posted where it changed. Then: bound there already, nothing; connected, `MoveUnit(base, 0, true, true, null)` (0x4CCE17); else, where the army's province has an area, the nearest of that area's air bases to the army's province, moved to unless bound there (0x4CCEC7); else, with no `+0x2E8`, the base's area's nearest port to the base becomes its target, `CSetAIParamCommand(army, port, base)`. A base that finds nobody ends the round; the rounds go on while one gave somebody and armies are left.
3. Each airborne army not aboard a fleet and not holding ground whose destination or province has an air base built (`level_max / 1000 > 0`) and a controller it may operate in (not REB; `IsSameSide`, or fighting together and not an enemy): the nearest transport carrying nothing (`+0x2EC <= 0`) and not yet taken, measured from the transport's base to the army's province. Based elsewhere: `IssueUnitOrder(rebase_air 0x574)` at that province (EDI the province, 0x4CD293). Based there: unless the army's staging is that province, the army stands elsewhere or `CAir::MayLoad` says no, `CLoadOnPlaneCommand` and `IssueUnitOrder(paradrop_mission 0x570)` **at the army's staging** (EDI `[army+0x2E4]`, 0x4CD3C3).
4. Each slot whose target's controller is not us and is at war with us, or REB, or we are REB, or an undeclared war covers it: every transport whose base is the slot's base, with no destination and an order of `support_attack`, `carrier_protection` or none (slot 24 answers false only for `CNullOrder`): empty, it loads the first airborne army not aboard anything, standing at the base, not yet loaded, not holding ground and that `MayLoad` takes, and is sent on `paradrop_mission` at the target (EDI the target, 0x4CD7BD); carrying, with no order, in no battle and in its base's province, it is sent. The answer, whether anything was posted, is not read by the tick (0x8B0BE2).

**The weak-port list** (`CEU3AI_RebuildWeakEnemyPorts`, 0x4972E0), read on the decompilation: the enemies list (`+0x1008`, rebuilt in the database's order) then the strategy's WarTargets, each `in_scenario`; the capital is tested and scored at `GetCapitalLocation` and stored as `capital_province_id`; the score in single precision is `(float)(naval level_max / 1000, an int) x 100.0 + (float)(air base level_current / 1000.0) x 10.0`, `+ 1000.0` where the province's depot is itself, kept above 0.0; `CList_InsertByDescendingFloatAtC` puts a new record after its equals. OpenHOI3's list, built from this reading, on the July 1941 load held 46 entries from 17 July - Rabaul first at 1720 - and at 03:00 on 18 July Oslo came on at its head at 2040 (the original's own list was not read; its move that hour is what agrees): Norway's own capital, Norway at war with Germany from exile, no land brigade standing there, a naval base of 2 and an air base, its own depot; its nearest base is itself.

**A passenger aboard a plane walks.** OpenHOI3 still did not send the division once the planner was built: its click's test refused a land unit aboard an air unit - a rule of its own, the original's not having been read. The running game, on a load of the same save at 09:00 on 17 July: the division's `CArmy +0x304` (`carried_by_air`) holds the 14th Air wing, which is based at Oslo with `+0x2EC` = 1, while the division stands in Berlin. The save writes the division inside the plane's block, and the saves of 04:00 to 07:00 on 18 July still do while its `movement_progress` climbs from 1.0 to 4.0 on its way out of Berlin. So nothing in `MoveUnit`'s gates or the march asks `+0x304`, and a passenger given a way walks, still aboard. How the division came to stand in Berlin aboard a plane at Oslo was not traced.

**With both**: `wr19`'s land orders 467 of 469 (466), fleets 158 of 165 unchanged; every hour from 41 to 48 agrees draw for draw before its first battle but hours 45 to 47, which now part at their 83rd draw on the naval sightings, 7 against 12.

## 128. A fleet rebased in the naval body's seventh phase is neither counted nor free, and the AI's fleet orders are refused for no range (confirmed, a recording and the listing)

Done on 2026-11-18. Hour 45's five extra sighting draws are OpenHOI3's British 10th Navy shadowing the Italian 3rd Navy at 11456, five rolls an hour from `CPatrol.UpdateShadow`: OpenHOI3's 10th Navy was on a patrol, the original's on a rebase to 2021 dated 09:00 on 17 July. At that hour (series hour 26) the Home Command's naval body rebased it in phase 7 in both, and OpenHOI3's patrol phase then took it for the patrol at 11445 - it lay at 5586, 1280 by sea from the centre, the 16th Navy 3574 - where the original gave that patrol to the 16th Navy (the save's `patrol = { province=11445 start_date="1941.7.17.9" }` on the 16th Navy, and a second at 11445 on the 13th Navy).

**The listing** (phase 7, `CAIUnit_ManageNavalUnits`): the surface rebase, where its best port is found and is not the fleet's base, moves the fleet's ships in the arrival tally (0x4D30E1-0x4D3127), posts `IssueUnitOrder(rebase 0x6DE)` at the port (0x4D313C) and **jumps to the loop's end** (`jmp 0x8D3227`, 0x4D3141) - past `CountShipsByRole`, the power added to `+0x280` and the free list (0x4D3146-0x4D3222). A best port that is the base, or none, falls through to them. So a fleet rebased there is neither counted nor free, and the patrol and the intercept cannot take it in the same pass, though its order is still null until the command runs (the order factory writes only `+0x2CC`). OpenHOI3 had gone on to count it and put it on the free list.

**The order refused.** OpenHOI3 then gave the 16th Navy its patrol at 11445, and posted it again three hours later: the first had not taken, the fleet's order still none. The naval body's orders went as the player's, which the command tests for range (`CUnitOrders.IsInRange`); the original's go through `CEU3AI::IssueUnitOrder` into a `CSetOrderCommand`, whose `IsValid` asks only for the unit, a province and a base (section 122). The six orders of OpenHOI3's naval body - the two rebases, the stand-down's rebase, the raid, the patrol and the intercept - now go as the AI's.

**With both**: `wr19`'s fleets 159 of 165 (158), the 16th Navy's patrol way at hour 33 the original's; land orders 467 of 469 unchanged; hours 45, 47 and 48 agree draw for draw before their first battle, and hour 46 parts at its 308th draw on sightings, 21 against 7. With sections 127 and 128 together, the other recordings against section 126's figures: `wr15` 467 of 467 land orders (466), `wr14` 466 of 484 (465) and fleets 155 of 163 unchanged, `wr11` 452 of 488 (451) and fleets 143 of 167 (142).

## 129. The AI's naval strike covers every sea it reaches, not the first (confirmed, a recording and the listing)

Done on 2026-11-18. Hour 46's 14 missing sighting draws (the original 21 at the hour's 308th, OpenHOI3 7) are the Italian 1st Air wing, over 11456 in the original asking about the British 10th Navy and the Italian 3rd Navy there, and on its way home in OpenHOI3. Both were given a naval strike at 01:00 on 18 July and flew to 10571; the save has the original's as `naval_strike = { province=10571 ... provinces=10571 provinces=11456 }`, and at 04:00, arrived and finding nothing begun, it moved on to the list's next province, 11456, where OpenHOI3's, whose list held 10571 alone, turned for home.

**The listing** (`CAIUnit_ManageAirUnits`, the naval strike at 0x4D025D-0x4D03D3): the list Y of the seas of the enemy fleets handed to the agent, each fleet's province and, under way, the first of its way (FINDINGS-airnaval4.md, the naval strike), is walked whole; every entry whose distance from the group's province (`+0x130`) x 1000 is within the group's cached range (`+0xC8` -> `+0x148`) is appended to a new list, in Y's order, repeats and all (0x4D0280-0x4D02F9); where that list is not empty, `CEU3AI::CreateUnitOrder(naval_strike 0x700, group, its first entry, the list, ...)` (0x4D03CE). The port strike over the harbours' list X goes the same way (0x4D030C-0x4D039B). So the strike's province is the first sea in reach and its provinces are all of them; the 10th Navy at 10571 with 11456 next gave two. OpenHOI3 had ordered the first alone.

**With it**: every hour of `wr19` agrees draw for draw before its first battle, and no battle's dice part in its 47 hours; air units 25 of 26 with one of OpenHOI3's alone (two); land 467 of 469 and fleets 159 of 165 unchanged.

## 130. The split's blocks go in the order of their region groups' addresses, which varies from run to run (confirmed, a recording, the listing and the running game)

Done on 2026-11-18. At 19:00 on 17 July 1941 (tick 60807907) the original's garrison step sends the German 3. Infanterie-Division from Kirkenes (23), where it waits on a strategic redeployment to Helligskogen (38), to Oslo (812) by way of Finland and Sweden; OpenHOI3 left it. Trondheim HQ's line goes from one division to none that hour and its garrisons from two to three, the targets 812, 1682 (Bornholm) and 23.

**The running game**, a probe at `CAIUnit_FillGarrisons` (0x4CACB0) on a run of the same save: at 18:00 the garrison vector is the 444. Sicherungs-Division (at Fredrikshavn, 1130, bound for 23) and the 79. Infanterie-Division (at Rodberg, 769, bound for 23); at 19:00 it is the 444. and the 3. Infanterie-Division, the 79.'s mark (`CUnit +0x2C9`) cleared and the 3.'s set. OpenHOI3 dropped the 79. as well and marked nobody, so its fill had the 444. alone.

**Why, on the decompilation** (`CAIUnit_SplitGarrisonAndLine`, step 5): the blocks are kept in an ordered map keyed by the region group's pointer (`AIOrderedMap_Find`, `AIOrderedMap_Subscript`), walked from its first node, so **they go in the order of the groups' addresses**. A block's garrisons are gathered from the garrison vector, in its order: each standing in the group, or else whose `GetMovementDestinationProvince` lies in it. Here Kirkenes is a region group of its own and Helligskogen, Rodberg and Oslo another; on the running game Kirkenes's group is at 0x805626F0 and Oslo's at 0x805628E8. Kirkenes's block goes first: the 444. and the 79. both bound there, one wanted, the 79. dropped; Oslo's block then has nobody, and the best of its unmarked divisions - the 3., bound for Helligskogen, against the 79. at Rodberg - is marked. OpenHOI3 had taken the blocks in the order of the targets, Oslo first, where the 79. still counted.

**The order is the heap's.** The groups are 0x10 bytes each, kept in the list at rva 0x1686980 in the order `RebuildAreaGroups` makes them, and their addresses are not in that order: 132 rises and 84 falls along the list's 217 on that run. And the original's own runs differ here: in `wr15`'s, from the same save, the 3. Infanterie-Division is left on its way to 38. OpenHOI3 takes the blocks in the order its groups were made, which on the running game's run agrees with the addresses for this pair. It also gathers a block's garrisons from the vector and by the movement destination, as the listing does.

**With it**: `wr19`'s land orders 468 of 469 (467); `wr11` 453 of 488 (452); `wr15`'s 467 of 467 with one of OpenHOI3's alone (none), that run's original keeping the 3. on its way; `wr14` 466 of 484 with ten alone (nine), past the hour its dice part.

## 131. A loaded game's first midnight, read live: the redeploying armies' doubled need (confirmed, a recording and the running game)

Done on 2026-11-18. At 09:00 on 17 July 1941 OpenHOI3's Soviet production minister built land units the original's did not, nine `math.random` draws in `CreateUnit`: its slider balance had cut the supplies share to its floor (`BalanceProductionSliders` shuts supplies off over 50,000 in the stockpile), and at the first midnight after the load OpenHOI3's Moscow had gone from 49,502.333 to 50,246.956 where the original's went to 49,907.945. Across the rest of the Soviet network the pools agreed within 100; what the provinces were asked differed by a factor of two to three at every distance from the depot (10,822 against 26,477 in all), the original's first night looking like OpenHOI3's second.

**The running game**, on a load of the same save: every province's `last_pool` (`CMapProvince +0x180`) is nought after the load and still nought at 23:00 on 16 July - so the first midnight takes nothing anywhere, as section 116 has it, and the difference is not there. Read again after that midnight, each Soviet province's `need` (`+0x244`) came to 636.328 in all against OpenHOI3's 494.750, many exactly twice OpenHOI3's - 8638 8.416 against 4.208, 1495 5.612 against 2.806 - and every unit in those provinces stands under `strategic_redeployment` in the save. That is `CUnit::SupplyConsumption`'s last step, already in the record (FINDINGS-unitdaily.md): a land unit on a strategic redeployment uses `STRAT_REDEP_SUPPLY_MOD` times the supplies, 2.0 in Their Finest Hour, and no fuel. OpenHOI3 had never built it.

**With it**: the Soviet need 638.294 against 636.328 and asked 26,471 against 26,323 on that night, Moscow 49,879 against 49,907.945; the Soviet Lua's extra draws of 09:00 on 17 July are gone. What is left at the next hour - one draw more in the naval body's raids - has another cause. Nothing in the record changes.

## 132. The submarines' raidable tonnage counts every step of a convoy's way, not only the new candidates (confirmed, a recording, the listing and the running game)

Done on 2026-11-18. At 10:00 on 17 July 1941 OpenHOI3 made one raid draw more for the Soviet Union than the original: of the submarine flotillas based at 782 the original rebased the 13th, 16th and 15th Navy to 820, 986 and 906 and raided with the other five, where OpenHOI3 rebased the 13th to 820 and the 15th to 986 and let the 16th raid. The ready vector's order was the original's (read on the running game at the end of each fleet's turn in phase 7, 0x4D3227).

**The running game**, a probe after the relocation's berths less the level are worked out (0x4D299B: the port in EBX, that figure in ESI, the tonnage score at `[esp+0x44]`): the berths and levels were OpenHOI3's for every fleet and port, the tonnage was not. The original's: 906 and 986 10, 820 8, 782 4, 46 3 and 311 1; OpenHOI3's 3 at each of 782, 906, 820 and 986, and 311 and 46 not scored at all.

**The listing** (`CAIUnit_ManageNavalUnits`, phase 7's walk of each enemy convoy's way, 0x4D2640-0x4D289A): a step that is an end of the way, one of 0x2927 to 0x292A, or Baltic-barred is passed over (`je 0x8D289A`). Every other step goes on to the tonnage pass at 0x4D2830 - a step already among the candidates straight there (`jne 0x8D2830` at 0x4D26BF, not counted as seen), a step `COrder::IsTargetInRange` refuses after counting it seen (`je 0x8D2830` at 0x4D26DC), and a new candidate after it is added and weighed. Only a step of an undeclared-war opponent's convoy that the undeclared war does not cover skips it (`je 0x8D2896` at 0x4D27DE). The tonnage pass adds the convoy's `GetDesiredTransports` to each of the theatre's ports (CTheatre +0x94) whose `NavalDistanceTo` the step is **strictly** under the fleet's cached range (`cmp edi, [eax]; jle` at 0x4D286D). OpenHOI3 had counted the new candidates alone, with the distance at most the range.

**With it**: every port's tonnage and score at that hour is the original's, and the three rebases and five raids are; ties fall as the original's walk takes them on that hour (the 13th's 820 and 986 both 60, the 15th's three ports 20). Fleets: `wr19` 163 of 165 (159), `wr15` 162 of 164 (160), `wr14` 159 of 163 (155), `wr11` 146 of 167 (142); land orders unchanged.


## 133. A puppet never revokes its master's leave to run a debt: CDebtAction::IsSelectable's subject tests (confirmed, a recording and the listing)

Done on 2026-11-19. At 3:00 on 17 July 1941 OpenHOI3 made two `math.random` draws more for Cuba than the original: its intelligence minister's `PickBestMissions` ran for seven countries where the original's ran for six. The seventh was the Dominican Republic, which the original counts a friend - `Support.IsFriend`, no country of a faction within 100 of it on the triangle - and OpenHOI3 did not: the original's midnight step had moved it from 94.5 to 100.6 away from Germany, OpenHOI3's from 94.5 to 94.1. Cuba's and Haiti's steps were the original's to the thousandth; the Dominican Republic's lacked its influence term, for OpenHOI3 had taken its `align_towards_allies` off at the same midnight.

**Why it was off**: Britain's influence on it ended at the upkeep (`INFLUENCE_UPKEEP` 1.0), Britain holding no influence to pay with. The original's Britain held 1.648 from 7:00 to the midnight and 1.870 after it. OpenHOI3's had paid two `REVOKE_DEBT_INFLUENCE_COST`s by then, as the debtor of two revokes: Yemen's at 16:00 and Nepal's at 19:00, both proposed by `ForeignMinister_HandlePeace` with 100 (`DiploScore_Debt` 0 under 40), Britain being allowed a debt with each. In the original's hourly saves Britain's `debtaction_action` towards Yemen, Nepal, Oman and Bhutan stands all 48 hours, though Yemen's and Nepal's `HandlePeace` ran (the draw that runs it was fed), while Bulgaria's towards Hungary is cleared at 16:00 and Bulgaria charged 1 - Hungary's revoke, which OpenHOI3 made too.

**The listing** (`CDebtAction::IsSelectable`, 0xA3EB40-0xA3ECCB): not itself; no diplomat en route (0x4E3ED0); neither in exile (+0x95); **the actor not a subject** (+0xF34, `jne` to false at 0xA3EBD3); **the recipient not a subject, or its overlord (+0xF3C) the actor** (0xA3EBDB-0xA3EC08); then the allowDebts side, both costs and no war. Yemen, Nepal, Oman, Bhutan and Iraq are Britain's puppets (the save's `vassal` blocks), so none of their revokes is selectable. The record had the subject tests; `FINDINGS-agreements.md`'s list of slot 14 and OpenHOI3 had left them out.

**With it**: Cuba's and Haiti's Lua draws are the original's in every hour of `wr19`, and every `math.random` draw of all 48 hours is; the Dominican Republic's step is the original's (-2.678, -5.693). Unit orders unchanged in `wr19`, `wr15`, `wr14` and `wr11` - the draws chose spy missions.

## 134. The full pass pending is cleared by the land block's first body, so a fall-back makes the next hour full; and two patrol draws a recording lost (confirmed, the running game and the listing)

Done on 2026-11-19, for the three patrol draws `wr19` still set apart: New Zealand's one beyond at 13:00 on 16 July, France's at 12:00 on 17 July, and a Soviet one left at 17:00 on 17 July.

**The Soviet one**: at 17:00 the original's Smolensk HQ draws a patrol centre (its V six seas) and OpenHOI3's did not. The running game, `CAIUnit_ManageNavalUnits`' entry (0x4D0880, the agent at `[esp+4]`, force at `[esp+8]`) watched for every Soviet agent from 12:00 to 18:00: Smolensk enters at 15:00 unforced with `full_pass_pending` (`+0x84`) set, at 16:00 forced with it still set, at 17:00 forced with it clear; Moskva, Stalingrad and the Far Eastern Theatre are forced at neither, so neither hour is the Soviet A6. The listing: a sweep of 0x4AF000-0x4E0000 for byte stores to `[reg+0x84]` gives three - `CAIUnit::SetArea` (0x4BBA17) and `CAIUnit_FallBackFromLosingDefences` (0x4D8505) set it, and `CAIUnit::PositionLandUnits` clears it on its way to its end (0x4CC646, `bl` zeroed at 0x4CC473), so on any pass that runs the land block, full or every third hour, and not on its early return. The tick has no store of its own. So 15:00, every third hour at war, ran the land block and the fall-back set the flag; 16:00 was full for it, the dispatcher cleared it and the fall-back set it again before the naval body; 17:00 was full again. OpenHOI3 cleared the flag after the whole land block on a full pass, wiping the fall-back's set. The record's field comment had all three stores; OpenHOI3 had not followed it.

**New Zealand's and France's**: the original draws them. The running game, phase 8 (0x4D323D) and V as built (0x4D33A0, begin at `[esp+0xD8]`, end in EDI): New Zealand's Wellington HQ reaches phase 8 forced at 7:00 and 13:00 on 16 July and 13:00 on 17 July with six seas, France's Edd HQ at 7:00 and 13:00 on 16 July and 12:00 and 13:00 on 17 July with ten - each a draw, as OpenHOI3 makes them. The recording `wr19` has no `P` line with a list of six at 16 July 13:00 nor of ten at 17 July 12:00, and in several places a thread's second `rand()` (18467) with no first: its patrol hook lost draws. It hooks with a debug register unless both its game-caller and patrol modes are on (`probes/hoidraws.lua`), and a worker thread the debug registers never reached would be missed - inferred, not checked.

**With it**: every draw of `wr19` but the two the recording lost is the original's, the Soviet draw left at 34 in `wr15` too; land, fleet and air orders unchanged in all four recordings.

## 135. A finished carrier air group goes to an empty carrier or waits, and after a posting looks at the first fleet alone (confirmed, a recording and the listing)

Done on 2026-11-19. At 3:00 on 17 July 1941 OpenHOI3 rebased Oman's 31. ROAF Dive Bomb Group from 2021 to 1731, where the original left it: OpenHOI3 counted twelve wings based at 2021, the original eight. The four more were Britain's 3rd, 4th, 5th and 10th CAG, finished and waiting in `unit_deployment` - with no base and no location in the original's saves through all 48 hours - which OpenHOI3's placing had put on London's airfield at 16 July 10:00, Britain having no carrier with room.

**The listing** (`CEU3AI::DeployFinishedUnits`, 0x48B8BB-0x48B92A): where the deployment's first brigade's definition is a carrier group (`+0x32`), the walk goes over the country's units (`CCountry +0xBAC`) and, for each naval one (slot 16, `+0x40`), over its ships (`+0x38`) for one with `carrier_size` (`+0x190`) above nought and no group aboard (`+0xE4`); found, `CDeployUnitCommand` is posted for that province. A naval unit without one ends the walk **where the pass's posting flag is set** (`[ebp-0x11]`: set at 0x48B88A by a join and at 0x48BA25 by a placing, cleared only at the function's head, 0x48B324); a walk that finds nothing goes to the next deployment (0x48BE1A). The capital-area placing (0x48BA2E) is the branch for everything else. OpenHOI3 had let a group with no empty carrier fall through to it.

**With it**: the four groups wait; Oman's dive bombers stay at 2021 as the original's; one air order of ours alone fewer in each of `wr19`, `wr15`, `wr14` and `wr11`, nothing else changed.

## 136. The war-candidate move takes a tactical bomber whatever flies beside it (confirmed, the running game and the listing)

Done on 2026-11-19. At 8:00 on 17 July 1941 the original rebased Germany's 26th Air wing from Kassel to Königsberg and OpenHOI3 to Hannover: the original had moved it from Berlin HQ to Ob.kdo. des Heeres at 18:00 the day before, and OpenHOI3 had not. At that pass the original moves the 23rd Air wing, Luftflotte II, Luftflotte III and the 26th to Ob.kdo. des Heeres and the 21st to Berlin HQ; OpenHOI3 moved the first two alone.

**The running game**, `CEU3AI_DistributeAirToTheatres` at Germany's 18:00: at its entry every agent's `plan_subunit_group_difference` and flags are OpenHOI3's (Ob.kdo. des Heeres: tactical bombers 7, war candidate set; Berlin HQ: 1, clear). The gain loop's terms (0x48F8CF) and sums (0x48F8D8): the 23rd 2, Luftflotte II 2 - both moved by the gain - Luftflotte III -2 and the 26th -4, the same as OpenHOI3's. So those two go by the other test, a tactical bomber held and the receiver's frontier a war candidate's where the current agent's is not. Each holds a multi-role wing beside its bombers, which OpenHOI3 took to bar the move. With the five tactical bombers tallied to Ob.kdo. des Heeres, the 21st's gain towards Berlin HQ is 2.

**The listing** (0x48F2B0-0x48F9A0): of the type database (`[0x1A886F0]`) the pass reads the five listed slots (+0x58, +0x64, +0x68, +0x74, +0x48) and nothing else; the war-candidate test (0x48F8DE-0x48F8FF) asks the tactical bomber's count, the receiver's `+0x365` and the current agent's. Nothing asks an interceptor, a multi-role or a CAS. `FINDINGS-agents.md` F.4 and the record had said they "never move", which is true only of the gain. Read on the way: the current agent is the topmost up the parent chain (0x48F5CD-0x48F5F7), a unit with an agent of its own is passed over (0x48F5C2), the current agent must answer slot 65 (0x48F60E), and the tally is kept over every type index the unit holds (0x48F94A-0x48F994).

**With it**: the 26th goes to Königsberg as the original's; wr19's air orders 26 of 26, one more of the original's in each of wr15, wr14 and wr11.

## 137. A submarine fleet sent raiding, or to a better port, is neither counted nor free (confirmed, the running game and the listing)

Done on 2026-11-19. At 9:00 on 17 July 1941 OpenHOI3 turned Britain's 31st Navy, on its way to 5586, to join the 41st Navy at 5511, where the original left it on its way. OpenHOI3's Middle East Command had given the 41st, a submarine flotilla of power 1.956, a raid at 10590 in phase 7 and then, finding it free, sent it to intercept the Italian 11th Navy at 10572 with the 31st to join it, 1.956 being short of twice the need of 12.655.

**The running game**, phase 9 (0x4D3950: the enemy at `[esp+0x54]`, the free list from `[esp+0x154]` to `[esp+0x40]`; 0x4D3AC2: the fleet picked at `[esp+0x64]`): the Middle East Command's free fleets at that pass are the 23rd, 28th, 29th, 31st and 32nd Navy - not the 41st - and the 31st is picked alone, 58.053 against twice the need, 25.310.

**The listing** (phase 7, 0x4D2880-0x4D3240): the raid's `CreateUnitOrder(convoy_raid 0x6E9)` at 0x4D2CA5 and the relocation's `IssueUnitOrder(rebase 0x6DE)` at 0x4D2AE7 each end in `jmp 0x8D3227` (0x4D2D1C, 0x4D2B54), the loop's end, past the count and the free list - as section 128 has for the surface rebase.

**With it**: the 31st and 41st Navies as the original's; fleets `wr19` 164 of 165 (163), ours alone 3 (5); `wr15` 163 of 164 (162), `wr11`'s ours alone 13 (16); and air `wr15` 28 of 28 (25), `wr14` 27 of 27 (25), `wr11` 26 of 26 (25), the raid's fleet no longer drawing a different intercept and its patrol.

## 138. The sea targets count the undeclared war and give the fifth by the capital's area; a surface fleet's share counts it out of its own agent (confirmed, the running game)

Done on 2026-11-19. At 19:00 on 17 July 1941 OpenHOI3 rebased Germany's 33. Unterseebootsflottille from 291 to Königsberg, the 6th Navy to 1626 and the 5th Navy to 291, where the original sent the 5th Navy to Königsberg and left the other two. The original had put the 5th Navy under Ob.kdo. des Heeres at 18:00; OpenHOI3 had put the 33. Unterseebootsflottille (one transport ship) and the 6th Navy there and the 5th under Trondheim HQ.

**The fleets' distribution** (`CEU3AI_DistributeFleetsToTheatres`, read at 0x4908AC and 0x4908E2 at Germany's 18:00): the wants are Ob.kdo. des Heeres 136, Berlin HQ 83, Trondheim HQ 9 - OpenHOI3's 200, 5 and 9 - and the held count is the agent's warships **less the fleet's ships for its own agent** and plus them for another: the 33. at Trondheim HQ -1, so it stays. OpenHOI3 had added nothing for the fleet's own agent. The record had both.

**The wants** come from the sea targets (`CEU3AI_AssignSeaTargetsToAgents`, read at 0x48CA6B and 0x48CAA8 at 18 July 02:00): 67 fleets handed, OpenHOI3 65. The two more are the USA's 17th and 29th Navies, near Germany's ports, there through the undeclared war - Germany's `undeclared_war_opponents` (`+0x1018`) holds the USA, its WarTargets (`+0x5D4`) nothing - which OpenHOI3 had left out of the list. And most British fleets go to Berlin HQ at a fifth of its score - the 7th Navy 218.743, 1093.714 unscaled - where OpenHOI3 gave the fifth to Ob.kdo. des Heeres: the original asks whether the acting capital's area is on the theatre's area list, and Berlin's area is Berlin HQ's, though the province is filed under Ob.kdo. des Heeres. The record had that as well.

**With all three**: every one of OpenHOI3's scores at that pass is the original's to the thousandth and its 65 assignments the original's; Germany's three fleets as the original's at 18:00 and 19:00; `wr19` fleets 165 of 165 (164), ours alone 1 (3); `wr15` 164 of 164, `wr14` 160 of 163 (159), `wr11` 147 of 167 (146).

## 139. An invasion's empty fleet under another order has it taken away first and sails an hour later (confirmed, a recording and the listing)

Done on 2026-11-19. At 05:00 on 18 July 1941 OpenHOI3 sent the Soviet Cernoje Flote from 10508 to the invasion's rendezvous at 1218, where the original kept it on its patrol's way to 10505 and sent it at 06:00. The invasion of Germany's area, planned at 04:00 with the Pacific Fleet and the Cernoje Flote as its escort, is the original's in both: the original's way at 06:00 is OpenHOI3's at 05:00, 10510 10512 1218.

**The listing** (`CAIInvasion::SailAndIssueInvasionOrder`): its step (a) gives each empty fleet under a busy order `IssueUnitOrder(none, rendezvous)`, and step (b) moves an empty fleet only where `CUnit::GetMovementDestinationProvince` (0x4A0B7C) is not the rendezvous. `IssueUnitOrder` goes through `CreateUnitOrder`, whose tail writes the pending destination `+0x2CC` (section 122), so the fleet answers the rendezvous and is neither moved nor listed that hour; its way is left alone. The next hour its order is none and `+0x2CC` clear, and (b) sends it. OpenHOI3 had no step (a) and sent the fleet at once.

**With it**: OpenHOI3 takes the order away with its way kept and marks the rendezvous as where the AI sends the fleet; `wr19`, `wr15` and `wr14` have no fleet order of ours alone left, `wr11` 10 (11).

## 140. The trade routes run inside each country's own day, so a country's money of the day is there for the countries after it (confirmed, the running game)

Done on 2026-11-19, for the draws `wr15`, `wr14` and `wr11` take one beyond in `CPactPasses.Answer`. In `wr15` at 07:00 on 17 July OpenHOI3's Germany answers a Hungarian trade offer the original never got: OpenHOI3's Hungary, at its trading hour, had 5.415 supplies fewer and 0.990 money more than the original's, which is one route - Hungary sells the Soviet Union 5.415 supplies a day for 0.990 money - run at the midnight in OpenHOI3 and not in the original.

**The running game**, `CCountry::RunDailyTradeRoutes`' entry at the first midnight after loading `Ireland1941_07_16_07` (a software breakpoint - a debug register on the entry caught nothing, the daily pass running where it was not set - the country in EBX, the Soviet money at its acting capital's pool +0x16C, the goods there in OpenHOI3's order from +0x164): the countries come in the database order - GER, ENG, SOV, USA, JAP, FRA, ITA, DEN, FIN, NOR, SWE, BEL, HOL, IRE, VIC, HUN, ... - and the Soviet money is 0.584 at Germany's and Britain's, 0.445 at its own, **11.264 at the USA's**, 0.356 at Denmark's and so at Hungary's, 1.775 after Hungary's and 1.133 at the end, the save's. OpenHOI3's: 0.584, 0.445, **6.264** after the Soviet routes, 1.087 at Hungary's, 5.874 at the end.

**What it shows**: the Soviet routes give 5.819 in both; the original's further 5.000 come from the rest of the Soviet Union's own day - its money income, which the original makes in the country's day after its trade (the record: RunDailyTradeRoutes sits between CollectDailyProduction and UpdateIC in RunCountryDailyPass, the production after) and OpenHOI3 makes in `CProduction.RunDaily` after every country's trade. With it, the original's Soviet Union pays all six of its Italian purchases (10.908) in Italy's day and has 0.356 left when Hungary's supplies route asks 0.990, which fails; OpenHOI3's cannot pay two Italian purchases and so pays Hungary's.

**With it** (built 2026-11-19): OpenHOI3 runs each country's production, dues, cut-off land, debts, trade, IC and shares as one block in the countries' order; `wr15`'s draws are the original's for all 48 hours, and every `CPactPasses.Answer` draw of `wr14` and `wr11` too.

## 141. The sliders are weighed inside each country's own day, before the later countries trade with it (confirmed, the running game)

Done on 2026-11-19, for the one `math.random` draw `wr14` takes beyond the original at 09:00 on 17 July: the Soviet production minister makes ten units where the original makes nine, each `Support.CreateUnit` drawing once. OpenHOI3's Soviet sliders had come out of the midnight's balance at 0.70291 production and 0.10193 supplies, the original's at 0.68362 and 0.12134 - the supply share's need, which `BalanceProductionSliders` halves for a major holding over 40,000 supplies, 0.2038 of the IC in OpenHOI3 against about 0.2427.

**The running game**, `CDistributeSupply::GetNeeded`'s entry at the first midnight after loading the original's own save of 16 July 23:00 (a software breakpoint, the country at `[ecx+0x18]`): one call for the Soviet Union, returning into `RunCountryDailyPass_BalanceProductionSliders`, with `unit_demand.supplies` 832.786, `traded_away` 0, both tributes 0 and **`traded_for.supplies` 0.814** - the save written at the end of that day holds 145.633. 831.972 over 9.1 supplies an IC is 91.43 IC of 376, 0.2432, halved 0.1216 and normalised 0.12134, the save's slider.

**What it shows**: the balance stands last in the country's own day, as the record has it, so a route another country runs in its later day - in `from`'s day, which for most Soviet purchases is the seller's - has not reached `traded_for` when the Soviet need is weighed; 0.814 is what Germany's and Britain's days traded it. OpenHOI3 weighed every country's sliders after every country's day, the whole 145.633 subtracted.

**With it**: OpenHOI3 weighs each country's sliders at the end of its economy in its own day; `wr14`'s draws are the original's past hour 26, and the four recordings' orders unchanged.

## 142. A raid lying at its own base with no way is cancelled by the next pass (confirmed, the running game)

Done on 2026-11-19, for the one draw of the AI's generator `wr11` makes beyond OpenHOI3 at 19:00 on 17 July 1941: the raid's draw (phase 7, the call returning to 0x4D2BC4) for the Soviet 4th Navy, a submarine flotilla at its base 782. In all four recordings the 4th is given a raid at 10:00 - five Soviet raid draws in that hour, OpenHOI3's too - and the hourly saves have none on it from 11:00, the flotilla staying at 782 for the 48 hours; OpenHOI3 kept the raid, so at 19:00, where `wr11`'s pass draws for the 13th and the 4th Navy (the other runs' pass draws for neither), the 4th was busy.

**The running game**, loaded from `Ireland1941_07_16_07` and run unbroken (a load from one of the recording's own later saves did not show it: from 09:00 the 4th is given no raid at 10:00, and from the 16 July 23:00 save it keeps its raid and finds a way), hardware write watches on the 4th's order (`+0xB0`), pending destination (`+0x2CC`) and path count (`+0x140`):

- 10:00: `+0x2CC` = 10519 from `CreateUnitOrder`'s tail (0x49AEA8, called from the raid at 0x4D2CAA), then the order objects none and `CConvoyRaid` from the command queue's stack - **the AI's order takes effect when its command runs, after the pass**.
- 11:00: `+0x2CC` = 0 from `CEU3AI_RefreshUnitDestinations` (0x49A838) at the head of the pass, the flotilla having no path; then 782 and 0 again from phase 4's cancel - `IssueUnitOrder(none)` returning to 0x4D19AD and `MoveUnit` to its base returning to 0x4D19C2 - and the order objects replaced by none from the command queue.

**What it shows**: phase 4's last test (0x4D1953: keep with a pending destination; cancel at its own base, `CUnit_IsAtOwnBase`; cancel an intercept) is reached by a convoy raid at war - only a patrol at war and an escort whose convoy still resolves are kept before it (0x4D1916, 0x4D18D4) - so a raid lying at its own base with no way is taken away at the next pass. Phase 7 of that same pass finds the fleet's order still the raid (slot 24) and draws nothing, which is why no run draws at 11:00; at the next pass that reaches phase 7 it is free, and is drawn for. OpenHOI3 kept a raid out of that test, with reserve, rebase, escort, patrol, invasion and transport.

**With it**: OpenHOI3 lets a raid reach the test; `wr11`'s draws are the original's for all 48 hours, and with `wr19`, `wr15` and `wr14` every draw of the four recordings is the original's but the two patrol draws `wr19` lost (section 134). The orders unchanged. The other five orders kept out of the test were not looked at here.

## 143. A worker country's count sees Germany's orders of the hour (confirmed, from the recordings)

Done on 2026-11-19, for the land orders `wr14` and `wr11` part on at 12:00 on 16 July 1941, where the original places Germany's 1. and 2. Panzer-Division and 214. Infanterie-Division from the reserve (`Place`) and OpenHOI3 waited three hours, its line having moved that pass: it pulled the 6. SS-Freiw.-Geb.Div. 'Nord' from 1306 to 2570, 1306 counting six of a want of five. Played with every draw of the recording and `follow=`, every German division bound for 1306 and 2570 stood and moved hour by hour as the original's saves have it, so the sixth was not German: it was the Slovak 2. Pesi divize, which at 09:00 OpenHOI3 sent to 1306 and both originals to 2508.

**What the logs show.** At 09:00 (60807873) the pull of Germany's `CAIUnit_FillLinePositions` (its `MoveUnit` at 0x4CA94A) sends the 169. Infanterie-Division, the 6. SS 'Nord' and the 1. Gebirgsjäger to 1306; in `aimove.txt` of both runs those three come before the Slovak moves (the same function's 0x4CA2B3), and the 2. Pesi divize goes to 2508. Slovakia's pass began (its `E` line in `draws.txt`) before Britain's in `wr14`, so before Germany's had ended, and after it in `wr11`; its count saw the three in both. In `wr19` and `wr15` Germany pulls nobody to 1306 that hour and the Slovak goes to 1576 in both, as OpenHOI3's does.

**How the passes fall**, over the 48 hours of `wr11`, `wr14`, `wr15` and `wr19` (192 hours, 102 passes an hour): the main thread runs `---`, REB, Germany, Britain, the Soviet Union and the United States, as section 111 found. Germany's pass begins 2nd to 22nd, about 8th; Britain's 24th to 99th, about 81st; the Soviet Union's 49th to 100th, about 92nd; the United States' 75th to 101st, about last. The worker threads do not begin their countries in the list's order but as the parallel loop splits it: Yemen, East and West Germany, Ethiopia, Manchukuo, Finland, Panama, Greece and a few more begin before Germany in many hours (Yemen in 177 of 192), Hungary in 5. So nearly every worker country's pass is under way while Germany's runs, and most of them count after Germany's orders are given and before the main thread's later three give theirs - which is section 111's Tannu Tuva and the Soviet Union. It is a race all the same: in `aimove.txt` Bulgaria and Hungary often make their first move of the hour before Germany's first.

**Built in OpenHOI3**: a later country's count reads the units of the list's countries up to Germany as their orders stand, every other ally's as the hour began. `wr14`'s land orders 476 of 484 the original's (466), with 4 of OpenHOI3's alone (10); `wr11` 463 of 488 (453), 27 alone (33); `wr19` and `wr15` unchanged, every draw of the four as before. What remains of `wr11` parts on entering, where OpenHOI3's Soviet Union attacks 1576 and 1440 and the original's does not, every German defender's cached half being nought in that run's memory (section 46): OpenHOI3, handed the same, gives 1.278 and 1.259 against a bar of 1.1. On 1749 and 2508, whose defenders' halves are also nought, it gives 50, as the original's attacks there show. Not read: the original's odds on 1576 with those halves.

## 144. The reserve's outnumbered test halves the enemy's units in whole numbers (confirmed, on the listing)

Done on 2026-11-19, for the first land order of `wr14` left after section 143: at 0:00 on 17 July 1941 the original sends the German 206. Infanterie-Division, held back in 1808 since 21:00, to 1927 through 1868 - `CAIUnit_PlaceReserves`, 1927's place in the ring empty since the 1. Panzer-Division was sent on to 1984 at 21:00. OpenHOI3 kept it in 1808 as outnumbered: two idle German divisions there (the 207. and 209.) against five Soviet units beside it.

**On the listing** (VA 0x8CBD43-0x8CBDB2): over the province's unit list (`+0x2B8`) the idle are counted - vftable slot 15 true, not this one, a division (`+0x1F4` == 4), with no blocking order (`UnitHasBlockingOrder`, VA 0x8AF4E0) and of a country it may operate in (`CCountry::CanOperateIn`, VA 0x4EFA00, on `+0x124`). Then `test ebx, ebx; je` to the continue: **none idle, it stays**. Then the war candidate's units (`[ebp-0x18]`) are halved by `cdq; sub eax, edx; sar eax, 1` - signed division by two, towards nought - and `cmp ebx, eax; jl` to the continue: **it stays while the idle are fewer than that half**. So against five the half is two, and two idle are enough; OpenHOI3 had kept it while twice the idle were fewer than five.

**With it** (`moving.md`, section 7.5): the 206. goes at hour 17 as the original's does, and `wr14`'s land orders are 477 of 484 the original's (476), `wr11`'s 464 of 488 (463); `wr19` and `wr15` unchanged, every draw as before. `wr14` now first parts at hour 32, on Soviet divisions.

## 145. The Lua's GetAllies is the alliances alone: Germany's foreign minister calls nobody (confirmed, a recording)

**Corrected 2026-11-20 by section 151: the list is the alliances and then the faction's members, and Germany's call to
Italy is made and thrown away at its post, a diplomat being on his way.** What this section saw - the draws, Italy never
called in the recording - stands; why does not.

Done on 2026-11-19, on the recording `wr20` (48 hours from `Ireland1941_07_16_07`, every probe), whose land orders OpenHOI3 gave 476 of 523 with 59 of its own: from 16:00 on 17 July its Italy answered a call to arms from Germany into the war on Mongolia and Tannu Tuva, which the original's never answers - no Italian draw at all, and Italy on neither side of that war to the recording's end.

**The draws.** Germany's foreign minister runs at 15:00 and draws seven Lua values in both games: 11538, 1869, 19912, 25667, 26299, 17035, 9894. The original's seven are a decision's score - `independent_croatia` is open to Germany (OpenHOI3 finds its `potential` and `allow` holding, and the count says the original does too), and Their Finest Hour's `ForeignMinister_EvaluateDecision` draws `math.random(100)` before Germany's own answer - then the six rolls of `ForeignMinister_Tick`. Any other order leaves a value over: military access, the roll after the call's, draws nothing. So the call's roll is 1869 (`floor(1869 / 32767 x 6) + 1` = 1) in the original as in OpenHOI3, and `ForeignMinister_CallAlly` runs in both.

**Why it calls nobody.** Germany's `ForeignMinister_CallAlly` walks `ministerCountry:GetAllies()` and calls Italy into a limited war while Paris or Brussels is the Axis's (Their Finest Hour's `GER.lua`), and `Support.ExecuteCallAlly`'s score, `DiploScore_CallAlly`, is 100 for a faction member. Its list of allies is `CCountry +0xF88` (`FINDINGS-scopetriggers.md`, section 1), which `CCountry::RebuildNeighbours` fills from the alliance alone - `CDiplomacyStatus +0x14` - while sharing a faction puts a country on `+0xFA8` instead. Germany has no alliance in the save (its ten are the Soviet Union's with Mongolia and Tannu Tuva, the United States' with the Philippines, Britain's five and Japan's two), so the list is empty and nobody is called. OpenHOI3's `GetAllies` added every member of the country's faction after its alliances.

**With it** (OpenHOI3's `CCountryLists.Allied`, read by `GetAllies`, `GetNumOfAllies`, the `ally` scope and `num_of_allies`): `wr20`'s land orders 520 of 523 (476), one of OpenHOI3's alone (59); fleets 170 of 170 (168), air 34 of 34 (31); its hours whose draws part 1 (7) - a Canadian patrol draw at hour 7, the kind section 134 has the recording lose. `wr19`, `wr15`, `wr14`, `wr11` and `wr21` unchanged. The other readers of OpenHOI3's wider list were not looked at.

## 146. The attack estimate look by look, and entering's declined attacks are not the halves (confirmed, the running game)

Done on 2026-11-19, for `wr11`'s and `wr21`'s entering of `Ireland1941_07_16_07`, where OpenHOI3's Soviet Union attacks 1576 and 1440 and the original's does not. In both runs every German defender in the two provinces had a clean defence byte and nought in its cache (section 46), and OpenHOI3, handed those halves, gives 1.278 and 1.259 (`wr11`), 1.271 and 1.421 (`wr21`) against the stance-4 bar of 1.1.

**The probe** (`probes/hoiodds.lua`): two int3s in `CAIUnit::EstimateAttackOdds` - at 0x4D9DF4, the `divsd xmm0, xmm1`, our damage in XMM0 and theirs in XMM1 as doubles; at 0x4D9E0F, the arm their damage at or under nought takes (50), their damage in XMM1 as a float - with the target (`[ebp+0x10]`, its number at `+0xD0`) and `followCombats` (`[ebp+0x18]`). Ridden along with the recording `wr22` (48 hours, every probe: 2,126 looks, 119 on entering).

**Look for look.** On `wr22`'s entering the Soviet looks are each the quotient of the two damages, and OpenHOI3's attack step, its trials written out, gives them to the thousandth: 1576 0.102, 0.237, 0.350, 0.343, 0.288 (OpenHOI3 102, 238, 350, 343, 289), 1486, 1440, 1689, 2218, 2043, 1985, 1749, 2508, 2701 the same. One call a trial, in the candidates' order, a candidate whose trial lowers the odds taken off again and the best kept. Defenders with a clean byte are among them (1576's 212., 1689's three), so a nought half is counted as OpenHOI3 counts it.

**And with every defender's half nought.** An entering of the same save with the probe and the caches alone (`et4`, a fresh launch) had all four German divisions in 1576 and both in 1440 clean, and the same Soviet attackers' halves as `wr21` - the 9. Gvardejskaya, the 45. and 51. worked out, the 120. nought. Its looks: 1576 0.530, 1.029, 1.163, 1.315, 1.231; 1440 0.943, 1.417 - and the original attacked both, the 9. Gvardejskaya, 120., 45. and 51. into 1576 and the 113. into 1440, as OpenHOI3 does. OpenHOI3's trials on `wr21`, with those halves, are within a twentieth of these (504, 978, 1124, 1271, 1191; 945, 1421).

**So `wr11`'s and `wr21`'s declined attacks are not the halves.** Estimating about what `et4`'s did, those runs' originals attacked neither province - while `wr11`'s took 1749 and 2508 in the same pass, at stance 2. What would account for it: the stance a target is attacked at. OpenHOI3 makes it 4 where the target's weight reaches 500 - 1576's 600 and 1440's 533 in every run - and the bar is 1.1 there and 1.5 at stance 2, over every estimate above. A weight that moved from run to run in the original (the depot the ramp is measured from, the order of the area's provinces) would leave 1440 at stance 2 for 34 thousandths. *Inferred*; not read. What would settle it: the weights logged in a run where the original declines.

## 147. The recording probe's breakpoints change a theatre's area on entering (confirmed, the running game)

Done on 2026-11-19, to settle section 146's open question: why `wr11`'s and `wr21`'s originals declined the Soviet attacks on 1576 and 1440 on entering - estimates of about 1.27 and 1.42, over the stance-4 bar of 1.1 - while `et4` and `wt4`, enterings of the same save with the same halves, attacked at stance 4, and while `wr11` took 1749 and 2508 at stance 2.

**The weights** (`probes/hoiweights.lua`: an int3 at 0x4D6712 in `CAIUnit_ManageLandUnits`, a target's weight and province as its record is filled, with the ramp's depot `[ebp-0x38]`, far `[ebp-0x3C]` and spread `[ebp-0x68]`): on `wt1` and `wt4` Smolensk HQ's ramp is measured from 1409, the depot of its area's first province 1395, far 1010, spread 180 - 1576 600, 1486 594.444, 1440 533.333, 1689 513.889 - OpenHOI3's weights to the thousandth. 500 or more is stance 4.

**The area.** The saves written straight after entering hold Smolensk HQ's plan's `ops_area`. The save itself, `wt4`'s and an entering with no probe at all (`bare1`) have it as `1395 1351 1396 ... 2834 2769 779`. Every recording made with `probes/hoidraws.lua` - `wr11`, `wr20`, `wr21`, `wr22` - and an entering with `hoidraws.lua` alone armed (`heavy1`) have `779 1395 1351 ... 2834 2769`: the province of the theatre's other front first. 779 is its own depot, so with it at the head the ramp is measured from 779, and the weights of 1576 and 1440 move - under 500 by the declines, though the weights of those runs were not logged.

**So the declines are the probe's.** `hoidraws.lua` holds all four debug registers and stops the threads it watches at every draw, every pass and every write of the game's generator's index; the order a theatre's area takes its fronts in on entering changes with it - a race whose outcome the stopped threads tip, *inferred* from five runs against three. OpenHOI3's area keeps the save's order, as the unprobed game does, and its attacks are `et4`'s and `wt4`'s. A playback of a recording made with `hoidraws.lua` therefore parts on entering wherever the area's first front matters; `wr20`'s and `wr22`'s did not, their estimates being under every bar.

**Not read**: which thread puts the fronts in which order, and whether a probe-free run ever puts 779 first.

## 148. The march check looks at a unit the same pass has just reordered, by its new destination and its old way (confirmed, on the listing and a recording)

Done on 2026-11-19, for `wr20`'s hour 42 (01:00 on 18 July 1941), where OpenHOI3 sent the Soviet 15. Tankovaya Diviziya from 2835 to 2509 and the original to 2770.

**The recording** (`aimove.txt`): the line's pull (`CAIUnit_FillLinePositions`, its `MoveUnit` at 0x4CA94A) moves it to 2509, as OpenHOI3's does; later in the same pass `CAIUnit_CheckLandMarches` moves it to 2770 from 0x4CC313, safe and very safe both 0. Its way until then ran 2770 2704 2638 2449 2390 2275, and 2390 changed hands to Germany that hour. The hour's save has it bound for 2770; at 03:00 the line sends it to 2572.

**The listing** (VA 0x8CC020-0x8CC31B; the record's extent, which ended at the `ret 4` at 0x4CC187, is corrected: that `ret` stands in the middle and the walk over the way, 0x4CC18A-0x4CC317, jumps back into the loop). Each land unit of the agent not falling back whose `GetMovementDestinationProvince` (VA 0x89AF00, the AI's destination `+0x2CC`) answers is looked at - none is passed over for having been reordered. With a way left and an order other than strategic redeployment, `CEU3AI_ShouldRedeployStrategically` is asked of that destination (VA 0x8CC0C8-0x8CC0E4). With more than one province left: fighting with the next step hostile, stood down; otherwise the walk over the way the unit still has (`+0x138`, the last province left out) - for a unit reordered this pass the old way, its command waiting - stands a headquarters down and cuts a division to that way's next step (`MoveUnit` at VA 0x8CC30E) at each province held by a hostile country in an area of more than 3 provinces. The cut is posted after the new order, and the commands run in that order.

**OpenHOI3** passed over a unit reordered this pass, for fear a cut would follow the new march and leave the unit standing marked retreating; the original posts it, and the unit is sent on normally an hour later. With the reordered unit looked at and the redeployment asked of its new destination: `wr20`'s land orders 523 of 523 the original's (520), one of OpenHOI3's alone at its 47th hour; the other five recordings unchanged.

## 149. The pull takes a division standing in the position without the test by the standing as the pull began (confirmed, the running game)

Done on 2026-11-19, for the first order the new war-start recording `wz3` (48 hours from `Ireland1939_09_06_18`, every probe) parts on: on entering, the original's headquarters pull-in sends the German 4th Corps from its way to 2385 to 1804, and OpenHOI3 left it. The pick (`CAIUnit_PickProvinceAmongSubordinates`) weighs its children's destinations, and OpenHOI3's had the 56. Infanterie-Division bound for 2443 where the original's had it bound for 2701 - OpenHOI3's pull for 2443 having taken the 71. and then the 56., where the original's took the 71. twice (`aimove.txt`: the 71. halted at 2443 from 0x4CA94A, with `+0x2CC` 2700 and then 0).

**The 71.** stands in 2443 on a strategic redeployment to 2700. Halted there by the first pick (`CUnit::AIStandDown`, `+0x2CC` written 0, its null order still a waiting command), it is still seen as bound for 2700 - `CUnit::GetMovementDestinationProvince` answers an order under way's own province (section 101).

**The probe** (the kit's `pulltest.lua`: at 0x4CA58C, the fuller test's comparison, and at 0x4CA758, a candidate taken into the keyed set; on a fresh entering): for T = 2443 both picks take the 71. with no test line at all, logged `have 0 standing 0` and then `have 1 standing 0`. On the listing (0x4CA515-0x4CA543): a unit standing where it is bound goes to the test with D's standing as its count; one standing elsewhere is taken without the test where `[ebp-0x48]` is under 1 and it stands in T. `[ebp-0x48]` is T's standing as the pull began - the booking raises the record's `+0x14` (0x4CA961) and not that copy - so a division standing in T, pulled to T and still bound elsewhere, is taken again.

**OpenHOI3** tested the record's standing, raised to 1 by its first pick, so the 71. went to the fuller test and was refused, and took no account of a unit standing at its own destination. With the standing as the pull began and the rule only for a unit standing elsewhere than it is bound: `wz3`'s land orders 238 of 241 (237), 2 of OpenHOI3's alone (8); fleets 128 of 137 (124); the July 1941 recordings unchanged.

## 150. A BlackICE new game in the running game: Britain's stockpile, a fleet's base as it is read, and the naval base the history does not give (confirmed and measured, the running game)

Done on 2026-11-19 for OpenHOI3's BlackICE stage 2, whose new game left Britain 163 supplies and 182 fuel above the start
save `Ireland1936_01_01_00.hoi3` of BlackICE GitHub. The original was launched with `-mod=mod/BlackICE GitHub.mod` (the
switch parsed raw, no quotes) with the mod's BiceLib on only `fixMaxInfrastructure`, as when the save was made, and a new
game started as Ireland (`hoiNewGame(1563)`, the played id 20).

**Britain's stockpile** (`probes/hoiday.lua`): logged at the head of the day (RunDailyPass, 0x282C20), at the start of
the filling (RunSupplyAndConvoyIterations, 0x278AB0) and at RunCountryDailyPass's last block (0x4DBEA8, the country in
EBX). Supplies / fuel: day 1's head 51,386.130 / 58,381.560; its last block 51,304.980 / 58,271.312; the filling's start
51,307.398 / 58,273.625 (friends' units paying it in the later countries' days); day 2's head 51,518.658 / 58,513.675;
day 2's last block 50,406.876 / 58,349.753. Across the filling its traded_away added up to 30,193.334 / 45,684.348 and its
unit_demand to 237,685.511 / 262,836.028: the pass counters are not cleared between the filling's passes, and a payment
by a country later in the order than Britain lands after Britain's stockpile is put back, so it is kept from pass to pass.
OpenHOI3 agreed at the filling's start to a third of a unit and was 163.475 / 182.589 higher at day 2's head, exactly its
excess of unit_demand: 0.325 / 0.363 a pass - a French fleet at Djibouti paying Britain a quarter over for drawing on
British Somaliland's depot, where the original's fleet draws on its base.

**The fleet's base** (`probes/hoinavybase.lua`): CNavy::LoadKey's `base` key for the block of `base = 9867` caught, and a
write breakpoint put on that fleet's +0x98. Two writes, both in CNavy::CheckBase with CUnit::AfterLoad's return address
0x5B8163 on the stack: 0 at 0x5D025E and then Guadeloupe's naval base object at 0x5D02BF; the base unchanged at the head
of day 1. The listing gives the rest (project.json, CNavy::CheckBase): the owner's NavalBases measured by
NavalDistanceTo from the fleet's location, the first strictly below 999,999,000 winning, and 0 for every base from a
province with no sea index - so the first of France's list, Guadeloupe (485), as the save has it. Japan's "11 Kaigun",
whose file bases it in a Chinese province, is given 5425, where it lies, as the save has it.

**Why 9867 has no naval base**: its history file says `naval_base = 5`, and the start save has none. A write breakpoint on
province 9867's naval base level_max (+0x300 -> +0x20) put at the main menu, where it already read 0, saw no write through
Play, entering and the two days (`probes/hoibuildingwatch.lua`). So the history's naval base is never given to that province - **measured**: of the 753
provinces BlackICE's history gives a port building, the nine with no CPort (+0x354) are 1736, 3350, 3445, 6617, 6836,
6992, 8447, 9867 and 14180; the three of them given a naval base (6617 New Zealand's, 9867 France's, 14180 Oman's) keep
none, and the six given shipyards - also `port = yes` - keep them. So the rule is the naval base's, not the port flag's.
Where the line is dropped was not found: neither CProvince::LoadKey's building arm nor SetProvinceBuildingLevel tests a
port, and the history's dated lines are applied by another path, not read.

**OpenHOI3**, given both - the history's naval base refused where there is no port, and the base check as a fleet block
closes - has Britain's stockpile the original's at day 2's head to the thousandth and the save's at the end to 0.065;
the start's supply stockpiles 54 of 79 (44), fuel 70 (69), brigades' strength 10,918 of 10,918 (10,916).

## 151. A proposal is thrown away at its post while a diplomat is on his way, and the allies are the faction's too (confirmed, the listing and the running game)

Done on 2026-11-20, to settle section 145, whose reason - Germany's list of allies holding no faction member - the listing
contradicts. **This corrects section 145.**

**The list of allies is the alliances and then the faction.** `CCountry::RebuildNeighbours`' second pass (VA
`0x4E356C`-`0x4E360B`) walks the country's faction (`+0xD8` -> `+0x28`) and appends every member that is not the country and
not already on `+0xF88`, bumping `+0x1064` with each - no other test. `GetAllies` (`+0xF88`), `GetNumOfAllies` and
`num_of_allies` (`+0x1064`) and the `ally` scope read those two, so all four count a faction member
(`FINDINGS-scopetriggers.md`, section 1, which read the first pass). Live, on `Ireland1941_07_16_07`, Germany's foreign
minister at 15:00 on 17 July reached `CCallAllyAction::IsSelectable` (rva `0x62A4E0`) for Italy against Mongolia and
against Tannu Tuva - Italy is no ally of Germany's but by the Axis.

**`IsSelectable` passes it.** Read whole again on the listing (VA `0xA2A4E0`-`0xA2A7DA`): its tests are the record's and
nothing more, and on the save's state each holds - the war limited (`limited=yes`), Germany its first attacker, its
influence 46.6, Italy in no NAP with the Soviet Union, Mongolia or Tannu Tuva (its one NAP is Vichy France's). Italy has no
`DiploScore_CallAlly` of its own, so its answer would be 100: accepted on any roll. Yet in none of the four recordings
`wr19` to `wr22` is Italy in the war at its 48th hour, though `wr20`'s draws put Germany's call roll at hour 32 (1869, then
fifty lines on the other threads where `ForeignMinister_CallAlly` runs - the hour-8 roll, 6334, has four).

**The post's test.** `LoopbackCommandChannel::Post` asks the command's slot 14 at `0xB3C0D7` and deletes a command that
fails it (`FINDINGS-commands.md`). For a diplomatic action that slot is `CDiplomaticActionCommand::IsValid` (rva
`0x60E3F0`, unread until now): the action's own IsValid, then, **for a PROPOSE whose slot 21 holds, false while
`CCountry::HasDiplomatEnroute(actor, recipient)`**. Slot 21 is `ReturnTrue` in every action class but three (trade and
expedition: `value`; offering lend-lease: `COfferLendLeaseAction::GreyedWhileDiplomatEnroute`) - the same slot the
diplomacy screen greys a row by (`CDiplomaticActionItem::RefreshEnabled`). Germany's status towards Italy holds
`last_send_diplomat="1941.7.21.0"` in the save and in every recording's saves, an earlier offer's diplomat due in Rome at
midnight on 21 July. A call to arms never stamps a diplomat itself (`CDiplomaticActionCommand::Execute` passes over the
`callaction` token), but it waits for one: Germany's call of 17 July is made, passes Lua's `IsSelectable` - which reaches
only the action's slot 14 - and is thrown away at the post.

**The control, which is partly inference.** In a run of the same save left going, a counting watch on
`CCallAllyAction::IsSelectable`, `Apply` (rva `0x627BA0`) and `GetAIAcceptance` (rva `0x62AC80`) counted, between 60808002
and 60808045 - across Germany's 15:00 on 22 July, after the diplomat's day - two IsSelectable, two Apply and one
acceptance, which is a call against two enemies of one war, its proposal and its answer; the parties were not logged, so
that this was Germany's to Italy is `inferred`. What is `confirmed` is the outcome: in another run of the save, left going
past 21 July, Italy was found at war with the Soviet Union, Mongolia and Tannu Tuva in Germany's war, and calling its
puppet Ethiopia in against them at 60808245 (IsSelectable answered 1, Ethiopia's acceptance, then Apply with type 2).

**The probe.** The handlers of `CCallAllyAction`'s three slots, which run on the AI's worker threads, logged nothing until
each called `debug_getContext()` first and kept its lines in memory: without it the registers are not the hit thread's,
and the handler's error was swallowed by its own `pcall`. `probes/hoidraws.lua` does the same for `ProcessAI`.

**OpenHOI3** (`docs/mechanics/agreements.md`, section 1): `GetAllies`, `GetNumOfAllies`, the `ally` scope and
`num_of_allies` read the alliances and then the faction again, and a command's post asks `CCommand.MayPost`, which a
proposal of an offer that waits for a diplomat answers false while one is on his way. The seven recordings `wr11`,
`wr14`, `wr15` and `wr19` to `wr22` play back as before, `wr20` 523 of 523 land orders and `wr22` 468 of 468.

## 152. The AI's Lua at 24 bits, a trade convoy's partner by its far end, and a day a country at a time (confirmed, the running game, the listing and a recording)

Done on 2026-11-20 on the war-start recording `wz3` (48 hours from `Ireland1939_09_06_18`), whose draws parted in
OpenHOI3 at hour 19, Germany answering an offer that the original's Yugoslavia answered, and at 26.

**Turkey's offer.** At 12:00 on 7 September Turkey's trading script (`ProposeTrades`, `ai_trade.lua`) sells rare
materials. The original sends its diplomat to Yugoslavia (`last_send_diplomat` 14 September 12:00 in the hour's save), the
rewrite offered Germany. Scored live with a probe on `CTradeAction::GetAIAcceptance` (rva `0x638B00`, the route at
`+0x28`, its blocks at `+0x34` and `+0x44`) in a run of the same save, at Turkey's pass of 8 September: Germany 0,
Yugoslavia 133, Greece and New Zealand 0, for the rewrite's 172 and 0. Turkey sells; each buyer's money asked must not
exceed `MONEY.CanSpend`, its money balance less 0.1. Yugoslavia, by its ledgers in the save, has a balance of 0.269 and is
asked 0.169, the quantity having been scaled to what it may spend: in double precision `0.269 - 0.1` is 0.16899999380 and
the float 0.169 handed in as `voTradedTo.vMoney` is 0.16899999976, so the test fails by a hair.

**The x87.** Turkey's pass runs on a TBB worker (its `E` line's ESP in the recording). With a breakpoint on `ProcessAI`
and each thread's `WOW64_CONTEXT` read through `Wow64GetThreadContext` inside Cheat Engine's own process, every one of the
31 workers caught entering `ProcessAI` holds the control word **0x007F**: 24-bit precision, as Direct3D 9 leaves the device's
thread (`FINDINGS-luahost.md`, section 6, which left the workers unread; the game ships TBB 3.0 of 2011). 44 of the
process's 76 threads hold the default 0x027F. So the AI's Lua rounds every arithmetic result to a float's mantissa:
`0.269 - 0.1` is the float 0.169, and Yugoslavia passes. With the rewrite's Lua 5.1.4 rounding so - its `luaconf.h`
`luai_num*` and its `math.random`'s two steps - hour 19 came out as the original's draw for draw.

**Why Germany scores 0.** Not the comparison of tags: `CCountryTag`'s `__eq` (rva `0x502A60`) compares ids, so
`HumanSelling` holds in both. Germany's existing rare-materials route with Turkey runs the other way round, which
`AlreadyTradingDisabledResource` (VA `0x89B3E0`) does not match - it compares block with block by place, as the rewrite
does. What differed was the harbour search: Germany is the buyer, and the convoys it already holds to Turkey, from 1742 to
4561, have **no path** in the original's save while Turkey's own between the same coasts have one. `COwnerArea::NearestPortTo`
asks `SeaConnected` for the country (`FINDINGS-supplyconvoys.md`, section 4), so Gibraltar and Suez, held by Germany's
enemies, shut the Mediterranean to a German convoy: `IsConvoyPossible` false and the score 0 before Lua is asked. The
rewrite had asked only whether a way by sea exists.

**Haiti's offer at hour 26.** South Africa offered Haiti supplies in the rewrite and nobody in the original. Haiti's money
spent was 1.047 in the rewrite and 1.037, exactly its three routes' due, in the original: the rewrite still paid Poland
0.010 a day on a route the original dropped at the 7 September midnight. Its convoy, Haiti's, ends at Gdynia (1626), Polish
and held by Germany since before the save; Germany is at war with nobody Haiti is. **The daily look at a country's convoys**
(`RunCountryDailyPass`, VA `0x4DABDF` on) finds a trade convoy's partner **by who holds its far end** - or its start, where
the owner holds the far end - and keeps the convoy only where one of the owner's routes with that country names it; Haiti
has no route with Germany, so the convoy goes and the route after it. With Haiti's balance 0.197, `r24(0.197 - 0.1)` is
0.0969999954 against a money asked of 0.0970000029, so the original's Haiti scores 0 and South Africa offers nobody.

**A day a country at a time.** Two more partings followed the rule, and both were the order of the day. Saudi Arabia's
energy route from Poland, on Saudi Arabia's convoy to Gdynia, **was paid** at that midnight (its traded-for energy 5.311 =
1.700 + 3.611) and gone after: Poland's day comes first and runs the exchange, and Saudi Arabia's own look then takes the
convoy away. And Australia's fuel route to Germany on German convoy 33540 was paid though the convoy had no transports until
that midnight: Germany's day, before Australia's, mans it in its convoy maintenance (the pass's step 10). The rewrite had
run every country's convoy look before any trade and every country's maintenance after all of it; it now runs a country's
trade convoys' look at the head of its economy and its maintenance at the end, so the countries after it trade with what
it left. Then a harbour ranking the Soviet Union's: `CMapProvince::UsableNavalBaseLevel` counts a Baltic port as nought
while the Danish straits are held by an enemy of its owner, and the region its global names is `baltic_sea_region`, the
water `BALTIC` (rva `0x4A7EE0`, read 2026-11-20) - so Ecuador's offer to the Soviet Union in `wr19` at 23:00 on 17 July
finds a harbour outside the Baltic.

**What stays.** `wz3` now parts only at hours 16 and 43 (the Belgian and Luxembourg politics ministers, an open item); the
July recordings and `wz3` keep every land, fleet and air score. Cuba's two routes with Canada and Italy, cancelled in the
original's first two hours, survive in the rewrite and were not looked into.

**The probes**, in `probes/`: `hoitradewatch.lua` (GetAIAcceptance with its blocks and answer), `hoitradegates.lua`
(IsConvoyPossible and AlreadyTradingDisabledResource with their answers), `hoiresvalues.lua` (GetResourceValues' six
floats) and `hoix87.lua` (every thread's control word). All four keep their lines in memory and fetch the hit thread's
context first, as section 151 found they must.

## 153. A new game's stockpiles at the end of its entry, and over its first paused frames (measured, 2026-11-21)

Asked for OpenHOI3's `firstdays` check, which still parts from the start save `Germany1936_01_01_00` in the supplies of
fifteen countries and the fuel of one. The working explanation was the AI's first pass, which no new game's entry runs
(`FINDINGS-startshares.md`, section 7) and which that save, written from the first screen, could be past. It is not the
explanation for the large ones.

**The probe**, `probes/hoientry.lua` after `hoi.lua`: `hoiEntryArm(path, tags, frames)` before `hoiNewGame`, three
breakpoints in `CInGameIdler::Update` - its head (rva `0x2559D0`), after its pump of the command queue (`0x255AF4`, the
instruction after the call to `0x64F850`) and after its AI pass (`0x25627D`, after the call at `0x656278`) - each
writing the tick, `in_game`, the pause and each chosen country's pool at its acting capital
(`province +0x15C`, the seven goods from `+8`). It disarms itself after the frames given.

**The run**: the game relaunched, `hoiNewGame(1861)` - The Road to War as Germany, as the reference save - fourteen
frames logged, the game paused as a new game starts.

| | supplies, first frame's head | the start save | OpenHOI3's `firstdays` |
| --- | --- | --- | --- |
| JAP | 14724.280 | 14719.853 | 14839.053 |
| USA | 8464.891 | 8473.791 | 8499.836 |
| SPR | 3720.699 | 3708.427 | 3722.048 |
| COL | 180.026 (fuel 27.900) | 184.577 (fuel 27.896) | 179.998 (fuel 32.454) |
| ENG | 13443.362 | 13443.352 | 13443.420 |
| MEX | 455.247 | 455.107 | 455.286 |

- **Nothing moved in fourteen frames**: all forty lines hold the same figures for every country logged, at the head of
  the frame, after the pump and after the AI pass alike, the tick standing at 60759360 with `in_game` 1 and the pause
  set. So whatever the first frame's drain runs (section 8 of `FINDINGS-startshares.md`) and whatever the AI's pass
  does while the game stands paused, neither touches these stockpiles in those frames. *Not shown*: that the AI's pass
  did anything at all in them - the probe reads pools, not orders.
- **Japan's and the United States' difference is in the entry itself.** At the first frame's head the running game
  has Japan at 14724.280, within 4.4 of the save and 114.8 under OpenHOI3; the United States at 8464.891, 8.9 under the
  save and 34.9 under OpenHOI3. So OpenHOI3 leaves more supplies in those two stockpiles over the two entry days than
  the original does, and no AI pass is the cause.
- **Colombia's fuel likewise**: 27.900 in the running game and 27.896 in the save, 32.454 in OpenHOI3.
- **Two runs of the original differ**: the save and this run part by 4.4 (JAP), 8.9 the other way (USA), 12.3 (SPR),
  4.6 (COL) and 0.14 (MEX) in supplies. Some of that is after the entry - Republican Spain's 12.27 is close to six
  headquarters' 2.010 each - and some cannot be: the United States has *more* in the save. A new game's weather differs
  from run to run (section 75), which the day's carrying reads. So a difference of a few supplies between a run of
  OpenHOI3 and one save is within the original's own spread, and Japan's 115 and the United States' 35 are not.
- **The United Kingdom's row is not as steady as it reads** (measured later, on a third game's first-screen save, made
  on 2026-11-26 the same way): **13186.906**, 256.5 under the two above. Its day's counts beside OpenHOI3's, which
  stands with the two: `home`, `usage` and `to` the same to the thousandth, `back` 243.110 against 242.980, and
  **`convoyed_out` 294.152 against 37.478**. The difference is six supply convoys, all from Dover (2021), to
  British India's six harbours - Karachi (5762), Bombay (6005), Rangoon (6070), Madras (6134), Mangalore (6182) and
  Cochin (6255) - whose `daily` in that save is 63.840, 72.924, 79.800, 23.940, 7.980 and 7.980, each its harbour's
  whole capacity, together 256.464, written as the harbours' `throughput` of that day with `drawn` above nought;
  in the game that does not sail them the same loads stand as the harbours' `last_throughput`, landed a pass sooner.
  A harbour there takes its convoy's whole load when its land asks for anything, sends the surplus home the next day
  and asks again the day after, a round of about three passes of the filling - followed pass by pass in OpenHOI3,
  Karachi holding 92.484, 28.644, 28.644 in turn - and which part of the round the 251 passes end on decides the
  second day. So the United Kingdom's first-screen supplies take one of two values 256.5 apart in the original itself,
  as Japan's take values a lump apart (section 154): **a spread of the filling's, not a rule**. `inferred` that the
  beginnings which set the phase are the weather's, as there; `measured` that both values are the original's.

**Not done**: a second run, to give the spread a figure; the frames after the pause is lifted, where the AI's first
orders would show; and the day's ledger for Japan on the two entry days, which is what would say where the 115 go.
`OpenHOI3.SaveCheck supplypass` has Japan's two networks - Hamhung's and Tokyo's - among those that differ.

## 154. The entry's two days and the filling, point by point and pass by pass: the original parts from itself (measured, 2026-11-21)

Following section 153: where in a new game's entry Japan's supplies come to differ from OpenHOI3's. Four more runs of
the running game, each a relaunch and `hoiNewGame(1861)`, and OpenHOI3's `firstdays` given the same looks
(`points=`, `OPENHOI3_POINTS_DUMP`, `OPENHOI3_PASS_PROVINCES`).

**The probes**, both after `hoi.lua`:
- `probes/hoientrydays.lua` - four breakpoints: before and after the entry's first day (`CInGameIdler::Enter`'s call of
  `RunDailyPass`, rva `0x25CB2E`, and the instruction after it) and before and after its second
  (`RunSupplyAndConvoyIterations`' call at `0x279157`, which stands after the filling). Each writes, for the countries
  chosen, the capital's pool and the supplies and fuel lying in every other province it controls; with
  `hoiEntryDaysDumps` set, every such province to a file as well. Armed after Play is pressed: four breakpoints are
  all the debug registers there are, and the front end's calls need one.
- `probes/hoifillpasses.lua` - one breakpoint at the head of each pass of the filling (the call of
  `CSupply::DailySupplyPass` inside `RunSupplyAndConvoyIterations`, rva `0x278F36`), keeping chosen provinces' supplies
  and fuel in memory, 251 lines, written afterwards.

**What they showed.**

- **The first day is OpenHOI3's to the thousandth**: before it and after it, the capital's pool and the sum over the
  provinces agree for Japan, the United States, Colombia, Republican Spain and Germany, and every province of the
  first four one by one (22, 84, 11 provinces and Colombia's).
- **`max_supply_depot_distance` is 249** in the running game as in OpenHOI3, so both run 251 passes.
- **After the filling they part**, for Japan in a pattern: along Korea's east coast (5281, 5217, 5184, 5149, 5117,
  5059) lumps of about 59.5 supplies stand in every other province, and OpenHOI3 has them one province along; lumps
  of 36.0 likewise about Pyongyang (5022, 4984, 5056). Germany agrees whole, and in one run Republican Spain does,
  119 provinces of 119.
- **Pass by pass**, eighteen provinces: the two agree exactly for the first passes and then differ by a few
  thousandths to a few hundredths (Hamhung, 4896, at pass 3: 71.928 against 71.964), and the lumps keep step until
  about pass 36 to 46, where one side's lump moves a pass before the other's.
- **The running game does not agree with itself.** Three runs gave Japan 14724.280 at the entry's end; a fourth gave
  **14760.076**, its first day already 0.005 apart in Tokyo's pool (14736.292 against 14736.287) and its lumps at the
  entry's end in other provinces again (5281, 5217, 5184 and 5117 all holding 59.574). Colombia ended one run at
  180.028 and another at 184.571 - the start save has 184.577. The United States' entry ended at 8464.891, 8478.200
  and, in the save, 8473.791.

**So the filling is sensitive to its beginnings**: 251 passes carry a difference of thousandths in what a province
passes on into which province a 36 or 59.5 lump stands in at the end, and so into the stockpile by tens. Japan's
runs lie 35.8 apart, one lump; OpenHOI3's 14839.053 is 114.8 above the lowest, about three. What differs at the
beginning is not read: a new game's weather differs from run to run (section 75) and the pass's tax reads the mud,
which is the likely source (`inferred`).

**Not done**: nothing here says OpenHOI3's filling is the original's rule for rule beyond the passes where the two
agree exactly - the first three for Hamhung, the first 36 to 45 for the lumps logged; a run of the original with its
weather put into OpenHOI3 (or its mud read at the filling and given to `supplypass`) would be the like-for-like.

## 155. Germany's supply stockpile from one save, run three times: the original's own spread (measured, 2026-11-21)

**Question**: is a Germany holding about three times the Ireland game's supplies by July 1937 a rule the original keeps,
or one path of many? The Ireland game has no save between `Ireland1936_03_11_04` and `Ireland1937_07_05_02`.

**Done**: `Ireland1936_03_11_04.hoi3` loaded three times on the running game (relaunched each time, `hoiLoadSave`), run
to 1936.12.1.4 at full speed with nothing armed but the stop, and saved. Germany's capital pool and its supply sales,
split by which side of each route proposed it (a route's `from`; the save's `trade_from` is what `from` hands over,
goods in the order supplies, fuel, money, crude oil, metal, energy, rare materials):

| run | Germany's supplies | sold on its own routes | sold on buyers' routes | the Soviet Union's own purchases |
| --- | --- | --- | --- | --- |
| 1 | 18,311 | 20 | 35 | 40 |
| 2 | 20,071 | 51 | 20 | 5 |
| 3 | 15,150 | 40 | 45 | 20 |

The Ireland game itself, from the same save, has the Soviet Union proposing buys of 74 to 88 a day through December
1937 and Germany at 8,486 on 1937.7.5, mostly on buyers' routes. **The original parts from itself on the third day**: a
probe on `CTradeAction::Apply` (`probes/hoitradeapply.lua`) in two runs from this save has the Soviet Union's first action
on 13 March at hour 1 a cancellation of its purchase from Japan in one and a sale of rare materials to Germany in the
other. What a trading turn reads is the same: `CResourceValues::GetResourceValues` for the Soviet Union at that hour
(`probes/hoiresvalues.lua`) gives money -0.147, metal 96.215, energy 210.013, rare materials 4.549 and crude oil 8.838
as its balances. Over 61 days the Soviet Union acts on 12 days, cancelling seven of its supply purchases and proposing
four new ones of 15 to 20 a day, in the run logged.

**What it shows**: the stockpile a great power ends with after months of AI trading is one draw of a wide spread, decided
by which side of each supply sale proposes first - a route is exchanged in its proposer's day and the sliders weighed
last in the seller's own day (sections 140 and 141), so sales on a seller's own routes raise its supply need and sales
on buyers' routes do not. A single run of the original is no measure of where the AI's economy settles. `confirmed` for
the three runs; the spread's width beyond three runs is not measured.

## 156. A delegated headquarters' garrison fill counts the player's own divisions and never sends them (confirmed, 2026-12-03)

**Question**: does the garrison fill of a headquarters the player hands to the AI send the player's own divisions - those
with no agent anywhere up their chain - to its garrison targets, as section C.2b of `FINDINGS-moving.md` read it on
2026-11-28 and OpenHOI3 built it? A BlackICE player's save in OpenHOI3 had a delegated headquarters round a revolt draw in
divisions of two theatres the player commanded; nobody had seen it in the original.

**Read again on the listing**: the branch at `0x8CAE71` pushes those divisions onto a **local copy** of the garrison
vector (`[ebp-0x34]`, copied from the argument `[ebp+0xC]` at `0x8CAD60`-`0x8CADEE`). The copy is handed to
`CAIUnit::CountUnitsAtPositions` at `0x8CAFDB` and freed at `0x8CB7C4`, and is read nowhere else. The share each target
wants (`0x8CAFE0`) and the candidate loop (`0x8CB2C0`: `ebx = [arg]`, end = begin + 4 x count) read the argument. So the
player's divisions are counted where they stand or are bound, and only the garrisons are ever candidates.

**Done**: the user's `Germany1936_03_01_22.hoi3` (BlackICE, Germany, Dortmund HQ handed to the AI, a revolt at 2494)
loaded on the running game with two probes armed before Play: `probes/hoiaimoves.lua` (every `CEU3AI::MoveUnit` with its
caller) and `probes/hoigarrisonfill.lua` (each entry of `CAIUnit_FillGarrisons` with its garrison count, and each
division the played-country branch pushes, an int3 at `0x4CAEDB` reading `ebx`). Run three days. Beside it, OpenHOI3 on the
same save with the delegated division rule as the record had it: its Dortmund HQ wants one garrison at 2374 and sends
the player's 9. Infanterie-Division there from 2316 in its first pass, 1936.3.1 at 22:00.

**Found**: the fill of Dortmund HQ's agent is entered at every pass with a garrison count of 1, and its branch pushes 48
of the player's divisions, the 9. Infanterie-Division at 2316 among them, from the first pass on (1,056 pushes in all).
No move comes from the fill (caller `0x4CB751`) in the three days; Germany's moves are Dortmund HQ's own march to 2374
(caller `0x4D57DE`) and its seven truck divisions' attacks on 2494 (`0x4D7AB3`, 18). A walk of Germany's unit list
(`CCountry +0xBAC`) on the paused game put Dortmund HQ's agent (`+0x198`) on that headquarters alone: 48 of Germany's 55
divisions have no agent up their chain.

**What it shows**: in the original a delegated headquarters fills its garrisons with its own garrison divisions only; the
player's agentless divisions only make a target count as held. Section C.2b and the record's
`CAIUnit_FillGarrisons` said they were candidates, and are corrected. `confirmed`, by the listing and the run. Two weeks
of an earlier setup (`Germany1936_02_27_02.hoi3`, the same headquarters with no hold provinces in its area) gave the
headquarters no garrison targets, so its fill was never entered, in the original and in OpenHOI3 alike.

## 157. A unit falling back with no way left stops falling back, every hour (confirmed, 2026-12-03)

**Question**: what ends a unit's fall-back when its way is emptied before it gets anywhere? An observer game of BlackICE in
OpenHOI3 held 18 to 89 land units in every quarterly save from 1940 on saved with `retreat=yes`, no path, no battle and
no order - 31 Soviet divisions, corps and army groups deep in German-held land by January 1942, standing at organisation
nought, skipped by the AI as falling back and attacked by nobody, a unit falling back being nobody's enemy.

**How OpenHOI3 made them** (its own run, a probe on where each unit was last marked falling back and where its way was
emptied): in one pass of a country's AI the land block's fall-back (`CAIUnit_FallBackFromLosingDefences`) orders a
headquarters defending a losing battle away, `CEU3AI::MoveUnit` writing its pending destination (`CUnit +0x2CC`); then
`CAIUnit_PullHeadquartersIn` (row 16, after the land block's row 15, as `FINDINGS-agents.md`'s table has them) picks
the province among its subordinates - where it already stands - and, that pick not being the pending destination,
moves it there; `MoveUnit` gate (4), a unit sent where it stands with `+0x2CC` above nought, posts the stand-down
(`CUnit::AIStandDown`, a `CCancelMovementCommand`). The drain runs the move, which takes it out of its battle and, as it
held ground, marks it falling back (`SetUnitPath`, `0x5C9B11`) with its way; then the halt, `CUnit::CancelMovement`,
which empties the way and leaves `+0x158` as it was. Five of six caught so; the sixth, a strategic redeployment halted
in `CUnitOrders`.

**What the original does about it, on the listing**: `CUnit::UpdateHourly`, after the trespassing mark (`+0x1A8`) and
before the fleet's removal from a port it may not stand in:

    0x5B9D76  cmp byte  [esi+0x158], 1     ; falling back
    0x5B9D7D  jne 0x5B9D8D
    0x5B9D7F  cmp dword [esi+0x140], ebx   ; the path's count (the CList at +0x138), ebx = 0 since 0x5B9D2A
    0x5B9D85  jg  0x5B9D8D
    0x5B9D87  mov byte  [esi+0x158], bl    ; no longer falling back

for every unit, every hour, of any kind. Of the byte stores to `+0x158` in the image (`fieldchain.py --field 0x158
--writes`), the unit's are `CUnit::CUnit` (made clear), `CUnit::RetreatFromCombat` (`0x565841`, `0x565AF9`) and
`SetUnitPath` (set), `CUnit::AdvanceMovement` (`0x5CAC3D`, arriving), `CUnit::CheckOrderAndCombat` (`0x5BA71E`) and
this one.

**OpenHOI3 had no such line**, so its stuck units fell back for good. With it, built 2026-12-03: the January 1942 save's
22 and the October 1941 save's 14 stop falling back within the first hour and none sticks in the thirty days after; the
Soviet units of the first take up their attacks and lines again, and the Germans fight the ones that stand on their
ground.

**And a slip in the record**: `CAIUnit_PullHeadquartersIn` said its 'where the unit is going' came from `0x7AAF00` for a
moving unit. The call at `0x8CC38E` is `0x89AF00`, `CUnit::GetMovementDestinationProvince`, which answers the pending
`+0x2CC` first: where it answers a province the unit goes straight to the pick (`0x8CC397`), and only with none does the
pull run its standing tests and take `+0x130` (`0x8CC3E9`). So a headquarters the same pass has just sent somewhere is
always looked at - which is how this pull meets the fall-back's move.
