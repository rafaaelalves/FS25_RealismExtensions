dofile("scripts/terrain/TerrainFineDensityProbe.lua")
dofile("scripts/terrain/TerrainFineDensityObservation.lua")
local P,O=RealismExtensionsTerrainFineDensityProbe,RealismExtensionsTerrainFineDensityObservation
local m={terrainRootNode=7,terrainSize=16,time=0,missionInfo={isValid=true}}
g_currentMission=m;g_terrainNode=7;g_server={}
local v,w={},{}
g_localPlayer={getCurrentVehicle=function()return v end}
RealismExtensionsConfig={modules={TerrainControlledWriteTrial=true,TerrainPermanentActuator="SHADOW"}}
RealismExtensionsTerrainControlledWriteTrial={isSinglePlayer=function()return true end}
local q={owner={},stats={submissions=0},pollIntegrity=function()return true end}
local p={owner={},stats={directSubmissions=0,queueSubmissions=0},checkIntegrity=function()return true end}
RealismExtensionsTerrainNativeQueueProbe=q;RealismExtensionsTerrainNativeSpatialProbe=p
local blocked=false
RealismExtensionsLoadedContactRegistry={overlapsCircle=function()return blocked end}
local reads,rays,writes=0,0,0
local changed,mainShift,flagShift=false,false,false
local hitX,hitZ
local function at(x,z)return changed and math.abs(x-hitX)<.001 and math.abs(z-hitZ)<.001 end
getTerrainDataPlaneByName=function()return 9,1 end
getDensityMapSize=function()return 128 end
getTerrainDetailNumChannels=function()return 6 end
getDensityAtWorldPos=function(id,x,y,z)reads=reads+1;return at(x,z) and (flagShift and 20 or 84) or 96 end
DensityCoordType={POINT_POINT_POINT=1}
local areaX,areaZ
DensityMapModifier={new=function()return {setParallelogramWorldCoords=function(_,x,z,xw,zw,xh,zh)
        areaX,areaZ=(x+xw)/2,(z+zh)/2
    end,executeGet=function()return at(areaX,areaZ) and 20 or 32,1,1 end,
    executeSet=function()writes=writes+1;error("no write")end}end}
getTerrainHeightAtWorldPos=function(id,x,y,z)return 50+(mainShift and at(x,z) and .01 or 0)end
RealismExtensionsTerrainWheelCollisionProbe={sampleDisplacementRay=function(id,x,z,y)rays=rays+1;return {y=y-(at(x,z) and .025 or 0)}end,
    sampleWheel=function()return {state="TERRAIN_CONTACT_OBSERVED",contact={x=hitX,z=hitZ}}end}
local logs={}
local oldprint=print
print=function(s)logs[#logs+1]=s end
local detail,reader=P.inspect(m,7)
assert(detail:find("READ_MATCH",1,true) and reader)
assert(O.start(reader))
local c={worldX=-2,worldZ=0,grounded=true,soilContact=true,hardFrozen=false,physicalGroundWetness=.9}
O.observe(v,w,c,4);m.time=250;c.worldX=-1.75
O.observe(v,w,c,4)
local s=assert(O.active);assert(s.before and #s.before==25)
hitX,hitZ=s.x,s.z
assert(reads==28 and rays==25 and writes==0)
m.time=2000;c.worldX=hitX;c.worldZ=hitZ;changed=true
O.observe(v,w,c,4);assert(s.crossed)
m.time=4500;blocked=true;O.update();assert(not s.after)
blocked=false;O.update();assert(s.after and reads==53)
m.time=4800;O.update();assert(reads==53)
m.time=5000;O.update();assert(not O.active and reads==78 and rays==75 and writes==0)
assert(logs[#logs]:find("CODE_AND_DISPLACEMENT_RAY_CHANGE_CANDIDATE",1,true),logs[#logs])
assert(logs[#logs]:find("changed=1 flags=0 main=0",1,true))
local after=assert(O.capture(reader,s.ix,s.iz))
local stable=assert(O.capture(reader,s.ix,s.iz))
local result=assert(O.compare(s.before,after,stable))
assert(result.changed==1 and result.coincident==1 and result.unstable==0)
flagShift=true;stable=assert(O.capture(reader,s.ix,s.iz));result=assert(O.compare(s.before,after,stable));assert(result.unstable==1)
mainShift=true;after=assert(O.capture(reader,s.ix,s.iz));result=assert(O.compare(s.before,after,after));assert(result.flags==1 and result.main==1)
-- A missed first patch must not terminate the entire mission. The
-- second patch admits real native contact even when context is offset.
changed=false;mainShift=false;flagShift=false
assert(O.start(reader))
local function acquire()
    c.worldX=-2;c.worldZ=0
    O.observe(v,w,c,4);m.time=m.time+250;c.worldX=-1.75
    O.observe(v,w,c,4)
    return assert(O.active)
end
local r0=reads
local retryState=acquire();assert(retryState.before and retryState.patches==1)
m.time=m.time+45001;O.update()
assert(O.active==retryState and not retryState.before and retryState.patches==1)
assert(logs[#logs-1]:find("NATIVE_CONTACT_TIMEOUT",1,true))
retryState=acquire();assert(retryState.patches==2)
hitX,hitZ=retryState.x,retryState.z
m.time=m.time+1000;c.worldX=hitX+0.8;c.worldZ=hitZ;changed=true
O.observe(v,w,c,4);assert(retryState.crossed and retryState.contactProbes==1)
m.time=m.time+2500;O.update();assert(retryState.after)
m.time=m.time+500;O.update();assert(not O.active)
assert(reads-r0==100 and writes==0)
assert(logs[#logs]:find("CODE_AND_DISPLACEMENT_RAY_CHANGE_CANDIDATE",1,true))
-- Contact outside the measured patch must not count. The retry budget
-- terminates after three captured baselines, with no post reads.
changed=false;assert(O.start(reader))
r0=reads
for i=1,3 do
    retryState=acquire();assert(retryState.patches==i)
    hitX,hitZ=retryState.x+0.8,retryState.z
    c.worldX=retryState.x;c.worldZ=retryState.z;m.time=m.time+250
    O.observe(v,w,c,4)
    assert(not retryState.crossed and retryState.lastNative=="NATIVE_OUTSIDE_PATCH")
    m.time=m.time+45001;O.update()
    if i<3 then assert(O.active and not retryState.before) end
end
assert(not O.active and reads-r0==75 and writes==0)
assert(logs[#logs]:find("OBSERVATION_BUDGET_EXHAUSTED",1,true))
assert(O.start(reader))
RealismExtensionsTerrainCareerMainAdmission={copySession={}}
O.update();assert(not O.active)
assert(writes==0)
print=oldprint
print("fine density natural passage observation: OK")
