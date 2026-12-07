local Players=game:GetService("Players")
local HttpService=game:GetService("HttpService")
local Economy=require(script.Parent.TankEconomy)
local Gacha=require(script.Parent.RobotGacha)
local Zones=require(game.ReplicatedStorage.ZoneConfig)
local Progress=require(script.Parent.WorldProgress)
local Run=game:GetService("RunService")
local Metrics=require(script.Parent.BalanceMetrics)
local Accessories=require(script.Parent.AccessoryInventory)
local Inventory={}
local profiles={}
local Config=require(game.ReplicatedStorage.Shared.Config.RobotConfig)
local Dispatch=require(game.ReplicatedStorage.Shared.Config.DispatchConfig)
local Skills=require(game.ReplicatedStorage.Shared.Config.RobotSkillConfig)
local StatCalculator=require(game.ReplicatedStorage.Shared.Utilities.StatCalculator)
local DispatchMath=require(game.ReplicatedStorage.Shared.Utilities.DispatchCalculator)
local Tutorial=require(script.Parent.TutorialState)
local function now() return workspace:GetServerTimeNow() end
local MAX_SLOTS=Config.MaxSlots
local slotCosts=Config.SlotCosts
local levelCaps=Config.LevelCaps
local fusionCosts=Config.FusionCosts
local abilityDefinitions=Skills.Definitions
local recipes=Config.Recipes
local zones=Zones.List
local recipeById={}
local recipesByTier={}
local craftable={}
local random=Random.new()
for _,recipe in ipairs(recipes) do
    recipeById[recipe.id]=recipe
    local tierList=recipesByTier[recipe.tier] or {}
    table.insert(tierList,recipe)
    recipesByTier[recipe.tier]=tierList
    if recipe.cost then table.insert(craftable,recipe) end
end
local zoneById={}
for _,zone in ipairs(zones) do zoneById[zone.id]=zone end


local function profile(player)
    local data=profiles[player]
    if not data and player.Parent==Players then
        data={robots={},slots=1,assignments={},stands={},pity=0,nextNumber=1}
        profiles[player]=data
    end
    return data
end
function Inventory.Forget(player)
    profiles[player]=nil
end

function Inventory.CombatStats(robot,bonuses)
 local recipe=recipeById[robot.kind]
 local stats=StatCalculator.Robot(recipe,robot,Config,bonuses)
 local range=stats.Range
 for _,skill in Skills.Definitions[robot.kind] do if robot.stars>=skill.star then range+=(skill.RangeBonus or 0)*(1+((bonuses or {}).RobotRange or 0)) end end
 return stats.Damage,stats.Interval,range,0,0
end
local function payout(robot,zone) return DispatchMath.Rate(robot,zone.id) end
local function settle(player,data,time,force,offline)
 local earned=0
 for _,a in data.assignments do
  if a.mode=="Auto" then
   DispatchMath.Accrue(a.account,payout(a.robot,a.zone),time,offline)
   earned+=DispatchMath.Pay(a.account,time,force)
  end
 end
 if earned>0 then Economy.Credit(player,earned) Metrics.Add(player,"DispatchCoins",earned) end
 return earned
end
function Inventory.Checkpoint(player,time)
 local data=profiles[player] if not data then return end
 time=time or now()
 for _,a in data.assignments do if a.mode=="Auto" then DispatchMath.Accrue(a.account,payout(a.robot,a.zone),time,false) end end
end
function Inventory.Settle(player,time,force)
 local data=profiles[player] return data and settle(player,data,time or now(),force,false) or 0
end
function Inventory.Resume(player,time)
 local data=profiles[player] if not data or data.resumed then return 0 end
 data.resumed=true
 return settle(player,data,time or now(),true,true)
end

local function findOwned(data,id)
    if not data or typeof(id)~="string" then return end
    for _,robot in ipairs(data.robots) do
        if robot.id==id then return robot end
    end
end

local function findAssignment(data,robotId)
    if not data then return end
    for index,assignment in ipairs(data.assignments) do
        if assignment.robot.id==robotId then return assignment,index end
    end
end

local function displaySlot(data,id)
    for index=1,5 do if data.stands[index]==id then return index end end
