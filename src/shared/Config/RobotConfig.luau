return {
 Recipes={
 {id="Scout",name="Scout",tier=1,cost=200,damage=8,interval=2.8,range=25},
 {id="Guard",name="Guard",tier=2,cost=1000,damage=12,interval=2.7,range=32},
 {id="Vanguard",name="Vanguard",tier=3,damage=17,interval=2.6,range=35},
 {id="Sentinel",name="Sentinel",tier=4,damage=22,interval=2.5,range=39},
 {id="Nova",name="Nova",tier=5,damage=26,interval=2.4,range=44}},
 LevelCaps={20,30,40,50,60},LevelGrowth=.012,StarGrowth=.06,MaxStars=5,
 LevelCostBase={100,300,1000,3000,10000},LevelCostGrowth=1.05,LevelCostRounding="NearestInteger",
 FusionCosts={1,1,2,3,5},MaxSlots=5,SlotCosts={5000,25000,100000,400000},
 InventoryLimit=500,DeleteLimit=100,DisplaySlots=5,RequireDisplayForFollow=false,
 Follow={Frequency=30,MaxStep=.1,SearchInterval=.22,InitialAttackDelay=.35,MoveSpeed=36,MoveSmoothing=7,
 TurnSpeed=12,TeleportDistance=60,GroundProbeUp=2,GroundProbeDown=18,GroundOffset=1.25,OriginHeight=.5,
 RaiseTime=.21,HoldTime=.14,LowerTime=.23,Separation=3.5,
 Formation={Vector3.new(5,-1.7,5.5),Vector3.new(-5,-1.7,5.5),Vector3.new(5,-1.7,10),Vector3.new(-5,-1.7,10),Vector3.new(0,-1.7,14)}},
 PROVISIONAL="Base ranges, formation, movement, cosmetic timings are initial tuning",
 LegacyDispatch={Damage={35,65,105,170,240},Interval={1.6,1.25,1.1,.95,.85},LevelGrowth=.035,StarGrowth=.2,
 AbilityPower=1.12,AbilitySpeed=.8,FinalAbilitySpeed=.85,CritChance=.2,CritBonus=.65}
}