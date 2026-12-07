local Players=game:GetService("Players")
local Inventory=require(script.Parent.TankInventory)
local Economy=require(script.Parent.TankEconomy)
local Config=require(game.ReplicatedStorage.Shared.Config.TankSkillConfig)
local TankConfig=require(game.ReplicatedStorage.Shared.Config.TankConfig)
local Damage=require(script.Parent.DamageService)
local Combat=require(script.Parent.CombatService)
local S={} local counts={} local cooldowns={} local epochs={} local lastRequest={} local provider
function S.BindTank(callback) provider=callback end
local function tankFor(p)
 local tank=provider and provider(p)
 if not tank or not tank.root.Parent or tank.root.Parent~=p.Character or tank.hum.Health<=0 or not p:GetAttribute("DrivingTank") or Economy.Get(p)==nil then return end
 if p:GetAttribute("BossSpectator") or p:GetAttribute("BossRoomId") and (not p:GetAttribute("BossCombatActive") or workspace:GetServerTimeNow()>(p:GetAttribute("BossDeadline") or 0)) then return end
 return tank
end
local function unlocked(p,id)
 local vehicle=Inventory.Selected(p)
 local skills=Inventory.Skills(p,vehicle)
 for _,entry in skills do if entry.id==id then return entry.unlocked and entry.implemented end end
 return false
end
local castSequence=0
local function emit(p,kind,origin,target,context)
 local remote=game.ReplicatedStorage.TankRobotNet:FindFirstChild("TankSkillFX")
 if remote then remote:FireAllClients(kind,origin,target,p.UserId,context) end
end
local function cannonFXOrigin(tank)
 local offset=tank.visualSettings and tank.visualSettings.SkillMuzzle
 return offset and tank.body.CFrame:PointToWorldSpace(offset) or tank.root.Position
end
function S.ResolveNormalHit(player,baseDamage)
 if not unlocked(player,"PrecisionShell") then return Damage.Calculate(baseDamage,1),false end
 local id=Inventory.Selected(player)
 local key=counts[player]
 if not key or key.id~=id then key={id=id,hits=0} counts[player]=key end
 key.hits+=1
 local cfg=Config.Definitions.PrecisionShell
 player:SetAttribute("PrecisionHitCount",key.hits%cfg.HitEvery)
 if key.hits%cfg.HitEvery~=0 then return Damage.Calculate(baseDamage,1),false end
 local tier=TankConfig.Definitions[id].Tier
 return Damage.Calculate(baseDamage,1+cfg.DamageBonus[tier]),true
end
function S.Cancel(player)
 epochs[player]=(epochs[player] or 0)+1
 local vehicle=provider and provider(player)
 if vehicle and vehicle.model.Parent then
  emit(player,"Cancel",vehicle.root.Position,nil,{model=vehicle.model,epoch=epochs[player]})
 end
 player:SetAttribute("TankOverdriveUntil",0)
 player:SetAttribute("TankOverdriveDamage",0)
 player:SetAttribute("TankOverdriveSpeed",0)
end
function S.Reset(player)
 counts[player]=nil player:SetAttribute("PrecisionHitCount",0) S.Cancel(player)
end
function S.Snapshot(player)
 local id=Inventory.Selected(player)
 local skills,total=Inventory.Skills(player,id)
 local cd=cooldowns[player] or {}
 for _,entry in skills do
  local cfg=Config.Definitions[entry.id]
  entry.untilTime=cd[entry.id] or 0 entry.activation=cfg.ActivationType entry.key=cfg.Key
 end
 return {skills=skills,total=total,tankId=id,stats=Inventory.Stats(player,id),now=workspace:GetServerTimeNow(),
 driving=tankFor(player)~=nil,overdriveUntil=player:GetAttribute("TankOverdriveUntil") or 0}
