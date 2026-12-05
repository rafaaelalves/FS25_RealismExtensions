dofile("scripts/terrain/TerrainGeometryJournal.lua")
dofile("scripts/terrain/TerrainQuantizedHeightBudget.lua")
dofile("scripts/terrain/TerrainAbsoluteHeightPlanner.lua")
dofile("scripts/terrain/TerrainCareerMainAdmission.lua")
local A=RealismExtensionsTerrainCareerMainAdmission
local J=RealismExtensionsTerrainGeometryJournal
local P=RealismExtensionsTerrainAbsoluteHeightPlanner
local j=J.new(42,{unitM=1,sample=function()return 100 end})
local p=assert(P.new({unitM=1}))
local rt={geometryJournal=j,absoluteShadow=p}
g_server={}
g_currentMission={terrainRootNode=42,missionInfo={isValid=true,mapId="test"},time=0}
RealismExtensionsConfig={modules={TerrainDeformation=true,TerrainPermanentActuator="SHADOW"}}
local searching=false
RealismExtensionsTerrainRegionalSession={isSearching=function()return searching end}
p:noteRegion(0,0,true);p:noteRegion(30,30,true)
assert(A.update(rt,false)==nil and #p.regionalQueue==2)
local s=assert(A.update(rt,true))
assert(s.regions==1 and #p.regionalQueue==1 and s.lastAdmission.state=="FRESH_MODEL_REGION")
assert(A.update(rt,true)==s and #p.regionalQueue==1)
searching=true;g_currentMission.time=5000
assert(A.update(rt,true).state=="PAUSED" and #p.regionalQueue==1)
searching=false
j.observations["30:30"]={owned=false,x=30,z=30}
assert(A.update(rt,true).lastAdmission.state=="BLOCKED")
assert(not j.quarantined and #p.regionalQueue==0)
assert(A.inspectRegion(j,100,100,5000).state=="FRESH_MODEL_REGION")
g_currentMission={terrainRootNode=42,missionInfo={isValid=true,mapId="new"},time=0}
assert(A.update(rt,true)~=s)
g_currentMission.missionInfo.isMultiplayer=true
assert(A.update(rt,true)==nil and A.current==nil)
g_currentMission.missionInfo.isMultiplayer=false
g_currentMission.missionDynamicInfo={isMultiplayer=true}
assert(A.update(rt,true)==nil and A.current==nil)
g_server=nil;assert(A.update(rt,true)==nil and A.current==nil)
print("terrain_career_main_admission_harness: OK")
