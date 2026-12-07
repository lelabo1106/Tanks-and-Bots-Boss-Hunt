local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local net=RS:WaitForChild("TankRobotNet")
local Bases=require(script.Parent.PersonalBases)
local Inventory=require(script.Parent.TankInventory)
local Economy=require(script.Parent.TankEconomy)
local Drive=require(RS.TankDriveConfig)
local Robots=require(script.Parent.RobotInventory)
local RobotCombat=require(script.Parent.RobotCombatService)
local Metrics=require(script.Parent.BalanceMetrics)
local Skills=require(script.Parent.TankSkillService)
local TankConfig=require(RS.Shared.Config.TankConfig)
local VisualConfig=require(RS.Shared.Config.TankVisualConfig)
local HullCollision=require(script.Parent.TankHullCollision)
HullCollision.configure()
local projectiles={}
local nextProjectile=0
local active={}
Skills.BindTank(function(p) return active[p] end)
local returning={}
local displayed={}
local displayClock=0
local shots=Instance.new("BindableEvent")
shots.Name="ValidatedShot"
shots.Parent=script

local function block(parent,name,size,color)
    local p=Instance.new("Part")
    p.Name=name
    p.Size=size
    p.Color=color
    p.Anchored=true
    p.CanCollide=false
    p.CanQuery=false
    p.CanTouch=false
    p.Material=Enum.Material.SmoothPlastic
    p.Parent=parent
    return p
end

local function pose(tank, base)
    if tank.visual then
        local cf=base*tank.visualSettings.Offset
        if tank.visual:IsA("Model") then tank.visual:PivotTo(cf) else tank.visual.CFrame=cf end
    end
    tank.body.CFrame=base
    tank.left.CFrame=base*CFrame.new(-2.8,-.15,0)
    tank.right.CFrame=base*CFrame.new(2.8,-.15,0)
    tank.turret.CFrame=base*CFrame.new(0,1.2,0)
    local recoil=tank.recoilAt and math.max(0,1-(os.clock()-tank.recoilAt)/.21)*.66 or 0
    tank.barrel.CFrame=base*CFrame.new(0,1.3,-2.95+recoil)
end

local function makeTank(id,name)
    local model=Instance.new("Model")
    model.Name=name
    local hullColor=TankConfig.PrototypeColors[id]
    local body=block(model,"Chassis",Vector3.new(6,1.4,8),hullColor)
    local trackColor=Color3.fromRGB(25,43,61)
    local left=block(model,"LeftTrack",Vector3.new(1.25,1.2,8.5),trackColor)
    local right=block(model,"RightTrack",Vector3.new(1.25,1.2,8.5),trackColor)
    local turret=block(model,"Turret",Vector3.new(3.8,1.15,3.4),Color3.fromRGB(192,242,255))
    local barrel=block(model,"Emitter",Vector3.new(.72,.72,4.3),Color3.fromRGB(62,222,255))
    barrel.Material=Enum.Material.Neon
    local settings=VisualConfig[id]
    local template=settings and game:GetService("ServerStorage"):FindFirstChild(settings.Template)
    local source=template and template:FindFirstChildWhichIsA("MeshPart",true)
    local visual
    if source then
        if settings.MultiPart then
            visual=Instance.new("Model")
            visual.Name="TankVisual"
            local frame=template:GetBoundingBox()
            for _,piece in template:GetDescendants() do
                if piece:IsA("MeshPart") then
                    local part=piece:Clone()
                    local relative=frame:ToObjectSpace(piece.CFrame)
                    part.Size=piece.Size*settings.Scale
                    part.CFrame=CFrame.new(relative.Position*settings.Scale)*relative.Rotation
                    part.Anchored=true
                    part.CanCollide=false
                    part.CanTouch=false
                    part.CanQuery=false
                    part.Parent=visual
                end
            end
            visual.WorldPivot=CFrame.identity
        else
            visual=source:Clone()
            visual.Name="TankVisual"
            visual.Size=settings.Size
            visual.Anchored=true
            visual.CanCollide=false
            visual.CanTouch=false
            visual.CanQuery=false
        end
        visual.Parent=model
        for _,part in {body,left,right,turret,barrel} do part.Transparency=1 end
    end
    return {id=id,model=model,body=body,left=left,right=right,turret=turret,barrel=barrel,visual=visual,visualSettings=visual and settings}
end
local function clearDisplay(player)
    local vehicle=displayed[player]
    if vehicle then vehicle.model:Destroy() displayed[player]=nil end
