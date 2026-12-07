local Players=game:GetService("Players")
local Run=game:GetService("RunService")
local map=workspace.TankRobotMap
local net=game.ReplicatedStorage.TankRobotNet
local RobotCombat=require(script.Parent.RobotCombatService)
local Damage=require(script.Parent.DamageService)
local Combat=require(script.Parent.CombatService)
local TankSkills=require(script.Parent.TankSkillService)
local shots=script.Parent:WaitForChild("TankController"):WaitForChild("ValidatedShot")
local enemies=Instance.new("Folder",workspace)
enemies.Name="TankRobotEnemies"
local Zones=require(game.ReplicatedStorage.ZoneConfig)
local Progress=require(script.Parent.WorldProgress)
local Metrics=require(script.Parent.BalanceMetrics)
local expedition=map:WaitForChild("Expedition")
local Config=require(game.ReplicatedStorage.Shared.Config.EnemyConfig)
local BossConfig=require(game.ReplicatedStorage.Shared.Config.BossConfig)
local Encounter=require(script.Parent.BossEncounter)
local GameRules=require(game.ReplicatedStorage.Shared.Config.GameRules)
local Visuals=require(script.Parent.MonsterVisuals)
local NormalAttack=require(script.Parent.NormalMonsterAttack)
local NormalSignal=require(script.Parent.NormalAttackSignal)
local EliteAttack=require(script.Parent.EliteMonsterAttack)
local BossAttack=require(script.Parent.BossAttack)
local FieldCollision=require(script.Parent.FieldCollision)
local WorldCollision=require(script.Parent.MonsterWorldCollision)
local AI=Config.AI
-- The existing normal dash contact test is strict (< 6) and the bolt is a
-- sphere of radius .5. Draw both warnings from the same sizes as the tests.
local normalDashRadius,normalBoltRadius=6,.5
local profiles={}
for _,definition in Config.Profiles do
 if definition.boss then continue end
 local p=table.clone(definition)
 local stats=p.boss and BossConfig.Definitions[p.zone] or Config.Normal[p.zone]
 p.hp=Damage.IntegerHealth(p.boss and stats.hp or stats.HP)
 p.reward=p.boss and stats.reward or stats.Reward
 p.damage=p.boss and stats.damage or stats.Damage
 p.cooldown=p.boss and stats.interval or stats.Interval
 local t=Config.Population[p.zone]
 p.awareness=t[1] p.leash=t[2]
 if not p.boss then p.recover=t[5] end
 if p.id=="Volcano" then p.pattern="Mixed" end
 table.insert(profiles,p)
end
for _,zone in BossConfig.EnabledZones do
 local d=BossConfig.Definitions[zone] local base
 for _,p in profiles do if p.zone==zone and not p.boss then base=p break end end
 local p=table.clone(base) p.id=zone.."Boss" p.boss=true
 p.hp=Damage.IntegerHealth(d.hp) p.reward=d.reward p.damage=d.damage p.cooldown=d.interval
 p.size=d.size p.speed=d.speed p.range=d.basic.Range p.bossDefinition=d
 table.insert(profiles,p)
end
if Config.Elite.Enabled then
 for _,base in table.clone(profiles) do
  if base.boss then continue end
  local d=Config.Elite.Definitions[base.zone] local p=table.clone(base)
  p.id=base.zone.."Elite" p.elite=true p.hp=Damage.IntegerHealth(d.HP)
  p.basic=d.Basic p.special=d.Special p.eliteSpacing=d.Spacing
  p.damage=p.basic.Damage p.reward=d.Reward p.cooldown=p.basic.Interval p.range=p.basic.Range p.pattern=p.basic.Pattern
  p.recover=Config.Elite.Respawn p.population=Config.Elite.PopulationPerZone
  p.size*=Config.Elite.ModelScale p.speed*=Config.Elite.SpeedMultiplier
  p.awareness*=Config.Elite.AwarenessMultiplier p.leash*=Config.Elite.LeashMultiplier
  p.color=Config.Elite.Color table.insert(profiles,p)
 end
end
-- Apply after constructing the boss and elite profiles so their base clones inherit no normal attack.
for _,profile in profiles do
 local attack=Config.NormalAttacks[profile.id]
 if attack then
  profile.normalAttack=attack
  profile.range=attack.TriggerRange
  profile.pattern=attack.Pattern
 end
end
local tuning=Config.Population
local Http=game:GetService("HttpService")
local bolts={}
local Economy=require(script.Parent.TankEconomy)
local EliteRewards=require(script.Parent.EliteRewards)
local actors={}
local byPart={}
local function classOf(actor) return actor.profile.boss and "Boss" or actor.profile.elite and "Elite" or "Normal" end
local function make(parent,name,size,position,color,shape)
    local part=Instance.new("Part")
    part.Name=name
    part.Size=size
    part.Position=position
    part.Anchored=true
    part.CanCollide=false
    part.CanTouch=false
    part.Color=color
    part.Shape=shape or Enum.PartType.Block
    part.Parent=parent
    return part