end
function S.RequestManual(player,id,target)
 local now=workspace:GetServerTimeNow()
 if now-(lastRequest[player] or -math.huge)<Config.RequestInterval then return false,"요청이 너무 빠릅니다." end
 lastRequest[player]=now
 if type(id)~="string" then return false,"잘못된 스킬" end
 local cfg=Config.Definitions[id]
 local tank=tankFor(player)
 if not tank then return false,"전차 탑승 중에 사용하세요." end
 if not cfg or cfg.ActivationType~="Manual" or not unlocked(player,id) then return false,"아직 해금되지 않은 스킬입니다." end
 local cd=cooldowns[player] or {} cooldowns[player]=cd
 if now<(cd[id] or 0) then return false,"재사용 대기 중입니다." end
 local targeted=cfg.TargetingRules~="Self"
 if targeted and not Combat.Validate(player,target,cfg.Range,cfg.ApplicableEnemyTypes) then return false,"사거리 안의 보이는 몬스터를 지정하세요." end
 if id=="EmergencyRepair" and tank.hum.Health>=tank.hum.MaxHealth then return false,"체력이 가득 차 있습니다." end
 local tier=TankConfig.Definitions[tank.id].Tier
 local stats=Inventory.Stats(player,tank.id)
 local epoch=epochs[player] or 0
 local function stillValid() return tankFor(player)==tank and (epochs[player] or 0)==epoch end
 castSequence+=1
 local cast=castSequence
 local room=player:GetAttribute("BossRoomId")
 local function fx(kind,origin,point,details)
  local data=details or {}
  data.cast=cast
  data.skill=id
  data.tank=tank.id
  data.model=tank.model
  data.room=room
  data.epoch=epoch
  data.time=workspace:GetServerTimeNow()
  emit(player,kind,origin,point,data)
 end
 cd[id]=now+cfg.Cooldown
 if id=="EmergencyRepair" then
  local previousHealth=tank.hum.Health
  Damage.Heal(tank.hum,cfg.HealFraction[tier])
  Inventory.SetHull(player,tank.id,tank.hum.Health)
  if tank.hum.Health>previousHealth then fx("Repair",tank.root.Position,nil) end
 elseif id=="Overdrive" then
  local untilTime=now+cfg.DurationByTier[tier]
  player:SetAttribute("TankOverdriveDamage",cfg.DamageBonus[tier])
  player:SetAttribute("TankOverdriveSpeed",cfg.AttackSpeedBonus[tier])
  player:SetAttribute("TankOverdriveUntil",untilTime)
  fx("Overdrive",tank.root.Position,nil,{endsAt=untilTime})
  task.delay(cfg.DurationByTier[tier],function()
   if player.Parent and player:GetAttribute("TankOverdriveUntil")==untilTime then player:SetAttribute("TankOverdriveUntil",0) end
  end)
 elseif id=="MissileBarrage" then
  local damage=Damage.Calculate(stats.Damage,cfg.DamageMultiplierByTier[tier])
  local spacing=cfg.Count>1 and cfg.Duration/(cfg.Count-1) or 0
  for i=1,cfg.Count do
   task.delay((i-1)*spacing,function()
    if not stillValid() or not Combat.Validate(player,target,cfg.Range,cfg.ApplicableEnemyTypes) then return end
    local origin=tank.root.Position+Vector3.new(0,1,0)
    local point=target.Position
    local mount=tank.visualSettings and tank.visualSettings.MissileMount
    local duration=(point-origin).Magnitude/cfg.ProjectileSpeed
    fx("Missile",mount and tank.body.CFrame:PointToWorldSpace(mount) or origin,point,{index=i,duration=duration,bodyFrame=tank.body.CFrame})
    task.delay(duration,function()
     if stillValid() then
      local contact=target.Position
      if Combat.Strike(player,target,damage,id,cfg.Range,cfg.ApplicableEnemyTypes) then
       fx("MissileContact",contact,nil,{index=i})
      end
     end
    end)
   end)
  end
 elseif id=="QuantumCannon" then
  fx("Charge",cannonFXOrigin(tank),target.Position,{duration=cfg.Duration})
  task.delay(cfg.Duration,function()
   if not stillValid() or not Combat.Validate(player,target,cfg.Range,cfg.ApplicableEnemyTypes) then return end
   local adjacent=Combat.Nearby(player,target,cfg.Radius,cfg.MaxTargets)
   local point=target.Position
   local damage=Damage.Calculate(stats.Damage,cfg.DamageMultiplier)
   if Combat.Strike(player,target,damage,id,cfg.Range,cfg.ApplicableEnemyTypes) then
    fx("Quantum",cannonFXOrigin(tank),point)
    for index,other in adjacent do
     local contact=other.Position
     if Combat.AreaStrike(player,other,Damage.Calculate(damage,cfg.SecondaryMultiplier),id,point,cfg.Radius,cfg.ApplicableEnemyTypes,target) then
      fx("QuantumSecondary",contact,point,{index=index})
     end
    end
   end
  end)
 end
 return true,cfg.Name.." 사용"
end
Players.PlayerRemoving:Connect(function(p) counts[p]=nil cooldowns[p]=nil epochs[p]=nil lastRequest[p]=nil end)
return S
