if not game.RunService:IsStudio() or game.GameId~=0 then return end
local test=game:GetService("StudioTestService")
local expect=tonumber(test:GetTestArgs())
if not expect then return end
local rs,ss=game.ReplicatedStorage,game.ServerScriptService
local players=game.Players
local inventory=require(ss.RobotInventory)
local bases=require(ss.PersonalBases)
local wallet=require(ss.TankEconomy)
local bus=Instance.new("RemoteEvent");bus.Name="QA7MultiBus"
local meter=require(rs.QA7Metrics)()
local ready,replies={},{}
local people,serial={},0
local report={countRequested=expect,phases={},results={}}
bus.OnServerEvent:Connect(function(p,kind,i,r)
    if kind=="ready" then ready[p]=true elseif kind=="reply" and replies[i] then replies[i][p]=r end
end)
bus.Parent=rs
local function untilTrue(fn,seconds,label)
    local endAt=os.clock()+seconds
    repeat local r=fn();if r then return r end;task.wait(.12) until os.clock()>endAt
    error("timeout "..label)
end
local function call(ps,op,arg)
    serial+=1;local i=serial;replies[i]={}
    for _,p in ps do bus:FireClient(p,i,op,arg) end
    local t=untilTrue(function()
        local r={}
        for k,p in ps do local reply=replies[i][p];if not reply then return end;assert(reply.ok,tostring(reply.r));r[k]=reply.r end
        return r
    end,40,op)
    replies[i]=nil;return t
end
local function move(p,cf)
    p.Character:PivotTo(cf)
    local r=p.Character.HumanoidRootPart;r.AssemblyLinearVelocity=Vector3.zero;r.AssemblyAngularVelocity=Vector3.zero
end
local function room(p,action,arg)
    task.wait(.32)
    local r=call({p},"room",{action,arg})[1]
    assert(r.ok,action..": "..tostring(r.msg))
    return r.current
end
local function phase(name,seconds,fire)
    local r={name=name}
    call(people,"begin")
    meter.start();if fire then call(people,"fire",seconds-1) end
    task.wait(seconds)
    r.server=meter.finish();r.clients=call(people,"finish")
    r.serverParticipants=#players:GetPlayers()
    table.insert(report.phases,r)
end
local function equip(p,i)
    local robots,stands,ids={},{},{}
    for k,kind in {"Scout","Guard","Vanguard","Sentinel","Nova"} do
        local id="qa7p"..i.."robot"..k
        robots[k]={id=id,kind=kind,number=k,level=1,stars=2}
        stands[tostring(k)]=id;ids[k]=id
    end
    inventory.Import(p,{robots=robots,slots=5,following=ids,stands=stands})
    local stand=bases.Get(p).TankStand
    move(p,stand.CFrame+Vector3.new(0,3.1,1))
