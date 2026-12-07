# Keeping a player profile recoverable

A player can earn coins, upgrade a tank and dispatch a robot in one session. The server captures these changes in one profile. A useful failure test is to interrupt the save *after* the backend accepts it. Retrying must preserve the progress, while a server that has lost ownership must stop writing.

## From a loadable profile to a safe checkpoint

An earlier build could load a version 3 profile whose robot section contained a string. The normal join checkpoint then saved the partially restored state, losing the original field. A separate fault test started at 1,000 coins, earned 270 and failed all three exit writes. The next session recovered only 1,000 coins. These cases motivated two different changes.

1. **Check before acquiring ownership.** `PlayerProfileStore.Acquire` runs inside DataStore `UpdateAsync`. It checks the envelope, the lease and the profile body before assigning a 180-second lease to the new session. `PlayerProfileValidation.Check` accepts supported versions 1–3, including the minimal version 1 seed. It checks stored sections against their expected shapes, including robot IDs, assignments and receipt data. A malformed existing profile blocks entry and retains its stored contents. [Store](../src/server/PlayerProfileStore.luau) · [Validation](../src/server/PlayerProfileValidation.luau)
2. **Capture under the session's save lock.** `PlayerData.saveCurrent` serializes checkpoints per player. Once capture succeeds, `writeLocked` reuses that snapshot, session token and sequence for its remaining attempts. `PlayerProfile.Capture` exports the version 3 profile with coins, tanks, robots, account extras, world progress and tutorial state. The store rejects writes by a superseded owner, older sequences and snapshots missing a previously present section. [Session lifecycle](../src/server/PlayerData.luau) · [Profile capture and import](../src/server/PlayerProfile.luau)
3. **Confirm the write.** The profile body and its `lastWrite` marker are committed together. A repeated write with the same marker can confirm the previous attempt, including a final write that already released the lease. When retrying still leaves the result uncertain, `storage.Verify` requests an uncached read. A matching marker confirms the saved checkpoint. If a later session has replaced the marker, the result can remain unknown. [Write and Verify](../src/server/PlayerProfileStore.luau)

The periodic checkpoint interval is 60 seconds. A changed balance can trigger one after 30 seconds, on a polling loop that wakes every 10 seconds. During a graceful exit the server can attempt the final snapshot up to six times, subject to its 27-second deadline. A hard stop before a durable checkpoint can still lose the latest earnings.

## Two stores for a boss payout

Each room has one outcome record. Each participant has a separate profile. The room must have a confirmed terminal plan before a player receives a payout. The player's reward, cooldown and receipt then share one profile checkpoint. If only some players have saved when the server stops, the others can recover from their pending room references. [Outcome commits](../src/server/BossOutcomeStore.luau) · [Boss reward and recovery sequence](boss-reward-system.md)

## What the historical checks established

| Evidence | Recorded result |
|---|---|
| Isolated Studio, injected storage faults | In `profile-scenarios`, D03b recovered 1,270 coins when the fourth final write succeeded. B02 recovered 1,000 when all six failed. B03 recovered 1,270 when the commit succeeded and only its reply was lost. |
| Damaged input | D14b attempted two sessions with a damaged robot section. The bad field and the original coin balance survived, and the record did not acquire a lease. The separate `profile-structure` suite recorded 32 passing structure cases. |
| Private online QA, ordinary sessions | Field rewards survived a normal rejoin. After a tank upgrade, a different server restored the remaining 20 coins and upgraded attack. The record documents a normal lease handoff. |

These results come from development QA records. The portfolio preparation did not rerun the suites. Backend outages, concurrent lease contention and lost replies were simulated. Online handoff evidence covers a normal exit. Long-lived receipt growth and an account losing progress between checkpoints remain operational limits.
