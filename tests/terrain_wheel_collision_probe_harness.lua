-- Pure-GIANTS-mock collision probe: no native edit, no fine-mesh claim.
dofile("scripts/terrain/TerrainWheelCollisionProbe.lua")
local P=RealismExtensionsTerrainWheelCollisionProbe
local mode="LOCAL"
local origin={100,50,100}
local reprOrigin={100,50,100}
local contactObject=999
local calls=0
local terrainCalls=0
g_server={}
getWorldTranslation=function(node)
    assert(node==101 or node==102)
    if node==102 then
        return reprOrigin[1],reprOrigin[2],reprOrigin[3]
    end
    return origin[1],origin[2],origin[3]
end
localToWorld=function(node,x,y,z)
    assert(node==101)
    return origin[1]+x,origin[2]+y,origin[3]+z
end
getWheelShapeContactPoint=function(node,shape)
    calls=calls+1
    assert(node==101 and shape==7)
    if mode=="NO_CONTACT" then return nil end
    if mode=="WORLD" then return 100,49.45,100,0.01 end
    if mode=="NONFINITE" then return 0,0/0,0 end
    if mode=="OFFSET" then return 4,-0.55,0,0.01 end
    return 0,-0.55,0,0.01
end
getWheelShapeContactObject=function(node,shape)
    assert(node==101 and shape==7)
    return contactObject,0
end
getTerrainHeightAtWorldPos=function(terrain,x,y,z)
    terrainCalls=terrainCalls+1
    assert(terrain==999 and y==0)
    assert((math.abs(x-100)<0.001 or math.abs(x-104)<0.001)
        and math.abs(z-100)<0.001)
    return 49.5
end
local vehicle={isServer=true,isAddedToPhysics=true}
local wheel={node=101,repr=102,physics={wheelShape=7,displacementScale=0.75}}
local s,why=P.sampleWheel(vehicle,wheel,999)
assert(s and not why)
assert(s.state=="TERRAIN_CONTACT_OBSERVED")
assert(s.terrainContact==true and s.frame=="LOCAL_INFERRED")
assert(math.abs(s.contact.y-49.45)<0.00001)
assert(math.abs(s.contactMinusMainM+0.05)<0.00001)
assert(s.skinWidthM==0.01 and s.physicsScale==0.75)
assert(s.authorizesTerrainWrite==false and s.provesFineSurfaceHeight==false)
assert(s.provesCollisionAgreement==false)
mode="WORLD"
s=P.sampleWheel(vehicle,wheel,999)
assert(s.frame=="WORLD_INFERRED")
assert(math.abs(s.contactMinusMainM+0.05)<0.00001)
-- Critical regression: the physics parent stays near vehicle center while
-- the actual tire representation is 4m away. Old 3m root-envelope rejected
-- a physically valid local-space contact; new repr anchor accepts it.
mode="OFFSET"
reprOrigin={104,49.50,100}
s=P.sampleWheel(vehicle,wheel,999)
assert(s~=nil and s.state=="TERRAIN_CONTACT_OBSERVED")
assert(s.frame=="LOCAL_INFERRED" and math.abs(s.contact.x-104)<0.001)
mode="LOCAL"
reprOrigin={100,50,100}
contactObject=1000
local oldHeightCalls=terrainCalls
s=P.sampleWheel(vehicle,wheel,999)
assert(s.state=="NON_TERRAIN_CONTACT")
assert(s.terrainContact==false and s.contactMinusMainM==nil)
assert(terrainCalls==oldHeightCalls)
contactObject=999
mode="NO_CONTACT"
s=P.sampleWheel(vehicle,wheel,999)
assert(s.state=="NO_CONTACT" and s.terrainContact==false)
mode="NONFINITE"
assert(select(1,P.sampleWheel(vehicle,wheel,999))==nil)
mode="LOCAL"
origin={0,0,0}
reprOrigin={0,0,0}
s=P.sampleWheel(vehicle,wheel,999)
assert(s.state=="CONTACT_FRAME_UNVERIFIED")
assert(s.reason=="FRAME_AMBIGUOUS")
assert(s.contactMinusMainM==nil)
origin={100,50,100}
reprOrigin={100,50,100}
local oldRepr=wheel.repr
wheel.repr=nil
s=P.sampleWheel(vehicle,wheel,999)
assert(s.state=="CONTACT_FRAME_UNVERIFIED"
    and s.reason=="WHEEL_REPR_UNAVAILABLE")
