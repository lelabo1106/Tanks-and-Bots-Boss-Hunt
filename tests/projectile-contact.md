# What a point-blank shell test measured

The Projectile Contact checkpoint recorded a local Studio Play Solo session with firing sent through the normal client path. The test held the tank and monster at a controlled separation and placed a wall for the obstruction cases. It compared the server's `ValidatedShot` notification with the target's authoritative health. A visual impact could appear even on the failing shot, so health change and event count were measured separately.

| Case from `point-contact-play.json` | Target HP before → after | Number of HP changes |
|---|---:|---:|
| Before the fix, 0.4-stud offset | 200 → 200 | 0 |
| After the fix, 0.4-stud offset | 200 → 100 | 1 |
| After the fix, zero offset | 200 → 100 | 1 |
| Wall at normal distance and in the close setup | 200 → 200 in each case | 0 in each |
| Rear target and lateral miss | 200 → 200 in each case | 0 in each |
| Unobstructed, 12-stud offset | 200 → 100 | 1 |
| Close boss shot | 30,000 → 29,900 | 1 |

The archived `point-contact.server.luau` probe from Comprehensive QA exposes a temporary remote for selecting a target, moving the fixture and reading measurements. Its `read()` function converts the muzzle position to hitbox-local coordinates. Its `TankController.ValidatedShot.Event` handler counts confirmed contacts. The repo omits this movable test fixture and raw encounter identifiers. The table comes from the later Projectile Contact run, which also tracked HP changes. The Projectile Contact controller source matches the one extracted from the final place after newline normalization.

To inspect the behavior in a disposable full local place, run Play Solo, use an isolated normal target, recall followers and fire one shot with the muzzle overlapping its hitbox. Record target HP immediately before and after the shot and count health changes. Repeat with a wall, a target behind the muzzle and an unobstructed forward target. This physics check requires the world, vehicle rig, hitbox models and input wiring from the full place. No Studio session was run while preparing these notes.
