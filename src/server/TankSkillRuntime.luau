local Skills=require(script.Parent.TankSkillService)
local Economy=require(script.Parent.TankEconomy)
local Config=require(game.ReplicatedStorage.Shared.Config.TankSkillConfig)
local remote=game.ReplicatedStorage.TankRobotNet.TankSkillRequest
local last={}
remote.OnServerInvoke=function(player,action,id,target)
 if Economy.Get(player)==nil then return false,"데이터 로딩 중" end
 if action=="Snapshot" then
  local now=os.clock()
  if now-(last[player] or -math.huge)<Config.SnapshotInterval then return false,"갱신 대기" end
  last[player]=now return true,"",Skills.Snapshot(player)
 end
 if action~="Use" then return false,"잘못된 요청" end
 local ok,message=Skills.RequestManual(player,id,target)
 return ok,message,Skills.Snapshot(player)
end
game.Players.PlayerRemoving:Connect(function(player) last[player]=nil end)