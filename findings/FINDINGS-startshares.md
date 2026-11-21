# A new game against the start save: its shares, its laws' timing, a minister's type, its history's decisions

Static reading of `hoi3_tfh.exe`, image base `0x400000`, on 2026-11-14, by the OpenHOI3 agent `startsave`. Addresses are
VAs, with the rva where an entry is made. The game was not running, so the one claim resting on where a queue is drained
is `inferred`. Measured figures are against `Germany1936_01_01_00.hoi3` (Their Finest Hour, no mods) through
`OpenHOI3.SaveCheck` (the start-date run, `firstdays`, `politics`, `diplomacy`).

Written because OpenHOI3's readme carried two Loose ends about the start save: four unexplained figures (home production
for three countries, governments for countries that do not exist, the shares of IC at the start, nine untouched countries
making 10% more supplies than their laws give) and six countries' build-queue lines starting somewhere else. Canada's and
Australia's metal, the governments and the queue lines were already answered by earlier work (the capital's area, the
filling of empty posts, the engine's new-game pass in `FINDINGS-starttech.md`).

## 1. The shares of IC at a new game - `Enter_SetNewGameShares` (VA `0x65B505`, rva `0x25B505`)

`confirmed`. Nothing in `SetUpCountryForNewGame` (`0x4D6230`) writes a share: its decompile has neither `+0x5F4` nor
`GetConsumerGoodsNeeded`. `findRefs --callers 0x4FA020` gives four callers: `0x518FBA`, `0x519044` and `0x51926F` in
`CDistributeConsumerGoods`, and **`0x65B505` in `CInGameIdler::Enter`'s new-game block**:

    0x65B4E6  SetUpCountryLawsAndTechnologyForNewGame(country)
    0x65B4EC  CCountry::LoadOobFile(country)
    0x65B4F2  SetUpCountryForNewGame(country)
    0x65B4F7  CCountry::RecountUnitTotals                      ; land_brigades_in_service (+0x108C)
    0x65B505  demand = GetConsumerGoodsNeeded(country)         ; thousandths
              cg   = (demand << 30) / 0x1F40000                 ; thousandths -> 48.15, truncated
              rest = ((0x8000 - cg) << 15) / 0x28000            ; a fifth of the rest, truncated
              for i in 0..5: ProductionDistribution[i]->base_percentage = rest  ; slot 4 where changed
              ProductionDistribution[1]->base_percentage = cg                   ; consumer goods
    0x65B651  the officers the units come with
    0x65B749  the build queue's lines priced and started

So each of the six is first set to a fifth of what consumer goods leave, then consumer goods to the demand. The demand is
the one at that moment: under the laws the engine's pass brought forward (the Lua's posts have not run, section 2), with
the standing-army term (`0x4F9F10`) over the units just read, and without the ministers the set-up's
`CCountry_FillMinisterPosts(country, 0, 0)` adds (measured, not read).

Measured: all 24 countries nothing has moved (the 23 that do not exist, and Germany) have exactly these shares.

- Germany: war economy and mixed industry give 0.200; 33 brigades on 201 IC at neutrality 60 add 0.024 (33000/201 =
  164; x 250/1000 = 41; x 600/1000 = 24). The result is 0.22400 and five of 0.15518.
- East Germany: 0.09998 and five of 0.17999.
- Counting the filled ministers would leave seven short by 0.02 or 0.025 each: VIC, DDR, RSI, LEB, SYR, MEN, GUY
  (`laissez_faires_capitalist` / `political_protege` -0.025, `happy_amateur` -0.02).

This answers `FINDINGS-distribute.md`'s "what sets a country's shares at the start" and its note that the standing-army
term was not seen working. Its 0.252 used the save's laws, which the Lua changed after the days.

## 2. When a new game's Lua changes of law take effect - `SetUpCountryForNewGame_CallLaws` (VA `0x4D734B`, rva `0xD734B`)

`confirmed` statically on 2026-11-21 (section 8); not watched in a running game. It stood as `inferred` (likely) until
then. `SetUpCountryForNewGame` calls `Laws(country)` at `0x4D734B`..`0x4D7375`. Its `CChangeLawCommand`s
go through `CCurrentGameState.Post` (rva `0x4E9BB0`): the command's copy, through `in_game_screen` slot 18, to the queue
at `+0x38` slot 6. That is the route every command takes, the hourly tick's included (`FINDINGS-tick.md`, *The clock*),
and the drain asks `IsValid` again before `Execute`. `Enter` runs the two first days itself (`0x65CB2E`, `0x65CC64`),
after the per-country loop that holds `0x65B4F2`. So unless the post executes at once while `in_game` is clear, the
changes run after the two days, when the session first drains its queue, and before the first hourly tick. The drain
loop was not traced.

The save fits this and nothing else tried:

- **Supplies.** 16 of the 23 untouched countries (GER ICL VIC CRO DDR DFR SLO RSI SPA JOR PAL PAK KOR MEN IDC EGY) made
  their last day's supplies under mixed industry, 10% more than the consumer goods orientation the save shows - the
  Lua's "at peace" choice.
