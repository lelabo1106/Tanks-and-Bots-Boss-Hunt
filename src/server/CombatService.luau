local C={} local adapter
function C.Bind(callbacks) assert(not adapter,"combat adapter already bound") adapter=callbacks end
function C.Validate(player,target,range,classes,origin)
 if not adapter then return false end
 return adapter.Validate(player,target,range,classes,origin)
end
function C.Strike(player,target,damage,skillId,range,classes,source,origin)
 if not C.Validate(player,target,range,classes,origin) then return false end
 return adapter.Strike(player,target,damage,skillId,source)
end
function C.AreaStrike(player,target,damage,skillId,center,radius,classes,ignore,source)
 return adapter and adapter.AreaStrike(player,target,damage,skillId,center,radius,classes,ignore,source)
end
function C.Nearby(player,target,radius,maxTargets,classes)
 return adapter and adapter.Nearby(player,target,radius,maxTargets,classes) or {}
end
function C.Find(player,origin,range,preferred)
 return adapter and adapter.Find(player,origin,range,preferred)
end
function C.Class(target) return adapter and adapter.Class(target) end
function C.Slow(player,target,fraction,duration)
 return adapter and adapter.Slow(player,target,fraction,duration)
end
function C.LineTargets(player,origin,target,length,width,maxTargets,classes)
 return adapter and adapter.LineTargets(player,origin,target,length,width,maxTargets,classes) or {}
end
return C