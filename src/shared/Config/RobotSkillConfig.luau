return {
 RequestInterval=.15,SnapshotInterval=.25,
 Definitions={
 Scout={
 {id="ScoutTracking",name="탐지·우선 추적",star=1,RangeBonus=15,PrioritySeconds=3}},
 Guard={
 {id="GuardSlow",name="둔화 공격",star=1,Cooldown=8,Slow=.15,Duration=1.5,Classes={"Normal"}},
 {id="GuardShield",name="Guard 실드",star=2,Manual=true,Fraction=.15,Duration=6,Cooldown=40,Key="Z"}},
 Vanguard={
 {id="VanguardTracking",name="집중 추적",star=1,PrioritySeconds=4},
 {id="VanguardSlow",name="주기적 둔화",star=2,EveryHits=4,Slow=.2,Duration=1.5,Classes={"Normal"}},
 {id="VanguardPierce",name="관통",star=3,Cooldown=10,Multiplier=.5,MaxTargets=1,Length=20,Width=4,Classes={"Normal"},PROVISIONAL="pierce length/width"}},
 Sentinel={
 {id="SentinelTracking",name="강화 탐지",star=1,RangeBonus=20,PrioritySeconds=4,PROVISIONAL="priority duration"},
 {id="SentinelSlow",name="강화 둔화",star=2,Cooldown=12,Slow=.25,Duration=2,Classes={"Normal"}},
 {id="SentinelShield",name="Sentinel 실드",star=3,Manual=true,Fraction=.25,Duration=8,Cooldown=40,Key="C"},
 {id="SentinelArea",name="범위 공격",star=4,Cooldown=10,Radius=12,MaxTargets=3,Multiplier=.5,Classes={"Normal"},PROVISIONAL="area radius"}},
 Nova={
 {id="NovaTracking",name="정밀 추적",star=1,RangeBonus=20,SearchSpeedBonus=.3},
 {id="NovaPlasma",name="플라즈마 확산",star=2,Cooldown=12,Radius=12,MaxTargets=3,Multiplier=.6,Classes={"Normal"}},
 {id="NovaNetwork",name="전술 네트워크",star=3,Duration=4,PROVISIONAL="shared target lifetime"},
 {id="NovaWeakness",name="약점 분석",star=4,DamageBonus=.2,Duration=4,Cooldown=20},
 {id="NovaSupernova",name="초신성 포격",star=5,Manual=true,Cooldown=120,NormalMaxDamage=2200,BossMultiplier=20,Radius=12,MaxTargets=3,SecondaryMultiplier=.25,
 Key="V",ChargeTime=.35,Classes={"Normal","Elite","Boss"},SecondaryClasses={"Normal"},PROVISIONAL="normal damage scales by base growth/max growth; radius/charge"}}
 },
 ShieldStack=false
}