-- Read-only preflight. The inventory importers intentionally fill legacy defaults;
-- they must never be the first consumers of an unverified persistent record.
local storage = game:GetService("ReplicatedStorage")
local config = storage.Shared.Config
local tanks = require(config.TankConfig)
local robots = require(config.RobotConfig)
local accessories = require(config.AccessoryConfig)
local zones = require(storage.ZoneConfig).ById
local maxCoins = require(config.EconomyConfig).MaxCoins
local hardPity = require(config.GachaConfig).HardPity
local validDispatchNumber = require(storage.Shared.Utilities.DispatchCalculator).Valid
local robotTiers = {}
for _, recipe in robots.Recipes do robotTiers[recipe.id] = recipe.tier end

local function finite(value)
    return type(value) == "number" and math.abs(value) < math.huge
end

local function integer(value, low, high)
    return finite(value) and value % 1 == 0 and value >= low and value <= high
end

local function id(value, maxLength)
    return type(value) == "string" and #value > 0 and #value <= maxLength
end

local function array(value)
    if type(value) ~= "table" then return false end
    local count, largest = 0, 0
    for key in value do
        if not finite(key) or key % 1 ~= 0 or key < 1 then return false end
        count += 1
        largest = math.max(largest, key)
    end
    return count == largest
end

local function fields(names)
    local result = {}
    for _, name in names:split(" ") do result[name] = true end
    return result
end

-- Static paths only: a stored key can be a user-provided or damaged value.
local function shape(value, allowed, path)
    if type(value) ~= "table" then return path .. ": expected table" end
    for key in value do
        if not allowed[key] then return path .. ": unrecognized field" end
    end
    return nil
end

local tankFields = fields("owned selected condition")
local statFields = {}
for _, name in tanks.StatOrder do statFields[name] = true end
local function checkTanks(data)
    local issue = shape(data, tankFields, "tanks")
    if issue then return issue end
    if type(data.owned) ~= "table" then return "tanks.owned: expected table" end
    for kind, levels in data.owned do
        if not tanks.Definitions[kind] then return "tanks.owned: unknown tank" end
        issue = shape(levels, statFields, "tanks.owned.upgrades")
        if issue then return issue end
        for _, level in levels do
            if not integer(level, 0, tanks.MaxUpgrade) then return "tanks.owned.upgrades: invalid level" end
        end
    end
    -- Old imports grant the starter tank even when its entry was omitted.
    local function owned(kind)
        return kind == tanks.DefaultId or data.owned[kind] ~= nil
    end
    if data.selected ~= nil and not owned(data.selected) then return "tanks.selected: unowned tank" end
    if data.condition ~= nil then
        if type(data.condition) ~= "table" then return "tanks.condition: expected table" end
        for kind, hp in data.condition do
            if not owned(kind) or not finite(hp) or hp < 0 or hp >= 100000 then
                return "tanks.condition: invalid tank or hull HP"
            end
        end
    end
end