- **Organisation.** 74 countries' brigades are held to the running game's ceilings, which only a change of law after
  the days does: Germany's reserves at 28.000, its regulars at their figure.
- **Manpower.** The pool is `max_manpower`, set after `Laws` in the same function; Germany's 882 is the two-year
  draft's, which the engine's pass gave it.

Built so in OpenHOI3: organisation 962 to 3,792 of 3,792, dissent 85 to 101 of 101, national unity 101 of 101,
alignment 80 to 100 of 101, and the 86 theatre headquarters' brigades the save's in experience and organisation.

A live probe would settle it: a logging breakpoint on `CChangeLawCommand::Execute` (VA `0x54EF60`) while a new game is
entered, read against the tick counter (`+0xBDC`) and whether `RunDailyPass` has been hit. The same breakpoint counts
how often `Laws()` runs for a country (`FINDINGS-government.md` E.9).

## 3. A minister's type in a post is the first his block gives - `CMinister_LoadKey_AppendPosting` (VA `0x52C844`, rva `0x12C844`)

`confirmed`. `CMinister::LoadKey` appends each `post = type` line as a 0x14-byte node {position, type, prev, next, byte}
at the **tail** of the postings list (`+0x5C` head, `+0x60` tail, `+0x64` count): `0x52C828`..`0x52C833` fill the node
with prev = the old tail, `0x52C844` / `0x52C847` make it the tail and count it, `0x52C852` links the old tail's next to
it, and `0x52C86C` sets the head where the list was empty. `CMinister::GetPersonality` (`0x52CBE0`) walks from the head
and returns the first match, so a second line for the same post is never used.

Measured: Honduras's 79004 is `laissez_faires_capitalist`, then `resource_industrialist`. The save's energy is 17.500
(10 + 10 x 0.75 under basic mobilisation); the second type would give 18.000. That the country's modifier finds the type
the same way is inferred from this figure: taking the last, or applying both, gives 18.000. Brazil's starting manpower
also fits only with first types. The base game repeats a post 270 times, 71 of them with a different type (Germany's
111, `prince_of_terror` then `efficient_sociopath`). **Fault: the second line is dropped silently.**

## 4. The decisions a history has taken (the record's reading, gathered)

