-- Run as a temporary ModuleScript in Studio Edit on the isolated revision.
-- Uses an in-memory backend. Never reads a DataStore or an actual player's data.
return function()
    assert(game:GetService("RunService"):IsStudio(), "Studio only")
    local S = game:GetService("ServerScriptService")
    local V = require(S.PlayerProfileValidation)
    local Profile = require(S.PlayerProfile)
    local Store = require(S.PlayerProfileStore)
    local Money = require(S.TankEconomy)
    local results = {}
    local function test(name, run)
        local ok, err = pcall(run)
        table.insert(results, {id=name, passed=ok, observed=if ok then "verified" else tostring(err)})
    end
    local function equal(a,b)
        if type(a) ~= type(b) then return false end
        if type(a) ~= "table" then return a == b end
        for k,v in a do if not equal(v,b[k]) then return false end end
        for k in b do if a[k] == nil then return false end end
        return true
    end
    local function copy(data)
        if type(data) ~= "table" then return data end
        local result = {}
        for key, value in data do result[key] = copy(value) end
        return result
    end
    local function seed()
        return {version=3, coins=1000, tanks={selected="Medium", owned={Light={},Medium={Damage=3}}, condition={Medium=105.5}},
            robots={slots=2, robots={{id="r",kind="Scout",number=1,level=4,stars=2,locked=true,dispatchCarry=.4},
                                     {id="s",kind="Guard",number=2,level=2,stars=0,locked=false}},
                stands={["1"]="r",["2"]="s"}, following={"r"}, dispatches={{id="s",zone="Desert",account={cursor=100,due=110,accrued=.25}}}},
            extras={cooldowns={Desert=1500},pendingBoss={pending=1600},bossReceipts={old=1200},accessoryReceipts={old="a",deleted="gone"},
                fragments={Desert={["3"]=2}},fragmentReceipts={shards=true},equipped={Head="a"},
                accessories={{id="a",kind="GuardianCrown",rarity=3,zone="Desert",locked=true,resultId="old"}}},
            world={cleared={Grassland=true}},tutorial={active=false,completed=true,flags={controls=true}}}
    end
    local function actor()
        local a = {attrs={}, UserId=101}
        function a:GetAttribute(k) return self.attrs[k] end
        function a:SetAttribute(k,v) self.attrs[k]=v end
        return a
    end

    local invalid = {
        {"v3 robot container", "robots", function(d) d.robots="damaged_instead_of_table" end},
        {"missing owned robot list", "robots.robots", function(d) d.robots.robots=nil end},
        {"missing coin balance", "profile.coins", function(d) d.coins=nil end},
        {"noninteger coins", "profile.coins", function(d) d.coins=1000.5 end},
        {"wrong tank ID", "tanks.owned", function(d) d.tanks.owned.unrecognized={} end},
        {"missing owned tank map", "tanks.owned", function(d) d.tanks.owned=nil end},
        {"negative tank upgrade", "tanks.owned.upgrades", function(d) d.tanks.owned.Medium.Damage=-1 end},
        {"invalid robot entity ID", "robots.robots[].id", function(d) d.robots.robots[1].id=1234 end},
        {"duplicate robot ID", "robots.robots[].id", function(d) d.robots.robots[2].id="r" end},
        {"duplicate visible number", "robots.robots[].number", function(d) d.robots.robots[2].number=1 end},
        {"missing v3 robot level", "robots.robots[].level", function(d) d.robots.robots[1].level=nil end},
        {"unsupported robot level", "robots.robots[].level", function(d) d.robots.robots[1].level=21 end},
        {"invalid fusion stage", "robots.robots[].stars", function(d) d.robots.robots[1].stars=7 end},
        {"sparse robot ownership", "robots.robots", function(d) d.robots.robots[1]=nil end},
        {"unknown robot template", "robots.robots[].kind", function(d) d.robots.robots[1].kind="Unknown" end},
        {"duplicate stand", "robots.stands", function(d) d.robots.stands["2"]="r" end},
        {"follow and dispatch same robot", "robots.following", function(d) d.robots.following={"s"} end},
        {"dispatch invalid settlement", "robots.dispatches[].account", function(d) d.robots.dispatches[1].account.accrued="4" end},
        {"wrong equipped slot", "extras.equipped", function(d) d.extras.equipped={Face="a"} end},
        {"missing equipped item", "extras.equipped", function(d) d.extras.equipped={Head="gone"} end},
        {"duplicate accessory ID", "extras.accessories[].id", function(d) table.insert(d.extras.accessories,copy(d.extras.accessories[1])) end},
        {"malformed pending boss", "extras.pendingBoss", function(d) d.extras.pendingBoss.pending="broken" end},
        {"invalid receipt", "extras.bossReceipts", function(d) d.extras.bossReceipts.old=false end},
        {"invalid fragments", "extras.fragments", function(d) d.extras.fragments.Desert["3"]=-1 end},
        {"bad tutorial flags", "tutorial.flags", function(d) d.tutorial.flags.controls="ok" end},
        {"bad world progress", "world.cleared", function(d) d.world.cleared.Grassland=3 end},
        {"unsupported version", "profile.version", function(d) d.version=4 end},
        {"unrecognized section", "profile", function(d) d.privateUnrecognizedField={10} end},
    }
    for _, case in invalid do
        test("A / "..case[1],function()
            local profile = seed()
            case[3](profile)
            local row = {data=profile, previousEnvelopeNote="preserve this exact record"}
            local original = copy(row)
            local ok, reason = V.Check(profile)
            assert(not ok and reason:find(case[2],1,true), reason)
            local commits = 0
            local backend = {}
            function backend:UpdateAsync(_, update)
                local nextRow = update(copy(row))
                if nextRow ~= nil then
                    commits += 1
                    row = nextRow
                end
                return nextRow
            end
            local store = Store.new(backend, function() return 100 end)
            for _, token in {"first-attempt","rejoin"} do
                local read = store.Acquire(101,token)
                assert(read == nil and commits == 0 and equal(row,original),"invalid data or lease was rewritten")
            end
            local p = actor()
            assert(not pcall(Profile.Load,p,profile) and Money.Get(p)==nil and next(p.attrs)==nil,"import partly took effect")
            Profile.Forget(p)
        end)
    end

    test("A / legacy v1 seed, sparse v1 v2 v3 and old v3 tutorial omission",function()
        for _, data in {{version=1}, {version=1,coins=500}, {version=2,coins=500}, {version=3,coins=500}} do
            assert(V.Check(data))
        end
        local older = seed()
        older.version=1
        older.extras=nil
        older.tutorial=nil
        older.robots.following=nil
        older.robots.dispatches=nil
        older.robots.robots[1].dispatchCarry=nil
        assert(V.Check(older))
        older.version=2
        assert(V.Check(older))
        older.version=3
        assert(V.Check(older))
    end)
    test("A / three versions preserve possessions, assignments, upgrade, receipts and tutorial",function()
        for version=1,3 do
            local d = seed()
            d.version=version
            local p=actor()
            Profile.Load(p,d)
            local snapshot=Profile.Capture(p)
            assert(V.Check(snapshot))
            assert(snapshot.coins==1000 and snapshot.tanks.selected=="Medium" and snapshot.tanks.owned.Medium.Damage==3)
            assert(snapshot.robots.robots[1].id=="r" and snapshot.robots.robots[1].stars==2 and snapshot.robots.robots[1].locked)
            assert(snapshot.robots.following[1]=="r" and snapshot.robots.dispatches[1].id=="s" and snapshot.robots.dispatches[1].zone=="Desert")
            assert(snapshot.extras.equipped.Head=="a" and snapshot.extras.accessories[1].kind=="AttackCommander")
            assert(snapshot.extras.bossReceipts.old==1200 and snapshot.extras.pendingBoss.pending==1600)
            assert(snapshot.extras.fragments.Desert["3"]==2 and snapshot.extras.accessoryReceipts.deleted=="gone")
            assert(snapshot.world.cleared.Grassland and snapshot.tutorial.completed)
            Profile.Forget(p)
        end
    end)
    test("A / legacy slot reservation, locked display and receipts for deleted items remain valid",function()
        local d=seed()
        d.robots.stands=nil
        assert(V.Check(d))
        d.robots.following=nil
        d.robots.dispatches=nil
        d.robots.stands={["5"]="r"}
        assert(V.Check(d))
    end)
    test("A / malformed values produce a redacted reason without throwing",function()
        local valueWriters = {
            function(d,v) d.tanks=v end,
            function(d,v) d.robots=v end,
            function(d,v) d.extras=v end,
            function(d,v) d.world=v end,
            function(d,v) d.tutorial=v end,
            function(d,v) d.tanks.condition=v end,
            function(d,v) d.extras.accessories[1].kind=v end,
            function(d,v) d.robots.robots[1].kind=v end,
            function(d,v) d.robots.robots[1].id=v end,
            function(d,v) d.robots.dispatches[1].account=v end,
            function(d,v) d.extras.equipped.Head=v end,
            function(d,v) d.extras.fragments.Desert=v end,
            function(d,v) d.tutorial.flags=v end,
        }
        local function rejected(candidate)
            local ran, ok, reason = pcall(V.Check,candidate)
            assert(ran and not ok and type(reason)=="string",tostring(reason))
            assert(not reason:find("REDACTED-SENTINEL",1,true))
        end
        for _,value in {"REDACTED-SENTINEL", false, -1} do
            rejected(value)
            for _, set in valueWriters do
                local d=seed()
                set(d,value)
                rejected(d)
            end
        end
    end)
    return results
end