end
local function sendToGarage(player,tank)
    local plot=Bases.Get(player)
    if not plot then tank.model:Destroy() return end
    tank.departure=tank.body.CFrame
    tank.destination=plot.TankStand.CFrame*CFrame.new(0,1,0)
    tank.returnStarted=os.clock()
    tank.model.Name="ReturningRover_"..player.UserId
    returning[player]=tank
    plot.TankStand.StandLabel.Caption.Text="복귀 중 · 점유"
end

local function stepOut(tank)
    local char=tank.root.Parent
    local overlap=OverlapParams.new()
    overlap.FilterDescendantsInstances={char}
    overlap.RespectCanCollide=true
    local ray=RaycastParams.new()
    ray.FilterDescendantsInstances={char}
    ray.RespectCanCollide=true
    for _,offset in {Vector3.new(5,0,0),Vector3.new(-5,0,0),Vector3.new(0,0,6)} do
        local side=tank.root.CFrame:PointToWorldSpace(offset)
        local ground=workspace:Raycast(side+Vector3.new(0,3,0),Vector3.new(0,-9,0),ray)
        if ground and ground.Normal.Y>.7 then
            local position=Vector3.new(side.X,ground.Position.Y+3,side.Z)
            if #workspace:GetPartBoundsInBox(CFrame.new(position),Vector3.new(2.5,3.4,2.5),overlap)==0 then
                char:PivotTo(tank.root.CFrame+position-tank.root.Position)
                tank.root.AssemblyLinearVelocity=Vector3.zero
                return
            end
        end
    end
end

local function stopAttack(player)
    RobotCombat.Cancel(player)
    Skills.Reset(player)
    local tank=active[player]
    if tank then tank.heldUntil=nil end
    player:SetAttribute("TankInputEpoch",(player:GetAttribute("TankInputEpoch") or 0)+1)
    for id,shot in pairs(projectiles) do
        if shot.player~=player then continue end
        projectiles[id]=nil
        net.FX:FireAllClients("Stop",id,shot.position,false)
    end
end
local reset=Instance.new("BindableFunction")
reset.Name="ResetTankCombat"
reset.OnInvoke=stopAttack
reset.Parent=script

local function exit(player,voluntary,leave)
    local tank=active[player]
    if not tank then return end
    stopAttack(player)
    Robots.RecallFollowers(player)
    if tank.healthConnection then tank.healthConnection:Disconnect() end
    if tank.deathConnection then tank.deathConnection:Disconnect() end
    Inventory.SetHull(player,tank.id,tank.hum.Health)
    active[player]=nil
    if tank.collisionHull then tank.collisionHull:Destroy() end
    if voluntary then stepOut(tank) end
    if leave then
        tank.model:Destroy()
    else
        sendToGarage(player,tank)
    end
    if tank.hum.Parent then
        tank.hum.WalkSpeed=tank.speed
        tank.hum.MaxHealth=tank.originalMaxHealth
        if tank.hum.Health>0 then tank.hum.Health=tank.originalHealth end
    end
    for part,transparency in pairs(tank.hidden) do
        if part.Parent then part.Transparency=transparency end
    end
    player:SetAttribute("DrivingTank",false)
end

local forceExit=Instance.new("BindableFunction") forceExit.Name="ForceExit"
forceExit.OnInvoke=function(player) exit(player,false) end forceExit.Parent=script
local function atGarage(player,pad)
    if Economy.Get(player)==nil then return end
    local _,root,hum=Bases.Near(player,pad or "Console",14)
    return root,hum
end
local function deploy(player)
    if player:GetAttribute("BossRoomId") then return end
    if active[player] or returning[player] then return end
    local root,hum=atGarage(player,"TankStand")
    if not root then return end
    local char=root.Parent
    local id=Inventory.Selected(player)
    local stats=Inventory.Stats(player,id)
    local hp=Inventory.Hull(player,id)
    if not hp or hp<=0 then return end
    clearDisplay(player)
    local vehicle=makeTank(id,"Rover_"..player.UserId)
    local model=vehicle.model
    local hidden={}
    for _,item in char:GetDescendants() do
        if item:IsA("BasePart") or item:IsA("Decal") then
            hidden[item]=item.Transparency
            item.Transparency=1
        end
    end
    vehicle.root,vehicle.hum,vehicle.speed,vehicle.hidden=root,hum,hum.WalkSpeed,hidden
    vehicle.collisionHull=HullCollision.attach(root,id)
    vehicle.originalHealth,vehicle.originalMaxHealth,vehicle.lastShot=hum.Health,hum.MaxHealth,-math.huge
    vehicle.yaw=Drive.Heading(root.CFrame.LookVector)
    active[player]=vehicle
    pose(active[player],root.CFrame*CFrame.new(0,-1.75,0))
    hum.WalkSpeed=stats.Speed
    hum.MaxHealth=stats.Health
    hum.Health=hp
    vehicle.healthConnection=hum.HealthChanged:Connect(function(current)
        if active[player]==vehicle then Inventory.SetHull(player,id,current) end
    end)
    player:SetAttribute("TankType",id)
    player:SetAttribute("TankReloadAt",0)
    player:SetAttribute("TankReloadDuration",stats.Interval)
    stopAttack(player)
    model.Parent=workspace
    player:SetAttribute("TankName",stats.Name)
    player:SetAttribute("DrivingTank",true)
    require(script.Parent.TutorialState).Mark(player,"mounted")
    vehicle.deathConnection=hum.Died:Once(function() exit(player) end)
