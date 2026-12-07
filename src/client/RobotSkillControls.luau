local UI=require(game.ReplicatedStorage.Shared.Utilities.GameUI)
local P=game.Players.LocalPlayer
local Input=game:GetService("UserInputService")
local Config=require(game.ReplicatedStorage.Shared.Config.RobotSkillConfig)
local RobotConfig=require(game.ReplicatedStorage.Shared.Config.RobotConfig)
local Presentation=require(game.ReplicatedStorage.Shared.Utilities.RobotSkillPresentation)
local Run=game:GetService("RunService")
local remote=game.ReplicatedStorage.TankRobotNet:WaitForChild("RobotSkillRequest")
local gui=Instance.new("ScreenGui") gui.Name="RobotSkillHUD" gui.ResetOnSpawn=false gui.Parent=P.PlayerGui
local HUD=require(game.ReplicatedStorage.Shared.Utilities.CombatHUDView)
local group=HUD.Group("Robot") local frame=group.Frame local view=group.HUD local detail=view.Nova
local selection=Instance.new("Highlight",gui) selection.FillTransparency=1 selection.OutlineColor=Color3.fromRGB(100,255,210)
frame.Visible=false detail.Visible=false selection.Enabled=false
local selected local state local busy=false local buttons={}
local render
P:GetAttributeChangedSignal("DrivingTank"):Connect(function()
 state=nil selected=nil selection.Adornee=nil
 frame.Visible=false detail.Visible=false selection.Enabled=false
 for _,b in buttons do b.Visible=false end
end)
local function accept(snap)
 if snap and (not state or snap.serverTime>=state.serverTime) then state=snap if render then render() end end
end
local function valid(part) return part and part:IsA("BasePart") and part.Name=="Hitbox" and part.Parent and part.Parent:GetAttribute("MaxHealth") end
local function choose(part) if valid(part) then selected=part selection.Adornee=part.Parent end end
local function ray(position)
 local cam=workspace.CurrentCamera
 local r=position and cam:ScreenPointToRay(position.X,position.Y) or cam:ViewportPointToRay(cam.ViewportSize.X/2,cam.ViewportSize.Y/2)
 local params=RaycastParams.new() params.FilterDescendantsInstances={P.Character}
 local maxRange=0 for _,recipe in RobotConfig.Recipes do maxRange=math.max(maxRange,recipe.range) end
 for _,defs in Config.Definitions do for _,s in defs do maxRange=math.max(maxRange,(s.RangeBonus or 0)+RobotConfig.Recipes[#RobotConfig.Recipes].range) end end
 local hit=workspace:Raycast(r.Origin,r.Direction*(maxRange+RobotConfig.Follow.TeleportDistance),params)
 return hit and hit.Instance
end
Input.InputBegan:Connect(function(i,processed) if not processed and not UI.PointerBlocked(i.Position) and i.UserInputType==Enum.UserInputType.MouseButton1 then choose(P:GetMouse().Target) end end)
Input.TouchTapInWorld:Connect(function(pos,processed) if not processed and not UI.PointerBlocked(pos) then choose(ray(pos)) end end)
local skills={}
for _,kind in {"Guard","Sentinel","Nova"} do
 for _,s in Config.Definitions[kind] do if s.Manual then table.insert(skills,s) end end
end
local function use(id)
 if UI.TextOrSystemFocused() then return end
 if busy or not P:GetAttribute("DrivingTank") or not state or not state.driving or not state.available[id] then return end
 if id=="NovaSupernova" and not valid(selected) then choose(ray()) end
 busy=true
 local connected,ok,message,snap=pcall(remote.InvokeServer,remote,"Use",id,id=="NovaSupernova" and selected or nil)
 busy=false
 view:Message(connected and message or "연결을 다시 확인하세요.")
 accept(snap)
end
for i,s in skills do
 local b=HUD.Button(group,s.id,s.id=="NovaSupernova" and "초신성 포격" or s.name,s.Key,function() use(s.id) end)
 b.Visible=false buttons[s.id]=b
end
Input.InputBegan:Connect(function(i,processed)
 if processed or Input:GetFocusedTextBox() then return end
 for _,s in skills do if i.KeyCode==Enum.KeyCode[s.Key] then use(s.id) end end
end)
render=function()
 local hum=P.Character and P.Character:FindFirstChildOfClass("Humanoid")
 local driving=P:GetAttribute("DrivingTank")==true and not P:GetAttribute("BossSpectator") and hum~=nil and hum.Health>0 and state~=nil and state.driving==true
 local any=false
 for _,s in skills do local show=driving and state.available[s.id]==true buttons[s.id].Visible=show any=any or show end
 frame.Visible=any
 local hasNova=driving and state.available.NovaSupernova==true and #state.nova>0
 detail.Visible=hasNova selection.Enabled=hasNova
 if not hasNova then selected=nil selection.Adornee=nil end
 if not any then return end
 local now=workspace:GetServerTimeNow()
 local nova=Presentation.Nova(state,now)
 local lines={}
 for _,n in state.nova do local remaining=math.max(0,n.untilTime-now)
  table.insert(lines,("#%03d %s"):format(n.number,n.pending and "준비 중" or remaining>0 and (math.ceil(remaining).."초") or "준비")) end
 detail.Text=table.concat(lines,"  |  ")
 for _,s in skills do
  local show=state.available[s.id]==true local copy,mode
  if not show then copy="해금된 동행 로봇 필요" mode="locked"
  elseif s.id=="NovaSupernova" then
   copy=("준비 %d/%d"):format(nova.ready,nova.total)
   if nova.ready==0 and nova.nextTime then copy=copy.." · "..nova.nextTime.."초" end
   mode=nova.ready>0 and "ready" or "cooldown"
  else
   local remaining=math.max(0,(s.id=="GuardShield" and state.guard or state.sentinel)-math.max(0,now-state.serverTime))
   if remaining>0 then copy=math.ceil(remaining).."초" mode="cooldown"
   elseif state.shieldHP>0 then copy="실드 사용 중" mode="blocked"
   else copy="준비" mode="ready" end
  end
  HUD.State(group,s.id,copy,mode,show)
 end
end
local elapsed=0
Run.Heartbeat:Connect(function(dt)
 elapsed+=dt if elapsed<.1 then return end elapsed=0
 render()
end)
task.spawn(function()
 while task.wait(Config.SnapshotInterval+.1) do
  if P:GetAttribute("DrivingTank") and not busy then
   local connected,ok,_,snap=pcall(remote.InvokeServer,remote,"Snapshot")
   if connected and ok then accept(snap) end
  end
 end
end)