end
function Inventory.Display(player,id,slot)
    local data=profile(player)
    if not findOwned(data,id) or type(slot)~="number" or slot%1~=0 or slot<1 or slot>data.slots then
        return false,"보유 로봇과 전시대를 선택하세요."
    end
    if findAssignment(data,id) then return false,"회수한 뒤 전시대를 변경하세요." end
    if displaySlot(data,id) then return false,"기존 전시 배정을 먼저 해제하세요." end
    if data.stands[slot] then return false,"이미 점유된 전시대입니다." end
    data.stands[slot]=id
    return true,("전시대 %d번에 배정했습니다."):format(slot)
end
function Inventory.Undisplay(player,id)
    local data=profile(player)
    if not findOwned(data,id) then return false,"보유 로봇을 선택하세요." end
    local slot=displaySlot(data,id)
    if not slot then return false,"전시 중인 로봇을 선택하세요." end
    if findAssignment(data,id) then return false,"출전 또는 파견 중인 로봇을 먼저 회수하세요." end
    data.stands[slot]=nil
    return true,"전시대 배정을 해제했습니다."
end
function Inventory.DisplayAt(player,slot)
    local data=profiles[player]
    local id=data and data.stands[slot]
    if not id then return end
    local robot=findOwned(data,id)
    if not robot then data.stands[slot]=nil return end
    if slot>data.slots then return robot,"Locked" end
    local deployment=findAssignment(data,id)
    return robot,deployment and (deployment.mode~="Follow" or player:GetAttribute("DrivingTank")) and deployment.mode or "Displayed"
end

local function levelCost(robot)
    return StatCalculator.RobotLevelCost(robot,Config)
end

local function addRobot(data,recipe)
    local number=data.nextNumber
    data.nextNumber+=1
    local robot={
        id=HttpService:GenerateGUID(false),kind=recipe.id,name=recipe.name,tier=recipe.tier,
        level=1,stars=0,number=number,locked=false,
    }
    table.insert(data.robots,robot)
    return robot
end

function Inventory.Craft(player,recipeId)
    local recipe=typeof(recipeId)=="string" and recipeById[recipeId]
    if not recipe or not recipe.cost then return false,"제작할 수 있는 로봇을 선택하세요." end
    local data=profile(player)
    if #data.robots>=Config.InventoryLimit then return false,"로봇 보관함이 가득 찼습니다." end
    local coins=Economy.Get(player)
    if not data or coins==nil then return false,"코인 정보를 불러올 수 없습니다." end
    if coins<recipe.cost then
        return false,("%s 제작에 %d코인이 더 필요합니다."):format(recipe.name,recipe.cost-coins)
    end
    if not Economy.TrySpend(player,recipe.cost) then return false,"코인이 부족합니다." end
    local robot=addRobot(data,recipe)
    Tutorial.Mark(player,"crafted")
    return true,("%s #%03d 제작 완료"):format(recipe.name,robot.number)
end