end
local function spawnOne(home,profile,roomId)
    local center=home+Vector3.new(0,profile.size*.5,0)
    local model=Instance.new("Model")
    model.Name=profile.id.."Enemy"
    model:SetAttribute("Zone",profile.zone)
    model:SetAttribute("EnemyClass",profile.boss and "Boss" or profile.elite and "Elite" or "Normal")
    model:SetAttribute("RoomId",roomId)
    model:SetAttribute("MaxHealth",profile.hp)
    model:SetAttribute("Reward",profile.reward)
    model:SetAttribute("EncounterId",Http:GenerateGUID(false))
    model:SetAttribute("State","Idle")
    model:SetAttribute("Health",profile.hp)
    local size=profile.size
    local core=make(model,"Hitbox",Vector3.new(1.18,.92,1.34)*size,center,profile.color)
    core.Transparency=1
    local dark=Color3.fromRGB(35,45,56)
    local plate=Color3.fromRGB(109,125,140)
    local function component(name,ratio,tint,material)
        local piece=make(model,name,ratio*size,center,tint)
        piece.CanQuery=false
        piece.Material=material or Enum.Material.Metal
        return piece
    end
    local armor=component("Carapace",Vector3.new(.76,.51,.92),plate)
    local chest=component("Reactor",Vector3.new(.53,.3,.7),dark)
    local head=component("Head",Vector3.new(.53,.34,.42),plate)
    local visor=component("Visor",Vector3.new(.38,.095,.05),profile.color,Enum.Material.Neon)
    local fins={}
    local limbs={}
    for _,side in {-1,1} do
        local fin=component("ShoulderPlate",Vector3.new(.23,.18,.62),profile.color)
        table.insert(fins,{part=fin,side=side})
        for _,track in {-1,1} do
            local leg=component("ArmoredLeg",Vector3.new(.17,.4,.23),dark)
            local foot=component("Foot",Vector3.new(.21,.115,.35),plate)
            table.insert(limbs,{leg=leg,foot=foot,side=side,track=track})
        end
    end
    if profile.boss or profile.elite then
        for _,side in {-1,1} do
            local horn=component("Crest",Vector3.new(.11,.36,.18),profile.color)
            table.insert(fins,{part=horn,side=side,crest=true})
        end
    end
    model.Parent=enemies
    local billboard=Instance.new("BillboardGui",core)
    billboard.Size=UDim2.fromOffset(95,22)
    billboard.StudsOffset=Vector3.new(0,profile.size*.65,0)
    billboard.MaxDistance=85
    local label=Instance.new("TextLabel",billboard)
    label.Size=UDim2.fromScale(1,1)
    label.BackgroundTransparency=1
    label.TextStrokeTransparency=.3
    label.TextColor3=Color3.new(1,1,1)
    label.Font=Enum.Font.GothamBold
    label.TextScaled=true
    label.Text=tostring(profile.hp)
    if profile.elite then
     billboard.Size=UDim2.fromOffset(125,40)
     label.Size=UDim2.fromScale(1,.5) label.Position=UDim2.fromScale(0,.5)
     local title=label:Clone() title.Position=UDim2.fromScale(0,0) title.Text="정예 · "..Zones.ById[profile.zone].name title.TextColor3=Config.Elite.Color title.Parent=billboard
    end
    local actor={model=model,core=core,armor=armor,chest=chest,head=head,visor=visor,fins=fins,limbs=limbs,
        label=label,home=center,marker=home,profile=profile,hp=profile.hp,ledger={},tankLedger={},last=-math.huge,
        roomId=roomId,heading=CFrame.new(center),stride=0,moving=0,state="Idle",lastHit=-math.huge,returnAt=0}
    Visuals.Attach(actor)
    actors[actor]=true
    byPart[core]=actor
    return actor
end
local spawnGeneration={}
-- The meadow's authored banks and oaks deliberately do not participate in gameplay queries.
-- Check their visible geometry when choosing the Minotaur's home, including on respawn.
local meadowQuery=RaycastParams.new()
meadowQuery.FilterType=Enum.RaycastFilterType.Include
meadowQuery.BruteForceAllSlow=true
local function openMeadowHome(region,ground,size)
 local scenery=region:FindFirstChild("MeadowAndAltar")
 if not scenery then return true end
 meadowQuery.FilterDescendantsInstances={scenery}
 local up=Vector3.yAxis
 local footprint=Vector3.new(size*1.5,.16,size*1.5)
 if workspace:Blockcast(CFrame.new(ground+up*64),footprint,-up*63.45,meadowQuery) then return false end
 local arrivalEye=region.Arrival.Position+up*8
 for _,height in {.18, .88} do
  local sight=ground+up*(size*height)-arrivalEye
  if workspace:Raycast(arrivalEye,sight,meadowQuery) then return false end
 end
 -- Sweep a tank-width approach from the central road on the entrance side of this clearing.
 local endPoint=ground+up*3
 local roadPoint=Vector3.new(region.Route.Position.X,endPoint.Y,ground.Z+24)
 local towards=endPoint-roadPoint
 return not workspace:Blockcast(CFrame.lookAt(roadPoint,endPoint),Vector3.new(8.5,3.2,.6),towards,meadowQuery)
end
local function safeHome(profile,candidate)
 local zone=Zones.ById[profile.zone]
 if math.abs(candidate.X)>175 or math.abs(candidate.Z-zone.z)>145 then return end
 local region=expedition[profile.zone]
 for _,p in Players:GetPlayers() do
  local r=p.Character and p.Character:FindFirstChild("HumanoidRootPart")
  if r and (r.Position-candidate).Magnitude<AI.PlayerSpawnClearance then return end
 end
 for a in pairs(actors) do
  if (a.core.Position-candidate).Magnitude<22+profile.size then return end
 end
 for _,v in region:GetChildren() do
  if v:IsA("BasePart") and v.Name~="Floor" and v.Name~="LaneMark" then
   local q=v.CFrame:PointToObjectSpace(candidate)
   local margin=(v.Name=="Arrival" and 25 or profile.size)
   if math.abs(q.X)<v.Size.X/2+margin and math.abs(q.Z)<v.Size.Z/2+margin then return end
  end
 end
 local params=RaycastParams.new() params.FilterType=Enum.RaycastFilterType.Include
 params.FilterDescendantsInstances={region.Floor}
 local hit=workspace:Raycast(candidate+Vector3.new(0,50,0),Vector3.new(0,-100,0),params)
 if not hit then return end
 if not FieldCollision.spawnClear(region,hit.Position,profile.size) then return end
 if profile.id=="GrasslandElite" and not openMeadowHome(region,hit.Position,profile.size) then return end
 return hit.Position
end
local nextSpawn={}
local function fillRegion(profile,desired)
 local count=0
 for a in pairs(actors) do if a.profile==profile then count+=1 end end
 if count>=desired then return end
 local markers=expedition[profile.zone][profile.boss and "BossMarkers" or "SpawnMarkers"]
 local candidates={}
 for _,m in markers:GetChildren() do table.insert(candidates,m.Position) end
 local zone=Zones.ById[profile.zone]
 for x=-140,140,40 do for z=-120,120,40 do table.insert(candidates,Vector3.new(x,0,zone.z+z)) end end
 for _,candidate in candidates do
  if count>=desired then break end
  local home=safeHome(profile,candidate)
  if home then spawnOne(home,profile) count+=1 end
 end
