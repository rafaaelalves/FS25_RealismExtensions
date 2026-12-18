-- Explicit disposable-session selector. No native setter in this module.
-- SHADOW remains the default; only one regional worked experiment can
-- consume the existing calibration one-shot. The user supplies a known
-- research q for the loaded map; local lattice agreement is necessary but
-- is NOT independent proof of a map setter calibration.
RealismExtensionsTerrainRegionalSession=RealismExtensionsTerrainRegionalSession or {}
local S=RealismExtensionsTerrainRegionalSession
S.VERSION=1
S.MAX_SEARCH_MS=600000
S.CANDIDATE_TTL_MS=12000
S.POLL_MS=1000
S.CLEAR_MS=500
local function finite(n)return type(n)=="number" and n==n and math.abs(n)~=math.huge end
local function log(msg)
    local line="RE Regional Session | "..tostring(msg)
    if type(print)=="function" then print(line) end
    return line
end
function S.isSearching()
    return S.current~=nil and S.current.state=="SEARCHING"
end
local function gate(s,why)
    if s.gate~=why then
        s.gate=why
        log(why.." region="..(s.candidate and s.candidate.region or "-"))
    end
end
function S.abort(reason)
    if not S.isSearching() then return false end
    local s=S.current
    s.state="STOPPED";s.reason=reason;s.candidate=nil;s.clearSince=nil
    log("SEARCH STOPPED "..tostring(reason).." NO_WRITE")
    return true
end
function S.reset()
    S.abort("MISSION_UNLOAD")
    S.current=nil
end
local function context(s)
    local m=s.mission
    local rt=s.rt
    local j=s.j
    local c=RealismExtensionsConfig and RealismExtensionsConfig.modules
    return g_server~=nil and g_currentMission==m and m.missionInfo==s.info
        and s.info.isValid==true and s.info.savegameDirectory==s.directory
        and s.info.mapId==s.map and m.terrainRootNode==s.terrain
        and RealismExtensionsTerrainRuntime==rt and rt.absoluteShadow==s.planner
        and rt.geometryJournal==j and rt.writer==s.writer
        and j.terrain==s.terrain and j.unitM==s.unit and not j.quarantined
        and not rt.nativeDamageQuarantined and rt.absoluteHeightBudget==nil
        and RealismExtensionsTerrainAbsoluteSetterCalibration==s.cal and not s.cal.used
        and c==s.cfg and c.TerrainPermanentActuator=="SHADOW"
        and c.TerrainControlledWriteTrial==true and c.TerrainDeformation==true
        and c.TerrainRecovery==true and c.TerrainCausalRecovery==true
        and RealismExtensionsTerrainControlledWriteTrial==s.tr
        and s.tr.isSinglePlayer() and not s.tr.armed and not s.tr.pending and not s.tr.reserved
        and RealismExtensionsTerrainPassTracker==s.tracker and s.tracker.active==s.active
        and s.tracker.shadowCloseErrors==0 and finite(s.tracker.started)
        and s.tracker.started>=s.lastStarts
        and RealismExtensionsTerrainNativeQueueProbe==s.qp and s.qp.owner==s.queueOwner
        and s.qp.stats==s.queueStats and s.qp.pollIntegrity()==true
        and RealismExtensionsTerrainNativeSpatialProbe==s.sp and s.sp.owner==s.spatialOwner
        and s.sp.stats==s.spatialStats and s.sp.checkIntegrity()==true
        and finite(s.queueStats.submissions) and finite(s.spatialStats.directSubmissions)
        and finite(s.spatialStats.queueSubmissions)
        and RealismExtensionsLoadedContactRegistry==s.contacts and s.contacts.overlapsCircle==s.overlap
        and RealismExtensionsTerrainWheelCollisionProbe==s.ray and s.ray.scanMainRay==s.scan
        and setTerrainHeightAtWorldPos==s.setter
        and finite(m.time) and m.time>=s.started and m.time>=s.lastClock