local robotFields = fields("robots slots pity nextNumber stands following dispatches")
local unitFields = fields("id kind number level stars locked dispatchCarry")
local dispatchFields = fields("id zone account")
local accountFields = fields("cursor accrued due")
local function checkRobots(data, version)
    local issue = shape(data, robotFields, "robots")
    if issue then return issue end
    if not array(data.robots) then return "robots.robots: missing or non-contiguous ownership list" end
    if data.slots ~= nil and not integer(data.slots, 1, robots.MaxSlots) then return "robots.slots: invalid count" end
    if data.pity ~= nil and not integer(data.pity, 0, hardPity - 1) then return "robots.pity: invalid count" end
    if data.nextNumber ~= nil and not integer(data.nextNumber, 1, 900000000000) then return "robots.nextNumber: invalid serial" end
    local owned, numbers = {}, {}
    for _, entry in data.robots do
        issue = shape(entry, unitFields, "robots.robots[]")
        if issue then return issue end
        if not id(entry.id, 64) or owned[entry.id] then return "robots.robots[].id: invalid or duplicate ID" end
        if not integer(entry.number, 1, 900000000000) or numbers[entry.number] then return "robots.robots[].number: invalid or duplicate serial" end
        local tier = robotTiers[entry.kind]
        if not tier then return "robots.robots[].kind: unknown robot" end
        if (version == 3 or entry.level ~= nil) and not integer(entry.level, 1, robots.LevelCaps[tier]) then return "robots.robots[].level: invalid level" end
        if (version == 3 or entry.stars ~= nil) and not integer(entry.stars, 0, robots.MaxStars) then return "robots.robots[].stars: invalid fusion stage" end
        if entry.locked ~= nil and type(entry.locked) ~= "boolean" then return "robots.robots[].locked: expected boolean" end
        if entry.dispatchCarry ~= nil and (not validDispatchNumber(entry.dispatchCarry) or entry.dispatchCarry >= 1) then
            return "robots.robots[].dispatchCarry: invalid remainder"
        end
        owned[entry.id], numbers[entry.number] = true, true
    end
    local slots = data.slots or 1
    local standById, occupied, active = {}, {}, {}
    if data.stands ~= nil then
        if type(data.stands) ~= "table" then return "robots.stands: expected table" end
        for key, unitId in data.stands do
            local index = type(key) == "string" and tonumber(key)
            if not integer(index, 1, robots.DisplaySlots) or tostring(index) ~= key or not owned[unitId] or standById[unitId] then
                return "robots.stands: invalid slot, unowned or duplicate robot"
            end
            standById[unitId], occupied[index] = index, true
        end
    end
    -- Preserve old accounts whose importer reserves a free slot on first load.
    -- Stand-only robots may occupy legacy locked slots and stay on display.
    local function reserve(unitId)
        if not owned[unitId] or active[unitId] then return false end
        local index = standById[unitId]
        if index and index > slots then return false end
        if not index then
            for i = 1, slots do
                if not occupied[i] then index = i break end
            end
            if not index then return false end
            occupied[index] = true
        end
        active[unitId] = true
        return true
    end
    if data.dispatches ~= nil then
        if not array(data.dispatches) then return "robots.dispatches: expected list" end
        for _, deployment in data.dispatches do
            issue = shape(deployment, dispatchFields, "robots.dispatches[]")
            if issue then return issue end
            if not zones[deployment.zone] or not reserve(deployment.id) then return "robots.dispatches[]: invalid zone, robot or slot" end
            if deployment.account ~= nil then
                issue = shape(deployment.account, accountFields, "robots.dispatches[].account")
                if issue then return issue end
                for _, value in deployment.account do
                    if not validDispatchNumber(value) then return "robots.dispatches[].account: invalid settlement value" end
                end
            end
        end
    end
    if data.following ~= nil then
        if not array(data.following) then return "robots.following: expected list" end
        for _, unitId in data.following do
            if not reserve(unitId) then return "robots.following: invalid, duplicate or unavailable robot" end
        end
    end
end

local extraFields = fields("cooldowns accessories equipped hidden results fragments fragmentReceipts accessoryReceipts exchangeSequence lastExchange bossReceipts pendingBoss")
local itemFields = fields("id kind zone rarity locked resultId")
local exchangeFields = fields("zone rarity kind itemId")
local function catalogItem(kind)
    return accessories.ById[accessories.Aliases[kind] or kind]
