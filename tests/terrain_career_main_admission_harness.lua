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

-- Independent scheduler: hints are never authority, alternating lanes
-- prevent repeated paid ruts or a flood of new demand monopolizing review.
do
    local q=A.newRegionalScheduler()
    assert(q:offer(1,1,"SAVED",0))
    assert(q:offer(4,1,"LIVE",0))
    assert(q:offer(7,1,"LIVE",0))
    local e=q:pick(0);assert(e.key=="1:1")
    assert(q:review(e,{state="BLOCKED",reason="CONTACT"},nil,0))
    assert(q:offer(1,1,"SAVED",1) and e.dueMs==30000)
    e=q:pick(1);assert(e.key=="4:1")
    q:review(e,{state="FRESH_MODEL_REGION"},{broad=1},1)
    e=q:pick(2);assert(e.key=="7:1")
    q:review(e,{state="FRESH_MODEL_REGION"},{broad=0,insufficientBroad=0,fineOnly=0},2)
    assert(q.count==2 and not q:pick(3))
    e=q:pick(30000);assert(e.key=="1:1")
    q:review(e,{state="RECOVERY_REFERENCE_READY"},nil,30000)
    e=q:pick(30001);assert(e.key=="4:1")
    q:review(e,{state="COMPLETED_REFERENCES_ONLY"},nil,30001)
    assert(q.count==1)
    q:prune(120001);assert(q.count==0 and q.stats.expired==1)
    for i=1,A.REGION_LANE_CAP do assert(q:offer(i,1,"LIVE",120002)) end
    assert(not q:offer(1000,1,"LIVE",120002))
    for i=1,A.REGION_HINT_CAP-A.REGION_LANE_CAP do assert(q:offer(100+i,1,"SAVED",120002)) end
    assert(not q:offer(1000,1,"SAVED",120002) and q.count==A.REGION_HINT_CAP)
    assert(q.stats.full==2)
    local reviewed=q:pick(120003)
    assert(reviewed.lane=="SAVED")
    q:review(reviewed,{state="RECOVERY_REFERENCE_READY"},nil,120003)
    assert(q:offer(1000,1,"SAVED",120004) and q.count==A.REGION_HINT_CAP)
    assert(not q.entries[reviewed.key] and q.stats.replaced==1)
    q:prune(240004);assert(q.count==0)
end

