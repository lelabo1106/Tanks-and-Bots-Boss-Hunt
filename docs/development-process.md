# From playtests to release

The project owner defined the tank, robot and monster systems, set the combat and economy rules, and decided which revisions to ship. They directed Codex, reviewed the resulting behavior and played the game to identify problems. Codex assisted with Luau implementation, test automation and investigation. External AI tools also assisted with some assets.

## How the game evolved

1. **Combat and progression.** The early builds established driving, aiming, health, damage contribution and coins. Phase 2 expanded the tank progression to five tiers. Phase 3 added individual robots, crafting, companions and growth. The Phase 2 and Phase 3 reports describe those milestones. Their script backups belong to those earlier builds.
2. **Making failures reproducible.** On an intermediate build a shot at point-blank range could play its launch effect without reducing the target's health. A Studio Play harness held a tank and a monster at controlled positions, fired through the existing input path and recorded server-side health changes. The team could then compare close contact, a miss and a target behind a wall. The projectile contact record covers that earlier revision. [Combat system](combat-system.md)
3. **Balancing for players.** During playtesting, the owner reported that moving to a higher field did not feel sufficiently rewarding. The final growth-economy revision adjusted normal-monster coin rewards by field. The Studio worksheet records 20 coins in Grassland and 140 in Desert. A single-player private online check then observed the balance increase by 140 for a Desert kill. Online kills in the other four fields remained unverified at release.

## What the QA evidence establishes

In an earlier private online QA session, the owner reported defeating a boss, rejoining and finding the reward and owned robots still present. The report gives no exact reward amount, receipt count or before-and-after comparison of each robot's level and assignments. Those details matter when assessing duplicate payments or full profile recovery.

The final revision also had a local Studio Play Solo check with simulated participants for shared rewards. A private online session on the final revision recorded crafting a Scout and finding it in storage after reconnecting. Dispatch earnings overlapped the craft balance readings, so that session could not isolate the crafting charge. Real multiplayer reward distribution, physical mobile play and several higher-tier transactions remained open. The portfolio preparation did not rerun those sessions. [Tests and environments](../tests/README.md)

## Which build shipped

Roblox Studio recorded a successful private publication of **Master Phase 7 Growth Economy Revision 1** on November 28, 2026. The project record for the same day documents the Creator Dashboard change from private to public. The subsequent presentation update set the public title to **Tanks & Bots: Boss Hunt** and updated the artwork. The project used the same start place throughout these steps. [Roblox experience](https://www.roblox.com/games/120799643826794)

The local release file and the publication record have the same SHA-256.

```text
9d969214793f8fb262d7c296bfe4fcfd43cd5335a7720bcd7f2e2ee88d8021fb
```

The record names **Boss Online Animation Recovery Revision 1** as the preceding recovery copy. It does not give a numeric Roblox place version. The recorded release artifact supplies the code in this portfolio.

## Evidence used

The historical project records include the Phase 2 and Phase 3 reports, the Projectile Contact Studio Play measurements, the Phase 7 Final Online QA report, and the Growth Economy Studio checks and private and public publication records. The launch presentation summary ties the icon and thumbnail to the same start place. The original reports and captures contain internal development details and are summarized here.
