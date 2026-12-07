-- Isolated Studio command-bar QA. Source and ModuleScripts are read from the verified place.
-- Run in Edit with no players. Only synthetic players and cloned table records are used.
return function()
local S=game:GetService("ServerScriptService")
local RS=game:GetService("ReplicatedStorage")
local Http=game:GetService("HttpService")
assert(game:GetService("RunService"):IsStudio() and #game.Players:GetPlayers()==0,"Edit scratch required")
local Profile=require(S.PlayerProfile)
local Store=require(S.PlayerProfileStore)
local Outcomes=require(S.BossOutcomeStore)
local Rewards=require(S.BossRewards)
local Robots=require(S.RobotInventory)
local Tanks=require(S.TankInventory)
local Accessories=require(S.AccessoryInventory)
local Extras=require(S.AccountExtras)
local Money=require(S.TankEconomy)
local Dispatch=require(RS.Shared.Utilities.DispatchCalculator)
local Config=require(RS.Shared.Config.DispatchConfig)
local kind=require(RS.AccessoryConfig).Items[1].id
local results,actors={},{}
local function clone(v)
 if type(v)~="table" then return v end
 local copy={}
 for k,x in pairs(v) do copy[k]=clone(x) end
 return copy
end
local function backend()
 local b={data={},mode={},calls=0,commits=0}
 function b:UpdateAsync(k,callback)
  self.calls+=1
  local fault=table.remove(self.mode,1)
  if fault=="before" then error("injected_unavailable") end
  local result=callback(clone(self.data[k]))
  if result~=nil then self.data[k]=clone(result); self.commits+=1 end
  if fault=="after" then error("injected_ack_lost") end
  return clone(result)
 end
 function b:GetAsync(k) return clone(self.data[k]) end
 return b
end
local function actor(parent)
 local p={Parent=parent,UserId=213,attrs={}}
 function p:GetAttribute(k) return self.attrs[k] end
 function p:SetAttribute(k,v) self.attrs[k]=v end
 function p:Kick(msg) self.kicked=msg end
 table.insert(actors,p)
 return p
end
local function robot(id,no,kindName)
 return {id=id,number=no,kind=kindName or "Scout",level=1,stars=0,locked=false}
end
local function seed(v)
 return {version=v or 3,coins=1000,tanks={selected="Light",owned={Light={Damage=2}}},world={seen={Grassland=true}},
  robots={slots=3,robots={robot("r1",1),robot("r2",2),robot("r3",3)},stands={},following={},dispatches={}}}
end
local function test(id,fn)
 local ok,observed=pcall(fn)
 table.insert(results,{id=id,passed=ok,observed=tostring(observed)})
 for _,p in actors do Profile.Forget(p) end
 table.clear(actors)
end
local function event()
 local e={}
 function e:Connect(cb) self.cb=cb return {Disconnect=function()self.cb=nil end} end
 return e
end

-- Inject only environment adapters. The entire body of the live persistence Script is unchanged.
local main=Instance.new("ModuleScript")
main.Name="PlayerData_QA_detached"
main.Source="return function(env)\nlocal game,script,task,os,Instance,require,warn=env.game,env.script,env.task,env.os,env.Instance,env.require,env.warn\n"..S.PlayerData.Source.."\nend"
local run=require(main)
local function session(db,journal,clock)
 local players={PlayerAdded=event(),PlayerRemoving=event(),GetPlayers=function()return {}end}
 local log={}
 local mount={players=players,log=log}
 local g={GameId=731,ReplicatedStorage=RS}
 local gameServices={Players=players,RunService={IsStudio=function()return false end},HttpService=Http,
  DataStoreService={GetDataStore=function(_,name)
   assert(name=="PortfolioProfiles","unexpected fake store")
   return db
  end}}
 function g:GetService(k) assert(gameServices[k],k) return gameServices[k] end
 function g:BindToClose(cb) mount.onClose=cb end
 local fakeTask={}
 function fakeTask.spawn(cb,...)
  local co=coroutine.create(cb)
  local ok,err=coroutine.resume(co,...)
  assert(ok,err)
  if coroutine.status(co)=="suspended" then mount.autosave=co end
  return co
 end
 function fakeTask.wait(n)
  if mount.waitHook and mount.waitHook(n) then return coroutine.yield() end
  if n==10 then return coroutine.yield() end
  clock.value+=n or 0
  return n or 0
 end
 local inst={new=function(class) assert(class=="BindableFunction");mount.checkpoint={};return mount.checkpoint end}
 local time={time=function() return math.floor(clock.value) end,clock=function()return clock.value end}
 run({game=g,script={Parent=S},task=fakeTask,os=time,Instance=inst,
  require=function(m) if m==S.BossJournal then return journal end return require(m) end,
  warn=function(...) local arr={} for _,v in {...} do table.insert(arr,tostring(v)) end table.insert(log,table.concat(arr," ")) end})
 function mount:join(id) local p=actor(players) p.UserId=id or p.UserId; players.PlayerAdded.cb(p) return p end
 function mount:leave(p) players.PlayerRemoving.cb(p) end
 function mount:tick(seconds) clock.value+=seconds or 60 local ok,err=coroutine.resume(self.autosave,10) assert(ok,err) end
 return mount
end
local function scenario(snapshot)
 local db=backend() local key="player_213"
 db.data[key]={data=clone(snapshot or seed())}
 local journal=Outcomes.new(backend()) local clk={value=2000}
 return db,journal,clk,key
end
local function itemPlan()
 return {id="qa-room",zone="Grassland",success=true,roster={213},completedAt=1001,rewards={["213"]={coins=800,cooldownUntil=1121,
 item={id="boss:qa-room:213",kind=kind,zone="Grassland",rarity=4,locked=false,resultId="qa-room"}}}}
end
test("D01:all saved fields",function()
 local d=seed() d.tanks.selected="Medium" d.tanks.owned.Medium={Health=3} d.tanks.condition={Medium=219}
 d.robots.robots[1].level=4 d.robots.robots[1].stars=2 d.robots.robots[1].locked=true
 d.robots.robots[1].dispatchCarry=.375 d.robots.stands={["1"]="r1",["2"]="r2"} d.robots.following={"r2"}
 d.world={cleared={Desert=true}} d.tutorial={completed=true,flags={controls=true}}
 d.extras={cooldowns={Desert=12345},bossReceipts={win=100},pendingBoss={},accessoryReceipts={win="a"},fragmentReceipts={f=true},
  fragments={Desert={["4"]=3}},accessories={{id="a",kind=kind,rarity=4,zone="Desert",locked=true}},
  equipped={[require(RS.AccessoryConfig).ById[kind].slot]="a"}}
 local db,j,c,key=scenario(d) local s=session(db,j,c) local p=s:join() s:leave(p)
 local s2=session(db,j,c) local q=s2:join() local v=Profile.Capture(q)
 assert(v.version==3 and v.coins==1000 and v.tanks.selected=="Medium" and v.tanks.owned.Medium.Health==3 and v.tanks.condition.Medium==219)
 local r=v.robots.robots[1]
 assert(#v.robots.robots==3 and r.level==4 and r.stars==2 and r.locked and r.dispatchCarry==.375 and v.robots.stands["1"]=="r1" and v.robots.following[1]=="r2")
 assert(v.world.cleared.Desert and v.tutorial.completed and v.extras.accessories[1].locked and v.extras.equipped[require(RS.AccessoryConfig).ById[kind].slot]=="a")
 assert(v.extras.fragments.Desert["4"]==3 and v.extras.bossReceipts.win==100 and v.extras.cooldowns.Desert==12345 and v.extras.fragmentReceipts.f and v.extras.accessoryReceipts.win=="a")
 return "v3, coins=1000, Medium HP=219, stars=2, carry=0.375, dispatch tested separately"
end)
test("D02:hard stop before checkpoint",function()
 local db,j,c,key=scenario() local s=session(db,j,c) local p=s:join()
 Money.Credit(p,270)
 c.value+=181
 local nextS=session(db,j,c) local q=nextS:join()
 assert(Money.Get(p)==1270 and Money.Get(q)==1000)
 return "unsaved balance 1270, recovered 1000; crash lost 270"
end)
test("D02b:graceful shutdown",function()
 local db,j,c=scenario() local s=session(db,j,c) local p=s:join()
 Money.Credit(p,270) s.onClose()
 local q=session(db,j,c):join() assert(Money.Get(q)==1270)
 return "BindToClose callback saved 1270 and released lease"
end)
test("D03:autosave retry before commit",function()
 local db,j,c,key=scenario() local s=session(db,j,c) local p=s:join() Money.Credit(p,270)
 db.mode={"before","before"} local start=db.calls s:tick()
 assert(db.calls-start==3 and db.data[key].data.coins==1270 and not p.kicked)
 return "2 unavailable, third committed; balance 1270"
end)
test("D03b:transient final failures recover",function()
 local db,j,c,key=scenario() local s=session(db,j,c) local p=s:join() Money.Credit(p,270)
 db.mode={"before","before","before"} s:leave(p)
 assert(db.data[key].data.coins==1270 and not db.data[key].lease)
 local q=session(db,j,c):join() assert(Money.Get(q)==1270)
 return "first 3 final writes unavailable; recovered 1270 and released lease"
end)
test("D04:ack lost on save",function()
 local db,j,c,key=scenario() local s=session(db,j,c) local p=s:join() Money.Credit(p,270)
 db.mode={"after"} local start,count=db.calls,db.commits s:tick()
 assert(db.calls-start==2 and db.commits-count==1 and db.data[key].data.coins==1270 and not p.kicked)
 return "two UpdateAsync calls, one committed version; retry recognized durable checkpoint"
end)
test("D04b:lost final acknowledgment",function()
 local db,j,c=scenario() local s=session(db,j,c) local p=s:join() Money.Credit(p,270)
 db.mode={"after"} s:leave(p) local q=session(db,j,c):join()
 assert(Money.Get(q)==1270 and #s.log==0,table.concat(s.log,"|"))
 return "1270 reacquired immediately, no false final-save warning"
end)
test("D05:two sessions and stale token",function()
 local db,j,c,key=scenario() local a=session(db,j,c) local p=a:join() local tokenA=db.data[key].lease.token
 local b=session(db,j,c) local q=b:join() assert(q.kicked and db.data[key].lease.token==tokenA)
 c.value+=181 local t=session(db,j,c):join() assert(not t.kicked and db.data[key].lease.token~=tokenA)
 Money.Credit(p,80) a:tick() assert(p.kicked and db.data[key].data.coins==1000)
 return "contender kicked, expired lease reacquired, stale writer kicked; persisted 1000"
end)
test("D06:version 1 2 3 synthetic legacy",function()
 for v=1,3 do
  local d=seed(v)
  if v==1 then d.robots=nil d.tutorial=nil d.extras=nil end
  if v<=2 then d.tanks.condition=nil end
  local db,j,c,key=scenario(d) local s=session(db,j,c) local p=s:join()
  assert(not p.kicked and db.data[key].data.version==3 and db.data[key].data.tanks.owned.Light.Damage==2 and db.data[key].data.coins==1000)
  s:leave(p)
 end
 return "three synthetic schemas migrated to v3, retained coins & upgrades"
end)
test("D07:reward error after journal commit before profile save",function()
 local db,j,c,key=scenario() local s=session(db,j,c) local p=s:join() local plan=itemPlan()
 assert(j.Prepare(plan.id,{213},3000))
 assert(s.checkpoint.OnInvoke(p,"Prepare",plan.id,3000))
 j.Complete(plan.id,plan) db.mode={"before","before","before"}
 assert(not s.checkpoint.OnInvoke(p,"Apply",plan))
 assert(db.data[key].data.coins==1000 and db.data[key].data.extras.pendingBoss[plan.id])
 c.value+=181
 local q=session(db,j,c):join() local d=Profile.Capture(q)
 assert(d.coins==1800 and #d.extras.accessories==1 and d.extras.bossReceipts[plan.id] and not d.extras.pendingBoss[plan.id])
 return "restart recovery: 1000->1800, exactly 1 item, pending cleared"
end)
test("D08:duplicate reward and lost journal ack",function()
 local db,j,c,key=scenario() local s=session(db,j,c) local p=s:join() local plan=itemPlan()
 local jb=backend() local jo=Outcomes.new(jb);jo.Prepare(plan.id,{213},3000)
 jb.mode={"after"} assert(not pcall(jo.Complete,plan.id,plan))
 local alt=clone(plan) alt.rewards["213"].coins=9000
 local original=jo.Complete(plan.id,alt) assert(original.rewards["213"].coins==800)
 db.mode={"after"}
 assert(s.checkpoint.OnInvoke(p,"Apply",original) and s.checkpoint.OnInvoke(p,"Apply",original))
 s:leave(p) local q=session(db,j,c):join() local d=Profile.Capture(q)
 assert(d.coins==1800 and #d.extras.accessories==1 and d.extras.bossReceipts[plan.id])
 return "changed retry plan ignored; repeated apply + reconnect: 1800 coins, 1 item"
end)
test("D09:fusion delete and restore",function()
 local db,j,c=scenario() local s=session(db,j,c) local p=s:join()
 assert(Robots.Fuse(p,"r1",{"r2"})); assert(not Robots.Fuse(p,"r1",{"r2"}))
 assert(Robots.Delete(p,{"r3"})); s:leave(p)
 local q=session(db,j,c):join() local d=Profile.Capture(q)
 assert(#d.robots.robots==1 and d.robots.robots[1].id=="r1" and d.robots.robots[1].stars==1)
 return "r1 survived with one star, r2 fusion and r3 deletion persisted"
end)
test("D10:dispatch while disconnected and forced settlement",function()
 local d=seed() d.world.cleared={Grassland=true}
 local db,j,c,key=scenario(d) local s=session(db,j,c) local p=s:join()
 assert(Robots.Dispatch(p,"r1","Grassland")); s:leave(p)
 local saved=db.data[key].data.robots.dispatches[1] assert(saved.id=="r1" and saved.zone=="Grassland")
 -- Offline interval and fractional remainder injected into the saved test snapshot only.
 saved.account.cursor=workspace:GetServerTimeNow()-120
 saved.account.accrued=.3
 local q=session(db,j,c):join() local val=Profile.Capture(q) local a=val.robots.dispatches[1]
 local rate=Dispatch.Rate({tier=1,level=1,stars=0},"Grassland") local whole=math.floor(2*rate+.3)
 assert(val.coins==1000+whole and a.id=="r1" and val.robots.stands["1"]=="r1" and math.abs(a.account.accrued-(2*rate+.3-whole))<.05)
 assert(Robots.Resume(q)==0)
 return string.format("120s offline, %.4f/min, +%d coins, remainder %.4f",rate,whole,a.account.accrued)
end)
test("D11:offline 4h cap and no repeated credit",function()
 for _,hours in {4,12} do
  local d=seed() local base=workspace:GetServerTimeNow()
  d.robots.stands={["1"]="r1"} d.robots.dispatches={{id="r1",zone="Grassland",account={cursor=base-hours*3600,accrued=.375}}}
  local db,j,c=scenario(d) local s=session(db,j,c) local p=s:join()
  local rate=Dispatch.Rate({tier=1,level=1,stars=0},"Grassland")
  local expect=math.floor(rate*240+.375)
  assert(Money.Get(p)==1000+expect and Robots.Resume(p)==0)
  s:leave(p)
  local q=session(db,j,c):join() assert(Money.Get(q)==1000+expect)
 end
 return "4h and 12h both +588 for Scout, no second settlement"
end)
test("D12:accessory equip unequip restore",function()
 local d=seed() d.extras={accessories={{id="acc",kind=kind,zone="Desert",rarity=4,locked=true}}}
 local db,j,c=scenario(d) local s=session(db,j,c) local p=s:join() local slot=require(RS.AccessoryConfig).ById[kind].slot
 assert(Accessories.Change(p,"Equip","acc"));s:leave(p)
 local s2=session(db,j,c) local q=s2:join()
 assert(Extras.Get(q).equipped[slot]=="acc" and not Accessories.Change(q,"Delete",{"acc"}))
 assert(Accessories.Change(q,"Unequip","acc"));s2:leave(q)
 local n=session(db,j,c):join() assert(Extras.Get(n).equipped[slot]==nil and Extras.Get(n).accessories[1].locked)
 return "equipped and locked survived, delete rejected; unequipped state restored"
end)
test("D13:repeat unique tank purchase and reward",function()
 local db,j,c=scenario() local s=session(db,j,c) local p=s:join()
 assert(Tanks.Change(p,"Buy","Medium"));assert(not Tanks.Change(p,"Buy","Medium"))
 assert(Money.Get(p)==400)
 local plan=itemPlan();assert(s.checkpoint.OnInvoke(p,"Apply",plan));assert(s.checkpoint.OnInvoke(p,"Apply",plan))
 assert(Money.Get(p)==1200);s:leave(p)
 local q=session(db,j,c):join()
 assert(Money.Get(q)==1200 and not Tanks.Change(q,"Buy","Medium"))
 return "1000 - 600 once + 800 once = 1200"
end)
test("D14:invalid envelope and unsupported version",function()
 for _,bad in {"broken",{data="bad"},{data={version=9,coins=123}},{data={version=3,coins=123},lease={token="other"}}} do
  local db,j,c,key=scenario() db.data[key]=clone(bad)
  local q=session(db,j,c):join()
  assert(q.kicked and not Money.Get(q) and db.calls<=5)
  assert(type(db.data[key])==type(bad))
  if type(bad)=="table" and type(bad.data)=="table" then assert(db.data[key].data.coins==123) end
 end
 return "invalid top-level/unsupported v9/malformed foreign lease denied without granting data"
end)
test("D14b:damaged v3 blocked on both joins",function()
 local d=seed() d.robots="damaged_instead_of_table"
 local db,j,c,key=scenario(d) for i=1,2 do
  local s=session(db,j,c) local p=s:join() assert(p.kicked and Money.Get(p)==nil)
  s:tick() s:leave(p) s.onClose()
  assert(db.data[key].data.robots==d.robots and db.data[key].data.coins==1000 and db.data[key].lease==nil)
 end
 return "2 attempts including autosave/leave/shutdown: damaged payload and balance retained; no lease"
end)
test("D07b:no terminal evidence after hard stop",function()
 local db,j,c,key=scenario() local s=session(db,j,c) local p=s:join() local plan=itemPlan()
 j.Prepare(plan.id,{213},2300);assert(s.checkpoint.OnInvoke(p,"Prepare",plan.id,2300))
 c.value+=301 local q=session(db,j,c):join() local d=Profile.Capture(q)
 assert(d.coins==1000 and d.extras.pendingBoss[plan.id] and not d.extras.bossReceipts[plan.id])
 assert(db.data[key].data.extras.pendingBoss[plan.id] and j.Read(plan.id).status=="ACTIVE")
 return "ACTIVE-only: 0 speculative reward; expired pending and evidence retained"
end)

test("R01:real inventory and progression APIs through reconnect",function()
 local seedData=seed() seedData.coins=100000
 local db,j,c=scenario(seedData) local s=session(db,j,c) local p=s:join()
 local Progress=require(S.WorldProgress)
 assert(Tanks.Change(p,"Buy","Medium")); assert(Tanks.Change(p,"Upgrade","Medium","Damage"))
 assert(Robots.Craft(p,"Scout")); assert(Robots.Display(p,"r1",1)); assert(Robots.SetFollowing(p,"r1"))
 assert(not Robots.Delete(p,{"r1"})); assert(Robots.Fuse(p,"r2",{"r3"}))
 assert(not Progress.RecordKill(p,"Desert","Normal",1000,99)); assert(Progress.RecordKill(p,"Desert","Normal",1000,100))
 assert(Robots.Dispatch(p,"r2","Desert"))
 local slot=require(RS.AccessoryConfig).ById[kind].slot
 local needed=require(RS.AccessoryConfig).FragmentCost
 assert(Accessories.AddFragments(p,"Grassland",4,needed,"earned"))
 assert(Accessories.Exchange(p,{sequence=1,kind=kind,zone="Grassland",rarity=4}))
 local item=Extras.Get(p).accessories[1].id
 assert(Accessories.Change(p,"Equip",item))
 local before=Profile.Capture(p)
 s:leave(p) local nextS=session(db,j,c) local q=nextS:join()
 local restored=Profile.Capture(q) assert(restored.coins==before.coins and restored.tanks.owned.Medium.Damage==1)
 assert(#restored.robots.robots==3 and restored.robots.robots[2].stars==1)
 assert(restored.robots.following[1]=="r1" and restored.robots.dispatches[1].id=="r2")
 assert(restored.world.cleared.Desert and restored.tutorial.flags.upgrade and restored.tutorial.flags.following)
 assert(restored.extras.equipped[slot]==item and restored.extras.exchangeSequence==1)
 assert(Accessories.Exchange(q,{sequence=1,kind=kind,zone="Grassland",rarity=4}))
 assert(#Extras.Get(q).accessories==1)
 return "purchase/upgrade, craft/fuse/protect, display/follow/dispatch, 10% unlock, exchange/equip and tutorial restored"
end)
test("R02:ten-second dispatch carry",function()
 local d=seed() d.world.cleared={Grassland=true}
 local db,j,c=scenario(d) local s=session(db,j,c) local p=s:join()
 assert(Robots.Dispatch(p,"r1","Grassland"))
 local a=Robots.Assignments(p)[1].account local base=a.cursor local due=a.due
 a.accrued=.95 -- synthetic starting fraction; actual settlement path below
 assert(Robots.Settle(p,due-.01,false)==0)
 local rate=Dispatch.Rate({tier=1,level=1,stars=0},"Grassland")
 local paid=Robots.Settle(p,due,false)
 assert(math.abs(due-base-10)<.01 and paid==math.floor(.95+(due-base)*rate/60))
 assert(Money.Get(p)==1000+paid and Robots.Settle(p,due,false)==0)
 s:leave(p) local q=session(db,j,c):join()
 assert(Money.Get(q)==1000+paid)
 return ("first due %.2fs; %d coin(s), no repeat, remainder preserved"):format(due-base,paid)
end)


test("R03:shutdown between two participant grants",function()
 local db,j,c,key=scenario()
 db.data.player_214={data=clone(seed())}
 local first=session(db,j,c)
 local a,b=first:join(),first:join(214)
 local plan=itemPlan() plan.roster={213,214} plan.rewards["213"].coins=400
 plan.rewards["214"]={coins=400,cooldownUntil=1121,fragment={zone="Grassland",rarity=4,count=1}}
 assert(j.Prepare(plan.id,plan.roster,3200));for _,p in {a,b} do assert(first.checkpoint.OnInvoke(p,"Prepare",plan.id,3200)) end
 local fixed=assert(j.Commit(plan.id,plan))
 assert(first.checkpoint.OnInvoke(a,"Apply",fixed))
 assert(db.data[key].data.coins==1400 and db.data.player_214.data.coins==1000)
 c.value+=181 -- process gone before second grant or final saves
 local second=session(db,j,c) local x,y=second:join(),second:join(214)
 for i,p in {x,y} do
  assert(second.checkpoint.OnInvoke(p,"Apply",fixed))
  assert(Money.Get(p)==1400 and Extras.Get(p).cooldowns.Grassland==1121)
  if i==1 then assert(#Extras.Get(p).accessories==1) else assert(Extras.Get(p).fragments.Grassland["4"]==1) end
  second:leave(p)
 end
 return "first profile committed; second recovered from pending; both received coin and cooldown once, one item and one fragment"
end)
test("R04:late terminal recovered after pending expired",function()
 local db,j,c,key=scenario() local first=session(db,j,c) local p=first:join()
 local plan=itemPlan() assert(j.Prepare(plan.id,{213},2010))
 assert(first.checkpoint.OnInvoke(p,"Prepare",plan.id,2010)); c.value+=200
 local second=session(db,j,c); local q=second:join(); assert(Money.Get(q)==1000 and Extras.Get(q).pendingBoss[plan.id])
 assert(j.Commit(plan.id,plan))
 second:tick(605)
 assert(Money.Get(q)==1800 and not Extras.Get(q).pendingBoss[plan.id] and #Extras.Get(q).accessories==1)
 second:leave(q) local again=session(db,j,c):join() assert(Money.Get(again)==1800)
 return "expired ACTIVE retained on reconnect; delayed terminal then recovered once on retry"
end)

-- Included in the detached Studio integration harness, sharing its cloned backend and actors.
test("B01:changed-balance checkpoint survives hard stop",function()
    local db,j,c,key=scenario()
    local mount=session(db,j,c)
    local player=mount:join()
    local initial=db.calls
    Money.Credit(player,270)
    for _=1,3 do
        c.value+=10
        local ok,err=coroutine.resume(mount.autosave,10)
        assert(ok,err)
    end
    assert(db.calls==initial+1 and db.data[key].data.coins==1270)
    c.value+=181
    assert(Money.Get(session(db,j,c):join())==1270)
    return "30s checkpoint, one write for balance change, crash after commit restored 1270"
end)

test("B02:all final writes fail, uncached read verifies old checkpoint",function()
    local db,j,c,key=scenario()
    local mount=session(db,j,c)
    local p=mount:join()
    Money.Credit(p,270)
    db.mode=table.create(6,"before")
    local before=db.calls
    mount:leave(p)
    assert(db.calls-before==6 and db.data[key].lease and db.data[key].data.coins==1000)
    assert(table.concat(mount.log," "):find("not_committed",1,true))
    c.value+=181
    assert(Money.Get(session(db,j,c):join())==1000)
    return "all six writes unavailable, held lease, 270 not durable, log classified not_committed"
end)

test("B03:last write commits but ack lost, fresh read confirms release",function()
    local db,j,c,key=scenario()
    local mount=session(db,j,c)
    local p=mount:join()
    Money.Credit(p,270)
    db.mode={"before","before","before","before","before","after"}
    local reads=0
    local original=db.GetAsync
    function db:GetAsync(k,options)
        assert(options and options.UseCache==false)
        reads+=1
        return original(self,k)
    end
    mount:leave(p)
    assert(reads==1 and not db.data[key].lease and #mount.log==0)
    assert(Money.Get(session(db,j,c):join())==1270)
    return "last request committed, one uncached read matched token+sequence, no false final-save warning"
end)

test("B04:writes and verification read unavailable",function()
    local db,j,c,key=scenario()
    local mount=session(db,j,c)
    local p=mount:join()
    Money.Credit(p,270)
    db.mode=table.create(6,"before")
    function db:GetAsync() error("read unavailable") end
    mount:leave(p)
    assert(table.concat(mount.log," "):find("unknown",1,true) and db.data[key].lease)
    return "final result unknown; lease and last durable checkpoint retained"
end)

test("B05:capture throws, lock clears and newer checkpoint persists",function()
    local db,j,c,key=scenario()
    local mount=session(db,j,c)
    local p=mount:join()
    Money.Credit(p,270)
    local original=Profile.Capture
    Profile.Capture=function() error("injected capture failure") end
    local before=db.calls
    local ok,err=pcall(mount.tick,mount)
    Profile.Capture=original
    assert(ok,err)
    assert(db.calls==before and db.data[key].data.coins==1000)
    assert(table.concat(mount.log," "):find("capture_failed",1,true))
    mount:tick()
    assert(db.data[key].data.coins==1270)
    return "no write on failed capture, no stuck lock; next checkpoint saved 1270"
end)

test("B06:overlapping saves capture in actual lock order",function()
    local db,j,c,key=scenario()
    local mount=session(db,j,c)
    local p=mount:join()
    local original=db.UpdateAsync
    local suspend=true
    function db:UpdateAsync(k,fn)
        if suspend then suspend=false coroutine.yield() end
        return original(self,k,fn)
    end
    mount.waitHook=function(n) return n==.05 end
    local function prepare(id)
        return coroutine.create(function() assert(mount.checkpoint.OnInvoke(p,"Prepare",id,4000)) end)
    end
    local a,b=prepare("qa-overlap-a"),prepare("qa-overlap-b")
    local function resume(co)
        local ok,err=coroutine.resume(co)
        assert(ok,err)
    end
    resume(a)
    Money.Credit(p,100)
    resume(b)
    assert(coroutine.status(a)=="suspended" and coroutine.status(b)=="suspended")
    Money.Credit(p,170)
    resume(a)
    assert(db.data[key].data.coins==1000)
    resume(b)
    assert(coroutine.status(a)=="dead" and coroutine.status(b)=="dead")
    local saved=db.data[key].data
    assert(saved.coins==1270 and saved.extras.pendingBoss["qa-overlap-a"] and saved.extras.pendingBoss["qa-overlap-b"])
    return "first frozen snapshot saved 1000; queued request captured 1270 and both room references"
end)

test("B07:same-session delayed sequence and dropped inventory rejected",function()
    local db,_,c,key=scenario()
    local s=Store.new(db,function() return c.value end)
    local before=s.Acquire(213,"qa-token")
    local latest=clone(before)
    latest.coins=1270
    assert(s.Write(213,"qa-token",latest,false,2))
    local success,status=s.Write(213,"qa-token",before,false,1)
    assert(not success and status=="stale_snapshot")
    latest.robots=nil
    success,status=s.Write(213,"qa-token",latest,false,3)
    assert(not success and status=="invalid_capture")
    assert(db.data[key].data.coins==1270 and db.data[key].data.robots)
    return "older sequence and whole missing inventory fenced; 1270 and original robots retained"
end)


test("R05:removal signal while acquire is in flight",function()
 local db,j,c,key=scenario() local s=session(db,j,c)
 local original=db.UpdateAsync local first=true
 function db:UpdateAsync(k,fn)
  if first then first=false s.pendingJoin=coroutine.running() coroutine.yield() end
  return original(self,k,fn)
 end
 local p=s:join();assert(p.Parent==s.players and s.pendingJoin)
 -- PlayerRemoving may run before the engine unparents the Player.
 s:leave(p);local ok,err=coroutine.resume(s.pendingJoin);assert(ok,err)
 assert(coroutine.status(s.pendingJoin)=="dead" and Money.Get(p)==nil and not db.data[key].lease)
 assert(db.data[key].data.robots.robots[1].id=="r1" and db.data[key].data.coins==1000 and not p.kicked)
 return "departure signalled while lease request outstanding; original body released, gameplay never initialized"
end)

test("B08:metadata and session reacquire during lost final response",function()
 local db,_,c,key=scenario() local s=Store.new(db,function() return c.value end)
 local preserved=0
 function db:UpdateAsync(k,fn)
  local who={213};local meta={region="synthetic-fixture"}
  local info={GetUserIds=function() return who end,GetMetadata=function() return meta end}
  self.calls+=1
  local value,userIds,metadata=fn(clone(self.data[k]),info)
  if value then assert(userIds==who and metadata==meta) self.data[k]=clone(value);preserved+=1 end
  local fault=table.remove(self.mode,1);if fault=="after" then error("injected lost acknowledgment") end
  return clone(value)
 end
 local player=s.Acquire(213,"ownerA") player.coins=1270
 db.mode={"after"}; assert(not pcall(s.Write,213,"ownerA",player,true,1))
 local b=s.Acquire(213,"ownerB")
 assert(b.coins==1270 and s.Write(213,"ownerA",player,true,1) and db.data[key].lease.token=="ownerB" and preserved==3)
 b.coins=1400 assert(s.Write(213,"ownerB",b,false,1));assert(s.Verify(213,"ownerA",1)=="unknown")
 assert(preserved==4 and db.data[key].data.coins==1400)
 return "mock user IDs and metadata forwarded; final replay left successor lease intact; overwritten marker reported unknown"
end)
main:Destroy()
return results
end
