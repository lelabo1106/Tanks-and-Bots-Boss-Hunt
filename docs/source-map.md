# Source map

The release table identifies each Luau file by its original Roblox instance and class. A Script runs on the server in the listed location, a LocalScript runs on the client, and a ModuleScript is loaded by its caller. The .luau extension in this source collection does not set an instance class in Studio.

**Release artifact.** Growth Economy Revision 1. Its complete place-file SHA-256 matches the digest recorded at publication on November 28, 2026.

`9d969214793f8fb262d7c296bfe4fcfd43cd5335a7720bcd7f2e2ee88d8021fb`

The extraction read the serialized Source property after resolving each instance name and parent in the place file. The last column hashes those original source bytes, including their line endings. ServerStorage contains earlier copies of some modules, including RobotCombatService. The server and client paths below select the release instances. The older Projectile Contact copy of TankController also matches the release byte for byte. The Growth Economy backup of EnemyConfig matches exactly. The RobotConfig backup matches as text after whitespace normalization. The files below come from the place in all three cases.

| Portfolio file | Roblox instance | Class | Release source SHA-256 |
|---|---|---|---|
| [src/client/RobotSkillControls.luau](../src/client/RobotSkillControls.luau) | `StarterPlayer/StarterPlayerScripts/RobotSkillControls` | LocalScript | `2ed406780297e57e121878f1cd2b73f33b92b16386fcc73aaecb6c14f421d1e8` |
| [src/client/TankControls.luau](../src/client/TankControls.luau) | `StarterGui/TankHUD/TankControls` | LocalScript | `e50c07f2d6f8c27fcee0b87134e0da2b50f452edc02d72ce354f5ad5f0ba74b1` |
| [src/client/TankSkillControls.luau](../src/client/TankSkillControls.luau) | `StarterPlayer/StarterPlayerScripts/TankSkillControls` | LocalScript | `30eb5e21955f928e622612c60333857d1a004ebc0a38c7fd01598401b7df6517` |
| [src/server/BossEncounter.luau](../src/server/BossEncounter.luau) | `ServerScriptService/BossEncounter` | ModuleScript | `237caf494d47ed249bd3085785036d1b34b07b2252ee7403034986bb903afb45` |
| [src/server/BossJournal.luau](../src/server/BossJournal.luau) | `ServerScriptService/BossJournal` | ModuleScript | `a407474e2d678d9c43379d536964adab385c855522973fb776fe3c46f93bd7ef` |
| [src/server/BossOutcomeStore.luau](../src/server/BossOutcomeStore.luau) | `ServerScriptService/BossOutcomeStore` | ModuleScript | `86376aa0d589b8954e3da367d1186f6fa98af8b60678dd46ba51775ff32aa906` |
| [src/server/BossRewards.luau](../src/server/BossRewards.luau) | `ServerScriptService/BossRewards` | ModuleScript | `6380b2495f13ec3c66454f4f1d471fb78dc51e4e3ef67d09ae9f0f92227b63b1` |
| [src/server/BossRooms.luau](../src/server/BossRooms.luau) | `ServerScriptService/BossRooms` | Script | `abfc95b038f8811ed1fcc8513394446ce67ae9f748eb801a2156fdc89f39f836` |
| [src/server/CombatService.luau](../src/server/CombatService.luau) | `ServerScriptService/CombatService` | ModuleScript | `93ed0141783fbfe21fc93d53f94617a5e8822e9bebcc8b67d2d6dd586f8fcb69` |
| [src/server/DamageService.luau](../src/server/DamageService.luau) | `ServerScriptService/DamageService` | ModuleScript | `94971543d743fb9b122b56797c7a87709f1de026cd7f13a2ffeaafb3447484c7` |
| [src/server/MonsterCombat.luau](../src/server/MonsterCombat.luau) | `ServerScriptService/MonsterCombat` | Script | `da1f0693bb90bec6f801dae8f7f74a3e525219607e604cad429661b90d53e2c8` |
| [src/server/PlayerData.luau](../src/server/PlayerData.luau) | `ServerScriptService/PlayerData` | Script | `06573bfd59f05dd30c315a94876a2735d991a572f4328f67bb11add65daa6e1f` |
| [src/server/PlayerProfile.luau](../src/server/PlayerProfile.luau) | `ServerScriptService/PlayerProfile` | ModuleScript | `0e5a515eda55d97a7796d4c10f56ec804bda1871a7d107842bb32dbc8b4754c2` |
| [src/server/PlayerProfileStore.luau](../src/server/PlayerProfileStore.luau) | `ServerScriptService/PlayerProfileStore` | ModuleScript | `e3b79f4cc27aa43baee270a8f4828b7c18b6257970178342f61ec604c59962c5` |
| [src/server/PlayerProfileValidation.luau](../src/server/PlayerProfileValidation.luau) | `ServerScriptService/PlayerProfileValidation` | ModuleScript | `57e02adbd337ceb6b7c99b118bb2993d6af9004a300fafac31cb5a348905d3c0` |
| [src/server/RobotAutoHunt.luau](../src/server/RobotAutoHunt.luau) | `ServerScriptService/RobotAutoHunt` | Script | `43d3bb6917ba8d85beae960cbfec89ff02aee0d5ebb7f01869ddd5e0145d56bc` |
| [src/server/RobotCombatService.luau](../src/server/RobotCombatService.luau) | `ServerScriptService/RobotCombatService` | ModuleScript | `580bd88d1b86a22a19f2be878c134f3db04292b11847c01aadb69148aa5dfdc1` |
| [src/server/RobotInventory.luau](../src/server/RobotInventory.luau) | `ServerScriptService/RobotInventory` | ModuleScript | `26750643817045636a1055144520e21bc6a879ce9edc13b9cb98951c2bc46e69` |
| [src/server/RobotSkillRuntime.luau](../src/server/RobotSkillRuntime.luau) | `ServerScriptService/RobotSkillRuntime` | Script | `dbbcd6fbc50c5d4332b190f7e1cee003ef631d2b03fc06f0d3e39addb0ef60f9` |
| [src/server/RobotVFXSignal.luau](../src/server/RobotVFXSignal.luau) | `ServerScriptService/RobotVFXSignal` | ModuleScript | `cd4e8d7147581016eebfd8cfe44b927a2f30ab9c3033d3886bcd173707720e4c` |
| [src/server/TankController.luau](../src/server/TankController.luau) | `ServerScriptService/TankController` | Script | `cd02c6f217e59367dc7fb174ff9e72ce5bd8270d09cfa85fe4522203a50e2d1d` |
| [src/server/TankSkillRuntime.luau](../src/server/TankSkillRuntime.luau) | `ServerScriptService/TankSkillRuntime` | Script | `209b1140f1e9007a3dacd571c85e225abcab28072d20e34b5509d553ad06c253` |
| [src/server/TankSkillService.luau](../src/server/TankSkillService.luau) | `ServerScriptService/TankSkillService` | ModuleScript | `8a184e4a5fc920b0e71e1ab0ff90cd838797130cb6e4897ce91023f7a4353308` |
| [src/shared/aliases/AccessoryConfig.luau](../src/shared/aliases/AccessoryConfig.luau) | `ReplicatedStorage/AccessoryConfig` | ModuleScript | `7ee1c89cb5407ef8dc4d132c9f4889bc3ddfea3550095ef6270efc22a7fa22eb` |
| [src/shared/aliases/ZoneConfig.luau](../src/shared/aliases/ZoneConfig.luau) | `ReplicatedStorage/ZoneConfig` | ModuleScript | `ea3a3f4783f5afbfe8d8fc594283dffe4b1c322986bd2853559c25ec036754f4` |
| [src/shared/Config/AccessoryConfig.luau](../src/shared/Config/AccessoryConfig.luau) | `ReplicatedStorage/Shared/Config/AccessoryConfig` | ModuleScript | `dd9c87df6766551da997d77ecac91121d3b7c15a1ce3c20431e5b80b414d615f` |
| [src/shared/Config/BossConfig.luau](../src/shared/Config/BossConfig.luau) | `ReplicatedStorage/Shared/Config/BossConfig` | ModuleScript | `2c7876517c106e0bde0266124f497982f5778c599a4786a4262c205c3cd4dcec` |
| [src/shared/Config/DispatchConfig.luau](../src/shared/Config/DispatchConfig.luau) | `ReplicatedStorage/Shared/Config/DispatchConfig` | ModuleScript | `df66c258f1ab0e20c6d8e60a356937db6b31784fecd2161201a5b7d0df66d70a` |
| [src/shared/Config/EconomyConfig.luau](../src/shared/Config/EconomyConfig.luau) | `ReplicatedStorage/Shared/Config/EconomyConfig` | ModuleScript | `14540284c8dbf6ce6a24d4fe9530c165d666a3e76236c84fec1c4c1cd699fbb2` |
| [src/shared/Config/EnemyConfig.luau](../src/shared/Config/EnemyConfig.luau) | `ReplicatedStorage/Shared/Config/EnemyConfig` | ModuleScript | `aa1cbeea8dd4676c67ebc4bdb5cb0a87bfa63792a9801aba8458373ff581927a` |
| [src/shared/Config/GachaConfig.luau](../src/shared/Config/GachaConfig.luau) | `ReplicatedStorage/Shared/Config/GachaConfig` | ModuleScript | `ced07314b638239d508171abe0399eeb3f1c177aaa741118c052eb06b7c56346` |
| [src/shared/Config/RobotConfig.luau](../src/shared/Config/RobotConfig.luau) | `ReplicatedStorage/Shared/Config/RobotConfig` | ModuleScript | `89d28bb3a742df8edd9ea6b2602b991f4d7f2dcec977c6408f05dfb2f1db72dd` |
| [src/shared/Config/RobotSkillConfig.luau](../src/shared/Config/RobotSkillConfig.luau) | `ReplicatedStorage/Shared/Config/RobotSkillConfig` | ModuleScript | `cdc0a7ef64efa84a4f0327444508e309f02a56c8d93732410a3618cb28a0a684` |
| [src/shared/Config/TankConfig.luau](../src/shared/Config/TankConfig.luau) | `ReplicatedStorage/Shared/Config/TankConfig` | ModuleScript | `65aa7d7d1c95c781087bbf19d78ef8fc482fde05065cbbd16bb0151c0fe60a98` |
| [src/shared/Config/TankSkillConfig.luau](../src/shared/Config/TankSkillConfig.luau) | `ReplicatedStorage/Shared/Config/TankSkillConfig` | ModuleScript | `843129ee9bf32aa8b81b3396b7f29328e95ab34960c808a2719fa05d62b1cba7` |
| [src/shared/Config/ZoneConfig.luau](../src/shared/Config/ZoneConfig.luau) | `ReplicatedStorage/Shared/Config/ZoneConfig` | ModuleScript | `2467f2b3e5512094fcbd807160217744a89e09348fbf4a5b11f0ecb48a134ab9` |
| [src/shared/Utilities/DispatchCalculator.luau](../src/shared/Utilities/DispatchCalculator.luau) | `ReplicatedStorage/Shared/Utilities/DispatchCalculator` | ModuleScript | `ed6926e50e748a7f3849c3d4dcbf68c426a6acf9682e2f79f6b44159f211f162` |
| [src/shared/Utilities/StatCalculator.luau](../src/shared/Utilities/StatCalculator.luau) | `ReplicatedStorage/Shared/Utilities/StatCalculator` | ModuleScript | `52728ea5941833769fe8160997adc3251bf079c299c19472c11f944b9a7a14c4` |

## Edits in the public copies

Only the two named DataStore namespace literals have been substituted in the exported source. Their public names are `PortfolioProfiles` and `PortfolioBossOutcomes`. Each substitution leaves the control flow and the mock/Studio branch intact. All other source files in the table match the release source byte for byte. The source map excludes historical tests, whose provenance is recorded in the [test guide](../tests/README.md).

| Modified file | SHA-256 of public copy |
|---|---|
| PlayerData | `9955711a3ea27fdedf64735e2a18cf98b8e5071c5254ab70be889078c42a8fb4` |
| BossConfig | `eb932584ba09a7058aa78084e17d3f953c52e844d517c66a8cef089594890e9b` |
