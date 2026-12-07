local player=game.Players.LocalPlayer
local inputs=game:GetService("UserInputService")
local actions=game:GetService("ContextActionService")
local run=game:GetService("RunService")
local net=game.ReplicatedStorage:WaitForChild("TankRobotNet")
local hud=script.Parent
local UI=require(game.ReplicatedStorage.Shared.Utilities.GameUI)
local AudioConfig = require(game.ReplicatedStorage.Shared.Config.AudioConfig)
local Drive=require(game.ReplicatedStorage:WaitForChild("TankDriveConfig"))
local TurnClearance=require(game.ReplicatedStorage.Shared.Utilities:WaitForChild("TankTurnClearance"))
local hitMarker=hud:WaitForChild("HitMarker")
local inputEpoch
local firing=false
local fireInput
local keepAt=0
local shakeAt=-math.huge
local hitAt=-math.huge
local driveVelocity=Vector3.zero
local guiService=game:GetService("GuiService")
local stick=hud:WaitForChild("DriveStick")
local knob=stick:WaitForChild("Knob")
local stickInput
local stickMove=Vector3.zero
local previousNativeTouch
local function stopStick()
    stickInput=nil
    stickMove=Vector3.zero
    knob.Position=UDim2.fromScale(.5,.5)
end
local function dragStick(position)
    local center=stick.AbsolutePosition+stick.AbsoluteSize/2
    local delta=Vector2.new(position.X,position.Y)-center
    local radius=stick.AbsoluteSize.X*.36
    local move=delta/radius
    if move.Magnitude>1 then move=move.Unit end
    stickMove=Vector3.new(move.X,0,move.Y)
    knob.Position=UDim2.new(.5,move.X*radius,.5,move.Y*radius)
end
stick.InputBegan:Connect(function(inputObject)
    if inputObject.UserInputType==Enum.UserInputType.Touch and not stickInput then
        stickInput=inputObject
        dragStick(inputObject.Position)
    end
end)
inputs.InputChanged:Connect(function(inputObject)
    if inputObject==stickInput then dragStick(inputObject.Position) end
end)
inputs.InputEnded:Connect(function(inputObject)
    if inputObject==stickInput then stopStick() end
end)
local button=hud:WaitForChild("Fire")
local dismount=hud:WaitForChild("Dismount")
local hint=hud:WaitForChild("Hint")
local status=hud:WaitForChild("Status")
local sight=hud:WaitForChild("Sight")
local aimButton=hud:WaitForChild("Precision")
local aimHumanoid
local oldAutoRotate
local touchAim=false
local mouse=player:GetMouse()
local coins=hud:WaitForChild("Coins")
local keyState={}
local DEFAULT_PITCH=math.rad(24)
local yaw,pitch=0,DEFAULT_PITCH
local touchOrbitUntil=0
local movementYaw
local function heading(root)
    local facing=root.CFrame.LookVector
    return math.atan2(-facing.X,-facing.Z)
end
local healthConnection
local isDriving=false

local function updateCoins()
    coins.Text=("%d 코인"):format(player:GetAttribute("TankCoins") or 0)
end
player:GetAttributeChangedSignal("TankCoins"):Connect(updateCoins)
updateCoins()

local function uiBusy()
    return UI.TextOrSystemFocused() or UI.OtherMenuOpen() or hud:GetAttribute("GarageOpen") or hud:GetAttribute("RobotOpen") or hud:GetAttribute("TravelOpen")
end
local function stopFire()
    if firing then net.Fire:FireServer("Stop",inputEpoch) end
    firing=false
    fireInput=nil
end
local function startFire(inputObject)
    if not isDriving or firing or uiBusy() then return end
    inputEpoch=player:GetAttribute("TankInputEpoch")
    if inputEpoch==nil then return end
    firing=true
    fireInput=inputObject
    keepAt=os.clock()+.36
    net.Fire:FireServer("Start",inputEpoch)
end
local function leave()
    stopFire()
    if isDriving then
        if player:GetAttribute("BossRoomId") and not hud:GetAttribute("ConfirmBossExit") then
            hud:SetAttribute("ConfirmBossExit",true)
            dismount.Text="재참전 불가 · 다시 눌러 하차"
            task.delay(4,function() hud:SetAttribute("ConfirmBossExit",false) dismount.Text="하차 [X]" end)
            return
        end
        net.Dismount:FireServer()
    end
end
for _,name in {"GarageOpen","RobotOpen","TravelOpen"} do
    hud:GetAttributeChangedSignal(name):Connect(function() if uiBusy() then stopFire() end end)
