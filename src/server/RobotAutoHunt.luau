local Inventory=require(script.Parent.RobotInventory)
while task.wait(.25) do
    Inventory.PayAutoHunt(workspace:GetServerTimeNow())
end