end
local function spawnAll(zoneId)
 for _,p in profiles do
  if not p.boss and (not zoneId or p.zone==zoneId) then fillRegion(p,p.elite and p.population or tuning[p.zone][3]) end
 end
end
spawnAll()

if Run:IsStudio() then
    local reset=Instance.new("BindableFunction")
    reset.Name="ResetMonsters"
    reset.OnInvoke=function(zoneId)
        if zoneId and not Zones.ById[zoneId] then return 0 end
        for _,zone in ipairs(Zones.List) do
            if not zoneId or zone.id==zoneId then spawnGeneration[zone.id]=(spawnGeneration[zone.id] or 0)+1 end
        end
        for actor in pairs(actors) do
            if not zoneId or actor.profile.zone==zoneId then
                actors[actor]=nil
                byPart[actor.core]=nil
                if actor.profile.boss then BossAttack.clear(actor);BossAttack.clearBolts(actor) end
        if actor.eliteAction then EliteAttack.clear(actor) end
                NormalSignal.cancel(actor)
                if actor.warning then actor.warning:Destroy() end
                actor.model:Destroy()
            end
        end
        for ice,bolt in pairs(bolts) do
            if not zoneId or bolt.zone==zoneId then
                NormalSignal.finish(bolt.eliteFX or bolt.normalFX,"Expire",{point=ice.Position})
                bolts[ice]=nil ice:Destroy()
            end
        end
        spawnAll(zoneId)
        local count=0
        for actor in pairs(actors) do
            if not zoneId or actor.profile.zone==zoneId then count+=1 end
        end
        return count
    end
    reset.Parent=script
end
local bossDefeated=Instance.new("BindableFunction") bossDefeated.Name="ResolveBoss" bossDefeated.Parent=script
local createBoss=Instance.new("BindableFunction") createBoss.Name="CreateBoss"
createBoss.OnInvoke=function(zone,roomId,home,maxHP)
 for _,p in profiles do if p.boss and p.zone==zone then
  local bossProfile=table.clone(p) bossProfile.awareness=BossConfig.ActorLeash bossProfile.leash=BossConfig.ActorLeash
  bossProfile.hp=maxHP or bossProfile.hp
  local actor=spawnOne(home,bossProfile,roomId) return actor.model
 end end
end
createBoss.Parent=script
local closeBoss=Instance.new("BindableFunction") closeBoss.Name="CloseBoss"
closeBoss.OnInvoke=function(roomId)
 for a in pairs(actors) do if a.roomId==roomId then
  actors[a]=nil byPart[a.core]=nil BossAttack.clear(a) BossAttack.clearBolts(a)
  if a.warning then a.warning:Destroy() end a.model:Destroy()
 end end
 for part,bolt in pairs(bolts) do if bolt.roomId==roomId then bolts[part]=nil part:Destroy() end end
end
closeBoss.Parent=script
local function sameRoom(player,actor)
 if actor.roomId then local e=Encounter.Rooms[actor.roomId] if not e or not e:CanHit(player.UserId,player:GetAttribute("BossRoomId"),workspace:GetServerTimeNow()) then return false end end
 return player:GetAttribute("BossRoomId")==actor.roomId and player:GetAttribute("BossSpectator")~=true
  and (not actor.roomId or player:GetAttribute("BossCombatActive")==true)
end
local function pay(actor)
    local allocations={}
    if actor.profile.elite then assert(Config.Elite.CoinPolicy=="PROVISIONAL_LegacyEffectiveDamageLargestRemainder","Unknown elite coin policy") end
    local payout=actor.profile.reward
    local available=0
    for p,damage in pairs(actor.ledger) do if Economy.Get(p)~=nil then available+=damage end end
    if available==0 then return end
    local left=payout
    for p,damage in pairs(actor.ledger) do
        if Economy.Get(p)==nil then continue end
        local exact=payout*damage/available
        local whole=math.floor(exact)
        table.insert(allocations,{p=p,whole=whole,fraction=exact-whole})
        left-=whole
    end
    table.sort(allocations,function(a,b)
        if a.fraction==b.fraction then return a.p.UserId<b.p.UserId end
        return a.fraction>b.fraction
    end)
    for i,allocation in ipairs(allocations) do
        local p=allocation.p
        local coins=allocation.whole+(i<=left and 1 or 0)
        Economy.Credit(p,coins) Metrics.Add(p,"HuntCoins",coins)
        if classOf(actor)=="Normal" and coins>0 and (actor.tankLedger[p] or 0)>0 then require(script.Parent.TutorialState).Mark(p,"hunt") end
    end
