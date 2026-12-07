local C={}
C.Zones={Grassland=1,Desert=1.3,Snowfield=1.7,Toxic=2.2,Volcano=2.9}
C.ZoneOrder={"Grassland","Desert","Snowfield","Toxic","Volcano"}
C.ZoneNames={Grassland="초원",Desert="사막",Snowfield="설원",Toxic="오염 지대",Volcano="화산"}
C.Slots={"Head","Face","Shoulder","Neck","Back","Waist"}
C.SlotNames={Head="머리",Face="얼굴",Shoulder="어깨",Neck="목",Back="등",Waist="허리"}
C.Rarity={1,1.2,1.5,2,2.8,3.5}
C.Names={"일반","고급","희귀","영웅","전설","신화"}
C.Weights={55,25,12,6,1.7,.3} -- Legacy boss drops only; Phase 5 will migrate them.
C.FragmentCost=10 C.MaxFragmentCount=900000000000 C.DeleteLimit=100 C.RequestInterval=.15
C.Aliases={GuardianCrown="AttackCommander"}
C.TemplateAliases={AttackCommander="GuardianCrown"}
C.Labels={TankHealth="전차 HP",TankDamage="전차 공격력",TankSpeed="전차 이동속도",TankAttackSpeed="전차 공격속도",RobotDamage="로봇 공격력",RobotAttackSpeed="로봇 공격속도"}
C.Colors={Color3.fromRGB(185,200,210),Color3.fromRGB(95,225,140),Color3.fromRGB(80,175,255),Color3.fromRGB(185,110,255),Color3.fromRGB(255,204,66),Color3.fromRGB(255,92,140)}
C.VisualInterval=.5
C.Items={
 {id="CombatHelmet",name="전투 헬멧",slot="Head",bonus={TankHealth=.03}},
 {id="AttackCommander",name="공격 지휘관",slot="Head",bonus={TankDamage=.015}},
 {id="TacticalGoggles",name="전술 고글",slot="Face",bonus={TankDamage=.015}},
 {id="PrecisionSight",name="정밀 조준기",slot="Face",bonus={RobotDamage=.02}},
 {id="GuardEpaulet",name="강화 견장",slot="Shoulder",bonus={TankHealth=.03}},
 {id="CombatEpaulet",name="전투 견장",slot="Shoulder",bonus={TankDamage=.015}},
 {id="EnergyNecklace",name="에너지 목걸이",slot="Neck",bonus={TankAttackSpeed=.01}},
 {id="PowerNecklace",name="동력 목걸이",slot="Neck",bonus={RobotAttackSpeed=.01}},
 {id="MechanicalWings",name="기계 날개",slot="Back",bonus={TankSpeed=.02}},
 {id="CombatBackpack",name="전투 배낭",slot="Back",bonus={TankHealth=.03}},
 {id="RobotController",name="로봇 제어 장치",slot="Waist",bonus={RobotDamage=.02}},
 {id="TacticalBelt",name="전술 벨트",slot="Waist",bonus={TankAttackSpeed=.01}}
}
C.ById={} for _,item in C.Items do C.ById[item.id]=item end
return C