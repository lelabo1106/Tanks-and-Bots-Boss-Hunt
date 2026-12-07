local Service=require(script.Parent.RobotCombatService)
local Economy=require(script.Parent.TankEconomy)
local Config=require(game.ReplicatedStorage.Shared.Config.RobotSkillConfig)
local remote=game.ReplicatedStorage.TankRobotNet.RobotSkillRequest
local last={}
remote.OnServerInvoke=function(p,action,id,target)
 if Economy.Get(p)==nil then return false,"플레이어 데이터 로딩 중" end
 if action=="Snapshot" then
  local now=os.clock()
  if now-(last[p] or -math.huge)<Config.SnapshotInterval then return false,"갱신 대기" end
  last[p]=now return true,"",Service.Snapshot(p)
 end
 if action~="Use" then return false,"잘못된 요청" end
 local ok,message=Service.Request(p,id,target)
 return ok,message,Service.Snapshot(p)
end
game.Players.PlayerRemoving:Connect(function(p) last[p]=nil end)