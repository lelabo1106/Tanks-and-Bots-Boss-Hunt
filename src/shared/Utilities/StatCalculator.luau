local Config=require(game.ReplicatedStorage.Shared.Config.TankConfig)
local S={}
function S.Tank(base,levels,accessories,effects)
 local b=accessories or {}
 local result={Name=base.Name}
 for _,key in Config.StatOrder do result[key]=base[key]+(levels[key] or 0)*Config.UpgradeDelta[key] end
 result.Damage*=1+(b.TankDamage or 0)
 result.Health*=1+(b.TankHealth or 0)
 result.Speed*=1+(b.TankSpeed or 0)
 result.Interval/=1+(b.TankAttackSpeed or 0)
 local e=effects or {}
 result.Damage*=1+(e.DamageBonus or 0)
 result.Interval/=1+(e.AttackSpeedBonus or 0)
 return result
end
function S.Heal(current,maxHealth,fraction)
 return math.min(maxHealth,current+maxHealth*fraction)
end
function S.SkillDamage(base,multiplier)
 return S.Damage(base,0,multiplier,0,"Normal")
end
-- Future effects remain separate inputs; no boosts or manual skills are enabled here.
function S.Damage(base,accessoryBonus,skillMultiplier,boostBonus,targetClass)
 local Boost=require(game.ReplicatedStorage.Shared.Config.BoostConfig)
 local fraction=targetClass=="Boss" and Boost.BossEffect or Boost.NormalEffect
 return base*(1+(accessoryBonus or 0))*(skillMultiplier or 1)*(1+(boostBonus or 0)*fraction)
end
function S.Robot(recipe,robot,config,bonuses)
 local b=bonuses or {}
 return {
 Damage=recipe.damage*(1+config.LevelGrowth*(robot.level-1))*(1+config.StarGrowth*robot.stars)*(1+(b.RobotDamage or 0)),
 Interval=recipe.interval/(1+(b.RobotAttackSpeed or 0)),
 Range=recipe.range*(1+(b.RobotRange or 0))
 }
end
function S.RobotLevelCost(robot,config)
 local raw=config.LevelCostBase[robot.tier]*config.LevelCostGrowth^(robot.level-1)
 if config.LevelCostRounding=="Ceil" then return math.ceil(raw) end
 if config.LevelCostRounding=="Floor" then return math.floor(raw) end
 return math.floor(raw+.5)
end
function S.Accessory(item,config)
 local result={} local def=config.ById[item.kind]
 if not def or not config.Rarity[item.rarity] or not config.Zones[item.zone] then return result end
 local multiplier=config.Rarity[item.rarity]*config.Zones[item.zone]
 for key,value in def.bonus do result[key]=value*multiplier end
 return result
end
return S