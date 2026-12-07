if not game.RunService:IsStudio() or game.GameId~=0 then return end
local p=game.Players.LocalPlayer
local rs=game.ReplicatedStorage
local bus=rs:WaitForChild("QA7MultiBus",120)
if not bus then return end
local meter=require(rs.QA7Metrics)()
local net=rs:WaitForChild("TankRobotNet")
local observed={}
for _,s in {"FX","RobotFX","BossAttackContactFX"} do
    local r=net:WaitForChild(s,15)
    if r then r.OnClientEvent:Connect(function(op)
        local key=s.."/"..(if type(op)=="table" then tostring(op.phase or op.pattern or op.result) else tostring(op))
        observed[key]=(observed[key] or 0)+1
    end) end
end
local firing=0
bus.OnClientEvent:Connect(function(i,op,arg)
    local ok,r=xpcall(function()
        if op=="room" then
            local pass,msg,state=net.BossRequest:InvokeServer(arg[1],arg[2])
            return {ok=pass,msg=msg,current=state and state.current}
        elseif op=="mount" then
            local stand=workspace.TankRobotMap.PersonalBases:WaitForChild(arg,10):WaitForChild("TankStand",10)
            for _=1,4 do
                if p:GetAttribute("DrivingTank") then return true end
                for _,pr in {stand.RepairTank,stand.DeployTank} do
                    pr:InputHoldBegin();task.wait(math.max(.2,pr.HoldDuration+.12));pr:InputHoldEnd();task.wait(.25)
                end
            end
            return p:GetAttribute("DrivingTank")==true
        elseif op=="begin" then
            observed={};meter.start();return true
        elseif op=="finish" then
            local s=meter.finish();s.observed=table.clone(observed);s.player=p.Name
            s.viewport=tostring(workspace.CurrentCamera.ViewportSize)
            s.room=p:GetAttribute("BossRoomId");s.spectator=p:GetAttribute("BossSpectator")
            return s
        elseif op=="snapshot" then return meter.snapshot()
        elseif op=="fire" then
            firing+=1
            local token=firing
            task.spawn(function()
                local epoch=p:GetAttribute("TankInputEpoch")
                net.Fire:FireServer("Start",epoch)
                local deadline=os.clock()+arg
                repeat task.wait(.35);net.Fire:FireServer("Keep",epoch) until token~=firing or os.clock()>deadline
                net.Fire:FireServer("Stop",epoch)
            end)
            return true
        end
    end,debug.traceback)
    bus:FireServer("reply",i,{ok=ok,r=r})
end)
bus:FireServer("ready")
