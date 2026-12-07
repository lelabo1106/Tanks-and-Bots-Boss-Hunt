return function(filter)
 local results={} local totals={run=0,passed=0,failed=0}
 for _,m in game.ServerStorage.UnitTest.Cases:GetChildren() do if m:IsA("ModuleScript") and (not filter or m.Name:find(filter,1,true)) then
  local t={} function t.test(name,fn)
   local ok,err=pcall(fn) totals.run+=1 if ok then totals.passed+=1 else totals.failed+=1 end
   table.insert(results,{name=name,pass=ok,error=not ok and tostring(err) or nil})
   print((ok and "[PASS] " or "[FAIL] ")..name..(ok and "" or " "..tostring(err)))
  end
  local ok,err=pcall(function() require(m)(t) end)
  if not ok then totals.failed+=1 table.insert(results,{name=m.Name,pass=false,error=tostring(err)}) end
 end end
 workspace:SetAttribute("Phase5UnitResults",game.HttpService:JSONEncode({totals=totals,cases=results}))
 print(("[SUMMARY] %d run, %d passed, %d failed"):format(totals.run,totals.passed,totals.failed))
 return totals
end