end
local function repair(player)
    local root=atGarage(player,"TankStand")
    if not root then return end
    local tank=active[player]
    if tank and tank.root==root then
        tank.hum.Health=tank.hum.MaxHealth
    elseif not returning[player] then
        Inventory.SetHull(player,Inventory.Selected(player),nil)
    end
end
for _,plot in workspace.TankRobotMap.PersonalBases:GetChildren() do
    plot.TankStand.DeployTank.Triggered:Connect(function(player)
        if Bases.Get(player)==plot then deploy(player) end
    end)
    plot.TankStand.RepairTank.Triggered:Connect(function(player)
        if Bases.Get(player)==plot then repair(player) end
    end)
end

net.GarageRequest.OnServerInvoke=function(player,action,id,stat)
    if player:GetAttribute("BossRoomId") then return false,"보스전 중 전차 변경 불가" end
    if not atGarage(player) then return false,"자신의 개인 기지 관리 패널에서 이용하세요." end
    if action=="Open" then return true,"",Inventory.Snapshot(player) end
    local tank=active[player]
    local preceding=action=="Upgrade" and stat=="Health" and type(id)=="string" and Inventory.Hull(player,id)
    local ok,message=Inventory.Change(player,action,id,stat,tank~=nil or returning[player]~=nil)
    if ok and preceding then Inventory.SetHull(player,id,preceding) end
    if ok and action=="Upgrade" and tank and tank.id==id then
        local stats=Inventory.Stats(player,id)
        local current=tank.hum.Health
        tank.hum.WalkSpeed=stats.Speed
        if tank.hum.MaxHealth~=stats.Health then
            tank.hum.MaxHealth=stats.Health
            tank.hum.Health=math.min(current,stats.Health)
        end
    end
    return ok,message,Inventory.Snapshot(player)
end
Players.PlayerRemoving:Connect(function(player)
    exit(player,false,true)
    clearDisplay(player)
    if returning[player] then returning[player].model:Destroy() returning[player]=nil end
end)
local function trackPlayer(player)
    player.CharacterRemoving:Connect(function() exit(player) end)
end
Players.PlayerAdded:Connect(trackPlayer)
for _,player in Players:GetPlayers() do trackPlayer(player) end

net.Dismount.OnServerEvent:Connect(function(player)
    local tank=active[player]
    if tank and tank.hum.Health>0 and tank.root.Parent==player.Character then exit(player,true) end
end)

-- Only a physical surface gets a dust strike. Actor hits are confirmed after damage.
local function surfaceImpact(instance)
    local enemies=workspace:FindFirstChild("TankRobotEnemies")
    if enemies and instance:IsDescendantOf(enemies) then return false end
    local model=instance:FindFirstAncestorOfClass("Model")
    if model and model:FindFirstChildOfClass("Humanoid") then return false end
    return instance==workspace.Terrain or (instance:IsA("BasePart") and instance.CanCollide)
end
local SHELL_RADIUS = .42