end
local function damageActor(player,actor,position,damage,fromTank,skillId,shotId)
    if not actor or not actors[actor] or Economy.Get(player)==nil or player:GetAttribute("DrivingTank")~=true then return end
    if not sameRoom(player,actor) then return end
    if actor.roomId and workspace:GetServerTimeNow()>(player:GetAttribute("BossDeadline") or 0) then return end
    local precision=false
    if fromTank then
        RobotCombat.RecordTankTarget(player,actor.core)
        damage=Damage.Calculate(damage,RobotCombat.TankMultiplier(player,actor.core))
        if not skillId then damage,precision=TankSkills.ResolveNormalHit(player,damage) end
    end
    local e=actor.roomId and Encounter.Rooms[actor.roomId]
    local applied=e and e:Hit(player.UserId,actor.roomId,damage,workspace:GetServerTimeNow()) or Damage.FinalHit(actor.hp,damage)
    if applied<=0 then return end
    if shotId then net.FX:FireAllClients("Confirmed",shotId,position,precision) end
    Metrics.Add(player,fromTank and "TankDamage" or "RobotDamage",applied)
    Metrics.Add(player,skillId and "SkillHits" or fromTank and "TankHits" or "RobotHits")
    actor.hp-=applied
    if actor.roomId then player:SetAttribute("BossContribution",(player:GetAttribute("BossContribution") or 0)+applied) end
    actor.lastHit=os.clock()
    actor.model:SetAttribute("Health",actor.hp)
    actor.ledger[player]=(actor.ledger[player] or 0)+applied
    if fromTank then actor.tankLedger[player]=(actor.tankLedger[player] or 0)+applied end
    actor.label.Text=tostring(actor.hp)
    net.Damage:FireClient(player,position,applied,fromTank==true,actor.hp<=0)
    if actor.hp<=0 then
        local encounter=actor.model:GetAttribute("EncounterId")
        Metrics.Add(player,"Kills")
        actors[actor]=nil
        byPart[actor.core]=nil
        if actor.profile.boss then BossAttack.clear(actor);BossAttack.clearBolts(actor) end
        if actor.eliteAction then EliteAttack.clear(actor) end
        NormalSignal.cancel(actor)
        if actor.warning then actor.warning:Destroy() end
        actor.model:Destroy()
        if actor.roomId then local records={} for p,n in actor.ledger do table.insert(records,{userId=p.UserId,damage=n}) end bossDefeated:Invoke(actor.roomId,records,actor.profile.reward,workspace:GetServerTimeNow()) return applied end
        for contributor,amount in pairs(actor.tankLedger) do
            if Economy.Get(contributor)~=nil then Progress.RecordKill(contributor,actor.profile.zone,classOf(actor),actor.profile.hp,amount) end
        end
        pay(actor)
        if actor.profile.elite then EliteRewards.Resolve(actor.ledger,actor.profile.zone,encounter) end
        nextSpawn[actor.profile]=os.clock()+actor.profile.recover
        local generation=spawnGeneration[actor.profile.zone]
        task.delay(actor.profile.recover,function()
            if generation==spawnGeneration[actor.profile.zone] then fillRegion(actor.profile,actor.profile.boss and 1 or actor.profile.elite and actor.profile.population or tuning[actor.profile.zone][3]) end
        end)
    end
    return applied
end

shots.Event:Connect(function(player,target,position,damage,shotId)
    damageActor(player,byPart[target],position,damage,true,nil,shotId)
end)

local function canAttack(player)
    return player:GetAttribute("DrivingTank")==true and Economy.Get(player)~=nil
end

local function visibleActor(actor,origin,range,params)
    local offset=actor.core.Position-origin
    local distance=offset.Magnitude
    if distance>range then return end
    if actor.profile.boss then local localPoint=actor.core.CFrame:PointToObjectSpace(origin) local half=actor.core.Size*.5
     if math.abs(localPoint.X)<=half.X and math.abs(localPoint.Y)<=half.Y and math.abs(localPoint.Z)<=half.Z then return math.max(distance,.001) end
    end
    if distance<.01 then return end
    local hit=workspace:Raycast(origin,offset,params)
    -- The robot's unchanged following motion may place its muzzle inside a
    -- new wall. A reverse structural ray catches the exit face a forward ray skips.
    if hit and hit.Instance==actor.core and not WorldCollision.occluded(actor.core.Position,origin) then return distance end
end

local function attackRay(player)
    local params=RaycastParams.new()
    params.FilterDescendantsInstances={player.Character}
    return params
end


