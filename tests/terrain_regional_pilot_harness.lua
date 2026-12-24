dofile("scripts/terrain/TerrainMainFootprintGate.lua")
dofile("scripts/terrain/TerrainAbsoluteHeightPlanner.lua")
dofile("scripts/terrain/TerrainMainHeightLatticeProbe.lua")
dofile("scripts/terrain/TerrainRegionalPreflight.lua")
dofile("scripts/terrain/TerrainGeometryJournal.lua")
dofile("scripts/terrain/TerrainQuantizedHeightBudget.lua")
dofile("scripts/terrain/TerrainAbsoluteVertexCandidate.lua")
dofile("scripts/terrain/TerrainMainSettledSequence.lua")
dofile("scripts/terrain/TerrainRegionalPilot.lua")
local P=RealismExtensionsTerrainRegionalPilot
local J=RealismExtensionsTerrainGeometryJournal
local q=255/65535
local measured=0.0038909912109375
local function fixture()
    local planner=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    local wide={available=true,supportWidthM=2,footprintLengthM=2,dirX=1,dirZ=0,pathContinuity=true}
    for x=-2,2 do for z=-2,2 do
        assert(planner:observe(x..":"..z,x*0.2,z*0.2,0.02,0,nil,wide))
    end end
    local heights,rays={},{}
    local calls=0
    local function k(x,z)return x..":"..z end
    local function original(x,z)return 120+(x+z*3)*q end
    local function y(x,z)return heights[k(x,z)] or original(x,z) end
    local live=J.new(999,{unitM=1,sample=y})
    local ctx={mapId="map-test",terrain=999,nowMs=0,server=true,shadow=true,
        writerIdle=true,trialIdle=true,workIdle=true,observersIntact=function()return true end,
        contactClear=function()return true end}
    local region=planner:regionalReport(live,{})
    local o={planner=planner,liveJournal=live,region=region,
        explicitResearchPermission=true,disposableSaveConfirmed=true,
        calibration={quantumM=q,unitM=1,terrain=999,mapId="map-test",evidenceId="mock-calibration"},
        verifyExclusive=function()return true end,getContext=function()return ctx end,
        writeHeight=function(x,z,target)
            calls=calls+1
            heights[k(x,z)]=original(x,z)+math.floor((target-original(x,z))/measured+0.5)*measured
            return true
        end,
        scanRay=function(x,z,u)
            local r={x=x,z=z,unitM=u,state="OBSERVED",valid=9,points={}}
            for dx=-1,1 do for dz=-1,1 do
                local a,b=x+dx,z+dz
                r.points[#r.points+1]={x=a,z=b,mainY=y(a,b),rayY=rays[k(a,b)] or original(a,b),spanM=0}
            end end
            return r
        end}
    local function sync()for id,v in pairs(heights) do rays[id]=v end end
    return o,ctx,sync,function()return calls end,heights
end
local o,ctx,sync,calls,heights=fixture()
local a,why=P.new(o)
assert(a,why)
local function update(t)ctx.nowMs=t;local ok,reason=a:update(t);assert(ok,reason) end
assert(a.limit==2 and calls()==0)
update(0);assert(calls()==0)
update(16);assert(calls()==1)
update(32);sync()
for _,t in ipairs({48,98,148,164}) do update(t) end
assert(a.settled==1 and calls()==1)
update(180);assert(calls()==1)
update(196);assert(calls()==2);sync()
for _,t in ipairs({212,262,312,328}) do update(t) end
assert(a.state=="READY_FOR_WORK" and a.settled==2 and calls()==2)
assert(a.j.observationCount==1 and o.liveJournal.observationCount==0)
assert(math.abs(a:status().measuredDepthM-2*measured)<1e-10)
assert(a:status().authorizesProductionWrite==false)
o,ctx,sync,calls=fixture();o.disposableSaveConfirmed=false
assert(not P.new(o) and calls()==0)
o,ctx,sync,calls=fixture();o.calibration.mapId="other"
assert(not P.new(o) and calls()==0)
o,ctx,sync,calls=fixture();a=assert(P.new(o))
assert(a:update(0));o.planner:onWorkedArea({xs=-2,zs=-2,ux=4,uz=0,vx=0,vz=4})
ctx.nowMs=16;assert(not a:update(16) and calls()==0 and a.j.quarantined)
o,ctx,sync,calls,heights=fixture();a=assert(P.new(o))
assert(a:update(0));ctx.nowMs=16;assert(a:update(16))
heights["-2:-2"]=119
ctx.nowMs=32;assert(not a:update(32) and calls()==1 and a.j.quarantined)
o,ctx,sync,calls=fixture();a=assert(P.new(o))
assert(a:update(0));ctx.nowMs=16;assert(a:update(16))
ctx.contactClear=function()return false end
ctx.nowMs=32;assert(not a:update(32) and calls()==1)
print("terrain_regional_pilot_harness: OK")

-- Realistic swept wheel contact across three adjacent MAIN supports.
-- Select a connected shape, never drill the first point twice while
-- another funded adjacent vertex has no first step.
local function multiFixture()
    local o,ctx,sync,calls,heights=fixture()
    local planner=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    local wide={available=true,supportWidthM=0.85,footprintLengthM=0.30,
        dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
    for i=-2,12 do
        assert(planner:observe("real:"..i,i*0.2,0,0.03,0,nil,wide))
    end
    o.planner=planner;o.region=planner:regionalReport(o.liveJournal,{})
    o.multiVertex=true
    return o,ctx,sync,calls,heights
end
o,ctx,sync,calls,heights=multiFixture()
a=assert(P.new(o))
assert(#a.selected==3 and a.limit==6)
local n=0
for t=0,5000,16 do
    ctx.nowMs=t
    local ok,why=a:update(t);assert(ok,why)
    sync()
    if calls()>n then
        n=calls()
        if n<=3 then
            for _,p in ipairs(a.selected) do assert(p.calls<=1) end
        end
    end
    if a.state=="READY_FOR_WORK" then break end
end
assert(a.state=="READY_FOR_WORK" and calls()==6 and a.settled==6)
assert(a.j.observationCount==3 and o.liveJournal.observationCount==0)
for _,p in ipairs(a.selected) do
    assert(p.settled==2 and a.j.observations[p.key].paidSteps==2)
    assert(p.original-p.y==2*measured)
end
o,ctx,sync,calls=fixture();o.multiVertex=true
assert(not P.new(o) and calls()==0)
o,ctx,sync,calls=multiFixture();o.requireTwoSteps=true
assert(not P.new(o) and calls()==0)
o,ctx,sync,calls,heights=multiFixture();a=assert(P.new(o))
assert(a:update(0));ctx.nowMs=16;assert(a:update(16))
heights["4:3"]=100
ctx.nowMs=32;assert(not a:update(32) and calls()==1 and a.j.quarantined)
print("connected real-demand multi-vertex settled pilot: OK")
-- Isolate the connected-subset choice using a controlled projection,
-- retaining the real envelope, lattice, journal and preflight.
-- The strongest isolated target must not hide an adjacent funded pair.
;(function()
    local o,ctx,sync,calls=multiFixture()
    local ix,iz=o.region.regionIx,o.region.regionIz
    o.planner.projectMain=function(_,x,z)
        local n=0
        if x==ix-1 and z==iz-1 then n=5
        elseif x==ix+1 and (z==iz or z==iz+1) then n=2 end
        return {researchTargetM=n>0 and n*q or nil,broadModeledCoverage01=n>0 and 1 or 0}
    end
    local p,why=P.new(o);assert(p,why)
    assert(#p.selected==2 and p.limit==4 and calls()==0)
    for _,v in ipairs(p.selected) do
        assert(v.ix==ix+1 and (v.iz==iz or v.iz==iz+1))
    end
end)()
print("isolated strongest target cannot hide funded connected pair: OK")


-- Multi-rut recovery: complete one vertex before touching the others.
-- The completed fence must remain a fixed, validated neighbor, not a
-- blocker or a new recovery target. Work is genuine observer input.
dofile("scripts/terrain/TerrainAbsoluteRecoveryCandidate.lua")
dofile("scripts/terrain/TerrainWorkedPatchShadow.lua")
dofile("scripts/terrain/TerrainWorkedRecoveryPlanner.lua")
dofile("scripts/terrain/TerrainWorkedRecoveryExecutor.lua")
o,ctx,sync,calls,heights=multiFixture();a=assert(P.new(o))
local now=0
local function tick()
    now=now+16;ctx.nowMs=now
    local ok,why=a:update(now);assert(ok,why);sync()
end
while a.state~="READY_FOR_WORK" and now<5000 do tick() end
assert(a.state=="READY_FOR_WORK" and calls()==6)
assert(a:beginMultiRecovery(now))
tick();assert(calls()==6)
local vehicle={rootNode=1}
local travel=0
local oldTranslation=getWorldTranslation
getWorldTranslation=function()return travel,0,0 end
local passId=0
local function pass(p)
    passId=passId+1
    local start=now+300
    ctx.workIdle=false
    local op={vehicle=vehicle,physicallyWorking=true,processedArea=1,speedKph=5,
        operationKind="CULTIVATOR",geometry={xs=p.x-0.5,zs=p.z-0.5,ux=1,uz=0,vx=0,vz=1},
        toolProfile={id="TEST",surfaceRegrade01=1}}
    for i=0,2 do
        now=start+i*300;ctx.nowMs=now;op.nowMs=now;travel=travel+0.5
        assert(a:observeMultiWork(op,passId))
        assert(a:update(now));assert(a.state=="WAIT_WORK")
    end
    assert(a:closeMultiWork(vehicle,"CULTIVATOR",{passId=passId,reason="INACTIVE",
        startedMs=start,lastActiveMs=now,distanceM=1.2})==1)
    ctx.workIdle=true
end
local function settleOne()
    local goal=a.recoverySettled+1
    local deadline=now+2000
    while a.recoverySettled<goal and now<deadline do tick() end
    assert(a.recoverySettled==goal)
end
for i,p in ipairs(a.selected) do
    pass(p);settleOne()
    assert(p.original-p.y==measured)
    for j=i+1,#a.selected do
        local other=a.selected[j];assert(other.original-other.y==2*measured)
    end
    local n=calls()
    for _=1,10 do tick() end
    assert(calls()==n) -- residual credit alone cannot finish the vertex
    pass(p);settleOne()
    assert(p.y==p.original and a.j.recoveryFences[p.key].completed)
    assert(a.work.completedReference(a.j,p.key,a.b))
end
assert(a.state=="COMPLETE" and a.recoverySettled==6 and calls()==12)
assert(a.j.observationCount==0 and a.j.recoveryFenceCount==3 and o.liveJournal.observationCount==0)
for _,p in ipairs(a.points) do assert(o.liveJournal:getHeight(p.x,p.z)==p.original) end
getWorldTranslation=oldTranslation
print("multi-vertex work recovery with completed neighbors: OK")

-- Authoritative mode shares the real journal from the first DOWN,
-- keeps unrelated ownership, and retains a settled prefix on save.
dofile("scripts/terrain/TerrainCareerMainAdmission.lua")
local A=RealismExtensionsTerrainCareerMainAdmission
local function careerFixture()
    local o,ctx,sync,calls,heights=multiFixture()
    local j=o.liveJournal
    local y=j:getHeight(100,100)
    j.observations["100:100"]={x=100,z=100,preREHeightM=y+0.01,observedHeightM=y,owned=true}
    j.observationCount=1
    local rt={geometryJournal=j,absoluteShadow=o.planner}
    RealismExtensionsTerrainRuntime=rt;g_server={}
    local a,why=P.newCareer(o,rt)
    assert(a,why)
    assert(a.j==j and a.authoritative)
    return a,o,ctx,sync,calls,heights,rt
end
local function careerTick(a,ctx,sync,t)
    ctx.nowMs=t
    local ok,why=a:update(t);assert(ok,why);sync()
end
local ca,co,cc,cs,cn,ch,crt=careerFixture()
for t=0,5000,16 do
    careerTick(ca,cc,cs,t)
    if ca.state=="READY_FOR_WORK" then break end
end
assert(ca.state=="READY_FOR_WORK" and cn()==6 and ca.j.observationCount==4)
for _,v in ipairs(ca.selected) do assert(J.validPaidDown(ca.j.observations[v.key])) end
assert(ca.j.observations["100:100"].owned and ca:beginMultiRecovery(ca.lastClock))
assert(ca.work.isCareerBound(ca.j,ca.b))
ca,co,cc,cs,cn,ch,crt=careerFixture()
careerTick(ca,cc,cs,0)
A.transaction={pilot=ca}
assert(A.beforeSave() and cn()==0 and ca.j.observationCount==1 and not ca.j.quarantined)
ca,co,cc,cs,cn,ch,crt=careerFixture()
careerTick(ca,cc,cs,0);careerTick(ca,cc,cs,16)
assert(cn()==1 and ca.unsettledFootprint)
A.transaction={pilot=ca}
assert(A.beforeSave() and not ca.j.quarantined and cn()==1)
assert(ca.j.observationCount==10 and ca.j.observations["100:100"].owned)
for _,v in ipairs(ca.points) do
    local o=ca.j.observations[v.key]
    if o then assert(not o.owned and not J.validPaidDown(o)) end
end
local snapshot=assert(ca.j:exportSnapshot())
assert(#snapshot.cells==10)
local reloaded=J.new(999,{unitM=1,sample=function(x,z)return ca.j:getHeight(x,z)end})
assert(reloaded:importSnapshot(snapshot))
assert(not reloaded.observations[ca.vertex.key].owned)
assert(reloaded.observations["100:100"].owned)
assert(reloaded:getLoweringBudget(ca.vertex.x,ca.vertex.z,0.7,0.1,0.12)==0)
ca,co,cc,cs,cn,ch,crt=careerFixture()
careerTick(ca,cc,cs,0);careerTick(ca,cc,cs,16)
cc.contactClear=function()return false end;cc.nowMs=32
assert(not ca:update(32) and not ca.j.quarantined and cn()==1)
assert(ca.j.observations["100:100"].owned and ca.j.observationCount==10)
-- Drive the actual mission adapter, not just a direct pilot constructor.
local function runtimeFixture()
    local o,ctx,sync,calls,heights=multiFixture()
    local rt={geometryJournal=o.liveJournal,absoluteShadow=o.planner,
        writer={getQueueSize=function()return 0 end}}
    g_server={};g_currentMission={terrainRootNode=999,time=0,
        missionInfo={isValid=true,mapId="map-test",savegameDirectory="copy"}}
    RealismExtensionsTerrainRuntime=rt
    RealismExtensionsConfig={modules={TerrainDeformation=true,TerrainPermanentActuator="SHADOW"}}
    RealismExtensionsTerrainPassTracker={started=0,getDiagnostics=function()
        return {passActive=0,shadowCloseErrors=0} end}
    RealismExtensionsTerrainNativeQueueProbe={owner={},stats={submissions=0},pollIntegrity=function()return true end}
    RealismExtensionsTerrainNativeSpatialProbe={owner={},stats={directSubmissions=0,queueSubmissions=0},
        checkIntegrity=function()return true end}
    RealismExtensionsLoadedContactRegistry={overlapsCircle=function()return false end}
    RealismExtensionsTerrainControlledWriteTrial={isSinglePlayer=function()return true end}
    RealismExtensionsTerrainAbsoluteSetterCalibration={}
    RealismExtensionsTerrainRegionalSession={isSearching=function()return false end}
    local mission=g_currentMission
    RealismExtensionsTerrainWheelCollisionProbe={scanMainRay=function(m,x,z,u)
        -- Match the actual Probe.scanMainRay signature, not the private
        -- sequence callback signature. Regression: LIVE 06-Dec.
        if m~=mission or m~=g_currentMission or type(x)~="number"
            or type(z)~="number" or u~=1 then return nil,"RAY_CONTEXT_UNAVAILABLE" end
        return o.scanRay(x,z,u)
    end}
    setTerrainHeightAtWorldPos=function(node,x,y,z,target)
        assert(node==999 and y==0)
        return o.writeHeight(x,z,target)
    end
    A.reset()
    return rt,o,sync,calls
end
local rt,o,sync,calls=runtimeFixture()
assert(not A.startAuthoritative(rt,true,o.region,q,"NO"))
assert(not A.startAuthoritative(rt,false,o.region,q,"COPY"))
g_currentMission.missionInfo.isMultiplayer=true
assert(not A.startAuthoritative(rt,true,o.region,q,"COPY"))
g_currentMission.missionInfo.isMultiplayer=false
assert(A.startAuthoritative(rt,true,o.region,q,"COPY"))
assert(calls()==0 and A.active())
for tm=0,5000,16 do
    g_currentMission.time=tm
    A.update(rt,true);sync()
    if A.transaction and A.transaction.pilot.state=="WAIT_WORK" then break end
end
assert(A.active() and A.transaction.pilot.state=="WAIT_WORK" and calls()==6)
assert(rt.geometryJournal.observationCount==3)
for _,owner in pairs(rt.geometryJournal.observations) do assert(J.validPaidDown(owner)) end
-- Drive mission adapter and actual callback entrypoints with work while
-- the tractor is on the rut. No write until pass closes and clears.
;(function()
    local p=A.transaction.pilot
    local vehicle={rootNode=1}
    local travel=0
    local old=getWorldTranslation
    getWorldTranslation=function()return travel,0,0 end
    local now=g_currentMission.time
    local active=0
    local tracker=RealismExtensionsTerrainPassTracker
    -- The COPY recovery window must survive ordinary field preparation,
    -- without permitting any writes merely because time has elapsed.
    now=now+601000;g_currentMission.time=now
    A.update(rt,true)
    assert(A.active() and p.state=="WAIT_WORK" and calls()==6)
    local oldPlayer=g_localPlayer
    g_localPlayer={getCurrentVehicle=function()return {rootNode=1} end}
    local oldSize=getTerrainSize
    getTerrainSize=function()return 2048 end
    local diagnostic=A.copyStatus()
    assert(diagnostic:find("standardMap=",1,true) and diagnostic:find("distance=",1,true))
    assert(diagnostic:find("localHitEvents=0",1,true))
    getTerrainSize=oldSize
    g_localPlayer=oldPlayer
    tracker.getDiagnostics=function()return {passActive=active,shadowCloseErrors=0} end
    local id=0
    local function tick()
        now=now+16;g_currentMission.time=now
        A.update(rt,true);sync()
    end
    local function work(v)
        id=id+1;tracker.started=tracker.started+1;active=1
        local start=now+300
        local op={vehicle=vehicle,physicallyWorking=true,processedArea=1,speedKph=5,
            operationKind="CULTIVATOR",geometry={xs=v.x-0.5,zs=v.z-0.5,ux=1,uz=0,vx=0,vz=1},
            toolProfile={id="TEST",surfaceRegrade01=1}}
        local before=calls()
        for i=0,2 do
            now=start+i*300;g_currentMission.time=now;op.nowMs=now;travel=travel+0.5
            assert(A.observeWork(op,id))
            A.update(rt,true);assert(calls()==before and p.state=="WAIT_WORK")
        end
        assert(A.closeWork(vehicle,"CULTIVATOR",{passId=id,reason="INACTIVE",
            startedMs=start,lastActiveMs=now,distanceM=1.2})==1)
        active=0
        local s=p:status()
        assert(s.workEvents>0 and s.workHitEvents>0 and s.workCreditedVertices>0)
        assert(A.copyStatus():find("peakCoverage=100%",1,true))
    end
    local function settle()
        local goal=p.recoverySettled+1
        local deadline=now+3000
        while A.active() and p.recoverySettled<goal and now<deadline do tick() end
        assert(p.recoverySettled==goal,p.reason or p.state)
    end
    for _,v in ipairs(p.selected) do
        work(v);settle();assert(v.original-v.y==measured)
        local n=calls()
        for i=1,50 do tick() end
        assert(calls()==n)
        work(v);settle();assert(v.y==v.original)
    end
    assert(not A.active() and A.lastTransaction.state=="COMPLETE" and calls()==12)
    assert(rt.geometryJournal.observationCount==0 and rt.geometryJournal.recoveryFenceCount==3)
    for _,v in ipairs(p.selected) do assert(J.validPaidCompleted(rt.geometryJournal.recoveryFences[v.key])) end
    getWorldTranslation=old
end)()
rt,o,sync,calls=runtimeFixture()
assert(A.startAuthoritative(rt,true,o.region,q,"COPY"))
A.update(rt,true);g_currentMission.time=16;A.update(rt,true)
assert(calls()==1)
RealismExtensionsTerrainNativeQueueProbe.stats.submissions=1
g_currentMission.time=32;A.update(rt,true)
assert(not A.active() and A.lastTransaction.state=="BLOCKED" and calls()==1)
assert(rt.geometryJournal.observationCount==9 and not rt.geometryJournal.quarantined)
rt,o,sync,calls=runtimeFixture()
assert(A.startAuthoritative(rt,true,o.region,q,"COPY"))
A.update(rt,true)
RealismExtensionsLoadedContactRegistry={overlapsCircle=function()return false end}
g_currentMission.time=16;A.update(rt,true)
assert(not A.active() and calls()==0 and rt.geometryJournal.observationCount==0)
A.reset()
-- The UP path shares DOWN's interruption policy. In particular a save
-- while a measured terminal UP is still settling cannot certify it just
-- because the immediate geometry already equals the original.
;(function()
    for _,mode in ipairs({"BEFORE_UP","FIRST_UP","SETTLED_PARTIAL","TERMINAL_UP"}) do
        local rt,o,sync,calls=runtimeFixture()
        local j=rt.geometryJournal
        local y=j:getHeight(100,100)
        j.observations["100:100"]={x=100,z=100,preREHeightM=y+0.01,observedHeightM=y,owned=true}
        j.observationCount=1
        assert(A.startAuthoritative(rt,true,o.region,q,"COPY"))
        for tm=0,5000,16 do
            g_currentMission.time=tm;A.update(rt,true);sync()
            if A.transaction and A.transaction.pilot.state=="WAIT_WORK" then break end
        end
        local p=assert(A.transaction).pilot
        assert(p.state=="WAIT_WORK" and calls()==6)
        local v=p.selected[1]
        local vehicle={rootNode=1}
        local old=getWorldTranslation
        local travel=0
        getWorldTranslation=function()return travel,0,0 end
        local now=g_currentMission.time
        local id=0
        local tracker=RealismExtensionsTerrainPassTracker
        local function pass()
            id=id+1;tracker.started=tracker.started+1
            local start=now+300
            local op={vehicle=vehicle,physicallyWorking=true,processedArea=1,speedKph=5,
                operationKind="CULTIVATOR",geometry={xs=v.x-0.5,zs=v.z-0.5,ux=1,uz=0,vx=0,vz=1},
                toolProfile={id="TEST",surfaceRegrade01=1}}
            for i=0,2 do
                now=start+i*300;g_currentMission.time=now;op.nowMs=now;travel=travel+0.5
                local ok,why=A.observeWork(op,id)
                assert(ok,mode..":"..tostring(why)..":"..p.state..":"..tostring(now)..":"..tostring(p.workBoundary))
            end
            assert(A.closeWork(vehicle,"CULTIVATOR",{passId=id,reason="INACTIVE",
                startedMs=start,lastActiveMs=now,distanceM=1.2})==1)
        end
        local function untilState(pred)
            local deadline=now+3000
            while A.active() and not pred() and now<deadline do
                now=now+16;g_currentMission.time=now;A.update(rt,true);sync()
            end
            assert(A.active() and pred(),p.reason or p.state)
        end
        pass()
        if mode=="BEFORE_UP" then
            untilState(function()return p.state=="RECOVERING" end)
            assert(calls()==6 and not p.unsettledFootprint)
        elseif mode=="FIRST_UP" then
            untilState(function()return calls()==7 end)
            assert(p.unsettledFootprint and p.recoverySettled==0)
        else
            untilState(function()return p.recoverySettled==1 end)
            assert(J.validPaidPartial(j.recoveryFences[v.key]) and not p.unsettledFootprint)
            if mode=="TERMINAL_UP" then
                pass()
                untilState(function()return calls()==8 end)
                assert(p.unsettledFootprint and p.recoverySettled==1 and j.observations[v.key]==nil)
            end
        end
        local n=calls()
        assert(A.beforeSave() and not A.active() and not j.quarantined and calls()==n)
        assert(j.observations["100:100"].owned)
        local snap=assert(j:exportSnapshot())
        local oldJournal=j
    local loaded=J.new(999,{unitM=1,sample=function(x,z)return oldJournal:getHeight(x,z)end})
        assert(loaded:importSnapshot(snap))
        assert(loaded.observations["100:100"].owned)
        if mode=="FIRST_UP" or mode=="TERMINAL_UP" then
            assert(loaded.observations[v.key] and not loaded.observations[v.key].owned)
            assert(not J.validPaidFence(loaded.recoveryFences[v.key]))
            assert(not J.validPaidDown(loaded.observations[v.key]))
        elseif mode=="BEFORE_UP" then
            assert(J.validPaidDown(loaded.observations[v.key]))
        else
            assert(J.validPaidPartial(loaded.recoveryFences[v.key]))
        end
        getWorldTranslation=old
    end
end)()
A.reset()
RealismExtensionsTerrainRuntime=nil;g_server=nil
print("authoritative connected DOWN/UP, actual runtime adapter, and save interruption: OK")

-- Actual one-region automatic copied-career path, no direct pilot
-- start call. A new queue notification and continuous clear interval
-- must precede any native write. No work credit generated by search.
;(function()
    local rt,o,sync,calls=runtimeFixture()
    local cfg=RealismExtensionsConfig.modules
    cfg.TerrainControlledWriteTrial=true;cfg.TerrainRecovery=true;cfg.TerrainCausalRecovery=true
    local tracker=RealismExtensionsTerrainPassTracker;tracker.shadowCloseErrors=0
    local j=rt.geometryJournal
    j.paidPairVerified=true -- matched-pair fixture; exact XML tested separately
    local contact=true
    RealismExtensionsLoadedContactRegistry.overlapsCircle=function()return contact end
    assert(not A.armCopy(rt,true,q,"NO"))
    assert(not A.armCopy(rt,false,q,"COPY"))
    assert(A.armCopy(rt,true,q,"COPY"))
    assert(A.copyActive() and not A.active() and #o.planner.regionalQueue==0)
    assert(not A.armCopy(rt,true,q,"COPY"))
    A.update(rt,true);assert(calls()==0)
    local wide={available=true,supportWidthM=0.85,footprintLengthM=0.30,
        dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
    for i=-2,12 do
        assert(o.planner:observe("post-arm:"..i,i*0.2,0,0.031,0,nil,wide))
    end
    assert(#o.planner.regionalQueue>0)
    for t=16,2000,16 do g_currentMission.time=t;A.update(rt,true) end
    assert(A.copyActive() and not A.active() and calls()==0)
    contact=false
    for t=2016,2400,16 do g_currentMission.time=t;A.update(rt,true) end
    assert(not A.active() and calls()==0)
    RealismExtensionsTerrainNativeQueueProbe.stats.submissions=1
    for t=2416,2800,16 do g_currentMission.time=t;A.update(rt,true) end
    assert(not A.active() and calls()==0)
    for t=2816,8000,16 do
        g_currentMission.time=t;A.update(rt,true);sync()
        if A.transaction and A.transaction.pilot.state=="WAIT_WORK" then break end
    end
    assert(A.copyActive() and A.active() and calls()==6 and A.transaction.pilot.state=="WAIT_WORK")
    assert(A.copyStatus():find("targets_world_m=",1,true) and A.copyStatus():find("WAIT_WORK",1,true))
    assert(A.beforeSave() and not A.active() and not A.copyActive())
    assert(j.observationCount==3 and not j.quarantined)
    for _,owner in pairs(j.observations) do assert(J.validPaidDown(owner)) end
    for t=8016,16000,16 do g_currentMission.time=t;A.update(rt,true) end
    assert(calls()==6)
    -- Rearm only explicitly. Saved paid rut gets priority over fresh wheel
    -- demand. This fixture stands in for a successfully paired reload.
    assert(A.armCopy(rt,true,q,"COPY"))
    o.planner:noteRegion(100,100,true)
    for t=16016,19000,16 do
        g_currentMission.time=t;A.update(rt,true);sync()
        if A.active() then break end
    end
    assert(A.active() and A.transaction.pilot.resumed and calls()==6)
    assert(#o.planner.regionalQueue>0)
    assert(A.beforeSave() and not A.copyActive())
    -- Existing paid vertices at x~0 must not monopolize an owned test at x=40.
    local oldTranslation,oldManager=getWorldTranslation,g_farmlandManager
    local owned,boundary=true,12
    local oldPlayer=g_localPlayer
    local occupied={rootNode=1}
    local player={getCurrentVehicle=function(self)assert(self==g_localPlayer);return occupied end}
    g_localPlayer=player
    -- Actual FS25 player contract. Stale mission pointers are not evidence.
    g_currentMission.controlledVehicle={rootNode=99}
    g_currentMission.getControlledVehicle=nil
    g_currentMission.getFarmId=function()return 1 end
    getWorldTranslation=function()return 40,0,0 end
    g_farmlandManager={
        getFarmlandIdAtWorldPosition=function(_,x,z)return x>boundary and 7 or 8 end,
        getFarmlandOwner=function(_,id)return owned and id==7 and 1 or 2 end}
    occupied=nil
    local ok,why=A.armCopy(rt,true,q,"COPY",true)
    assert(not ok and why=="LOCAL_CONTROLLED_VEHICLE_REQUIRED:PLAYER_NOT_IN_VEHICLE")
    assert(A.copyStatus():find("PLAYER_NOT_IN_VEHICLE",1,true))
    occupied={rootNode=0}
    ok,why=A.armCopy(rt,true,q,"COPY",true)
    assert(not ok and why=="LOCAL_CONTROLLED_VEHICLE_REQUIRED:VEHICLE_ROOT_UNAVAILABLE")
    occupied={rootNode=1}
    owned=false
    assert(not A.armCopy(rt,true,q,"COPY",true))
    owned=true
    assert(A.copyStatus():find("localPreflight=READY source=LOCAL_PLAYER_VEHICLE",1,true))
    assert(A.armCopy(rt,true,q,"COPY",true))
    assert(A.copySession.scope.x==40 and A.copySession.scope.source=="LOCAL_PLAYER_VEHICLE")
    getWorldTranslation=function()return 100,0,0 end -- fixed anchor, not moving radius
    o.planner:noteRegion(100,100,true)
    assert(#o.planner.regionalQueue==0)
    assert(not A.scopeAllows(A.copySession.scope,13,1,1))
    boundary=38
    local permitted,reason=A.scopeAllows(A.copySession.scope,40,1,1)
    assert(not permitted and reason=="LOCAL_PARCEL_BOUNDARY_OR_ACCESS")
    boundary=12
    for i=-2,12 do
        assert(o.planner:observe("local:"..i,39+i*0.2,0,0.031,0,nil,wide))
    end
    assert(#o.planner.regionalQueue>0)
    for tm=19016,30000,16 do
        g_currentMission.time=tm;A.update(rt,true);sync()
        if A.transaction and A.transaction.pilot.state=="WAIT_WORK" then break end
    end
    assert(A.active() and not A.transaction.pilot.resumed and A.transaction.pilot.state=="WAIT_WORK")
    assert(A.copySession.skipped>0 and calls()>6)
    for _,v in ipairs(A.transaction.pilot.selected) do assert(v.x>30 and v.x<50) end
    local count=calls()
    owned=false;g_currentMission.time=g_currentMission.time+1100;A.update(rt,true)
    assert(not A.active() and not A.copyActive() and calls()==count and not o.planner.regionalScope)
    assert(j.observationCount>=3 and not j.quarantined)
    -- Reacquire only the owned local paid ruts. Complete agricultural
    -- recovery through real runtime callback boundaries, with old foreign
    -- paid references still present and exactly preserved.
    ;(function()
        local remote={}
        for k,v in pairs(j.observations) do
            if v.x<12 then remote[k]={row=v,height=j:getHeight(v.x,v.z)} end
        end
        owned=true
        local now=g_currentMission.time
        local travel=0
        getWorldTranslation=function(node)if node==1 then return 40,0,0 end;return travel,0,0 end
        local active=0
        tracker.getDiagnostics=function()return {passActive=active,shadowCloseErrors=0} end
        assert(A.armCopy(rt,true,q,"COPY",true))
        assert(A.copyStatus():find("searchRemainingSec=",1,true))
        local function tick()
            now=now+16;g_currentMission.time=now;A.update(rt,true);sync()
        end
        local deadline=now+5000
        while not A.active() and now<deadline do tick() end
        assert(A.active() and A.transaction.pilot.resumed and calls()==count)
        local p=A.transaction.pilot
        local vehicle={rootNode=2}
        local id=0
        local function work(v)
            id=id+1;tracker.started=tracker.started+1;active=1
            local start=now+300
            local op={vehicle=vehicle,physicallyWorking=true,processedArea=1,speedKph=5,
                operationKind="CULTIVATOR",geometry={xs=v.x-0.5,zs=v.z-0.5,ux=1,uz=0,vx=0,vz=1},
                toolProfile={id="TEST",surfaceRegrade01=1}}
            local before=calls()
            for i=0,2 do
                now=start+i*300;g_currentMission.time=now;op.nowMs=now;travel=travel+0.5
                assert(A.observeWork(op,id))
                A.update(rt,true);assert(calls()==before and p.state=="WAIT_WORK")
            end
            assert(A.closeWork(vehicle,"CULTIVATOR",{passId=id,reason="INACTIVE",
                startedMs=start,lastActiveMs=now,distanceM=1.2})==1)
            active=0
            local goal=p.recoverySettled+1
            local deadline=now+3000
            while A.active() and p.recoverySettled<goal and now<deadline do tick() end
            assert(p.recoverySettled==goal,p.reason or p.state)
        end
        for _,v in ipairs(p.selected) do
            assert(v.x>30 and v.x<50)
            work(v);work(v);assert(v.y==v.original)
        end
        assert(not A.active() and not A.copyActive() and A.lastTransaction.state=="COMPLETE")
        assert(j.observationCount==3 and not j.quarantined)
        for k,r in pairs(remote) do
            assert(j.observations[k]==r.row and j:getHeight(r.row.x,r.row.z)==r.height)
        end
        assert(calls()==count+p.recoverySettled and not o.planner.regionalScope)
        count=calls()
    end)()
    getWorldTranslation=oldTranslation;g_farmlandManager=oldManager
    g_localPlayer=oldPlayer
    g_currentMission.controlledVehicle=nil
    assert(A.armCopy(rt,true,q,"COPY"))
    g_currentMission.missionInfo.savegameDirectory="different"
    A.update(rt,true);assert(not A.copyActive() and calls()==count)
    A.reset()
    RealismExtensionsTerrainRuntime=nil;g_server=nil
end)()
print("automatic COPY selection, clear interval, saved-rut priority, and disarm: OK")

-- Explicit synthetic recovery specimen. No wheel demand at x=40, no
-- natural-path promotion, no writes with contact, no retries on refusal.
;(function()
    local rt,o,sync,calls=runtimeFixture()
    local j=rt.geometryJournal
    local cfg=RealismExtensionsConfig.modules
    cfg.TerrainControlledWriteTrial=true;cfg.TerrainRecovery=true;cfg.TerrainCausalRecovery=true
    j.paidPairVerified=true
    local tracker=RealismExtensionsTerrainPassTracker;tracker.shadowCloseErrors=0
    local oldPlayer,oldManager,oldTranslation=g_localPlayer,g_farmlandManager,getWorldTranslation
    g_localPlayer={getCurrentVehicle=function()return {rootNode=1} end}
    g_currentMission.getFarmId=function()return 1 end
    local travel=0
    getWorldTranslation=function(node)if node==1 then return 40,0,0 end;return travel,0,0 end
    g_farmlandManager={getFarmlandIdAtWorldPosition=function(_,x,z)return x>20 and 7 or 8 end,
        getFarmlandOwner=function(_,id)return id==7 and 1 or 2 end}
    local contact=true
    RealismExtensionsLoadedContactRegistry.overlapsCircle=function()return contact end
    local remoteY=j:getHeight(100,100)
    j.observations["100:100"]={x=100,z=100,preREHeightM=remoteY+0.01,observedHeightM=remoteY,owned=true}
    j.observationCount=1
    local before=o.planner.sourceCount
    assert(not A.armCopy(rt,true,q,"COPY",false,true))
    assert(not A.armCopy(rt,true,q,"NO",true,true))
    assert(not A.startAuthoritative(rt,true,{regionIx=40,regionIz=0,region="40:0",state="RECOVERY_FIXTURE_ONLY"},q,"COPY"))
    assert(A.armCopy(rt,true,q,"COPY",true,true))
    assert(A.copyStatus():find("NOT_WHEEL_DEMAND_EVIDENCE",1,true))
    for tm=0,1000,16 do g_currentMission.time=tm;A.update(rt,true) end
    assert(A.copyActive() and not A.active() and calls()==0)
    contact=false
    local now=g_currentMission.time
    local function tick()now=now+16;g_currentMission.time=now;A.update(rt,true);sync() end
    local deadline=now+5000
    while now<deadline do
        tick()
        if A.transaction and A.transaction.pilot.state=="WAIT_WORK" then break end
    end
    local p=assert(A.transaction).pilot
    assert(p.recoveryFixture and p.state=="WAIT_WORK" and calls()==4 and #p.selected==2)
    assert(j.stats.mainSettledDownSteps==4 and j.stats.mainFixtureDownSteps==4 and j.stats.mainSettledUpSteps==0)
    assert(o.planner.sourceCount==before and not o.planner:getVertex(40,0))
    local active,id=0,0
    tracker.getDiagnostics=function()return {passActive=active,shadowCloseErrors=0} end
    local vehicle={rootNode=2}
    for _,v in ipairs(p.selected) do
        assert(v.x>=40 and v.x<=41 and J.validPaidDown(j.observations[v.key]))
        for step=1,2 do
            id=id+1;tracker.started=tracker.started+1;active=1
            local start=now+300
            local op={vehicle=vehicle,physicallyWorking=true,processedArea=1,speedKph=5,
                operationKind="CULTIVATOR",geometry={xs=v.x-0.5,zs=v.z-0.5,ux=1,uz=0,vx=0,vz=1},
                toolProfile={id="TEST",surfaceRegrade01=1}}
            local n=calls()
            for i=0,2 do
                now=start+i*300;g_currentMission.time=now;op.nowMs=now;travel=travel+0.5
                assert(A.observeWork(op,id));A.update(rt,true);assert(calls()==n)
            end
            assert(A.closeWork(vehicle,"CULTIVATOR",{passId=id,reason="INACTIVE",
                startedMs=start,lastActiveMs=now,distanceM=1.2})==1)
            active=0
            local goal=p.recoverySettled+1
            deadline=now+3000
            while A.active() and p.recoverySettled<goal and now<deadline do tick() end
            assert(p.recoverySettled==goal,p.reason or p.state)
            assert(j.stats.mainSettledUpSteps==goal and j.stats.mainFixtureUpSteps==goal)
        end
        assert(v.y==v.original)
    end
    assert(not A.active() and not A.copyActive() and calls()==8 and A.lastTransaction.state=="COMPLETE")
    assert(j.observationCount==1 and j.observations["100:100"].owned and j:getHeight(100,100)==remoteY)
    assert(o.planner.sourceCount==before and not j.quarantined)
    assert(j.stats.mainSettledDownSteps==4 and j.stats.mainSettledUpSteps==4)
    assert(A.beforeSave())
    assert(j.stats.mainSettledUpSteps==4) -- no double count on save/disarm
    assert(not A.armCopy(rt,true,q,"COPY",true,true)) -- completed local fences prohibit repeat
    A.reset();g_localPlayer=oldPlayer;g_farmlandManager=oldManager;getWorldTranslation=oldTranslation
    RealismExtensionsTerrainRuntime=nil;g_server=nil
end)()
print("explicit local synthetic fixture DOWN/UP without wheel demand: OK")

-- Real authoritative pilot interleaving: two disjoint natural-demand
-- regions share one official journal. No synthetic fixture, no stub
-- executor. Context / native heights / collision are mocked as above.
;(function()
    local rt,o,sync,calls=runtimeFixture()
    local j=rt.geometryJournal
    j.paidPairVerified=true
    local ctx=o.getContext()
    local old=getWorldTranslation
    local travel=0
    getWorldTranslation=function()return travel,0,0 end
    local e={available=true,supportWidthM=0.85,footprintLengthM=0.30,
        dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
    for i=-2,12 do assert(o.planner:observe("second:"..i,30+i*0.2,0,0.03,0,nil,e)) end
    local c=assert(P.newCoordinator(rt,"COPY",function()return true end))
    assert(not P.newCoordinator(rt,"COPY",function()return true end))
    local now=0
    local function options(region)
        local opts={}
        for k,v in pairs(o) do opts[k]=v end
        opts.region=region
        opts.sessionValid=function()return true end
        opts.prepareRecovery=function()return ctx.workIdle end
        return opts
    end
    local function tick()
        now=now+16;ctx.nowMs=now;g_currentMission.time=now
        A.update(rt,true);sync()
        assert(not c.closed,c.reason)
    end
    local function untilPark()
        local deadline=now+5000
        while c.lease and now<deadline do tick() end
        assert(not c.lease)
    end
    local first=assert(c:start(options(o.region)))
    assert(not c:start(options(o.region)))
    assert(not P.newCareer(o,rt))
    untilPark()
    assert(first.state=="WAIT_WORK" and calls()==6 and c.count==1)
    assert(not first:update(now+16))
    -- Overlapping guard halos without an overlapping paid target.
    for i=-2,12 do assert(o.planner:observe("overlap:"..i,6+i*0.2,0,0.03,0,nil,e)) end
    local overlap,reason=c:start(options(o.planner:inspectRegionalRegion(7,1,j,{})))
    assert(not overlap and reason=="REGIONAL_HALO_OVERLAP",reason)
    assert(c.stats.overlaps==1 and calls()==6 and c.count==1)
    local second=assert(c:start(options(o.planner:inspectRegionalRegion(31,1,j,{}))))
    untilPark()
    assert(second.state=="WAIT_WORK" and calls()==12 and j.observationCount==6 and c.count==2)
    assert(first.parkedCount==3 and second.parkedCount==6)
    -- A genuine local pass at the first region cannot credit the second.
    local vehicle={rootNode=1}
    local id=0
    local function work(p,v)
        id=id+1
        local start=now+300
        ctx.workIdle=false
        local op={vehicle=vehicle,physicallyWorking=true,processedArea=1,speedKph=5,
            operationKind="CULTIVATOR",geometry={xs=v.x-0.5,zs=v.z-0.5,ux=1,uz=0,vx=0,vz=1},
            toolProfile={id="TEST",surfaceRegrade01=1}}
        local n=calls()
        for i=0,2 do
            now=start+i*300;ctx.nowMs=now;g_currentMission.time=now
            op.nowMs=now;travel=travel+0.5
            assert(A.observeWork(op,id));assert(calls()==n)
        end
        assert(A.closeWork(vehicle,"CULTIVATOR",{passId=id,reason="INACTIVE",
            startedMs=start,lastActiveMs=now,distanceM=1.2})==1)
        ctx.workIdle=true
        assert(p.work.previewCredit(j,v.key,p.q))
    end
    local v1,v2=first.selected[1],second.selected[1]
    work(first,v1);assert(not second.work.previewCredit(j,v2.key,q))
    work(second,v2)
    local deadline=now+5000
    while (first.recoverySettled<1 or second.recoverySettled<1) and now<deadline do tick() end
    assert(first.recoverySettled==1 and second.recoverySettled==1 and calls()==14)
    assert(J.validPaidPartial(j.recoveryFences[v1.key]) and J.validPaidPartial(j.recoveryFences[v2.key]))
    work(first,v1);work(second,v2)
    deadline=now+5000
    while (first.recoverySettled<2 or second.recoverySettled<2) and now<deadline do tick() end
    assert(first.recoverySettled==2 and second.recoverySettled==2 and calls()==16)
    assert(v1.y==v1.original and v2.y==v2.original and j.observationCount==4)
    assert(c.stats.reacquired>=4 and j.stats.mainSettledUpSteps==4)
    assert(A.beforeSave() and not A.active() and not j.quarantined)
    assert(J.validPaidCompleted(j.recoveryFences[v1.key]) and J.validPaidCompleted(j.recoveryFences[v2.key]))
    for _,p in ipairs({first,second}) do
        for i=2,#p.selected do assert(J.validPaidDown(j.observations[p.selected[i].key])) end
    end
    assert(not first:update(now+16) and calls()==16)
    getWorldTranslation=old;A.reset();RealismExtensionsTerrainRuntime=nil;g_server=nil
end)()
print("authoritative multi-region parked work and serialized DOWN/UP: OK")

-- Save during the second region's unsealed DOWN: downgrade only that
-- footprint, retaining the first region's sealed debt and references.
;(function()
    local rt,o,sync,calls=runtimeFixture()
    local j=rt.geometryJournal;j.paidPairVerified=true
    local ctx=o.getContext()
    local e={available=true,supportWidthM=0.85,footprintLengthM=0.30,
        dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
    for i=-2,12 do assert(o.planner:observe("second:"..i,30+i*0.2,0,0.03,0,nil,e)) end
    local c=assert(P.newCoordinator(rt,"COPY",function()return true end))
    local now=0
    local function options(region)
        local opts={}
        for k,v in pairs(o) do opts[k]=v end
        opts.region=region;opts.sessionValid=function()return true end
        opts.prepareRecovery=function()return true end
        return opts
    end
    local function tick()
        now=now+16;ctx.nowMs=now;g_currentMission.time=now
        A.update(rt,true);sync();assert(not c.closed,c.reason)
    end
    local first=assert(c:start(options(o.region)))
    while c.lease and now<5000 do tick() end
    assert(first.state=="WAIT_WORK" and calls()==6)
    local preserved={}
    for _,v in ipairs(first.selected) do preserved[v.key]=j.observations[v.key] end
    local second=assert(c:start(options(o.planner:inspectRegionalRegion(31,1,j,{}))))
    tick();tick()
    assert(calls()==7 and second.unsettledFootprint)
    assert(A.beforeSave() and not A.active() and not j.quarantined)
    for _,v in ipairs(first.selected) do
        assert(j.observations[v.key]==preserved[v.key] and J.validPaidDown(preserved[v.key]))
    end
    assert(j.observations[second.vertex.key] and not j.observations[second.vertex.key].owned)
    assert(not second:update(now+16) and calls()==7)
    A.reset();RealismExtensionsTerrainRuntime=nil;g_server=nil
end)()
print("multi-region interruption preserves remote settled debt: OK")

-- Full autonomous local multi-COPY adapter: no direct coordinator:start.
-- Two observed natural tracks, same owned parcel, fixed local anchor.
;(function()
    local rt,o,sync,calls=runtimeFixture()
    local j=rt.geometryJournal;j.paidPairVerified=true
    local cfg=RealismExtensionsConfig.modules
    cfg.TerrainControlledWriteTrial=true;cfg.TerrainRecovery=true;cfg.TerrainCausalRecovery=true
    local tracker=RealismExtensionsTerrainPassTracker;tracker.shadowCloseErrors=0
    local oldPlayer,oldManager,oldTranslation=g_localPlayer,g_farmlandManager,getWorldTranslation
    local owned=true;local travel=0;local active=0;local blocked=true
    g_localPlayer={getCurrentVehicle=function()return {rootNode=1} end}
    getWorldTranslation=function(node)if node==1 then return 10,0,0 end;return travel,0,0 end
    g_currentMission.getFarmId=function()return 1 end
    g_farmlandManager={getFarmlandIdAtWorldPosition=function(_,x,z)return x< -10 and 8 or 7 end,
        getFarmlandOwner=function(_,id)return owned and id==7 and 1 or 2 end}
    tracker.getDiagnostics=function()return {passActive=active,shadowCloseErrors=0} end
    RealismExtensionsLoadedContactRegistry.overlapsCircle=function()return blocked end
    assert(not A.armCopy(rt,true,q,"COPY",false,false,true))
    assert(A.armCopy(rt,true,q,"COPY",true,false,true))
    local c=assert(P.currentCoordinator())
    local now=0
    local e={available=true,supportWidthM=0.85,footprintLengthM=0.30,
        dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
    for i=-2,12 do
        assert(o.planner:observe("postA:"..i,i*0.2,0,0.031,0,nil,e))
        assert(o.planner:observe("postB:"..i,18+i*0.2,0,0.031,0,nil,e))
    end
    o.planner:noteRegion(100,100,true)
    local function tick()
        now=now+16;g_currentMission.time=now;A.update(rt,true);sync()
        assert(not c.closed,c.reason)
    end
    for i=1,100 do tick() end
    assert(calls()==0 and c.count==0)
    blocked=false
    local deadline=now+20000
    while (c.count<2 or c.lease) and now<deadline do tick() end
    assert(c.count==2 and not c.lease and calls()==12,A.copyStatus())
    local status=A.copyStatus()
    assert(status:find("observers=2",1,true) and status:find("settledDown=12",1,true)
        and status:find("targets_world_m=",1,true) and status:find("deltaX=",1,true))
    local pilots={}
    for _,row in pairs(c.entries) do
        local p=row.pilot
        assert(p.state=="WAIT_WORK")
        for _,v in ipairs(p.selected) do assert(v.x>=-1 and v.x<=21) end
        pilots[#pilots+1]=p
    end
    local vehicle={rootNode=2}
    local id=0
    local function work(v)
        id=id+1;tracker.started=tracker.started+1;active=1
        local start=now+300
        local op={vehicle=vehicle,physicallyWorking=true,processedArea=1,speedKph=5,
            operationKind="CULTIVATOR",geometry={xs=v.x-0.5,zs=v.z-0.5,ux=1,uz=0,vx=0,vz=1},
            toolProfile={id="TEST",surfaceRegrade01=1}}
        local n=calls()
        for i=0,2 do
            now=start+i*300;g_currentMission.time=now;op.nowMs=now;travel=travel+0.5
            assert(A.observeWork(op,id));A.update(rt,true);assert(calls()==n)
        end
        assert(A.closeWork(vehicle,"CULTIVATOR",{passId=id,reason="INACTIVE",
            startedMs=start,lastActiveMs=now,distanceM=1.2})==1)
        active=0
    end
    -- First funded region is blocked by contacts. No repeated lease
    -- acquisition in the cooldown window, and no native write.
    work(pilots[1].selected[1]);blocked=true
    local acquired=c.stats.reacquired
    local deadlineDeferred=now+4000
    while c.stats.deferred==0 and now<deadlineDeferred do tick() end
    assert(c.stats.deferred==1 and not c.lease and calls()==12)
    for i=1,100 do tick() end
    assert(c.stats.reacquired==acquired+1 and calls()==12)
    blocked=false
    for index=1,3 do
        for pass=1,2 do
            for i,p in ipairs(pilots) do
                if not (index==1 and pass==1 and i==1) then work(p.selected[index]) end
            end
            local goal=(index-1)*2+pass
            deadline=now+10000
            while (pilots[1].recoverySettled<goal or pilots[2].recoverySettled<goal) and now<deadline do tick() end
            assert(pilots[1].recoverySettled==goal and pilots[2].recoverySettled==goal,A.copyStatus())
        end
    end
    assert(c.stats.completed==2 and c.count==0 and calls()==24 and j.observationCount==0)
    assert(A.copyStatus():find("settledUp=12",1,true))
    assert(j.recoveryFenceCount==6)
    for _,p in ipairs(pilots) do for _,v in ipairs(p.selected) do
        assert(v.y==v.original and J.validPaidCompleted(j.recoveryFences[v.key]))
    end end
    -- Completed fences remain until a new raster generation is funded.
    local oldFences={}
    for _,v in ipairs(pilots[1].selected) do oldFences[v.key]=j.recoveryFences[v.key] end
    for i=1,120 do tick() end
    assert(calls()==24 and c.count==0)
    local origin=math.min(pilots[1].selected[1].x,pilots[1].selected[2].x,pilots[1].selected[3].x)
    for i=-2,12 do
        local id="repeat:"..i
        local x=origin+i*0.2
        local a=assert(o.planner:observe(id,x,0,0.02,0.09,{rutDepthM=0.02},e))
        assert(a.state=="POST_COMPLETION_BASELINE" and a.addedM==0)
    end
    for i=1,120 do tick() end
    assert(calls()==24 and c.count==0)
    for k,f in pairs(oldFences) do assert(j.recoveryFences[k]==f and J.validPaidCompleted(f)) end
    -- The lower-level candidate cannot open a completed paid reference
    -- with a fresh empty budget, even under an otherwise valid guard.
    local v=pilots[1].selected[1]
    local empty=assert(RealismExtensionsTerrainQuantizedHeightBudget.new({quantumM=q}))
    local direct=assert(RealismExtensionsTerrainAbsoluteVertexCandidate.new({
        journal=j,budget=empty,explicitWrite=true,verifyExclusive=function()return true end,
        writeHeight=o.writeHeight}))
    local denied,reason=direct:applyOne(v.x,v.z,2*q,"CUMULATIVE")
    assert(not denied and reason=="PAID_RECOVERY_FENCE_REQUIRES_FRESH_TICKET" and calls()==24)
    assert(not next(empty.entries))
    -- The same decimal the real FS25 console used on Dec 10.
    -- Model the operator assertion without changing the sealed q.
    local consoleQ=0.0038910505836576
    assert(consoleQ~=q and math.abs(consoleQ-q)<1e-12)
    A.copySession.q=consoleQ
    for i=-2,12 do
        assert(o.planner:observe("repeat:"..i,origin+i*0.2,0,0.05,0,{rutDepthM=0.05},e))
    end
    deadline=now+15000
    while (c.count==0 or c.lease) and now<deadline do tick() end
    assert(c.count==1 and not c.lease and calls()==30,A.copyStatus())
    local repeated
    for _,row in pairs(c.entries) do repeated=row.pilot end
    assert(repeated.reentry and repeated.state=="WAIT_WORK" and j.stats.mainReentryDownSteps==3)
    assert(repeated.q==q and repeated.q~=consoleQ)
    assert(j.observationCount==3 and j.recoveryFenceCount==3)
    for _,v in ipairs(repeated.selected) do
        assert(oldFences[v.key] and not j.recoveryFences[v.key] and J.validPaidDown(j.observations[v.key]))
        for pass=1,2 do
            work(v)
            local goal=repeated.recoverySettled+1
            deadline=now+10000
            while repeated.recoverySettled<goal and now<deadline do tick() end
            assert(repeated.recoverySettled==goal,A.copyStatus())
        end
        assert(v.y==v.original)
    end
    assert(c.stats.completed==3 and c.count==0 and calls()==36 and j.observationCount==0 and j.recoveryFenceCount==6)
    for k,f in pairs(oldFences) do assert(j.recoveryFences[k]~=f and J.validPaidCompleted(j.recoveryFences[k])) end
    owned=false;now=now+1100;g_currentMission.time=now;A.update(rt,true)
    assert(not A.active() and not A.copyActive() and calls()==36 and not o.planner.regionalScope)
    assert(A.copyStatus():find("state=STOPPED",1,true))
    -- Arm again and interrupt a repeat write before collision settlement.
    -- All old completed references stay exact until the actual setter;
    -- its unsealed 3x3 footprint becomes untrusted on save.
    owned=true
    assert(A.armCopy(rt,true,q,"COPY",true,false,true))
    c=assert(P.currentCoordinator())
    local previous={}
    for _,v in ipairs(repeated.selected) do previous[v.key]=j.recoveryFences[v.key] end
    local remote={}
    for _,v in ipairs(pilots[2].selected) do remote[v.key]=j.recoveryFences[v.key] end
    for i=-2,12 do
        assert(o.planner:observe("cancel:"..i,origin+i*0.2,0,0.02,0,{rutDepthM=0.02},e).state=="POST_COMPLETION_BASELINE")
        assert(o.planner:observe("cancel:"..i,origin+i*0.2,0,0.05,0,{rutDepthM=0.05},e))
    end
    deadline=now+15000
    while not c.lease and now<deadline do tick() end
    assert(c.lease and c.lease.pilot.reentry and calls()==36)
    for k,f in pairs(previous) do assert(j.recoveryFences[k]==f and J.validPaidCompleted(f)) end
    local interrupted=c.lease.pilot
    while calls()==36 and now<deadline do tick() end
    assert(calls()==37 and interrupted.unsettledFootprint and interrupted.settled==0)
    local target=interrupted.activeVertex
    assert(j.recoveryFences[target.key]==previous[target.key] and not J.validPaidDown(j.observations[target.key]))
    assert(A.beforeSave() and not A.active() and not A.copyActive() and not j.quarantined)
    assert(j.observations[target.key] and not j.observations[target.key].owned)
    assert(not J.validPaidFence(j.recoveryFences[target.key]))
    for k,f in pairs(remote) do assert(j.recoveryFences[k]==f and J.validPaidCompleted(f)) end
    assert(calls()==37)
    getWorldTranslation=oldTranslation;g_localPlayer=oldPlayer;g_farmlandManager=oldManager
    A.reset();RealismExtensionsTerrainRuntime=nil;g_server=nil
end)()
print("automatic local multi-COPY two-region lifecycle, fresh repeated DOWN/UP and reentry interruption: OK")

-- Explicit deeper regional profile: five measured increments, with
-- actual snapshot import mid-recovery (fresh runtime journal/planner,
-- no old work credit). Native grid and collision remain mocked.
;(function()
    local rt,o,sync,calls=runtimeFixture()
    local j=rt.geometryJournal;j.paidPairVerified=true
    local cfg=RealismExtensionsConfig.modules
    cfg.TerrainControlledWriteTrial=true;cfg.TerrainRecovery=true;cfg.TerrainCausalRecovery=true
    local tracker=RealismExtensionsTerrainPassTracker;tracker.shadowCloseErrors=0
    local oldPlayer,oldManager,oldTranslation=g_localPlayer,g_farmlandManager,getWorldTranslation
    local travel,active=0,0
    g_localPlayer={getCurrentVehicle=function()return {rootNode=1} end}
    getWorldTranslation=function(node)if node==1 then return 1,0,0 end;return travel,0,0 end
    g_currentMission.getFarmId=function()return 1 end
    g_farmlandManager={getFarmlandIdAtWorldPosition=function()return 7 end,
        getFarmlandOwner=function()return 1 end}
    tracker.getDiagnostics=function()return {passActive=active,shadowCloseErrors=0} end
    assert(not A.armCopy(rt,true,q,"COPY",true,false,false,true))
    assert(A.armCopy(rt,true,q,"COPY",true,false,true,true))
    local c=assert(P.currentCoordinator())
    local now=0
    local e={available=true,supportWidthM=0.85,footprintLengthM=0.30,
        dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
    for i=-2,12 do assert(o.planner:observe("deep:"..i,i*0.2,0,0.05,0,nil,e)) end
    local function tick()
        now=now+16;g_currentMission.time=now;A.update(rt,true);sync()
        assert(not c.closed,c.reason)
    end
    local function untilCondition(fn)
        local deadline=now+20000
        while not fn() and now<deadline do tick() end
        assert(fn(),A.copyStatus())
    end
    untilCondition(function()return c.count==1 and not c.lease end)
    local p
    for _,row in pairs(c.entries) do p=row.pilot end
    assert(p.deep and p.limit==15 and calls()==15 and p.state=="WAIT_WORK",A.copyStatus())
    for _,v in ipairs(p.selected) do
        assert(v.cap==5 and v.original-v.y==5*measured and J.validPaidDown(j.observations[v.key]))
    end
    local vehicle={rootNode=2}
    local id=0
    local function work(v)
        id=id+1;tracker.started=tracker.started+1;active=1
        local start=now+300
        local op={vehicle=vehicle,physicallyWorking=true,processedArea=1,speedKph=5,
            operationKind="CULTIVATOR",geometry={xs=v.x-0.5,zs=v.z-0.5,ux=1,uz=0,vx=0,vz=1},
            toolProfile={id="TEST",surfaceRegrade01=1}}
        local before=calls()
        for i=0,2 do
            now=start+i*300;g_currentMission.time=now;op.nowMs=now;travel=travel+0.5
            assert(A.observeWork(op,id));A.update(rt,true);assert(calls()==before)
        end
        assert(A.closeWork(vehicle,"CULTIVATOR",{passId=id,reason="INACTIVE",
            startedMs=start,lastActiveMs=now,distanceM=1.2})==1)
        active=0
    end
    local first=p.selected[1]
    work(first)
    untilCondition(function()return p.recoverySettled==1 and not p.sequence end)
    assert(J.validPaidPartial(j.recoveryFences[first.key]) and first.original-first.y==4*measured)
    assert(A.beforeSave() and not A.active() and not A.copyActive())
    local snapshot=assert(j:exportSnapshot())
    local oldJournal=j
    local loaded=J.new(999,{unitM=1,sample=function(x,z)return oldJournal:getHeight(x,z)end})
    assert(loaded:importSnapshot(snapshot))
    -- Pair verification fixture: disk manifest/identity tested separately.
    loaded.paidPairVerified=true
    assert(J.validPaidPartial(loaded.recoveryFences[first.key]) and loaded.recoveryFences[first.key]~=j.recoveryFences[first.key])
    j=loaded
    rt.geometryJournal=loaded
    rt.absoluteShadow=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    assert(A.armCopy(rt,true,q,"COPY",true,false,true))
    c=assert(P.currentCoordinator())
    untilCondition(function()return c.count==1 and not c.lease end)
    local resumed
    for _,row in pairs(c.entries) do resumed=row.pilot end
    assert(resumed.resumed and resumed.limit==14 and calls()==16)
    assert(not resumed.work.previewCredit(j,first.key,q))
    for i=1,100 do tick() end
    assert(calls()==16)
    local passes=0
    for _,v in ipairs(resumed.selected) do
        local remaining=v.cap
        local before=calls()
        -- Full-credit profile: one closed pass funds multiple independent
        -- settled nominal increments; don't manufacture a pass per q.
        work(v);passes=passes+1
        untilCondition(function()return v.original-v.y==measured and not c.lease end)
        assert(calls()==before+remaining-1 and remaining>=4)
        local acquired=c.stats.reacquired
        for i=1,400 do tick() end
        assert(calls()==before+remaining-1 and not c.lease and c.stats.reacquired==acquired)
        -- The measured terminal (sub-nominal q) retains its separate
        -- fresh work proof. It cannot be rounded up or replayed.
        work(v);passes=passes+1
        untilCondition(function()return v.y==v.original and not c.lease end)
        assert(calls()==before+remaining and J.validPaidCompleted(j.recoveryFences[v.key]))
    end
    assert(passes==6 and resumed.workClosedPasses==6)
    assert(c.stats.completed==1 and calls()==30 and j.observationCount==0 and j.recoveryFenceCount==3)
    assert(A.beforeSave() and not j.quarantined)
    getWorldTranslation=oldTranslation;g_localPlayer=oldPlayer;g_farmlandManager=oldManager
    A.reset();RealismExtensionsTerrainRuntime=nil;g_server=nil
end)()
print("deep COPY five-step deformation, partial snapshot reload, multi-increment pass and terminal wait: OK")

-- Real profile recovery across all three vertices per completed pass,
-- actual calibrated wheel model -> swept projection -> automatic deep
-- admission -> measured recovery. All engine IO remains mocked.
dofile("scripts/terrain/FootprintModel.lua")
dofile("scripts/terrain/TerrainPlasticYield.lua")
dofile("scripts/terrain/TerrainResponseModel.lua")
dofile("scripts/terrain/TillageRecoveryProfiles.lua")
local Profiles=RealismExtensionsTillageRecoveryProfiles
local Footprint=RealismExtensionsFootprintModel
local Model=RealismExtensionsTerrainResponseModel
local function profileCycle(profileId)
    local rt,o,sync,calls=runtimeFixture()
    -- Replace pre-funded fixture planner: only model-generated inputs.
    o.planner=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    rt.absoluteShadow=o.planner
    local j=rt.geometryJournal;j.paidPairVerified=true
    local cfg=RealismExtensionsConfig.modules
    cfg.TerrainControlledWriteTrial=true;cfg.TerrainRecovery=true;cfg.TerrainCausalRecovery=true
    local tracker=RealismExtensionsTerrainPassTracker;tracker.shadowCloseErrors=0
    local oldPlayer,oldManager,oldTranslation=g_localPlayer,g_farmlandManager,getWorldTranslation
    local travel,active=0,0
    g_localPlayer={getCurrentVehicle=function()return {rootNode=1} end}
    getWorldTranslation=function(node)if node==1 then return 1,0,0 end;return travel,0,0 end
    g_currentMission.getFarmId=function()return 1 end
    g_farmlandManager={getFarmlandIdAtWorldPosition=function()return 7 end,
        getFarmlandOwner=function()return 1 end}
    tracker.getDiagnostics=function()return {passActive=active,shadowCloseErrors=0} end
    assert(A.armCopy(rt,true,q,"COPY",true,false,true,true))
    local c=assert(P.currentCoordinator())
    local now=0
    local wheel={grounded=true,structuralRadiusM=0.75,supportWidthM=0.85,wheelLoadN=45000,
        wheelLoadMeasured=true,tirePressureBar=1.2,physicalGroundWetness=0.95,
        groundMudPotential=0.8,sinkDepthM=0.04,longitudinalSlip=0.35,lateralSlip=0.01,
        speedKph=6,wheelSurfaceSpeedMps=2.25}
    local f=Footprint.compute(wheel);assert(f.available)
    local opt={surfaceCategory="FIELD_SOFT",plasticYieldEnabled=true,surfaceDeformability01=1,
        absoluteMaxStaticRutDepthM=0.08,absoluteMaxSlipRutDepthM=0.18}
    local evidence={available=true,supportWidthM=f.supportWidthM,footprintLengthM=f.footprintLengthM,
        dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
    for i=-3,13 do
        local x=i*0.2;local id="model:"..i
        local m=Model.compute(wheel,f,nil,120,opt)
        assert(m.available and m.rutDepthM>0)
        assert(o.planner:observe(id,x,0,m.rutDepthM,0,m.nextHistory,evidence))
    end
    local function tick()
        now=now+16;g_currentMission.time=now;A.update(rt,true);sync()
        assert(not c.closed,c.reason)
    end
    local function untilCondition(fn,ms)
        local deadline=now+(ms or 20000)
        while not fn() and now<deadline do tick() end
        assert(fn(),A.copyStatus())
    end
    untilCondition(function()return c.count==1 and not c.lease end)
    local p
    for _,row in pairs(c.entries) do p=row.pilot end
    assert(p.deep and p.limit==15 and calls()==15 and p.state=="WAIT_WORK",A.copyStatus())
    local profile=Profiles.get(profileId)
    local vehicle={rootNode=2}
    local id=0
    local function work()
        id=id+1;tracker.started=tracker.started+1;active=1
        local start=now+300
        -- Full coverage of the entire three-vertex strip, measured movement.
        local op={vehicle=vehicle,physicallyWorking=true,processedArea=3,speedKph=5,
            operationKind="CULTIVATOR",geometry={xs=-0.5,zs=-0.5,ux=3,uz=0,vx=0,vz=1},
            toolProfile=profile}
        local before=calls()
        for i=0,2 do
            now=start+i*300;g_currentMission.time=now;op.nowMs=now;travel=travel+0.5
            assert(A.observeWork(op,id));A.update(rt,true);assert(calls()==before)
        end
        assert(A.closeWork(vehicle,"CULTIVATOR",{passId=id,toolProfileId=profileId,reason="INACTIVE",
            startedMs=start,lastActiveMs=now,distanceM=1.2})>0)
        active=0
    end
    local firstUp
    while c.count>0 and id<10 do
        work()
        -- Wait for all currently spendable credits. This includes time
        -- for the exclusive lease and any bounded cooldown.
        for i=1,1400 do tick() if c.count==0 then break end end
        assert(not c.lease)
        if id==1 then firstUp=p.recoverySettled end
    end
    assert(c.stats.completed==1 and calls()==30 and j.observationCount==0 and j.recoveryFenceCount==3,A.copyStatus())
    for _,v in ipairs(p.selected) do assert(v.y==v.original and J.validPaidCompleted(j.recoveryFences[v.key])) end
    print(string.format("PROFILE_CAL %s factor=%.2f firstUp=%d passes=%d DOWN=15 UP=15",profileId,profile.surfaceRegrade01,firstUp,id))
    assert(A.beforeSave() and not j.quarantined)
    getWorldTranslation=oldTranslation;g_localPlayer=oldPlayer;g_farmlandManager=oldManager
    A.reset();RealismExtensionsTerrainRuntime=nil;g_server=nil
    return id,firstUp
end
local plow,plowFirst=profileCycle("PLOW")
local cultivator,cultivatorFirst=profileCycle("CULTIVATOR")
local disc,discFirst=profileCycle("SHALLOW_DISC")
local harrow,harrowFirst=profileCycle("POWER_HARROW")
local subsoil,subsoilFirst=profileCycle("SUBSOILER")
assert(plowFirst>=cultivatorFirst and cultivatorFirst>=discFirst and discFirst>=harrowFirst and harrowFirst>=subsoilFirst)
assert(plow<=subsoil and cultivator<=subsoil)
print("model-driven regional lifecycle with real tillage profiles: OK")

-- Natural raster across the canonical x=2/3 seam. Each 3x3
-- region has just one funded target. Deep COPY may lower one,
-- but never invent a neighbor, or reuse old support after recovery.
;(function()
    local rt,o,sync,calls=runtimeFixture()
    o.planner=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    rt.absoluteShadow=o.planner
    local j=rt.geometryJournal;j.paidPairVerified=true
    local cfg=RealismExtensionsConfig.modules
    cfg.TerrainControlledWriteTrial=true;cfg.TerrainRecovery=true;cfg.TerrainCausalRecovery=true
    local tracker=RealismExtensionsTerrainPassTracker;tracker.shadowCloseErrors=0
    local oldPlayer,oldManager,oldTranslation=g_localPlayer,g_farmlandManager,getWorldTranslation
    local travel,active=0,0
    g_localPlayer={getCurrentVehicle=function()return {rootNode=1} end}
    getWorldTranslation=function(node)if node==1 then return 2,0,0 end;return travel,0,0 end
    g_currentMission.getFarmId=function()return 1 end
    g_farmlandManager={getFarmlandIdAtWorldPosition=function()return 7 end,
        getFarmlandOwner=function()return 1 end}
    tracker.getDiagnostics=function()return {passActive=active,shadowCloseErrors=0} end
    assert(A.armCopy(rt,true,0.0038910505836576,"COPY",true,false,true,true))
    local c=assert(P.currentCoordinator())
    local now=0
    local e={available=true,supportWidthM=0.85,footprintLengthM=0.30,
        dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
    for i=15,35 do assert(o.planner:observe("seam:"..i,i*0.1,0,0.05,0,nil,e)) end
    assert(o.planner:projectMain(2,0).researchTargetM>=2*q)
    assert(o.planner:projectMain(3,0).researchTargetM>=2*q)
    local function tick()
        now=now+16;g_currentMission.time=now;A.update(rt,true);sync()
        assert(not c.closed,c.reason)
    end
    local function untilCondition(fn)
        local deadline=now+30000
        while not fn() and now<deadline do tick() end
        assert(fn(),A.copyStatus())
    end
    local vehicle={rootNode=2}
    local id=0
    local function work(v)
        id=id+1;tracker.started=tracker.started+1;active=1
        local start=now+300
        local op={vehicle=vehicle,physicallyWorking=true,processedArea=1,speedKph=5,
            operationKind="CULTIVATOR",geometry={xs=v.x-0.5,zs=v.z-0.5,ux=1,uz=0,vx=0,vz=1},
            toolProfile={id="TEST",surfaceRegrade01=1}}
        local before=calls()
        for i=0,2 do
            now=start+i*300;g_currentMission.time=now;op.nowMs=now;travel=travel+0.5
            assert(A.observeWork(op,id));A.update(rt,true);assert(calls()==before)
        end
        assert(A.closeWork(vehicle,"CULTIVATOR",{passId=id,reason="INACTIVE",
            startedMs=start,lastActiveMs=now,distanceM=1.2})==1)
        active=0
    end
    local function pilot()
        untilCondition(function()return c.count==1 and not c.lease end)
        local p
        for _,row in pairs(c.entries) do p=row.pilot end
        assert(p.singleFallback and #p.selected==1 and p.limit==2 and p.state=="WAIT_WORK")
        return p,p.selected[1]
    end
    local function recover(p,v)
        for pass=1,2 do
            local goal=p.recoverySettled+1
            work(v);untilCondition(function()return p.recoverySettled==goal and not c.lease end)
        end
        assert(v.y==v.original and J.validPaidCompleted(j.recoveryFences[v.key]))
        assert(c.count==0)
    end
    local p,v=pilot()
    assert(calls()==2 and (v.x==2 or v.x==3) and v.z==0)
    recover(p,v);assert(calls()==4)
    local oldKey,oldFence=v.key,j.recoveryFences[v.key]
    local other=v.x==2 and 3 or 2
    -- Fresh wheel generation near the completed cell. First sample
    -- establishes baseline; no new write even if it reports old depth.
    for i=-5,5 do
        local id="next:"..i
        assert(o.planner:observe(id,other+i*0.1,0,0.02,0.08,{rutDepthM=0.02},e).state=="POST_COMPLETION_BASELINE")
    end
    for i=1,200 do tick() end
    assert(calls()==4 and j.recoveryFences[oldKey]==oldFence)
    for i=-5,5 do
        assert(o.planner:observe("next:"..i,other+i*0.1,0,0.06,0,{rutDepthM=0.06},e))
    end
    p,v=pilot()
    assert(v.x==other and p.reentry and p.grid[oldKey].fixedCompleted and calls()==6)
    assert(j.recoveryFences[oldKey]==oldFence and J.validPaidCompleted(oldFence))
    recover(p,v)
    assert(calls()==8 and j.observationCount==0 and j.recoveryFenceCount==2 and c.stats.completed==2)
    assert(j.recoveryFences[oldKey]==oldFence)
    -- Actual export/import: both completed fences survive. A new
    -- planner must discard pre-discovery demand and demand a new epoch.
    assert(A.beforeSave() and not j.quarantined)
    local oldJournal=j
    local snapshot=assert(j:exportSnapshot())
    local loaded=J.new(999,{unitM=1,sample=function(x,z)return oldJournal:getHeight(x,z)end})
    assert(loaded:importSnapshot(snapshot));loaded.paidPairVerified=true
    j=loaded;rt.geometryJournal=loaded
    o.planner=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    rt.absoluteShadow=o.planner
    local fixedKey=v.key
    local fixedFence=j.recoveryFences[fixedKey]
    local repeatX=other==2 and 3 or 2
    assert(A.armCopy(rt,true,0.0038910505836576,"COPY",true,false,true,true))
    c=assert(P.currentCoordinator())
    for i=-5,5 do assert(o.planner:observe("stale:"..i,repeatX+i*0.1,0,0.06,0,nil,e)) end
    untilCondition(function()return o.planner.completedEpochCount==2 end)
    for i=1,200 do tick() end
    assert(calls()==8 and c.count==0)
    for i=-5,5 do
        assert(o.planner:observe("reload:"..i,repeatX+i*0.1,0,0.02,0.08,nil,e).state=="POST_COMPLETION_BASELINE")
    end
    for i=-5,5 do assert(o.planner:observe("reload:"..i,repeatX+i*0.1,0,0.06,0,nil,e)) end
    p,v=pilot()
    assert(v.key==oldKey and p.reentry and p.grid[fixedKey].fixedCompleted and calls()==10)
    assert(j.stats.mainReentryDownSteps==1 and j.recoveryFences[fixedKey]==fixedFence)
    work(v);untilCondition(function()return p.recoverySettled==1 and not c.lease end)
    assert(J.validPaidPartial(j.recoveryFences[oldKey]) and calls()==11)
    -- Save midway through this mixed regional lifecycle, then recover
    -- only the remaining exact quantum on the normal shallow profile.
    assert(A.beforeSave() and not j.quarantined)
    local old2=j
    loaded=J.new(999,{unitM=1,sample=function(x,z)return old2:getHeight(x,z)end})
    assert(loaded:importSnapshot(assert(j:exportSnapshot())));loaded.paidPairVerified=true
    j=loaded;rt.geometryJournal=loaded
    rt.absoluteShadow=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    fixedFence=j.recoveryFences[fixedKey]
    assert(A.armCopy(rt,true,q,"COPY",true,false,true))
    c=assert(P.currentCoordinator())
    untilCondition(function()return c.count==1 and not c.lease end)
    for _,row in pairs(c.entries) do p=row.pilot end
    assert(p.resumed and #p.selected==1 and p.limit==1 and calls()==11)
    v=p.selected[1]
    assert(v.key==oldKey and not p.work.previewCredit(j,v.key,q))
    work(v);untilCondition(function()return c.count==0 end)
    assert(calls()==12 and j.observationCount==0 and j.recoveryFenceCount==2)
    assert(j.recoveryFences[fixedKey]==fixedFence and J.validPaidCompleted(j.recoveryFences[oldKey]))
    assert(A.beforeSave() and not j.quarantined)
    getWorldTranslation=oldTranslation;g_localPlayer=oldPlayer;g_farmlandManager=oldManager
    A.reset();RealismExtensionsTerrainRuntime=nil;g_server=nil
end)()
print("deep natural seam singleton, fixed completed neighbor and mixed reload/reentry lifecycle: OK")

-- A blocked candidate may yield the hint, not a native lease or
-- geometry permission. Another distant clear region can progress.
;(function()
    local rt,o,sync,calls=runtimeFixture()
    o.planner=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    rt.absoluteShadow=o.planner
    local j=rt.geometryJournal;j.paidPairVerified=true
    local cfg=RealismExtensionsConfig.modules
    cfg.TerrainControlledWriteTrial=true;cfg.TerrainRecovery=true;cfg.TerrainCausalRecovery=true
    local tracker=RealismExtensionsTerrainPassTracker;tracker.shadowCloseErrors=0
    local oldPlayer,oldManager,oldTranslation=g_localPlayer,g_farmlandManager,getWorldTranslation
    local blocked=true
    g_localPlayer={getCurrentVehicle=function()return {rootNode=1} end}
    getWorldTranslation=function()return 10,0,0 end
    g_currentMission.getFarmId=function()return 1 end
    g_farmlandManager={getFarmlandIdAtWorldPosition=function()return 7 end,
        getFarmlandOwner=function()return 1 end}
    RealismExtensionsLoadedContactRegistry.overlapsCircle=function(x,z,r,now)
        return blocked and x<9
    end
    assert(A.armCopy(rt,true,q,"COPY",true,false,true,true))
    local c=assert(P.currentCoordinator())
    local e={available=true,supportWidthM=0.85,footprintLengthM=0.30,
        dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
    for i=-2,12 do
        assert(o.planner:observe("waitA:"..i,i*0.2,0,0.05,0,nil,e))
    end
    local now=0
    local function tick()
        now=now+16;g_currentMission.time=now;A.update(rt,true);sync()
        assert(not c.closed,c.reason)
    end
    for i=1,80 do tick() end
    assert(calls()==0 and A.copySession.candidate and A.copySession.candidate.ix==1)
    for i=-2,12 do
        assert(o.planner:observe("clearB:"..i,18+i*0.2,0,0.05,0,nil,e))
    end
    local deadline=now+20000
    while (c.count==0 or c.lease) and now<deadline do tick() end
    assert(c.count==1 and not c.lease and calls()==15 and now<20000,A.copyStatus())
    assert(A.copySession.scheduler.stats.contactYields>=1)
    for _,row in pairs(c.entries) do
        assert(row.pilot.region.regionIx==19)
        for _,p in ipairs(row.pilot.selected) do assert(p.x>=18 and p.x<=20) end
    end
    blocked=false
    deadline=now+20000
    while (c.count<2 or c.lease) and now<deadline do tick() end
    assert(c.count==2 and not c.lease and calls()==30,A.copyStatus())
    assert(A.beforeSave() and not j.quarantined)
    getWorldTranslation=oldTranslation;g_localPlayer=oldPlayer;g_farmlandManager=oldManager
    A.reset();RealismExtensionsTerrainRuntime=nil;g_server=nil
end)()
print("local contact yield admits other clear region without weakening native guards: OK")

-- Real coordinator lifecycle: parked paid debt survives scope renewal,
-- no write on handoff, next local session uses a fresh immutable scope.
;(function()
    local rt,o,sync,calls=runtimeFixture()
    o.planner=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    rt.absoluteShadow=o.planner
    local j=rt.geometryJournal;j.paidPairVerified=true
    local cfg=RealismExtensionsConfig.modules
    cfg.TerrainControlledWriteTrial=true;cfg.TerrainRecovery=true;cfg.TerrainCausalRecovery=true
    local tracker=RealismExtensionsTerrainPassTracker;tracker.shadowCloseErrors=0
    local active=0
    tracker.getDiagnostics=function()return {passActive=active,shadowCloseErrors=0} end
    local oldPlayer,oldManager,oldTranslation=g_localPlayer,g_farmlandManager,getWorldTranslation
    local pos=0
    g_localPlayer={getCurrentVehicle=function()return {rootNode=1} end}
    getWorldTranslation=function()return pos,0,0 end
    g_currentMission.getFarmId=function()return 1 end
    g_farmlandManager={getFarmlandIdAtWorldPosition=function(_,x)return x>=100 and 8 or 7 end,
        getFarmlandOwner=function()return 1 end}
    RealismExtensionsLoadedContactRegistry.overlapsCircle=function()return false end
    assert(A.authorizePlaytest(q,"COPY"))
    assert(A.tryConfiguredCopy(rt,true))
    local c=assert(P.currentCoordinator())
    local s=assert(A.copySession);assert(s.continuous)
    local e={available=true,supportWidthM=0.85,footprintLengthM=0.30,
        dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
    for i=-2,12 do
        assert(o.planner:observe("first:"..i,i*0.2,0,0.05,0,nil,e))
    end
    local now=0
    local function tick()
        now=now+16;g_currentMission.time=now;A.update(rt,true);sync()
    end
    while (c.count==0 or c.lease) and now<20000 do tick() end
    assert(c.count==1 and not c.lease and calls()==15 and A.cleanHandoff(c),A.copyStatus())
    local count=j.observationCount;assert(count>0)
    assert(s.scope.parcelWide and A.scopeAllows(s.scope,40,1,1))
    assert(not A.scopeAllows(s.scope,100,1,1)) -- halo crosses parcel edge
    pos=40
    for i=1,150 do tick() end
    assert(A.copySession==s and not c.closed and not s.handoffRequested)
    -- Candidate far beyond the old radius is retained in bounded queue.
    o.planner:noteRegion(60,0,true)
    assert(o.planner.regionalSeen["61:1"])
    pos=120;active=1
    for i=1,150 do tick() end
    assert(A.copySession==s and not c.closed and calls()==15)
    assert(s.handoffRequested and s.gate=="HANDOFF_WAIT_WORK_CLOSE")
    active=0
    local deadline=now+6000
    while A.copySession==s and now<deadline do tick() end
    assert(c.closed and c.reason=="LOCAL_SCOPE_HANDOFF" and calls()==15 and j.observationCount==count and not j.quarantined)
    -- Save immediately in the clean gap (as in the live log).
    assert(A.beforeSave(true) and A.configuredCopy.pendingSave)
    A.afterSave(true,"gap-pair")
    local gapPersistence=RealismExtensionsTerrainPersistence
    RealismExtensionsTerrainPersistence={assessSaveState=function()return {pairStatus="MATCHED",reason="gap-pair"} end}
    deadline=now+10000
    while not A.copySession and now<deadline do tick() end
    RealismExtensionsTerrainPersistence=gapPersistence
    local nextSession=assert(A.copySession)
    assert(nextSession~=s and nextSession.scope.x==120 and nextSession.scope.farmland==8 and s.scope.x==0 and calls()==15)
    -- GIANTS temporarily points missionInfo to staging during save.
    -- Normal native authority MUST reject it; only close/readback may
    -- recognize a staging destination proven by the save session.
    local newC=assert(P.currentCoordinator())
    local info=g_currentMission.missionInfo
    local dir=info.savegameDirectory
    local oldPersistence=RealismExtensionsTerrainPersistence
    info.savegameDirectory="tempsavegame"
    RealismExtensionsTerrainPersistence={isStagingForSource=function(i,p)
        return i==info and i.savegameDirectory=="tempsavegame" and p==dir
    end}
    assert(not newC:valid() and A.cleanHandoff(newC,true))
    assert(A.beforeSave(true) and A.configuredCopy.pendingSave and not j.quarantined)
    A.afterSave(false,nil);assert(A.configuredCopy.cancelled)
    info.savegameDirectory=dir
    RealismExtensionsTerrainPersistence=oldPersistence
    A.cancelPlaytest()
    getWorldTranslation=oldTranslation;g_localPlayer=oldPlayer;g_farmlandManager=oldManager
    A.reset();RealismExtensionsTerrainRuntime=nil;g_server=nil
end)()
print("continuous COPY clean scope handoff retains settled paid debt: OK")

-- Focused handoff arbitration: an open pass never closes its observers;
-- funded credit drains first, but blocked funded credit has a bounded wait.
;(function()
    local oldMission,oldPlayer,oldManager,oldTranslation=g_currentMission,g_localPlayer,g_farmlandManager,getWorldTranslation
    local m={time=0,getFarmId=function()return 1 end};g_currentMission=m
    g_localPlayer={getCurrentVehicle=function()return {rootNode=1} end}
    getWorldTranslation=function()return 40,0,0 end
    g_farmlandManager={getFarmlandIdAtWorldPosition=function()return 7 end,getFarmlandOwner=function()return 1 end}
    local active,funded,closed=1,true,false
    local j={observationCount=1,stats={}}
    local c={j=j,expectedCount=1,entries={},valid=function()return true end,
        idleJournal=function()return true end,hasFundedRecovery=function()return funded end,
        close=function(self,why)closed=true;self.closed=true;self.reason=why;return true end}
    local state={mission=m,armed=true};A.configuredCopy=state
    local s={continuous=true,playtestState=state,mission=m,started=0,scope={x=0,z=0,farm=1,farmland=7,manager=g_farmlandManager},
        tracker={getDiagnostics=function()return {passActive=active,shadowCloseErrors=0} end},rt={},j=j,planner={}}
    A.copySession=s
    assert(A.maybeHandoff(s,c,0) and not closed)
    active=0
    assert(A.maybeHandoff(s,c,1000) and not closed and s.handoffFundedSince==1000)
    assert(A.maybeHandoff(s,c,2000) and not closed)
    assert(A.maybeHandoff(s,c,30000) and not closed)
    assert(A.maybeHandoff(s,c,31000) and closed and not state.armed)
    assert(not A.copySession and j.observationCount==1)
    A.configuredCopy=nil
    g_currentMission,g_localPlayer,g_farmlandManager,getWorldTranslation=oldMission,oldPlayer,oldManager,oldTranslation
end)()
print("continuous handoff drains closed-pass funded recovery before bounded clean rollover: OK")

-- Regression for the live 51-66.75% raster candidates. Real accumulated
-- swept contact geometry; no mocked projection, no manufactured width.
;(function()
    local rt,o,sync,calls=runtimeFixture()
    o.planner=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    rt.absoluteShadow=o.planner
    local j=rt.geometryJournal;j.paidPairVerified=true
    local cfg=RealismExtensionsConfig.modules
    cfg.TerrainControlledWriteTrial=true;cfg.TerrainRecovery=true;cfg.TerrainCausalRecovery=true
    RealismExtensionsTerrainPassTracker.shadowCloseErrors=0
    local oldPlayer,oldManager,oldTranslation=g_localPlayer,g_farmlandManager,getWorldTranslation
    g_localPlayer={getCurrentVehicle=function()return {rootNode=1} end}
    getWorldTranslation=function()return 1,0,0 end
    g_currentMission.getFarmId=function()return 1 end
    g_farmlandManager={getFarmlandIdAtWorldPosition=function()return 7 end,getFarmlandOwner=function()return 1 end}
    RealismExtensionsLoadedContactRegistry.overlapsCircle=function()return false end
    local function drive(z,width,tag)
        local e={available=true,supportWidthM=width,footprintLengthM=0.30,
            dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
        for i=-3,13 do
            assert(o.planner:observe(tag..":"..i,i*0.2,z,0.08,0,nil,e))
        end
    end
    drive(0,0.65,"majority")
    drive(15,0.45,"minority")
    local before=assert(o.planner:projectMain(1,0))
    assert(before.sweptCoverage01>0.5 and before.sweptCoverage01<0.75 and not before.researchTargetM)
    assert(A.authorizePlaytest(q,"COPY"))
    assert(A.tryConfiguredCopy(rt,true))
    local selected=assert(o.planner:projectMain(1,0))
    assert(selected.majorityShallow and selected.researchTargetM==2*q and selected.sweptProjectedDepthM>=2*q)
    local narrow=assert(o.planner:projectMain(1,15))
    assert(narrow.sweptCoverage01<0.5 and not narrow.researchTargetM)
    local patch=assert(o.planner:planMainPatch(1,1,1,q,0.02))
    for _,v in ipairs(patch.points) do assert(v.steps<=2) end
    local c=assert(P.currentCoordinator())
    local now=0
    while (c.count==0 or c.lease) and now<30000 do
        now=now+16;g_currentMission.time=now;A.update(rt,true);sync()
        assert(not c.closed,c.reason)
    end
    assert(c.count==1 and not c.lease and calls()>0 and calls()<=6,A.copyStatus())
    for _,row in pairs(c.entries) do
        for _,v in ipairs(row.pilot.selected) do
            assert(v.cap==2 and v.settled==2 and J.validPaidDown(j.observations[v.key]))
            assert(v.original-v.y<=2*q+1e-9)
        end
    end
    A.cancelPlaytest()
    assert(not o.planner:projectMain(1,0).researchTargetM and not j.quarantined)
    getWorldTranslation=oldTranslation;g_localPlayer=oldPlayer;g_farmlandManager=oldManager
    A.reset();RealismExtensionsTerrainRuntime=nil;g_server=nil
end)()
print("continuous majority raster shallow paid DOWN; minority refused; manual threshold unchanged: OK")

-- Real continuous mission integration beyond the old four-observer cap.
-- All six independently paid patches coexist. A distant implement pass
-- reaches exactly one region, and the first parked region remains
-- recoverable after newer DOWN leases have settled.
;(function()
    local rt,o,sync,calls=runtimeFixture()
    o.planner=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    rt.absoluteShadow=o.planner
    local j=rt.geometryJournal;j.paidPairVerified=true
    local cfg=RealismExtensionsConfig.modules
    cfg.TerrainControlledWriteTrial=true;cfg.TerrainRecovery=true;cfg.TerrainCausalRecovery=true
    local tracker=RealismExtensionsTerrainPassTracker;tracker.shadowCloseErrors=0
    local active=0
    tracker.getDiagnostics=function()return {passActive=active,shadowCloseErrors=0} end
    local oldPlayer,oldManager,oldTranslation=g_localPlayer,g_farmlandManager,getWorldTranslation
    local pos,travel=0,0
    g_localPlayer={getCurrentVehicle=function()return {rootNode=1} end}
    getWorldTranslation=function(node)if node==2 then return travel,0,0 end;return pos,0,0 end
    g_currentMission.getFarmId=function()return 1 end
    g_farmlandManager={getFarmlandIdAtWorldPosition=function()return 7 end,getFarmlandOwner=function()return 1 end}
    RealismExtensionsLoadedContactRegistry.overlapsCircle=function()return false end
    assert(A.authorizePlaytest(q,"COPY"))
    assert(A.tryConfiguredCopy(rt,true))
    local c=assert(P.currentCoordinator())
    assert(c.indexed and c.observerLimit==128)
    local e={available=true,supportWidthM=0.85,footprintLengthM=0.30,
        dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
    local now=0
    local function tick()
        now=now+16;g_currentMission.time=now;A.update(rt,true);sync()
        assert(not c.closed,c.reason)
    end
    local first,last
    for region=1,6 do
        pos=(region-1)*18
        for i=-2,12 do
            assert(o.planner:observe("scale:"..region..":"..i,pos+i*0.2,0,0.05,0,nil,e))
        end
        local deadline=now+30000
        while (c.count<region or c.lease) and now<deadline do tick() end
        assert(c.count==region and not c.lease and calls()==15*region,A.copyStatus())
        last=c.entries[region].pilot
        first=first or last
    end
    assert(c.stats.peakObservers==6 and j.observationCount==18)
    local v=first.selected[1]
    local vehicle={rootNode=2}
    local pass=0
    local function work(v)
        pass=pass+1;tracker.started=tracker.started+1;active=1
        local start=now+300
        local op={vehicle=vehicle,physicallyWorking=true,processedArea=1,speedKph=5,
            operationKind="CULTIVATOR",geometry={xs=v.x-0.5,zs=v.z-0.5,ux=1,uz=0,vx=0,vz=1},
            toolProfile={id="TEST",surfaceRegrade01=1}}
        local n=calls();local dispatched=c.stats.workDispatches
        for i=0,2 do
            now=start+i*300;g_currentMission.time=now;op.nowMs=now;travel=travel+0.5
            assert(A.observeWork(op,pass));A.update(rt,true);assert(calls()==n)
        end
        assert(c.stats.workDispatches==dispatched+3)
        assert(A.closeWork(vehicle,"CULTIVATOR",{passId=pass,reason="INACTIVE",
            startedMs=start,lastActiveMs=now,distanceM=1.2})==1)
        active=0
    end
    work(v)
    -- Identical repeat masks contribute travel, not additional coverage.
    assert(first.workEvents==3 and first.workHitEvents==1 and (last.workEvents or 0)==0)
    local deadline=now+20000
    while (first.recoverySettled<5 or c.lease) and now<deadline do tick() end
    -- A measured terminal residue may require a fresh pass after the
    -- last transfer; do not weaken the exact terminal funding rule.
    if v.y~=v.original then
        assert(not c.lease and first.recoverySettled>0)
        work(v)
        deadline=now+20000
        while (first.recoverySettled<5 or c.lease) and now<deadline do tick() end
    end
    assert(first.recoverySettled==5 and v.y==v.original and J.validPaidCompleted(j.recoveryFences[v.key]),A.copyStatus())
    assert(c.count==6 and j.observationCount==17 and calls()==95)
    -- Other paid vertices and parked references did not change.
    for _,p in ipairs(last.selected) do assert(J.validPaidDown(j.observations[p.key])) end
    assert(A.beforeSave() and not j.quarantined and not next(c.workIndex))
    A.cancelPlaytest()
    getWorldTranslation=oldTranslation;g_localPlayer=oldPlayer;g_farmlandManager=oldManager
    A.reset();RealismExtensionsTerrainRuntime=nil;g_server=nil
end)()
print("continuous sparse parked roster: six paid regions, indexed local pass, oldest region recovers: OK")

-- A shallow, naturally modeled and already paid rut may deepen on
-- a new wider/heavier sweep. Replay, old demand and any local tillage
-- must not become another DOWN. The original paid chain stays intact.
;(function()
    local rt,o,sync,calls=runtimeFixture()
    o.planner=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    rt.absoluteShadow=o.planner
    local j=rt.geometryJournal;j.paidPairVerified=true
    local cfg=RealismExtensionsConfig.modules
    cfg.TerrainControlledWriteTrial=true;cfg.TerrainRecovery=true;cfg.TerrainCausalRecovery=true
    local tracker=RealismExtensionsTerrainPassTracker;tracker.shadowCloseErrors=0
    local active,travel=0,0
    tracker.getDiagnostics=function()return {passActive=active,shadowCloseErrors=0} end
    local oldPlayer,oldManager,oldTranslation=g_localPlayer,g_farmlandManager,getWorldTranslation
    g_localPlayer={getCurrentVehicle=function()return {rootNode=1} end}
    getWorldTranslation=function(node)if node==2 then return travel,0,0 end;return 1,0,0 end
    g_currentMission.getFarmId=function()return 1 end
    g_farmlandManager={getFarmlandIdAtWorldPosition=function()return 7 end,getFarmlandOwner=function()return 1 end}
    RealismExtensionsLoadedContactRegistry.overlapsCircle=function()return false end
    assert(A.authorizePlaytest(q,"COPY"))
    assert(A.tryConfiguredCopy(rt,true))
    local c=assert(P.currentCoordinator())
    local function drive(width,depth)
        local e={available=true,supportWidthM=width,footprintLengthM=0.30,
            dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
        for i=-3,13 do
            assert(o.planner:observe("grow:"..i,i*0.2,0,depth,0,nil,e))
        end
    end
    local now=0
    local function tick()
        now=now+16;g_currentMission.time=now;A.update(rt,true);sync()
        assert(not c.closed,c.reason)
    end
    local function advance(ms)
        local deadline=now+ms
        while now<deadline do tick() end
    end
    drive(0.65,0.04)
    local deadline=now+30000
    while (c.count==0 or c.lease) and now<deadline do tick() end
    assert(c.count==1 and not c.lease,A.copyStatus())
    local p
    for _,row in pairs(c.entries) do p=row.pilot end
    assert(#p.selected>=2 and p:canDeepen())
    local before=calls()
    local original={}
    for _,v in ipairs(p.selected) do
        assert(v.cap==2 and J.validPaidDown(v.owner))
        original[v.key]=v.original
    end
    advance(6000)
    assert(calls()==before)
    drive(0.65,0.04);advance(6000)
    assert(calls()==before and c.stats.progressiveDown==0)
    drive(0.90,0.075)
    advance(18000)
    assert(c.stats.progressiveDown>=1 and calls()==before+c.stats.progressiveDown,A.copyStatus())
    assert(c.count==1 and not c.lease and not j.quarantined)
    local target
    for _,v in ipairs(p.selected) do
        assert(v.original==original[v.key] and v.owner.preREHeightM==v.original
            and J.validPaidDown(v.owner) and v.owner.paidSteps==v.cap and v.cap<=5)
        if v.cap>2 then target=v end
    end
    assert(target)
    local after=calls()
    drive(0.90,0.075);advance(6000)
    assert(calls()==after)
    -- Even one local working event disables this no-work growth path.
    local vehicle={rootNode=2}
    local start=now+300
    local op={vehicle=vehicle,physicallyWorking=true,processedArea=1,speedKph=5,
        operationKind="CULTIVATOR",geometry={xs=target.x-0.5,zs=target.z-0.5,ux=1,uz=0,vx=0,vz=1},
        toolProfile={id="TEST",surfaceRegrade01=1}}
    tracker.started=tracker.started+1;active=1
    for i=0,2 do
        now=start+i*300;g_currentMission.time=now;op.nowMs=now;travel=travel+0.5
        assert(A.observeWork(op,1));A.update(rt,true);assert(calls()==after)
    end
    assert(not p:canDeepen())
    assert(A.closeWork(vehicle,"CULTIVATOR",{passId=1,reason="INACTIVE",startedMs=start,lastActiveMs=now,distanceM=1.2})==1)
    active=0
    local cap=target.cap
    advance(20000)
    -- Measured terminal closure may require a distinct fresh pass.
    if target.y~=target.original then
        start=now+300;tracker.started=tracker.started+1;active=1
        for i=0,2 do
            now=start+i*300;g_currentMission.time=now;op.nowMs=now;travel=travel+0.5
            assert(A.observeWork(op,2));A.update(rt,true)
        end
        assert(A.closeWork(vehicle,"CULTIVATOR",{passId=2,reason="INACTIVE",startedMs=start,lastActiveMs=now,distanceM=1.2})==1)
        active=0;advance(20000)
    end
    assert(target.y==target.original and J.validPaidCompleted(j.recoveryFences[target.key]),A.copyStatus())
    assert(calls()==after+cap and not j.quarantined)
    assert(A.beforeSave())
    A.cancelPlaytest()
    getWorldTranslation=oldTranslation;g_localPlayer=oldPlayer;g_farmlandManager=oldManager
    A.reset();RealismExtensionsTerrainRuntime=nil;g_server=nil
end)()
print("continuous progressive paid DOWN: no replay, fresh broad growth, immutable original, causal UP: OK")

-- Paired reload of a partial and a paid DOWN in the same patch.
-- Use actual native model, settle, work and snapshot import lifecycle.
;(function()
    local rt,o,sync,calls=runtimeFixture()
    local cfg=RealismExtensionsConfig.modules
    cfg.TerrainControlledWriteTrial=true;cfg.TerrainRecovery=true;cfg.TerrainCausalRecovery=true
    local tracker=RealismExtensionsTerrainPassTracker;tracker.shadowCloseErrors=0
    local active,travel=0,0
    tracker.getDiagnostics=function()return {passActive=active,shadowCloseErrors=0} end
    local oldPlayer,oldManager,oldTranslation=g_localPlayer,g_farmlandManager,getWorldTranslation
    g_localPlayer={getCurrentVehicle=function()return {rootNode=1} end}
    getWorldTranslation=function(node)if node==2 then return travel,0,0 end;return 1,0,0 end
    g_currentMission.getFarmId=function()return 1 end
    g_farmlandManager={getFarmlandIdAtWorldPosition=function()return 7 end,getFarmlandOwner=function()return 1 end}
    RealismExtensionsLoadedContactRegistry.overlapsCircle=function()return false end
    local j=rt.geometryJournal;j.paidPairVerified=true
    o.planner=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    rt.absoluteShadow=o.planner
    local function drive(width,depth)
        local e={available=true,supportWidthM=width,footprintLengthM=0.30,
            dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
        for i=-3,13 do assert(rt.absoluteShadow:observe("reloadgrow:"..i,i*0.2,0,depth,0,nil,e)) end
    end
    assert(A.authorizePlaytest(q,"COPY"));assert(A.tryConfiguredCopy(rt,true))
    local c=assert(P.currentCoordinator())
    local now=0
    local function tick()
        now=now+16;g_currentMission.time=now;A.update(rt,true);sync()
        assert(not c.closed,c.reason)
    end
    local function untilTest(f,ms)
        local deadline=now+ms
        while not f() and now<deadline do tick() end
        assert(f(),A.copyStatus())
    end
    local function wait(ms)local deadline=now+ms;while now<deadline do tick() end end
    drive(0.65,0.04)
    untilTest(function()return c.count==1 and not c.lease end,30000)
    local p
    for _,row in pairs(c.entries) do p=row.pilot end
    assert(#p.selected>=2)
    local v=p.selected[1];local k=v.key;local original=v.original
    local vehicle={rootNode=2}
    local function work(v,id,factor)
        local start=now+300;tracker.started=tracker.started+1;active=1
        local op={vehicle=vehicle,physicallyWorking=true,processedArea=1,speedKph=5,
            operationKind="CULTIVATOR",geometry={xs=v.x-0.5,zs=v.z-0.5,ux=1,uz=0,vx=0,vz=1},
            toolProfile={id="TEST",surfaceRegrade01=factor}}
        for i=0,2 do
            now=start+i*300;g_currentMission.time=now;op.nowMs=now;travel=travel+0.5
            assert(A.observeWork(op,id));A.update(rt,true)
        end
        assert(A.closeWork(vehicle,"CULTIVATOR",{passId=id,reason="INACTIVE",startedMs=start,
            lastActiveMs=now,distanceM=1.2})==1)
        active=0
    end
    work(v,1,0.75)
    untilTest(function()return p.recoverySettled==1 and not c.lease end,20000)
    assert(J.validPaidPartial(j.recoveryFences[k]))
    assert(not p.work.canBeginGrowth(j,p.b)) -- fractional credit blocks new DOWN
    assert(A.beforeSave() and not j.quarantined);A.cancelPlaytest()
    local old=j
    j=J.new(999,{unitM=1,sample=function(x,z)return old:getHeight(x,z)end})
    assert(j:importSnapshot(assert(old:exportSnapshot())));j.paidPairVerified=true
    rt.geometryJournal=j
    rt.absoluteShadow=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    assert(A.authorizePlaytest(q,"COPY"));assert(A.tryConfiguredCopy(rt,true))
    c=assert(P.currentCoordinator())
    untilTest(function()return c.count==1 and not c.lease end,30000)
    for _,row in pairs(c.entries) do p=row.pilot end
    assert(p.resumed and p.grid[k].fence and p.grid[k].original==original)
    local before=calls()
    wait(4000);assert(calls()==before)
    drive(0.90,0.075)
    untilTest(function()return c.stats.continuationDown>0 and not c.lease end,30000)
    untilTest(function()return not j.recoveryFences[k] and not c.lease end,30000)
    v=p.grid[k]
    assert(v.original==original and J.validPaidDown(j.observations[k])
        and j.observations[k].paidSteps>=2 and j.observations[k].preREHeightM==original)
    wait(10000)
    before=calls()
    drive(0.90,0.075);wait(6000);assert(calls()==before)
    assert(not j.quarantined and not c.lease)
    -- Fresh causal work can still fully recover the new epoch.
    work(v,2,1)
    wait(20000)
    if v.y~=v.original then work(v,3,1);wait(20000) end
    assert(v.y==v.original and J.validPaidCompleted(j.recoveryFences[k]),A.copyStatus())
    assert(A.beforeSave() and not j.quarantined)
    A.cancelPlaytest()
    getWorldTranslation=oldTranslation;g_localPlayer=oldPlayer;g_farmlandManager=oldManager
    A.reset();RealismExtensionsTerrainRuntime=nil;g_server=nil
end)()
print("paid continuation after paired reload: partial fence retired only on settled new DOWN; replay denied; causal UP: OK")

-- Strong profile is independently opt-in, bounded by real raster
-- funding and physical shape; standard COPY can recover its saved debt.
;(function()
    local rt,o,sync,calls=runtimeFixture()
    o.planner=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    rt.absoluteShadow=o.planner
    local j=rt.geometryJournal;j.paidPairVerified=true
    local cfg=RealismExtensionsConfig.modules
    cfg.TerrainControlledWriteTrial=true;cfg.TerrainRecovery=true;cfg.TerrainCausalRecovery=true
    local tracker=RealismExtensionsTerrainPassTracker;tracker.shadowCloseErrors=0
    local active,travel=0,0
    tracker.getDiagnostics=function()return {passActive=active,shadowCloseErrors=0} end
    local oldPlayer,oldManager,oldTranslation=g_localPlayer,g_farmlandManager,getWorldTranslation
    g_localPlayer={getCurrentVehicle=function()return {rootNode=1} end}
    getWorldTranslation=function(node)if node==2 then return travel,0,0 end;return 0,0,0 end
    g_currentMission.getFarmId=function()return 1 end
    g_farmlandManager={getFarmlandIdAtWorldPosition=function()return 7 end,getFarmlandOwner=function()return 1 end}
    RealismExtensionsLoadedContactRegistry.overlapsCircle=function()return false end
    assert(A.authorizePlaytest(q,"COPY",true));assert(A.tryConfiguredCopy(rt,true))
    assert(A.copySession.strong)
    local c=assert(P.currentCoordinator())
    local e={available=true,supportWidthM=.9,footprintLengthM=.3,dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
    for i=-3,13 do assert(o.planner:observe("strong:"..i,i*.2,0,.09,0,nil,e)) end
    local now=0
    local function tick()
        now=now+16;g_currentMission.time=now;A.update(rt,true);sync()
        assert(not c.closed,c.reason)
    end
    local function untilTest(f,ms)
        local deadline=now+ms
        while not f() and now<deadline do tick() end
        assert(f(),A.copyStatus())
    end
    untilTest(function()return c.count==1 and not c.lease end,60000)
    local p
    for _,row in pairs(c.entries) do p=row.pilot end
    assert(p.strong and p.gradient==.04 and p.limit>15 and p.limit<=40)
    local v=p.selected[1];local k=v.key;local original=v.original
    assert(v.cap>5 and v.cap<=10 and J.validPaidDown(j.observations[k]))
    local cap=v.cap
    assert(A.beforeSave() and not j.quarantined);A.cancelPlaytest()
    local old=j
    j=J.new(999,{unitM=1,sample=function(x,z)return old:getHeight(x,z)end})
    assert(j:importSnapshot(assert(old:exportSnapshot())));j.paidPairVerified=true
    rt.geometryJournal=j;rt.absoluteShadow=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    assert(A.authorizePlaytest(q,"COPY"));assert(A.tryConfiguredCopy(rt,true))
    c=assert(P.currentCoordinator())
    untilTest(function()return c.count==1 and not c.lease end,30000)
    for _,row in pairs(c.entries) do p=row.pilot end
    assert(p.resumed and not p.strong and p.maxVertexSteps==5 and p.grid[k].cap==cap)
    v=p.grid[k]
    local before=calls()
    local vehicle={rootNode=2}
    local function work(id)
        local start=now+300;tracker.started=tracker.started+1;active=1
        local op={vehicle=vehicle,physicallyWorking=true,processedArea=1,speedKph=5,
            operationKind="CULTIVATOR",geometry={xs=v.x-.5,zs=v.z-.5,ux=1,uz=0,vx=0,vz=1},
            toolProfile={id="TEST",surfaceRegrade01=1}}
        for i=0,2 do
            now=start+i*300;g_currentMission.time=now;op.nowMs=now;travel=travel+.5
            assert(A.observeWork(op,id));A.update(rt,true)
        end
        assert(A.closeWork(vehicle,"CULTIVATOR",{passId=id,reason="INACTIVE",startedMs=start,lastActiveMs=now,distanceM=1.2})==1)
        active=0
    end
    for pass=1,3 do
        if v.y==original then break end
        work(pass)
        local deadline=now+30000
        while now<deadline do tick() end
    end
    assert(v.y==original and J.validPaidCompleted(j.recoveryFences[k]),A.copyStatus())
    assert(calls()==before+cap and A.beforeSave() and not j.quarantined)
    A.cancelPlaytest()
    getWorldTranslation=oldTranslation;g_localPlayer=oldPlayer;g_farmlandManager=oldManager
    A.reset();RealismExtensionsTerrainRuntime=nil;g_server=nil
end)()
print("strong continuous COPY: broader funded depth, paired reload, standard-profile exact recovery: OK")

-- Drive the actual tillage callback, work context, pass tracker and career
-- observer. Use RE save/load with a simulated engine and XML filesystem.
local function finishCycle(fullPlow,continuous,packerPath)
    local rt,o,sync,calls=runtimeFixture()
    dofile("scripts/terrain/TerrainWorkContext.lua")
    local tracker=dofile("scripts/terrain/TerrainPassTracker.lua")
    dofile("scripts/terrain/TerrainRecovery.lua")
    local recovery=RealismExtensionsTerrainRecovery
    local cfg=RealismExtensionsConfig.modules
    cfg.TerrainControlledWriteTrial=true;cfg.TerrainRecovery=true;cfg.TerrainCausalRecovery=true
    local oldPlayer,oldManager,oldTranslation=g_localPlayer,g_farmlandManager,getWorldTranslation
    g_localPlayer={getCurrentVehicle=function()return {rootNode=1} end}
    g_currentMission.getFarmId=function()return 1 end
    g_farmlandManager={getFarmlandIdAtWorldPosition=function()return 7 end,getFarmlandOwner=function()return 1 end}
    local now,travel,width=0,0,1
    local c,p,v,k
    local offset,diagonal=0,false
    getWorldTranslation=function(node)
        if node==2 then return 0,0,travel end
        if diagonal then
            -- A 14x14 bounding box with only a thin worked diagonal.
            if node==3 then return -3.5,0,-6.5+offset end
            if node==4 then return  7.5,0, 4.5+offset end
            if node==5 then return -5.5,0,-4.5+offset end
        end
        if node==3 then return v.x-.5,0,v.z-.5+offset end
        if node==4 then return v.x-.5+width,0,v.z-.5+offset end
        if node==5 then return v.x-.5,0,v.z+.5+offset end
        return 0,0,0
    end
    local j=rt.geometryJournal
    local files=dofile("tests/terrain_xml_fixture.lua")
    dofile("scripts/terrain/SpatialHistory.lua")
    dofile("scripts/terrain/TerrainPersistence.lua")
    local store=RealismExtensionsTerrainPersistence
    local info=g_currentMission.missionInfo
    local staged=fullPlow and not continuous
    local conflicts=0
    info.savegameDirectory="/profile/savegame3"
    local sample=j.sample
    g_terrainNode=999
    getTerrainHeightAtWorldPos=function(node,x,y,z)
        assert(node==999 and y==0)
        return sample(math.tointeger(x) or x,math.tointeger(z) or z)
    end
    local function newHistory()
        return RealismExtensionsSpatialHistory.new({cellSizeM=0.2,maxCells=100})
    end
    local history=newHistory()
    history:commit(0,0,{rutDepthM=0.03,passCount=7})
    assert(store.beginSaveSession(info))
    local function roundTrip()
        local count=calls()
        local path=store.getGeometryPath(info)
        local previous=files[path]
        local source=info.savegameDirectory
        if staged then info.savegameDirectory="/profile/tempsavegame" end
        local ok,n,_,_,id,mode=store.saveSession(info,history,j,true)
        assert(ok and n==1 and id,tostring(n))
        assert(mode==(staged and "GIANTS_STAGING" or "DIRECT"))
        if staged then
            -- The game, not RE, promotes the two newly written files.
            local sh,sg=store.getPath(info),store.getGeometryPath(info)
            info.savegameDirectory=source
            assert(files[path]==previous and files[sh] and files[sg])
            files[store.getPath(info)],files[path]=files[sh],files[sg]
            files[sh],files[sg]=nil,nil
        end
        store.resetSaveSession()
        if previous and previous[store.GEOMETRY_ROOT.."#savePairId"]~=id then
            -- A torn promotion must block admission and leave both members intact.
            conflicts=conflicts+1
            local latest,mechanical=files[path],files[store.getPath(info)]
            files[path]=previous
            assert(store.inspectSavePair(info)=="CONFLICT")
            assert(store.beginSaveSession(info))
            local blocked=J.new(999,{unitM=1,sample=sample})
            assert(not store.load(info,newHistory()))
            assert(not store.loadGeometryJournal(info,blocked,true))
            assert(blocked.quarantined and not blocked.paidPairVerified)
            assert(not store.saveSession(info,history,blocked,true))
            assert(files[path]==previous and files[store.getPath(info)]==mechanical)
            store.resetSaveSession()
            files[path]=latest
        end
        local assessment=store.assessSaveState(info)
        assert(assessment.pairStatus=="MATCHED" and assessment.reason==id)
        assert(store.beginSaveSession(info,assessment))
        history=newHistory()
        local loaded,rows,expected=store.load(info,history)
        assert(loaded and rows==1 and expected and history:get(0,0).passCount==7,tostring(rows))
        j=J.new(999,{unitM=1,sample=sample})
        assert(store.loadGeometryJournal(info,j,expected))
        assert(j.paidPairVerified and not j.quarantined and calls()==count)
        rt.geometryJournal=j
    end
    roundTrip()
    local function tick()
        now=now+16;g_currentMission.time=now;A.update(rt,true);sync()
        assert(not c.closed,c.reason)
    end
    local function ready()
        local deadline=now+60000
        while (c.count~=1 or c.lease) and now<deadline do tick() end
        assert(c.count==1 and not c.lease,A.copyStatus())
        for _,entry in pairs(c.entries) do p=entry.pilot end
        v=k and p.grid[k] or p.selected[1]
        assert(v and p.state=="WAIT_WORK")
        k=v.key
    end
    rt.absoluteShadow=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    assert(A.authorizePlaytest(q,"COPY",true));assert(A.tryConfiguredCopy(rt,true))
    c=assert(P.currentCoordinator())
    local e={available=true,supportWidthM=.9,footprintLengthM=.3,dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
    for i=-3,13 do assert(rt.absoluteShadow:observe("finish:"..i,i*.2,0,.044,0,nil,e)) end
    ready()
    assert(v.cap==10 and J.validPaidDown(j.observations[k]))
    local original,before=v.original,calls()
    local controls,targets={},{}
    for _,a in ipairs(p.selected) do
        if a==v or packerPath then targets[a.key]=a
        else controls[a.key]=a.y end
    end
    if packerPath then assert(#p.selected==3 and v.x==0) end
    local function reload()
        local y=v.y
        assert(A.beforeSave() and not j.quarantined);A.cancelPlaytest()
        roundTrip()
        rt.absoluteShadow=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
        assert(A.authorizePlaytest(q,"COPY"));assert(A.tryConfiguredCopy(rt,true))
        c=assert(P.currentCoordinator())
        ready()
        assert(p.resumed and v.y==y and v.original==original and not p.work.previewCredit(j,k,q))
    end
    local vehicle={rootNode=2,getLastSpeed=function()return 6 end}
    local area={start=3,width=4,height=5}
    local function work(profileId,span,atClose)
        local n=calls()
        width=packerPath and 3 or span
        diagonal=packerPath=="BOTH" and profileId=="POWER_HARROW"
        local packer=profileId=="PLOW_PACKER"
        vehicle.spec_plowPacker=packer and {} or nil
        local plow=profileId=="PLOW" or (packer and packerPath=="PLOW")
        local both=packer and packerPath=="BOTH"
        local callback=plow and recovery.processPlowArea or recovery.processCultivatorArea
        local spec={isWorking=true,isPowerHarrow=profileId=="POWER_HARROW",useDeepMode=false}
        if plow then vehicle.spec_plow=spec else vehicle.spec_cultivator=spec end
        if both then vehicle.spec_plow=spec end
        for i=1,3 do
            now=now+300;g_currentMission.time=now;travel=travel+.5
            if packerPath then offset=(i-2)*.5 end
            callback(vehicle,function()return 0,1 end,area,300)
            if both then recovery.processPlowArea(vehicle,function()return 0,1 end,area,300) end
            A.update(rt,true)
            local prior=p.work.previewCredit(j,k,q)
            assert(not c.closed and calls()==n)
            if continuous and profileId=="POWER_HARROW" then
                assert(prior and prior.creditM==0 and prior.passes==1)
            else
                assert(not prior)
            end
        end
        spec.isWorking=false
        if atClose then atClose() end
        callback(vehicle,function()return 0,0 end,area,16)
        if both then recovery.processPlowArea(vehicle,function()return 0,0 end,area,16) end
        assert(tracker.lastSummary.toolProfileId==profileId and tracker.lastSummary.reason=="INACTIVE")
        assert(calls()==n)
        return p.work.previewCredit(j,k,q)
    end
    local function settle(steps)
        local deadline=now+30000
        while now<deadline do tick() end
        assert(calls()==before+steps*(packerPath and 3 or 1) and not c.lease and not j.quarantined,A.copyStatus())
        for id,a in pairs(targets) do
            assert(a.original-p.grid[id].y==(10-steps)*measured)
        end
        for id,y in pairs(controls) do assert(p.grid[id].y==y and J.validPaidDown(j.observations[id])) end
    end
    if not continuous then reload() end
    local closePlow=A.closeWork
    if packerPath=="CULTIVATOR" then
        -- The base 90% estimate alone must never prove a measured plow step.
        local function rejectPacker(atClose)
            local result=assert(work("PLOW_PACKER",1,atClose))
            assert(result.creditM==9*measured and result.passes==1)
            for id in pairs(targets) do assert(p.work.credits[id].plowDepthM==nil) end
            A.closeWork=closePlow
            reload()
            assert(calls()==before)
        end
        rejectPacker(function()vehicle.spec_plowPacker={} end)
        rejectPacker(function()
            A.closeWork=function(implement,kind,summary)
                local copy={}
                for name,value in pairs(summary) do copy[name]=value end
                copy.operationKind="PLOW"
                return closePlow(implement,kind,copy)
            end
        end)
        local resolve=Profiles.resolve
        Profiles.resolve=function()return {id="PLOW_PACKER",surfaceRegrade01=.90} end
        rejectPacker()
        Profiles.resolve=resolve
    end
    if not fullPlow then
        -- Keep the two-level regression for a pass without a verified closing profile.
        A.closeWork=function(vehicle,kind,summary)
            local copy={}
            for name,value in pairs(summary) do if name~="toolProfileId" then copy[name]=value end end
            return closePlow(vehicle,kind,copy)
        end
    end
    local plow=assert(work(packerPath and "PLOW_PACKER" or "PLOW",1))
    A.closeWork=closePlow
    assert(plow.passes==1 and plow.creditM==9*measured and measured<q)
    if packerPath=="BOTH" then assert(p.work.stats.creditOverlap==3) end
    if fullPlow then
        local check=p.work.plowContinuation
        local checked=false
        p.work.plowContinuation=function(journal,key,quantum,budget)
            local step=check(journal,key,quantum,budget)
            if step and not checked then
                local f=j.recoveryFences[key]
                local credit=p.work.credits[key]
                assert(step==measured and credit.creditM==step)
                credit.creditM=step-1e-10
                assert(not check(journal,key,quantum,budget))
                credit.creditM=step
                f.paidLastRaiseM=step-1e-10
                assert(not check(journal,key,quantum,budget))
                f.paidLastRaiseM=step
                checked=true
            end
            return step
        end
        settle(9)
        p.work.plowContinuation=check
        assert(checked and p.work.previewCredit(j,k,q).creditM==0)
    else
        settle(8)
        reload()
        local two=assert(work("POWER_HARROW",1))
        assert(two.creditM==2*measured*.55)
        settle(9)
    end
    if not continuous then reload() end
    assert(J.validPaidPartial(j.recoveryFences[k]))
    if not fullPlow then
        local edge=assert(work("POWER_HARROW",.875))
        assert(edge.creditM==measured*.55*.875)
        settle(9)
        reload()
        assert(work("SHALLOW_DISC",1).creditM==measured*.65)
        settle(9)
        reload()
        local resolve=Profiles.resolve
        Profiles.resolve=function()return {id="POWER_HARROW",surfaceRegrade01=.55,surfaceFinish01=1} end
        assert(work("POWER_HARROW",1).creditM==measured*.55)
        Profiles.resolve=resolve
        settle(9)
        reload()
        -- An incomplete closing report cannot claim the finishing allowance.
        local close=A.closeWork
        A.closeWork=function(vehicle,kind,summary)
            local copy={}
            for name,value in pairs(summary) do if name~="toolProfileId" then copy[name]=value end end
            return close(vehicle,kind,copy)
        end
        local incomplete=assert(work("POWER_HARROW",1))
        A.closeWork=close
        assert(incomplete.creditM==measured*.55,"missing closing tool identity")
        settle(9)
        reload()
        local harrow=Profiles.get("POWER_HARROW")
        local changed=work("POWER_HARROW",1,function()harrow.surfaceFinish01=.99 end)
        harrow.surfaceFinish01=1
        assert(changed.creditM==measured*.55)
        settle(9)
        reload()
        local fence=j.recoveryFences[k]
        local unsealed=work("POWER_HARROW",1,function()fence.paidLastRaiseM=nil end)
        fence.paidLastRaiseM=measured
        assert(unsealed.creditM==measured*.55)
        settle(9)
        reload()
        local owner=j.observations[k]
        assert(not work("POWER_HARROW",1,function()owner.owned=false end))
        owner.owned=true
        settle(9)
        reload()
    end
    local finish=assert(work("POWER_HARROW",1))
    assert(finish.creditM==measured and finish.passes==(continuous and 2 or 1),"full harrow pass stranded a measured terminal step")
    settle(10)
    assert(J.validPaidCompleted(j.recoveryFences[k]) and not j.observations[k])
    assert(A.beforeSave() and not j.quarantined);A.cancelPlaytest()
    roundTrip()
    assert(J.validPaidCompleted(j.recoveryFences[k]) and not j.observations[k])
    for id,a in pairs(targets) do
        assert(j:getHeight(a.x,a.z)==a.original and J.validPaidCompleted(j.recoveryFences[id]))
    end
    assert(conflicts==(continuous and 1 or fullPlow and 3 or 4),conflicts)
    for id,y in pairs(controls) do
        assert(J.validPaidDown(j.observations[id]) and j.observations[id].observedHeightM==y)
    end
    store.resetSaveSession()
    getWorldTranslation=oldTranslation;g_localPlayer=oldPlayer;g_farmlandManager=oldManager
    A.reset();RealismExtensionsTerrainRuntime=nil;g_server=nil
end
finishCycle(true,true)
finishCycle(true,false)
finishCycle(false,false)
finishCycle(true,false,"CULTIVATOR")
finishCycle(true,false,"PLOW")
finishCycle(true,true,"BOTH")
print("PLOW + PLOW_PACKER: one credit across tillage callbacks, paired reload and POWER_HARROW finish: OK")
