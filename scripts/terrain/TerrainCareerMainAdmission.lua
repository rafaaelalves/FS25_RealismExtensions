-- Bounded mission-owned MAIN admission scheduler. This is the actual
-- career journal and planner, NEVER a promoted private trial ledger.
-- No setter, native queue submission, pass credit or production write
-- permission. A prepared snapshot expires at the end of inspection.
RealismExtensionsTerrainCareerMainAdmission=RealismExtensionsTerrainCareerMainAdmission or {}
local A=RealismExtensionsTerrainCareerMainAdmission
A.VERSION=15
A.LOCAL_CONTACT_YIELD_MS=2500
A.LOCAL_CONTACT_RETRY_MS=5000
A.COPY_LOCAL_RADIUS_M=30
A.COPY_SEARCH_MS=1800000
A.COPY_POLL_MS=1000
A.COPY_CANDIDATE_MS=30000
A.COPY_CLEAR_MS=500
A.HANDOFF_FUNDED_WAIT_MS=30000
A.INTERVAL_MS=5000
A.SCAN_LIMIT=32
A.REGION_HINT_CAP=32
A.REGION_LANE_CAP=24
A.REGION_HINT_TTL_MS=120000
A.SAVED_RESCAN_MS=60000
local function finite(v)return type(v)=="number" and v==v and math.abs(v)~=math.huge end
local function key(x,z)return tostring(x)..":"..tostring(z) end
local function integer(v)return finite(v) and v==math.floor(v) and math.abs(v)<=999996 end

-- Mission-local scheduling hints only. No journal objects, budgets,
-- preflight snapshots, callbacks or native permissions are kept here.
-- A bounded roster alternates live demand and paid recovery and rechecks
-- everything from current state on each visit.
local Scheduler={}
function A.newRegionalScheduler()
    return setmetatable({entries={},count=0,serial=0,lastLane="LIVE",
        stats={offered=0,duplicates=0,full=0,expired=0,visited=0,live=0,saved=0,
            blocked=0,recovery=0,fresh=0,retired=0,replaced=0,contactYields=0}}, {__index=Scheduler})
end
function Scheduler:remove(k)
    if self.entries[k] then self.entries[k]=nil;self.count=self.count-1 end
end
function Scheduler:prune(now)
    for k,e in pairs(self.entries) do
        if now-e.seenMs>=A.REGION_HINT_TTL_MS then
            self:remove(k);self.stats.expired=self.stats.expired+1
        end
    end
end
function Scheduler:offer(ix,iz,lane,now)
    if not integer(ix) or not integer(iz) or not finite(now)
        or (lane~="LIVE" and lane~="SAVED") then return false end
    self:prune(now)
    self.stats.offered=self.stats.offered+1
    local k=key(ix,iz)
    local e=self.entries[k]
    if e then
        e.seenMs=now
        if lane=="SAVED" then e.lane="SAVED" end
        self.stats.duplicates=self.stats.duplicates+1
        return true
    end
    local laneCount,victim=0,nil
    for _,other in pairs(self.entries) do
        if other.lane==lane then
            laneCount=laneCount+1
            -- Only replace a previously reviewed hint, never its debt,
            -- and never take capacity from the other discovery lane.
            if other.lastReviewedMs and (not victim
                or other.lastReviewedMs<victim.lastReviewedMs
                or (other.lastReviewedMs==victim.lastReviewedMs and other.serial<victim.serial)) then
                victim=other
            end
        end
    end
    if self.count>=A.REGION_HINT_CAP or laneCount>=A.REGION_LANE_CAP then
        if not victim then self.stats.full=self.stats.full+1;return false end
        self:remove(victim.key);self.stats.replaced=self.stats.replaced+1
    end
    self.serial=self.serial+1
    self.entries[k]={key=k,ix=ix,iz=iz,lane=lane,seenMs=now,
        dueMs=now,serial=self.serial,visits=0}
    self.count=self.count+1
    return true
end
function Scheduler:pick(now)
    self:prune(now)
    local preferred=self.lastLane=="SAVED" and "LIVE" or "SAVED"
    local best,alternate
    local function earlier(a,b)
        return not b or a.dueMs<b.dueMs or (a.dueMs==b.dueMs and a.serial<b.serial)
    end
    for _,e in pairs(self.entries) do
        if e.dueMs<=now then
            if e.lane==preferred then
                if earlier(e,best) then best=e end
            elseif earlier(e,alternate) then alternate=e end
        end
    end
    local e=best or alternate
    if e then
        self.lastLane=e.lane;e.visits=e.visits+1
        self.stats.visited=self.stats.visited+1
        local lane=e.lane=="SAVED" and "saved" or "live"
        self.stats[lane]=self.stats[lane]+1
    end
    return e
end
function Scheduler:hasDueOther(e,now,eligible)
    for _,other in pairs(self.entries) do
        if other~=e and other.dueMs<=now and now-other.seenMs<A.REGION_HINT_TTL_MS
            and (not eligible or eligible(other)) then return true end
    end
    return false
end
function Scheduler:review(e,result,report,now)
    if not e or self.entries[e.key]~=e then return false end
    -- Only scalar diagnosis survives; a new notification must not bypass
    -- cooldown, and a previous success is never an execution permit.
    e.lastState=result.state;e.lastReason=result.reason;e.lastReviewedMs=now
    if result.state=="WAIT_LOCAL_CONTACT" then
        self.stats.contactYields=self.stats.contactYields+1
        e.dueMs=now+A.LOCAL_CONTACT_RETRY_MS
    elseif result.state=="BLOCKED" then
        self.stats.blocked=self.stats.blocked+1;e.dueMs=now+30000
    elseif result.state=="RECOVERY_REFERENCE_READY" then
        self.stats.recovery=self.stats.recovery+1;e.lane="SAVED";e.dueMs=now+15000
    elseif result.state=="FRESH_MODEL_REGION" and report
        and ((report.broad or 0)>0 or (report.insufficientBroad or 0)>0
            or (report.fineOnly or 0)>0 or (report.projectionErrors or 0)>0) then
        self.stats.fresh=self.stats.fresh+1;e.lane="LIVE";e.dueMs=now+15000
    else
        self:remove(e.key);self.stats.retired=self.stats.retired+1
    end
    return true
end

-- Local COPY scope is a test-only authorization, never a production soil rule.
-- Use the same native farmland queries as TerrainMaintenancePolicy. An owned
-- parcel is intentionally stricter than contract/access permissions.
local function controlledPosition(m)
    -- FS25's local player owns vehicle occupancy, not BaseMission.
    -- Never fall back to stale mission vehicle pointers or on-foot positions.
    local player=g_localPlayer
    if not m or not player then return nil,nil,"NO_LOCAL_PLAYER" end
    if type(player.getCurrentVehicle)~="function" then return nil,nil,"PLAYER_VEHICLE_API_UNAVAILABLE" end
    local ok,vehicle=pcall(player.getCurrentVehicle,player)
    if not ok then return nil,nil,"PLAYER_VEHICLE_QUERY_FAILED" end
    if not vehicle then return nil,nil,"PLAYER_NOT_IN_VEHICLE" end
    local node=vehicle.rootNode
    if not node or node==0 or type(getWorldTranslation)~="function" then
        return nil,nil,"VEHICLE_ROOT_UNAVAILABLE"
    end
    local translated,x,_,z=pcall(getWorldTranslation,node)
    if not translated or not finite(x) or not finite(z) then
        return nil,nil,"VEHICLE_POSITION_UNAVAILABLE"
    end
    return x,z,"LOCAL_PLAYER_VEHICLE"
end
local function farmAt(m,manager,x,z)
    if not m or not manager or type(m.getFarmId)~="function"
        or type(manager.getFarmlandIdAtWorldPosition)~="function"
        or type(manager.getFarmlandOwner)~="function" then return nil end
    local ok,farm,id,owner=pcall(function()
        local f=m:getFarmId()
        local i=manager:getFarmlandIdAtWorldPosition(x,z)
        if not finite(i) or i<=0 then return f,i,nil end
        return f,i,manager:getFarmlandOwner(i)
    end)
    local noOwner=FarmlandManager and FarmlandManager.NO_OWNER_FARM_ID or 0
    if ok and finite(farm) and farm>0 and farm~=noOwner and owner==farm
        and finite(id) and id>0 then return farm,id end
end
function A.makeLocalScope(m,radius)
    local x,z,source=controlledPosition(m)
    if not x then return nil,"LOCAL_CONTROLLED_VEHICLE_REQUIRED:"..source end
    local manager=g_farmlandManager
    local farm,id=farmAt(m,manager,x,z)
    if not farm then return nil,string.format("LOCAL_OWNED_PARCEL_REQUIRED vehicle=(%.2f,%.2f)",x,z) end
    return {mission=m,manager=manager,x=x,z=z,radius=radius,farm=farm,farmland=id,source=source}
end
function A.scopeAllows(scope,ix,iz,u,positionOnly)
    if not scope then return true end
    if not integer(ix) or not integer(iz) or not finite(u) or u<=0 then return false,"LOCAL_REGION_INVALID" end
    -- Fresh targets are in the inner 3x3; their union of 7x7 halos
    -- fits within center +/-4 vertices. Include half-cell outer margin.
    local dx=math.abs(ix*u-scope.x)+4.5*u
    local dz=math.abs(iz*u-scope.z)+4.5*u
    if not scope.parcelWide and dx*dx+dz*dz>scope.radius*scope.radius then return false,"OUTSIDE_LOCAL_RADIUS" end
    if positionOnly then return true end
    if scope.mission~=g_currentMission or scope.manager~=g_farmlandManager then return false,"LOCAL_ACCESS_CONTEXT_CHANGED" end
    -- Conservative sampled parcel test; one farm/owner lookup, then a
    -- bounded grid of parcel IDs. Do not query the entire grid every frame.
    local m,manager=scope.mission,scope.manager
    local ok,allowed=pcall(function()
        if m:getFarmId()~=scope.farm or manager:getFarmlandOwner(scope.farmland)~=scope.farm then return false end
        for x=-4.5,4.5,0.5 do for z=-4.5,4.5,0.5 do
            if manager:getFarmlandIdAtWorldPosition((ix+x)*u,(iz+z)*u)~=scope.farmland then return false end
        end end
        return true
    end)
    if not ok or not allowed then return false,"LOCAL_PARCEL_BOUNDARY_OR_ACCESS" end
    return true
end