end
function S.arm(quantum,confirmation)
    if confirmation~="COPY" or S.isSearching() then return false,log("COPY_AND_IDLE_REQUIRED") end
    local q=tonumber(quantum)
    if not finite(q) or q<0.003 or q>0.006 then return false,log("EXPLICIT_MAP_RESEARCH_QUANTUM_REQUIRED") end
    local m=g_currentMission
    local info=m and m.missionInfo
    local rt=RealismExtensionsTerrainRuntime
    local j=rt and rt.geometryJournal
    local p=rt and rt.absoluteShadow
    local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules
    local tr=RealismExtensionsTerrainControlledWriteTrial
    local cal=RealismExtensionsTerrainAbsoluteSetterCalibration
    local tracker=RealismExtensionsTerrainPassTracker
    local qp=RealismExtensionsTerrainNativeQueueProbe
    local sp=RealismExtensionsTerrainNativeSpatialProbe
    local contacts=RealismExtensionsLoadedContactRegistry
    local ray=RealismExtensionsTerrainWheelCollisionProbe
    if not info or type(info.mapId)~="string" or info.mapId==""
        or type(info.savegameDirectory)~="string" or info.savegameDirectory==""
        or not finite(m.time) or not j or not finite(j.unitM) or j.unitM<=0
        or not finite(j.terrain) or j.terrain<=0 or not p or not rt.writer
        or type(p.regionalReport)~="function" or type(p.regionalQueue)~="table"
        or type(p.regionalSeen)~="table" or p.unitM~=j.unitM
        or not cfg or not tr or not cal or type(cal.startRegionalWorkedTrial)~="function"
        or not tracker or type(tracker.active)~="table" or not finite(tracker.started)
        or not qp or not qp.owner or not qp.stats or not sp or not sp.owner or not sp.stats
        or not contacts or type(contacts.overlapsCircle)~="function"
        or not ray or type(ray.scanMainRay)~="function"
        or type(setTerrainHeightAtWorldPos)~="function" then
        return false,log("SEARCH_CONTEXT_UNAVAILABLE")
    end
    local s={state="SEARCHING",mission=m,info=info,directory=info.savegameDirectory,
        map=info.mapId,terrain=j.terrain,unit=j.unitM,rt=rt,j=j,planner=p,writer=rt.writer,
        cfg=cfg,tr=tr,cal=cal,tracker=tracker,active=tracker.active,lastStarts=tracker.started,
        qp=qp,sp=sp,queueOwner=qp.owner,spatialOwner=sp.owner,
        queueStats=qp.stats,spatialStats=sp.stats,contacts=contacts,overlap=contacts.overlapsCircle,
        ray=ray,scan=ray.scanMainRay,setter=setTerrainHeightAtWorldPos,
        started=m.time,lastClock=m.time,lastPoll=m.time-S.POLL_MS,
        checked=0,refused=0,calibration={mapId=info.mapId,terrain=j.terrain,unitM=j.unitM,
            quantumM=q,evidenceId="EXPLICIT_USER_MAP_RESEARCH_Q"}}
    -- Name the real precondition instead of a single opaque refusal.
    if j.quarantined then return false,log("SEARCH_HISTORY_QUARANTINED:"..tostring(j.quarantineReason)
        .."; use saveState and recovery guidance; do not repeat trial") end
    if rt.nativeDamageQuarantined then return false,log("SEARCH_NATIVE_DAMAGE_QUARANTINED") end
    if cal.used then return false,log("SEARCH_ONE_SHOT_CONSUMED") end
    if not tr.isSinglePlayer() or tr.armed or tr.pending or tr.reserved then
        return false,log("SEARCH_TRIAL_NOT_IDLE_OR_MULTIPLAYER")
    end
    if cfg.TerrainPermanentActuator~="SHADOW" or cfg.TerrainControlledWriteTrial~=true
        or cfg.TerrainDeformation~=true or cfg.TerrainRecovery~=true or cfg.TerrainCausalRecovery~=true then
        return false,log("SEARCH_PROFILE_UNAVAILABLE")
    end
    if not qp.pollIntegrity() or not sp.checkIntegrity() then
        return false,log("SEARCH_NATIVE_OBSERVERS_UNVERIFIED")
    end
    if tracker.shadowCloseErrors~=0 then return false,log("SEARCH_WORK_TRACKER_ERRORS") end
    local ok,valid=pcall(context,s)
    if not ok or not valid then return false,log("SEARCH_CONTEXT_UNVERIFIED:"..(ok and "identity_or_clock" or tostring(valid))) end
    -- Discard only old queue notifications. Model history is unchanged;
    -- the next eligible notification must come from new positive growth
    -- in this session. Previously observed same-mission demand may contribute.
    p.regionalQueue={};p.regionalSeen={}
    S.current=s
    return true,log(string.format("ARMED COPY map=%q q=%.12f source=USER_RESEARCH_ASSERTION deadlineMs=%d DRIVE_TO_GENERATE_DEMAND NO_SAVE",
        s.map,q,S.MAX_SEARCH_MS))