Combat.Bind({
 Class=function(target) local a=byPart[target] return a and (classOf(a)) end,
 Find=function(player,origin,range,preferred)
  if not canAttack(player) then return end
  local params=attackRay(player)
  local prior=preferred and byPart[preferred]
  if prior and sameRoom(player,prior) and visibleActor(prior,origin,range,params) then return preferred end
  local best,result=range,nil
  for a in actors do
   local distance=sameRoom(player,a) and visibleActor(a,origin,best,params)
   if distance then best=distance result=a.core end
  end
  return result
 end,
 Slow=function(player,target,fraction,duration)
  local a=byPart[target]
  if not a or classOf(a)~="Normal" or not canAttack(player) or not sameRoom(player,a) then return false end
  local now=os.clock()
  if now>=(a.slowUntil or 0) or fraction>=(a.slowFraction or 0) then
   a.slowFraction=fraction a.slowUntil=now+duration
   a.model:SetAttribute("SlowFraction",fraction) a.model:SetAttribute("SlowUntil",workspace:GetServerTimeNow()+duration)
  end
  return true
 end,
 LineTargets=function(player,origin,target,length,width,maxTargets,classes)
  local main=byPart[target] if not main then return {} end
  local delta=target.Position-origin if delta.Magnitude<.01 then return {} end
  local direction=delta.Unit local found={}
  local params=attackRay(player) params.FilterDescendantsInstances={player.Character,main.model}
  for a in actors do
   if a~=main and sameRoom(player,a) and (not classes or table.find(classes,classOf(a))) then
    local offset=a.core.Position-origin local along=offset:Dot(direction)
    if along>delta.Magnitude and along<=delta.Magnitude+length and (offset-direction*along).Magnitude<=width and visibleActor(a,target.Position,length+width,params) then
     table.insert(found,{part=a.core,distance=along})
    end
   end
  end
  table.sort(found,function(a,b) return a.distance<b.distance end)
  local result={} for i=1,math.min(#found,maxTargets) do table.insert(result,found[i].part) end return result
 end,

 Validate=function(player,target,range,classes,origin)
  if typeof(target)~="Instance" or not target:IsA("BasePart") or not canAttack(player) then return false end
  local actor=byPart[target]
  local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
  local h=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
  if not actor or not actors[actor] or not root or not h or h.Health<=0 or not sameRoom(player,actor) then return false end
  if actor.roomId and workspace:GetServerTimeNow()>(player:GetAttribute("BossDeadline") or 0) then return false end
  local class=classOf(actor)
  if classes and not table.find(classes,class) then return false end
  if origin and (origin-root.Position).Magnitude>require(game.ReplicatedStorage.Shared.Config.RobotConfig).Follow.TeleportDistance then return false end
  return visibleActor(actor,origin or root.Position,range,attackRay(player))~=nil
 end,
 Strike=function(player,target,damage,skillId,source)
  local actor=byPart[target]
  return actor and damageActor(player,actor,target.Position,damage,source~="Robot",skillId)~=nil
 end,
 AreaStrike=function(player,target,damage,skillId,center,radius,classes,ignore,source)
  local actor=byPart[target]
  if not actor or not actors[actor] or not canAttack(player) or not sameRoom(player,actor) or target==ignore then return false end
  local class=classOf(actor)
  if classes and not table.find(classes,class) then return false end
  local params=attackRay(player)
  params.FilterDescendantsInstances={player.Character,ignore and ignore.Parent}
  if not visibleActor(actor,center,radius,params) then return false end
  return damageActor(player,actor,target.Position,damage,source~="Robot",skillId)~=nil
 end,
 Nearby=function(player,target,radius,maxTargets,classes)
  local main=byPart[target] if not main then return {} end
  local found={}
  local params=attackRay(player)
  params.FilterDescendantsInstances={player.Character,main.model}
  for other in actors do
   if other~=main and sameRoom(player,other) and (not classes or table.find(classes,classOf(other))) then
    local distance=visibleActor(other,target.Position,radius,params)
    if distance then table.insert(found,{part=other.core,distance=distance}) end
   end
  end
  table.sort(found,function(a,b) return a.distance<b.distance end)
  local result={} for i=1,math.min(#found,maxTargets) do table.insert(result,found[i].part) end
  return result
 end,
})

local robotTarget=Instance.new("BindableFunction")
robotTarget.Name="RobotTarget"
robotTarget.OnInvoke=function(player,origin,range)
    if not canAttack(player) then return end
    local closest,best=nil,range
    local params=attackRay(player)
    for actor in pairs(actors) do
        local distance=sameRoom(player,actor) and visibleActor(actor,origin,best,params)
        if distance then
            closest,best=actor,distance
        end
    end
    return closest and closest.core
end
robotTarget.Parent=script

local robotStrike=Instance.new("BindableFunction")
robotStrike.Name="RobotStrike"
robotStrike.OnInvoke=function(player,origin,range,damage,target,splash)
    if not canAttack(player) then return end
    local actor=byPart[target]
    if not actor or not visibleActor(actor,origin,range,attackRay(player)) then return end
    local point=actor.core.Position
    local adjacent={}
    if splash>0 then
        for other in pairs(actors) do
            if other~=actor and other.roomId==actor.roomId and (other.core.Position-point).Magnitude<=splash then
                table.insert(adjacent,other)
            end
        end
    end
    damageActor(player,actor,point,damage)
    for _,other in ipairs(adjacent) do
        damageActor(player,other,other.core.Position,damage*.35)
    end
    return point
end
robotStrike.Parent=script

local function tanks()
    local list={}
    for _,p in Players:GetPlayers() do
        local c=p.Character
        local h=c and c:FindFirstChildOfClass("Humanoid")
        local r=c and c:FindFirstChild("HumanoidRootPart")
        if p:GetAttribute("DrivingTank") and r and h and h.Health>0 then
            local zone=Zones.ById[p:GetAttribute("BossZone")] or Zones.At(r.Position)
            if zone then table.insert(list,{player=p,hum=h,root=r,zone=zone.id,roomId=p:GetAttribute("BossRoomId")}) end
        end
    end
    return list
end
local function flat(a,b) return Vector3.new(b.X-a.X,0,b.Z-a.Z) end
local function animate(actor,step,now)
    if actor.speciesVisual then Visuals.Update(actor) return end
    local size=actor.profile.size
    actor.stride+=step*1.9*actor.moving
    local walk=math.clamp(actor.moving/4,0,1)
    local lift=(math.sin(actor.stride*2)*.033*walk+math.sin(now*2)*.011)*size
    local thrust=math.max(0,1-math.abs(now-actor.last-.12)/.2)
    local body=actor.heading*CFrame.new(0,lift,-thrust*size*.1)*CFrame.Angles(thrust*.11,0,math.sin(actor.stride)*walk*.05)
    actor.armor.CFrame=body*CFrame.new(0,.015*size,.03*size)
    actor.chest.CFrame=body*CFrame.new(0,-.17*size,0)
    actor.head.CFrame=body*CFrame.new(0,-.035*size,-.46*size)
    actor.visor.CFrame=actor.head.CFrame*CFrame.new(0,.017*size,-.217*size)
    for _,item in actor.fins do
        if item.crest then
            item.part.CFrame=actor.head.CFrame*CFrame.new(item.side*.19*size,.19*size,-.02*size)*CFrame.Angles(-.2,0,item.side*-.25)
        else
            item.part.CFrame=body*CFrame.new(item.side*.4*size,.04*size,.02*size)*CFrame.Angles(0,0,item.side*-.18)
        end
    end
    for _,item in actor.limbs do
        local wave=math.sin(actor.stride+(item.track*item.side<0 and math.pi or 0))*walk
        local z=item.track*.27*size
        item.leg.CFrame=actor.heading*CFrame.new(item.side*.37*size,-.21*size,z)
            *CFrame.Angles(wave*.46,0,item.side*.18)
        item.foot.CFrame=item.leg.CFrame*CFrame.new(0,-.17*size,-.045*size)
    end
end

local function launchIce(pos,target,profile,roomId,attack,cast)
    local origin=profile.boss and Vector3.new(pos.X,target.Y,pos.Z) or pos+Vector3.new(0,1,0)
    local direction=target-origin
    if direction.Magnitude<1 then NormalSignal.finish(cast,"Cancel",{point=origin}) return end
    local radius=profile.boss and (attack and attack.ProjectileRadius or BossConfig.Projectile.Radius) or normalBoltRadius
    local speed=attack and attack.ProjectileSpeed or AI.ProjectileSpeed
    local ice=make(enemies,"IceOrb",Vector3.one*(radius*2),origin,profile.color,Enum.PartType.Ball)
    ice.Material=Enum.Material.Neon
    ice.CanQuery=false
    if cast then ice:SetAttribute("NormalFXCast",cast.data.cast) end
    NormalSignal.send(cast,"Launch",{point=origin,velocity=direction.Unit*speed,bolt=ice})
    -- A shapecast alone does not report structural solids overlapping its origin.
    if WorldCollision.projectileInside(ice) then
        NormalSignal.finish(cast,"Wall",{point=origin,result="Overlap"})
        ice:Destroy() return
    end
    bolts[ice]={radius=radius,direction=direction.Unit,range=attack and attack.ProjectileRange or AI.ProjectileRange,speed=speed,damage=attack and attack.Damage or profile.damage,zone=profile.zone,roomId=roomId,normalFX=cast}
end

local function stepIce(dt)
    for ice,bolt in pairs(bolts) do
        if bolt.eliteProjectile then
            if EliteAttack.stepProjectile(ice,bolt,dt,Damage.ToHumanoid) then bolts[ice]=nil ice:Destroy() end
            continue
        end
        if bolt.roomId and (not Encounter.Rooms[bolt.roomId] or Encounter.Rooms[bolt.roomId].state~="ACTIVE") then bolts[ice]=nil ice:Destroy() continue end
        local length=math.min(bolt.range,bolt.speed*dt)
        local offset=bolt.direction*length
        local params=RaycastParams.new()
        params.FilterDescendantsInstances={enemies}
        local hit=workspace:Spherecast(ice.Position,bolt.radius,offset,params)
        bolt.range-=length
        local zone=Zones.At(ice.Position)
        if hit or bolt.range<=0 or (not bolt.roomId and (not zone or zone.id~=bolt.zone)) then
            if hit then
                local model=hit.Instance:FindFirstAncestorOfClass("Model")
                local player=model and Players:GetPlayerFromCharacter(model)
                local humanoid=model and model:FindFirstChildOfClass("Humanoid")
                if player and humanoid and player:GetAttribute("DrivingTank") and player:GetAttribute("BossRoomId")==bolt.roomId and not player:GetAttribute("BossSpectator") and (not bolt.roomId or player:GetAttribute("BossCombatActive")) then
                    local applied=NormalSignal.damage(bolt.normalFX,player,humanoid,bolt.damage,Damage.ToHumanoid,hit.Position)
                    NormalSignal.finish(bolt.normalFX,if applied then nil else "Expire",{point=hit.Position})
                elseif not player and (hit.Instance==workspace.Terrain or hit.Instance:IsA("BasePart") and hit.Instance.CanCollide) then
                    NormalSignal.finish(bolt.normalFX,"Wall",{point=hit.Position,normal=hit.Normal})
                else
                    NormalSignal.finish(bolt.normalFX,"Expire",{point=hit.Position})
                end
            else
                NormalSignal.finish(bolt.normalFX,"Expire",{point=ice.Position})
            end
            bolts[ice]=nil
            ice:Destroy()
        else
            ice.Position+=offset
        end
    end
end


local function valid(v,profile,a)
 return v and v.player.Parent==Players and v.player:GetAttribute("DrivingTank")==true
  and v.root.Parent and v.hum.Health>0 and v.roomId==a.roomId and not v.player:GetAttribute("BossSpectator")
  and (not profile.boss or sameRoom(v.player,a))
  and (a.roomId and v.player:GetAttribute("BossCombatActive")==true or not a.roomId and Zones.At(v.root.Position)==Zones.ById[profile.zone])
end
local function state(a,value,now)
 if a.state==value then return end
 a.state=value a.model:SetAttribute("State",value) a.stateAt=now
 if value=="Return" then
  NormalSignal.cancel(a)
  a.returnAt=now a.target=nil a.wallHand=nil
  if a.profile.elite then a.eliteBacking=nil a.eliteMuzzleBacking=nil end
  if a.warning then a.warning:Destroy() a.warning=nil end
 end
end
local function withinLeash(a,point)
 if a.roomId then
  if math.abs(point.X-a.home.X)>110 or math.abs(point.Z-a.home.Z)>110 then return false end
 else
  local zone=Zones.At(point)
  if not zone or zone.id~=a.profile.zone then return false end
 end
 return flat(a.home,point).Magnitude<=a.profile.leash
end
local function move(a,destination,speed,dt,facing,locked)
 if os.clock()<(a.slowUntil or 0) then speed*=1-a.slowFraction end
 local pos=a.core.Position
 local delta=flat(pos,destination)
 if delta.Magnitude<.1 then a.moving=0 return end
 local within=function(point) return withinLeash(a,point) end
 local nextPos=WorldCollision.nextStep(a,destination,speed*dt,within,locked)
 local travel=flat(pos,nextPos)
 if travel.Magnitude<.001 then a.moving=0 return end
 -- Preserve the older unclassified Landform handling. Baked solids have
 -- already passed the structural sweep, including its legal sidestep.
 if not a.roomId then
  local params=RaycastParams.new() params.FilterType=Enum.RaycastFilterType.Include
  params.FilterDescendantsInstances={expedition[a.profile.zone]}
  local radius=math.max(1,a.profile.size*.25)
  local hit=workspace:Spherecast(pos,radius,travel,params)
  if hit and hit.Instance.Name=="Landform" and not hit.Instance:GetAttribute("WorldMovementBlocker") then
   if locked then return end
   local side=Vector3.new(-delta.Unit.Z,0,delta.Unit.X)*speed*dt
   nextPos=WorldCollision.nextStep(a,pos+side,side.Magnitude,within,true)
   travel=flat(pos,nextPos)
   if travel.Magnitude<.001 or workspace:Spherecast(pos,radius,travel,params) then return end
  end
 end
 local old=a.heading-a.heading.Position
 a.heading=old:Lerp(CFrame.lookAt(Vector3.zero,facing or travel.Unit),1-math.exp(-9*dt))+nextPos
 a.core.CFrame=a.heading a.moving=travel.Magnitude/dt
end
local function telegraph(a,v,now,special)
 if a.profile.normalAttack then
  NormalAttack.begin(a,v,now,state)
  return
 end
 a.specialAttack=special==true a.attackConfig=special and a.profile.special or a.profile.basic
 local attack=a.attackConfig
 a.attackDamage=attack and attack.Damage or a.profile.damage
 a.pattern=attack and attack.Pattern or a.profile.pattern or "Melee"
 a.model:SetAttribute("AttackKind",special and "Special" or "Normal")
 a.model:SetAttribute("AttackDamage",a.attackDamage)
 if a.pattern=="Mixed" then a.cycle=(a.cycle or 0)+1 a.pattern=({"AoE","Dash","Projectile"})[(a.cycle-1)%3+1] end
 a.aim=v.root.Position a.origin=a.core.Position a.hit={}
 local delta=flat(a.origin,a.aim)
 a.direction=delta.Magnitude>.01 and delta.Unit or Vector3.new(0,0,-1)
 a.radius=attack and attack.Radius or a.profile.range
 local mark
 local floor=Vector3.new(a.origin.X,a.home.Y-a.profile.size*.5+.15,a.origin.Z)
 local center=floor
 local radius,distance=a.radius,0
 if a.profile.id=="Volcano" and (a.pattern=="Dash" or a.pattern=="Projectile") then
  if a.pattern=="Dash" then
   radius,distance=normalDashRadius,AI.DashRange
  else
   radius=normalBoltRadius
   -- The missile aims in 3D from one stud above the core. Project its
   -- complete travel on the ground, including the spherical start/end caps.
   local flight=a.aim-(a.origin+Vector3.yAxis)
   distance=flight.Magnitude>=1 and AI.ProjectileRange*delta.Magnitude/flight.Magnitude or 0
  end
  mark=NormalSignal.pathWarning(enemies,floor,a.direction,distance,radius,a.profile.color)
 elseif a.pattern=="Dash" or a.pattern=="Projectile" then
  local length=a.pattern=="Dash" and (attack and attack.DashRange or AI.DashRange) or (attack and attack.ProjectileRange or AI.ProjectileRange)
  mark=make(enemies,"AttackWarning",Vector3.new(a.profile.boss and (a.pattern=="Dash" and a.radius*2 or (attack and attack.ProjectileRadius or BossConfig.Projectile.Radius)*2) or 5,.12,length),a.origin,a.profile.color)
  local ground=Vector3.new(a.origin.X,a.home.Y-a.profile.size*.5+.15,a.origin.Z)
  mark.CFrame=CFrame.lookAt(ground,ground+a.direction)*CFrame.new(0,0,-length/2)
 else
  a.center=a.pattern=="AoE" and a.aim or a.origin
  center=Vector3.new(a.center.X,floor.Y,a.center.Z)
  mark=make(enemies,"AttackWarning",Vector3.new(.12,a.radius*2,a.radius*2),center,a.profile.color,Enum.PartType.Cylinder)
  mark.CFrame=CFrame.new(mark.Position)*CFrame.Angles(0,0,math.pi/2)
 end
 if mark:IsA("BasePart") then mark.CanQuery=false mark.Material=Enum.Material.Neon mark.Transparency=.55 end
 a.warning=mark a.strike=now+(attack and attack.Warning or (a.pattern=="Melee" and AI.MeleeWarning or AI.Warning))
 NormalSignal.begin(a,a.pattern,a.origin,a.direction,center,{duration=a.strike-now,radius=radius,distance=distance,stop=floor+a.direction*distance})
 state(a,"Telegraph",now)
end
local function heal(a,dt,now)
 if a.profile.boss and BossConfig.RecoveryPolicy=="NoBossRegeneration" then return end
 if now-a.returnAt<AI.ReturnDelay or now-a.lastHit<AI.ReturnDelay then return end
 local before=a.hp
 a.hp,a.healRemainder=Damage.RecoverInteger(a.hp,a.profile.hp,a.profile.hp*AI.RegenFraction*dt,a.healRemainder)
 local sum=0 for _,n in a.ledger do sum+=n end
 local factor=sum>0 and math.max(0,(sum-(a.hp-before))/sum) or 0
 for p,n in a.ledger do a.ledger[p]=n*factor end
 for p,n in a.tankLedger do a.tankLedger[p]=n*factor end
 a.model:SetAttribute("Health",a.hp) a.label.Text=tostring(math.ceil(a.hp))
end
local elapsed,scanClock,popClock=0,math.huge,0
local list={}
Run.Heartbeat:Connect(function(dt)
 elapsed+=dt if elapsed<1/AI.Frequency then return end
 local step=math.min(elapsed,.1) elapsed=0
 scanClock+=step popClock+=step
 if scanClock>=AI.TargetScan then list=tanks() scanClock=0 end
 local now=os.clock()
 if popClock>=AI.PopulationScan then
  popClock=0
  for _,p in profiles do
   if p.boss then continue end
   local n=0 for _,v in list do if v.zone==p.zone then n+=1 end end
   local t=tuning[p.zone]
   if now>=(nextSpawn[p] or 0) then fillRegion(p,p.elite and p.population or math.min(t[4],t[3]+math.max(0,n-1))) end
  end
 end
 stepIce(step)
 local warnings={}
 for a in pairs(actors) do if a.state=="Telegraph" or a.state=="Attack" then warnings[a.roomId or a.profile.zone]=(warnings[a.roomId or a.profile.zone] or 0)+1 end end
 for a in pairs(actors) do
  local p=a.profile
  if (p.normalAttack or p.elite or p.boss) and (not a.model.Parent or not a.core.Parent) then
   if p.boss then BossAttack.clear(a);BossAttack.clearBolts(a);actors[a]=nil;byPart[a.core]=nil;continue end
   if p.elite then EliteAttack.clear(a) else NormalAttack.clear(a) end
   actors[a]=nil byPart[a.core]=nil
   continue
  end
  local target,best=nil,a.state=="Idle" and p.awareness or p.leash
  for _,v in list do
   local distance=flat(a.core.Position,v.root.Position).Magnitude
   if valid(v,p,a) and distance<best and flat(a.home,v.root.Position).Magnitude<=p.leash then target=v best=distance end
  end
  a.moving=0
  if p.boss then
   local serverNow=workspace:GetServerTimeNow()
   BossAttack.stepBolts(a,list,serverNow,valid,Damage.ToHumanoid)
   if a.bossAction then
    if target then BossAttack.step(a,list,serverNow,valid,Damage.ToHumanoid,state)
    else BossAttack.clear(a);BossAttack.clearBolts(a);state(a,"Chase",now) end
    animate(a,step,now)
    continue
   end
  end
  if a.roomId and not target then continue end
  if a.eliteAction then
   if target then EliteAttack.step(a,now,step,list,valid,Damage.ToHumanoid,state,bolts)
   else EliteAttack.clear(a) state(a,"Return",now) end
   animate(a,step,now)
   continue
  end
  if a.normalAction then
   if target then
    NormalAttack.step(a,now,step,list,valid,Damage.ToHumanoid,state)
   else
    NormalAttack.clear(a)
    state(a,"Return",now)
   end
   animate(a,step,now)
   continue
  end
  if a.state=="Return" then
   move(a,a.home,p.speed*AI.ReturnSpeed,step) heal(a,step,now)
   if flat(a.core.Position,a.home).Magnitude<.2 and a.hp>=p.hp then
    a.ledger={} a.tankLedger={} a.model:SetAttribute("EncounterId",Http:GenerateGUID(false)) state(a,"Idle",now)
   end
  elseif not target then
   if a.state~="Idle" or a.hp<p.hp then state(a,"Return",now) else continue end
  elseif a.state=="Idle" then state(a,"Alert",now)
  elseif a.state=="Alert" then
   if now-a.stateAt>=AI.Alert then state(a,"Chase",now) end
  elseif a.state=="Chase" then
   -- Ranged and stand-off profiles otherwise hold position forever behind a wall.
   if WorldCollision.occluded(a.core.Position,target.root.Position) then
    move(a,target.root.Position,p.speed,step)
    animate(a,step,now)
    continue
   end
   if p.elite then
    local attack,kind=EliteAttack.select(a,best,now)
    if attack and (warnings[p.zone] or 0)<AI.MaxConcurrentWarnings then
     EliteAttack.begin(a,target,attack,kind,now,state)
     warnings[p.zone]=(warnings[p.zone] or 0)+1
    else EliteAttack.space(a,target.root.Position,step,move,now) end
    animate(a,step,now)
    continue
   end
   if p.boss then
    local serverNow=workspace:GetServerTimeNow()
    local attack,kind=BossAttack.select(a,best,serverNow)
    local started=false
    if attack and (warnings[a.roomId] or 0)<AI.MaxConcurrentWarnings then
     if not BossAttack.face(a,target.root.Position,step,kind) then animate(a,step,now);continue end
     started=BossAttack.begin(a,target,attack,kind,serverNow,state)
     local d=p.bossDefinition
     if not started and kind=="Special" and BossAttack.basicReady(a,best,serverNow) then
      if BossAttack.face(a,target.root.Position,step,"Attack") then
       started=BossAttack.begin(a,target,d.basic,"Attack",serverNow,state)
      end
     end
    end
    if started then warnings[a.roomId]=(warnings[a.roomId] or 0)+1
    else BossAttack.space(a,target.root.Position,step,move) end
    animate(a,step,now)
    continue
   end
   local inReach=not p.normalAttack or NormalAttack.ready(p.normalAttack,best)
   if (best<=p.range and inReach and now-a.last>=p.cooldown) and (warnings[a.roomId or p.zone] or 0)<AI.MaxConcurrentWarnings then
    telegraph(a,target,now,false) warnings[a.roomId or p.zone]=(warnings[a.roomId or p.zone] or 0)+1
   elseif p.normalAttack then NormalAttack.space(a,target.root.Position,step,move)
   else move(a,target.root.Position,p.speed,step) end
  elseif a.state=="Telegraph" then
   if now>=a.strike then
    if a.warning then a.warning:Destroy() a.warning=nil end
    if a.specialAttack then a.lastSpecial=now else a.last=now end
    state(a,"Attack",now)
    if a.pattern=="Projectile" then
     -- A released bolt owns its cast until its own collision/removal. Its
     -- source may return, die, respawn or start another attack in that time.
     local cast=a.normalFX
     a.normalFX=nil
     launchIce(a.origin,a.aim,p,a.roomId,a.attackConfig,cast)
    elseif a.pattern=="Dash" then
     NormalSignal.send(a.normalFX,"Travel",{point=a.core.Position,duration=a.attackConfig and a.attackConfig.DashDuration or AI.DashDuration})
    else
     local cast=a.normalFX
     NormalSignal.send(cast,"Release",{point=cast and cast.data.center})
     for _,v in list do
      if valid(v,p,a) and flat(a.center,v.root.Position).Magnitude<=a.radius then
       NormalSignal.damage(cast,v.player,v.hum,a.attackDamage,Damage.ToHumanoid,v.root.Position)
      end
     end
     NormalSignal.finish(cast)
     a.normalFX=nil
    end
   end
  elseif a.state=="Attack" then
   if a.pattern=="Dash" then
    move(a,a.origin+a.direction*(a.attackConfig and a.attackConfig.DashRange or AI.DashRange),a.attackConfig and a.attackConfig.DashSpeed or AI.DashSpeed,step,nil,true)
    for _,v in list do
     if valid(v,p,a) and not a.hit[v.player] and flat(a.core.Position,v.root.Position).Magnitude<(a.attackConfig and a.attackConfig.Radius or normalDashRadius) and not WorldCollision.occluded(a.core.Position,v.root.Position) then
      a.hit[v.player]=true
      NormalSignal.damage(a.normalFX,v.player,v.hum,a.attackDamage,Damage.ToHumanoid,v.root.Position)
     end
    end
   end
   if now-a.stateAt>=(a.pattern=="Dash" and (a.attackConfig and a.attackConfig.DashDuration or AI.DashDuration) or AI.TargetScan) then
    if a.pattern=="Dash" then
     NormalSignal.finish(a.normalFX,"Stop",{point=a.core.Position})
     a.normalFX=nil
    end
    state(a,"Recovery",now)
   end
  elseif a.state=="Recovery" and now-a.stateAt>=(a.attackConfig and a.attackConfig.Recovery or AI.Recovery) then state(a,"Chase",now) end
  animate(a,step,now)
 end
end)

