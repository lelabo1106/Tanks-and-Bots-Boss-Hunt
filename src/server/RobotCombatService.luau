local Players=game:GetService("Players")
local Inventory=require(script.Parent.RobotInventory)
local Accessories=require(script.Parent.AccessoryInventory)
local Combat=require(script.Parent.CombatService)
local Damage=require(script.Parent.DamageService)
local Config=require(game.ReplicatedStorage.Shared.Config.RobotConfig)
local Skills=require(game.ReplicatedStorage.Shared.Config.RobotSkillConfig)
local Motion=require(script.Parent.RobotMotionSignal)
local VFX=require(script.Parent.RobotVFXSignal)
local Service={}
local contexts,memory,targets,networks,weakness,sharedCooldowns,lastRequest,epochs={},{},{},{},{},{},{},{}
local function active(p)
 local c=p.Character local h=c and c:FindFirstChildOfClass("Humanoid")
 return p.Parent==Players and p:GetAttribute("DrivingTank")==true and h and h.Health>0 and not p:GetAttribute("BossSpectator")
  and (not p:GetAttribute("BossRoomId") or p:GetAttribute("BossCombatActive")==true and workspace:GetServerTimeNow()<=(p:GetAttribute("BossDeadline") or 0))
end
local function skill(robot,id)
 if not robot then return end
 for _,s in Skills.Definitions[robot.kind] do if s.id==id and robot.stars>=s.star then return s end end
end
function Service.Stats(p,robot)
 local b=Accessories.Bonuses(p)
 local d,i,r=Inventory.CombatStats(robot,b)
 return d,i,r,1+(b.RobotSpeed or 0)
end
function Service.Register(p,robot,state)
 contexts[p]=contexts[p] or {} memory[p]=memory[p] or {}
 local m=memory[p][robot.id]
 if not m then m={nextAt=os.clock()+Config.Follow.InitialAttackDelay,hits=0,skillAt={}} memory[p][robot.id]=m end
 local c=contexts[p][robot.id] or {}
 c.robot=robot c.state=state c.memory=m contexts[p][robot.id]=c
 Motion.CheckShield(state,p)
 return c
end
function Service.Unregister(p,id) if contexts[p] then contexts[p][id]=nil end end
function Service.RecordTankTarget(p,target) targets[p]={target=target,at=os.clock()} end
function Service.TankMultiplier(p,target)
 local w=weakness[p]
 return w and w.target==target and os.clock()<w.untilTime and 1+w.bonus or 1
end
function Service.Cancel(p)
 epochs[p]=(epochs[p] or 0)+1
 targets[p]=nil networks[p]=nil weakness[p]=nil
 for _,c in contexts[p] or {} do
  if c.state.attack then Motion.Attack(c.state,"Cancel") end
  c.state.attack=nil
  c.visualTarget=nil
  c.visualLink=nil
  VFX.send(p,c.state.model,"Clear")
  Motion.EndSkill(c.state)
  c.state.model:SetAttribute("VisualSkillUntil",0)
 end
 Damage.ClearShield(p)
end
local function preferred(p,robot)
 local priority=0
 for _,s in Skills.Definitions[robot.kind] do if robot.stars>=s.star then priority=math.max(priority,s.PrioritySeconds or 0) end end
 local t=targets[p]
 if t and os.clock()-t.at<priority then return t.target end
 local n=networks[p]
 if n and os.clock()<n.untilTime then return n.target,n.provider end
