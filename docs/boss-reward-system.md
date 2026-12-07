# From a boss hit to a saved reward

A room can start with one to four players. A tank may be destroyed, a player may disconnect and the server may stop after saving only the first participant. The game keeps the starting roster, the damage actually applied and the outcome that reached persistent storage as separate records.

## Who can fight and who earns what

`start` in `BossRooms` checks the host, party size, tanks, readiness and individual cooldowns. The encounter's `Start` method fixes the starting roster and boss HP. For a regular fight the server then prepares an `ACTIVE` journal record and checkpoints a pending room reference for each starter. During combat, `Hit` checks the room, active membership and deadline, rejects a repeated hit ID when supplied, and adds the applied damage to the attacker's ledger. Spectators can retain earlier contributions. A player who leaves becomes ineligible for rewards. [Room orchestration](../src/server/BossRooms.luau) · [Encounter state and damage ledger](../src/server/BossEncounter.luau)

On success, `BossRewards.Build` divides the zone coin pool by the **starting** party size and rounds down. Each remaining starter receives that share and a personal cooldown. Leaving a four-player Grassland fight with three remaining starters yields 200 coins each from the 800-coin pool. The missing share stays unawarded.

The accessory draw has a separate threshold. Remaining players who dealt at least 10% of maximum boss HP enter an equal-chance draw. One winner gets the accessory. Other eligible players get one fragment of the same zone and rarity. A participant below the threshold can still earn coins. A failed encounter grants no reward or cooldown. [Reward construction](../src/server/BossRewards.luau)

## Where the result becomes durable

| Step | What the server records | Why the order matters |
|---|---|---|
| 1. Freeze | `BossRooms.settle` sets its resolving flag and builds the reward plan before yielding to combat teardown. | A retry uses the original draw, roster and contributions. |
| 2. Commit | `BossOutcomeStore.Complete` uses `UpdateAsync` to change the matching prepared room from `ACTIVE` to `TERMINAL`. An existing valid terminal plan wins. If the update throws, `Commit` tries an uncached read. | A stored plan can confirm an update whose reply was lost. An unresolved fight stays pending. |
| 3. Apply per player | `PlayerData.apply` calls `BossRewards.Apply`. The room receipt, coins, cooldown and any item or fragment go into the player's profile, and the pending room reference is cleared. The resulting state is checkpointed. | Reapplying an already receipted outcome cannot add the reward a second time. One player's interrupted save does not change another player's draw. |
| 4. Recover | On join and at later recovery intervals, `PlayerData.recover` checks pending rooms. A validated terminal plan can settle the profile. Unresolved references survive expiry and are checked less frequently. | If a crash left only an active record, the server has no durable winner or reward amount to reconstruct. |

The journal backend selects memory in Studio and DataStore in the running experience. The profile and room writes are separate operations. During an outage, the UI can report that the result is saved while an individual's profile still awaits confirmation. [Journal backend](../src/server/BossJournal.luau) · [Outcome store](../src/server/BossOutcomeStore.luau) · [Profile recovery](../src/server/PlayerData.luau)

## Evidence and limits

- **Mock storage.** Historical `boss_journal_cases` records report seven passing cases. J03 retained the same draw through a journal outage. J04 simulated a lost completion reply and unavailable profile acknowledgement. The recorded retry reused the committed plan. Separate profile scenarios resumed a payout interrupted between two players and recorded each player's share once.
- **Studio play.** Final online-QA documentation also records a local solo Grassland clear with positioning and aiming assistance. The recorded state showed 800 coins, one accessory, a 120-second cooldown, one receipt and no pending room. Historical two- and four-client Studio records cover spectating, leaving and cleanup.
- **Online play.** The project owner reported that a boss reward remained after rejoining. The report does not specify the amount, receipt count or whether that rejoin reached a different server. Independent online payouts for a party of four and forced production outages were outside the recorded checks.
