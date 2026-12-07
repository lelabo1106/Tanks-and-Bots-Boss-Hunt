local R={}
function R.Rarity(weights,ticket)
 local sum=0 for i,w in weights do sum+=w if ticket<sum then return i end end
 return #weights
end
function R.Build(encounter,config,items,utc,random)
 assert(encounter.state=="SUCCESS" or encounter.state=="FAILURE","encounter not terminal")
 local plan={id=encounter.id,zone=encounter.zone,success=encounter.state=="SUCCESS",completedAt=utc,
  startN=encounter.startN,maxHP=encounter.maxHP,roster=table.clone(encounter.roster),ledger=table.clone(encounter.ledger),rewards={}}
 if not plan.success or encounter.development then return plan end
 local eligible={} local members=encounter.members
 for _,uid in encounter.roster do
  if members[uid]~="LEFT" then
   plan.rewards[tostring(uid)]={coins=math.floor(config.Definitions[encounter.zone].reward/encounter.startN),
    cooldownUntil=utc+config.Definitions[encounter.zone].cooldown}
   if (encounter.ledger[uid] or 0)>=encounter.maxHP*config.ContributionThreshold then table.insert(eligible,uid) end
  end
 end
 table.sort(eligible)
 if #eligible>0 then
  plan.winner=eligible[random:NextInteger(1,#eligible)]
  plan.rarity=R.Rarity(config.AccessoryWeights,random:NextNumber(0,100))
  plan.kind=items[random:NextInteger(1,#items)].id
  for _,uid in eligible do
   local reward=plan.rewards[tostring(uid)]
   if uid==plan.winner then
    reward.item={id="boss:"..plan.id..":"..uid,kind=plan.kind,zone=plan.zone,rarity=plan.rarity,locked=false,resultId=plan.id}
   else reward.fragment={zone=plan.zone,rarity=plan.rarity,count=1} end
  end
 end
 return plan
end
-- All fields and receipt are persisted in one existing player profile write.
function R.Apply(data,plan,userId,maxCoins)
 data.extras=data.extras or {} local d=data.extras
 d.bossReceipts=d.bossReceipts or {} d.pendingBoss=d.pendingBoss or {}
 if d.bossReceipts[plan.id] then d.pendingBoss[plan.id]=nil return false end
 local reward=plan.rewards[tostring(userId)]
 if reward then
  data.coins=math.min(maxCoins,(data.coins or 0)+reward.coins)
  d.cooldowns=d.cooldowns or {} d.cooldowns[plan.zone]=math.max(d.cooldowns[plan.zone] or 0,reward.cooldownUntil)
  d.accessories=d.accessories or {} d.accessoryReceipts=d.accessoryReceipts or {}
  if reward.item and not d.accessoryReceipts[plan.id] then table.insert(d.accessories,table.clone(reward.item)) d.accessoryReceipts[plan.id]=reward.item.id end
  if reward.fragment then
   local f=reward.fragment d.fragments=d.fragments or {} d.fragmentReceipts=d.fragmentReceipts or {}
   if not d.fragmentReceipts[plan.id] then
    d.fragments[f.zone]=d.fragments[f.zone] or {} local key=tostring(f.rarity)
    d.fragments[f.zone][key]=(d.fragments[f.zone][key] or 0)+f.count d.fragmentReceipts[plan.id]=true
   end
  end
 end
 d.bossReceipts[plan.id]=plan.completedAt d.pendingBoss[plan.id]=nil
 return true
end
return R
