local C=require(script.Parent.Parent.Config.DispatchConfig)
local R=require(script.Parent.Parent.Config.RobotConfig)
local D={}
function D.Rate(robot,zoneId)
 local old=R.LegacyDispatch local tier=robot.tier
 local damage=old.Damage[tier]*(1+(robot.level-1)*old.LevelGrowth)*(1+robot.stars*old.StarGrowth)
 local abilities=math.min(tier,robot.stars)
 if abilities>=1 then damage*=old.AbilityPower end
 damage=math.floor(damage+C.RateRoundingOffset)
 local interval=old.Interval[tier]
 if abilities>=2 then interval*=old.AbilitySpeed end
 if abilities>=5 then interval*=old.FinalAbilitySpeed end
 local output=damage*(old.Interval[tier]/interval)*(1+(abilities>=4 and old.CritChance or 0)*old.CritBonus)
 if abilities>=3 then output*=C.SplashFactor end
 if abilities>=5 then output*=C.FinalAbilityFactor end
 return C.Income[zoneId]*math.min(1,output/C.Recommended[zoneId])^C.EfficiencyExponent
end
function D.Valid(n) return type(n)=="number" and n==n and n>=0 and n<1e15 end
function D.Account(saved,now)
 saved=type(saved)=="table" and saved or {}
 return {cursor=D.Valid(saved.cursor) and math.min(saved.cursor,now) or now,
  accrued=D.Valid(saved.accrued) and saved.accrued or 0,
  due=D.Valid(saved.due) and saved.due>=now and math.min(saved.due,now+C.Interval) or now+C.Interval}
end
function D.Accrue(a,rate,now,offline)
 assert(D.Valid(now) and D.Valid(rate),"invalid server dispatch time/rate")
 local elapsed=math.max(0,now-a.cursor)
 if offline then elapsed=math.min(elapsed,C.OfflineMaxSeconds) end
 a.accrued+=elapsed*rate/60 a.cursor=math.max(a.cursor,now)
 return elapsed
end
function D.Pay(a,now,force)
 if not force and now<a.due then return 0 end
 assert(C.Rounding=="FloorCarry","unsupported dispatch rounding")
 local whole=math.floor(a.accrued+C.Epsilon)
 a.accrued=math.max(0,a.accrued-whole) a.due=now+C.Interval
 return whole
end
return D