-- Existing physical debt and unknown references are intentionally
-- separate from new virtual model demand. Reconstruct a recovery-only
-- ledger for a single 7x7 neighborhood; never seed a global map quantum
-- from a stored row. Any bad reference blocks only this neighborhood.
function A.inspectRegion(j,ix,iz,now)
    local J,B=RealismExtensionsTerrainGeometryJournal,RealismExtensionsTerrainQuantizedHeightBudget
    local out={region=key(ix,iz),state="BLOCKED",reason="JOURNAL_UNAVAILABLE",
        down=0,partial=0,completed=0,unknown=0,checked=0,
        doesNotWrite=true,authorizesMainWrite=false}
    local function stop(why,k)out.reason=why;out.blockedKey=k;return out end
    if not J or not B or type(j)~="table" or j.quarantined
        or not finite(j.unitM) or j.unitM<=0 or not finite(now)
        or not integer(ix) or not integer(iz)
        or j.pendingCount~=0 or j.reservedObservationSlots~=0 then return out end
    local refs={}
    local q
    for x=ix-3,ix+3 do for z=iz-3,iz+3 do
        local k=key(x,z)
        local o,f=j.observations[k],j.recoveryFences[k]
        out.checked=out.checked+1
        if j.pendingByVertex[k] or j.recoveryProofs[k] then return stop("LOCAL_PENDING",k) end
        if o or f then
            if j.paidPairVerified~=true then return stop("PAIRED_PROVENANCE_REQUIRED",k) end
            local kind,row
            if f then
                if J.validPaidCompleted(f) and o==nil then kind="completed"
                elseif J.validPaidPartial(f) and o and o.owned==true
                    and o.x==f.x and o.z==f.z and o.preREHeightM==f.originalY
                    and o.observedHeightM==f.observedHeightM then kind="partial" end
                row=f
            elseif J.validPaidDown(o) then kind="down";row=o end
            if not kind then out.unknown=out.unknown+1;return stop("LOCAL_UNCERTIFIED_REFERENCE",k) end
            if row.x~=x*j.unitM or row.z~=z*j.unitM then return stop("LOCAL_COORDINATE_MISMATCH",k) end
            if j:getHeight(row.x,row.z)~=row.observedHeightM then return stop("LOCAL_HEIGHT_CHANGED",k) end
            if q and q~=row.paidQuantumM then return stop("LOCAL_QUANTUM_MISMATCH",k) end
            q=row.paidQuantumM
            refs[#refs+1]={key=k,kind=kind}
            out[kind]=out[kind]+1
        end
    end end
    if #refs==0 then
        out.state="FRESH_MODEL_REGION";out.reason="NATIVE_ADMISSION_REQUIRED"
        return out
    end
    local budget,why=B.new({quantumM=q,clock=function()return now end})
    if not budget then return stop(why or "LOCAL_BUDGET_UNAVAILABLE") end
    local depth=0
    for _,ref in ipairs(refs) do
        local ok,reason
        if ref.kind=="down" then ok,reason=budget:seedSettledPersisted(j,ref.key)
        elseif ref.kind=="partial" then ok,reason=budget:seedSettledPartial(j,ref.key)
        else ok,reason=budget:seedSettledCompleted(j,ref.key) end
        if not ok then return stop(reason or "LOCAL_SEED_REFUSED",ref.key) end
        local entry=budget.entries[ref.key]
        if not entry or entry.restoredRecoveryOnly~=true or entry.debtM~=0 or entry.pending then
            return stop("LOCAL_SEED_INVARIANT",ref.key)
        end
        depth=depth+entry.committedM
    end
    -- This is a read-only *candidate* budget, not runtime.absoluteHeightBudget.
    -- Do not retain it across mission ticks or use it as an actuator permit.
    out.state=(out.down+out.partial)>0 and "RECOVERY_REFERENCE_READY" or "COMPLETED_REFERENCES_ONLY"
    out.reason="FRESH_WORK_AND_NATIVE_ADMISSION_REQUIRED"
    out.savedQuantumM=q;out.depthSumM=depth
    return out
end

-- One explicit authoritative copied-save DOWN transaction, not an
-- automatic enable switch. No console command until career UP is wired.
-- The existing private experiment remains independent.
local function regionalCoordinator()
    local P=RealismExtensionsTerrainRegionalPilot
    return P and P.currentCoordinator and P.currentCoordinator()
end
function A.active() return A.transaction~=nil or regionalCoordinator()~=nil end
function A.copyActive() return A.copySession~=nil end
local function logCopy(s,msg)
    if s and s.gate~=msg then
        s.gate=msg
        -- Keep the exact current gate for scheduling and explicit status.
        -- Only suppress repeated/transient waiting messages in the log.
        local waiting=msg:match("^MULTI WAIT") or msg:match("^MULTI YIELD")
            or msg:match("^WAIT_") or msg:match("^SCAN_")
        local now=s.mission and s.mission.time
        if waiting and finite(now) then
            if s.lastWaitLogMs and now>=s.lastWaitLogMs and now-s.lastWaitLogMs<10000 then
                return
            end
            s.lastWaitLogMs=now
        end
        if type(print)=="function" then print("RE Terrain Career COPY | "..msg) end
    end
end
local function stopCopy(why)
    local s=A.copySession
    if s then
        logCopy(s,"STOPPED "..tostring(why))
        A.lastCopy={state="STOPPED",reason=why,checked=s.checked,refused=s.refused,
            region=s.region,mode=s.mode,scope=s.scope,fixture=s.fixture,skipped=s.skipped or 0,
            multi=s.multi,stats=s.coordinator and s.coordinator.stats or nil,
            contactYields=s.scheduler and s.scheduler.stats.contactYields or 0,
            settledDown=s.multi and ((s.j.stats.mainSettledDownSteps or 0)-s.startDown) or nil,
            settledUp=s.multi and ((s.j.stats.mainSettledUpSteps or 0)-s.startUp) or nil}
        if s.scope and s.planner.regionalScope==s.scope then s.planner.regionalScope=nil end
        A.copySession=nil
    end
end
-- A continuous session may renew ONLY when all observers are parked
-- and no native lease, unsettled footprint or foreign ledger delta exists.
function A.cleanHandoff(c,forSave)
    if not c or c.closed or c.lease or not c:valid(forSave==true) or not c:idleJournal()
        or c.j.observationCount~=c.expectedCount then return false end
    for _,e in pairs(c.entries) do
        local p=e.pilot
        if p.state~="WAIT_WORK" or p.sequence or p.unsettledFootprint then return false end
    end
    return true
end
-- A save may interrupt a lease that has not attempted its next native
-- setter. Keep the stricter parked-only handoff for moving scope.
-- No rearm when a physical footprint is still awaiting settlement,
-- when observation counts changed, or when any sequence attempted I/O.
function A.cleanSaveBoundary(c)
    if A.cleanHandoff(c,true) then return true end
    if not c or c.closed or not c.lease or not c:valid(true) or not c:idleJournal()
        or c.j.observationCount~=c.expectedCount then return false end
    local found=false
    for _,e in pairs(c.entries) do
        local p=e.pilot
        if not p or p.unsettledFootprint then return false end
        if e==c.lease then
            found=true
            if p.state~="READY" and p.state~="SETTLING" and p.state~="WAIT_WORK"
                and p.state~="GROWING" and p.state~="RECOVERING" then return false end
            if p.sequence and (p.sequence.attempts~=0 or p.sequence.verified~=0
                or p.sequence.settled~=0 or p.sequence.state~="READY") then return false end
        elseif p.state~="WAIT_WORK" or p.sequence then return false end
    end
    return found
end
function A.beforeSave(isSave)
    local c=regionalCoordinator()
    local s=A.copySession
    local state=A.configuredCopy
    -- An actual save may permit later reactivation, but only for an
    -- idle verified continuous session and after promoted pair readback.
    if state and state.mission==g_currentMission then
        state.pendingSave=nil
        local rt=RealismExtensionsTerrainRuntime
        local j=rt and rt.geometryJournal
        local cleanGap=not s and not c and not A.transaction and state.cleanGap
            and not state.cancelled and not state.armed and j and j==state.gapJournal
            and j.observationCount==state.gapCount and j.paidPairVerified==true
            and not j.quarantined and not rt.nativeDamageQuarantined
            and j.pendingCount==0 and j.reservedObservationSlots==0
            and next(j.pendingByVertex)==nil and next(j.recoveryProofs)==nil
        state.cleanGap=nil;state.gapJournal=nil;state.gapCount=nil
        if isSave==true and ((s and s.playtestState==state and s.continuous
            and A.cleanSaveBoundary(c)) or cleanGap) then
            state.pendingSave={id=nil,mission=state.mission,polls=0}
            state.savePoll=nil
        else state.armed=true;state.cancelled=true end
    end
    local coordinatorSafe=not c or c:close("CAREER_SAVE_INTERRUPTED_COORDINATOR")
    if not coordinatorSafe and state then state.pendingSave=nil;state.cancelled=true;state.armed=true end
    stopCopy("SAVE_OR_CANCEL_REARM_REQUIRED")
    local t=A.transaction
    if not t then return coordinatorSafe end
    t.pilot:abort("CAREER_SAVE_INTERRUPTED_TRANSACTION")
    A.lastTransaction=t.pilot:status()
    A.transaction=nil
    return coordinatorSafe and not t.pilot.j.quarantined
end
function A.afterSave(pairSaved,id)
    local state=A.configuredCopy
    if not state or not state.pendingSave then return end
    if pairSaved~=true or type(id)~="string" or id=="" then
        state.pendingSave=nil;state.cancelled=true;state.armed=true
        print("RE Terrain Career Playtest | SAVE_PAIR_REFUSED; no automatic rearm")
        return
    end
    state.pendingSave.id=id
    print("RE Terrain Career Playtest | WAIT_PROMOTED_PAIR "..id)
end
function A.reset()
    if A.active() or A.copySession then A.beforeSave() end
    A.current=nil;A.lastTransaction=nil;A.lastCopy=nil
end
local function startAuthoritative(rt,loaded,report,quantum,confirmation,resume,coordinator)
    local m=g_currentMission
    local info=m and m.missionInfo
    local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules
    local F,P=RealismExtensionsTerrainRegionalPreflight,RealismExtensionsTerrainRegionalPilot
    local j=rt and rt.geometryJournal
    local p=rt and rt.absoluteShadow
    local tracker=RealismExtensionsTerrainPassTracker
    local qp,sp=RealismExtensionsTerrainNativeQueueProbe,RealismExtensionsTerrainNativeSpatialProbe
    local ray=RealismExtensionsTerrainWheelCollisionProbe
    local tr=RealismExtensionsTerrainControlledWriteTrial
    local cal=RealismExtensionsTerrainAbsoluteSetterCalibration
    local regional=RealismExtensionsTerrainRegionalSession
    local setter=setTerrainHeightAtWorldPos
    local session=A.copySession
    local fixture=not resume and session and session.fixture==true and session.scope~=nil
        and session.rt==rt and session.candidate==report
        and report.state=="RECOVERY_FIXTURE_ONLY"
    if confirmation~="COPY" or not loaded or A.transaction or not F or not P
        or rt~=RealismExtensionsTerrainRuntime or not j or not p or not info
        or info.isValid~=true or type(info.mapId)~="string" or info.mapId==""
        or type(info.savegameDirectory)~="string" or info.savegameDirectory==""
        or (m.missionDynamicInfo and m.missionDynamicInfo.isMultiplayer==true) or info.isMultiplayer==true
        or not cfg or cfg.TerrainDeformation~=true or cfg.TerrainPermanentActuator~="SHADOW"
        or not tracker or not qp or not sp or not qp.owner or not sp.owner
        or not qp.stats or not sp.stats or not ray or type(ray.scanMainRay)~="function"
        or not tr or not cal or cal.used or (regional and regional.isSearching())
        or type(setter)~="function" or not finite(quantum) or quantum<0.003 or quantum>0.006
        or type(report)~="table" or not integer(report.regionIx) or not integer(report.regionIz)
        or (not resume and not fixture and report.state~="SAMPLED_NOT_AUTHORIZED") then
        return false,"CAREER_COPY_CONTEXT_REQUIRED"
    end
    local directory,map,terrain,writer=info.savegameDirectory,info.mapId,m.terrainRootNode,rt.writer
    local qo,so,qs,ss=qp.owner,sp.owner,qp.stats,sp.stats
    local starts,sub,direct,queued=tracker.started,qs.submissions,ss.directSubmissions,ss.queueSubmissions
    local scan=ray.scanMainRay
    local contacts=RealismExtensionsLoadedContactRegistry
    local overlap=contacts and contacts.overlapsCircle
    if type(overlap)~="function" or not finite(starts) or not finite(sub) or not finite(direct) or not finite(queued) then
        return false,"CAREER_OBSERVER_COUNTS_UNAVAILABLE"
    end
    local function context()return F.runtimeContext(rt,tracker.getDiagnostics()) end
    local function sessionValid()
        return g_currentMission==m and m.missionInfo==info and info.isValid==true
            and info.mapId==map and info.savegameDirectory==directory and m.terrainRootNode==terrain
            and RealismExtensionsTerrainRuntime==rt and rt.geometryJournal==j
            and rt.absoluteShadow==p and rt.writer==writer
            and RealismExtensionsConfig.modules==cfg and cfg.TerrainDeformation==true
            and cfg.TerrainPermanentActuator=="SHADOW"
            and g_server~=nil and not cal.used and tr.isSinglePlayer()
            and not (m.missionDynamicInfo and m.missionDynamicInfo.isMultiplayer==true)
            and info.isMultiplayer~=true
            and (not regional or not regional.isSearching())
            and RealismExtensionsTerrainNativeQueueProbe==qp and RealismExtensionsTerrainNativeSpatialProbe==sp
            and qp.owner==qo and sp.owner==so and qp.stats==qs and sp.stats==ss
            and RealismExtensionsTerrainPassTracker==tracker
            and RealismExtensionsLoadedContactRegistry==contacts and contacts.overlapsCircle==overlap
            and RealismExtensionsTerrainControlledWriteTrial==tr
            and RealismExtensionsTerrainAbsoluteSetterCalibration==cal
            and RealismExtensionsTerrainRegionalSession==regional
            and RealismExtensionsTerrainWheelCollisionProbe==ray and ray.scanMainRay==scan
            and setTerrainHeightAtWorldPos==setter
    end
    local scope=A.copySession and A.copySession.scope
    if coordinator and (not session or not session.multi or session.coordinator~=coordinator
        or not scope or not A.scopeAllows(scope,report.regionIx,report.regionIz,j.unitM)) then
        return false,"MULTI_COPY_SCOPE_REQUIRED"
    end
    local function scopedAccess()
        if not scope then return true end
        if scope.mission~=g_currentMission or scope.manager~=g_farmlandManager then return false end
        local farm,id=farmAt(scope.mission,scope.manager,scope.x,scope.z)
        return farm==scope.farm and id==scope.farmland
    end
    local function exclusive()
        local x=context()
        return sessionValid() and scopedAccess() and x.server and x.shadow and x.trialIdle and x.workIdle and x.writerIdle
            and x.observersIntact() and qs.submissions==sub and ss.directSubmissions==direct
            and ss.queueSubmissions==queued and tracker.started==starts
    end
    local clearSince,clearCounts
    local function prepareRecovery()
        if not sessionValid() or not scopedAccess() then return false end
        local x=context()
        local reason=not x.trialIdle and "TRIAL_NOT_IDLE"
            or not x.workIdle and "TRACKED_WORK_NOT_IDLE"
            or not x.writerIdle and "WRITER_NOT_IDLE"
            or not x.observersIntact() and "OBSERVER_INTEGRITY"
            or (not x.contactClear or not x.contactClear(report.regionIx*j.unitM,report.regionIz*j.unitM,6*j.unitM,m.time)) and "LOCAL_CONTACT"
        if reason then clearSince=nil;return false,reason end
        local counts=table.concat({tracker.started,qs.submissions,ss.directSubmissions,ss.queueSubmissions},":")
        if not clearSince or counts~=clearCounts then clearSince=m.time;clearCounts=counts;return false,"COUNTERS_CHANGED" end
        if m.time-clearSince<500 then return false,"COUNTER_CLEAR_INTERVAL" end
        starts,sub,direct,queued=tracker.started,qs.submissions,ss.directSubmissions,ss.queueSubmissions
        return true
    end
    if resume then
        local verified=A.inspectRegion(j,report.regionIx,report.regionIz,m.time)
        if verified.state~="RECOVERY_REFERENCE_READY"
            or math.abs(verified.savedQuantumM-quantum)>1e-12 then
            return false,"CAREER_RESUME_REFERENCE_REQUIRED"
        end
        quantum=verified.savedQuantumM
    end
    local makePilot=resume and P.resumeCareer or P.newCareer
    local opts={explicitResearchPermission=true,disposableSaveConfirmed=true,
        multiVertex=true,liveJournal=j,planner=p,region=report,recoveryFixture=fixture==true,
        reentry=coordinator~=nil and report.reentry==true,
        calibration={mapId=map,terrain=terrain,unitM=j.unitM,quantumM=quantum,
            evidenceId=fixture and "EXPLICIT_SYNTHETIC_RECOVERY_FIXTURE_Q" or "EXPLICIT_CAREER_COPY_RESEARCH_Q"},
        -- The native probe takes (mission,x,z,unit); settled sequence
        -- takes (x,z,unit). Never pass the unbound native function.
        verifyExclusive=exclusive,getContext=context,scanRay=function(x,z,u)
            if g_currentMission~=m or ray.scanMainRay~=scan then
                return nil,"RAY_CONTEXT_CHANGED"
            end
            return scan(m,x,z,u)
        end,
        sessionValid=sessionValid,prepareRecovery=prepareRecovery,
        -- Full grid rechecked at actual native mutation boundary, and
        -- periodically by update while waiting. No per-frame grid scans.
        writeHeight=function(x,z,y)
            if not A.scopeAllows(scope,report.regionIx,report.regionIz,j.unitM) then return false end
            return setter(terrain,x,0,z,y)
        end}
    local pilot,why
    if coordinator then
        pilot,why=coordinator:start(opts,resume)
    else
        pilot,why=makePilot(opts,rt)
    end
    if not pilot then return false,why end
    if coordinator then return true,pilot end
    A.transaction={pilot=pilot,mission=m,rt=rt}
    return true,resume and "CAREER_COPY_RECOVERY_RESTORED" or "CAREER_COPY_TRANSACTION_ARMED"
end
function A.startAuthoritative(rt,loaded,report,quantum,confirmation)
    return startAuthoritative(rt,loaded,report,quantum,confirmation,false)
end
function A.resumeAuthoritative(rt,loaded,ix,iz,quantum,confirmation)
    return startAuthoritative(rt,loaded,{regionIx=ix,regionIz=iz},quantum,confirmation,true)
end
function A.advanceAuthoritative()
    local t=A.transaction
    if not t then return false end
    local ok,accepted,why=pcall(t.pilot.update,t.pilot,t.mission.time)
    if not ok then t.pilot:abort(tostring(accepted)) end
    if ok and accepted and t.pilot.state=="READY_FOR_WORK" then
        local began,reason=t.pilot:beginMultiRecovery(t.mission.time)
        if not began then t.pilot:abort(reason);accepted=false end
    end
    local s=A.copySession
    if s then
        local v=t.pilot:status()
        local gate=string.format("%s region=%s DOWN=%d/%d UP=%d/%d",
            v.state,s.region or "-",v.settled,v.nativeCalls,v.recoverySettled,v.recoveryCalls)
        -- Only emit confirmed progress or phase changes, not every frame.
        if v.state=="WAIT_WORK" or v.state=="COMPLETE" or v.state=="BLOCKED"
            or s.reportedDown~=v.settled or s.reportedUp~=v.recoverySettled then
            logCopy(s,gate)
            s.reportedDown=v.settled;s.reportedUp=v.recoverySettled
        end
        if v.state=="WAIT_WORK" and (not s.lastWorkReportMs or t.mission.time-s.lastWorkReportMs>=30000) then
            s.lastWorkReportMs=t.mission.time
            print("RE Terrain Career COPY | "..A.copyStatus())
        end
    end
    if not ok or not accepted or t.pilot.state=="COMPLETE" then
        A.lastTransaction=t.pilot:status()
        A.transaction=nil
        stopCopy(t.pilot.state=="COMPLETE" and "REGION_COMPLETE" or ("TRANSACTION_STOPPED:"..tostring(t.pilot.reason)))
    end
    return true,why
end
function A.observeWork(op,id)
    local c=regionalCoordinator()
    if c then return c:observeWork(op,id) end
    local t=A.transaction
    if t and t.pilot.state=="WAIT_WORK" then
        local ok,v,why=pcall(t.pilot.observeMultiWork,t.pilot,op,id)
        if not ok then A.beforeSave();return nil,tostring(v) end
        return v,why
    end
end
function A.closeWork(vehicle,kind,summary)
    local c=regionalCoordinator()
    if c then return c:closeWork(vehicle,kind,summary) end
    local t=A.transaction
    if t and t.pilot.state=="WAIT_WORK" then
        local ok,v=pcall(t.pilot.closeMultiWork,t.pilot,vehicle,kind,summary)
        if not ok then A.beforeSave();return 0 end
        return v
    end
    return 0
end
local function same(s,rt,m,j,planner)
    return s and s.rt==rt and s.mission==m and s.info==m.missionInfo
        and s.map==m.missionInfo.mapId and s.terrain==m.terrainRootNode
        and s.j==j and s.planner==planner and s.observations==j.observations
        and s.fences==j.recoveryFences
end
local function nextSavedRegion(s)
    if s.scanDone or s.j.paidPairVerified~=true then return nil end
    for _=1,A.SCAN_LIMIT do
        local ok,k,o=pcall(next,s.observations,s.cursor)
        if not ok then
            -- A removed cursor during a mission invalidates this scan,
            -- not geometry ownership. Restart once; avoid endless loops.
            if s.scanRestarted then s.scanDone=true else s.scanRestarted=true;s.cursor=nil end
            return nil
        end
        if not k then s.scanDone=true;return nil end
        s.cursor=k
        local f=s.j.recoveryFences[k]
        local J=RealismExtensionsTerrainGeometryJournal
        if type(o)=="table" and finite(o.x) and finite(o.z)
            and ((not f and J.validPaidDown(o)) or J.validPaidPartial(f)) then
            local x,z=math.floor(o.x/s.j.unitM+0.5),math.floor(o.z/s.j.unitM+0.5)
            local ix,iz=math.floor(x/3)*3+1,math.floor(z/3)*3+1
            if integer(ix) and integer(iz) then
                local region=key(ix,iz)
                if not s.seen[region] then
                    if s.seenCount<256 then s.seen[region]=true;s.seenCount=s.seenCount+1 end
                    local allowed=A.scopeAllows(s.scope,ix,iz,s.j.unitM)
                    if allowed then return ix,iz end
                    s.skipped=(s.skipped or 0)+1
                end
            end
        end
    end
end
-- Explicit one-region automatic COPY session. The operator's COPY is
-- an assertion, not proof that this directory is a duplicate. No config
-- enablement persists, and no stale authorization crosses a save/load.
local function copyContext(s,forSave)
    local m=g_currentMission
    local rt=s.rt
    local j=s.j
    local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules
    local tr,cal,regional=RealismExtensionsTerrainControlledWriteTrial,
        RealismExtensionsTerrainAbsoluteSetterCalibration,RealismExtensionsTerrainRegionalSession
    local state=s.playtestState
    local authorization=state and state.authorization
    local configured=RealismExtensionsConfig and RealismExtensionsConfig.terrainCareerPlaytest
    if state and (state.cancelled or state~=A.configuredCopy or not authorization
        or (authorization~=configured and authorization~=A.playtestAuthorization)
        or authorization.enabled~=true or authorization.confirmation~="COPY"
        or authorization.mapId~=s.map or authorization.savegameDirectory~=s.directory
        or authorization.quantumM~=s.q) then return false end
    local persistence=RealismExtensionsTerrainPersistence
    local directoryOK=s.info.savegameDirectory==s.directory
        or (forSave==true and persistence and persistence.isStagingForSource
            and persistence.isStagingForSource(s.info,s.directory))
    return m==s.mission and m.missionInfo==s.info and s.info.isValid==true
        and s.info.mapId==s.map and directoryOK
        and m.terrainRootNode==s.terrain and finite(m.time) and m.time>=s.lastClock
        and RealismExtensionsTerrainRuntime==rt and rt.geometryJournal==j
        and rt.absoluteShadow==s.planner and rt.writer==s.writer and j.unitM==s.unit
        and j.observations==s.observations and j.recoveryFences==s.fences
        and j.paidPairVerified==true and not j.quarantined and not rt.nativeDamageQuarantined
        and rt.absoluteHeightBudget==nil and g_server~=nil
        and cfg==s.cfg and cfg.TerrainDeformation==true and cfg.TerrainPermanentActuator=="SHADOW"
        and cfg.TerrainControlledWriteTrial==true and cfg.TerrainRecovery==true and cfg.TerrainCausalRecovery==true
        and tr==s.tr and cal==s.cal and regional==s.regional and not cal.used
        and not tr.armed and not tr.pending and not tr.reserved and tr.isSinglePlayer()
        and not (regional and regional.isSearching())
        and s.info.isMultiplayer~=true and not (m.missionDynamicInfo and m.missionDynamicInfo.isMultiplayer==true)
        and RealismExtensionsTerrainPassTracker==s.tracker and s.tracker.shadowCloseErrors~=nil
        and s.tracker.shadowCloseErrors==0
        and RealismExtensionsTerrainNativeQueueProbe==s.qp and s.qp.owner==s.qOwner and s.qp.stats==s.qStats
        and RealismExtensionsTerrainNativeSpatialProbe==s.sp and s.sp.owner==s.sOwner and s.sp.stats==s.sStats
        and s.qp.pollIntegrity() and s.sp.checkIntegrity()
        and RealismExtensionsLoadedContactRegistry==s.contacts and s.contacts.overlapsCircle==s.overlap
        and RealismExtensionsTerrainWheelCollisionProbe==s.ray and s.ray.scanMainRay==s.scan
        and setTerrainHeightAtWorldPos==s.setter
end
function A.armCopy(rt,loaded,quantum,confirmation,localOnly,fixture,multi,deep,playtest)
    -- Only the configured, identity-bound continuous adapter may widen
    -- discovery to the current owned parcel; manual research remains 30m.
    if playtest and (playtest~=A.configuredCopy or playtest.cancelled
        or not playtest.authorization or playtest.authorization.continuous~=true
        or not localOnly or not multi or not deep or fixture) then
        return false,"CONTINUOUS_PLAYTEST_REQUIRED"
    end
    if deep==true and (multi~=true or localOnly~=true or fixture==true) then return false,"DEEP_MULTI_COPY_REQUIRED" end
    if multi==true and (localOnly~=true or fixture==true) then return false,"MULTI_LOCAL_SCOPE_REQUIRED" end
    if fixture==true and localOnly~=true then return false,"FIXTURE_LOCAL_SCOPE_REQUIRED" end
    local m=g_currentMission
    local info=m and m.missionInfo
    local j=rt and rt.geometryJournal
    local p=rt and rt.absoluteShadow
    local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules
    local tr,cal,regional=RealismExtensionsTerrainControlledWriteTrial,
        RealismExtensionsTerrainAbsoluteSetterCalibration,RealismExtensionsTerrainRegionalSession
    local tracker=RealismExtensionsTerrainPassTracker
    local qp,sp=RealismExtensionsTerrainNativeQueueProbe,RealismExtensionsTerrainNativeSpatialProbe
    local contacts,ray=RealismExtensionsLoadedContactRegistry,RealismExtensionsTerrainWheelCollisionProbe
    local q=tonumber(quantum)
    if confirmation~="COPY" or loaded~=true or A.active() or A.copyActive()
        or not finite(q) or q<0.003 or q>0.006 or not info
        or type(info.mapId)~="string" or info.mapId=="" or type(info.savegameDirectory)~="string"
        or info.savegameDirectory=="" or not finite(m.time) or not j or not p or not rt.writer
        or not finite(j.unitM) or j.unitM<=0 or p.unitM~=j.unitM or j.terrain~=m.terrainRootNode
        or type(p.regionalQueue)~="table" or type(p.regionalSeen)~="table"
        or not cfg or not tr or not cal or not tracker or type(tracker.getDiagnostics)~="function"
        or not qp or not qp.owner or not qp.stats or not sp or not sp.owner or not sp.stats
        or not finite(tracker.started) or not finite(qp.stats.submissions)
        or not finite(sp.stats.directSubmissions) or not finite(sp.stats.queueSubmissions)
        or not contacts or type(contacts.overlapsCircle)~="function"
        or not ray or type(ray.scanMainRay)~="function" or type(setTerrainHeightAtWorldPos)~="function"
        or not RealismExtensionsTerrainRegionalPreflight or not RealismExtensionsTerrainRegionalPilot then
        return false,"CAREER_AUTO_COPY_CONTEXT_REQUIRED"
    end
    local s={mission=m,info=info,map=info.mapId,directory=info.savegameDirectory,terrain=j.terrain,
        unit=j.unitM,rt=rt,j=j,planner=p,writer=rt.writer,cfg=cfg,tr=tr,cal=cal,regional=regional,
        tracker=tracker,qp=qp,sp=sp,qOwner=qp.owner,sOwner=sp.owner,qStats=qp.stats,sStats=sp.stats,
        contacts=contacts,overlap=contacts.overlapsCircle,ray=ray,scan=ray.scanMainRay,
        setter=setTerrainHeightAtWorldPos,q=q,observations=j.observations,fences=j.recoveryFences,
        started=m.time,lastClock=m.time,lastPoll=m.time-A.COPY_POLL_MS,
        seen={},seenCount=0,checked=0,refused=0,scanDone=false,phase="SEARCHING"}
    if localOnly then
        local scope,why=A.makeLocalScope(m,A.COPY_LOCAL_RADIUS_M)
        if not scope then return false,why end
        scope.parcelWide=playtest~=nil
        if playtest then scope.majorityQuantumM=q end
        s.scope=scope;s.skipped=0
    end
    local ok,valid=pcall(copyContext,s)
    if not ok or not valid then return false,"CAREER_AUTO_COPY_GUARD_REFUSED (paired journal, SP, SHADOW, idle trial, recovery and intact probes required)" end
    if fixture==true then
        local ix,iz=math.floor(s.scope.x/s.unit+0.5),math.floor(s.scope.z/s.unit+0.5)
        local allowed,why=A.scopeAllows(s.scope,ix,iz,s.unit)
        if not allowed then return false,why end
        local inspected=A.inspectRegion(j,ix,iz,m.time)
        if inspected.state~="FRESH_MODEL_REGION" then return false,"FIXTURE_FRESH_REGION_REQUIRED:"..inspected.reason end
        local patch,reason=RealismExtensionsTerrainRegionalPreflight.fixturePatch(ix,iz,s.unit,q)
        if not patch then return false,reason end
        s.fixture=true;s.mode="SYNTHETIC_RECOVERY_FIXTURE";s.scanDone=true
        s.candidate={regionIx=ix,regionIz=iz,region=key(ix,iz),state="RECOVERY_FIXTURE_ONLY"}
        s.region=s.candidate.region;s.selectedMs=m.time;s.checked=1
    end
    if multi==true then
        local function guard(forSave)
            if not copyContext(s,forSave==true) then return false end
            local scope=s.scope
            if not scope or scope.mission~=g_currentMission or scope.manager~=g_farmlandManager then return false end
            local farm,id=farmAt(scope.mission,scope.manager,scope.x,scope.z)
            return farm==scope.farm and id==scope.farmland
        end
        local c,why=RealismExtensionsTerrainRegionalPilot.newCoordinator(rt,"COPY",guard,playtest~=nil)
        if not c then return false,why end
        s.multi=true;s.deep=deep==true;s.coordinator=c
        s.strong=s.deep and playtest~=nil and playtest.authorization.strong==true
        s.mode=s.strong and "MULTI_STRONG" or s.deep and "MULTI_DEEP" or "MULTI_LOCAL";s.phase="MULTI"
        s.scheduler=A.newRegionalScheduler()
        s.startDown=j.stats.mainSettledDownSteps or 0
        s.startUp=j.stats.mainSettledUpSteps or 0
    end
    -- Coordinate hints carry no authority. Preserve the bounded queue
    -- on continuous rearm; each candidate is freshly validated.
    if not playtest then p.regionalQueue={};p.regionalSeen={} end
    p.regionalScope=s.scope
    A.copySession=s;A.lastCopy=nil;A.lastTransaction=nil
    if s.multi then
        logCopy(s,string.format("ARMED COPY %s scope=%s anchor=(%.2f,%.2f) farm=%d parcel=%d; max%d independent observers; one native lease; max%d q/vertex",s.mode,s.scope.parcelWide and "OWNED_PARCEL" or "30m",s.scope.x,s.scope.z,s.scope.farm,s.scope.farmland,s.coordinator.observerLimit,s.strong and 10 or s.deep and 5 or 2))
        return true,"CAREER "..s.mode.." COPY ARMED; local owned parcel; save/cancel disarms; copy assertion is operator responsibility"
    elseif s.fixture then
        logCopy(s,string.format("ARMED COPY RECOVERY_FIXTURE_ONLY region=%s world=(%.2f,%.2f); two adjacent vertices, two quanta each; move wheels >=8m away; NOT wheel-demand evidence",s.region,s.candidate.regionIx*s.unit,s.candidate.regionIz*s.unit))
    elseif s.scope then
        logCopy(s,string.format("ARMED COPY LOCAL radius=%.0fm anchor=(%.2f,%.2f) farm=%d parcel=%d; local paid ruts first, then local fresh demand",s.scope.radius,s.scope.x,s.scope.z,s.scope.farm,s.scope.farmland))
    else
        logCopy(s,"ARMED COPY ONE_REGION; existing paid ruts first; then drive for new wheel demand")
    end
    return true,"CAREER AUTO COPY ARMED; ONE REGION; save/cancel disarms; copy assertion is operator responsibility"
end
local function copyDrop(s,why)
    s.refused=s.refused+1
    if s.fixture then stopCopy("FIXTURE_REFUSED:"..tostring(why));return end
    s.candidate=nil;s.clearSince=nil;s.clearCounts=nil
    logCopy(s,"REFUSED "..tostring(why))
end
local function copySearch(s,rt,loaded)
    if loaded~=true or rt~=s.rt or not copyContext(s) then stopCopy("SEARCH_CONTEXT_CHANGED");return end
    local now=s.mission.time
    if now-s.started>A.COPY_SEARCH_MS then stopCopy("SEARCH_TIMEOUT");return end
    if now==s.lastClock and s.polled then return end
    s.lastClock=now
    if s.candidate and now-s.selectedMs>(s.fixture and 120000 or A.COPY_CANDIDATE_MS) then
        copyDrop(s,"CANDIDATE_EXPIRED")
        if s.fixture then return end
    end
    if not s.candidate then
        if now-s.lastPoll<A.COPY_POLL_MS then return end
        s.lastPoll=now;s.polled=true
        local ix,iz,report
        -- Exhaust bounded saved-row discovery BEFORE any fresh DOWN.
        -- Search does not reserve or write a whole map.
        if not s.scanDone then
            ix,iz=nextSavedRegion(s)
            if not ix and not s.scanDone then logCopy(s,"SCAN_SAVED_RUTS");return end
        end
        if ix then
            s.candidate={regionIx=ix,regionIz=iz,region=key(ix,iz),resume=true}
        elseif #s.planner.regionalQueue>0 then
            report=s.planner:regionalReport(s.j,s.tracker.getDiagnostics())
            if report.state=="SAMPLED_NOT_AUTHORIZED" then
                local allowed,why=A.scopeAllows(s.scope,report.regionIx,report.regionIz,s.unit)
                if not allowed then s.skipped=(s.skipped or 0)+1;logCopy(s,why);return end
            end
            if report.state=="SAMPLED_NOT_AUTHORIZED" and report.broad>0
                and report.peakBroadM>=2*s.q then s.candidate=report
            else
                logCopy(s,string.format("WAIT_BROAD_TWO_QUANTA region=%s fineOnly=%d insufficientBroad=%d broad=%d peakM=%.6f requiredM=%.6f localCoverage=%.0f%% projectedM=%.6f projectionErrors=%d firstError=%s",report.region or "-",report.fineOnly or 0,report.insufficientBroad or 0,report.broad or 0,report.peakBroadM or 0,2*s.q,(report.peakLocalCoverage or 0)*100,report.peakLocalProjectedM or 0,report.projectionErrors or 0,report.firstError or "-"))
                return
            end
        else logCopy(s,"WAIT_NEW_WHEEL_DEMAND");return end
        s.selectedMs=now;s.checked=s.checked+1;s.clearSince=nil
        s.region=s.candidate.region
    end
    local c=s.candidate
    local F=RealismExtensionsTerrainRegionalPreflight
    local ctx=F.runtimeContext(rt,s.tracker.getDiagnostics())
    if not ctx.trialIdle or not ctx.writerIdle or not ctx.workIdle
        or s.j.pendingCount~=0 or s.j.reservedObservationSlots~=0 then
        s.clearSince=nil;logCopy(s,"WAIT_IDLE "..c.region);return
    end
    if not ctx.contactClear or not ctx.contactClear(c.regionIx*s.unit,c.regionIz*s.unit,6*s.unit,now) then
        s.clearSince=nil;logCopy(s,"WAIT_CLEAR_CONTACTS "..c.region);return
    end
    local counts=table.concat({s.tracker.started,s.qStats.submissions,s.sStats.directSubmissions,s.sStats.queueSubmissions},":")
    if not s.clearSince or counts~=s.clearCounts then
        s.clearSince=now;s.clearCounts=counts;logCopy(s,"WAIT_CLEAR_INTERVAL "..c.region);return
    end
    if now-s.clearSince<A.COPY_CLEAR_MS then return end
    local allowed,scopeWhy=A.scopeAllows(s.scope,c.regionIx,c.regionIz,s.unit)
    if not allowed then copyDrop(s,scopeWhy);return end
    local admission=A.inspectRegion(s.j,c.regionIx,c.regionIz,now)
    local ok,why
    if c.resume then
        if admission.state~="RECOVERY_REFERENCE_READY" or math.abs(admission.savedQuantumM-s.q)>1e-12 then
            copyDrop(s,admission.reason);return
        end
        ok,why=A.resumeAuthoritative(rt,loaded,c.regionIx,c.regionIz,s.q,"COPY")
    else
        if admission.state~="FRESH_MODEL_REGION" then copyDrop(s,admission.reason);return end
        ok,why=A.startAuthoritative(rt,loaded,c,s.q,"COPY")
    end
    if not ok then copyDrop(s,why);return end
    s.phase="TRANSACTION";s.mode=s.fixture and "SYNTHETIC_RECOVERY_FIXTURE" or c.resume and "RECOVERY" or "DOWN_AND_RECOVERY"
    s.candidate=nil
    local targets={}
    for _,v in ipairs(A.transaction.pilot.selected) do
        targets[#targets+1]=string.format("(x=%.2f,z=%.2f)",v.x,v.z)
    end
    logCopy(s,"SELECTED "..s.region.." "..s.mode.." targets_world_m="..table.concat(targets,",")
        .."; no second region will be armed")
end
-- Discover bounded coordinate hints even while another region settles.
-- Recheck demand, ownership and local geometry after the clear interval;
-- no cached projection or preflight is ever used as permission.
local function multiSearch(s,c,rt,loaded)
    if loaded~=true or rt~=s.rt or not c:valid() then
        c:close("MULTI_CONTEXT_CHANGED");stopCopy(c.reason);return
    end
    local now=s.mission.time
    -- Configured continuous mode does not renew an in-flight lease.
    -- Its existing per-pilot clock and settlement limits still apply.
    if not s.continuous and now-s.started>A.COPY_SEARCH_MS then c:close("MULTI_SESSION_TIMEOUT");stopCopy(c.reason);return end
    s.lastClock=now
    if not s.accessChecked or now-s.accessChecked>=(c.indexed and 250 or 1000) then
        s.accessChecked=now
        -- Four expensive parcel halo checks per slice, round-robin.
        -- The actual setter still checks the FULL active region every
        -- time, independent of this amortized parked-roster sweep.
        local entries={}
        for _,e in pairs(c.entries) do entries[#entries+1]=e end
        table.sort(entries,function(a,b)return a.serial<b.serial end)
        local cursor=s.accessCursor or 0
        local first=1
        for i,e in ipairs(entries) do if e.serial>cursor then first=i;break end end
        for offset=0,math.min(4,#entries)-1 do
            local e=entries[(first+offset-1)%#entries+1]
            local r=e.pilot.region
            local allowed,why=A.scopeAllows(s.scope,r.regionIx,r.regionIz,s.unit)
            if not allowed then c:close(why);stopCopy(why);return end
            s.accessCursor=e.serial
        end
    end
    local scheduler=s.scheduler
    local function registered(ix,iz)
        -- Exact selected/guard union still independently checked by C:start.
        for _,e in pairs(c.entries) do
            local r=e.pilot.region
            if math.abs(r.regionIx-ix)<=8 and math.abs(r.regionIz-iz)<=8 then return true end
        end
        return false
    end
    if now-s.lastPoll>=A.COPY_POLL_MS then
        s.lastPoll=now;scheduler:prune(now)
        local live=s.planner:takeRegion()
        if live then c:noteGrowth(live.ix,live.iz) end
        if live and not registered(live.ix,live.iz) then
            local inParcel=true
            if s.scope.parcelWide then
                local farm,id=farmAt(s.mission,s.scope.manager,live.ix*s.unit,live.iz*s.unit)
                inParcel=farm==s.scope.farm and id==s.scope.farmland
            end
            if inParcel then scheduler:offer(live.ix,live.iz,"LIVE",now) end
        end
        if s.scanDone then
            s.scanDoneMs=s.scanDoneMs or now
            if now-s.scanDoneMs>=A.SAVED_RESCAN_MS then
                s.scanDone=false;s.scanDoneMs=nil;s.cursor=nil;s.scanRestarted=nil
                s.seen={};s.seenCount=0
            end
        end
        local ix,iz=nextSavedRegion(s)
        if ix and not registered(ix,iz) then scheduler:offer(ix,iz,"SAVED",now) end
    end
    local wasLeased=c.lease~=nil
    local ran,why=c:step(now)
    if not ran or c.closed then stopCopy(c.reason or why);return end
    if s.continuous and A.maybeHandoff(s,c,now) then return end
    local progress=table.concat({s.j.stats.mainSettledDownSteps or 0,
        s.j.stats.mainSettledUpSteps or 0,c.stats.completed,c.stats.expired},":")
    local verbose=RealismExtensionsConfig and RealismExtensionsConfig.diagnostics
        and RealismExtensionsConfig.diagnostics.verbose==true
    if not s.lastStatusMs or now-s.lastStatusMs>=30000
        or (verbose and s.lastProgress~=progress) then
        s.lastProgress=progress;s.lastStatusMs=now;s.lastCompactMs=now
        print("RE Terrain Career COPY | "..A.copyStatus())
    elseif s.lastProgress~=progress and now-(s.lastCompactMs or s.lastStatusMs)>=5000 then
        s.lastProgress=progress;s.lastCompactMs=now
        print(string.format("RE Terrain Career COPY | PROGRESS mode=%s down=%d up=%d observers=%d completed=%d expired=%d lease=%s",
            s.mode,(s.j.stats.mainSettledDownSteps or 0)-s.startDown,
            (s.j.stats.mainSettledUpSteps or 0)-s.startUp,c.count,c.stats.completed,
            c.stats.expired,c.lease and "ACTIVE" or "IDLE"))
    end
    -- Do not inherit a candidate's clear interval across other leases.
    if wasLeased or c.lease or c.count>=c.observerLimit then
        if c.count>=c.observerLimit then s.gate="WAIT_PARKED_ROSTER_CAPACITY" end
        s.clearSince=nil;s.clearCounts=nil;s.contactWaitSince=nil;return
    end
    if s.candidate and now-s.selectedMs>A.COPY_CANDIDATE_MS then
        scheduler:review(s.candidate,{state="BLOCKED",reason="CANDIDATE_EXPIRED"},nil,now)
        s.candidate=nil;s.clearSince=nil;s.refused=s.refused+1
    end
    if not s.candidate then
        if s.lastSelect and now-s.lastSelect<A.COPY_POLL_MS then return end
        s.lastSelect=now
        local e=scheduler:pick(now)
        if not e then return end
        if registered(e.ix,e.iz) then scheduler:remove(e.key);return end
        s.candidate=e;s.selectedMs=now;s.clearSince=nil;s.clearCounts=nil;s.contactWaitSince=nil
        s.checked=s.checked+1
    end
    local e=s.candidate
    if scheduler.entries[e.key]~=e or registered(e.ix,e.iz) then
        s.candidate=nil;s.clearSince=nil;return
    end
    local function refuse(reason,retire)
        s.refused=s.refused+1
        if retire then scheduler:remove(e.key)
        else scheduler:review(e,{state="BLOCKED",reason=reason},nil,now) end
        s.candidate=nil;s.clearSince=nil;s.clearCounts=nil
        logCopy(s,"MULTI REFUSED "..e.key.." "..tostring(reason))
    end
    local F=RealismExtensionsTerrainRegionalPreflight
    local ctx=F.runtimeContext(rt,s.tracker.getDiagnostics())
    if not ctx.trialIdle or not ctx.workIdle or not ctx.writerIdle or not ctx.observersIntact()
        or not c:idleJournal() or not ctx.contactClear then
        s.clearSince=nil;s.contactWaitSince=nil
        logCopy(s,"MULTI WAIT_GLOBAL_IDLE "..e.key);return
    end
    if not ctx.contactClear(e.ix*s.unit,e.iz*s.unit,6*s.unit,now) then
        s.clearSince=nil;s.clearCounts=nil
        s.contactWaitSince=s.contactWaitSince or now
        -- A parked vehicle near one candidate is not a global work or
        -- native-writer conflict. Release only the coordinate hint,
        -- never a native lease, after bounded local waiting.
        if now-s.contactWaitSince>=A.LOCAL_CONTACT_YIELD_MS
            and scheduler:hasDueOther(e,now,function(other)return not registered(other.ix,other.iz) end) then
            scheduler:review(e,{state="WAIT_LOCAL_CONTACT",reason="LOCAL_CONTACT_YIELD"},nil,now)
            s.candidate=nil;s.contactWaitSince=nil
            logCopy(s,"MULTI YIELD_LOCAL_CONTACT "..e.key);return
        end
        logCopy(s,"MULTI WAIT_LOCAL_CONTACT "..e.key);return
    end
    s.contactWaitSince=nil
    local counts=table.concat({s.tracker.started,s.qStats.submissions,s.sStats.directSubmissions,s.sStats.queueSubmissions},":")
    if not s.clearSince or counts~=s.clearCounts then s.clearSince=now;s.clearCounts=counts;return end
    if now-s.clearSince<A.COPY_CLEAR_MS then return end
    local allowed,reason=A.scopeAllows(s.scope,e.ix,e.iz,s.unit)
    if not allowed then s.skipped=s.skipped+1;refuse(reason,true);return end
    local admission=A.inspectRegion(s.j,e.ix,e.iz,now)
    local resume=admission.state=="RECOVERY_REFERENCE_READY"
    local report
    if resume then
        if math.abs(admission.savedQuantumM-s.q)>1e-12 then refuse("LOCAL_QUANTUM_MISMATCH",false);return end
        report={regionIx=e.ix,regionIz=e.iz,region=e.key}
    elseif admission.state=="FRESH_MODEL_REGION" then
        report=s.planner:inspectRegionalRegion(e.ix,e.iz,s.j,s.tracker.getDiagnostics())
        if report.broad==0 or report.peakBroadM<2*s.q then
            scheduler:review(e,admission,report,now)
            s.candidate=nil;s.clearSince=nil
            logCopy(s,string.format("MULTI WAIT_BROAD_TWO_QUANTA %s broad=%d coverage=%.4f projectedM=%.6f eligibleM=%.6f requiredM=%.6f projectionErrors=%d",
                e.key,report.broad or 0,report.peakLocalCoverage or 0,report.peakLocalProjectedM or 0,
                report.peakBroadM or 0,2*s.q,report.projectionErrors or 0));return
        end
    elseif admission.state=="COMPLETED_REFERENCES_ONLY" then
        local opened,reason=s.planner:prepareCompletedEpoch(s.j,e.ix,e.iz)
        if opened==nil then refuse(reason,false);return end
        -- Console decimal is an assertion of the same map lattice, not
        -- a replacement for the exact previously sealed nominal quantum.
        if not finite(admission.savedQuantumM) or math.abs(admission.savedQuantumM-s.q)>1e-12 then
            refuse("LOCAL_QUANTUM_MISMATCH",false);return
        end
        local evidence,why=s.planner:completedEpochReport(s.j,e.ix,e.iz,admission.savedQuantumM)
        if not evidence then refuse(why,false);return end
        if not s.deep and (evidence.references<2 or evidence.references~=evidence.haloReferences
            or evidence.ready~=evidence.references) then
            logCopy(s,string.format("MULTI COMPLETED_EPOCH %s opened=%d refs=%d ready=%d peakM=%.6f NO_WRITE",
                e.key,opened,evidence.references,evidence.ready,evidence.peakM))
            scheduler:remove(e.key);s.candidate=nil;s.clearSince=nil;return
        end
        report=s.planner:inspectRegionalRegion(e.ix,e.iz,s.j,s.tracker.getDiagnostics())
        if s.deep and (report.broad==0 or report.peakBroadM<2*s.q) then
            scheduler:review(e,{state="FRESH_MODEL_REGION",reason="COMPLETED_EPOCH_WAIT_NEW_DEMAND"},report,now)
            s.candidate=nil;s.clearSince=nil
            logCopy(s,string.format("MULTI COMPLETED_EPOCH %s opened=%d refs=%d ready=%d peakM=%.6f NO_WRITE",
                e.key,opened,evidence.references,evidence.ready,evidence.peakM));return
        end
        report.reentry=true
    else refuse(admission.reason,false);return end
    local ok,pilot=startAuthoritative(rt,loaded,report,s.q,"COPY",resume,c)
    if not ok then refuse(pilot,false);return end
    scheduler:remove(e.key);s.candidate=nil;s.clearSince=nil;s.clearCounts=nil
    s.region=e.key
    local targets={}
    for _,v in ipairs(pilot.selected) do targets[#targets+1]=string.format("(%.2f,%.2f)",v.x,v.z) end
    logCopy(s,"MULTI SELECTED "..e.key.." "..(resume and "RECOVERY" or report.reentry and "REENTRY_DOWN" or "DOWN").." targets_world_m="..table.concat(targets,","))
end
-- Explicit, bounded consolidated acceptance report. No permission
-- changes, no setter calls, no claim that the engine passed live QA.
function A.validationStatus(rt)
    local j=rt and rt.geometryJournal
    local m=g_currentMission
    local info=m and m.missionInfo
    local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules or {}
    local pair,reason="UNAVAILABLE","-"
    local persistence=RealismExtensionsTerrainPersistence
    if info and persistence and persistence.inspectSavePair then
        local ok,v,r=pcall(persistence.inspectSavePair,info)
        if ok then pair,reason=tostring(v),tostring(r) end
    end
    local s=A.copySession
    local c=regionalCoordinator()
    local fine=RealismExtensionsTerrainFineRegionalCapture
    local w=RealismExtensionsTerrainFineDensityWitness
    local replay=RealismExtensionsTerrainFineDensityReplay
    local stats=j and j.stats or {}
    local paid,partial,completed,unknown,maxDepth=0,0,0,0,0
    local J=RealismExtensionsTerrainGeometryJournal
    if j and J then
        for k,o in pairs(j.observations) do
            local f=j.recoveryFences[k]
            if J.validPaidDown(o) and not f then paid=paid+1;maxDepth=math.max(maxDepth,o.paidDepthM)
            elseif J.validPaidPartial(f) and o.owned and o.preREHeightM==f.originalY
                and o.observedHeightM==f.observedHeightM then
                partial=partial+1;maxDepth=math.max(maxDepth,f.paidRemainingM)
            else unknown=unknown+1 end
        end
        for k,f in pairs(j.recoveryFences) do
            if J.validPaidCompleted(f) and not j.observations[k] then completed=completed+1 end
        end
    end
    local witness=w and w.active
    local loaded=witness and witness.loaded or {}
    local lost,retained,candidates=0,0,0
    for _,e in ipairs(loaded) do
        local r=e.result
        lost=lost+(r.lost or 0);retained=retained+(r.retained or 0);candidates=candidates+#(r.candidates or {})
    end
    local lines={
        string.format("RE VALIDATION | map=%s mode=%s configured=%s actuator=%s pair=%s pairId=%s journalVerified=%s quarantined=%s nativeQuarantined=%s",
            tostring(info and info.mapId),s and s.mode or "OFF",tostring(A.playtestPending()~=nil and A.playtestPending()~=false),
            tostring(cfg.TerrainPermanentActuator),pair,reason,tostring(j and j.paidPairVerified==true),
            tostring(j and j.quarantined==true),tostring(rt and rt.nativeDamageQuarantined==true)),
        string.format("RE VALIDATION MAIN | down=%d up=%d progressive=%d continuation=%d paid=%d partial=%d completed=%d unknown=%d maxPaidMm=%.3f pending=%d lease=%s saveBoundary=%s",
            stats.mainSettledDownSteps or 0,stats.mainSettledUpSteps or 0,
            stats.mainProgressiveDownSteps or 0,stats.mainContinuationDownSteps or 0,
            paid,partial,completed,unknown,maxDepth*1000,j and j.pendingCount or 0,
            c and c.lease and "ACTIVE" or "IDLE",c and A.cleanSaveBoundary(c) and "CLEAN" or "NOT_CERTIFIED"),
        string.format("RE VALIDATION FINE | witness=%d imported=%d lost=%d retained=%d initialCandidates=%d replay=%s automaticWrite=false",
            witness and #witness.patches or 0,#loaded,lost,retained,candidates,replay and replay.status() or "OFF"),
        "RE VALIDATION FINE REGION | "..(fine and fine.summary() or "OFF"),
        "RE VALIDATION | LIVE visual/wheel collision/FPS acceptance remains manual; NOT a production authorization"
    }
    return table.concat(lines,"\n")
end
function A.copyStatus()
    local s=A.copySession
    if s and s.multi then
        local c=s.coordinator
        local regions={}
        local x,z=controlledPosition(g_currentMission)
        local half
        if type(getTerrainSize)=="function" then
            local ok,size=pcall(getTerrainSize,s.terrain)
            if ok and finite(size) and size>0 then half=size/2 end
        end
        local detail={}
        for _,e in pairs(c.entries) do detail[#detail+1]=e end
        table.sort(detail,function(a,b)
            if (a==c.lease)~=(b==c.lease) then return a==c.lease end
            if (a.creditHint==true)~=(b.creditHint==true) then return a.creditHint==true end
            return a.serial<b.serial
        end)
        -- Full roster counts are retained; bound diagnostic payload and
        -- height/credit reads even for a large field.
        for i=1,math.min(#detail,6) do
            local e=detail[i]
            local p=e.pilot;local v=p:status()
            local targets={}
            for _,t in ipairs(v.vertices) do
                local label=string.format("(%.2f,%.2f depth=%.2fmm credit=%.3fmm coverage=%.0f%% passes=%d",
                    t.x,t.z,t.depthM*1000,(t.creditM or 0)*1000,(t.peakWorkCoverage or 0)*100,t.creditPasses or 0)
                if half then label=label..string.format(" standardMap=%.2f,%.2f",t.x+half,t.z+half) end
                if x then
                    local dx,dz=t.x-x,t.z-z
                    label=label..string.format(" distance=%.1fm deltaX=%+.1f deltaZ=%+.1f",math.sqrt(dx*dx+dz*dz),dx,dz)
                end
                targets[#targets+1]=label..")"
            end
            regions[#regions+1]=string.format("%s:%s DOWN=%d/%d UP=%d/%d workGate=%s localHitEvents=%d creditedVertices=%d retrySec=%.1f targets_world_m=%s",
                p.region.region,v.state,v.settled,v.nativeCalls,v.recoverySettled,v.recoveryCalls,(v.recoveryGate or "-")..(v.recoveryWaitDetail and (":"..v.recoveryWaitDetail) or ""),
                v.workHitEvents or 0,v.workCreditedVertices or 0,math.max(0,(e.retryAfter or s.lastClock)-s.lastClock)/1000,table.concat(targets,","))
        end
        table.sort(regions)
        local scope=s.scope
        return string.format("CAREER COPY %s state=%s gate=%s anchor=(%.2f,%.2f) scope=%s farm=%d parcel=%d observers=%d/%d peakObservers=%d workDispatches=%d workEvents=%d progressiveDown=%d continuationDown=%d lease=%s roster=%d checked=%d refused=%d skipped=%d completed=%d reacquired=%d deferred=%d expired=%d contactYields=%d settledDown=%d settledUp=%d remainingSec=%.0f regions=[%s]",
            s.mode,c.closed and "STOPPED" or "ACTIVE",s.gate or "-",scope.x,scope.z,scope.parcelWide and "OWNED_PARCEL" or "30m",scope.farm,scope.farmland,
            c.count,c.observerLimit,c.stats.peakObservers,c.stats.workDispatches,c.stats.workEvents,c.stats.progressiveDown,c.stats.continuationDown,c.lease and c.lease.pilot.region.region or "-",s.scheduler.count,s.checked,s.refused,s.skipped,
            c.stats.completed,c.stats.reacquired,c.stats.deferred,c.stats.expired,s.scheduler.stats.contactYields,
            (s.j.stats.mainSettledDownSteps or 0)-s.startDown,(s.j.stats.mainSettledUpSteps or 0)-s.startUp,
            math.max(0,A.COPY_SEARCH_MS-(s.lastClock-s.started))/1000,table.concat(regions,"; ")..(#detail>6 and string.format("; +%d parked details omitted",#detail-6) or ""))
    end
    if not s and A.lastCopy and A.lastCopy.multi then
        local last=A.lastCopy
        return string.format("CAREER COPY %s state=STOPPED reason=%s checked=%d refused=%d completed=%d contactYields=%d settledDown=%d settledUp=%d",
            last.mode or "MULTI_LOCAL",last.reason,last.checked,last.refused,last.stats and last.stats.completed or 0,last.contactYields or 0,last.settledDown or 0,last.settledUp or 0)
    end
    local t=A.transaction
    local last=A.lastCopy
    local v=t and t.pilot:status() or A.lastTransaction
    local targets={}
    local scope=s and s.scope or last and last.scope
    local scopeLabel=scope and string.format(" LOCAL anchor=(%.2f,%.2f) radius=%.0fm farm=%d parcel=%d skipped=%d",scope.x,scope.z,scope.radius,scope.farm,scope.farmland,s and s.skipped or last and last.skipped or 0) or ""
    if (s and s.fixture) or (last and last.fixture) then scopeLabel=scopeLabel.." mode=SYNTHETIC_RECOVERY_FIXTURE NOT_WHEEL_DEMAND_EVIDENCE" end
    local m=g_currentMission
    local x,z,source=controlledPosition(m)
    -- Same resolver for arming and read-only status, including OFF.
    if not s and not t then
        local preflight,why=A.makeLocalScope(m,A.COPY_LOCAL_RADIUS_M)
        if preflight then
            scopeLabel=scopeLabel..string.format(" localPreflight=READY source=%s vehicle=(%.2f,%.2f) farm=%d parcel=%d",source,x,z,preflight.farm,preflight.farmland)
        else
            scopeLabel=scopeLabel.." localPreflight="..tostring(why)
        end
    end
    local half
    if m and m.terrainRootNode and type(getTerrainSize)=="function" then
        local ok,size=pcall(getTerrainSize,m.terrainRootNode)
        if ok and finite(size) and size>0 then half=size/2 end
    end
    if s and s.phase=="SEARCHING" then
        scopeLabel=scopeLabel..string.format(" searchRemainingSec=%.0f",math.max(0,A.COPY_SEARCH_MS-(m.time-s.started))/1000)
        local c=s.candidate
        if c then
            local cx,cz=c.regionIx*s.unit,c.regionIz*s.unit
            scopeLabel=scopeLabel..string.format(" candidate_world_m=(%.2f,%.2f)",cx,cz)
            if x then
                local dx,dz=cx-x,cz-z
                scopeLabel=scopeLabel..string.format(" candidateDistance=%.1fm deltaX=%+.1f deltaZ=%+.1f",math.sqrt(dx*dx+dz*dz),dx,dz)
            end
        end
    end
    for _,p in ipairs(v and v.vertices or {}) do
        local label=string.format("(%.2f,%.2f depth=%.2fmm peakCoverage=%.0f%% credit=%.3fmm passes=%d",
            p.x,p.z,p.depthM*1000,(p.peakWorkCoverage or 0)*100,(p.creditM or 0)*1000,p.creditPasses or 0)
        if half then label=label..string.format(" standardMap=%.2f,%.2f",p.x+half,p.z+half) end
        if x then
            local dx,dz=p.x-x,p.z-z
            label=label..string.format(" distance=%.1fm deltaX=%+.1f deltaZ=%+.1f",math.sqrt(dx*dx+dz*dz),dx,dz)
        end
        targets[#targets+1]=label..")"
    end
    return string.format("CAREER COPY state=%s gate=%s checked=%d refused=%d region=%s transaction=%s DOWN=%d/%d UP=%d/%d targets_world_m=%s workGate=%s workEvents=%d localHitEvents=%d refusedWork=%d lastRefusal=%s closedPasses=%d creditedVertices=%d rejectedCredits=%d remainingSec=%.0f",
        s and s.phase or last and last.state or "OFF",s and s.gate or last and last.reason or "-",
        s and s.checked or last and last.checked or 0,s and s.refused or last and last.refused or 0,
        s and s.region or last and last.region or "-",v and v.state or "-",
        v and v.settled or 0,v and v.nativeCalls or 0,v and v.recoverySettled or 0,v and v.recoveryCalls or 0,
        #targets>0 and table.concat(targets,",") or "-",
        v and v.recoveryGate or "-",v and v.workEvents or 0,v and v.workHitEvents or 0,
        v and v.workRefusals or 0,v and v.lastWorkRefusal or "-",v and v.workClosedPasses or 0,
        v and v.workCreditedVertices or 0,v and v.workRejectedCredits or 0,
        (v and v.remainingMs or 0)/1000)..scopeLabel
end
-- Fresh local scope: never mutate a captured scope or transfer native
-- authority. Close parked observers, retain only settled journal debt,
-- and let a new coordinator reacquire references and fresh work credit.
function A.maybeHandoff(s,c,now)
    if not s.continuous or not s.playtestState
        or s.playtestState~=A.configuredCopy or s.playtestState.cancelled then return false end
    if s.handoffPoll and now-s.handoffPoll<1000 then return s.handoffRequested==true end
    s.handoffPoll=now
    local x,z=controlledPosition(s.mission)
    if not x then return s.handoffRequested==true end
    local distance=(x-s.scope.x)^2+(z-s.scope.z)^2
    local farm,parcel=farmAt(s.mission,s.scope.manager,x,z)
    local due=now-s.started>=A.COPY_SEARCH_MS
    if (s.scope.parcelWide or distance<18^2) and farm==s.scope.farm and parcel==s.scope.farmland and not due then
        s.handoffRequested=nil;s.handoffFundedSince=nil
        return false
    end
    s.handoffRequested=true
    -- c:step ran before this function: existing funded UP may continue,
    -- but do not admit additional DOWN while draining the old region.
    -- Never close an observer while a tracked agricultural pass is open.
    local passes=s.tracker.getDiagnostics()
    if type(passes)~="table" or passes.passActive~=0 or passes.shadowCloseErrors~=0 then
        s.handoffFundedSince=nil
        logCopy(s,"HANDOFF_WAIT_WORK_CLOSE")
        return true
    end
    if not A.cleanHandoff(c) then return true end
    if c:hasFundedRecovery() then
        s.handoffFundedSince=s.handoffFundedSince or now
        if now-s.handoffFundedSince<A.HANDOFF_FUNDED_WAIT_MS then
            logCopy(s,"HANDOFF_DRAIN_FUNDED_RECOVERY")
            return true
        end
        -- A blocked contact/foreign activity cannot hold the moving
        -- scope forever. Discard only transient credit, never paid debt.
        logCopy(s,"HANDOFF_FUNDED_WAIT_EXPIRED_SETTLED_DEBT_RETAINED")
    end
    local state=s.playtestState
    local reason=due and "LOCAL_WINDOW_RENEWAL" or "LOCAL_SCOPE_HANDOFF"
    local safe=c:close(reason)
    stopCopy(reason)
    if safe and not s.j.quarantined and not s.rt.nativeDamageQuarantined then
        state.armed=false;state.lastPoll=now;state.handoffs=(state.handoffs or 0)+1
        state.cleanGap=true;state.gapJournal=s.j;state.gapCount=s.j.observationCount
        print("RE Terrain Career Playtest | "..reason.." settled debt retained; fresh local admission required")
    else state.cancelled=true end
    return true
end
-- Session-only explicit authorization, pinned to this exact mission and
-- path. No ZIP edits, inferred copy, persistent opt-in or automatic
-- activation on the original career. A reload requires a new assertion
-- unless the owner separately configured the exact copied-save path.
function A.authorizePlaytest(q,confirmation,strong)
    local m=g_currentMission
    local info=m and m.missionInfo
    if confirmation~="COPY" or not finite(q) or q<0.003 or q>0.006
        or not info or info.isValid~=true or type(info.mapId)~="string" or info.mapId==""
        or type(info.savegameDirectory)~="string" or info.savegameDirectory==""
        or info.savegameDirectory:lower():match("tempsavegame[/\\]*$")
        or g_server==nil or info.isMultiplayer==true
        or (m.missionDynamicInfo and m.missionDynamicInfo.isMultiplayer==true)
        or A.active() or A.copyActive() then return false,"PLAYTEST_COPY_CONTEXT_REQUIRED" end
    A.playtestAuthorization={mission=m,enabled=true,continuous=true,confirmation="COPY",
        mapId=info.mapId,savegameDirectory=info.savegameDirectory,quantumM=q,strong=strong==true}
    A.configuredCopy=nil
    return true,"PLAYTEST COPY AUTHORIZED; wait for owned field and verified pair; cancel disables; reassert after reload"
end
function A.playtestPending()
    local s=A.configuredCopy
    local auth=A.playtestAuthorization
    return (auth and auth.mission==g_currentMission and not (s and s.cancelled))
        or (s and s.mission==g_currentMission and not s.cancelled and (s.pendingSave or not s.armed))
end
function A.cancelPlaytest()
    local s=A.configuredCopy
    if s and s.mission==g_currentMission then s.cancelled=true;s.armed=true;s.pendingSave=nil end
    A.playtestAuthorization=nil
    A.beforeSave()
end
function A.tryConfiguredCopy(rt,loaded)
    local fine=RealismExtensionsTerrainFineDensityReplay
    if fine and fine.active() then return false end
    local m=g_currentMission
    local info=m and m.missionInfo
    local cfg=RealismExtensionsConfig and RealismExtensionsConfig.terrainCareerPlaytest
    if A.playtestAuthorization and A.playtestAuthorization.mission==m then cfg=A.playtestAuthorization end
    if not cfg or cfg.enabled~=true or cfg.confirmation~="COPY"
        or type(cfg.mapId)~="string" or cfg.mapId==""
        or type(cfg.savegameDirectory)~="string" or cfg.savegameDirectory==""
        or not finite(cfg.quantumM) or cfg.quantumM<0.003 or cfg.quantumM>0.006
        or not info or info.isValid~=true or info.mapId~=cfg.mapId
        or info.savegameDirectory~=cfg.savegameDirectory or not finite(m.time)
        or info.isMultiplayer==true or (m.missionDynamicInfo and m.missionDynamicInfo.isMultiplayer==true)
        or g_server==nil or loaded~=true then return false end
    local state=A.configuredCopy
    if not state or state.mission~=m then
        state={mission=m,lastPoll=nil,armed=false,attempts=0,authorization=cfg}
        A.configuredCopy=state
    end
    if state.authorization~=cfg or state.cancelled then return false end
    if state.pendingSave then
        if not state.pendingSave.id or (state.savePoll and m.time-state.savePoll<5000) then return false end
        state.savePoll=m.time
        state.pendingSave.polls=(state.pendingSave.polls or 0)+1
        local persistence=RealismExtensionsTerrainPersistence
        local ok,assessment
        if persistence and persistence.assessSaveState then
            ok,assessment=pcall(persistence.assessSaveState,info)
        end
        if not ok or not assessment or assessment.pairStatus~="MATCHED"
            or assessment.reason~=state.pendingSave.id then
            if state.pendingSave.polls>=12 or (assessment and assessment.pairStatus=="CONFLICT") then
                state.pendingSave=nil;state.cancelled=true;state.armed=true
                print("RE Terrain Career Playtest | SAVE_PROMOTION_UNVERIFIED; no automatic rearm")
            end
            return false
        end
        state.pendingSave=nil;state.armed=false
        print("RE Terrain Career Playtest | PROMOTED_PAIR_MATCH; fresh admission required")
    end
    if state.armed or state.attempts>=120 or A.active() or A.copyActive()
        or (state.lastPoll and m.time-state.lastPoll<5000) then return false end
    state.lastPoll=m.time
    -- Avoid consuming attempts while on foot, outside owned farmland or
    -- before the existing runtime and journal have become eligible.
    if not rt or not rt.geometryJournal or rt.geometryJournal.paidPairVerified~=true
        or rt.geometryJournal.quarantined or rt.nativeDamageQuarantined then return false end
    local scope=A.makeLocalScope(m,A.COPY_LOCAL_RADIUS_M)
    if not scope then return false end
    state.attempts=state.attempts+1
    local ok,why=A.armCopy(rt,loaded,cfg.quantumM,cfg.confirmation,true,false,true,true,cfg.continuous==true and state or nil)
    if ok then
        state.armed=true;state.attempts=0
        state.cleanGap=nil;state.gapJournal=nil;state.gapCount=nil
        if A.copySession then
            A.copySession.playtestState=state
            A.copySession.continuous=cfg.continuous==true
        end
        print("RE Terrain Career Playtest | CONFIGURED_COPY_ARMED continuous="..tostring(cfg.continuous==true))
        return true
    end
    if state.lastReason~=why then
        state.lastReason=why
        print("RE Terrain Career Playtest | WAIT "..tostring(why))
    end
    return false
end
function A.update(rt,loaded)
    if not A.active() and not A.copyActive() and A.tryConfiguredCopy(rt,loaded) then
        return A.current
    end
    local c=regionalCoordinator()
    if A.copySession and A.copySession.multi then
        if not c or c~=A.copySession.coordinator then
            stopCopy(A.copySession.coordinator.reason or "MULTI_COORDINATOR_LOST")
        else multiSearch(A.copySession,c,rt,loaded) end
        return A.current
    end
    if c then
        if loaded~=true or rt~=c.rt then A.beforeSave()
        else c:step(c.mission.time) end
        return A.current
    end
    if A.copySession and A.transaction then
        if loaded~=true or rt~=A.copySession.rt or not copyContext(A.copySession) then
            A.beforeSave();return A.current
        end
        local s=A.copySession
        local now=g_currentMission.time
        if s.scope and (not s.accessChecked or now-s.accessChecked>=1000) then
            s.accessChecked=now
            local r=A.transaction.pilot.region
            local allowed,why=A.scopeAllows(s.scope,r.regionIx,r.regionIz,s.unit)
            if not allowed then
                A.transaction.pilot:abort(why)
                A.lastTransaction=A.transaction.pilot:status()
                A.transaction=nil;stopCopy(why);return A.current
            end
        end
        A.copySession.lastClock=now
    end
    if A.transaction then
        A.advanceAuthoritative()
        return A.current
    end
    if A.copySession then
        copySearch(A.copySession,rt,loaded)
        return A.current
    end
    local m=g_currentMission
    local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules
    local j=rt and rt.geometryJournal
    local planner=rt and rt.absoluteShadow
    if g_server==nil or not loaded or not m or not m.missionInfo or m.missionInfo.isValid~=true
        or type(m.missionInfo.mapId)~="string" or not finite(m.time)
        or not cfg or cfg.TerrainDeformation~=true or cfg.TerrainPermanentActuator~="SHADOW"
        or (m.missionDynamicInfo and m.missionDynamicInfo.isMultiplayer==true)
        or m.missionInfo.isMultiplayer==true
        or not j or not planner or not finite(j.unitM) or j.unitM<=0
        or type(planner.regionalQueue)~="table" or j.terrain~=m.terrainRootNode
        or planner.unitM~=j.unitM then
        A.reset();return nil
    end
    if not same(A.current,rt,m,j,planner) then
        A.current={rt=rt,mission=m,info=m.missionInfo,map=m.missionInfo.mapId,
            terrain=m.terrainRootNode,j=j,planner=planner,observations=j.observations,
            fences=j.recoveryFences,seen={},seenCount=0,lastMs=nil,
            regions=0,blocked=0,recovery=0,fresh=0,scanDone=false,scheduler=A.newRegionalScheduler()}
    end
    local s=A.current
    local trial=RealismExtensionsTerrainRegionalSession
    local cal=RealismExtensionsTerrainAbsoluteSetterCalibration
    local tr=RealismExtensionsTerrainControlledWriteTrial
    if j.quarantined or rt.nativeDamageQuarantined or rt.absoluteHeightBudget
        or (trial and trial.isSearching()) or (cal and cal.used)
        or (tr and (tr.armed or tr.pending or tr.reserved)) then
        s.state="PAUSED";s.lastReport=nil;s.lastPreflight=nil;s.lastAdmission=nil
        return s
    end
    if s.lastMs and m.time<s.lastMs then A.reset();return nil end
    if s.lastMs and m.time-s.lastMs<A.INTERVAL_MS then return s end
    s.lastMs=m.time;s.state="SCANNING"
    -- Discovery and review are separate. At most one live notification
    -- and one bounded saved scan on alternate intervals; one fresh review
    -- per interval. The explicit single-region COPY path is unchanged.
    local tracker=RealismExtensionsTerrainPassTracker
    local passes=tracker and tracker.getDiagnostics and tracker.getDiagnostics() or nil
    local now=m.time
    local scheduler=s.scheduler
    scheduler:prune(now)
    local live=planner:takeRegion()
    if live then scheduler:offer(live.ix,live.iz,"LIVE",now) end
    if s.scanDone then
        s.scanDoneMs=s.scanDoneMs or now
        if now-s.scanDoneMs>=A.SAVED_RESCAN_MS then
            s.scanDone=false;s.scanDoneMs=nil;s.cursor=nil;s.scanRestarted=nil
            s.seen={};s.seenCount=0
        end
    end
    s.savedTurn=not s.savedTurn
    if s.savedTurn or not live then
        local ix,iz=nextSavedRegion(s)
        if ix then scheduler:offer(ix,iz,"SAVED",now) end
    end
    local entry=scheduler:pick(now)
    if not entry then return s end
    local ix,iz=entry.ix,entry.iz
    local report=planner:inspectRegionalRegion(ix,iz,j,passes)
    s.lastReport=report;s.lastPreflight=nil
    local ok,result=pcall(A.inspectRegion,j,ix,iz,now)
    if not ok then result={state="BLOCKED",reason="LOCAL_INSPECTION_EXCEPTION",region=key(ix,iz)} end
    s.lastAdmission=result;s.regions=s.regions+1
    if result.state=="BLOCKED" then s.blocked=s.blocked+1
    elseif result.state=="RECOVERY_REFERENCE_READY" then s.recovery=s.recovery+1
    elseif result.state=="FRESH_MODEL_REGION" then
        s.fresh=s.fresh+1
        local F=RealismExtensionsTerrainRegionalPreflight
        if F and report and report.broad>0 then
            local ran,v=pcall(F.inspectRuntime,planner,report,rt,passes)
            if ran then s.lastPreflight=v end
        end
    end
    scheduler:review(entry,result,report,now)
    return s
end
function A.summary(s)
    local a=s and s.lastAdmission
    local q=s and s.scheduler
    local stats=q and q.stats or {}
    return string.format("TerrainCareerAdmission | NO_WRITE state=%s regions=%d fresh=%d recovery=%d localBlocked=%d region=%s result=%s reason=%s roster=%d rosterFull=%d expired=%d reviewedLive=%d reviewedSaved=%d replaced=%d",
        s and s.state or "UNAVAILABLE",s and s.regions or 0,s and s.fresh or 0,
        s and s.recovery or 0,s and s.blocked or 0,a and a.region or "-",
        a and a.state or "-",a and a.reason or "-",q and q.count or 0,
        stats.full or 0,stats.expired or 0,stats.live or 0,stats.saved or 0,stats.replaced or 0)
end
return A
