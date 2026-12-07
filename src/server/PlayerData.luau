local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Http = game:GetService("HttpService")
local Profile = require(script.Parent.PlayerProfile)
local Validate = require(script.Parent.PlayerProfileValidation)
local Extras = require(script.Parent.AccountExtras)
local Economy = require(script.Parent.TankEconomy)
local Rewards = require(script.Parent.BossRewards)
local Journal = require(script.Parent.BossJournal)
local Robots = require(script.Parent.RobotInventory)
local Notice = require(game.ReplicatedStorage.Shared.Utilities.TimedNotice)
local BossConfig = require(game.ReplicatedStorage.Shared.Config.BossConfig)
local MaxCoins = require(game.ReplicatedStorage.Shared.Config.EconomyConfig).MaxCoins

local PERIODIC_SECONDS = 60
local CHANGED_BALANCE_SECONDS = 30
local POLL_SECONDS = 10
local CLOSE_SECONDS = 27
local FINAL_BACKOFF = {1,2,4,6,8}
local active, starting = {}, {}
local storage, closeDeadline
if not Run:IsStudio() and game.GameId ~= 0 then
    storage = require(script.Parent.PlayerProfileStore).new(game:GetService("DataStoreService"):GetDataStore("PortfolioProfiles"),os.time)
end

local function canWrite(session,release)
    return not session.blocked and (release or not session.ending)
        and os.clock() < math.min(session.deadline or math.huge, closeDeadline or math.huge)
end

