local Validate = require(script.Parent.PlayerProfileValidation)
local Store = {}
local LEASE_SECONDS = 180
local sections = {"coins", "robots", "tanks", "extras", "world", "tutorial"}

local function validRecord(old)
    if type(old) ~= "table" then return false, "envelope: expected table" end
    local lease = old.lease
    if lease ~= nil and (type(lease) ~= "table" or type(lease.token) ~= "string" or lease.token == ""
        or type(lease.expires) ~= "number" or lease.expires % 1 ~= 0) then
        return false, "lease: invalid token or expiry"
    end
    local mark = old.lastWrite
    if mark ~= nil and (type(mark) ~= "table" or type(mark.token) ~= "string" or
        type(mark.seq) ~= "number" or mark.seq < 1 or mark.seq % 1 ~= 0) then
        return false, "lastWrite: invalid checkpoint marker"
    end
    return Validate.Check(old.data)
end

local function marked(old,token,seq)
    return type(old) == "table" and type(old.lastWrite) == "table"
        and old.lastWrite.token == token and old.lastWrite.seq == seq
end

local function preserveMetadata(record,info)
    if info then return record,info:GetUserIds(),info:GetMetadata() end
    return record
end

function Store.new(backend,now)
    local storage = {}
    local function key(id) return "player_"..id end

    function storage.Acquire(id,token)
        local reason, detail
        local result = backend:UpdateAsync(key(id),function(old,info)
            reason, detail = nil, nil
            local time = now()
            if old ~= nil then
                local ok,why = validRecord(old)
                if not ok then reason,detail = "corrupt",why return nil end
                if old.lease and old.lease.token ~= token and old.lease.expires > time then
                    reason = "lease_held"
                    return nil
                end
            end
            local record = old and table.clone(old) or {data={version=1}}
            record.lease = {token=token, expires=time+LEASE_SECONDS}
            return preserveMetadata(record,info)
        end)
        if result and result.lease and result.lease.token == token then return result.data end
        return nil, reason, detail
    end

    function storage.Write(id,token,data,release,seq)
        local valid,why = Validate.Check(data)
        if not valid then return false,"invalid_capture",why end
        local status, detail
        local result = backend:UpdateAsync(key(id),function(old,info)
            status, detail = nil, nil
            if old == nil then status="lease_lost" return nil end
            local ok,reason = validRecord(old)
            if not ok then status,detail="corrupt",reason return nil end
            local owner = old.lease and old.lease.token == token
            if seq and marked(old,token,seq) and (owner or release) then
                status = "confirmed"
                return nil -- a previous attempt committed; no new version or lease mutation
            end
            if not owner then status="lease_lost" return nil end
            local previous = old.lastWrite
            local lastSeq = previous and previous.token == token and previous.seq or 0
            if seq and seq <= lastSeq then status="stale_snapshot" return nil end
            for _,section in sections do
                if old.data[section] ~= nil and data[section] == nil then
                    status,detail = "invalid_capture", section..": missing from snapshot"
                    return nil
                end
            end
            local record = table.clone(old)
            record.data = data
            record.lastWrite = {token=token,seq=seq or lastSeq+1}
            record.lease = not release and {token=token,expires=now()+LEASE_SECONDS} or nil
            return preserveMetadata(record,info)
        end)
        if result or status == "confirmed" then return true,"confirmed" end
        return false,status or "unknown",detail
    end

    -- Only needed when an update errored and retries could not establish its outcome.
    function storage.Verify(id,token,seq)
        local options = Instance.new("DataStoreGetOptions")
        options.UseCache = false
        local old = backend:GetAsync(key(id),options)
        if marked(old,token,seq) then return "confirmed" end
        if type(old) == "table" and type(old.lease) == "table" and old.lease.token == token then
            local mark = old.lastWrite
            if not mark or mark.token ~= token or mark.seq < seq then return "not_committed" end
        end
        -- A subsequent owner may already have replaced the single bounded marker.
        return "unknown"
    end

    return storage
end

return Store