end
function Service.Begin(p,id,now)
 local c=contexts[p] and contexts[p][id]
 if not c or not active(p) or not Inventory.IsFollowing(p,id) or c.memory.supernovaPending or now<c.memory.nextAt then return end
 local robot=c.robot local _,interval,range=Service.Stats(p,robot)
 local search=Config.Follow.SearchInterval
 local tracking=skill(robot,"NovaTracking")
 if tracking then search/=1+tracking.SearchSpeedBonus end
 c.memory.nextAt=now+search
 local origin=c.state.position+Vector3.new(0,Config.Follow.OriginHeight,0)
 local priorityTarget,provider=preferred(p,robot)
 local target=Combat.Find(p,origin,range,priorityTarget)
 local trackingId=robot.kind.."Tracking"
 local trackingDef=skill(robot,trackingId)
 local tracked=target
 -- Concentrated tracking follows the tank's recent target. A network preference
 -- is a separate skill and has its own recipient cue.
 if robot.kind=="Vanguard" and (target~=priorityTarget or provider) then tracked=nil end
 if trackingDef and c.visualTarget~=tracked then
  c.visualTarget=tracked
  VFX.send(p,c.state.model,"Track",{skill=trackingId,target=tracked,point=tracked and tracked.Position,origin=origin})
 end
 local linked=provider and provider~=c.state.model and target==priorityTarget and target
 if linked and (linked~=c.visualLink or provider~=c.visualProvider) and provider.Parent then
  VFX.send(p,c.state.model,"NetworkUse",{target=linked,providerModel=provider,point=linked.Position})
 end
 c.visualLink=linked
 c.visualProvider=provider
 if target then
  c.memory.nextAt=now+interval
  Motion.Attack(c.state,"Prepare",target.Position,workspace:GetServerTimeNow()+Config.Follow.RaiseTime)
  return {target=target,lastPoint=target.Position,started=now}
 end
end
local function ready(c,s,now)
 return not (s.id=="NovaSupernova" and c.memory.supernovaPending) and now>=(c.memory.skillAt[s.id] or 0)
end
local function extra(p,target,point,amount,list,s)
 local hitPoints={}
 for _,other in list do
  local hitPoint=other.Position
  if Combat.AreaStrike(p,other,Damage.Calculate(amount,s.Multiplier),s.id,point,s.Radius or s.Length+s.Width,s.Classes,target,"Robot") then
   table.insert(hitPoints,hitPoint)
  end
 end
 return hitPoints
end
function Service.NormalAttack(p,id,target,origin)
 local c=contexts[p] and contexts[p][id]
 if not c or not active(p) or not Inventory.IsFollowing(p,id) then return end
 local robot=c.robot local amount,_,range=Service.Stats(p,robot)
 if not Combat.Validate(p,target,range,nil,origin) then return end
 local now=os.clock() local point=target.Position local class=Combat.Class(target)
 local effects={}
 for _,s in Skills.Definitions[robot.kind] do
  if robot.stars<s.star then continue end
  if s.id=="VanguardPierce" and class=="Normal" and ready(c,s,now) then
   local list=Combat.LineTargets(p,origin,target,s.Length,s.Width,s.MaxTargets,s.Classes)
   if #list>0 then table.insert(effects,{s=s,list=list}) end
  elseif (s.id=="SentinelArea" or s.id=="NovaPlasma") and ready(c,s,now) then
   local list=Combat.Nearby(p,target,s.Radius,s.MaxTargets,s.Classes)
   if #list>0 then table.insert(effects,{s=s,list=list}) end
  end
 end
 local previousHits=c.memory.hits
 if not Combat.Strike(p,target,Damage.Calculate(amount),nil,range,nil,"Robot",origin) then return end
 c.memory.hits+=1
 local appliedSkills={}
 local hits={}
 local slowUntil,networkUntil,weaknessUntil
 for _,s in Skills.Definitions[robot.kind] do
  if robot.stars<s.star then continue end
  if s.Slow and class=="Normal" then
   local eligible=s.EveryHits and previousHits>0 and previousHits%(s.EveryHits+1)==s.EveryHits or not s.EveryHits and ready(c,s,now)
   if eligible then
    local actor=target.Parent
    local oldExpiry=actor and actor:GetAttribute("SlowUntil")
    if Combat.Slow(p,target,s.Slow,s.Duration) then
     if s.Cooldown then c.memory.skillAt[s.id]=now+s.Cooldown end
     -- The adapter accepts a weaker slow without replacing an active stronger slow.
     if actor and actor:GetAttribute("SlowUntil")~=oldExpiry then
      slowUntil=actor:GetAttribute("SlowUntil")
      table.insert(appliedSkills,s.id)
     end
    end
   end
  elseif s.id=="NovaNetwork" and target.Parent then
   networks[p]={target=target,untilTime=now+s.Duration,provider=c.state.model}
   networkUntil=workspace:GetServerTimeNow()+math.max(0,networks[p].untilTime-os.clock())
   table.insert(appliedSkills,s.id)
  elseif s.id=="NovaWeakness" and Combat.Class(target) then
   sharedCooldowns[p]=sharedCooldowns[p] or {}
   if now>=(sharedCooldowns[p].NovaWeakness or 0) then
    sharedCooldowns[p].NovaWeakness=now+s.Cooldown weakness[p]={target=target,untilTime=now+s.Duration,bonus=s.DamageBonus}
    weaknessUntil=workspace:GetServerTimeNow()+math.max(0,weakness[p].untilTime-os.clock())
    table.insert(appliedSkills,s.id)
   end
  end
 end
 for _,e in effects do
  c.memory.skillAt[e.s.id]=now+e.s.Cooldown
  local points=extra(p,target,point,amount,e.list,e.s)
  if #points>0 then hits[e.s.id]=points table.insert(appliedSkills,e.s.id) end
 end
 Motion.Attack(c.state,"Fire",point,nil,appliedSkills)
 VFX.send(p,c.state.model,"Basic",{origin=c.state.visualMuzzle or origin,point=point,target=target,skills=appliedSkills,hits=hits,
  slowUntil=slowUntil,weaknessUntil=weaknessUntil,networkUntil=networkUntil,
  trackingSkill=robot.kind=="Nova" and c.visualTarget==target and "NovaTracking" or nil})
 return point
