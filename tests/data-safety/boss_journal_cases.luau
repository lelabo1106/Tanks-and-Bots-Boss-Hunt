-- Run only in Studio Edit. Real store, rewards, encounter, and settlement/shutdown
-- bodies with a deterministic scheduler and a table-backed fault-injection store.
return function()
	local Run=game:GetService("RunService")
	assert(Run:IsStudio() and not Run:IsRunning(),"Studio Edit required")
	local S=game:GetService("ServerScriptService")
	local C=require(game.ReplicatedStorage.Shared.Config.BossConfig)
	local A=require(game.ReplicatedStorage.AccessoryConfig)
	local Rewards=require(S.BossRewards)
	local Encounter=require(S.BossEncounter)
	local Store=require(S.BossOutcomeStore)
	local source=S.BossRooms.Source:gsub("\r\n","\n")
	local settle=assert(source:match("(local function settle%(r,success%).-\nend)\nlocal function leave"))
	local close=assert(source:match("(game:BindToClose%(function%(%)\n.-\nend%))\nlocal elapsed"))
	local module=Instance.new("ModuleScript")
	module.Source=[=[return function(env)
local workspace, game, os, task, warn = env.workspace, env.game, env.os, env.task, env.warn
local Rewards, Settings, Accessories, Journal = env.Rewards, env.Settings, env.Accessories, env.Journal
local Players, Economy, checkpoint = env.Players, env.Economy, env.checkpoint
local resultNotice, cleanup, reset, close, rooms = env.notice, env.cleanup, env.reset, env.close, env.rooms
local pendingOutcomes, shutdownDeadline = {}, nil
]=]..settle.."\n"..close.."\nreturn settle, pendingOutcomes\nend"
	local mount=require(module)
	module:Destroy()
	local results={}
	local function test(name,fn)
		local ok,detail=pcall(fn)
		table.insert(results,{id=name,passed=ok,observed=tostring(detail)})
	end
	local function clone(t)
		if type(t)~="table" then return t end
		local out={} for key,value in t do out[key]=clone(value) end
		return out
	end
	local function scenario()
		local state={time=0,jobs={},warnings={},messages={},applies=0,attempts=0,commits=0}
		local db={data={},faults={}}
		function db:UpdateAsync(key,callback)
			local fault=table.remove(self.faults,1)
			state.attempts+=1
			if fault=="before" then error("injected unavailable") end
			local value=callback(clone(self.data[key]))
			if value then self.data[key]=clone(value) state.commits+=1 end
			if fault=="after" then error("injected lost acknowledgment") end
			return clone(value)
		end
		function db:GetAsync(key)
			if self.readFailure then error("injected read error") end
			return clone(self.data[key])
		end
		local journal=Store.new(db)
		local players={}
		local room={id="qa-outcome",zone="Grassland",players={},journalPrepared=true}
		local e=Encounter.New(room.id,room.zone,C,function(hp,damage) return math.min(hp,damage) end)
		for i=1,4 do
			e:Join(i)
			table.insert(room.players,{UserId=i,Parent=players,data={coins=1000},SetAttribute=function() end})
		end
		e:Start(0,1000)
		-- Two eligible; below-threshold player still receives base coins; leaver forfeits all.
		e:Hit(1,room.id,19000,2); e:Hit(2,room.id,10999,3); e:Leave(4); e:Hit(3,room.id,1,4)
		assert(e.state=="SUCCESS")
		room.encounter=e room.rosterPlayers=table.clone(room.players)
		assert(journal.Prepare(room.id,e.roster,2200))
		local rooms={[room.id]=room}
		local clock={clock=function() return state.time end,time=function() return 1000+math.floor(state.time) end}
		local taskMock={}
		local function resume(co,...)
			local ok,delay=coroutine.resume(co,...)
			assert(ok,tostring(delay))
			if coroutine.status(co)~="dead" then table.insert(state.jobs,{at=state.time+delay,co=co}) end
		end
		function taskMock.spawn(fn,...) resume(coroutine.create(fn),...) end
		function taskMock.wait(n) return coroutine.yield(math.max(n or 0,.001)) end
		function state.advance(amount)
			local untilTime=state.time+amount
			while #state.jobs>0 do
				table.sort(state.jobs,function(a,b) return a.at<b.at end)
				if state.jobs[1].at>untilTime then break end
				local job=table.remove(state.jobs,1); state.time=job.at; resume(job.co)
			end
			state.time=untilTime
		end
		local function invoke(_,player,action,plan)
			assert(action=="Apply" and journal.TerminalPlan(room.id,db.data["room_"..room.id]),"grant preceded commit")
			state.applies+=1
			Rewards.Apply(player.data,plan,player.UserId,1e12)
			return not state.failApply
		end
		local settleFn, pending=mount({
			workspace={GetServerTimeNow=function() return 5 end},game={BindToClose=function(_,fn) state.shutdown=fn end},
			warn=function(...) table.insert(state.warnings,table.concat({...}," ")) end,os=clock,task=taskMock,
			Journal=journal,Rewards=Rewards,Settings=C,Accessories=A,Players=players,Economy={Get=function(p) return p.data.coins end},
			checkpoint={Invoke=invoke},notice=function(p,id,message) table.insert(state.messages,{p=p.UserId,id=id,message=message}) end,
			cleanup=function() state.cleaned=true end,rooms=rooms,
			reset={Invoke=function() if state.onReset then state.onReset() end end},close={Invoke=function() end},
		})
		state.db,state.j,state.room,state.pending,state.settle,state.spawn=db,journal,room,pending,settleFn,taskMock.spawn
		return state
	end
	test("J01 preparation acknowledgement lost",function()
		local s=scenario(); s.db.faults={"after"}
		assert(s.j.Prepare("prepare-ack",{1,2},3000).status=="ACTIVE")
		local versions=s.commits
		assert(not s.j.Prepare("prepare-ack",{1,3},3000) and s.commits==versions)
		return "same roster confirmed, conflicting roster rejected"
	end)
	test("J02 first attempt before yielding teardown, one committed plan",function()
		local s=scenario()
		s.onReset=function() assert(s.attempts>=2,"reset before first write") end
		s.settle(s.room,true); s.settle(s.room,true); s.advance(9)
		local p=s.j.Read(s.room.id).plan
		assert(s.cleaned and s.applies==4 and not next(s.pending))
		assert(p.ledger["1"]==19000 and p.rewards["3"].coins==200 and not p.rewards["4"])
		local recipients={}
		for _,player in s.room.players do
			local data=player.data; local uid=player.UserId; local before=data.coins
			assert(before==(uid==4 and 1000 or 1200) and data.extras.bossReceipts[p.id]==p.completedAt)
			assert(not Rewards.Apply(data,p,uid,1e12) and before==data.coins)
			if uid~=4 then assert(data.extras.cooldowns.Grassland==1120) end
			if p.rewards[tostring(uid)] then table.insert(recipients,p.rewards[tostring(uid)]) end
		end
		local items,fragments=0,0
		for _,v in recipients do if v.item then items+=1 elseif v.fragment then fragments+=1 end end
		assert(items==1 and fragments==1 and not p.rewards["3"].item and not p.rewards["3"].fragment)
		return "4 replies, 3 coin+cooldown awards, 1 accessory, 1 fragment; no duplicate apply"
	end)
	test("J03 unavailable terminal, shutdown drain verifies commit",function()
		local s=scenario(); s.db.faults={"before","before"}
		s.settle(s.room,true)
		assert(s.j.Read(s.room.id).status=="ACTIVE" and s.pending[s.room.id] and s.applies==0)
		for _,message in s.messages do assert(message.id==s.room.id..":pending") end
		local winner=s.room.plan.winner
		s.spawn(s.shutdown); s.advance(26)
		assert(not next(s.pending) and s.j.Read(s.room.id).plan.winner==winner and s.applies==4)
		return "no payout on ACTIVE; single frozen draw committed during shutdown retry"
	end)
	test("J04 final outcome ACK lost, profile ACK unavailable",function()
		local s=scenario(); s.db.faults={"after"}; s.failApply=true
		s.settle(s.room,true)
		local p=s.j.Read(s.room.id).plan
		assert(s.attempts==2 and s.applies==4 and not next(s.pending))
		for _,message in s.messages do assert(message.message:find("저장 대기",1,true)) end
		local versions=s.commits
		local alternate=clone(p); alternate.rewards["1"].coins=999
		assert(s.j.Commit(p.id,alternate).rewards["1"].coins==200 and s.commits==versions)
		return "readback confirmed; all notices pending profile save; replay ignored altered plan"
	end)
	test("J05 graceful shutdown when terminal still unpersisted",function()
		local s=scenario(); s.db.faults=table.create(64,"before"); s.db.readFailure=true
		s.spawn(s.shutdown); s.advance(26)
		assert(s.applies==0 and s.pending[s.room.id] and s.db.data["room_"..s.room.id].status=="ACTIVE")
		assert(s.attempts>=2 and s.attempts<12 and #s.warnings==2)
		return "bounded attempts, retained ACTIVE and pending evidence, no invented victory"
	end)
	test("J06 invalid terminal identity/state cannot grant or be overwritten",function()
		local s=scenario()
		local key="room_"..s.room.id; local original=s.db.data[key]
		original.status="TERMINAL"; original.plan={id="wrong"}
		s.settle(s.room,true)
		assert(s.applies==0 and s.db.data[key].plan.id=="wrong" and s.pending[s.room.id])
		return "uncertain journal unchanged"
	end)

	test("J07 committed result readable despite a cached ACTIVE response",function()
		local s=scenario()
		local key="room_"..s.room.id
		local old=clone(s.db.data[key])
		local freshReads=0
		function s.db:GetAsync(k,options)
			if options and options.UseCache==false then
				freshReads+=1
				return clone(self.data[k])
			end
			return clone(old)
		end
		s.db.faults={"after"}
		s.settle(s.room,true)
		assert(s.applies==4 and freshReads==1 and s.db.data[key].status=="TERMINAL")
		return "lost commit response, stale ordinary read, one uncached read confirmed immutable outcome"
	end)
	return results
end