end
local function drop(s,why)
    s.refused=s.refused+1
    gate(s,why)
    s.candidate=nil;s.clearSince=nil
end
local function advance(s)
    if not context(s) then return S.abort("SEARCH_CONTEXT_CHANGED") end
    local now=s.mission.time
    if now==s.lastClock then return end
    s.lastClock=now;s.lastStarts=s.tracker.started
    if now-s.started>S.MAX_SEARCH_MS then return S.abort("SEARCH_TIMEOUT") end
    if s.candidate and now-s.selectedMs>S.CANDIDATE_TTL_MS then
        drop(s,"CANDIDATE_EXPIRED")
    end
    if not s.candidate then
        if now-s.lastPoll<S.POLL_MS then return end
        s.lastPoll=now
        local passes=s.tracker.getDiagnostics()
        local r=s.planner:regionalReport(s.j,passes)
        if r.state~="SAMPLED_NOT_AUTHORIZED" then gate(s,"WAIT_NEW_WHEEL_DEMAND");return end
        s.checked=s.checked+1
        if r.broad<=0 or r.peakBroadM<2*s.calibration.quantumM then
            s.refused=s.refused+1;gate(s,"WAIT_BROAD_TWO_QUANTA");return
        end
        s.candidate=r;s.selectedMs=now
    end
    local r=s.candidate
    if next(s.active)~=nil or s.j.pendingCount~=0 or s.j.reservedObservationSlots~=0
        or s.writer.nativeCausalPending or s.writer:getQueueSize()~=0 then
        s.clearSince=nil;gate(s,"WAIT_IDLE");return
    end
    -- 6u encloses both possible 4.5u contact circles for the selected
    -- vertex offset within the 3x3 region. Check every advancing tick.
    local contact=s.overlap(r.regionIx*s.unit,r.regionIz*s.unit,6*s.unit,now)
    if type(contact)~="boolean" then return S.abort("CONTACT_QUERY_UNVERIFIED") end
    if contact then s.clearSince=nil;gate(s,"WAIT_CLEAR_CONTACTS");return end
    local counts=table.concat({s.tracker.started,s.queueStats.submissions,
        s.spatialStats.directSubmissions,s.spatialStats.queueSubmissions},":")
    if not s.clearSince or s.clearCounts~=counts then
        s.clearSince=now;s.clearCounts=counts;gate(s,"WAIT_CLEAR_INTERVAL");return
    end
    if now-s.clearSince<S.CLEAR_MS then return end
    -- No stale snapshot reuse. Existing adapter reprojects, checks lattice,
    -- both halos, all identity and physical shape before arming anything.
    s.state="HANDOFF"
    local ok,why=s.cal.startRegionalWorkedTrial(r,s.calibration,"COPY")
    if ok then
        s.state="SELECTED";s.reason=why;s.candidate=nil
        log("SELECTED "..r.region.." ONE_SESSION_CONSUMED")
    elseif s.cal.used then
        s.state="STOPPED";s.reason="HANDOFF_CONSUMED_UNVERIFIED"
        s.cal.abortWorkedSettled(s.reason)
        log(s.reason.." QUIT_COPY_WITHOUT_SAVE")
    else
        s.state="SEARCHING";drop(s,"CANDIDATE_REFUSED:"..tostring(why))
    end
end
function S.update()
    if not S.isSearching() then return end
    local s=S.current
    local ok,err=pcall(advance,s)
    if not ok then
        if s.state=="HANDOFF" and s.cal.used then
            s.state="STOPPED";s.reason="HANDOFF_EXCEPTION"
            s.cal.abortWorkedSettled(s.reason)
            log(s.reason.." "..tostring(err).." QUIT_COPY_WITHOUT_SAVE")
        else
            s.state="SEARCHING";S.abort("SEARCH_EXCEPTION:"..tostring(err))
        end
    end
end
function S.status()
    local s=S.current
    if not s then return false,log("IDLE NO_WRITE") end
    local msg=log(string.format("STATUS state=%s gate=%s reason=%s map=%q checked=%d refused=%d region=%s",
        s.state,tostring(s.gate),tostring(s.reason),s.map,s.checked,s.refused,
        s.candidate and s.candidate.region or "-"))
    if s.state=="SELECTED" then s.cal.workedStatus() end
    return true,msg
end
return S
