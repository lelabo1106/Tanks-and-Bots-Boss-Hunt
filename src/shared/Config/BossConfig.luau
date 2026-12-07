-- Phase 5 development policies are provisional unless listed as user requirements.
local C={
 EnabledZones={"Grassland","Desert","Snowfield","Toxic","Volcano"},
 MaxPlayers=4,MaxArenas=3,MaxWaitingRooms=30,TimeLimit=600,Countdown=3,
 ContributionThreshold=.1,ActorLeash=220,RequestInterval=.2,Heartbeat=.1,
 CoinPolicy="EqualStartRoster",RemainderPolicy="DiscardRemainder",
 WinnerPolicy="UniformEligible",LeaverPolicy="ForfeitNoRejoin",
 CooldownPolicy="AllRemainingStartParticipants",RecoveryPolicy="NoBossRegeneration",
 WipePolicy="ImmediateFailure",WaitingTimeout=600,ResultDuration=8,
 Arena={Origin=Vector3.new(2500,0,0),Spacing=500,Size=240,BoundaryHeight=18},
 Motion={BlendRate=14,MovementPacketHold=.15,WalkSpeedScale=1,TurnRate=135,CastAlignment=5},
 AccessoryWeights={0,0,0,85,14,1},JournalStore="PortfolioBossOutcomes",
 JournalRetry=5,CheckpointRetries=3,PendingExpiryGrace=600,
 PROVISIONAL="Boss combat stats/patterns/cooldowns from existing Target are development values. Uniform winner; floor coin shares/discard remainder; leavers forfeit/no rejoin; all remaining starters cooldown; no boss regen; immediate wipe failure; waiting timeout.",
 -- Attack shape and synchronization settings are read by both execution and warning code.
 -- Durations are in seconds, distances in studs and angles are total widths in degrees.
 Definitions={
  Grassland={hp=30000,damage=22,strongDamage=65,reward=800,cooldown=120,interval=4,speed=3,size=10,
   basic={Pattern="BranchSweep",Range=10,StandOff=8.5,Reach=10,Angle=120,Warning=.9,ActiveTime=.18,Recovery=1},
   special={Pattern="RootEruption",Range=42,Radius=15,Warning=1.5,ActiveTime=.25,Recovery=1,Interval=10}},
  Desert={hp=80000,damage=45,strongDamage=115,reward=2500,cooldown=180,interval=4.2,speed=7,size=12,
   basic={Pattern="PawSwipe",Range=14,StandOff=12,Reach=14,Angle=110,Warning=1,ActiveTime=.2,Recovery=1},
   special={Pattern="SandRing",Range=55,StartRadius=16,MaxRadius=32,Thickness=4,Speed=18,Warning=1.6,Recovery=1.2,Interval=11}},
  Snowfield={hp=160000,damage=80,strongDamage=190,reward=6500,cooldown=240,interval=4.4,speed=5,size=13,
   basic={Pattern="IceThrow",Range=45,StandOff=26,ProjectileRange=75,ProjectileSpeed=32,ProjectileRadius=.5,
    Muzzle=Vector3.new(4.944,3.981,10.271),Warning=1.1,ActiveTime=.22,Recovery=1},
   special={Pattern="LeapSlam",Range=55,LeapRange=30,LeapTime=.95,LeapHeight=10,Radius=19,
    -- Clearance box follows the body over the entire parabola, including the landing footprint.
    BodySize=Vector3.new(21.0,20.3,11.5),BodyLift=10.30,Warning=1.8,Recovery=1.2,Interval=12}},
  Toxic={hp=300000,damage=135,strongDamage=310,reward=15000,cooldown=300,interval=4.6,speed=5,size=15,
   basic={Pattern="NeckBite",Range=19,StandOff=18,Reach=22.2,Angle=90,Warning=1.2,ActiveTime=.16,Recovery=1},
   special={Pattern="VenomSweep",Range=55,Reach=30,SweepAngle=110,JetAngle=12,SweepTime=1.4,
    VenomPivot=Vector3.new(0,.132,15.20),VenomMouth=Vector3.new(0,-1.3985,6.5295),AimHeight=2.8,Warning=2,Recovery=1.4,Interval=12}},
  Volcano={hp=600000,damage=190,strongDamage=420,reward=30000,cooldown=360,interval=4.8,speed=7,size=17,
   basic={Pattern="HeadBite",Range=24,StandOff=17,Radius=5,
    Heads={Left=Vector3.new(-3.5708,-7.1480,16.1562),Center=Vector3.new(1.1582,-3.6186,17.8650),Right=Vector3.new(6.9082,-4.2111,14.4325)},
    Warning=1.3,ActiveTime=.18,Recovery=1},
   special={Pattern="Cycle",Range=60,Warning=1.8,Recovery=1.3,Interval=10,
    Cycle={{Pattern="HellBurst",Radius=22,ActiveTime=.26},
     {Pattern="Charge",ChargeRange=45,ChargeSpeed=45,ChargeTime=1,ContactRadius=22,BodySize=Vector3.new(23.5,27.8,44.4),BodyLift=14.05},
     {Pattern="Fireball",Head="Center",
      Muzzles={Left=Vector3.new(-2.3958,-4.6391,15.8208),Center=Vector3.new(2.0053,1.3487,17.6161),Right=Vector3.new(7.2966,-1.5973,14.0808)},
      ProjectileRange=75,ProjectileSpeed=32,ProjectileRadius=.5,ActiveTime=.24}}}},
 },
 -- Existing common projectile settings remain available for the legacy field attacks.
 Projectile={Range=75,Speed=32,Radius=.5},
 Development={Enabled=false,MaxHP=1000,NoRewards=true},
}
-- Floor attacks use root height, not camera height; the separate spectator deck
-- is fourteen studs above the floor. The room roster remains the primary gate.
for _,def in C.Definitions do
 def.GroundHitHeight=8
 def.MuzzleClearance=2
end
return C

