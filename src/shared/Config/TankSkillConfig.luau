return {
 RequestInterval=.15,SnapshotInterval=.2,
 Order={"PrecisionShell","EmergencyRepair","Overdrive","MissileBarrage","QuantumCannon"},
 Definitions={
 PrecisionShell={SkillId="PrecisionShell",Name="정밀 포탄",UnlockRequirement=4,MinTier=1,ActivationType="Passive",Cooldown=0,Duration=0,HitEvery=5,DamageBonus={.2,.3,.4,.5,.6},DamageMultiplier=1,TargetingRules="ValidatedNormalHit",Range=180,Radius=0,MaxTargets=1,ApplicableEnemyTypes={"Normal","Elite","Boss"},AnimationId="",VFXId="",Implemented=true},
 EmergencyRepair={SkillId="EmergencyRepair",Name="긴급 자가수리",UnlockRequirement=8,MinTier=2,ActivationType="Manual",Cooldown=90,Duration=0,HealFraction={0,.1,.15,.2,.25},TargetingRules="Self",Range=0,Radius=0,MaxTargets=1,AnimationId="",VFXId="Repair",Key="One",Implemented=true},
 Overdrive={SkillId="Overdrive",Name="오버드라이브",UnlockRequirement=12,MinTier=3,ActivationType="Manual",Cooldown=75,DurationByTier={0,0,6,7,8},DamageBonus={0,0,.1,.12,.15},AttackSpeedBonus={0,0,.08,.1,.12},TargetingRules="Self",Range=0,Radius=0,MaxTargets=1,AnimationId="",VFXId="Overdrive",Key="Two",Implemented=true},
 MissileBarrage={SkillId="MissileBarrage",Name="미사일 난사",UnlockRequirement=16,MinTier=4,ActivationType="Manual",Cooldown=35,Duration=1.2,ProjectileSpeed=220,Count=8,DamageMultiplierByTier={0,0,0,.25,.3},TargetingRules="Single",Range=180,Radius=0,MaxTargets=1,ApplicableEnemyTypes={"Normal","Elite","Boss"},AnimationId="",VFXId="Missile",Key="Three",Implemented=true},
 QuantumCannon={SkillId="QuantumCannon",Name="퀀텀 노바 캐논",UnlockRequirement=20,MinTier=5,ActivationType="Manual",Cooldown=90,Duration=.6,DamageMultiplier=8,TargetingRules="SingleWithSplash",Range=180,Radius=12,MaxTargets=3,SecondaryMultiplier=.35,ApplicableEnemyTypes={"Normal","Elite","Boss"},AnimationId="",VFXId="Quantum",Key="Four",Implemented=true},
 }
}
