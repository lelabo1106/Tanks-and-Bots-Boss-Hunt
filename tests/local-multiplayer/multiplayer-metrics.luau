-- Only present in the disposable local QA place during the test.
local Run=game:GetService("RunService")
local Stats=game:GetService("Stats")
local function safe(f)
    local ok,r=pcall(f)
    if ok then return r end
end
local function mean(a)
    if #a==0 then return nil end
    local sum=0
    for _,v in a do sum+=v end
    return sum/#a
end
local function quantile(sorted,p)
    if #sorted==0 then return nil end
    return sorted[math.max(1,math.ceil(#sorted*p))]
end
return function()
    local worldRoots={RobotCombatVFX=true,TankCombatVFX=true,LocalBossAttackEffects=true,LocalEliteAttackEffects=true,LocalNormalAttackEffects=true}
    local names={RobotCombatSFX=true,MonsterCombatSFX=true,TankSkillSFX=true}
    local tracked={}
    local function watch(v)
        if names[v.Name] and v:IsA("Attachment") then tracked[v]=true end
    end
    for _,r in {workspace,game.SoundService} do
        r.DescendantAdded:Connect(watch)
        r.DescendantRemoving:Connect(function(v) if tracked[v] then tracked[v]=nil end end)
        for _,v in r:GetDescendants() do watch(v) end
    end
    local function snapshot()
        local anchors=0
        for _ in tracked do anchors+=1 end
        local vfx={}
        for _,r in workspace:GetChildren() do
            if worldRoots[r.Name] then vfx[r.Name]=(vfx[r.Name] or 0)+#r:GetDescendants() end
        end
        local followers=workspace:FindFirstChild("RobotFollowers")
        local arena=workspace:FindFirstChild("BossArenas")
        local enemies=workspace:FindFirstChild("TankRobotEnemies")
        return {memMB=safe(function()return Stats:GetTotalMemoryUsageMb()end),instances=safe(function()return Stats.InstanceCount end),
            totalWorkspaceChildren=#workspace:GetChildren(),followers=followers and #followers:GetChildren(),rooms=arena and #arena:GetChildren(),
            enemies=enemies and #enemies:GetChildren(),SFXAnchors=anchors,fx=vfx}
    end
    local dts,hb,engine,fxmax={}, {}, {}, {}
    local traffic={}
    local active=false
    local maxAnchors,beginAt,first,lastSweep
    Run.Heartbeat:Connect(function(dt)
        if not active then return end
        table.insert(hb,dt*1000)
        local value=safe(function()return Stats.HeartbeatTimeMs end)
        if value then table.insert(engine,value) end
        if os.clock()-lastSweep<.2 then return end
        lastSweep=os.clock()
        local s=snapshot()
        table.insert(traffic,{rx=Stats.DataReceiveKbps,tx=Stats.DataSendKbps})
        maxAnchors=math.max(maxAnchors,s.SFXAnchors)
        for k,v in s.fx do fxmax[k]=math.max(fxmax[k] or 0,v) end
    end)
    if Run:IsClient() then
        Run.RenderStepped:Connect(function(dt) if active then table.insert(dts,dt*1000) end end)
    end
    return {snapshot=snapshot,start=function()
        table.clear(dts);table.clear(hb);table.clear(engine);table.clear(fxmax);table.clear(traffic)
        first=snapshot();maxAnchors=first.SFXAnchors;beginAt=os.clock();lastSweep=0;active=true
    end,finish=function()
        active=false
        local function summarize(x)
            table.sort(x)
            if #x==0 then return {n=0} end
            local m=mean(x)
            return {n=#x,meanMs=m,p95Ms=quantile(x,.95),maxMs=x[#x],fps=1000/m,worstInstantFps=1000/x[#x]}
        end
        local rx,tx={},{}
        for _,sample in traffic do table.insert(rx,sample.rx);table.insert(tx,sample.tx) end
        return {seconds=os.clock()-beginAt,initial=first,final=snapshot(),frames=summarize(dts),heartbeat=summarize(hb),
            networkSamples=#traffic,receiveKBperSec=mean(rx),sendKBperSec=mean(tx),
            engineHeartbeatMeanMs=mean(engine),peakSFXAnchorsSampled=maxAnchors,peakVFXDescendantsSampled=table.clone(fxmax)}
    end}
end