end
player:GetAttributeChangedSignal("TankInputEpoch"):Connect(function()
    stopFire()
    driveVelocity=Vector3.zero
end)
inputs.TextBoxFocused:Connect(function() stopFire() stopStick() table.clear(keyState) driveVelocity=Vector3.zero end)
button.InputBegan:Connect(function(inputObject)
    if inputObject.UserInputType==Enum.UserInputType.Touch then startFire(inputObject) end
end)
aimButton.Activated:Connect(function()
    touchAim=not touchAim
    aimButton.Text=touchAim and "AIM · ON" or "AIM"
end)
dismount.Activated:Connect(leave)
inputs.InputBegan:Connect(function(inputObject,processed)
    if not processed and inputObject.UserInputType==Enum.UserInputType.MouseButton1 and not UI.PointerBlocked(inputObject.Position) then startFire(inputObject) end
end)
inputs.InputEnded:Connect(function(inputObject)
    if inputObject==fireInput then stopFire() end
end)
local consumedTouches={}
inputs.InputBegan:Connect(function(input,processed)
    if input.UserInputType==Enum.UserInputType.Touch then consumedTouches[input]=processed or UI.PointerBlocked(input.Position) end
end)
inputs.InputEnded:Connect(function(input) consumedTouches[input]=nil end)
inputs.TouchMoved:Connect(function(input,processed)
    local camera=workspace.CurrentCamera
    if not processed and not consumedTouches[input] and not UI.PointerBlocked(input.Position) and input.Position.X>camera.ViewportSize.X*.48 then
        touchOrbitUntil=os.clock()+.55
        yaw-=input.Delta.X*.009
        pitch=math.clamp(pitch+input.Delta.Y*.006,math.rad(8),math.rad(66))
    end
end)
inputs.InputChanged:Connect(function(input,processed)
    if not isDriving and not processed and input.UserInputType==Enum.UserInputType.MouseMovement
        and inputs:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
        yaw-=input.Delta.X*.009
        pitch=math.clamp(pitch+input.Delta.Y*.006,math.rad(8),math.rad(66))
    end
end)
inputs.WindowFocusReleased:Connect(function()
    stopFire()
    stopStick()
    table.clear(keyState)
end)

local function orbitInput(_,state,input)
    if UI.TextOrSystemFocused() then keyState[input.KeyCode]=nil return Enum.ContextActionResult.Pass end
    keyState[input.KeyCode]=state==Enum.UserInputState.Begin or state==Enum.UserInputState.Change
    return Enum.ContextActionResult.Sink
end
local function leaveInput(_,state)
    if UI.TextOrSystemFocused() then return Enum.ContextActionResult.Pass end
    if state==Enum.UserInputState.Begin then leave() end
    return Enum.ContextActionResult.Sink
end

local function stopAligning()
    TurnClearance.release()
    if aimHumanoid then
        aimHumanoid.AutoRotate=oldAutoRotate
        aimHumanoid=nil
    end
end

local priority=Enum.ContextActionPriority.High.Value+10
actions:BindActionAtPriority("FollowCameraOrbit",orbitInput,false,priority,Enum.KeyCode.Left,Enum.KeyCode.Right,Enum.KeyCode.Up,Enum.KeyCode.Down)
actions:BindActionAtPriority("FollowCameraMove",orbitInput,false,priority,Enum.KeyCode.W,Enum.KeyCode.A,Enum.KeyCode.S,Enum.KeyCode.D)

local function refresh()
    local driving=player:GetAttribute("DrivingTank")==true
    if healthConnection then healthConnection:Disconnect() healthConnection=nil end
    if driving then
        local character=player.Character
        local humanoid=character and character:FindFirstChildOfClass("Humanoid")
        actions:BindActionAtPriority("TankDismount",leaveInput,false,priority,Enum.KeyCode.X)
        if humanoid then
            local function draw()
                status.Text=("%s  ·  체력 %d / %d"):format(player:GetAttribute("TankName") or "전차",math.ceil(humanoid.Health),humanoid.MaxHealth)
            end
            healthConnection=humanoid.HealthChanged:Connect(draw)
            draw()
        end
    else
        actions:UnbindAction("TankDismount")
        stopAligning()
        stopFire()
        driveVelocity=Vector3.zero
        touchAim=false
        aimButton.Text="AIM"
        status.Text="정비소에서 전차에 탑승하세요"
    end
    isDriving=driving
    if driving and inputs.TouchEnabled then
        if previousNativeTouch==nil then previousNativeTouch=guiService.TouchControlsEnabled end
        guiService.TouchControlsEnabled=false
    elseif previousNativeTouch~=nil then
        guiService.TouchControlsEnabled=previousNativeTouch
        previousNativeTouch=nil
        stopStick()
    end
    stick.Visible=inputs.TouchEnabled and driving
    button.Visible=inputs.TouchEnabled and driving
    dismount.Visible=inputs.TouchEnabled and driving
    aimButton.Visible=inputs.TouchEnabled and driving
    sight.Visible=false
    hint.Visible=driving
    hint.Text=inputs.TouchEnabled and "오른쪽 드래그로 시점 이동 · 정비소에서 수리" or "우클릭 정밀 조준  ·  방향키 시점  ·  R 수리  ·  X 하차"