-- Spherecast skips shapes already intersecting its starting sphere. Test only
-- that sphere against the actual oriented hitboxes; the flight path stays linear.
local function initialContact(player, point, direction, ray)
    local enemies = workspace:FindFirstChild("TankRobotEnemies")
    if not enemies then return end
    local overlap = OverlapParams.new()
    overlap.FilterDescendantsInstances = ray.FilterDescendantsInstances
    local best, bestDistance, bestId
    local complexCover = {}
    for _,part in workspace:GetPartBoundsInRadius(point, SHELL_RADIUS, overlap) do
        local localPoint = part.CFrame:PointToObjectSpace(point)
        local half = part.Size * .5
        if (localPoint - localPoint:Max(-half):Min(half)).Magnitude > SHELL_RADIUS then continue end
        local enemy = part.Parent
        if enemy.Parent == enemies and part.Name == "Hitbox" and part.CanQuery then
            local offset = part.Position - point
            local id = enemy:GetAttribute("EncounterId")
            if type(id) == "string" and enemy:GetAttribute("RoomId") == player:GetAttribute("BossRoomId")
                and (enemy:GetAttribute("Health") or 0) > 0 and offset:Dot(direction) >= -1e-5 then
                local distance = offset.Magnitude
                if not best or distance < bestDistance or (distance == bestDistance and id < bestId) then
                    best, bestDistance, bestId = part, distance, id
                end
            end
        elseif not part:IsDescendantOf(enemies) and part.CanCollide then
            if part:IsA("Part") and part.Shape == Enum.PartType.Block then
                return {Instance=part, Position=point}
            end
            table.insert(complexCover, part)
        end
    end
    -- A mesh bounding box may include an open doorway. Check its collision
    -- geometry before treating it as cover, even if the target is farther away.
    if #complexCover > 0 then
        local probe = Instance.new("Part")
        probe.Shape = Enum.PartType.Ball
        probe.Size = Vector3.one * (2 * SHELL_RADIUS)
        probe.Anchored = true
        probe.Transparency = 1
        probe.CanCollide, probe.CanTouch, probe.CanQuery = false, false, false
        probe.Position = point
        probe.Parent = workspace
        overlap.FilterType = Enum.RaycastFilterType.Include
        overlap.FilterDescendantsInstances = complexCover
        local blocker = workspace:GetPartsInPart(probe, overlap)[1]
        probe:Destroy()
        if blocker then return {Instance=blocker, Position=point} end
    end
    if not best then return end
    local offset = best.Position - point
    if offset.Magnitude > 1e-5 then
        local cover = RaycastParams.new()
        cover.FilterDescendantsInstances = {player.Character, enemies}
        local wall = workspace:Spherecast(point, SHELL_RADIUS, offset, cover)
        if wall then return wall end
    end
    return {Instance=best, Position=point}
end
local function attemptFire(player,tank,now)
    if player:GetAttribute("BossRoomId") and (not player:GetAttribute("BossCombatActive") or player:GetAttribute("BossSpectator")) then return end
    if not tank or tank.hum.Health<=0 or tank.root.Parent~=player.Character then return end
    local stats=Inventory.Stats(player,tank.id)
    if not stats or now-tank.lastShot<stats.Interval then return end
    Metrics.Add(player,"Shots")
    tank.lastShot=now
    tank.recoilAt=now
    local speed=Drive.Tanks[tank.id].shot
    local serverTime=workspace:GetServerTimeNow()
    player:SetAttribute("TankReloadAt",serverTime+stats.Interval)
    player:SetAttribute("TankReloadDuration",stats.Interval)
    local base=CFrame.new(tank.root.Position-Vector3.new(0,1.75,0))*CFrame.Angles(0,tank.yaw,0)
    local originOffset=tank.visualSettings and tank.visualSettings.ShotOrigin or Vector3.new(0,1.3,0)
    local origin=base:PointToWorldSpace(originOffset)
    local direction=base.LookVector
    local ray=RaycastParams.new()
    ray.FilterDescendantsInstances={tank.root.Parent}
    local muzzle=tank.visualSettings and base:PointToWorldSpace(tank.visualSettings.Muzzle) or origin+direction*5.1
    local obstruction=initialContact(player,origin,direction,ray)
        or workspace:Spherecast(origin,SHELL_RADIUS,muzzle-origin,ray)
    nextProjectile+=1
    local id=nextProjectile
    local fxMuzzle
    if not obstruction and tank.visualSettings and tank.visualSettings.FXMuzzle then
        local tip = base:PointToWorldSpace(tank.visualSettings.FXMuzzle)
        -- An enlarged decorative barrel can overlap a wall. Keep its flash on the near side.
        if not workspace:Spherecast(origin, SHELL_RADIUS, tip - origin, ray) then fxMuzzle = tip end
    end
    net.FX:FireAllClients("Launch",id,obstruction and origin or muzzle,direction,serverTime,speed,player.UserId,fxMuzzle,tank.id,tank.model,player:GetAttribute("BossRoomId"))
    if obstruction then
        net.FX:FireAllClients("Stop",id,obstruction.Position,true,obstruction.Normal,surfaceImpact(obstruction.Instance))
        shots:Fire(player,obstruction.Instance,obstruction.Position,stats.Damage,id)
        return
    end
    projectiles[id]={player=player,position=muzzle,direction=direction,remaining=Drive.Range,speed=speed,ray=ray,damage=stats.Damage}
