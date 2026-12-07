local C=require(game.ReplicatedStorage.Shared.Config.BossConfig)
local backend
if game:GetService("RunService"):IsStudio() or game.GameId==0 then
 local records={}
 backend={UpdateAsync=function(_,key,fn) local result=fn(records[key]) if result then records[key]=result end return result end,GetAsync=function(_,key) return records[key] end}
else backend=game:GetService("DataStoreService"):GetDataStore(C.JournalStore) end
return require(script.Parent.BossOutcomeStore).new(backend)