function Inventory.Roll(player,count)
 count=count or 1
 if count~=1 and count~=Gacha.BatchCount then return false,"1회 또는 10회를 선택하세요." end
 local data=profile(player)
 if not data or #data.robots+count>Config.InventoryLimit then return false,"로봇 보관함 한도는 500대입니다." end
 if not Economy.TrySpend(player,Gacha.Price*count) then return false,"코인이 부족합니다." end
 local results={}
 for i=1,count do
  local pull=data.pity+1
  local tier=Gacha.Roll(pull)
  data.pity=tier==5 and 0 or pull
  local choices=recipesByTier[tier]
  local robot=addRobot(data,choices[random:NextInteger(1,#choices)])
  table.insert(results,("%s #%03d"):format(robot.name,robot.number))
 end
 return true,table.concat(results,", ")
end

function Inventory.Delete(player,ids)
 local data=profile(player)
 if type(ids)~="table" or #ids<1 or #ids>Config.DeleteLimit then return false,"삭제할 로봇 1~100대를 선택하세요." end
 local selected={}
 for _,id in ipairs(ids) do
  local robot=findOwned(data,id)
  if not robot or selected[id] or robot.locked or findAssignment(data,id) or displaySlot(data,id) then
   return false,"잠금·전시·출전·파견 로봇은 삭제할 수 없습니다."
  end
  selected[id]=true
 end
 for i=#data.robots,1,-1 do if selected[data.robots[i].id] then table.remove(data.robots,i) end end
 return true,("%d대 삭제 완료 (코인 보상 없음)"):format(#ids)
end

local function deploy(player,robotId,mode,zone)
    local data=profile(player)
    local robot=findOwned(data,robotId)
    if not robot then return false,"보유한 로봇을 선택하세요." end
    local slot=displaySlot(data,robotId)
    if slot and slot>data.slots then return false,"잠긴 전시 슬롯입니다. 회수·재배정하거나 슬롯을 확장하세요." end
    local existing=findAssignment(data,robotId)
    if existing then
        if existing.mode~="Auto" or mode~="Auto" then return false,"동행·파견 전환 전 먼저 회수하세요." end
        if existing.zone==zone then return false,"이미 해당 지역에 파견 중입니다." end
        settle(player,data,now(),true,false)
        existing.zone=zone
    else
        if not slot then
            for index=1,data.slots do if not data.stands[index] then slot=index break end end
            if not slot then return false,"통합 슬롯이 가득 찼습니다. 전시 배정을 해제하거나 슬롯을 확장하세요." end
            data.stands[slot]=robotId
        end
        local time=now()
        table.insert(data.assignments,{robot=robot,mode=mode,zone=zone,
            account=zone and DispatchMath.Account({accrued=robot.dispatchCarry or 0},time) or nil})
        if zone then robot.dispatchCarry=0 end
    end
    if mode=="Follow" then Tutorial.Mark(player,"following") end
    local description=zone and (zone.name.." 파견 시작") or "따라가기 시작"
    return true,("%s #%03d · %s"):format(robot.name,robot.number,description)
end

function Inventory.SetFollowing(player,robotId)
    return deploy(player,robotId,"Follow")
end

function Inventory.Dispatch(player,robotId,zoneId)
    local zone=typeof(zoneId)=="string" and zoneById[zoneId]
    if not zone then return false,"파견할 사냥터를 선택하세요." end
    if not Progress.Cleared(player,zoneId) then return false,"해당 지역 몬스터 처치에 전차로 10% 이상 기여하면 파견이 해금됩니다." end
    return deploy(player,robotId,"Auto",zone)
end

function Inventory.Recall(player,robotId)
    local data=profile(player)
    local assignment,index=findAssignment(data,robotId)
    if not assignment then return false,"출전 중인 로봇을 선택하세요." end
    if assignment.mode=="Auto" then settle(player,data,now(),true,false) assignment.robot.dispatchCarry=assignment.account.accrued end
    table.remove(data.assignments,index)
    local robot=assignment.robot
    return true,("%s #%03d 회수 완료"):format(robot.name,robot.number)
end

function Inventory.LevelUp(player,robotId)
    local robot=findOwned(profile(player),robotId)
    if not robot then return false,"강화할 로봇을 선택하세요." end
    if robot.level>=levelCaps[robot.tier] then return false,"최대 레벨입니다." end
    local cost=levelCost(robot)
    if not Economy.TrySpend(player,cost) then return false,"강화할 코인이 부족합니다." end
    Inventory.Settle(player,nil,true)
    robot.level+=1
    return true,("%s #%03d · Lv.%d"):format(robot.name,robot.number,robot.level)
end

function Inventory.ExpandSlots(player)
    local data=profile(player)
    if not data then return false,"출전 슬롯을 불러올 수 없습니다." end
    if data.slots>=MAX_SLOTS then return false,"최대 출전 슬롯에 도달했습니다." end
    if not Economy.TrySpend(player,slotCosts[data.slots]) then return false,"슬롯을 확장할 코인이 부족합니다." end
    data.slots+=1
    return true,("출전 슬롯을 %d개로 확장했습니다."):format(data.slots)
end

local function fusionMaterials(data,robot)
    local materials={}
    for _,candidate in ipairs(data.robots) do
        if candidate~=robot and candidate.kind==robot.kind and not candidate.locked
            and not findAssignment(data,candidate.id) and not displaySlot(data,candidate.id) then
            table.insert(materials,candidate)
        end
    end
    table.sort(materials,function(left,right)
        if left.stars~=right.stars then return left.stars<right.stars end
        if left.level~=right.level then return left.level<right.level end
        return left.number<right.number
    end)
    return materials
end

function Inventory.SetLocked(player,robotId,value)
    local robot=findOwned(profile(player),robotId)
    if not robot or typeof(value)~="boolean" then return false,"잠글 로봇을 선택하세요." end
    robot.locked=value
    return true,value and "합성 재료 잠금 설정" or "합성 재료 잠금 해제"
end

function Inventory.Fuse(player,robotId,expected)
    local data=profile(player)
    local robot=findOwned(data,robotId)
    if not robot then return false,"합성할 로봇을 선택하세요." end
    local cost=fusionCosts[robot.stars+1]
    if not cost then return false,"이미 ★5입니다." end
    local materials=fusionMaterials(data,robot)
    if #materials<cost then return false,("사용 가능한 중복 로봇이 %d대 더 필요합니다."):format(cost-#materials) end
    if typeof(expected)~="table" or #expected~=cost then return false,"합성 재료를 다시 확인하세요." end
    -- The management UI chooses explicit individuals. Eligibility and consumption
    -- remain atomic on the server; legacy auto-suggested lists are still accepted.
    local eligible={} for _,material in ipairs(materials) do eligible[material.id]=true end
    local consume={}
    local entries=0 for key in pairs(expected) do
        if type(key)~="number" or key%1~=0 or key<1 or key>cost then return false,"합성 재료를 다시 확인하세요." end
        entries+=1
    end
    if entries~=cost then return false,"합성 재료를 다시 확인하세요." end
    for _,id in ipairs(expected) do
        if not eligible[id] or consume[id] then return false,"합성 재료가 바뀌었거나 잠금·운용 중입니다. 다시 확인하세요." end
        consume[id]=true
    end
    for index=#data.robots,1,-1 do
        if consume[data.robots[index].id] then table.remove(data.robots,index) end
    end
    Inventory.Settle(player,nil,true)
    robot.stars+=1
    return true,("%s #%03d · ★%d 합성 완료"):format(robot.name,robot.number,robot.stars)
end

function Inventory.Test(player,action,robotId,value)
    if not Run:IsStudio() then return false,"Studio 테스트 전용입니다." end
    local data=profile(player)
    if action=="GiveCoins" and (robotId==10000 or robotId==100000) then
        Economy.Credit(player,robotId)
        return true,("%d 테스트 코인 지급"):format(robotId)
    elseif action=="SetPity" and (robotId==69 or robotId==99) then
        data.pity=robotId
        return true,("천장 카운트 %d회로 설정"):format(robotId)
    elseif action=="GrantTier" and typeof(robotId)=="number" and recipesByTier[robotId] then
        local robot=addRobot(data,recipesByTier[robotId][1])
        return true,("%s #%03d 지급"):format(robot.name,robot.number)
    elseif action=="SetLevel" or action=="GrantDuplicates" then
        local robot=findOwned(data,robotId)
        if not robot then return false,"테스트할 로봇을 선택하세요." end
        if action=="GrantDuplicates" then
            local needed=fusionCosts[robot.stars+1]
            if not needed then return false,"이미 ★5입니다." end
            for _=1,needed do addRobot(data,recipeById[robot.kind]) end
            return true,("동일 종류 로봇 %d대 지급"):format(needed)
        end
        if typeof(value)~="number" or value%1~=0 or value<1 or value>levelCaps[robot.tier] then return false,"로봇 레벨 범위를 확인하세요." end
        Inventory.Settle(player,nil,true)
        robot.level=value
        return true,("Lv.%d 설정 완료"):format(value)
    end
    return false,"지원하지 않는 테스트 요청입니다."
end

function Inventory.RecallFollowers(player)
 -- Equipped selection persists; active models/attacks stop with DrivingTank and combat epoch.
end
function Inventory.GetOwned(player,id) return findOwned(profiles[player],id) end
function Inventory.IsEquipped(player,id)
 local a=findAssignment(profiles[player],id) return a and a.mode=="Follow" or false
end

function Inventory.Assignments(player)
    local data=profiles[player]
    return data and data.assignments
end

function Inventory.IsFollowing(player,robotId)
    local active=findAssignment(profiles[player],robotId)
    return active~=nil and active.mode=="Follow" and player:GetAttribute("DrivingTank")==true
end

function Inventory.PayAutoHunt(time)
 for player,data in profiles do settle(player,data,time or now(),false,false) end
end

function Inventory.Snapshot(player,previewId)
    local data=profile(player)
    if not data then return end
    local records={}
    local counts={}
    local unavailable={}
    for _,id in pairs(data.stands) do unavailable[id]=true end
    for _,assignment in ipairs(data.assignments) do unavailable[assignment.robot.id]=true end
    for _,robot in ipairs(data.robots) do
        if not robot.locked and not unavailable[robot.id] then counts[robot.kind]=(counts[robot.kind] or 0)+1 end
    end
    for index,robot in ipairs(data.robots) do
        local record=table.clone(robot)
        record.damage,record.interval,record.range=Inventory.CombatStats(robot,Accessories.Bonuses(player))
        -- Both sides use the existing combat calculator and the same accessories.
        local function projected(level,stars)
            local copy=table.clone(robot) copy.level=level copy.stars=stars
            local damage,interval,range=Inventory.CombatStats(copy,Accessories.Bonuses(player))
            return {damage=damage,interval=interval,range=range}
        end
        if robot.level<levelCaps[robot.tier] then record.nextLevelStats=projected(robot.level+1,robot.stars) end
        if robot.stars<Config.MaxStars then record.nextStarStats=projected(robot.level,robot.stars+1) end
        record.displaySlot=displaySlot(data,robot.id)
        record.maxLevel=levelCaps[robot.tier]
        local unlocked=math.min(robot.tier,robot.stars)
        record.abilities=table.create(unlocked)
        for slot=1,unlocked do record.abilities[slot]=abilityDefinitions[robot.kind][slot].name end
        record.nextAbility=robot.stars<robot.tier and abilityDefinitions[robot.kind][robot.stars+1].name or nil
        record.fusionCost=fusionCosts[robot.stars+1]
        record.materialCount=(counts[robot.kind] or 0)-((robot.locked or unavailable[robot.id]) and 0 or 1)
        if robot.level<record.maxLevel then record.levelCost=levelCost(robot) end
        record.hunts={}
        for _,zone in ipairs(zones) do
            table.insert(record.hunts,{id=zone.id,name=zone.name,perMinute=payout(robot,zone),seen=Progress.Seen(player,zone.id),cleared=Progress.Cleared(player,zone.id)})
        end
        records[index]=record
    end
    local deployments={}
    local income=0
    for _,assignment in ipairs(data.assignments) do
        local deployment={mode=assignment.mode,active=assignment.mode=="Auto" or player:GetAttribute("DrivingTank")==true}
        if assignment.mode=="Auto" then
            deployment.zone=assignment.zone.name
            deployment.zoneId=assignment.zone.id
            deployment.perMinute=payout(assignment.robot,assignment.zone)
            income+=deployment.perMinute
        end
        deployments[assignment.robot.id]=deployment
    end
    local preview
    local selected=findOwned(data,previewId)
    if selected then
        preview={id=selected.id,materials={}}
        local need=fusionCosts[selected.stars+1] or 0
        local candidates=fusionMaterials(data,selected)
        for index=1,math.min(need,#candidates) do
            local item=candidates[index]
            table.insert(preview.materials,{id=item.id,number=item.number})
        end
    end
    local advanced,rare,legendary=Gacha.Odds(data.pity+1)
    return {
        fusionPreview=preview,studioTest=Run:IsStudio(),displayStands={data.stands[1] or false,data.stands[2] or false,data.stands[3] or false,data.stands[4] or false,data.stands[5] or false},
        gacha={price=Gacha.Price,pity=data.pity,advanced=advanced,rare=rare,legendary=legendary},
        recipes=craftable,robots=records,coins=Economy.Get(player) or 0,deployments=deployments,
        slots=data.slots,usedSlots=(function() local n=0 for i=1,data.slots do if data.stands[i] then n+=1 end end return n end)(),maxSlots=MAX_SLOTS,
        dispatchInterval=Dispatch.Interval,offlineMaxSeconds=Dispatch.OfflineMaxSeconds,
        nextSlotCost=slotCosts[data.slots],incomePerMinute=income,
    }
end

local function integer(value,low,high,fallback)
    if type(value)=="number" and value%1==0 and value>=low and value<=high then return value end
    return fallback
end

function Inventory.Export(player)
    local data=profiles[player]
    if not data then return nil end
    local robots={}
    for index,robot in ipairs(data.robots) do
        robots[index]={
            id=robot.id,kind=robot.kind,number=robot.number,
            level=robot.level,stars=robot.stars,locked=robot.locked==true,dispatchCarry=robot.dispatchCarry or 0,
        }
    end
    local stands={}
    for index,id in pairs(data.stands) do stands[tostring(index)]=id end
    local following={}
    for _,a in data.assignments do if a.mode=="Follow" then table.insert(following,a.robot.id) end end
    local dispatches={}
    for _,a in data.assignments do if a.mode=="Auto" then table.insert(dispatches,{id=a.robot.id,zone=a.zone.id,account=table.clone(a.account)}) end end
    return {robots=robots,slots=data.slots,pity=data.pity,nextNumber=data.nextNumber,stands=stands,following=following,dispatches=dispatches}
end

function Inventory.Import(player,saved)
    if type(saved)~="table" then return end
    local data={robots={},slots=integer(saved.slots,1,MAX_SLOTS,1),pity=integer(saved.pity,0,Gacha.HardPity-1,0),assignments={},stands={},nextNumber=1}
    local usedIds,usedNumbers={},{}
    if type(saved.robots)=="table" then
        for _,entry in ipairs(saved.robots) do
            if type(entry)~="table" then continue end
            local recipe=type(entry.kind)=="string" and recipeById[entry.kind]
            local id=entry.id
            local number=integer(entry.number,1,900000000000,0)
            if not recipe or type(id)~="string" or #id<1 or #id>64 or usedIds[id] or usedNumbers[number] or number==0 then continue end
            usedIds[id]=true
            usedNumbers[number]=true
            data.nextNumber=math.max(data.nextNumber,number+1)
            table.insert(data.robots,{
                id=id,kind=recipe.id,name=recipe.name,tier=recipe.tier,number=number,
                level=integer(entry.level,1,levelCaps[recipe.tier],1),
                stars=integer(entry.stars,0,Config.MaxStars,0),locked=entry.locked==true,
                dispatchCarry=DispatchMath.Valid(entry.dispatchCarry) and entry.dispatchCarry<1 and entry.dispatchCarry or 0,
            })
        end
    end
    local assigned={}
    if type(saved.stands)=="table" then
        for index=1,5 do
            local id=saved.stands[tostring(index)]
            if type(id)=="string" and usedIds[id] and not assigned[id] then
                data.stands[index]=id
                assigned[id]=true
            end
        end
    end
    data.nextNumber=math.max(data.nextNumber,integer(saved.nextNumber,1,900000000000,1))
    local used={}
    local function reserve(id)
     local slot=displaySlot(data,id)
     if slot then return slot<=data.slots end
     for i=1,data.slots do if not data.stands[i] then data.stands[i]=id return true end end
     return false
    end
    if type(saved.dispatches)=="table" then
     for _,v in saved.dispatches do
      local robot=type(v)=="table" and findOwned(data,v.id)
      local zone=type(v)=="table" and zoneById[v.zone]
      if robot and zone and not used[v.id] and reserve(v.id) then
       used[v.id]=true table.insert(data.assignments,{robot=robot,mode="Auto",zone=zone,account=DispatchMath.Account(v.account,now())})
      end
     end
    end
    if type(saved.following)=="table" then
     for _,id in saved.following do
      local robot=findOwned(data,id)
      if robot and not used[id] and reserve(id) then used[id]=true table.insert(data.assignments,{robot=robot,mode="Follow"}) end
     end
    end
    profiles[player]=data
end

return Inventory