end
player:GetAttributeChangedSignal("DrivingTank"):Connect(refresh)
inputs:GetPropertyChangedSignal("TouchEnabled"):Connect(refresh)
refresh()

local cameraRay=RaycastParams.new()
local aimRay=RaycastParams.new()
local assistClock=0
local assistOffset=0
local function aimHeading(root,camera,dt)
    local direction
    local origin=root.Position-Vector3.new(0,.45,0)
    if touchAim then
        direction=camera.CFrame.LookVector
    else
        local ray=mouse.UnitRay
        local distance=math.abs(ray.Direction.Y)>.001 and (origin.Y-ray.Origin.Y)/ray.Direction.Y or 0
        direction=distance>0 and (ray.Origin+ray.Direction*distance-origin) or ray.Direction
    end
    local heading=Drive.Heading(direction)
    assistClock+=dt
    if assistClock>=.085 then
        assistClock=0
        assistOffset=0
        local limit=touchAim and Drive.TouchAssist or Drive.DesktopAssist
        local best=limit
        local enemies=workspace:FindFirstChild("TankRobotEnemies")
        aimRay.FilterDescendantsInstances={root.Parent}
        for _,model in enemies and enemies:GetChildren() or {} do
            local target=model:FindFirstChild("Hitbox")
            if not target then continue end
            local delta=target.Position-origin
            if delta.Magnitude>Drive.AssistRange then continue end
            local diff=Drive.Heading(delta)-heading
            diff=math.atan2(math.sin(diff),math.cos(diff))
            if math.abs(diff)<best then
                local hit=workspace:Raycast(origin,delta,aimRay)
                if hit and hit.Instance==target then best=math.abs(diff) assistOffset=diff end
            end
        end
    end
    return heading+assistOffset
end

local function steer(root,humanoid,camera,move,dt,aiming)
    if not humanoid then return end
    if aimHumanoid~=humanoid then
        stopAligning()
        aimHumanoid=humanoid
        oldAutoRotate=humanoid.AutoRotate
        humanoid.AutoRotate=false
    end
    local tuning=Drive.Tanks[player:GetAttribute("TankType")] or Drive.Tanks.Light
    if move.Magnitude>1 then move=move.Unit end
    local drag=move.Z>0 and tuning.reverse or 1
    local localMove=Vector3.new(move.X*tuning.strafe,0,move.Z*drag)
    local desired=CFrame.Angles(0,yaw,0):VectorToWorldSpace(localMove)
    local difference=desired-driveVelocity
    local maxStep=dt/(desired.Magnitude>=driveVelocity.Magnitude and tuning.accel or tuning.decel)
    driveVelocity+=difference.Magnitude>maxStep and difference.Unit*maxStep or difference
    humanoid:Move(driveVelocity,false)
    local current=heading(root)
    if aiming or desired.Magnitude>.015 then
        local target=aiming and aimHeading(root,camera,dt) or Drive.Heading(desired)
        local angle=Drive.Turn(current,target,(aiming and tuning.aimTurn or tuning.turn)*dt)
        angle=TurnClearance.resolve(root,current,angle)
        root.CFrame=CFrame.new(root.Position)*CFrame.Angles(0,angle,0)
    else
        assistOffset=0
    end
