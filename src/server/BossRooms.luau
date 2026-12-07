local Players=game:GetService("Players")
local Http=game:GetService("HttpService")
local Run=game:GetService("RunService")
local RS=game.ReplicatedStorage
local Economy=require(script.Parent.TankEconomy)
local Bases=require(script.Parent.PersonalBases)
local Robots=require(script.Parent.RobotInventory)
local Extras=require(script.Parent.AccountExtras)
local Damage=require(script.Parent.DamageService)
local Encounter=require(script.Parent.BossEncounter)
local Rewards=require(script.Parent.BossRewards)
local Journal=require(script.Parent.BossJournal)
local Collision=require(script.Parent.BossRoomCollision)
local combat=script.Parent:WaitForChild("MonsterCombat")
local create=combat:WaitForChild("CreateBoss") local close=combat:WaitForChild("CloseBoss")
local reset=script.Parent.TankController:WaitForChild("ResetTankCombat")
local forceExit=script.Parent.TankController:WaitForChild("ForceExit")
local checkpoint=script.Parent.PlayerData:WaitForChild("BossCheckpoint")
local Zones=require(RS.ZoneConfig)
local Settings=require(RS.Shared.Config.BossConfig)
local Accessories=require(RS.AccessoryConfig)
local Notice=require(RS.Shared.Utilities.TimedNotice)
local function resultNotice(p,id,message)
 p:SetAttribute("BossResult",message) -- retained detail, separate from transient presentation
 Notice.Publish(p,"BossResultNotice",id,message)
end
local rooms,member,slots={},{},{}
-- Contains only outcomes for which no durable acknowledgement has been observed.
local pendingOutcomes={}
local shutdownDeadline
local remote=RS.TankRobotNet:WaitForChild("BossRequest")
local arenas=Instance.new("Folder",workspace) arenas.Name="BossArenas"
local function alive(p)
 local h=p.Character and p.Character:FindFirstChildOfClass("Humanoid")
 return h and h.Health>0 and p:GetAttribute("DrivingTank")==true and not p:GetAttribute("BossSpectator")
end
local function sendHome(p)
 if p.Parent~=Players then return end
 reset:Invoke(p)
 p:SetAttribute("BossRoomId",nil) p:SetAttribute("BossZone",nil)
 p:SetAttribute("BossCombatActive",false) p:SetAttribute("BossSpectator",false) p:SetAttribute("BossDeadline",nil)
 local base=Bases.Get(p)
 if p.Character and base then p.Character:PivotTo(base.TravelArrival.CFrame*CFrame.new(0,4,0)) end
end
local nearPortal
local function snapshot(p)
 local result={rooms={},cooldowns=Extras.Get(p).cooldowns,serverUTC=os.time(),zones=Settings.EnabledZones,eligibility={}}
 local count=0 for _ in rooms do count+=1 end
 for _,zone in Settings.EnabledZones do
  local reason=member[p] and "이미 참가한 방이 있습니다."
   or not nearPortal(p,zone) and "해당 지역 보스 포탈 근처로 이동하세요."
   or not Encounter.CanEnter(Extras.Get(p).cooldowns,zone,os.time()) and "개인 클리어 대기시간이 남아 있습니다."
   or count>=Settings.MaxWaitingRooms and "대기실이 가득 찼습니다." or nil
  result.eligibility[zone]={canCreate=reason==nil,reason=reason}
 end
 for _,r in rooms do
  if not r.private or r==member[p] or r.invites[p.UserId] then
   local people={}
   for _,v in r.players do table.insert(people,{id=v.UserId,name=v.DisplayName,ready=r.ready[v]==true,spectator=v:GetAttribute("BossSpectator")==true}) end
   local e=r.encounter
   -- Read-only UI eligibility mirrors the existing request gates below.
   local joinReason=member[p] and "이미 참가한 방이 있습니다."
    or r.state~="WAITING" and "대기 중인 방만 참가할 수 있습니다."
    or r.private and not r.invites[p.UserId] and "초대가 필요합니다."
    or not nearPortal(p,r.zone) and "해당 지역 보스 포탈로 이동하세요."
    or not Encounter.CanEnter(Extras.Get(p).cooldowns,r.zone,os.time()) and "개인 클리어 대기시간이 남아 있습니다."
    or #r.players>=Settings.MaxPlayers and "방 정원이 가득 찼습니다." or nil
   local startReason=r.players[1]~=p and "방장만 시작할 수 있습니다." or r.state~="WAITING" and "전투 진행 중입니다." or nil
   if not startReason then
    for _,v in r.players do
     if not alive(v) or v~=p and not r.ready[v] then startReason="모두 전차에 탑승하고 준비를 완료하세요." break end
     if not Encounter.CanEnter(Extras.Get(v).cooldowns,r.zone,os.time()) then startReason="참가자의 개인 클리어 대기시간이 남아 있습니다." break end
    end
    if not startReason then
     local free=false for i=1,Settings.MaxArenas do if not slots[i] then free=true break end end
     if not free then startReason="전투장이 사용 중입니다. 잠시 후 시작하세요." end
    end
   end
   table.insert(result.rooms,{id=r.id,name=r.name,zone=r.zone,host=r.players[1] and r.players[1].UserId,players=people,state=r.state,
    hp=e.hp or Settings.Definitions[r.zone].hp,maxHP=e.maxHP or Settings.Definitions[r.zone].hp,deadline=e.deadline,
    contribution=e.ledger[p.UserId] or 0,private=r.private,startN=e.startN,development=e.development==true,canJoin=joinReason==nil,joinReason=joinReason,canStart=startReason==nil,startReason=startReason})
  end
 end
 result.current=member[p] and member[p].id result.result=p:GetAttribute("BossResult")
 return result
