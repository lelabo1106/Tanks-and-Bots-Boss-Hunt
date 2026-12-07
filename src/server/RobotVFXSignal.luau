-- One reliable, server-to-client stream for companion presentation. No input handler.
local remote = game:GetService("ReplicatedStorage").TankRobotNet.RobotFX
local Signal = {}
function Signal.send(player, model, phase, data)
    if not model or not model.Parent then return end
    local event = data or {}
    event.model = model
    event.kind = model:GetAttribute("MechanicalKind")
    event.phase = phase
    event.at = workspace:GetServerTimeNow()
    event.epoch = player:GetAttribute("TankInputEpoch")
    event.room = player:GetAttribute("BossRoomId")
    remote:FireAllClients(event)
end
return Signal