end
cameraRay.RespectCanCollide=true
local followedCharacter
local entranceRoom
local entranceUntil=0
local distance=11
run:BindToRenderStep("FollowCamera",Enum.RenderPriority.Camera.Value+1,function(dt)
    local char=player.Character
    local root=char and char:FindFirstChild("HumanoidRootPart")
    local camera=workspace.CurrentCamera
    if not root or not camera then return end
    if followedCharacter~=char then
        followedCharacter=char
        yaw=heading(root)
        pitch=DEFAULT_PITCH
        touchOrbitUntil=0
        movementYaw=nil
    end
    if camera.CameraType~=Enum.CameraType.Scriptable then camera.CameraType=Enum.CameraType.Scriptable end
    local sideways=(keyState[Enum.KeyCode.Right] and 1 or 0)-(keyState[Enum.KeyCode.Left] and 1 or 0)
    local vertical=(keyState[Enum.KeyCode.Up] and 1 or 0)-(keyState[Enum.KeyCode.Down] and 1 or 0)
    local rightHeld=inputs:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
    local blocked=uiBusy()
    local movementBlocked=UI.TextOrSystemFocused()
    if movementBlocked then sideways=0 vertical=0 driveVelocity=Vector3.zero end
    local aiming=isDriving and not blocked and not UI.PointerBlocked() and (touchAim or rightHeld)
    local manualOrbit=not movementBlocked and (sideways~=0 or vertical~=0 or os.clock()<touchOrbitUntil or (not isDriving and rightHeld))
    local humanoid=char:FindFirstChildOfClass("Humanoid")

    -- Keep a held movement direction steady as the camera turns to follow it.
    local moveX=(keyState[Enum.KeyCode.D] and 1 or 0)-(keyState[Enum.KeyCode.A] and 1 or 0)
    local moveZ=(keyState[Enum.KeyCode.S] and 1 or 0)-(keyState[Enum.KeyCode.W] and 1 or 0)
    local move=Vector3.new(moveX,0,moveZ)
    if isDriving and move.Magnitude==0 then move=stickMove end
    if movementBlocked then move=Vector3.zero end
    if humanoid and not isDriving then
        if movementBlocked then humanoid:Move(Vector3.zero,false) movementYaw=nil
        elseif move.Magnitude>0 then
            movementYaw=movementYaw or yaw
            humanoid:Move(CFrame.Angles(0,movementYaw,0):VectorToWorldSpace(move.Unit),false)
        elseif movementYaw then
            humanoid:Move(Vector3.zero,false)
            movementYaw=nil
        end
    end

    -- Frame the boss during the entrance countdown. Movement and camera input take priority.
    local roomId=player:GetAttribute("BossRoomId")
    local zone=player:GetAttribute("BossZone")
    local deepScenery=zone=="Snowfield" or zone=="Toxic" or zone=="Volcano"
    local entrancePitch=math.rad((zone=="Toxic" or zone=="Volcano") and 8 or 10)
    if isDriving and roomId and (zone=="Desert" or deepScenery) then
        if entranceRoom~=roomId then
            local arenas=workspace:FindFirstChild("BossArenas")
            local room=arenas and arenas:FindFirstChild("Room_"..roomId)
            local floor=room and room:FindFirstChild("Floor")
            if floor and (root.Position-floor.Position).Magnitude<floor.Size.X/2 then
                entranceRoom=roomId
                entranceUntil=os.clock()+(deepScenery and 6 or 3)
                if not manualOrbit and not aiming and move.Magnitude<.01 then
                    yaw=heading(root)
                    pitch=entrancePitch
                end
            end
        end
    else
        entranceRoom=nil
        entranceUntil=0
    end
    if manualOrbit or aiming or move.Magnitude>=.01 then entranceUntil=0 end
    if manualOrbit then
        yaw+=sideways*1.75*dt
        pitch=math.clamp(pitch+vertical*1.25*dt,math.rad(8),math.rad(66))
    elseif not aiming and (not isDriving or move.Magnitude<.01) then
        local blend=1-math.exp(-5.5*dt)
        local difference=heading(root)-yaw
        yaw+=math.atan2(math.sin(difference),math.cos(difference))*blend
        local restPitch=os.clock()<entranceUntil and entrancePitch or DEFAULT_PITCH
        pitch+=(restPitch-pitch)*blend
    end
    local desiredDistance=isDriving and (aiming and 14.2 or 17) or 11
    distance+=(desiredDistance-distance)*(1-math.exp(-7*dt))
    local focus=root.Position+Vector3.new(0,.45,0)
    local offset=CFrame.fromOrientation(-pitch,yaw,0):VectorToWorldSpace(Vector3.new(0,0,distance))
    cameraRay.FilterDescendantsInstances={char}
    local hit=workspace:Raycast(focus,offset,cameraRay)
    -- These environments extend beyond the invisible driving boundary by a full camera length.
    while hit and deepScenery and roomId and hit.Instance.Name=="Boundary"
        and hit.Instance.Transparency==1 and hit.Instance.Parent:GetAttribute("RoomId")==roomId do
        cameraRay:AddToFilter(hit.Instance)
        hit=workspace:Raycast(focus,offset,cameraRay)
    end
    local eye=hit and focus+offset.Unit*math.max(.6,hit.Distance-.45) or focus+offset
    local shake=math.max(0,1-(os.clock()-shakeAt)/.15)*.012
    -- Keep tall bosses clear of the boss bar during the opening shot.
    local lookFocus=focus
    if (zone=="Toxic" or zone=="Volcano") and roomId and entranceRoom==roomId and not manualOrbit and not aiming then
        local lift=math.clamp((entranceUntil-os.clock())/.5,0,1)*3.6
        lookFocus+=Vector3.yAxis*lift
    end
    camera.CFrame=CFrame.lookAt(eye,lookFocus)*CFrame.Angles(shake*math.sin(os.clock()*112),0,0)
    camera.Focus=CFrame.new(focus)

    if not isDriving then return end
    steer(root,humanoid,camera,move,math.min(dt,.05),aiming)
    if firing then
        if blocked or UI.MenuPointerBlocked() or inputEpoch~=player:GetAttribute("TankInputEpoch") then stopFire()
        elseif os.clock()>=keepAt then
            keepAt=os.clock()+.36
            net.Fire:FireServer("Keep",inputEpoch)
        end
    end
    hitMarker.Visible=os.clock()-hitAt<.22
    local forward=root.CFrame.LookVector
    local origin=root.Position-Vector3.new(0,.45,0)
    aimRay.FilterDescendantsInstances={char}
    local target=workspace:Spherecast(origin,.42,forward*Drive.Range,aimRay)
    local point=target and target.Position or origin+forward*100
    local screen,visible=camera:WorldToScreenPoint(point)
    sight.Visible=visible
    sight.Position=UDim2.fromOffset(screen.X,screen.Y)
    hitMarker.Position=visible and sight.Position or UDim2.fromScale(.5,.5)
    local enemies=workspace:FindFirstChild("TankRobotEnemies")
    sight.TextColor3=target and enemies and target.Instance:IsDescendantOf(enemies)
        and Color3.fromRGB(255,204,92) or Color3.fromRGB(220,250,255)
end)