end

net.Fire.OnServerEvent:Connect(function(player,action,epoch)
    local tank=active[player]
    if not tank or tank.hum.Health<=0 or epoch~=player:GetAttribute("TankInputEpoch") then return end
    local now=os.clock()
    if action=="Stop" then tank.heldUntil=nil return end
    if action=="Keep" then
        if tank.heldUntil and tank.heldUntil>=now then tank.heldUntil=now+1.15 end
    elseif action=="Start" and now-(tank.lastPress or -math.huge)>=.06 and not tank.heldUntil then
        tank.lastPress=now
        tank.heldUntil=now+1.15
        attemptFire(player,tank,now)
    end
end)

Run.Heartbeat:Connect(function(dt)
    for id,shot in pairs(projectiles) do
        local length=math.min(shot.remaining,shot.speed*dt)
        local offset=shot.direction*length
        local hit=workspace:Spherecast(shot.position,SHELL_RADIUS,offset,shot.ray)
        if hit then
            projectiles[id]=nil
            net.FX:FireAllClients("Stop",id,hit.Position,true,hit.Normal,surfaceImpact(hit.Instance))
            shots:Fire(shot.player,hit.Instance,hit.Position,shot.damage,id)
        else
            shot.position+=offset
            shot.remaining-=length
            if shot.remaining<=0 then
                projectiles[id]=nil
                net.FX:FireAllClients("Stop",id,shot.position,false)
            end
        end
    end
    for player,tank in pairs(active) do
        if not tank.root.Parent then exit(player) continue end
        tank.yaw=Drive.Turn(tank.yaw,Drive.Heading(tank.root.CFrame.LookVector),Drive.Tanks[tank.id].aimTurn*dt)
        pose(tank,CFrame.new(tank.root.Position-Vector3.new(0,1.75,0))*CFrame.Angles(0,tank.yaw,0))
        local currentStats=Inventory.Stats(player,tank.id)
        player:SetAttribute("TankDamage",currentStats.Damage)
        player:SetAttribute("TankAttackInterval",currentStats.Interval)
        if tank.lastShot>-math.huge then
            player:SetAttribute("TankReloadAt",workspace:GetServerTimeNow()+math.max(0,tank.lastShot+currentStats.Interval-os.clock()))
            player:SetAttribute("TankReloadDuration",currentStats.Interval)
        end
        if tank.hum.MaxHealth~=currentStats.Health then local hp=tank.hum.Health tank.hum.MaxHealth=currentStats.Health tank.hum.Health=math.min(hp,currentStats.Health) end
        tank.hum.WalkSpeed=currentStats.Speed
        if tank.heldUntil then
            local now=os.clock()
            if now>tank.heldUntil then tank.heldUntil=nil else attemptFire(player,tank,now) end
        end
    end
    for player,tank in pairs(returning) do
        local progress=math.clamp((os.clock()-tank.returnStarted)/2.1,0,1)
        local lift=Vector3.new(0,math.sin(progress*math.pi)*24,0)
        pose(tank,tank.departure:Lerp(tank.destination,progress)+lift)
        if progress==1 then
            returning[player]=nil
            tank.model:Destroy()
        end
    end
    displayClock+=dt
    if displayClock<.24 then return end
    displayClock=0
    for _,player in Players:GetPlayers() do
        local plot=Bases.Get(player)
        if not plot or Economy.Get(player)==nil then continue end
        local id=Inventory.Selected(player)
        local stand=plot.TankStand
        if active[player] or returning[player] then
            clearDisplay(player)
            stand.StandLabel.Caption.Text=active[player] and "출격 중 · 점유" or "복귀 중 · 점유"
        else
            local current=displayed[player]
            if not current or current.id~=id then
                clearDisplay(player)
                current=makeTank(id,"DisplayedTank")
                current.model:SetAttribute("BaseDisplay",true)
                pose(current,stand.CFrame*CFrame.new(0,1,0))
                current.model.Parent=stand
                displayed[player]=current
            end
            local hp=Inventory.Hull(player,id)
            local max=Inventory.Stats(player,id).Health
            stand.StandLabel.Caption.Text=hp<=0 and "복귀 완료 · 파괴됨 · R 수리" or hp<max and "전시 중 · 수리 필요" or "전시 중"
        end
    end
end)