end
local ok,err=xpcall(function()
    untilTrue(function()
        local all=players:GetPlayers()
        if #all~=expect then return end
        for _,p in all do if not (ready[p] and bases.Get(p) and wallet.Get(p)~=nil and p.Character and p.Character:FindFirstChild("HumanoidRootPart")) then return end end
        people=all;table.sort(people,function(a,b)return a.UserId<b.UserId end);return true
    end,150,"all mounted client observers online")
    report.ready={}
    for i,p in people do report.ready[i]={name=p.Name,id=p.UserId} end
    phase("base-idle",5,false)
    for i,p in people do equip(p,i) end
    for _,p in people do
        local result=call({p},"mount",bases.Get(p).Name)[1]
        report.results[p.Name.."Mounted"]=result
        assert(result,"mount "..p.Name)
    end
    local robotFolder=workspace:WaitForChild("RobotFollowers",15)
    untilTrue(function()return #robotFolder:GetChildren()>=5*expect end,20,"followers")
    report.results.followersPerPlayer={}
    for _,m in robotFolder:GetChildren() do local k=tostring(m:GetAttribute("OwnerUserId")); report.results.followersPerPlayer[k]=(report.results.followersPerPlayer[k] or 0)+1 end
    local mob=untilTrue(function()
        for _,m in workspace.TankRobotEnemies:GetChildren() do
            if m:GetAttribute("Zone")=="Grassland" and m:GetAttribute("EnemyClass")=="Normal" and m:FindFirstChild("Hitbox") then return m end
        end
    end,15,"field enemy")
    local mobP=mob.Hitbox.Position
    for i,p in people do
        local spot=mobP+Vector3.new((i-1)*4,1,21)
        move(p,CFrame.lookAt(spot,Vector3.new(mobP.X,spot.Y,mobP.Z)))
    end
    task.wait(1)
    phase("grass-field-robots-tanks",8,true)
    local z="Grassland";local stand=workspace.TankRobotMap.Expedition[z][z.."AltarPortal"]
    for i,p in people do move(p,stand.CFrame+Vector3.new(i-2,4,0)) end
    task.wait(.65)
    local id=room(people[1],"Create",{zone=z})
    for i=2,#people do room(people[i],"Join",id);room(people[i],"Ready") end
    room(people[1],"Start")
    untilTrue(function()for _,p in people do if p:GetAttribute("BossRoomId")~=id or not p:GetAttribute("BossCombatActive") then return false end end return true end,25,"boss participants active")
    report.results.room={id=id,activeAtStart=#people}
    local boss=untilTrue(function()
        for _,m in workspace.TankRobotEnemies:GetChildren() do if m:GetAttribute("RoomId")==id and m:FindFirstChild("Hitbox") then return m end end
    end,12,"boss")
    report.results.bossName=boss.Name
    local bossP=boss.Hitbox.Position
    local floor=workspace.BossArenas["Room_"..id].Floor
    for i,p in people do
        local pt=Vector3.new(bossP.X+(i-1.5)*4,floor.Position.Y+floor.Size.Y/2+3.08,bossP.Z+24)
        move(p,CFrame.lookAt(pt,Vector3.new(bossP.X,pt.Y,bossP.Z)))
    end
    phase("grass-boss-ai-robots-tanks",9,true)
    report.results.contributionBeforeExit={}
    for _,p in people do report.results.contributionBeforeExit[p.Name]=p:GetAttribute("BossContribution") end
    if #people>=2 then
        local victim=people[#people]
        if expect==2 then
            -- Leave the incoming blow to the unmodified boss AI and damage service.
            local targetRoot=victim.Character.HumanoidRootPart
            local bossPos=boss.Hitbox.Position
            local y=floor.Position.Y+floor.Size.Y/2+3.08
            move(people[1],CFrame.new(bossPos.X+52,y,bossPos.Z+46))
            local victimSpot=Vector3.new(bossPos.X,y,bossPos.Z+7)
            move(victim,CFrame.lookAt(victimSpot,Vector3.new(bossPos.X,y,bossPos.Z)))
            require(ss.DamageService).ClearShield(victim)
            victim.Character.Humanoid.Health=1
            report.results.deathSetup="HP=1, shield cleared, target placed seven studs from boss; live AI delivers any final blow"
        else
            victim.Character.Humanoid.Health=0
        end
        untilTrue(function()return victim:GetAttribute("BossSpectator")==true end,32,"destroyed player becomes spectator")
        report.results.destructionFixture={player=victim.Name,spectator=victim:GetAttribute("BossSpectator"),driving=victim:GetAttribute("DrivingTank"),active=victim:GetAttribute("BossCombatActive")}
        if expect==2 then
            victim:Kick("Local QA session disconnect after entering spectator mode")
            untilTrue(function()return not victim.Parent end,15,"client disconnect")
            report.results.disconnectedDuringBattle=true
            table.remove(people,#people)
        else
            room(victim,"Leave")
            report.results.spectatorLeft=victim:GetAttribute("BossRoomId")==nil
        end
    end
    for i=2,#people-1 do room(people[i],"Leave") end
    report.results.hostStillActive=people[1]:GetAttribute("BossCombatActive")==true and people[1]:GetAttribute("BossRoomId")==id
    room(people[1],"Leave")
    untilTrue(function()return not workspace.BossArenas:FindFirstChild("Room_"..id) end,22,"room cleanup")
    task.wait(2.3)
    report.results.cleanup={server=meter.snapshot(),clients=call(people,"snapshot")}
    report.results.leftRoom={}
    for _,p in people do table.insert(report.results.leftRoom,p:GetAttribute("BossRoomId")==nil) end
end,debug.traceback)
report.ok=ok
if not ok then
    report.error=err
    report.serverSnapshot=meter.snapshot()
    report.clientsAtFailure={}
    for _,p in players:GetPlayers() do table.insert(report.clientsAtFailure,{p.Name,ready[p]==true,tostring(p:GetAttribute("DrivingTank"))}) end
    local errs={}
    for _,r in game.LogService:GetLogHistory() do if r.messageType==Enum.MessageType.MessageError then table.insert(errs,r.message:sub(1,250)) end end
    report.serverErrors=errs
end
test:EndTest(game.HttpService:JSONEncode(report))