local function effect(size,color)
    local part=Instance.new("Part")
    part.Size=size
    part.Color=color
    part.Material=Enum.Material.Neon
    part.Anchored=true
    part.CanCollide=false
    part.CanQuery=false
    part.CanTouch=false
    return part
end

local function sound(position,key,speed,volume)
    local emitter=effect(Vector3.new(.1,.1,.1),Color3.new())
    emitter.Position=position
    emitter.Transparency=1
    emitter.Parent=workspace
    local s=Instance.new("Sound",emitter)
    s.SoundId=Drive.Sounds[key]
    s.PlaybackSpeed=speed
    s.Volume=volume
    s.SoundGroup = AudioConfig.GetGroup("CombatSFX")
    s.RollOffMaxDistance=95
    s:Play()
    game.Debris:AddItem(emitter,2.5)
end

require(game.ReplicatedStorage.Shared.Utilities.TankCombatFXPlayer).start(net,
    function(point,owner)
        if owner==player.UserId then shakeAt=os.clock() end
        sound(point,"Launch",1.28,.48)
    end,
    function(point) sound(point,"Hit",1.72,.24) end
)
net.Damage.OnClientEvent:Connect(function(position,damage,fromTank,killed)
    if fromTank and isDriving then
        hitAt=os.clock()
        hitMarker.Visible=true
        hitMarker.TextColor3=killed and Color3.fromRGB(255,202,82) or Color3.new(1,1,1)
    end
    if killed then sound(position,"Kill",.9,.46) end
    local marker=Instance.new("Part")
    marker.Position=position+Vector3.new(0,2,0)
    marker.Size=Vector3.new(.1,.1,.1)
    marker.Transparency=1
    marker.Anchored=true
    marker.CanCollide=false
    marker.CanQuery=false
    marker.Parent=workspace
    local gui=Instance.new("BillboardGui",marker)
    gui.Size=UDim2.fromOffset(90,30)
    gui.AlwaysOnTop=true
    local label=Instance.new("TextLabel",gui)
    label.Size=UDim2.fromScale(1,1)
    label.BackgroundTransparency=1
    label.Text=tostring(damage)
    label.TextColor3=fromTank and Color3.fromRGB(255,221,97) or Color3.fromRGB(100,238,200)
    label.TextStrokeTransparency=.2
    label.TextScaled=true
    label.Font=Enum.Font.GothamBlack
    game:GetService("TweenService"):Create(marker,TweenInfo.new(.65),{Position=marker.Position+Vector3.new(0,3,0)}):Play()
    game.Debris:AddItem(marker,.7)
end)
