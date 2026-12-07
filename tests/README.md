# Testing the game systems

The release includes a small Studio unit runner. Start with the boss suite below to inspect the game rules without the map, a player account or a networked DataStore. The other fixtures came from earlier development checkpoints. The results on this page come from the original QA records. Portfolio preparation used static source and record checks. No new Studio or online test was run.

## Run the boss suite in an empty local place

1. Install Roblox Studio, create a local Baseplate and open **Explorer**, **Output** and the **Command Bar**. Stay in Edit mode. The test uses table-backed stores and works with Studio API Services access off.
2. Create the following objects in Explorer. Each file in the table represents a **ModuleScript** named after its filename without `.luau`. Paste the corresponding source into each object. Create intermediate folders as needed.

| Studio parent | ModuleScripts or objects to create |
|---|---|
| `ServerScriptService` (from `src/server/`) | `BossEncounter`, `BossRewards`, `DamageService`, `RobotVFXSignal`, `BossOutcomeStore`, `PlayerProfileStore`, `PlayerProfileValidation` |
| `ReplicatedStorage/Shared/Config` (from `src/shared/Config/`) | `BossConfig`, `TankConfig`, `RobotConfig`, `AccessoryConfig`, `ZoneConfig`, `EnemyConfig`, `EconomyConfig`, `GachaConfig`, `DispatchConfig` |
| `ReplicatedStorage/Shared/Utilities` (from `src/shared/Utilities/`) | `DispatchCalculator`, `StatCalculator` |
| `ReplicatedStorage` | The `AccessoryConfig` and `ZoneConfig` forwarding modules from `src/shared/aliases/`. Keep both here as well as their implementations under `Shared/Config`. |
| `ReplicatedStorage/TankRobotNet` | A **RemoteEvent** named `RobotFX`. The damage module imports a presentation helper that looks it up when loaded. |
| `ServerStorage/UnitTest` | [RunUnitTest](release/RunUnitTest.luau) |
| `ServerStorage/UnitTest/Cases` | [BossPhase5_Test](release/Cases/BossPhase5_Test.luau) |

3. Run this command in the Studio Command Bar. The suite reports individual assertions in Output and writes a JSON summary to the local Workspace attribute `Phase5UnitResults`.

```luau
local totals = require(game.ServerStorage.UnitTest.RunUnitTest)("BossPhase5")
assert(totals.run == 38 and totals.failed == 0, "Inspect the case output")
```

The two test ModuleScripts are byte-for-byte extracts from Growth Economy Revision 1. The suite checks five regions with one to four participants, damage capping and duplicate hits, qualification and leaver rules, and profile recovery after an in-memory write fails. The Data Safety checkpoint recorded 38 passing cases. The command checks that all 38 cases were discovered.

## What the historical checks establish

| Question | Original fixture or record | Environment and observed outcome |
|---|---|---|
| Can a failed save be retried safely? | [Profile scenarios](data-safety/profile-scenarios.luau), D03, D04 and B02–B04 | Studio Edit with an injected store. Two failures before commit recovered on the third call. A lost acknowledgement after commit produced two calls and one committed version. A failed verification read left the final status unknown. |
| Could damaged inventory be overwritten at the next save? | [Profile structure](data-safety/profile-structure.luau) and profile scenario D14b | Malformed persisted data blocked lease acquisition and profile import. Two joins with autosave, leave and shutdown preserved the seeded balance and damaged value. The structure suite recorded 32/32 passes. |
| Can repeated settlement pay the same boss reward twice? | [Journal cases](data-safety/boss_journal_cases.luau) and the release boss suite | Seven mock journal cases passed. They cover a lost acknowledgement, two settlement calls, a retry during shutdown and failure to establish a terminal result. Profile scenarios D07–D08 exercised pending recovery and repeat application. |
| What survives robot growth and dispatch? | Profile scenarios D09–D11, R01–R02 | A fused robot kept its identity and star, and the material stayed consumed after simulated reconnect. Injecting four and twelve hours into the same Scout dispatch yielded the same capped credit. A second settlement paid zero and preserved the fractional remainder. The complete profile scenario suite recorded 32/32 passes. |
| Does a shell starting inside a hitbox hit once? | [Point-contact observations](projectile-contact.md) | In local Studio Play Solo, one close shot changed normal enemy HP from 200 to 100 once. In the wall, rear and lateral-miss cases HP stayed at 200. |
| Can clients share and leave a room? | [Local multiplayer driver](local-multiplayer/multiplayer-driver.server.luau), [client observer](local-multiplayer/multiplayer-observer.client.luau), [metrics](local-multiplayer/multiplayer-metrics.luau) | Earlier Studio local-server runs used two and four separate clients with five followers each. In the two-client run a spectator disconnected. In the four-client run a spectator left while the host stayed active. The server reported zero rooms after cleanup in both. |

