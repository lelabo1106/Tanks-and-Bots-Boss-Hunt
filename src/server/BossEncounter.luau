-- Actual encounter state used by BossRooms and MonsterCombat; clock/damage injected for tests.
local E={Rooms={}}
function E.New(id,zone,config,finalHit)
 assert(type(id)=="string" and config.Definitions[zone],"invalid room")
 local r={id=id,zone=zone,state="WAITING",members={},order={},ledger={},hits={},config=config,finalHit=finalHit}
 function r:Join(userId)
  if self.state~="WAITING" or self.members[userId] or #self.order>=config.MaxPlayers then return false end
  self.members[userId]="WAITING" table.insert(self.order,userId) return true
 end
 function r:Leave(userId)
  if not self.members[userId] then return false end
  if self.state=="WAITING" then self.members[userId]=nil table.remove(self.order,table.find(self.order,userId))
  else self.members[userId]="LEFT" end
  return true
 end
 function r:Start(now,utc,maxHP)
  if self.state~="WAITING" or #self.order<1 or #self.order>config.MaxPlayers then return false end
  self.roster=table.clone(self.order) self.startN=#self.roster
  self.maxHP=maxHP or config.Definitions[zone].hp self.hp=self.maxHP
  self.startedAt=now self.deadline=now+config.TimeLimit self.utc=utc
  for _,uid in self.roster do self.members[uid]="ACTIVE" end
  self.state="ACTIVE" return true
 end
 function r:Spectate(uid)
  if self.state~="ACTIVE" or self.members[uid]~="ACTIVE" then return false end
  self.members[uid]="SPECTATOR" return true
 end
 function r:CanHit(uid,roomId,now)
  return self.state=="ACTIVE" and now<self.deadline and roomId==self.id and self.members[uid]=="ACTIVE"
 end
 function r:Finish(success,now)
  if self.state~="ACTIVE" then return false end
  self.state=success and now<self.deadline and "SUCCESS" or "FAILURE"
  self.finishedAt=now return true
 end
 function r:Hit(uid,roomId,raw,now,hitId)
  if not self:CanHit(uid,roomId,now) then if self.state=="ACTIVE" and now>=self.deadline then self:Finish(false,now) end return 0 end
  if hitId and self.hits[hitId] then return 0 end
  local applied=self.finalHit(self.hp,raw)
  if applied<=0 then return 0 end
  if hitId then self.hits[hitId]=true end
  self.hp-=applied self.ledger[uid]=(self.ledger[uid] or 0)+applied
  if self.hp<=0 then self:Finish(true,now) end
  return applied
 end
 function r:Tick(now)
  if self.state~="ACTIVE" then return self.state end
  local active=0 for _,uid in self.roster do if self.members[uid]=="ACTIVE" then active+=1 end end
  if now>=self.deadline or active==0 and config.WipePolicy=="ImmediateFailure" then self:Finish(false,now) end
  return self.state
 end
 return r
end
function E.CanEnter(cooldowns,zone,utc) return (cooldowns[zone] or 0)<=utc end
return E