end
nearPortal=function(p,zone)
 local root=p.Character and p.Character:FindFirstChild("HumanoidRootPart")
 local field=workspace.TankRobotMap.Expedition[zone]
 local pad=field:FindFirstChild(zone.."AltarPortal") or field.Arrival
 return root and (root.Position-pad.Position).Magnitude<30
end
local function cleanup(r)
 if r.cleaned then return end r.cleaned=true
 close:Invoke(r.id) Encounter.Rooms[r.id]=nil
 if r.arena then r.arena:Destroy() end if r.slot then slots[r.slot]=nil end
 for _,p in r.players do if member[p]==r then member[p]=nil sendHome(p) end end
 r.state="CLOSED" rooms[r.id]=nil
end
local function settle(r,success)
 if r.resolving then return end
 r.resolving=true
 local e=r.encounter local now=workspace:GetServerTimeNow()
 if e.state=="ACTIVE" then e:Finish(success,now) end
 if not e.roster then e.roster=table.clone(e.order) e.startN=#e.roster e.maxHP=Settings.Definitions[r.zone].hp e.state="FAILURE" end
 if e.state~="SUCCESS" then e.state="FAILURE" end
 -- Freeze the roster, contributions and draw before any yielding reset/arena calls.
 local plan=Rewards.Build(e,Settings,Accessories.Items,os.time(),Random.new())
 r.plan=plan r.state="REWARD_PENDING"
 local needsCommit=not e.development and r.journalPrepared
 if needsCommit then pendingOutcomes[r.id]=r end
 task.spawn(function()
  if not needsCommit then
   for _,p in r.players do resultNotice(p,r.id..":terminal",e.development and (plan.success and "개발 테스트 성공 · 보상/쿨타임 없음" or "개발 테스트 종료 · 보상/쿨타임 없음") or "전투 준비 실패 · 보상/쿨타임 없음") end
   task.wait(Settings.ResultDuration) cleanup(r) return
  end
  -- The first durable terminal plan wins; retries never reroll.
  local durable, attempts
  attempts=0
  while not shutdownDeadline or os.clock()<shutdownDeadline do
   attempts+=1
   durable=Journal.Commit(r.id,plan)
   if durable then break end
   if attempts==1 then
    warn("TankRobot boss terminal journal unconfirmed",r.id)
    for _,p in r.players do resultNotice(p,r.id..":pending","전투 종료 · 결과 저장 확인 중") end
   end
   -- Back off during an outage, and wake promptly when shutdown begins.
   local retryAt=os.clock()+math.min(Settings.JournalRetry*attempts,60)
   while not shutdownDeadline and os.clock()<retryAt do task.wait(math.min(.5,math.max(0,retryAt-os.clock()))) end
   if shutdownDeadline then task.wait(math.min(Settings.JournalRetry,math.max(0,shutdownDeadline-os.clock()))) end
  end
  if not durable then return end
  pendingOutcomes[r.id]=nil
  r.plan=durable r.state=durable.success and "SUCCESS" or "FAILURE"
  for _,p in r.rosterPlayers or r.players do
   if p.Parent~=Players or Economy.Get(p)==nil then continue end
   local ok,saved=pcall(checkpoint.Invoke,checkpoint,p,"Apply",durable)
   local reward=durable.rewards[tostring(p.UserId)]
   local message=not durable.success and "보스전 실패 · 보상/쿨타임 없음" or not reward and "이탈 · 보상 자격 포기"
    or ("보스 클리어 · %d 코인"):format(reward.coins)..(reward.item and " · "..Accessories.Names[durable.rarity].." 액세서리 획득" or reward.fragment and " · "..Accessories.Names[durable.rarity].." 파편 1개" or "")
   if not ok or not saved then message=reward and "보스 클리어 결과 기록됨 · 보상 저장 대기" or "전투 결과 기록됨 · 개인 저장 대기" end
   resultNotice(p,r.id..":terminal",message)
  end
  task.wait(Settings.ResultDuration) cleanup(r)
 end)
 for _,p in table.clone(r.players) do
  if p.Parent==Players then p:SetAttribute("BossCombatActive",false) reset:Invoke(p) end
 end
 close:Invoke(r.id)
