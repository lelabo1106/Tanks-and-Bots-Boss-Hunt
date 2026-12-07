local Stats=require(game.ReplicatedStorage.Shared.Utilities.StatCalculator)
local VFX=require(script.Parent.RobotVFXSignal)
local D={} local shields={}
local Players=game:GetService("Players")
function D.Calculate(base,multiplier) return Stats.SkillDamage(base,multiplier or 1) end
function D.Applied(health,damage)
 if type(damage)~="number" or damage~=damage or damage<=0 or damage==math.huge then return 0 end
 return math.min(math.max(0,health),damage)
end
-- Called once at the hit boundary, after all damage multipliers.
function D.FinalHit(health,damage)
 if type(damage)~="number" or damage~=damage or damage<=0 or damage==math.huge then return 0 end
 return D.Applied(health,math.ceil(damage))
end
function D.IntegerHealth(value) return math.max(0,math.ceil(value)) end
-- Keep fractional recovery between ticks instead of rounding each tick up.
function D.RecoverInteger(current,maximum,amount,remainder)
 local accrued=math.max(0,amount)+(remainder or 0)
 local whole=math.floor(accrued)
 local hp=math.min(maximum,current+whole)
 return hp,hp>=maximum and 0 or accrued-whole
end
function D.Heal(humanoid,fraction)
 if humanoid.Health<=0 then return false end
 humanoid.Health=Stats.Heal(humanoid.Health,humanoid.MaxHealth,fraction)
 return true
end
function D.Shield(player)
 local s=shields[player]
 if s and (s.untilTime<=workspace:GetServerTimeNow() or s.hp<=0) then D.ClearShield(player) return nil end
 return s
end
function D.ClearShield(player)
 local shield=shields[player]
 if shield then VFX.send(player,shield.visualSource,"ShieldEnd",{skill=shield.kind,untilTime=shield.untilTime}) end
 shields[player]=nil
 player:SetAttribute("TankShieldHP",0) player:SetAttribute("TankShieldUntil",0)
end
function D.GiveShield(player,humanoid,fraction,duration,kind,visualSource)
 if D.Shield(player) or humanoid.Health<=0 then return false end
 local s={hp=humanoid.MaxHealth*fraction,untilTime=workspace:GetServerTimeNow()+duration,kind=kind,visualSource=visualSource}
 shields[player]=s
 player:SetAttribute("TankShieldHP",s.hp) player:SetAttribute("TankShieldUntil",s.untilTime)
 return true
end
function D.ToHumanoid(humanoid,damage)
 local amount=D.Applied(math.huge,damage)
 if amount<=0 or humanoid.Health<=0 then return end
 local player=Players:GetPlayerFromCharacter(humanoid.Parent)
 local s=player and D.Shield(player)
 if s then
  local absorbed=math.min(s.hp,amount) s.hp-=absorbed amount-=absorbed
  player:SetAttribute("TankShieldHP",s.hp)
  if absorbed>0 then VFX.send(player,s.visualSource,"ShieldAbsorb",{skill=s.kind,amount=absorbed,untilTime=s.untilTime}) end
  if s.hp<=0 then D.ClearShield(player) end
 end
 if amount>0 then humanoid:TakeDamage(amount) end
end
Players.PlayerRemoving:Connect(function(p) shields[p]=nil end)
return D