end
function Service.Request(p,id,target)
 local now=os.clock()
 if now-(lastRequest[p] or -math.huge)<Skills.RequestInterval then return false,"요청이 너무 빠릅니다." end
 lastRequest[p]=now
 if not active(p) then return false,"전차에 탑승한 뒤 사용하세요." end
 if id~="GuardShield" and id~="SentinelShield" and id~="NovaSupernova" then return false,"잘못된 스킬입니다." end
 sharedCooldowns[p]=sharedCooldowns[p] or {}
 local shared=sharedCooldowns[p]
 local eligible={}
 for robotId,c in contexts[p] or {} do
  local owned=Inventory.GetOwned(p,robotId)
  local s=skill(owned,id)
  if s and Inventory.IsFollowing(p,robotId) then
   c.robot=owned
   table.insert(eligible,{c=c,s=s})
  end
 end
 table.sort(eligible,function(a,b)
  if a.c.robot.number~=b.c.robot.number then return a.c.robot.number<b.c.robot.number end
  return a.c.robot.id<b.c.robot.id
 end)
 if #eligible==0 then return false,"해당 스킬을 해금한 동행 로봇이 없습니다." end
 if id~="NovaSupernova" then
  local s=eligible[1].s
  if Damage.Shield(p) then return false,"기존 실드가 끝난 뒤 사용하세요." end
  if now<(shared[id] or 0) then return false,"실드 재사용 대기 중입니다." end
  if not Damage.GiveShield(p,p.Character:FindFirstChildOfClass("Humanoid"),s.Fraction,s.Duration,id,eligible[1].c.state.model) then return false,"실드를 사용할 수 없습니다." end
  shared[id]=now+s.Cooldown
  local visual=eligible[1].c.state.model
  visual:SetAttribute("VisualSkill",id)
  local untilTime=p:GetAttribute("TankShieldUntil")
  visual:SetAttribute("VisualSkillUntil",untilTime)
  Motion.Skill(eligible[1].c.state,"Hold",id,nil,untilTime)
  VFX.send(p,visual,"ShieldStart",{skill=id,untilTime=untilTime})
  return true,"실드 적용"
 end
 for _,entry in eligible do
  local c,s=entry.c,entry.s
  local amount,interval,range=Service.Stats(p,c.robot)
  local origin=c.state.position+Vector3.new(0,Config.Follow.OriginHeight,0)
  if not ready(c,s,now) or not Combat.Validate(p,target,range,s.Classes,origin) then continue end
  local epoch=epochs[p] or 0
  local previousNextAt=c.memory.nextAt
  c.memory.supernovaPending=true
  c.state.model:SetAttribute("VisualSkill",id)
  local untilTime=workspace:GetServerTimeNow()+s.ChargeTime
  c.state.model:SetAttribute("VisualSkillUntil",untilTime)
  if c.state.attack then Motion.Attack(c.state,"Cancel") end
  Motion.Skill(c.state,"Prepare",id,target.Position,untilTime)
  VFX.send(p,c.state.model,"NovaCharge",{origin=c.state.visualMuzzle or origin,point=target.Position,target=target,untilTime=untilTime})
  c.memory.nextAt=now+s.ChargeTime+interval
  c.state.attack=nil -- replaces one scheduled normal attack
  task.delay(s.ChargeTime,function()
   local function abort()
    VFX.send(p,c.state.model,"NovaCancel")
    c.state.model:SetAttribute("VisualSkillUntil",0)
    Motion.EndSkill(c.state)
    c.memory.supernovaPending=nil
    c.memory.nextAt=previousNextAt
   end
   if not active(p) or (epochs[p] or 0)~=epoch or not Inventory.IsFollowing(p,c.robot.id) or not skill(Inventory.GetOwned(p,c.robot.id),id) or not contexts[p] or contexts[p][c.robot.id]~=c then abort() return end
   local currentOrigin=c.state.position+Vector3.new(0,Config.Follow.OriginHeight,0)
   if not Combat.Validate(p,target,range,s.Classes,currentOrigin) then abort() return end
   local class=Combat.Class(target) local damage
   if class=="Boss" then damage=Damage.Calculate(amount,s.BossMultiplier)
   else
    local maxRobot=table.clone(c.robot) maxRobot.level=Config.LevelCaps[c.robot.tier] maxRobot.stars=Config.MaxStars
    local maximum=Inventory.CombatStats(maxRobot)
    damage=Damage.Calculate(s.NormalMaxDamage,amount/maximum)
   end
   local point=target.Position local list=Combat.Nearby(p,target,s.Radius,s.MaxTargets,s.SecondaryClasses)
   if Combat.Strike(p,target,damage,id,range,s.Classes,"Robot",currentOrigin) then
    c.memory.skillAt[id]=os.clock()+s.Cooldown
    c.memory.supernovaPending=nil
    Motion.Skill(c.state,"Fire",id,point)
    local hitPoints={}
    for _,other in list do
     local hitPoint=other.Position
     if Combat.AreaStrike(p,other,Damage.Calculate(damage,s.SecondaryMultiplier),id,point,s.Radius,s.SecondaryClasses,target,"Robot") then
      table.insert(hitPoints,hitPoint)
     end
    end
    VFX.send(p,c.state.model,"NovaFire",{origin=c.state.visualMuzzle or currentOrigin,point=point,target=target,hits={[id]=hitPoints}})
   else abort() end
  end)
  return true,("Nova #%03d 초신성 포격 준비"):format(c.robot.number)
 end
 return false,"유효한 목표 또는 준비된 Nova가 없습니다. 쿨타임은 소모되지 않았습니다."