-- In the runtime adapter, a previously inspected region must be
-- projected and checked again after work/foreign edits, never promoted
-- from a stored report. Explicit COPY tests remain in regional pilot.
dofile("scripts/terrain/TerrainMainFootprintGate.lua")
g_server={}
g_currentMission={terrainRootNode=42,missionInfo={isValid=true,mapId="multi"},time=0}
local j2=J.new(42,{unitM=1,sample=function()return 100 end})
local p2=assert(P.new({unitM=1}))
local rt2={geometryJournal=j2,absoluteShadow=p2}
local e={available=true,supportWidthM=0.85,footprintLengthM=0.30,
    dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
for i=1,5 do
    assert(p2:observe("x"..i,1+(i-3)*0.2,1,0.02,0,nil,e))
    assert(p2:observe("y"..i,31+(i-3)*0.2,31,0.02,0,nil,e))
end
local a=assert(A.update(rt2,true))
assert(a.lastAdmission.state=="FRESH_MODEL_REGION" and a.lastReport.broad>0)
local first=a.lastAdmission.region
assert(a.scheduler.count==1)
g_currentMission.time=5000
A.update(rt2,true)
assert(a.lastAdmission.region~=first and a.scheduler.count==2)
-- Work invalidates all virtual demand at the first region before revisit.
assert(p2:onWorkedArea({xs=-1,zs=-1,ux=4,uz=0,vx=0,vz=4})==5)
g_currentMission.time=15000;A.update(rt2,true)
assert(a.lastAdmission.region==first and a.lastReport.broad==0 and a.scheduler.count==1)
assert(j2.observationCount==0 and j2.pendingCount==0 and rt2.absoluteHeightBudget==nil)
g_currentMission.time=1000;assert(A.update(rt2,true)==nil and A.current==nil)
g_server=nil
print("multi-region no-write roster, fair review, cooldown, expiry and fresh invalidation: OK")

-- Adapter test: verify identity/authorization and once-per-mission semantics
-- separately from the existing real multi-deep coordinator harnesses.
do
    local arm,scope=A.armCopy,A.makeLocalScope
    local calls=0
    A.armCopy=function(runtime,loaded,q,confirmation,localOnly,fixture,multi,deep)
        calls=calls+1
        assert(runtime==rt2 and loaded and q==0.004 and confirmation=="COPY")
        assert(localOnly and not fixture and multi and deep)
        return true,"armed"
    end
    A.makeLocalScope=function()return {} end
    local cfg={enabled=false,confirmation="COPY",mapId="multi",savegameDirectory="clone",quantumM=0.004}
    RealismExtensionsConfig.terrainCareerPlaytest=cfg
    g_server={};g_currentMission.missionInfo.savegameDirectory="clone"
    j2.paidPairVerified=true
    assert(not A.tryConfiguredCopy(rt2,true) and calls==0)
    cfg.enabled=true;cfg.confirmation="";assert(not A.tryConfiguredCopy(rt2,true))
    cfg.confirmation="COPY";cfg.savegameDirectory="original";assert(not A.tryConfiguredCopy(rt2,true))
    cfg.savegameDirectory="clone";g_currentMission.missionInfo.isMultiplayer=true
    assert(not A.tryConfiguredCopy(rt2,true))
    g_currentMission.missionInfo.isMultiplayer=false
    assert(not A.tryConfiguredCopy(rt2,false))
    assert(A.tryConfiguredCopy(rt2,true) and calls==1)
    g_currentMission.time=g_currentMission.time+10000
    A.reset()
    assert(not A.tryConfiguredCopy(rt2,true) and calls==1)
    g_currentMission={terrainRootNode=42,missionInfo={isValid=true,mapId="multi",savegameDirectory="clone"},time=0}
    assert(A.tryConfiguredCopy(rt2,true) and calls==2)
    A.armCopy,A.makeLocalScope=arm,scope
    RealismExtensionsConfig.terrainCareerPlaytest=nil
    g_server=nil
end
print("configured copy opt-in, exact identity and once per mission: OK")

-- Save callback staging is not promotion. Only the exact pair read back
-- from the authorized source can unlock fresh admission; cancel is final.
do
    local arm,scope=A.armCopy,A.makeLocalScope
    local calls=0
    A.armCopy=function()calls=calls+1;return true,"armed" end
    A.makeLocalScope=function()return {} end
    g_server={};g_currentMission={terrainRootNode=42,missionInfo={isValid=true,mapId="multi",savegameDirectory="clone"},time=0}
    assert(A.authorizePlaytest(0.004,"COPY"))
    assert(A.tryConfiguredCopy(rt2,true) and calls==1)
    local state=A.configuredCopy
    state.pendingSave={mission=g_currentMission}
    A.afterSave(true,"pair2")
    local result={pairStatus="MATCHED",reason="pair1"}
    RealismExtensionsTerrainPersistence={assessSaveState=function()return result end}
    g_currentMission.time=5000;assert(not A.tryConfiguredCopy(rt2,true) and calls==1)
    result.reason="pair2"
    g_currentMission.time=10000;assert(A.tryConfiguredCopy(rt2,true) and calls==2)
    assert(not state.pendingSave)
    state.pendingSave={mission=g_currentMission}
    A.afterSave(false,nil)
    g_currentMission.time=20000;assert(not A.tryConfiguredCopy(rt2,true) and state.cancelled)
    A.cancelPlaytest();assert(not A.playtestPending())
    -- A missing promotion must not parse full paired XML indefinitely.
    assert(A.authorizePlaytest(0.004,"COPY"))
    assert(A.tryConfiguredCopy(rt2,true) and calls==3)
    state=A.configuredCopy;state.pendingSave={mission=g_currentMission,polls=0}
    A.afterSave(true,"pair3")
    for i=1,12 do
        g_currentMission.time=g_currentMission.time+5000
        assert(not A.tryConfiguredCopy(rt2,true))
    end
    assert(state.cancelled and not state.pendingSave and calls==3)
    A.cancelPlaytest()
    A.armCopy,A.makeLocalScope=arm,scope
    RealismExtensionsTerrainPersistence=nil;g_server=nil
end
print("playtest save promotion and cancellation: OK")

-- Clean save interruption: a parked observer plus a leased pilot
-- that has not attempted its next native write may rearm after promotion.
do
    local parked={state="WAIT_WORK"}
    local p={state="SETTLING",sequence={state="READY",attempts=0,verified=0,settled=0}}
    local entry={pilot=p}
    local c={j={observationCount=3},expectedCount=3,entries={{pilot=parked},entry},
        lease=entry,valid=function(_,save)return save==true end,idleJournal=function()return true end}
    assert(not A.cleanHandoff(c,true) and A.cleanSaveBoundary(c))
    p.sequence.attempts=1;assert(not A.cleanSaveBoundary(c));p.sequence.attempts=0
    p.unsettledFootprint={};assert(not A.cleanSaveBoundary(c));p.unsettledFootprint=nil
    c.j.observationCount=4;assert(not A.cleanSaveBoundary(c));c.j.observationCount=3
    p.sequence.state="WAIT_COLLISION";assert(not A.cleanSaveBoundary(c));p.sequence.state="READY"
    parked.sequence={};assert(not A.cleanSaveBoundary(c));parked.sequence=nil
    assert(A.cleanSaveBoundary(c))
    c.lease=nil;p.sequence=nil;p.state="WAIT_WORK";assert(A.cleanSaveBoundary(c))
    assert(A.validationStatus(nil):find("automaticWrite=false",1,true))
end
print("integrated validation status and clean pre-set save boundary: OK")
