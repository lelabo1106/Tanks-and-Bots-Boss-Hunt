local UI=require(game.ReplicatedStorage.Shared.Utilities.GameUI)
local Players=game:GetService("Players")
local Input=game:GetService("UserInputService")
local Run=game:GetService("RunService")
local P=Players.LocalPlayer
local Config=require(game.ReplicatedStorage.Shared.Config.TankSkillConfig)
local Tanks=require(game.ReplicatedStorage.Shared.Config.TankConfig)
local function minimumTankName(tier)
 for _,id in Tanks.EnabledIds do local def=Tanks.Definitions[id] if def.Tier==tier then return def.Name end end
 return "전차"
end
local net=game.ReplicatedStorage:WaitForChild("TankRobotNet")
local remote=net:WaitForChild("TankSkillRequest")
local gui=Instance.new("ScreenGui") gui.Name="TankSkillHUD" gui.ResetOnSpawn=false gui.Parent=P.PlayerGui
local HUD=require(game.ReplicatedStorage.Shared.Utilities.CombatHUDView)
local Display=require(game.ReplicatedStorage.Shared.Config.CombatHUDDisplayConfig)
local group=HUD.Group("Tank") local frame=group.Frame local view=group.HUD
local selection=Instance.new("Highlight") selection.FillTransparency=.9 selection.OutlineColor=Color3.fromRGB(255,221,87) selection.Parent=gui
local selected local state local busy=false local buttons={}
local function isTarget(part)
 return part and part:IsA("BasePart") and part.Name=="Hitbox" and part.Parent and part.Parent:GetAttribute("MaxHealth")~=nil
end
local function rayTarget(position)
 local camera=workspace.CurrentCamera
 local ray=position and camera:ScreenPointToRay(position.X,position.Y) or camera:ViewportPointToRay(camera.ViewportSize.X/2,camera.ViewportSize.Y/2)
 local params=RaycastParams.new() params.FilterDescendantsInstances={P.Character}
 local range=0 for _,cfg in Config.Definitions do range=math.max(range,cfg.Range or 0) end
 local hit=workspace:Raycast(ray.Origin,ray.Direction*range,params)
 return hit and isTarget(hit.Instance) and hit.Instance or nil
end
local function choose(part)
 if not isTarget(part) then return end
 selected=part selection.Adornee=part.Parent
end
Input.InputBegan:Connect(function(input,processed)
 if not processed and not UI.PointerBlocked(input.Position) and input.UserInputType==Enum.UserInputType.MouseButton1 then choose(P:GetMouse().Target) end
end)
Input.TouchTapInWorld:Connect(function(position,processed) if not processed and not UI.PointerBlocked(position) then choose(rayTarget(position)) end end)
local function use(id)
 if UI.TextOrSystemFocused() then return end
 if busy or not P:GetAttribute("DrivingTank") then return end
 local cfg=Config.Definitions[id]
 local target
 if cfg.TargetingRules~="Self" then
  if not isTarget(selected) then choose(rayTarget()) end
  target=selected
  if not isTarget(target) then view:Message("몬스터를 클릭/터치하거나 화면 중앙으로 조준하세요.") return end
 end
 busy=true
 local connected,ok,message,snapshot=pcall(remote.InvokeServer,remote,"Use",id,target)
 busy=false
 view:Message(connected and message or "스킬 연결을 다시 확인하세요.")
 if snapshot then state=snapshot end
end
local manual={}
for _,id in Config.Order do if Config.Definitions[id].ActivationType=="Manual" then table.insert(manual,id) end end
for i,id in manual do
 local cfg=Config.Definitions[id]
 local b=HUD.Button(group,id,Display.Names[id] or cfg.Name,cfg.Key,function() use(id) end) buttons[id]=b
end
Input.InputBegan:Connect(function(input,processed)
 if processed or Input:GetFocusedTextBox() then return end
 for _,id in manual do if input.KeyCode==Enum.KeyCode[Config.Definitions[id].Key] then use(id) return end end
end)
task.spawn(function()
 while task.wait(math.max(Config.SnapshotInterval,.3)) do
  if P:GetAttribute("DrivingTank") and not busy then
   local connected,ok,_,snapshot=pcall(remote.InvokeServer,remote,"Snapshot")
   if connected and ok then state=snapshot end
  end
 end
end)
Run.RenderStepped:Connect(function()
 local driving=P:GetAttribute("DrivingTank")==true
 local hum=P.Character and P.Character:FindFirstChildOfClass("Humanoid")
 local alive=hum and hum.Health>0 and not P:GetAttribute("BossSpectator")
 frame.Visible=driving and alive selection.Enabled=driving and alive
 view.Passive.Visible=driving and alive and not view.Metrics.compact
 if not driving or not alive then selected=nil selection.Adornee=nil return end
 if selected and not isTarget(selected) then selected=nil selection.Adornee=nil end
 local now=workspace:GetServerTimeNow()
 local entries={} for _,v in state and state.skills or {} do entries[v.id]=v end
 local passive=entries.PrecisionShell local cfgP=Config.Definitions.PrecisionShell
 view.Passive.Text=passive and passive.unlocked and ("정밀 포탄 · 자동 "..tostring(P:GetAttribute("PrecisionHitCount") or 0).."/"..cfgP.HitEvery) or "정밀 포탄 · 해금 대기"
 local waiting=P:GetAttribute("BossRoomId") and not P:GetAttribute("BossCombatActive")
 for _,id in manual do
  local entry=entries[id] local cfg=Config.Definitions[id]
  local remaining=entry and math.max(0,entry.untilTime-now) or 0
  local copy,mode
  if not entry then copy="동기화 중" mode="blocked"
  elseif not entry.unlocked then copy=view.Metrics.compact and "잠김" or ("강화 "..cfg.UnlockRequirement.." · "..minimumTankName(cfg.MinTier)) mode="locked"
  elseif remaining>0 then copy=math.ceil(remaining).."초" mode="cooldown"
  elseif waiting then copy="전투 대기" mode="blocked"
  else copy="준비" mode="ready" end
  HUD.State(group,id,copy,mode,true)
 end
end)