wheel.repr=oldRepr
vehicle.isServer=false
assert(select(1,P.sampleWheel(vehicle,wheel,999))==nil)
vehicle.isServer=true
vehicle.isAddedToPhysics=false
assert(select(1,P.sampleWheel(vehicle,wheel,999))==nil)
vehicle.isAddedToPhysics=true
local bad={node=0,physics={wheelShape=7}}
assert(select(1,P.sampleWheel(vehicle,bad,999))==nil)
-- One-shot bounded vehicle scan, never 250ms per-wheel logging.
-- In live FS25 loaded vehicles are owned by mission.vehicleSystem.
-- The old mission.vehicles-only lookup caused a real runtime refusal.
local mission={
    terrainRootNode=999,
    vehicleSystem={vehicles={vehicle}},
    vehicles={} -- force preference for the authoritative FS25 list
}
vehicle.spec_wheels={wheels={wheel}}
local scan=assert(P.scanMark(mission,100,100,{radiusM=3}))
assert(scan.state=="READ_ONLY" and #scan.results==1)
assert(scan.vehicleSource=="VEHICLE_SYSTEM")
assert(scan.results[1].wheelIndex==1)
assert(scan.provesFineSurfaceHeight==false)
assert(scan.authorizesTerrainWrite==false)
assert(scan.truncated==false)
assert(scan.states.TERRAIN_CONTACT_OBSERVED==1
    and scan.states.TERRAIN_CONTACT_OUTSIDE_MARK==0)
assert(scan.nearestWheelReprM==0 and scan.nearestTerrainContactM==0)
scan=P.scanMark(mission,110,100,{radiusM=1})
assert(#scan.results==0)
assert(scan.states.TERRAIN_CONTACT_OBSERVED==1
    and scan.states.TERRAIN_CONTACT_OUTSIDE_MARK==1)
assert(math.abs(scan.nearestWheelReprM-10)<0.0001)
assert(math.abs(scan.nearestTerrainContactM-10)<0.0001)
mode="NO_CONTACT"
scan=assert(P.scanMark(mission,100,100))
assert(scan.states.NO_CONTACT==1 and scan.unclassified==0)
mode="LOCAL"
contactObject=1000
scan=assert(P.scanMark(mission,100,100))
assert(scan.states.NON_TERRAIN_CONTACT==1 and scan.unclassified==0)
contactObject=999
local legacy=assert(P.scanMark({terrainRootNode=999,vehicles={vehicle}},100,100))
assert(legacy.vehicleSource=="LEGACY_MISSION")
assert(#legacy.results==1)
local blocked,reason=P.scanMark({terrainRootNode=999},100,100)
assert(blocked==nil and reason=="VEHICLE_SYSTEM_LIST_UNAVAILABLE")
local old=getWheelShapeContactPoint
getWheelShapeContactPoint=nil
assert(select(1,P.sampleWheel(vehicle,wheel,999))==nil)
getWheelShapeContactPoint=old
g_currentMission=mission
RealismExtensionsTerrainGeometryProbe={position={x=100,z=100}}
local result,line=P.consoleAtMarkedArea()
assert(result==true and line:find("READ ONLY",1,true))
assert(line:find("Contact point coordinate frame inferred",1,true))
assert(line:find("nearestWheelReprM=0.00",1,true))
assert(line:find("terrainTotal=1",1,true))
assert(calls>0)
-- Fixed-point physics-ray readback can distinguish a stale collision
-- surface even when the MAIN sampler shows the new depression.
CollisionFlag={TERRAIN=16}
local mainY,rayY=152.5525360107421875,152.5525360107421875
local q=0.0038909912109375
local rayMode="OK"
local rayCalls=0
getTerrainHeightAtWorldPos=function(node,x,y,z)
    assert(node==999 and y==0)
    return x==100 and z==100 and mainY or 152.5525360107421875
end
raycastClosest=function(x,y,z,dx,dy,dz,len,callback,object,mask)
    rayCalls=rayCalls+1
    assert(dx==0 and dy==-1 and dz==0 and len==6 and mask==16)
    if rayMode=="MISS" then return 0 end
    local hy=x==100 and z==100 and rayY or 152.5525360107421875
    if rayMode=="UNSTABLE" then hy=hy+(rayCalls%2)*0.001 end
    local node=rayMode=="FOREIGN" and 1000 or 999
    object[callback](object,node,x,hy,z,y-hy,0,1,0,0,7,true)
    if rayMode=="DRIFT" then mainY=mainY+0.001 end
    return 1
end
local baseline=assert(P.scanMainRay(mission,100.11,100.12,1))
assert(baseline.valid==9 and rayCalls==27 and baseline.points[5].residualM==0)
mainY=mainY-q
local stale=assert(P.scanMainRay(mission,100,100,1))
assert(stale.valid==9 and stale.points[5].residualM==q)
rayY=mainY
local moved=assert(P.scanMainRay(mission,100,100,1))
assert(moved.valid==9 and moved.points[5].residualM==0)
assert(not moved.provesWheelCollision and not moved.authorizesTerrainWrite)
for _,m in ipairs({"MISS","FOREIGN","UNSTABLE"}) do
    rayMode=m
    local rejected=assert(P.scanMainRay(mission,100,100,1))
    assert(rejected.state=="INCOMPLETE" and rejected.valid==0,m)
end
rayMode="DRIFT"
local drifted=assert(P.scanMainRay(mission,100,100,1))
assert(drifted.points[5].reason=="MAIN_CHANGED_DURING_RAYS")
rayMode="OK";mainY=rayY
RealismExtensionsTerrainRuntime={geometryJournal={terrain=999,unitM=1}}
local rayOk,rayLog=P.consoleMainRay("afterDown")
assert(rayOk and rayLog:find("valid=9/9",1,true)
    and rayLog:find("NOT_WHEEL_OR_FINE_PROOF",1,true))
assert(P.scanMainRay(mission,100,100,0)==nil)
assert(P.scanMainRay({},100,100,1)==nil)
-- Temporal read-only monitor: same-frame agreement is not sufficient.
mission.missionInfo={isValid=true,mapId="map",savegameDirectory="/copy"}
RealismExtensionsConfig={modules={TerrainControlledWriteTrial=true,TerrainPermanentActuator="SHADOW"}}
local original=152.5525360107421875
local function setupLag(up,immediateMatch)
    P.resetLag()
    mission.time=10000
    mainY=up and original-q or original
    rayY=mainY;rayMode="OK"
    local before=assert(P.scanMainRay(mission,100,100,1))
    local w={x=100,z=100,unitM=1,stage=up and "RECOVERY_UP" or "RECOVERY_DOWN",points={}}
    local expected=up and original or original-q
    for _,v in ipairs(before.points) do
        w.points[#w.points+1]={x=v.x,z=v.z,beforeY=v.mainY,
            afterY=v.x==100 and v.z==100 and expected or v.mainY}
    end
    mainY=expected
    if immediateMatch then rayY=mainY end
    local instant=assert(P.scanMainRay(mission,100,100,1))
    assert(P.startLag(w,before,instant))
    return w,before,instant
end
local function tick(elapsed)
    mission.time=10000+elapsed;P.updateLag()
end
local w,b,i=setupLag(false,false)
assert(P.lagStatus().lastMismatchMs==0)
local beforeCalls=rayCalls
tick(0);assert(rayCalls==beforeCalls)
tick(16);tick(32)
rayY=mainY
tick(48);tick(64);tick(80);tick(96);tick(112);tick(128)
assert(P.lagStatus().state=="OBSERVING")
tick(148);tick(180)
local s=P.lagStatus()
assert(s.state=="RAY_CONVERGED" and s.lastMismatchMs==32
    and s.firstAgreeMs==48 and s.confirmedMs==180 and not s.authorizesTerrainWrite)
beforeCalls=rayCalls;tick(1000);assert(rayCalls==beforeCalls)
setupLag(true,true)
tick(16);tick(32);assert(P.lagStatus().state=="OBSERVING")
tick(100);assert(P.lagStatus().state=="RAY_CONVERGED")
-- Interrupted agreement must restart the stability window.
setupLag(false,false);rayY=mainY;tick(16)
rayMode="MISS";tick(32)
assert(P.lagStatus().firstAgreeMs==nil)
rayMode="OK";tick(48);tick(98);tick(148)
assert(P.lagStatus().state=="RAY_CONVERGED" and P.lagStatus().firstAgreeMs==48)
setupLag(false,false);mainY=mainY-q;tick(16)
assert(P.lagStatus().reason=="MAIN_CHANGED")
setupLag(false,false);tick(16);tick(15)
assert(P.lagStatus().reason=="CLOCK_REWIND")
setupLag(false,false);mission.missionInfo.savegameDirectory="/other";tick(16)
assert(P.lagStatus().reason=="CONTEXT_CHANGED")
mission.missionInfo.savegameDirectory="/copy"
setupLag(false,false);tick(60001)
assert(P.lagStatus().state=="TIMEOUT")
setupLag(false,false)
for _,ms in ipairs({16,32,48,64,80,96,112,128,250,500,1000,2000,4000,8000,15000,30000,45000,60000}) do tick(ms) end
assert(P.lagStatus().state=="TIMEOUT" and P.lagStatus().samples<=32)
P.resetLag();assert(P.lagStatus().state=="IDLE")
-- Fixed pitch does not imply native cell access.
P.resetLag();mission.time=10000
local changedFine,changedMain=false,false
getTerrainHeightAtWorldPos=function(_,x,_,z)
    return original+(changedMain and x==100 and z==100 and -q or 0)
end
raycastClosest=function(x,y,z,dx,dy,dz,len,callback,object,mask)
    local v=original
    if changedFine and x==100.125 and z==100.125 then v=v-0.004 end
    if changedMain and x==100 and z==100 then v=v-q end
    object[callback](object,999,x,v,z,y-v,0,1,0,0,7,true)
    return 1
end
local clear=true
RealismExtensionsLoadedContactRegistry={overlapsCircle=function()return not clear end}
RealismExtensionsTerrainNativeQueueProbe={owner={},stats={submissions=0},pollIntegrity=function()return true end}
RealismExtensionsTerrainNativeSpatialProbe={owner={},stats={directSubmissions=0,queueSubmissions=0},checkIntegrity=function()return true end}
local grid=assert(P.scanFineGrid(mission,100,100,1))
assert(#grid.points==81 and #grid.control==9 and not grid.provesFineSurfaceHeight)
clear=false;assert(not P.beginFine(100,100));clear=true
assert(P.beginFine(100,100))
origin={100,153.1025360107421875,100};reprOrigin=origin
mode="LOCAL";contactObject=999
mission.time=10200;P.observeFineWheel(vehicle,wheel)
changedFine=true;clear=false
assert(not P.finishFine())
clear=true;mission.time=11000
local good,result=P.finishFine()
assert(good and result:find("SUB_MAIN_RAY_CHANGE_CANDIDATE",1,true)
    and result:find("changed=1",1,true))
changedFine=false;assert(P.beginFine(100,100))
mission.time=11200;P.observeFineWheel(vehicle,wheel)
changedMain=true
good,result=P.finishFine()
assert(good and result:find("MAIN_CHANGED_MIXED_SURFACE",1,true))
changedMain=false;assert(P.beginFine(100,100))
mission.time=11400;P.observeFineWheel(vehicle,wheel)
RealismExtensionsTerrainNativeQueueProbe.stats.submissions=1
changedFine=true
good,result=P.finishFine()
assert(good and result:find("state=INCONCLUSIVE",1,true))
changedFine=false;assert(P.beginFine(100,100))
mission.time=11400+180001;P.updateFine();assert(not P.finishFine())
P.resetFine()
-- Automatic acquisition from measured wheel context, not the player's
-- presumed tire path. Select an untouched ahead patch then require
-- actual same-wheel native contact and context passage before finish.
mission.time=20000
changedFine=false;changedMain=false
clear=true
assert(P.armFineAuto(98,100))
assert(not P.armFineAuto(98,100))
origin={97,153.1025360107421875,100};reprOrigin=origin
P.observeFineWheel(vehicle,wheel,97,100)
mission.time=20250
origin={97.5,153.1025360107421875,100};reprOrigin=origin
P.observeFineWheel(vehicle,wheel,97.5,100) -- baseline at 100:100
mission.time=21500
origin={100,153.1025360107421875,100};reprOrigin=origin
P.observeFineWheel(vehicle,wheel,100,100)
changedFine=true
mission.time=22501;clear=false;P.updateFine()
mission.time=24000;clear=true
-- Auto finish reports a candidate; capture only diagnostic text.
local logs={}
local oldPrint=print
print=function(line) logs[#logs+1]=line end
P.updateFine()
print=oldPrint
assert(table.concat(logs,"\n"):find("SUB_MAIN_RAY_CHANGE_CANDIDATE",1,true))
assert(table.concat(logs,"\n"):find("contextHits=1",1,true))
assert(not P.finishFine())
P.resetFine()
assert(P.armFineAuto(98,100))
mission.time=84001;P.updateFine()
assert(P.armFineAuto(98,100));P.resetFine()
print("terrain_wheel_collision_probe_harness: OK")

-- The read-only diagnostic keeps MAIN and FINE separate even when they
-- agree or only the control hits. Nothing here authorizes a write.
do
    local queryMode, calls = "OK", {}
    local delayed
    local function query(x,y,z,dx,dy,dz,len,cb,obj,mask)
        assert(x==262.3125 and z==377.3125 and dy==-1 and len==6)
        calls[#calls+1]=mask
        local fine=mask==32
        if fine and queryMode=="MISS" then return 0 end
        if fine and queryMode=="ERROR" then error("mock") end
        if fine and queryMode=="EMPTY" then return nil end
        local hy=fine and 151.35 or 151.37
        local node=fine and queryMode=="OTHER" and 1000 or 999
        local function hit()
            obj[cb](obj,node,x,hy,z,y-hy,0,fine and queryMode=="BAD" and -1 or 1,0,0,7,true)
        end
        if fine and queryMode=="DEFER" then delayed=hit;return 1 end
        if fine and delayed then delayed();delayed=nil end
        hit()
        if fine and queryMode=="DOUBLE" then hit() end
        if fine and queryMode=="VOID" then return nil end
        return 1
    end
    local function report()
        calls={}
        return P.diagnoseRayPair(999,262.3125,377.3125,151.37)
    end
    raycastClosest=query
    CollisionFlag={TERRAIN=16}
    assert(report():find("fineRay=MASK_MISSING",1,true) and #calls==1)
    CollisionFlag.TERRAIN_DISPLACEMENT=16
    assert(report():find("fineRay=MASK_EQUALS_MAIN",1,true) and #calls==1)
    CollisionFlag.TERRAIN_DISPLACEMENT=48
    assert(report():find("fineRay=MASK_OVERLAPS_MAIN",1,true) and #calls==1)
    assert(not P.sampleDisplacementRay(999,262.3125,377.3125,151.37) and #calls==1,
        "witness accepted a combined MAIN/FINE mask")
    CollisionFlag.TERRAIN_DISPLACEMENT=-1
    assert(report():find("fineRay=MASK_INVALID",1,true) and #calls==1)
    CollisionFlag.TERRAIN_DISPLACEMENT=32
    raycastClosest=nil
    assert(report():find("fineRay=API_MISSING",1,true) and #calls==0)
    raycastClosest=query
    for mode,reason in pairs({MISS="NO_HIT",ERROR="RAY_QUERY_FAILED",OTHER="RAY_NOT_TERRAIN_ROOT",
        BAD="RAY_GEOMETRY_INVALID",DOUBLE="RAY_NOT_SINGLE_HIT",EMPTY="NO_RETURN",VOID="NO_COUNT_WITH_HIT"}) do
        queryMode=mode
        local line=report()
        assert(line:find("mainRay=OK",1,true) and line:find("mainY=151.3700000",1,true))
        assert(line:find("fineRay="..reason,1,true) and line:find("fineY=NA",1,true),line)
        assert(#calls==2 and calls[1]==16 and calls[2]==32)
        assert(not P.sampleDisplacementRay(999,262.3125,377.3125,151.37))
    end
    queryMode="DEFER"
    assert(report():find("fineRay=RAY_NOT_SINGLE_HIT",1,true) and delayed)
    queryMode="OK"
    local line=report()
    assert(not delayed)
    assert(line:find("fineRay=OK",1,true) and line:find("fineY=151.3500000",1,true))
    assert(line:find("fineMask=32",1,true) and line:find("fineCount=1 fineHits=1",1,true))
    assert(#calls==2)
    CollisionFlag.TERRAIN=nil
    assert(report():find("fineRay=MAIN_MASK_UNVERIFIED",1,true) and #calls==0)
    assert(not P.sampleDisplacementRay(999,262.3125,377.3125,151.37) and #calls==0)
end
print("FINE ray diagnostics: exclusive masks, callback evidence and strict geometry OK")
