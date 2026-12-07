local Economy=require(script.Parent.TankEconomy)
local Robots=require(script.Parent.RobotInventory)
local Tanks=require(script.Parent.TankInventory)
local Progress=require(script.Parent.WorldProgress)
local Extras=require(script.Parent.AccountExtras)
local Tutorial=require(script.Parent.TutorialState)
local Validation=require(script.Parent.PlayerProfileValidation)
local Profile={}

function Profile.Capture(player)
    Robots.Checkpoint(player)
    Tutorial.Sync(player,Tanks.Export(player),Robots.Export(player))
    local snapshot={version=3,coins=Economy.Get(player) or 0,robots=Robots.Export(player),tanks=Tanks.Export(player),extras=Extras.Export(player),world=Progress.Export(player),tutorial=Tutorial.Export(player)}
    local Http=game:GetService("HttpService")
    return Http:JSONDecode(Http:JSONEncode(snapshot))
end

function Profile.Load(player,data)
    if data == nil then
        data = {} -- Isolated Studio and new-player initialization.
    else
        local ok, reason = Validation.Check(data)
        assert(ok, reason)
    end
    Extras.Import(player,data.extras)
    Tanks.Import(player,data.tanks)
    Robots.Import(player,data.robots)
    Progress.Import(player,data.world)
    Economy.Load(player,data.coins)
    Tutorial.Import(player,data.tutorial,data.coins~=nil or data.robots~=nil or data.tanks~=nil or data.world~=nil)
    Tutorial.Sync(player,Tanks.Export(player),Robots.Export(player))
end

function Profile.Forget(player)
    Tutorial.Forget(player)
    Extras.Forget(player)
    Economy.Forget(player)
    Tanks.Forget(player)
    Robots.Forget(player)
    Progress.Forget(player)
end

return Profile