end
function Service.Snapshot(p)
 local now=os.clock() local shared=sharedCooldowns[p] or {} local nova={} local available={}
 local driving=active(p)==true
 -- Eligibility comes from authoritative owned/equipped data, never a stale follower model.
 if driving then
  for _,assignment in Inventory.Assignments(p) or {} do
   local robot=Inventory.GetOwned(p,assignment.robot.id)
   if not robot or not Inventory.IsFollowing(p,robot.id) then continue end
   for _,s in Skills.Definitions[robot.kind] do
    if s.Manual and robot.stars>=s.star then available[s.id]=true end
   end
   local s=skill(robot,"NovaSupernova")
   if s then
    local m=memory[p] and memory[p][robot.id]
    local remaining=math.max(0,(m and m.skillAt.NovaSupernova or 0)-now)
    table.insert(nova,{id=robot.id,number=robot.number,remaining=remaining,
     untilTime=remaining>0 and workspace:GetServerTimeNow()+remaining or 0,
     pending=m and m.supernovaPending==true or false,cooldown=s.Cooldown})
   end
  end
 end
 table.sort(nova,function(a,b) if a.number~=b.number then return a.number<b.number end return a.id<b.id end)
 local shield=Damage.Shield(p)
 return {driving=driving,serverTime=workspace:GetServerTimeNow(),available=available,guard=math.max(0,(shared.GuardShield or 0)-now),sentinel=math.max(0,(shared.SentinelShield or 0)-now),
 nova=nova,shieldHP=shield and shield.hp or 0,weaknessCooldown=math.max(0,(shared.NovaWeakness or 0)-now)}
end
Players.PlayerRemoving:Connect(function(p)
 contexts[p]=nil memory[p]=nil targets[p]=nil networks[p]=nil weakness[p]=nil sharedCooldowns[p]=nil lastRequest[p]=nil epochs[p]=nil
end)
return Service