end
local function leave(p)
 local r=member[p] if not r then return end
 if not r.resolving and r.journalPrepared and (r.encounter.state=="SUCCESS" or r.encounter.state=="FAILURE") then
  settle(r,r.encounter.state=="SUCCESS")
 end
 r.encounter:Leave(p.UserId) member[p]=nil r.ready[p]=nil
 local i=table.find(r.players,p) if i then table.remove(r.players,i) end
 sendHome(p)
 if #r.players==0 then
  if r.state=="WAITING" then cleanup(r)
  elseif r.state=="PREPARING" then r.prepareAbandoned=true
  else settle(r,false) end
 end
end
Players.PlayerRemoving:Connect(leave)
local function spectate(r,p)
 local e=r.encounter
 if e.members[p.UserId]~="ACTIVE" then return end
 e:Spectate(p.UserId) p:SetAttribute("BossSpectator",true) p:SetAttribute("BossCombatActive",false)
 forceExit:Invoke(p) reset:Invoke(p) Robots.RecallFollowers(p)
 if p.Character and r.center then p.Character:PivotTo(CFrame.new(r.center+Vector3.new(0,18,112))) end
end
local function start(r,p)
 if r.players[1]~=p or r.state~="WAITING" then return false,"방장만 시작할 수 있습니다." end
 if #r.players<1 or #r.players>Settings.MaxPlayers then return false,"1~4명만 시작할 수 있습니다." end
 for _,v in r.players do
  if not alive(v) or v~=p and not r.ready[v] then return false,"모두 전차에 탑승하고 준비를 완료하세요." end
  if not Encounter.CanEnter(Extras.Get(v).cooldowns,r.zone,os.time()) then return false,"참가자의 개인 쿨타임이 남아 있습니다." end
 end
 local slot for i=1,Settings.MaxArenas do if not slots[i] then slot=i break end end
 if not slot then return false,"전투장이 사용 중입니다. 잠시 후 시작하세요." end
 r.state="PREPARING" slots[slot]=r.id r.slot=slot r.rosterPlayers=table.clone(r.players)
 local e=r.encounter
 e.development=Run:IsStudio() and Settings.Development.Enabled
 e:Start(0,os.time(),e.development and Settings.Development.MaxHP or nil) e.state="PREPARING" e.deadline=nil
 local expires=os.time()+Settings.TimeLimit+Settings.PendingExpiryGrace
 local ok,err=pcall(function()
  if not e.development then
   assert(Journal.Prepare(r.id,e.roster,expires),"journal prepare failed") r.journalPrepared=true
   for _,v in r.rosterPlayers do
    if r.prepareAbandoned then break end
    assert(checkpoint:Invoke(v,"Prepare",r.id,expires),"profile checkpoint failed")
   end
  end
  if r.prepareAbandoned then settle(r,false) return end
  if r.resolving or rooms[r.id]~=r then return end
  local center=Settings.Arena.Origin+Vector3.new(slot*Settings.Arena.Spacing,0,0) r.center=center
  -- Rotate the formation around the boss while keeping its spawn radius and spacing.
  local entranceAngle=({Desert=151,Snowfield=170,Toxic=143,Volcano=180})[r.zone] or 0
  local arrivalBasis=CFrame.Angles(0,math.rad(entranceAngle),0)
  local arena=Instance.new("Model") arena.Name="Room_"..r.id arena:SetAttribute("RoomId",r.id) r.arena=arena
  local floor=workspace.TankRobotMap.Expedition[r.zone].Floor:Clone()
  local size=Settings.Arena.Size
  floor.Size=Vector3.new(size,2,size) floor.Position=center-Vector3.new(0,1,0) floor.Parent=arena
  for i=1,4 do local wall=floor:Clone() wall.Name="Boundary" wall.Size=Vector3.new(size,Settings.Arena.BoundaryHeight,3)
   wall.CFrame=CFrame.new(center)*CFrame.Angles(0,(i-1)*math.pi/2,0)*CFrame.new(0,Settings.Arena.BoundaryHeight/2,-size/2) Collision.boundary(wall) wall.Parent=arena end
  local deck=floor:Clone() deck.Name="SpectatorDeck" deck.Size=Vector3.new(40,2,12) deck.Position=center+Vector3.new(0,14,112) deck.Parent=arena
  local templateName=({Grassland="GrasslandSanctuary",Desert="DesertPyramid",Snowfield="SnowfieldIceCave",Toxic="ToxicSerpentSanctuary",Volcano="VolcanoUnderworldGate"})[r.zone]
  local template=templateName and game.ServerStorage:FindFirstChild(templateName)
  if template then
   Collision.prepare(template)
   local scenery=template:Clone()
   local desert=r.zone=="Desert"
   local snow=r.zone=="Snowfield"
   deck.Material=desert and Enum.Material.Sandstone or Enum.Material.Slate
   deck.Color=desert and Color3.fromRGB(163,126,87) or (snow and Color3.fromRGB(74,95,118) or Color3.fromRGB(107,113,97))
   if desert or r.zone=="Grassland" then floor.Material=desert and Enum.Material.Limestone or Enum.Material.Ground end
   if r.zone=="Volcano" then deck.Color=Color3.fromRGB(77,64,63) end
   floor.Color=scenery:GetAttribute("GroundTint")
   for _,part in arena:GetChildren() do
    if part.Name=="Boundary" then part.Transparency=1 end
   end
   local roomFacing=(r.zone=="Toxic" or r.zone=="Volcano") and arrivalBasis or ((desert or snow) and CFrame.Angles(0,math.pi,0) or CFrame.identity)
   scenery:PivotTo(CFrame.new(center)*roomFacing)
   scenery.Parent=arena
  end
  arena.Parent=arenas
  Encounter.Rooms[r.id]=e r.boss=create:Invoke(r.zone,r.id,center,e.maxHP) assert(r.boss,"boss missing")
  for i,v in r.players do
   reset:Invoke(v) v:SetAttribute("BossRoomId",r.id) v:SetAttribute("BossZone",r.zone)
   v:SetAttribute("BossSpectator",false) v:SetAttribute("BossCombatActive",false) v:SetAttribute("BossContribution",0)
   if v.Character then
    local offset=arrivalBasis:VectorToWorldSpace(Vector3.new((i-(#r.players+1)/2)*12,4,40))
    v.Character:PivotTo(CFrame.lookAt(center+offset,center+Vector3.new(0,4,0)))
   end
  end
  r.state="COUNTDOWN"
  task.delay(Settings.Countdown,function()
   if r.resolving or rooms[r.id]~=r then return end
   e.state="ACTIVE" e.startedAt=workspace:GetServerTimeNow() e.deadline=e.startedAt+Settings.TimeLimit
   r.state="ACTIVE"
   for _,v in r.players do v:SetAttribute("BossDeadline",e.deadline) v:SetAttribute("BossCombatActive",true) end
  end)
 end)
 if not ok then warn("Boss preparation pending/failed",err) e.state="FAILURE" settle(r,false) return false,"전투 준비 저장에 실패했습니다. 결과 정리 후 다시 시도하세요." end
 return true,("%d초 후 전투 시작 · %d인 고정"):format(Settings.Countdown,e.startN)
end
local last={}
remote.OnServerInvoke=function(p,action,arg)
 if Economy.Get(p)==nil then return false,"데이터 로딩 중" end
 if action=="List" then return true,"",snapshot(p) end
 if os.clock()-(last[p] or -math.huge)<Settings.RequestInterval then return false,"잠시 후 다시 시도하세요." end last[p]=os.clock()
 local r=member[p] local ok,msg=true,""
 if action=="Create" then
  if r or type(arg)~="table" or not Settings.Definitions[arg.zone] then return false,"지원하는 지역을 선택하세요." end
  if not nearPortal(p,arg.zone) then return false,"해당 지역 보스 포탈 근처에서 생성하세요." end
  if not Encounter.CanEnter(Extras.Get(p).cooldowns,arg.zone,os.time()) then return false,"개인 쿨타임이 남아 있습니다." end
  local count=0 for _ in rooms do count+=1 end if count>=Settings.MaxWaitingRooms then return false,"대기실이 가득 찼습니다." end
  local id=Http:GenerateGUID(false)
  r={id=id,zone=arg.zone,name=Zones.ById[arg.zone].name.." · "..p.DisplayName,private=arg.private==true,players={p},ready={},invites={},state="WAITING",created=os.clock()}
  r.encounter=Encounter.New(id,arg.zone,Settings,Damage.FinalHit) r.encounter:Join(p.UserId)
  rooms[id]=r member[p]=r p:SetAttribute("BossResult",nil)
  if type(arg.name)=="string" and #arg.name>0 and #arg.name<=80 then task.spawn(function()
   local ok,filtered=pcall(function() return game:GetService("TextService"):FilterStringAsync(arg.name,p.UserId):GetNonChatStringForBroadcastAsync() end)
   if ok and rooms[id]==r then r.name=filtered end
  end) end
 elseif action=="Join" then
  local target=type(arg)=="string" and rooms[arg]
  if r or not target or target.state~="WAITING" then return false,"참가할 수 없는 방입니다." end
  if target.private and not target.invites[p.UserId] then return false,"초대가 필요합니다." end
  if not nearPortal(p,target.zone) or not Encounter.CanEnter(Extras.Get(p).cooldowns,target.zone,os.time()) then return false,"해당 포탈로 이동하거나 쿨타임을 확인하세요." end
  if not target.encounter:Join(p.UserId) then return false,"중복 참가 또는 정원 초과" end
  table.insert(target.players,p) member[p]=target p:SetAttribute("BossResult",nil)
 elseif action=="Leave" then leave(p)
 elseif action=="Ready" then if not r or r.state~="WAITING" then return false,"대기실에서 준비하세요." end r.ready[p]=not r.ready[p]
 elseif action=="Invite" then
  if not r or r.players[1]~=p or r.state~="WAITING" or type(arg)~="number" or not Players:GetPlayerByUserId(arg) then return false,"초대할 플레이어를 확인하세요." end
  r.invites[arg]=true msg="초대 대상의 방 목록에 표시됩니다."
 elseif action=="Start" then if not r then return false,"방을 먼저 만드세요." end ok,msg=start(r,p)
 else return false,"지원하지 않는 요청" end
 return ok,msg,snapshot(p)
end
combat.ResolveBoss.OnInvoke=function(id)
 local r=rooms[id] if r and r.encounter.state=="SUCCESS" then settle(r,true) end
end
game:BindToClose(function()
 -- PlayerData may save/release profiles concurrently. Each participant already has
 -- a pre-combat durable pointer, so recovery does not depend on callback order.
 shutdownDeadline=os.clock()+25
 for _,room in rooms do
  local state=room.encounter.state
  if not room.resolving and room.journalPrepared and (state=="SUCCESS" or state=="FAILURE") then
   task.spawn(settle,room,state=="SUCCESS")
  end
 end
 while next(pendingOutcomes) and os.clock()<shutdownDeadline do task.wait(.1) end
 for id in pendingOutcomes do warn("TankRobot shutdown: terminal outcome unconfirmed",id) end
end)
local elapsed=0
Run.Heartbeat:Connect(function(dt)
 elapsed+=dt if elapsed<Settings.Heartbeat then return end elapsed=0
 for _,r in rooms do
  if r.state=="WAITING" and os.clock()-r.created>=Settings.WaitingTimeout then cleanup(r)
  elseif r.state=="ACTIVE" then
   for _,p in r.players do if not alive(p) then spectate(r,p) end end
   local terminal=r.encounter:Tick(workspace:GetServerTimeNow())
   if terminal=="SUCCESS" or terminal=="FAILURE" then settle(r,terminal=="SUCCESS") end
  end
 end
end)
Players.PlayerRemoving:Connect(function(p) last[p]=nil end)