`confirmed` by the record's comment on `SetUpCountryForNewGame` (VA `0x4D6342`..`0x4D668A`). After `UpdateIC(country,
0)` it builds one `CEventScope` - this country, FROM `---`, province 0, the random state, copy and seed 0 - and walks the
taken list (`+0x128`): the history's `decision = <name>` lines, less any `remove_decision`, through
`CCountryDecisionChange::Apply`.

- Each name is looked up in the political table first, then the diplomatic.
- An unknown name logs `<TAG> has unknown decision '<name>'`.
- A known one has its effect run (`CEffect::Execute`, slot 11, with (scope, 0)).
- No `potential` or `allow` is asked, no message raised, no history entry made, and the random state is not reset
  between decisions.

Measured: the United States' history takes `new_deal` on 1936.1.1, the only history decision dated by the start. The
save has the flag `nd`, the modifier `us_new_deal` and manpower 254.936 (its most less 40%).

## 5. Built from the record alone

`SetUpCountryForNewGame`'s stockpile amount is held to 1000 for a subject (`+0xF34`). OpenHOI3's spec had this,
measured on Manchukuo (1000 / 500 / 2.5 in place of 1890 / 945 / 4.725), but its code did not.

## 6. The IC the set-up works out at its head, measured at the later starts (2026-11-16)

*Measured by `leftsupply` against the 1938 to 1944 start saves with `OpenHOI3.SaveCheck firstdays` and `write ... new`; no
new reading. That `UpdateIC(country, 0)` comes first - VA 0x4D633D, before the taken decisions are walked and long before
`CCountry_FillMinisterPosts` - is the record's, checked off the listing by the collecting session.* Two consequences:

- **The shares of section 1 divide the standing army by that IC.** Nothing works it out again between the head and
  `Enter_SetNewGameShares`, so a history decision's dissent, which costs IC through the `dissent` static modifier
  (global_ic -0.01 a point), is not in it. The Soviet Union at 1939.9.1: `great_officer_purge` (1937.12.1) gives 5 dissent;
  its 388 brigades in service at effective neutrality 17.11 are over 132 IC, not 124 - a term of 0.125, consumer goods
  0.275 (9011/32768) and five shares of 4751. Its second day's supplies come to 163.604, the save's `home`, and the 1938.9.1
  save agrees the same way. Its IC on day one is 124 again.
- **A country owning no province keeps that IC: its history's ministers counted, the filled posts' not.** The daily
  `UpdateIC` is gated on owning a province or being in exile (`FINDINGS-distribute.md` section 1), so the head's figure is
  the one such a country keeps. Estonia, owning nothing from 1941, has its history's armament minister 26001, an
  `administrative_genius` (+0.1), and uses resources as for IC 8 = 5 x 1.6 in the 1941.6.22, 1941.12.11, 1943.2.1 and
  1944.6.20 saves; its `home` supplies are 22.914, two days of 11.457. This replaces `FINDINGS-supplyconvoys.md` section 8's
  "the entry calculation ran before the ministers' effects were in the country's modifier": Guyana and the Italian Social
  Republic at 1936 have no minister in their history, so all theirs are filled after the head. Among the 205 rows of
  landless countries in the eight start saves, Estonia is the only one where the two readings differ.
- Not explained: Italy at 1944.6.20, owning nothing, has IC 6 in the save where war economy and its technology give 7.

## 7. What the two entry days ask of events, on_actions and the AI (2026-11-21)

*Read by the agent `entry-days`; fragment `entry-days-events-queue.json`. Addresses are VAs.*

**The events are asked from the global daily pass, on both entry days, and none can fire by mean time to happen.** `confirmed`.

- **The gate.** `RunDailyPass` (`0x682C20`) calls `RunDailyEventPass` (`0x9C0A40`) at `0x683050`. The only test above it is `cmp byte [state+0xD9D], 0; jne 0x683055` at `0x682F7B` (`RunDailyPass_EventStepGate`, rva `0x282F7B`), which is tutorial_active. The call comes after the country loop (`0x682E1A`), the province loop (`0x682E4B`) and the rebel factions (`0x682E78`), and before `RunIntelRefresh` (`0x683056`) and `VictoryConditions_DailyCheck` (`0x683062`). `RunCountryDailyPass` (`0x4DA530`) has no event call.
- **Nothing reads `in_game`.** A scan of each body for a read of `+0xDA4`, `+0xD9C` or `+0xD9D` (stores excluded: they are the dead arms of the inlined game-state accessor) gives:
  - `RunDailyPass`: the one above.
  - `RunSupplyAndConvoyIterations`: `0x678B43` (`+0xD9D`, the pass count).
  - `RunMonthlyPass`: `0x683C69` (`+0xD9D`).
  - `RunDailyEventPass`, `FireEvent`, `RunCountryDailyPass`, `RunDailyProvincePass`, `CCountry_Surrender`, `RebuildCountryEventCandidates`: none.
  - Positive control: the same scan finds `CInGameIdler::Update`'s read of `in_game` at `0x655AB7`.
  - `in_game` is set at `0x65D126`, after both days.
- **The callers.** `RunDailyPass` has three, by an E8/E9 rel32 byte scan of `.text`: `0x65CB2E` (Enter, day one), `0x679157` (`RunSupplyAndConvoyIterations`, day two) and `0x68213A` (the tick).
- **One draw a day.** `RunDailyEventPass` opens with `call Random` at `0x9C0A5E` (`RunDailyEventPass_ScopeSeedDraw`, rva `0x5C0A5E`), above every branch. The result goes to the stack scope's random_state, its copy and the seed (`[ebp-0x68]`, `[ebp-0x64]`, `[ebp-0x44]`, the scope at `ebp-0x70`). So each entry day takes one draw there and no other from the event pass.
- **The candidate lists are empty.** `CCountry_Reset` (`0x4D2B60`) frees every node of `CCountry +0x8` and zeroes `+0x8/+0xC/+0x10` at `0x4D2E36`-`0x4D2E58` (`CCountry_Reset_ClearEventCandidates`, rva `0xD2E36`); EBX is the country, ESI zero. It runs in the constructor and over every country in `CGameState::ResetSession` (`0x67BDFC`). **This corrects the record's "only writer"**: `RebuildCountryEventCandidates` (`0x9C0050`) is the only *filler*.
  - The fillers' callers, same byte scan: `RebuildCountryEventCandidates` from `0x68255B` and `0x683CE1`; `RebuildEventCandidatesAndDailyCaches` from `0x64C296` (`CInGameIdler::StartGame`, under `lobby_reopened`) and `0x6D8658` (`CReopenLobby::Execute`, made only by the hot-join handler at `0x6470D0`); `RunMonthlyPass` from `0x6791CE` and `0x6821C1`; `RunSupplyAndConvoyIterations` from `0x65CC64` and `0x41E0A2` (`ApplyCustomGameSettings`).
  - So in an ordinary single-player new game nothing fills a list between the reset and the entry's own monthly pass. `likely` for "every path into a new game passes a reset": the first game of a process has the constructor's, later ones `ResetGameStateToStartDate`'s; the lobby's paths were not all walked.
- **Day, month, hour.** The tail of `RunSupplyAndConvoyIterations` is `call RunDailyPass` (`0x679157`), `call RunMonthlyPass` (`0x6791CE`), `call RunHourlyPass` (`0x679245`), with only the inlined accessor between them (`RunSupplyAndConvoyIterations_SecondDay`, rva `0x279157`). The monthly pass rebuilds the candidates at `0x683CE1`, under `+0xD9D` clear (`0x683C69`). So January's candidates are those whose trigger held after the two days and before any queued command ran (section 8). No daily pass follows in the entry; they are first asked at the first day's turn of play.

**on_actions reachable from a day are not gated.** `confirmed` for the absence of a gate.
- `on_surrender`: `CCountry_Surrender`, from `RunCountryDailyPass` at `0x4DBE1D`; `FireEvent` at `0x4E915F`.
- `on_encirclement`: `RunDailyProvincePass`; `FireEvent` at `0x49F122`.
- Both go straight to `FindOnAction` / `OnAction_PickEvent` / `FireEvent`. By the record's reading of `FireEvent`, the `immediate` block runs at once, an AI country's option is posted as a `CSelectEventOptionCommand` (queued, section 8), and the local player's country gets a `CEventWindow`. `CCountry_Capitulate` runs at once.
- *Measured*, already in `FINDINGS-laterstart.md` section 16: at 1939.9.1 China is made Japan's puppet on the first entry day.
- `PerformCoup`'s two on_actions come only from `CPerformCoupCommand::Execute`, so not in the entry.

**No AI pass runs while a new game is entered.** `confirmed`.
- `ProcessAI` (`0x8894E0`) has four direct callers: `0x64C349` (`CInGameIdler::StartGame`), `0x6561D1` (`Update`'s once-a-process multiplayer kick), `0x66196F` (Enter) and `0x68F15A` (the `ProcessAIFunctor` body, launched by `CGameState::RunAIPass`, whose one caller is `Update` at `0x656278`).
- Enter's loop is under `cmp byte [state+0xD9C], 0; je 0x661976` at `0x661935` (`Enter_ProcessAIOnLoadOnly`, rva `0x261935`): a loaded game only, and not in multiplayer (`0x661959`).
- `PostExecuteDecisionCommand` (`0x998A00`) has three callers (`0x89DFEC` `ExecuteDiploDecisions`, `0x89D95D` `DoWork`, `0x60F80E` the decision screen), all behind `ProcessAI` or a click. So no decision is taken and no minister ticks during the entry.
- The AI's first pass is the first frame's. What the entry days do call is `RunCountryDailyPass`'s own `BalanceProductionSliders` / `BalanceLendLeaseSliders`, whose commands wait on the queue.

## 8. Where the queue is drained: not in the entry (2026-11-21)

`confirmed` statically; not watched in a running game. This settles section 2.

- **The post only queues.** `CCurrentGameState_Post` sends the clone through `in_game_screen` slot 18 (`CInGameIdler::GetSession`, `[[idler+0x1790]+0x12C]`) to `+0x38` slot 6. In single player that session is the one `CGameSetup_StartGame` makes at `0x70EBDB`-`0x70ECB6`: pushes `0, 0, 0, 0x20, 0x29A, 2, 'NoAdress', 'Launch'` to the constructor `0xA887A0`, the same shape as `'InitialSession'` at `0x62F305`, so mode 2. Its channel is `LoopbackCommandChannel`, whose `Post` (`0xB3C0A0`) serialises into the concurrent queue and executes nothing (the record's reading; its call list was looked over, not re-read).
- **`Execute` is called in `Session::PumpCommands` (`0xA89600`) alone**, at `0xA89940` (the record's reading). The pump has a re-entrancy guard, read here: `cmp byte [session+0x234], 0; jne` at `0xA897C3` leaves before the pending list is taken, and `+0x234` is set to 1 around each `Execute` (`0xA8985C`).
- **Its callers.** An E8/E9 rel32 byte scan of the whole of `.text` (alignment independent; positive control: it finds the 23 the record counts, and no `jmp`) gives 23 calls in 13 functions:

  | calls | function |
  | --- | --- |
  | `0x64FBD7`, `0x64FBEE` | `0x64F850`, `CInGameIdler_PumpSessions` (new) |
  | `0x654387`, `0x6545C5`, `0x654824` | `ProcessSessionEndRequests` |
  | `0x608B17`, `0x608B2E` | `CBackEndIdler::Update` |
  | `0x69BED0`, `0x69BEE7` | `CNudgeIdler` slot 1 (`0x69BE90`) |
  | `0x6EE14B`, `0x6EE162` | `CFrontEnd::Update` |
  | `0x70AEBC`, `0x70B536` | `CGameSetup::Update` |
  | `0x70D290` | `CGameSetup::OnBack` |
  | `0x6FF1BC` | `CMultiplayerMenuView::OnSessionInfo` |
  | `0xA8A666`, `0xA8A6B5`, `0xA8A860`, `0xA8A9B1` | `0xA8A3B0`, session.cpp `REQUESTING SYNCH` |
  | `0xAD2EE7` | `0xAD2E90`, largefile.cpp, a slot at `.rdata 0x160299C` |
  | `0xB37984` | `0xB37530`, server.cpp, slot 2 of the mode 0 client channel `0x1607530` |
  | `0x7CC172` | `0x7CC0B0`, a callback pushed at `0x7CB24E` |
  | `0x7CDB2C` | `0x7CD6F0`, `HostEditBox` / `LobbySession` |

  None is in Enter (`0x65A2B0`-`0x662060`), `RunSupplyAndConvoyIterations`, `RunHourlyPass`/`RunDailyPass` (`0x682630`-`0x683078`) or `RunMonthlyPass`.
- **One level up, same scan.** `0x64F850` is called only from `0x655AEF`; `ProcessSessionEndRequests` only from `0x65676A`; `0xA8A3B0` from `0x6962DA` (the in-game lobby's connect, itself only from `UpdateTutorialAndAuxWindows`, itself only from `Update` at `0x655AF4`) and `0x6FFDFA` (`CMultiplayerMenuView_Connect`); `0x7CD6F0` from `0x7CB07B`. The rest are vftable slots or callbacks of front-end and multiplayer objects.
- **No slot 1 call in the span.** A linear decode of Enter from its entry (7361 instructions, no resume) finds no call through a register loaded from `[reg+4]` between `0x65A928` and `0x65DA2F`, the span holding the per-country set-up (`0x65B4F2`) and both days. Positive control: the same decode of `CEU3Application::Run` finds its slot 1 call at `0xA9139E`.
- **The first drain.** Enter is run by the run loop's screen swap (`0xA9140C`), outside any command. The first `CInGameIdler::Update` (`0x6559D0`) reaches `call 0x64F850` at `0x655AEF` with no test above it. `CInGameIdler_PumpSessions` (rva `0x24F850`, idler in ESI, bare `ret` at `0x64FC67`) joins every path at `0x64FBB1` and pumps application `+0x12C` with `0x1A857BF` = 0, then `+0x130` with it = 1. That comes before `AdvanceClock` (`0x656006`) and `RunAIPass` (`0x656278`).
- **So**: the `Laws()` posts, a peace-time revert posted on day one, the AI's slider commands of both days and an on_action's option all run in the first frame, in posting order (the pump walks its vector forward, `0xA89827` on), after both days, the month and the hour. A law command posted on the first entry day cannot run before the second.

**The residual, stated.** Two things rest on the record or on what a direct-call scan can see:
- that `Execute` has no call site but the pump's;
- that no callee of the entry passes reaches one of the thirteen bodies through a virtual call. The only such object alive in the entry is the `CInGameIdler` itself (the front end's views are deleted in `CFrontEnd::Leave` before Enter; a mode 2 session has no client channel).

The breakpoint that would show either wrong: a logging breakpoint on `CChangeLawCommand::Execute` (`0x54EF60`) while a new game is entered, read against a count of `RunDailyPass` (`0x682C20`) entries. Every hit should come after the second.

**Open**: the session's state on the first frame (`PumpCommands` switches on `[session+0x2C]` and its turn-stamp check at `0xA89CD7` was not read, so "the first frame" and not a later one is `likely`); a custom game, which fills the candidates before Enter; whether `CCountry_FillMinisterPosts` posts or applies directly.

Index: `disasm.py 0x682F60 0x118`, `0x9C0A40 0x240`, `0x4D2B60 0x300`, `0x679140 0x120`, `0x683C60`, `0x64F850 0x3c0`, `0x6559D0 0x140`, `0xA89600 0x360`, `0x661900 0x90`, `0x70EB80 0x200`.

## 9. The filling of posts writes the cabinet itself (2026-11-21)

`confirmed` statically. Fragment `threat-flag-and-post-filling.json`.

- **`CCountry_FillMinisterPosts` (VA `0x4F06D0`-`0x4F08E1`, read whole) posts nothing.** A chosen minister is stored at `0x4F08B0`: `mov edx, [post+0x4C]; mov ecx, [country+0x618]; mov [ecx+edx*4], eax`. Its only calls are the holder's slot 8 (`0x4F0725`) and, on the lazy path of the government-positions singleton, `operator new`, `0x45BD30`, `0x9C55F0` and free. There is no `CChangeMinisterCommand` constructor (`0x54E230`) and no session call. This holds for all nine callers (`findRefs --callers`: `ReleaseProvinces`, `SetUpCountryForNewGame`, `MakeVassal`, `CCountry_HoldElection`, `CCreateVassalCommand::Execute`, `CLiberateCountryCommand::Execute`, `CGovernmentEffect::Execute`, `CCoupEffect::Execute`, `CReleaseVassalEffect::Execute`), none of them daily.
- **The "CChangeMinisterCommands on the country's channel" are the AI's**: `CAIPoliticsMinister_FillVacantPosts` (rva `0x4A1D40`, the record's reading) news one per empty post and posts it. It runs under `ProcessAI`, which no new game's entry calls (section 7), so the first of those is posted in the first frame's AI pass and drained with the queue (section 8).
- **Where the filling sits in the entry**: `0x4D7538` in `SetUpCountryForNewGame`, called at `0x65B4F2`; after it the function calls only `CCountry_AllotCabinetSeats` (`0x4D753E`), applies the ruling-ideology fallback and returns (`ret 4` at `0x4D757A`). Then `RecountUnitTotals` (`0x65B4F7`) and `Enter_SetNewGameShares` (`0x65B505`). So the posts are filled before the shares and before the first entry day.
- **Why the shares do not count the filled ministers** (section 1's measurement): a minister acts through the country's modifier, and `RebuildStaticModifiers` (`0x4DDD80`, 23 direct callers) is called in Enter only at `0x65B2AC` (the set-up loop, before `SetUpCountryForNewGame`) and at `0x65C1A1` (the next per-country loop); inside `SetUpCountryForNewGame` the call at `0x4D7380` is at the `Laws` stretch, before the fill. So `GetConsumerGoodsNeeded` at `0x65B505` reads a modifier built without them, and they come in at `0x65C1A1`, before the first day. *Likely, not confirmed*, for "nothing between rebuilds it": the callees of `AllotCabinetSeats` and `RecountUnitTotals` were not walked, and `CCountry_AddTimedModifier` (which rebuilds) is reachable from the history threat spread later in the loop for some countries.
- **This agrees with section 6**: a landless country's IC is the head's `UpdateIC` figure, before the fill, and is never worked out again; "the money and officers of countries that do not exist count them over the two days" is the modifier from `0x65C1A1` on.

Index: `disasm.py 0x4F06D0 0x218`, `0x4D7520 0x80`, `0x65B4D0 0x50`; `findRefs --callers 0x4F06D0`, `0x4DDD80`.

## 10. The AI's pass before the first hour (read 2026-11-21)

*Read by the agent `ai-hour-zero`; fragment `ai-hour-zero-pass.json`. Addresses are VAs. Static reading, with measurements against `Germany1936_01_01_00.hoi3` and the seven `Ireland*_00.hoi3` bookmark start saves. Nothing was watched in a running game.*

**In one line.** A new game gets exactly one AI pass before its first hour: in the first frame after Enter, at the start date's hour 0, with the clock paused. Its commands are executed by the second frame's pump.

### 10.1 Where the pass is called from, and why it runs before the first tick

Already in the record: `CGameState::RunAIPass` (`0x683080`), called from `CInGameIdler::Update` at `0x656278`, the `ai_pass_done` latch, and the TBB fan-out of `ProcessAI`. New here, all `confirmed`:

- **The frame's order.** `CInGameIdler::Update` runs:
  1. `CInGameIdler_PumpSessions` at `0x655AEF`, unconditional; this executes queued commands.
  2. The clock at `0x656006`, behind `cmp byte [idler+0x12D8], 0; jne 0x65600B` at `0x655F4F` (`Update_ClockPauseGate`).
  3. Slot 57 at `0x656023`, `je 0x65644F` (`Update_AIPassGate`).
  4. The multiplayer kick, single player skipping it at `0x65603A`.
  5. `RunAIPass` at `0x656278`.
- **The pause gates only the clock.** Neither the pump nor the AI pass is behind it.
- **Slot 57** (`0x662FA0`, named `CInGameIdler::IsGameReady`) is false while `top_bar` (+0x1318) is null. Enter stores it once, at `0x65D73C`, after the two days. In single player it is then true on every frame.
- **The latch is clear on the first frame.**
  - New game: the entry's own `RunHourlyPass` (the tail of `RunSupplyAndConvoyIterations`) sets it at `0x6829E4` and clears it at `0x682B1D`.
  - Load: no hourly pass runs while entering, but `CGameState::ResetSession` clears it at `0x67C5DF`, as the constructor does at `0x67D480`. This corrects the record's "a byte-exact sweep finds no other clear".
- **Every game comes up paused.** `mov byte [idler+0x12D8], 1` at `0x65C737` in Enter sits before the new-game/load branch (`0x65C7FC`), and no forward jump passes over it. So `AdvanceClock` posts no `CHourlyTickCommand` in the first frame.

**New game against load.**

| | passes before the first hour | where |
| --- | --- | --- |
| new game | one | the first frame's `RunAIPass`; main thread plus TBB workers, countries racing |
| load | two, both at the save's hour | Enter's serial loop at `0x66196F` (list order, main thread; section 7), then the first frame's |

`CStartGame`/`CInGameIdler::StartGame` (a third `ProcessAI` caller) is posted only by the in-game lobby's start button, so it is not part of a single-player start (the record's reading).

### 10.2 When the ministers are made, and their countdowns

- **Made in the idler's constructor.** `confirmed`. `CGameState::StartAI` (`0x683140`) has one caller, `0x64921B` in the `CInGameIdler` constructor, with no jump over it. So the CEU3AIs and ministers exist before Enter, for a new game and a load alike. Nothing of them is saved.
- **Who gets a CEU3AI.** `confirmed`, at `0x683223`-`0x68329C`: a country nobody plays (`played_countries_array[i]` null) gets one where this machine may post (session +0x34); any other country only if it is the local player's (`+0xC34`); with a scenario set, only countries on its list. In single player that is every country, the played one included.
- **The countdown draws.** From the record: `CEU3AI::CreateMinisters` makes foreign, production, espionage, tech, politics in that order. Each `Enable` sets `countdown = MT19937Next(state+0x124) % 3 + 1`, the espionage minister's `% 10 + 1`. The played country gets only delegated ministries.
- **The generator.** From the record (`FINDINGS-liveread.md`, section 106): the AI's generator at `CGameState +0x124`, seeded once per process in the `CGameState` constructor with the whole seconds since launch. Not reseeded for a new game: of `MT19937Seed`'s 16 callers none is in `ResetSession`. A second game in one process continues the stream.
- **A new game draws as a load does.** *Measured.* With seed 5 (the seed of the maintainer's recordings), `---` first, then the list, the played country drawing nothing:
  - Tech ministers in the hour-0 class (list index % 24 == 21: VIC 21, OMN 45, TIB 69, BRA 93) have countdowns 1, 2, 3, 2.
  - In the eight start saves the only leadership shares ever moved off `0.25 x 4` are Vichy's, in all four saves where Vichy exists (1941.6.22, 1941.12.11, 1943.2.1, 1944.6.20). Oman's, Tibet's and Brazil's are never moved.
  - New Zealand's politics minister (index 79, hour (79 + 17) % 24 = 0) has countdown 1.
  - Not skipping the played country gives Vichy 3 and New Zealand 2, which does not fit.
  - Only seeds 5 and 8 of 1..12 fit both.
- **Countdown semantics.** `confirmed`. `CAIAgent::Update` (`0x89CA90`) is `dec [+0x30]; jne; call slot 10`. A countdown of n first calls `DoWork` in the n-th pass in which `ProcessAI` reaches the minister loop.
  - A country owning no province and not in exile returns before the loop, so its ministers do not count down.
  - A country whose `theatres_dirty` is set runs nothing that pass. The entry's hourly pass has built every country's theatres and cleared it.
- **Hour-0 trade.** `confirmed`. `RunHourlyAITrade` tests `in_game` at `0x4DC6E5`, before its two AI-generator draws. `in_game` is set at `0x65D126`, after the entry's hour. So the entry's hour-0 trade slice (`---`, REB and the next two) draws nothing and trades nothing. The first trade is the first played hour's slice.
- **No AI-generator draw in the entry.** *Likely.* The scripts the entry calls (`Laws`, `BalanceProductionSliders`) contain no `GetAIRand` or `math.random`. Not every callee of the two days was walked.

### 10.3 Which ministers act in the hour-0 pass

`ProcessAI` ticks the ministers in creation order, before any unit agent (the record's `ProcessAI_TickMinisters`). A minister works at hour 0 only if its countdown was drawn 1 **and** `(id + K) % 24 == 0`. `id` is the country-list index (`---` 0, REB 1, GER 2, ...). After its first `DoWork` each re-arms the countdown to 1 and works once a day at its hour.

| minister | K | acts at hour 0 if id % 24 == | chance | what it does then |
| --- | --- | --- | --- | --- |
| foreign | 13 | never | 0 | first `DoWork` only clears the skip-once byte (`0x89D621`-`0x89D64A`, before the hour test); first real work at its own hour, if that pass comes after the skip |
| production | 5 | 19 | 1/3 | `UpdateSubUnitCounts`, desperation (first time), Lua `ProductionMinister_Tick`: builds and queue only |
| espionage | 1 | 23 | 1/10 | Lua `IntelligenceMinister_Tick` |
| tech | 3 | 21 | 1/3 | the re-plan, then Lua `TechMinister_Tick`: the leadership shares (`CChangeLeadershipCommand`) and research |
| politics | 17 | 7 | 1/3 | `CAIPoliticsMinister_FillVacantPosts` where the 0-based day of the month % 7 == 0, then Lua `PoliticsMinister_Tick` |

- **The IC shares are not a minister's.** The production minister's tick posts no share command. `CChangeInvestmentCommand` is posted only by the Lua `BalanceProductionSliders`, which `RunCountryDailyPass` calls on both entry days (`FINDINGS-ministers.md` B.2).
  - Those commands sit on the queue and run in the first frame's pump (section 8). Both days' computations start from `Enter_SetNewGameShares`' values; the second day's command is the one that stands.
  - This answers "When the AI production minister first sets the shares" in *What was not settled*.
- **No daily leadership call.** `GetThreadLuaState` has exactly two call sites in `RunCountryDailyPass` (`0x4DC1BA`, `0x4DC29C`), both past the start of the slider block (`0x4DBEA8`). Which Lua call each serves was not read. `FINDINGS-luahost.md`'s "daily leadership pass" is loose.
- **A minister drawn 2 or 3** (espionage up to 10) first reaches `DoWork` in hour 1 or 2 (up to 9). It works that first day at its own hour only if the hour is not earlier, else the next day.
- **The played country.** `ProcessAI` runs for it too; only its delegated ministers exist.
- **Order of countries.** From the record: the first six on the main thread in list order, the rest on TBB workers in racing order.

### 10.4 The draws of that pass

Engine draws on the AI's generator:
- Politics, in `PoliticsMinister_Tick`: one to four `CCurrentGameState.GetAIRand()`, stopping at the first hit: `% 7 == 0` `Mobilization`; `% 10 == 0` `Laws`; `% 11 == 0` `OfficeManagement`; `% 12 == 0` `Puppets` and `Liberation`.
- Production: one `GetAIRand() % 7` at the end of `ProductionMinister_Tick`.
- Espionage: one `GetAIRand() % 9` at the head of `IntelligenceMinister_Tick`.
- The generator has no lock, so the order between countries follows the threads.

Lua `math.random`: from the record, it is the C runtime's per-thread `rand()`, seeded 1, never reseeded, one Lua state per OS thread. Used by the tech script's research picks, the production script's building picks and the intelligence script's missions. On a worker whose Lua state is fresh it starts 41, 18467, 6334, ...

**New Zealand.** *Inferred, a consistency check only.* With seed 5 and Ireland played, the stream after the 505 minister draws runs: 505-508 no branch (remainders 2, 1, 7, 11); 509-511 `OfficeManagement` (6, 3, then `% 11 == 0`). Three politics ministers work at hour 0 in the 1941 bookmarks: France's (7), Switzerland's (31) and New Zealand's (79). All three own land; Pakistan (55) owns none. New Zealand gets `OfficeManagement` if it is the second of the three to draw and nothing else draws before them. The static reading cannot say which thread comes first.

### 10.5 Are the hour-0 commands executed before the first tick?

Yes. `confirmed` for the order, with the residual stated in section 8.
- The first frame's pump runs the entry's queue; the clock is skipped (paused); the AI pass posts.
- The second frame's pump executes those posts.
- A tick can only be posted by `AdvanceClock` after an unpause, which is later in a frame than that frame's pump.
- So a start save taken on the first screen from the second frame on holds the hour-0 pass's results. Vichy's leadership shares in the four saves are that.
- The pause changes nothing but the clock. While the game stands paused the latch stays set and no further pass runs.
- *Inferred edge case:* if the player unpauses inside the very first frame before `0x655F4F`, the first tick is posted ahead of the AI's commands and runs before them in the second frame.

### 10.6 Hardcoded or mod-able

The hour offsets (1, 3, 5, 13, 17), the `% 3 + 1` and `% 10 + 1` countdowns, the skip-once, the latch, the paused start and the pump/clock/AI frame order are all hardcoded in the executable. The politics `% 7/10/11/12` chain, the `% 7` and `% 9` draws and every `math.random` are in the install's `tfh/script/ai_*.lua`, so mod-able. The country index comes from `common/countries.txt` order.

### 10.7 What is not established

- That a new game's seed is "the whole seconds since launch". It is 5 on the maintainer's machine, by the fit and by section 106's recordings. Another machine or a slow start gives another seed, and so other countdowns.
- Which thread draws first in the hour-0 pass, and therefore which of several politics ministers gets which draws.
- Whether anything in the two entry days draws on the AI's generator (likely nothing).
- The session's turn-stamp check in `PumpCommands` (section 8's open item), on which "the second frame, not a later one" rests.
- The unit side of the hour-0 pass (`theatres_changed`, the first-pass recall) was taken from the record's `ProcessAI` entry, not re-read.
- Multiplayer: slot 57's lobby arm, the once-a-process kick and `StartAI`'s cannot-post arm were read only as far as showing single player does not take them.
- No running-game check was made. The probe would be a count of `ProcessAI` entries and a logging breakpoint on `CChangeLeadershipCommand::Execute` (rva `0x1575B0`) while a new game is entered at a 1941 bookmark as Ireland: one pass, and Vichy's command executed in the second frame.
- Three records are contradicted here in prose and were left as they are: `CGameState::RunAIPass` and the `ai_pass_done` field say "no other clear" of the latch; `CGameState::StartAI` says "walks every country"; `FINDINGS-luahost.md` section 1 names a "daily leadership pass".

Index: `disasm.py 0x655AEF 0x7a0`, `0x662FA0 0xa0`, `0x683080 0xb0`, `0x6831FD 0x110`, `0x89CA90 0x40`, `0x89D600 0x90`, `0x4DC66B 0x130`, `0x65A2B0 0x7db0` (Enter, linear); `findRefs --callers 0x683140`, `0xAA2BF0`, `0x8EACA0`; `fieldchain --field 0xC68`, `0x12D8`, `0x1318`.

## What was not settled

- ~~Where the session drains the command queue, read off the bytes.~~ Section 8.
- What runs `Laws()` more than once (`FINDINGS-government.md` E.9).
- (Settled 2026-11-21, section 9: the engine's filler writes the cabinet itself and posts nothing; the commands are the AI's.) Whether `CCountry_FillMinisterPosts`'s `CChangeMinisterCommand`s ("on the country's channel") also wait on the queue:
  the shares and Brazil say the filled ministers are absent at set-up; the money and officers of countries that do not
  exist count them over the two days.
- ~~When the AI production minister first sets the shares of AI countries (before hour 0, by the save).~~ Section 10.3: it never does - the IC shares are the daily pass's `BalanceProductionSliders` on the two entry days.

Index: `findRefs --callers 0x4FA020`; `disasm.py 0x65B4D4`, `0x52C80A`, `0x52CBE0`, `0x4D7346`; the decompile of
`0x4D6230`. Fragment: `fragments/merged/startsave-shares-laws.json`.
