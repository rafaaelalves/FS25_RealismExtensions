-- A return to the same physical strip. Use the real XML codec, native
-- contact classification and observer, but an in-memory mission.
dofile("tests/terrain_xml_fixture.lua")
dofile("scripts/terrain/TerrainFineDensityObservation.lua")
dofile("scripts/terrain/TerrainWheelCollisionProbe.lua")
local W=dofile("scripts/terrain/TerrainFineDensityWitness.lua")
local O=RealismExtensionsTerrainFineDensityObservation
local info={isValid=true,mapId="fixture",savegameDirectory="copy"}
local m={missionInfo=info,terrainRootNode=7,terrainSize=16,time=0}
g_currentMission=m;g_server={};g_terrainNode=7
local pair="1"
RealismExtensionsTerrainPersistence={inspectSavePair=function()return "MATCHED",pair end}
RealismExtensionsConfig={modules={TerrainControlledWriteTrial=true,TerrainPermanentActuator="SHADOW"}}
RealismExtensionsTerrainControlledWriteTrial={isSinglePlayer=function()return true end}
RealismExtensionsTerrainNativeQueueProbe={owner={},stats={submissions=0},pollIntegrity=function()return true end}
RealismExtensionsTerrainNativeSpatialProbe={owner={},stats={directSubmissions=0,queueSubmissions=0},checkIntegrity=function()return true end}
RealismExtensionsLoadedContactRegistry={overlapsCircle=function()return false end}
local vehicle={isServer=true,isAddedToPhysics=true}
local wheel={node=1,repr=2,physics={wheelShape=3,displacementScale=.8}}
g_localPlayer={getCurrentVehicle=function()return vehicle end}
local x,z=1.0625,.0625
getWorldTranslation=function()return x,50.5,z end
localToWorld=function()return 50,100,50 end
getWheelShapeContactPoint=function()return x,49.986,z,.003 end
getWheelShapeContactObject=function()return 7 end
getTerrainHeightAtWorldPos=function()return 50 end
local raw,reads,writes=32,0,0
local reader={mission=m,terrain=7,resolution=128,size=16,step=.125}
function reader:read(ix,iz)
    reads=reads+1
    return ix==72 and iz==64 and raw or 32,(ix+.5)/8-8,(iz+.5)/8-8
end
function reader:writeLowSix()writes=writes+1;error("no writes")end
local function capture()return assert(O.capture(reader,72,64))end
assert(W.start(reader))
local b=capture()
raw=14
local first=capture()
assert(W.observe(reader,72,64,b,first,first,true))
assert(not W.observe(reader,72,64,b,first,first,true))
raw=8
local second=capture()
assert(not W.observe(reader,72,64,b,second,second,true),"disconnected baseline")
assert(not W.observe(reader,72,64,first,second,first,true),"unstable")
assert(not W.observe(reader,72,64,first,second,second,false),"mixed queue accepted")
first[2].main=50.01;second[2].main=50.01
assert(not W.observe(reader,72,64,first,second,second,true),"neighbor MAIN mismatch accepted")
first[2].main=50;second[2].main=50
assert(W.observe(reader,72,64,first,second,second,true),"settled second passage discarded")
assert(#W.active.patches==1)
local ok,n=W.save(info,pair)
assert(ok and n==1)
raw=14
assert(W.start(reader) and W.load(info))
local e=W.active.loaded[1]
assert(e.patch.cells[13].before==14 and e.patch.cells[13].after==8)
assert(e.result.lost==1 and #W.replayPlan()==0 and #W.replayPlan(true)==1)
assert(not W.ahead(reader,-1.75,1,1,0,2.5)) -- parallel but outside the strip
assert(not W.ahead(reader,-1.75,0,-1,0,2.5)) -- going away
local original=e.result
e.result={lost=1,mainChanged=0,rawCandidates={}}
assert(not W.ahead(reader,-1.75,0,1,0,2.5)) -- mixed original observation
e.result=original
info.mapId="other"
assert(not W.ahead(reader,-1.75,0,1,0,2.5))
info.mapId="fixture"
local drift=capture()
drift[2].main=50.01
assert(not W.matchApproach(e,drift) and #W.replayPlan(true)==0)
assert(W.start(reader) and W.load(info))
e=W.active.loaded[1]
-- Neither the current context nor its nominal 2.5 m projection is the
-- observed point. The native wheel contact must land in the saved cell.
local c={grounded=true,soilContact=true,hardFrozen=false,physicalGroundWetness=.9,worldX=-2,worldZ=0}
assert(O.start(reader))
local function move(ms,wx)
    m.time=ms;c.worldX=wx;O.observe(vehicle,wheel,c,4)
end
reads=0
move(0,-2);move(250,-1.75)
local state=assert(O.active)
assert(state.ix==72 and state.iz==64 and reads==25,"missed saved strip")
x=.8125 -- first touch inside the window, on an unchanged edge cell
move(1750,.8125)
assert(state.crossed and e.revisited and not state.revisit and reads==25)
x=1.0625
move(2000,1)
assert(state.revisit and reads==26,"edge contact hid the changed cell")
assert(not W.ahead(reader,-1.75,0,1,0,2.5))
move(2200,1);assert(reads==26,"repeated contact sampled twice")
assert(#W.replayPlan(true)==0,"old evidence reused after a native wheel crossing")
raw=6
local messages={}
local emit=print
print=function(s)messages[#messages+1]=s end
m.time=4700;O.update()
m.time=5200;O.update()
print=emit
local line=table.concat(messages,"\n")
assert(line:find("REVISIT cell=72:64 saved=8 loaded=14 before=14 contact=14 settled=6",1,true),line)
assert(line:find("contactMinusMainM=-0.014000",1,true))
assert(#W.active.patches==1 and W.active.patches[1].cells[13].after==6)
pair="2";ok,n=W.save(info,pair);assert(ok and n==1)
assert(W.start(reader) and W.load(info))
assert(W.active.loaded[1].result.retained==1 and #W.replayPlan()==0)
-- A code returning by itself after a loss is not a fresh observation.
raw=14;assert(W.start(reader) and W.load(info));raw=6
pair="3";ok,n=W.save(info,pair);assert(ok and n==0,"stale lost cell resurrected")
assert(writes==0)
print("FINE: continuous replacement, same-cell native revisit, no stale replay or writes: OK")
