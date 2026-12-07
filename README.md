# Tanks & Bots: Boss Hunt

**A released Roblox multiplayer combat game developed through AI-assisted software engineering.**

[Play the game on Roblox](https://www.roblox.com/games/120799643826794)

Tanks & Bots: Boss Hunt is a Roblox game featuring five upgradeable tanks, five collectible robot types, five exploration regions, and cooperative boss battles for up to four players.

I led the game's planning, system requirements, balance decisions, testing coordination, and release process, using OpenAI Codex and other AI tools to assist with implementation, automated testing, and asset creation.

## Technical Highlights

- **Server-authoritative combat** — The server validates projectile collisions, damage and skill activation.
- **Persistent player progression** — DataStore-backed profiles preserve inventory across sessions. Session leases, profile validation and write verification help recover from certain save failures.
- **Multiplayer boss encounters** — Each party fights in its own arena within the server. Applied damage determines accessory eligibility, and stored receipts prevent repeat payouts for the same room.
- **Verification and debugging** — Mock DataStore fault injection, Roblox Studio tests and private online playtests covered different failure modes.

**Tech Stack**  
Luau · Roblox Studio · Roblox DataStoreService · Client–Server Architecture · AI-Assisted Development

## Why I built it

Watching YouTubers play Roblox made me want to build a game of my own as a software student. I wanted to find out how far I could take an idea with AI development tools when I supplied the rules, played the builds and decided what needed to change.

I linked tank combat and robot management through one progression loop. Coins earned in the field can improve a robot that later joins a boss fight or earns income on dispatch. That raised two practical questions. Which machine decides what a hit is worth? If a server stops while paying a party, how does the next server know who is still owed a reward?

## Architecture

LocalScripts handle player input and feedback. Server Scripts run combat, rooms and saving. Shared Luau modules provide configuration and calculations. [Architecture and dependencies](docs/architecture.md)

| Follow a player action | What happens in the release | Read the code |
|---|---|---|
| Fire at a nearby monster | The client sends firing intent. The server checks tank state and reload time, resolves contact, and applies damage to the actor it hit. | [TankController](src/server/TankController.luau) · [MonsterCombat](src/server/MonsterCombat.luau) |
| Choose a robot for work | Each crafted robot gets its own ID. Its level, stars, display slot and assignment determine what it can do. Offline dispatch accrual is capped at four hours. | [RobotInventory](src/server/RobotInventory.luau) · [DispatchCalculator](src/shared/Utilities/DispatchCalculator.luau) |
| Finish a boss room | The server freezes the starting party size, tracks applied damage, divides coins and chooses the accessory recipient. The journal records the outcome before profile rewards are applied. | [BossEncounter](src/server/BossEncounter.luau) · [BossRewards](src/server/BossRewards.luau) · [Reward lifecycle](docs/boss-reward-system.md) |
| Return after leaving | Session leases control who can write a profile. A save marker helps resolve a lost acknowledgement. A room receipt lets the server recognize an already-applied reward. | [PlayerProfileStore](src/server/PlayerProfileStore.luau) · [DataStore reliability](docs/datastore-reliability.md) |

## Two bugs that shaped the design

| | A shell starts inside a monster's hitbox | A save succeeds and its reply is lost |
|---|---|---|
| **Problem** | The hit effect played, yet the intended monster kept all 200 HP. | On exit, the server could receive an error after the store had already saved the profile and released its lease. |
| **Root Cause** | A swept sphere can miss a shape it already overlaps at its starting point. | Committing the update and receiving its acknowledgement are separate events. A timeout alone cannot tell the caller which occurred. |
| **Solution** | Check the starting sphere for eligible hitboxes and intervening cover, then sweep the remaining path. | Commit a session token and sequence with the snapshot. A retry can recognize that write. If the result is still uncertain, verify the marker with an uncached read. |
| **Verification** | In the recorded Studio run, shots at zero and 0.4 studs each reduced HP from 200 to 100 once. A target behind a wall stayed at 200. [Combat case study](docs/combat-system.md) · [Collision evidence](tests/projectile-contact.md) | With a lost reply, the mock B03 case recovered the expected 1,270 coins. When verification was also unavailable, B04 kept the result unknown. [Storage case study](docs/datastore-reliability.md) |

## Verification

Studio tests exercised collisions and local multiplayer. Injected storage faults covered damaged profiles, failed writes and reward retries. In a private, single-player online check of the release revision, a Desert kill awarded 140 coins and the player's Scout was present after reconnecting. Live multiplayer reward distribution, mobile play and online payouts in the other four fields remained open in the release record. [Test environments, code and recorded results](tests/README.md)

## My contribution and use of AI

**My role.** I defined the concept, requirements and rules for tanks, robots and monsters. I set growth and economy targets, directed Codex and reviewed the resulting builds. During playtesting I found that higher fields felt insufficiently rewarding. I chose the balance change and decided which revision to release.

**AI tools.** Codex assisted with the main Luau implementation, code analysis, fixes and test automation. Other AI tools also assisted with design work and some 3D assets. The project notes distinguish my playtest observations from checks performed by a harness. [Development and release history](docs/development-process.md)

## Repository scope

The portfolio includes **38 Luau files** extracted from the November 28, 2026 release, *Growth Economy Revision 1*. Of these, 36 match the release source byte for byte. Two public copies substitute a DataStore name. The full place and external assets are excluded, so a clone cannot run the entire game. [Source map and hashes](docs/source-map.md) · [Isolated test setup](tests/README.md)
