return {
 PrototypeColors={Light=Color3.fromRGB(31,172,239),Medium=Color3.fromRGB(187,133,54),Tier3=Color3.fromRGB(94,210,130),Tier4=Color3.fromRGB(185,110,255),Tier5=Color3.fromRGB(255,100,100)},
 DefaultId="Light",MaxUpgrade=5,StatOrder={"Damage","Health","Interval","Speed"},
 UpgradeDelta={Damage=20,Health=50,Interval=-.1,Speed=1},
 Labels={Damage="공격력",Health="최대 체력",Interval="장전 간격",Speed="이동 속도"},
 EnabledIds={"Light","Medium","Tier3","Tier4","Tier5"},
 Definitions={
  Light={Id="Light",Tier=1,Name="Steel",Damage=100,Health=350,Interval=1.5,Speed=22,Cost=0,UpgradeCosts={60,110,160,210,260}},
  Medium={Id="Medium",Tier=2,Name="Bastion",Damage=180,Health=550,Interval=1.4,Speed=24,Cost=600,UpgradeCosts={60,110,160,210,260}},
  Tier3={Id="Tier3",Tier=3,Name="Rampage",Damage=260,Health=800,Interval=1.3,Speed=26,Cost=18000,UpgradeCosts={200,300,400,500,600},Enabled=true},
  Tier4={Id="Tier4",Tier=4,Name="Tyrant",Damage=350,Health=1100,Interval=1.2,Speed=28,Cost=75000,UpgradeCosts={600,900,1200,1500,1800},Enabled=true},
  Tier5={Id="Tier5",Tier=5,Name="Apocalypse",Damage=470,Health=1500,Interval=1.1,Speed=30,Cost=210000,UpgradeCosts={1500,2250,3000,3750,4500},Enabled=true},
 },
}