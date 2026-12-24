dofile("scripts/terrain/TerrainFineDensityProbe.lua")
dofile("scripts/terrain/TerrainFineDensityReplay.lua")
local P,R=RealismExtensionsTerrainFineDensityProbe,RealismExtensionsTerrainFineDensityReplay
local m={terrainRootNode=7,terrainSize=16,time=0,missionInfo={isValid=true,savegameDirectory="copy",mapId="map"}}
g_currentMission=m;g_server={};g_terrainNode=7
local raw,rayY=96,50
local noReceipt=false
local writes=0;local failFlag=false
getTerrainDataPlaneByName=function()return 9,1 end
getDensityMapSize=function()return 128 end
getTerrainDetailNumChannels=function()return 6 end
local function isTarget(x,z)return math.floor((x+8)/.125)==32 and math.floor((z+8)/.125)==32 end
getDensityAtWorldPos=function(_,x,_,z)return isTarget(x,z) and raw or 96 end
DensityCoordType={POINT_POINT_POINT=1}
local x,z
DensityMapModifier={new=function()return {
    setParallelogramWorldCoords=function(_,x1,z1,x2,z2,x3,z3)x=(x1+x2)/2;z=(z1+z3)/2 end,
    executeGet=function()return (isTarget(x,z) and raw or 96)%64,1,1 end,
    executeSet=function(_,v)assert(isTarget(x,z));writes=writes+1;raw=(failFlag and 0 or 64)+v
        if not noReceipt then return v,1,1 end
    end}end}
local detail,reader=P.inspect(m,7)
assert(reader and detail:find("READ_MATCH") and writes==0)
assert(not reader:writeLowSix(32,32,96,20));assert(writes==0)
local patch={ix=32,iz=32,cells={}}
for i=1,25 do patch.cells[i]={} end
local cell={index=13,ix=32,iz=32,expectedRaw=96,targetRaw=84,beforeRay=50,targetRay=49.975}
local s={reader=reader,loaded={{patch=patch}}}
RealismExtensionsTerrainFineDensityWitness={active=s,
    replayPlan=function()return {{ix=32,iz=32,cells={cell}}} end,
    comparePatch=function()return {candidates=raw==96 and {cell} or {},rawCandidates=raw==96 and {cell} or {}} end,
    readPatch=function()
        local rows={}
        for i=1,25 do rows[i]={raw=i==13 and raw or 96,main=50,ray=i==13 and rayY or 50} end
        return rows
    end}
local j={unitM=1,paidPairVerified=true,pendingCount=0,reservedObservationSlots=0,pendingByVertex={},recoveryProofs={}}
function j:quarantine()self.quarantined=true end
local rt={geometryJournal=j};RealismExtensionsTerrainRuntime=rt
local q={owner={},stats={submissions=0}}
local p={owner={},stats={directSubmissions=0,queueSubmissions=0}}
RealismExtensionsTerrainNativeQueueProbe=q;RealismExtensionsTerrainNativeSpatialProbe=p
RealismExtensionsTerrainPassTracker={started=0,getDiagnostics=function()return {}end}
RealismExtensionsTerrainControlledWriteTrial={enabled=function()return true end,isSinglePlayer=function()return true end}
RealismExtensionsTerrainAbsoluteSetterCalibration={}
local busy=false
RealismExtensionsTerrainCareerMainAdmission={active=function()return false end,copyActive=function()return false end,
    playtestPending=function()return false end,makeLocalScope=function()return {x=-4,z=-4}end,scopeAllows=function()return true end}
RealismExtensionsTerrainRegionalPreflight={runtimeContext=function()return {server=true,shadow=true,
    writerIdle=true,trialIdle=true,workIdle=true,observersIntact=function()return true end,
    contactClear=function()return not busy end}end}
-- A natural wheel crossing can retire the observation during the clear interval.
for _,rawOnly in ipairs({true,false}) do
    local entry=s.loaded[1]
    assert(R.arm("COPY",rawOnly))
    entry.revisited=true;m.time=500;R.update()
    assert(not R.active() and writes==0 and not rt.nativeDamageQuarantined)
    entry.revisited=nil;m.time=0;R.reset()
    assert(R.arm("COPY",rawOnly))
    s.loaded={};m.time=500;R.update()
    assert(not R.active() and writes==0 and not rt.nativeDamageQuarantined)
    s.loaded={entry};m.time=0;R.reset()
end
assert(not R.arm("NO"));assert(R.arm("COPY"));assert(writes==0)
m.time=499;R.update();assert(writes==0)
m.time=500;R.update();assert(writes==1 and raw==84 and R.active())
m.time=600;R.update();assert(R.active()) -- raw alone is NOT ray proof
rayY=49.975
for i=1,3 do m.time=600+i*100;R.update()end
assert(not R.active() and R.status()=="PASS_RAW_AND_DISPLACEMENT_RAY" and not rt.nativeDamageQuarantined)
assert(not R.arm("COPY"))
-- Independent copied mission fixture: guard violation BEFORE write.
R.reset();raw=96;rayY=50;m.time=1000
assert(R.arm("COPY"));busy=true;m.time=1500;R.update()
assert(not R.active() and writes==1 and not rt.nativeDamageQuarantined)
-- Wrong flag on write: fail closed, no retry.
R.reset();busy=false;failFlag=true;m.time=2000
assert(R.arm("COPY"));m.time=2500;R.update()
assert(writes==2 and not R.active() and rt.nativeDamageQuarantined)
assert(not R.arm("COPY"))
print("FINE isolated native replay: explicit cell, high flag, clear interval, independent ray settlement and fail-closed: OK")

