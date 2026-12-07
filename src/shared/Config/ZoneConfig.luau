local ZoneConfig={}
ZoneConfig.List={
 {id="Grassland",name="초원",z=-272,depth=320,recommended=100,income=20,hp=200,reward=20},
 {id="Desert",name="사막",z=-592,depth=320,recommended=250,income=50,hp=700,reward=70},
 {id="Snowfield",name="설원",z=-912,depth=320,recommended=600,income=130,hp=2000,reward=200},
 {id="Toxic",name="오염 지대",z=-1232,depth=320,recommended=1500,income=340,hp=6000,reward=600},
 {id="Volcano",name="화산",z=-1552,depth=320,recommended=3500,income=900,hp=18000,reward=1800},
}
ZoneConfig.ById={}
for _,zone in ipairs(ZoneConfig.List) do ZoneConfig.ById[zone.id]=zone end
function ZoneConfig.At(position)
 if math.abs(position.X)>190 then return end
 for _,zone in ipairs(ZoneConfig.List) do
  if math.abs(position.Z-zone.z)<=zone.depth*.5 then return zone end
 end
end
local D=require(script.Parent.DispatchConfig)
local E=require(script.Parent.EnemyConfig)
for _,z in ZoneConfig.List do
 z.income=D.Income[z.id] z.recommended=D.Recommended[z.id]
 z.hp=E.Normal[z.id].HP z.reward=E.Normal[z.id].Reward
end
return ZoneConfig