# Combat and projectile contact

At point-blank range, a player could fire a visible shell while the monster in front of the barrel kept all its health. The regression test therefore watched the **intended monster's health** alongside the server hit and client effects. In the pre-fix recording, a confirmation effect played and the reported hit belonged to a different target.

## From trigger to damage

The client sends fire intent. The server checks the active tank, input epoch and fire interval, then calculates the origin, direction and damage from server-side state. In a boss room, combat must be active and the driver cannot be a spectator. A clear muzzle starts a projectile. On each server heartbeat the shell sweeps a sphere along its flight segment, capped by its remaining range. The first obstruction stops it. [TankController — `attemptFire` and the heartbeat handler](../src/server/TankController.luau)

The server's `ValidatedShot` event carries the contacted part. `MonsterCombat` looks it up in its hitbox map before applying damage. It checks the driver, room and encounter deadline. For field monsters, `DamageService.FinalHit` rounds the resolved damage up and caps it at the target's remaining health. Bosses use the encounter's hit calculation. The resulting **applied** damage updates health and contribution, so a finishing hit can only earn credit for the health it removed. [MonsterCombat — `sameRoom` and `damageActor`](../src/server/MonsterCombat.luau) · [DamageService — `FinalHit`](../src/server/DamageService.luau)

## Why a shell could skip a nearby monster

A swept sphere can start inside a hitbox and miss the initial overlap. Moving the rendered muzzle forward would leave the missed space untested. The release controller checks three parts of the trajectory in order.

1. `initialContact` queries parts within the initial shell radius of 0.42 studs. It checks distance to each oriented box and considers live, queryable enemy hitboxes in the player's room whose centers are forward of or level with the origin. The closest eligible center wins, with encounter ID breaking equal-distance ties.
2. A solid block overlapping the origin takes precedence. Complex collidable parts get a sphere overlap test against their collision geometry, which allows a mesh doorway to remain open. A final spherecast toward the candidate center checks for intervening cover. If the initial sphere is clear, the controller checks the segment from origin to muzzle.
3. An immediate contact emits one server impact and returns before adding a flight entry. An in-flight impact removes its entry before emitting the hit. These two routes keep one shell from damaging the same target again on a later heartbeat. [TankController — `initialContact` and `attemptFire`](../src/server/TankController.luau)

## Manual skills

Mouse and touch input select a target on the client. `use` sends the skill ID and proposed target. The server checks request frequency, driver state, skill unlock, activation type and cooldown. Targeted skills also check target class, visibility and range. For example, Emergency Repair rejects a request at full health before starting its cooldown. [TankSkillControls — `use`](../src/client/TankSkillControls.luau) · [TankSkillService — `RequestManual`](../src/server/TankSkillService.luau) · [CombatService — `Validate` and `Strike`](../src/server/CombatService.luau)

## What was measured

The earlier Projectile Contact revision was tested in single-player Studio Play. The harness placed the tank, monster and cover, used the existing Fire Start/Stop path and observed server hits, target health changes and client effects. The release controller matches that revision's controller byte for byte.

| Recorded case | Intended target outcome |
|---|---|
| Steel, 0.4-stud offset before the fix | 200 → 200 HP. A shot was confirmed against a different target. |
| Steel, 0.4- and 0-stud offsets after the fix | 200 → 100 HP in each case. Each shot produced one health change. |
| Wall ahead, shared wall at origin, rear target, lateral miss | 200 → 200 HP in each case. |
| Boss, one close hit followed by one hit at 12 studs | 30,000 → 29,900 → 29,800 HP. Recorded contribution was 200. |

The record also includes an Apocalypse range-boundary check with a hit inside the limit and a stop without impact outside it. These are historical controlled measurements. Preparing the portfolio did not repeat multiplayer, device or live-server projectile testing. [Test evidence and execution conditions](../tests/README.md)
