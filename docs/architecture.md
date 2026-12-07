# How a player action reaches persistent state

The place file stores code on Roblox instances. The source map gives their original Explorer paths and classes. Files in `src/shared/aliases` belong directly under ReplicatedStorage. Two modules with the same name can represent a forwarding alias and its implementation. [Full instance map](source-map.md)

| Layer | Responsibility | Entry point |
|---|---|---|
| Client | The tank HUD sends input and plays feedback. The skill controls request actions and reflect the server's state. | [TankControls](../src/client/TankControls.luau) · [TankSkillControls](../src/client/TankSkillControls.luau) · [RobotSkillControls](../src/client/RobotSkillControls.luau) |
| Server runtime | Scripts receive events, advance simulations, manage party transitions and schedule saves. | [TankController](../src/server/TankController.luau) · [BossRooms](../src/server/BossRooms.luau) · [PlayerData](../src/server/PlayerData.luau) |
| Server rules | Modules track effective hits and room membership, price and apply rewards, validate profiles and acquire leases. | [MonsterCombat](../src/server/MonsterCombat.luau) (runtime adapter) · [BossRewards](../src/server/BossRewards.luau) · [PlayerProfileValidation](../src/server/PlayerProfileValidation.luau) |
| Shared rules | Configuration describes tanks, robots, bosses and field enemies. Calculation modules turn those values into damage or dispatch earnings. | [Configuration](../src/shared/Config) · [StatCalculator](../src/shared/Utilities/StatCalculator.luau) · [DispatchCalculator](../src/shared/Utilities/DispatchCalculator.luau) |

## A tank shot in a boss room

1. `TankControls` sends fire intent through the game's remote. `TankController` checks the active tank, input epoch and fire interval. An immediate obstruction or a flight impact produces a server-side `ValidatedShot` event.
2. `MonsterCombat` receives that event and resolves the hit part against its registered actors. For a boss it passes the requested damage to `BossEncounter.Hit`. The encounter counts damage actually applied to the boss and caps the contribution at the remaining HP.
3. When the encounter succeeds, `BossRooms` coordinates outcome persistence and delivery. A player's stored receipt makes a repeated delivery distinguishable from a new clear. A firing animation on a client cannot establish either a damage contribution or a reward. [Combat resolution](combat-system.md) · [Reward order and recovery](boss-reward-system.md)

## One robot from crafting to dispatch

`RobotInventory` creates a GUID per crafted individual. Two robots of the same kind may have different levels, stars, locks and assignments. `LevelUp` checks its tier cap and cost. `Fuse` validates the specific duplicate individuals to consume. `RobotCombatService` checks the robot's star count before exposing or applying a gated skill. [Inventory](../src/server/RobotInventory.luau) · [Skill service](../src/server/RobotCombatService.luau)

Display, following the tank and dispatch share slot capacity. A deployed robot retains its slot reservation. `DisplayAt` resolves what the stand shows from the assignment and driving state. A robot cannot follow and work a field simultaneously. Switching between those jobs requires recall. Transferring an active dispatch to a different unlocked field settles its earnings at the previous rate first.

`RobotAutoHunt` periodically calls `PayAutoHunt`. Dispatch uses a cursor, an accrued balance and a due time per assignment. `Accrue` advances the cursor, and `Pay` returns whole coins while carrying the fraction forward. On return, `Resume` settles the offline interval once per imported session with a 14,400-second cap. The rate calculation uses the dispatch coefficients in RobotConfig, so a change to a combat stat need not silently change the dispatch economy. [Scheduler](../src/server/RobotAutoHunt.luau) · [Calculator](../src/shared/Utilities/DispatchCalculator.luau) · [Dispatch settings](../src/shared/Config/DispatchConfig.luau)

## Running the selected sources

| Area | What these files still expect from the full place |
|---|---|
| Client and tank runtime | The TankRobotNet remotes, TankHUD instances and controls, tank models, drive configuration, PersonalBases, TankInventory, TankEconomy, presentation utilities and hull collision services. |
| Combat and boss rooms | The world map, monster actors and hitboxes, room facilities, visual and motion signals, spawning and collision modules, the economy and player session state. CombatService delegates spatial queries to the adapter bound by MonsterCombat. |
| Inventory and saves | Recipe and gacha services, WorldProgress, AccountExtras, TutorialState and economy services supply sections of the profile. PlayerProfileStore and BossOutcomeStore also accept a backend with the methods exercised by their respective tests. |
| Shared aliases and tests | Preserve the parent/child hierarchy used by `require`. The test guide lists the smaller set of Studio objects for the isolated boss tests and explains what requires the complete place. |

The export preserves original instance classes in the source map. It does not include a Studio project sync configuration, an operating DataStore, or the models needed to run the full game. [Test setup](../tests/README.md)