-- Raw-only lane: no displacement ray is available, two exact writes,
-- with every neighboring cell and MAIN value unchanged.
R.reset();rt.nativeDamageQuarantined=nil;failFlag=false;raw=96;rayY=nil;m.time=3000
local readPatch=RealismExtensionsTerrainFineDensityWitness.readPatch
RealismExtensionsTerrainFineDensityWitness.readPatch=function()
    local rows=readPatch()
    for _,row in ipairs(rows) do row.ray=nil end
    return rows
end
assert(R.arm("COPY",true))
m.time=3500;R.update();assert(writes==3 and raw==84)
for i=1,3 do m.time=3500+i*100;R.update()end
assert(R.active() and R.status()=="RESTORE_SETTLING" and writes==4 and raw==96)
for i=1,3 do m.time=3800+i*100;R.update()end
assert(not R.active() and R.status()=="PASS_RAW_ROUNDTRIP_PHYSICAL_UNVERIFIED" and not rt.nativeDamageQuarantined)
assert(not R.arm("COPY",true))
-- Restoration is not attempted once an external observer changes.
R.reset();m.time=5000;assert(R.arm("COPY",true))
m.time=5500;R.update();assert(writes==5 and raw==84)
q.stats.submissions=1;m.time=5600;R.update()
assert(not R.active() and writes==5 and rt.nativeDamageQuarantined)
print("FINE raw-only round trip: exact inverse, no ray claim and fail-closed: OK")

-- A missing setter receipt never suffices for the physical replay command.
local function freshTrial(start)
    R.reset()
    rt.nativeDamageQuarantined=nil
    raw, writes, m.time, noReceipt = 96, 0, start, true
end
local rawPatch=RealismExtensionsTerrainFineDensityWitness.readPatch
RealismExtensionsTerrainFineDensityWitness.readPatch=readPatch
rayY=50
freshTrial(6000)
assert(R.arm("COPY",false))
m.time=6500;R.update()
assert(not R.active() and rt.nativeDamageQuarantined and writes==1)

-- A neighbor changes during settlement. Never issue a compensating write.
RealismExtensionsTerrainFineDensityWitness.readPatch=rawPatch
freshTrial(7000)
assert(R.arm("COPY",true))
m.time=7500;R.update()
assert(R.status()=="SETTLING" and writes==1 and raw==84)
local stablePatch=RealismExtensionsTerrainFineDensityWitness.readPatch
RealismExtensionsTerrainFineDensityWitness.readPatch=function()
    local rows=stablePatch()
    rows[1].raw=95
    return rows
end
m.time=7600;R.update()
assert(not R.active() and rt.nativeDamageQuarantined and writes==1)
assert(not R.arm("COPY",true))
RealismExtensionsTerrainFineDensityWitness.readPatch=stablePatch

-- After the inverse, a changed MAIN neighbor prevents a false success.
freshTrial(8000)
assert(R.arm("COPY",true))
for _,ms in ipairs({8500,8600,8700,8800}) do m.time=ms;R.update() end
assert(R.status()=="RESTORE_SETTLING" and writes==2 and raw==96)
RealismExtensionsTerrainFineDensityWitness.readPatch=function()
    local rows=stablePatch()
    rows[25].main=51
    return rows
end
m.time=8900;R.update()
assert(not R.active() and rt.nativeDamageQuarantined and j.quarantined and writes==2)
assert(not R.arm("COPY",true))
print("FINE no-receipt guard: physical replay denied, neighbor drift stops both phases: OK")

-- A missing neighbor in the first scan must not be masked by later, complete scans.
RealismExtensionsTerrainFineDensityWitness.readPatch=function()
    local rows=stablePatch()
    if writes==1 then rows[14]=nil end
    return rows
end
j.quarantined=nil
freshTrial(9000)
assert(R.arm("COPY",true))
m.time=9500;R.update()
assert(R.status()=="STOP INCOMPLETE_PATCH" and rt.nativeDamageQuarantined and writes==1)
assert(not R.arm("COPY",true))

-- Reuse the existing target samples. A moving ray is diagnostic only.
RealismExtensionsTerrainFineDensityWitness.readPatch=readPatch
local emit,trace=print,{}
print=function(message) trace[#trace+1]=message end
for i=1,2 do
    local start=10000*i
    RealismExtensionsTerrainFineDensityWitness.readPatch=i==1 and readPatch or rawPatch
    freshTrial(start)
    rayY=i==1 and 50 or nil
    assert(R.arm("COPY",true))
    m.time=start+500;R.update()
    rayY=i==1 and 49.975 or nil
    for _,ms in ipairs({600,700,800}) do m.time=start+ms;R.update() end
    rayY=i==1 and 50 or nil
    for _,ms in ipairs({900,1000,1100}) do m.time=start+ms;R.update() end
    assert(R.status()=="PASS_RAW_ROUNDTRIP_PHYSICAL_UNVERIFIED" and writes==2)
end
print=emit
local samples=table.concat(trace,"\n")
assert(samples:find("mainM=50.0000000 rayBeforeM=50.0000000 raySetM=49.9750000 rayRestoredM=50.0000000",1,true))
assert(samples:find("rayBeforeM=NA raySetM=NA rayRestoredM=NA",1,true))
print("FINE raw diagnostics: sampled heights and unavailable rays distinguished: OK")