local function writeLocked(player,session,release)
    local data, status, detail
    local uncertain = false
    session.seq += 1
    local seq = session.seq
    local limit = release and (#FINAL_BACKOFF + 1) or BossConfig.CheckpointRetries
    for attempt = 1,limit do
        if not canWrite(session,release) then break end
        if not data then
            local captured,snapshot = pcall(function()
                assert(Economy.Get(player) ~= nil, "balance unavailable")
                if release then Robots.Settle(player,nil,true) end
                return Profile.Capture(player)
            end)
            if captured and type(snapshot) == "table" then data = snapshot else status = "capture_failed" end
        end
        if data then
            local ok,committed,outcome,field = pcall(storage.Write,player.UserId,session.token,data,release,seq)
            if ok and committed then status = "confirmed" break end
            if ok then
                status,detail = outcome,field
                if status == "lease_lost" or status == "corrupt" or status == "stale_snapshot" then session.blocked = true end
                if status ~= "unknown" then break end
            end
            uncertain, status = true, "unknown"
        end
        local waitTime = release and FINAL_BACKOFF[attempt] or attempt
        if attempt < limit and canWrite(session,release) and
            os.clock()+waitTime < math.min(session.deadline or math.huge,closeDeadline or math.huge) then
            task.wait(waitTime)
        else
            break
        end
    end
    if uncertain and status ~= "confirmed" then
        status = "unknown"
        if (release or not session.ending) and
            os.clock() < math.min(session.deadline or math.huge,closeDeadline or math.huge) then
            local ok,observed = pcall(storage.Verify,player.UserId,session.token,seq)
            status = ok and observed or "unknown"
        end
    end
    if status == "confirmed" then
        session.lastSuccess = os.clock()
        session.savedCoins = data.coins
        session.retryPending = false
        return true
    end
    session.retryPending = true
    return false,status or "deadline",detail
end

local function saveCurrent(player,release)
    if not storage then return true end
    local session = active[player]
    if not session then return false,"inactive" end
    while session.busy and canWrite(session,release) do task.wait(.05) end
    if active[player] ~= session or not canWrite(session,release) then return false,"inactive_or_deadline" end
    session.busy = true
    -- Capture only after taking the lock. A queued request always sees the latest state.
    local ran,saved,status,detail = pcall(writeLocked,player,session,release)
    session.busy = false
    if not ran then saved,status,session.retryPending = false,"checkpoint_error",true end
    if not saved and (release or not session.ending) then
        warn("TankRobot profile",release and "final" or "checkpoint",status,detail or "",
            "user",player.UserId,"last_confirmed_age_s",session.lastSuccess and math.floor(os.clock()-session.lastSuccess) or -1)
    end
    if session.blocked and not release and player.Parent == Players then
        player:Kick("저장 상태를 확인할 수 없습니다. 잠시 후 다시 접속해 주세요.")
    end
    return saved,status
end

local function usable(player)
    local session = active[player]
    return Economy.Get(player) ~= nil and (not storage or (session and not session.ending and not session.blocked))
end

local function apply(player,plan)
    if not usable(player) then return false end
    if type(plan) ~= "table" or not Journal.TerminalPlan(plan.id,{id=plan.id,status="TERMINAL",plan=plan}) then return false end
    local data = Profile.Capture(player)
    Rewards.Apply(data,plan,player.UserId,MaxCoins)
    local valid,field = Validate.Check(data)
    if not valid then
        warn("TankRobot reward profile rejected",player.UserId,field)
        return false
    end
    Extras.Import(player,data.extras)
    Economy.Load(player,data.coins)
    if active[player] then active[player].nextRead[plan.id] = nil end
    return saveCurrent(player,false)
end

local checkpoint = Instance.new("BindableFunction")
checkpoint.Name = "BossCheckpoint"
checkpoint.OnInvoke = function(player,action,value,expires)
    if not usable(player) then return false end
    if action == "Prepare" then
        Extras.Get(player).pendingBoss[value] = expires
        return saveCurrent(player,false)
    elseif action == "Apply" then
        return apply(player,value)
    end
    return false
end
checkpoint.Parent = script

local function recover(player,session)
    if session.recovering or not usable(player) then return end
    session.recovering = true
    local ok = pcall(function()
        local current = os.time()
        local requests = {}
        for id,expiry in Extras.Get(player).pendingBoss do
            local nextRead = session.nextRead[id] or 0
            if nextRead <= current then table.insert(requests,{id=id,expiry=expiry,due=nextRead}) end
        end
        table.sort(requests,function(a,b) return a.due < b.due or (a.due == b.due and a.id < b.id) end)
        for index = 1,math.min(#requests,5) do
            if not usable(player) then break end
            local entry = requests[index]
            local id = entry.id
            session.nextRead[id] = current + (current > entry.expiry and 600 or PERIODIC_SECONDS)
            local read,record = pcall(Journal.Read,id)
            if not usable(player) then break end
            local plan = read and Journal.TerminalPlan(id,record)
            if plan then
                local granted = Extras.Get(player).bossReceipts[id] ~= nil
                local saved = apply(player,plan)
                session.nextRead[id] = nil
                if usable(player) and not granted and Extras.Get(player).bossReceipts[id] and plan.rewards[tostring(player.UserId)] then
                    local msg = saved and "이전 보스전 보상 복구 완료" or "이전 보스전 보상 기록 확인 · 프로필 저장 대기"
                    player:SetAttribute("BossResult",msg)
                    Notice.Publish(player,"BossResultNotice",id..":recovered",msg)
                end
            elseif current > entry.expiry and not session.warnedPending then
                warn("TankRobot pending boss result unresolved; reference retained",player.UserId)
                session.warnedPending = true
            end
        end
    end)
    session.recovering = false
    if not ok then warn("TankRobot boss recovery interrupted; pending references retained",player.UserId) end
end

local finish
local function start(player)
    if closeDeadline or starting[player] or active[player] then return end
    if not storage then Profile.Load(player) Robots.Resume(player) return end
    local loading = {departed=false}
    starting[player] = loading
    local token = Http:GenerateGUID(false)
    local data
    for attempt = 1,5 do
        if closeDeadline or loading.departed or player.Parent ~= Players then break end
        local ok,value,status,field = pcall(storage.Acquire,player.UserId,token)
        if ok and value then data = value break end
        if ok and status == "corrupt" then
            warn("TankRobot profile load blocked",player.UserId,field)
            break
        end
        if attempt < 5 then task.wait(1.5*attempt) end
    end
    if not data then
        starting[player] = nil
        Profile.Forget(player)
        if not loading.departed and player.Parent == Players then player:Kick("저장 데이터를 불러올 수 없습니다. 잠시 후 다시 접속해 주세요.") end
        return
    end
    if closeDeadline or loading.departed or player.Parent ~= Players then
        -- No import or gameplay occurred, so it is safe to release the acquired body unchanged.
        pcall(storage.Write,player.UserId,token,data,true,1)
        Profile.Forget(player)
        starting[player] = nil
        return
    end
    local ok,earned = pcall(function()
        assert(Profile.Load(player,data) ~= false)
        return Robots.Resume(player)
    end)
    if not ok then
        -- Never snapshot partly initialized runtime state. The original lease will expire.
        Profile.Forget(player)
        starting[player] = nil
        warn("TankRobot profile import blocked",player.UserId)
        player:Kick("저장 데이터를 복원할 수 없습니다. 잠시 후 다시 접속해 주세요.")
        return
    end
    local session = {token=token,seq=0,nextRead={},nextRecovery=os.clock()+PERIODIC_SECONDS}
    active[player] = session
    starting[player] = nil
    if closeDeadline or loading.departed or player.Parent ~= Players then finish(player) return end
    if earned > 0 then
        Notice.Publish(player,"DispatchNotice","offline:"..token,("오프라인 파견 수익 %d코인 · 파견 유지"):format(earned))
    end
    saveCurrent(player,false)
    recover(player,session)
end

finish = function(player)
    local session = active[player]
    -- The in-flight loader owns cleanup until it can release the untouched record or finish a complete import.
    if starting[player] then
        starting[player].departed = true
        return
    end
    if not session then Profile.Forget(player) return end
    if session.ending then return end
    session.ending = true
    session.deadline = math.min(os.clock()+CLOSE_SECONDS,closeDeadline or math.huge)
    local saved,status = saveCurrent(player,true)
    if not saved and status == "inactive_or_deadline" then
        warn("TankRobot profile final checkpoint unavailable",player.UserId)
    end
    Profile.Forget(player)
    active[player] = nil
end

Players.PlayerAdded:Connect(function(p) task.spawn(start,p) end)
Players.PlayerRemoving:Connect(finish)
for _,p in Players:GetPlayers() do task.spawn(start,p) end
if storage then
    task.spawn(function()
        while task.wait(POLL_SECONDS) do
            if closeDeadline then break end
            for player,session in active do
                if session.ending or session.busy or session.scheduled or session.blocked then continue end
                local time = os.clock()
                local age = time-(session.lastSuccess or 0)
                local due = session.retryPending or age >= PERIODIC_SECONDS
                    or (age >= CHANGED_BALANCE_SECONDS and Economy.Get(player) ~= session.savedCoins)
                local dueRecovery = time >= session.nextRecovery
                if not due and not dueRecovery then continue end
                session.scheduled = true
                task.spawn(function()
                    if due then saveCurrent(player,false) end
                    if dueRecovery and not session.ending then
                        session.nextRecovery = os.clock()+PERIODIC_SECONDS
                        recover(player,session)
                    end
                    session.scheduled = false
                end)
            end
        end
    end)
    game:BindToClose(function()
        closeDeadline = os.clock()+CLOSE_SECONDS
        for p in active do task.spawn(finish,p) end
        while (next(active) or next(starting)) and os.clock() < closeDeadline do task.wait(.1) end
    end)
end