The original Data Safety evidence files were `profile-scenarios-results.json`, `profile-structure-results.json`, `boss_journal_cases-results.json` and `existing-boss-regression.json`. The local multiplayer observations were recorded in `multiplayer-2.json` and `multiplayer-4.json`. The table gives selected results without account identifiers or raw session logs. Fixture player numbers and lease strings in the Luau files are generated or fixed in-memory test values.

## Replay conditions for the historical fixtures

**Data Safety.** These are temporary ModuleScripts for the Command Bar in Studio Edit. Use a disposable, unpublished copy of the full game with no players and API Services access off. The full suite needs the original server inventory, economy, progression and tutorial modules and their configuration. The scenario harness also reads the `PlayerData` Script source and supplies fake players, a clock and a DataStore adapter. The journal harness reads the settlement and shutdown blocks from `BossRooms` and supplies a deterministic scheduler. Both operations need Studio edit-time source access. These fixtures are unsuitable as ordinary game Scripts.

Create a `QA` folder in `ServerStorage` and paste the three `data-safety/` files into ModuleScripts named `profile-structure`, `profile-scenarios` and `boss_journal_cases`. For `profile-scenarios`, use the portfolio copy of `PlayerData` in this disposable place so its store name matches the fixture's adapter. Invoke one module at a time in the Command Bar, replacing the module name as needed. Inspect each result row.

```luau
local rows = require(game.ServerStorage.QA["profile-structure"])()
for _, row in rows do
    assert(row.passed, row.id .. " — " .. tostring(row.observed))
end
print(#rows, "cases passed")
```

The mock adapter's expected store name in `profile-scenarios.luau` was replaced with `PortfolioProfiles` to match the public source. Its only backend is an in-memory table. The other two Data Safety fixtures retain their original bytes. The release retains the checked profile, validation, profile-store and outcome-store module bodies, and the two source blocks expected by the journal fixture are present. The later release changed robot/economy configuration, so historical numeric results and elapsed times belong to their original build.

**Local multiplayer.** The three original scripts depend on the playable world, personal bases, combat remotes, boss arenas and follower assets. With an authorized, unpublished local copy of that full place (`game.GameId == 0`), install the metrics as a ModuleScript named `QA7Metrics` directly under `ReplicatedStorage`, the driver as a Script under `ServerScriptService`, and the observer as a LocalScript under `StarterPlayer/StarterPlayerScripts`. In Studio Edit, the original entry point was `game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(4, "4")`. The two-client run uses `(2, "2")`. The driver seeds temporary inventories, moves the clients to test positions and deliberately disconnects one local client in the two-player case. Discard the scratch place after the run. These scripts retain their original bytes and do not ship in the game's active runtime.

**Online evidence.** The private online QA report recorded the owner's confirmation that boss rewards and owned robots survived a reconnect. The Growth Economy publication record separately documents one Windows Roblox Player session, a 140-coin solo Desert field reward, and the retained robot inventory and assignments on reconnect. The Growth Economy Studio workshop check used local handlers and simulated participants for the split. Online multi-account reward isolation, replay of one receipt across live accounts, live fault injection and sustained physical-device performance remain outside this evidence.
