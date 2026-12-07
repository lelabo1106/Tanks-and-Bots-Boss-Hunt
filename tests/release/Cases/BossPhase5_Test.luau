return function(t)
 local E=require(game.ServerScriptService.BossEncounter)
 local R=require(game.ServerScriptService.BossRewards)
 local D=require(game.ServerScriptService.DamageService)
 local C=require(game.ReplicatedStorage.Shared.Config.BossConfig)
 local A=require(game.ReplicatedStorage.AccessoryConfig)
 local Journal=require(game.ServerScriptService.BossOutcomeStore)
 local Profiles=require(game.ServerScriptService.PlayerProfileStore)
 local function clone(v) if type(v)~="table" then return v end local r={} for k,x in v do r[k]=clone(x) end return r end
 local function rng(winner,ticket,kind)
  return {NextInteger=function(_,lo,hi) return hi==12 and (kind or 1) or math.min(winner or 1,hi) end,NextNumber=function() return ticket or 0 end}
 end
 local function encounter(zone,n)
  local e=E.New("test-"..zone.."-"..n,zone,C,D.FinalHit)
  for uid=1,n do assert(e:Join(uid)) end assert(e:Start(100,1000))
  return e
 end
 local function won(zone,n)
  local e=encounter(zone,n)
  for uid=1,n do assert(e:Hit(uid,e.id,e.maxHP*.1,101)>0) end
  e:Hit(1,e.id,e.maxHP,102) return e
 end
 for _,zone in C.EnabledZones do for n=1,4 do
  -- Five regions times four player counts use the production encounter/reward modules.
  t.test(zone.." "..n.." players fixed HP and exact reward contract",function()
   local e=won(zone,n) assert(e.maxHP==C.Definitions[zone].hp and e.startN==n and e.state=="SUCCESS")
   local plan=R.Build(e,C,A.Items,2000,rng(n,85,12)) local coins,items,fragments=0,0,0
   for uid=1,n do local reward=plan.rewards[tostring(uid)]
    assert(reward.coins==math.floor(C.Definitions[zone].reward/n)) coins+=reward.coins
    assert(reward.cooldownUntil==2000+C.Definitions[zone].cooldown)
    if reward.item then items+=1 assert(reward.item.kind==A.Items[12].id and reward.item.rarity==5 and reward.item.zone==zone) end
    if reward.fragment then fragments+=1 assert(reward.fragment.rarity==5 and reward.fragment.zone==zone and reward.fragment.count==1) end
   end
   assert(items==1 and fragments==n-1 and coins<=C.Definitions[zone].reward)
  end)
 end end
 t.test("duplicate and fifth admission rejected; active roster immutable",function()
  local e=E.New("capacity","Grassland",C,D.FinalHit)
  assert(e:Join(1) and not e:Join(1)) for i=2,4 do assert(e:Join(i)) end assert(not e:Join(5))
  assert(e:Start(0,0) and not e:Join(5) and not e:Start(2,2) and e.startN==4)
 end)
 t.test("empty room cannot start",function() assert(not E.New("empty","Grassland",C,D.FinalHit):Start(0,0)) end)
 t.test("room and outsider isolation in both directions",function()
  local a,b=encounter("Grassland",1),encounter("Desert",1)
  assert(a:Hit(1,b.id,100,101)==0 and a:Hit(2,a.id,100,101)==0)
  assert(b:Hit(1,a.id,100,101)==0 and a.hp==a.maxHP and b.hp==b.maxHP)
 end)
 t.test("tank plus robot contribution; final ceil once; duplicate hit and overkill",function()
  local e=encounter("Grassland",1)
  assert(e:Hit(1,e.id,2.1,101,"tank-shot")==3)
  assert(e:Hit(1,e.id,3.1,101,"robot-shot")==4 and e.ledger[1]==7)
  assert(e:Hit(1,e.id,2.1,101,"tank-shot")==0)
  assert(e:Hit(1,e.id,e.maxHP*10,102)==e.maxHP-7)
  assert(e.ledger[1]==e.maxHP and e:Hit(1,e.id,100,103)==0)
 end)
 t.test("10 percent below exact above eligibility and no last hit priority",function()
  local e=encounter("Grassland",4)
  e:Hit(1,e.id,e.maxHP*.1-1,101) e:Hit(2,e.id,e.maxHP*.1,101) e:Hit(3,e.id,e.maxHP*.1+1,101)
  e:Hit(4,e.id,e.maxHP,102)
  local p=R.Build(e,C,A.Items,2000,rng(1,0,1))
  assert(p.winner==2 and not p.rewards["1"].fragment and p.rewards["3"].fragment and p.rewards["4"].fragment)
  assert(p.rewards["1"].coins==200)
 end)
 t.test("remaining spectator keeps qualification but cannot attack",function()
  local e=encounter("Grassland",2) e:Hit(1,e.id,e.maxHP*.1,101) assert(e:Spectate(1))
  assert(not e:Spectate(1) and e:Hit(1,e.id,999,102)==0 and not e:Join(1))
  e:Hit(2,e.id,e.maxHP,103) local p=R.Build(e,C,A.Items,2000,rng())
  assert(p.winner==1 and p.rewards["1"].coins==400 and p.rewards["1"].item)
 end)
 t.test("leaver forfeit preserves denominator and no redistribution",function()
  local e=encounter("Grassland",3) e:Hit(1,e.id,e.maxHP*.2,101) e:Leave(1)
  e:Hit(2,e.id,e.maxHP,102) local p=R.Build(e,C,A.Items,2000,rng())
  assert(e.startN==3 and not p.rewards["1"] and p.rewards["2"].coins==266 and p.rewards["3"].coins==266)
  assert(not p.rewards["3"].fragment and p.rewards["3"].cooldownUntil==2120)
 end)
 t.test("zero qualified remaining participants receives no accessory or fragments",function()
  local e=encounter("Grassland",2) e:Hit(1,e.id,e.maxHP*.95,101) e:Leave(1) e:Hit(2,e.id,e.maxHP,102)
  local p=R.Build(e,C,A.Items,2000,rng()) assert(not p.winner and p.rewards["2"].coins==400 and not p.rewards["2"].item and not p.rewards["2"].fragment)
 end)
 t.test("600 second exact boundary loses; just before wins; terminal race once",function()
  local e=encounter("Grassland",1) assert(e.deadline==700 and e:Hit(1,e.id,e.maxHP,700)==0 and e.state=="FAILURE")
  assert(not e:Finish(true,699)) local w=encounter("Grassland",1)
  assert(w:Hit(1,w.id,w.maxHP,699.999)==w.maxHP and w.state=="SUCCESS")
  assert(not w:Finish(false,700) and w:Tick(701)=="SUCCESS")
 end)
 t.test("wipe immediate failure and no rewards or cooldowns",function()
  local e=encounter("Grassland",1) e:Spectate(1) assert(e:Tick(101)=="FAILURE")
  assert(next(R.Build(e,C,A.Items,2000,rng()).rewards)==nil)
 end)
 t.test("rarity boundary tickets match 85 14 1",function()
  for _,v in {{0,4},{84.999,4},{85,5},{98.999,5},{99,6},{99.999,6}} do assert(R.Rarity(C.AccessoryWeights,v[1])==v[2]) end
  local counts={0,0,0,0,0,0} for i=0,9999 do local r=R.Rarity(C.AccessoryWeights,i/100) counts[r]+=1 end
  assert(counts[4]==8500 and counts[5]==1400 and counts[6]==100)
 end)
 t.test("all twelve kinds and each eligible winner reachable through uniform index",function()
  local e=won("Toxic",4)
  for i=1,12 do assert(R.Build(e,C,A.Items,2000,rng(1,0,i)).kind==A.Items[i].id) end
  for i=1,4 do assert(R.Build(e,C,A.Items,2000,rng(i)).winner==i) end
 end)
 t.test("regional cooldown exact expiration and independent region",function()
  local d={Grassland=500}
  assert(not E.CanEnter(d,"Grassland",499.999) and E.CanEnter(d,"Grassland",500) and E.CanEnter(d,"Grassland",501) and E.CanEnter(d,"Volcano",1))
 end)
 t.test("additive profile migration preserves old inventory and exactly once rewards",function()
  local data={version=3,coins=100,tanks={marker="keep"},robots={marker="keep"},extras={accessories={{id="old",locked=true}},equipped={Head="old"},fragments={Desert={["4"]=9}}}}
  local p=R.Build(won("Desert",2),C,A.Items,2000,rng(2))
  assert(R.Apply(data,p,1,1e12) and not R.Apply(data,p,1,1e12))
  assert(data.coins==1350 and data.extras.fragments.Desert["4"]==10 and data.extras.accessories[1].locked and data.extras.equipped.Head=="old")
  assert(data.tanks.marker=="keep" and data.robots.marker=="keep" and data.extras.bossReceipts[p.id])
 end)
 local function backend()
  local b={records={},failBefore=false,failAfter=false}
  function b:UpdateAsync(key,fn)
   if self.failBefore then self.failBefore=false error("injected write unavailable") end
   local result=fn(clone(self.records[key])) if result then self.records[key]=clone(result) end
   if self.failAfter then self.failAfter=false error("injected ack lost after commit") end
   return clone(result)
  end
  function b:GetAsync(key) return clone(self.records[key]) end
  return b
 end
 t.test("durable result retries keep original winner rarity and item",function()
  local b=backend() local j=Journal.new(b) local e=won("Snowfield",2)
  j.Prepare(e.id,e.roster,3000)
  local first=R.Build(e,C,A.Items,2000,rng(1,99,12))
  b.failAfter=true assert(not pcall(j.Complete,e.id,first))
  local later=R.Build(e,C,A.Items,2001,rng(2,0,1)) local saved=j.Complete(e.id,later)
  assert(saved.winner==1 and saved.rarity==6 and saved.kind==A.Items[12].id and saved.completedAt==2000)
 end)
 t.test("profile failure before write recovers once from durable pending reference",function()
  local b=backend() local now=0 local store=Profiles.new(b,function() return now end) local j=Journal.new(backend())
  local e=won("Grassland",2) local plan=R.Build(e,C,A.Items,1000,rng(2,85,1))
  local old=store.Acquire(1,"session-a") old.version=3 old.coins=100 old.extras={pendingBoss={[e.id]=2000}}
  assert(store.Write(1,"session-a",old,false)) j.Prepare(e.id,e.roster,2000) j.Complete(e.id,plan)
  local changed=clone(old) R.Apply(changed,plan,1,1e12)
  b.failBefore=true assert(not pcall(store.Write,1,"session-a",changed,false))
  now=181 local recovered=store.Acquire(1,"session-b")
  assert(recovered.extras.pendingBoss[e.id] and recovered.coins==100)
  R.Apply(recovered,j.Read(e.id).plan,1,1e12) assert(store.Write(1,"session-b",recovered,true))
  local again=store.Acquire(1,"session-c") assert(again.coins==500 and again.extras.fragments.Grassland["5"]==1)
  assert(not R.Apply(again,plan,1,1e12) and again.coins==500 and not again.extras.pendingBoss[e.id])
 end)
 t.test("lost profile save acknowledgement does not duplicate item on reconnect",function()
  local b=backend() local now=0 local store=Profiles.new(b,function() return now end)
  local e=won("Volcano",1) local plan=R.Build(e,C,A.Items,1000,rng())
  local d=store.Acquire(1,"a") d.version=3 d.coins=50 d.extras={pendingBoss={[e.id]=3000}}
  store.Write(1,"a",d,false) R.Apply(d,plan,1,1e12)
  b.failAfter=true assert(not pcall(store.Write,1,"a",d,false))
  now=181 local loaded=store.Acquire(1,"b")
  assert(not R.Apply(loaded,plan,1,1e12) and loaded.coins==30050 and #loaded.extras.accessories==1 and loaded.extras.cooldowns.Volcano==1360)
 end)
 t.test("development override uses real encounter HP but grants no rewards",function()
  local e=E.New("development","Grassland",C,D.FinalHit) e:Join(1) e:Start(0,0,1000) e.development=true
  e:Hit(1,e.id,1000,1) assert(e.maxHP==1000 and next(R.Build(e,C,A.Items,2000,rng()).rewards)==nil)
 end)
end
