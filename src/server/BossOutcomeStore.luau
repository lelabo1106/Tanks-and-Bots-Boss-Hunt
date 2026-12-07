local M = {}

local function timestamp(value)
	return type(value) == "number" and value >= 0 and value < 1e12 and value % 1 == 0
end

-- Only this state is proof of an outcome. An expired ACTIVE record cannot prove defeat or victory.
local function terminalPlan(id, record)
	if type(record) ~= "table" or record.id ~= id or record.status ~= "TERMINAL" then return nil end
	local plan = record.plan
	if type(plan) ~= "table" or plan.id ~= id or type(plan.success) ~= "boolean"
		or type(plan.zone) ~= "string" or not timestamp(plan.completedAt) or type(plan.rewards) ~= "table" then return nil end
	if not plan.success and next(plan.rewards) ~= nil then return nil end
	for uid, reward in plan.rewards do
		if type(uid) ~= "string" or type(reward) ~= "table" or not timestamp(reward.coins)
			or not timestamp(reward.cooldownUntil) then return nil end
		local item, fragment = reward.item, reward.fragment
		if item and (type(item) ~= "table" or type(item.id) ~= "string" or type(item.kind) ~= "string"
			or item.zone ~= plan.zone or not timestamp(item.rarity) or item.resultId ~= id) then return nil end
		if fragment and (item or type(fragment) ~= "table" or fragment.zone ~= plan.zone
			or not timestamp(fragment.rarity) or fragment.count ~= 1) then return nil end
	end
	return plan
end

local function sameRoster(first, second)
	if type(first) ~= "table" or #first ~= #second then return false end
	for index, uid in second do
		if first[index] ~= uid then return false end
	end
	return true
end

function M.new(backend)
	local store = {TerminalPlan = terminalPlan}
	function store.Read(id, fresh)
		if fresh then
			local options = Instance.new("DataStoreGetOptions")
			options.UseCache = false
			return backend:GetAsync("room_" .. id, options)
		end
		return backend:GetAsync("room_" .. id)
	end
	function store.Prepare(id, roster, expires)
		local key = "room_" .. id
		local function matches(record)
			return type(record) == "table" and record.id == id and record.status == "ACTIVE"
				and record.plan == nil and sameRoster(record.roster, roster)
		end
		local found
		local ok, record = pcall(backend.UpdateAsync, backend, key, function(old)
			found = nil
			if old == nil then return {id = id, roster = roster, expires = expires, status = "ACTIVE"} end
			if matches(old) then found = old end
			return nil
		end)
		if ok then return found or (matches(record) and record or nil) end
		-- A missing acknowledgement can still leave a valid preparation behind.
		local readOK, existing = pcall(store.Read, id, true)
		if readOK and matches(existing) then return existing end
		return nil
	end
	function store.Complete(id, plan)
		if not terminalPlan(id, {id = id, status = "TERMINAL", plan = plan}) then return nil end
		local existing
		local record = backend:UpdateAsync("room_" .. id, function(old, info)
			existing = terminalPlan(id, old)
			if existing then return nil end -- immutable first decision; no redundant version
			if type(old) ~= "table" or old.id ~= id or old.status ~= "ACTIVE" or old.plan ~= nil then return nil end
			if plan.roster and not sameRoster(old.roster, plan.roster) then return nil end
			local updated = table.clone(old)
			local savedPlan = table.clone(plan)
			if plan.ledger then
				-- Contributions are keyed by user ID, not a dense sequence of array indices.
				savedPlan.ledger = {}
				for uid, damage in plan.ledger do savedPlan.ledger[tostring(uid)] = damage end
			end
			updated.plan, updated.status = savedPlan, "TERMINAL"
			if info then return updated, info:GetUserIds(), info:GetMetadata() end
			return updated
		end)
		return existing or terminalPlan(id, record)
	end
	function store.Commit(id, plan)
		local ok, durable = pcall(store.Complete, id, plan)
		if ok then return durable end
		-- A positive read is sufficient because a terminal outcome cannot be replaced.
		-- A stale ACTIVE/missing value or read error is inconclusive; retain the same plan for retry.
		local readOK, record = pcall(store.Read, id, true)
		return readOK and terminalPlan(id, record) or nil
	end
	return store
end
return M