end
local function checkExtras(data)
    local issue = shape(data, extraFields, "extras")
    if issue then return issue end
    if data.hidden ~= nil and type(data.hidden) ~= "boolean" then return "extras.hidden: expected boolean" end
    if data.exchangeSequence ~= nil and not integer(data.exchangeSequence, 0, accessories.MaxFragmentCount) then return "extras.exchangeSequence: invalid counter" end
    for name, value in data do
        if name ~= "hidden" and name ~= "exchangeSequence" and type(value) ~= "table" then return "extras." .. name .. ": expected table" end
    end
    local items, itemReceipts = {}, {}
    if data.accessories ~= nil then
        if not array(data.accessories) then return "extras.accessories: expected list" end
        for _, item in data.accessories do
            issue = shape(item, itemFields, "extras.accessories[]")
            if issue then return issue end
            local def = catalogItem(item.kind)
            if not def or not accessories.Zones[item.zone] or not accessories.Rarity[item.rarity] then return "extras.accessories[]: unknown kind, zone or rarity" end
            if not id(item.id, 64) or items[item.id] then return "extras.accessories[].id: invalid or duplicate ID" end
            if item.locked ~= nil and type(item.locked) ~= "boolean" then return "extras.accessories[].locked: expected boolean" end
            if item.resultId ~= nil then
                if not id(item.resultId, 128) or itemReceipts[item.resultId] then return "extras.accessories[].resultId: invalid or duplicate receipt" end
                itemReceipts[item.resultId] = item.id
            end
            items[item.id] = def
        end
    end
    for slot, itemId in data.equipped or {} do
        if not items[itemId] or items[itemId].slot ~= slot then return "extras.equipped: missing item or mismatched slot" end
    end
    for zone, rarities in data.fragments or {} do
        if not accessories.Zones[zone] or type(rarities) ~= "table" then return "extras.fragments: invalid zone or bucket" end
        for key, count in rarities do
            local rarity = type(key) == "string" and tonumber(key)
            if not rarity or not accessories.Rarity[rarity] or tostring(rarity) ~= key or not integer(count, 0, accessories.MaxFragmentCount) then
                return "extras.fragments: invalid rarity or count"
            end
        end
    end
    for _, name in {"bossReceipts", "pendingBoss", "cooldowns", "results"} do
        for key, stamp in data[name] or {} do
            local validKey = name == "cooldowns" and accessories.Zones[key] ~= nil or name ~= "cooldowns" and id(key, name == "results" and 99 or 64)
            if not validKey or not finite(stamp) or (name ~= "results" and (stamp < 0 or stamp >= 1e12)) then
                return "extras." .. name .. ": invalid key or timestamp"
            end
        end
    end
    for _, name in {"fragmentReceipts", "accessoryReceipts"} do
        for key, value in data[name] or {} do
            if not id(key, 128) or (value ~= true and not id(value, 64)) then return "extras." .. name .. ": invalid receipt" end
            if name == "accessoryReceipts" and type(value) == "string" and itemReceipts[key] and itemReceipts[key] ~= value then
                return "extras.accessoryReceipts: conflicting receipt"
            end
        end
    end
    local last = data.lastExchange
    if last ~= nil then
        issue = shape(last, exchangeFields, "extras.lastExchange")
        if issue then return issue end
        if not accessories.Zones[last.zone] or not accessories.Rarity[last.rarity] or not accessories.ById[last.kind] or not id(last.itemId,64) then
            return "extras.lastExchange: invalid exchange record"
        end
    end
end

local worldFields = fields("seen cleared")
local tutorialFields = fields("flags completed active legacy")
local tutorialFlags = fields("controls mounted moved hunt upgrade crafted following")
local function checkWorld(data)
    local issue = shape(data, worldFields, "world")
    if issue then return issue end
    for name, bucket in data do
        if type(bucket) ~= "table" then return "world." .. name .. ": expected table" end
        for zone, flag in bucket do
            if not zones[zone] or type(flag) ~= "boolean" then return "world." .. name .. ": invalid zone or flag" end
        end
    end
end
local function checkTutorial(data)
    local issue = shape(data, tutorialFields, "tutorial")
    if issue then return issue end
    for name, value in data do
        if name == "flags" then
            issue = shape(value, tutorialFlags, "tutorial.flags")
            if issue then return issue end
            for _, flag in value do
                if type(flag) ~= "boolean" then return "tutorial.flags: expected boolean" end
            end
        elseif type(value) ~= "boolean" then return "tutorial." .. name .. ": expected boolean" end
    end
end

local profileFields = fields("version coins tanks robots extras world tutorial")
local sections = {tanks=checkTanks, robots=checkRobots, extras=checkExtras, world=checkWorld, tutorial=checkTutorial}
local Validation = {}
function Validation.Check(data)
    local issue = shape(data, profileFields, "profile")
    if issue then return false, issue end
    if not integer(data.version, 1, 3) then return false, "profile.version: unsupported or missing" end
    -- Version 1 includes the fresh, not-yet-captured {version=1} lease seed.
    if (data.version >= 3 or data.coins ~= nil) and not integer(data.coins, 0, maxCoins) then
        return false, "profile.coins: invalid balance"
    end
    for name, check in sections do
        if data[name] ~= nil then
            issue = check(data[name], data.version)
            if issue then return false, issue end
        end
    end
    return true
end

return Validation
