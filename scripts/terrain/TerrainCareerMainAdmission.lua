-- Bounded mission-owned MAIN admission scheduler. This is the actual
-- career journal and planner, NEVER a promoted private trial ledger.
-- No setter, native queue submission, pass credit or production write
-- permission. A prepared snapshot expires at the end of inspection.
RealismExtensionsTerrainCareerMainAdmission=RealismExtensionsTerrainCareerMainAdmission or {}
local A=RealismExtensionsTerrainCareerMainAdmission
A.VERSION=1
A.INTERVAL_MS=5000
A.SCAN_LIMIT=32
local function finite(v)return type(v)=="number" and v==v and math.abs(v)~=math.huge end
local function key(x,z)return tostring(x)..":"..tostring(z) end
local function integer(v)return finite(v) and v==math.floor(v) and math.abs(v)<=999996 end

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
function A.active() return A.transaction~=nil end
function A.beforeSave()
    local t=A.transaction
    if not t then return true end
    t.pilot:abort("CAREER_SAVE_INTERRUPTED_TRANSACTION")
    A.lastTransaction=t.pilot:status()
    A.transaction=nil
    return not t.pilot.j.quarantined
end
function A.reset()
    if A.transaction then A.beforeSave() end
    A.current=nil;A.lastTransaction=nil
end
local function startAuthoritative(rt,loaded,report,quantum,confirmation,resume)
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
        or (not resume and report.state~="SAMPLED_NOT_AUTHORIZED") then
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
    local function exclusive()
        local x=context()
        return sessionValid() and x.server and x.shadow and x.trialIdle and x.workIdle and x.writerIdle
            and x.observersIntact() and qs.submissions==sub and ss.directSubmissions==direct
            and ss.queueSubmissions==queued and tracker.started==starts
    end
    local clearSince,clearCounts
    local function prepareRecovery()
        if not sessionValid() then return false end
        local x=context()
        if not x.trialIdle or not x.workIdle or not x.writerIdle or not x.observersIntact()
            or not x.contactClear or not x.contactClear(report.regionIx*j.unitM,report.regionIz*j.unitM,6*j.unitM,m.time) then
            clearSince=nil;return false
        end
        local counts=table.concat({tracker.started,qs.submissions,ss.directSubmissions,ss.queueSubmissions},":")
        if not clearSince or counts~=clearCounts then clearSince=m.time;clearCounts=counts;return false end
        if m.time-clearSince<500 then return false end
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
    local pilot,why=makePilot({explicitResearchPermission=true,disposableSaveConfirmed=true,
        multiVertex=true,liveJournal=j,planner=p,region=report,
        calibration={mapId=map,terrain=terrain,unitM=j.unitM,quantumM=quantum,
            evidenceId="EXPLICIT_CAREER_COPY_RESEARCH_Q"},
        verifyExclusive=exclusive,getContext=context,scanRay=scan,
        sessionValid=sessionValid,prepareRecovery=prepareRecovery,
        writeHeight=function(x,z,y)return setter(terrain,x,0,z,y) end},rt)
    if not pilot then return false,why end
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
    if not ok or not accepted or t.pilot.state=="COMPLETE" then
        A.lastTransaction=t.pilot:status()
        A.transaction=nil
    end
    return true,why
end
function A.observeWork(op,id)
    local t=A.transaction
    if t and t.pilot.state=="WAIT_WORK" then
        local ok,v,why=pcall(t.pilot.observeMultiWork,t.pilot,op,id)
        if not ok then A.beforeSave();return nil,tostring(v) end
        return v,why
    end
end
function A.closeWork(vehicle,kind,summary)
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
                    return ix,iz
                end
            end
        end
    end
end
function A.update(rt,loaded)
    if A.transaction then
        A.advanceAuthoritative()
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
            regions=0,blocked=0,recovery=0,fresh=0,scanDone=false}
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
    -- Alternate bounded saved-rut scan and live-demand queue consumption.
    -- The manually armed research selector always owns the queue first.
    local tracker=RealismExtensionsTerrainPassTracker
    local passes=tracker and tracker.getDiagnostics and tracker.getDiagnostics() or nil
    local ix,iz,report
    s.savedTurn=not s.savedTurn
    if s.savedTurn then ix,iz=nextSavedRegion(s) end
    if not ix and #planner.regionalQueue>0 then
        report=planner:regionalReport(j,passes)
        ix,iz=report.regionIx,report.regionIz
        s.lastReport=report;s.lastPreflight=nil
    elseif not ix and not s.savedTurn then ix,iz=nextSavedRegion(s) end
    if not ix then return s end
    local ok,result=pcall(A.inspectRegion,j,ix,iz,m.time)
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
    return s
end
function A.summary(s)
    local a=s and s.lastAdmission
    return string.format("TerrainCareerAdmission | NO_WRITE state=%s regions=%d fresh=%d recovery=%d localBlocked=%d region=%s result=%s reason=%s",
        s and s.state or "UNAVAILABLE",s and s.regions or 0,s and s.fresh or 0,
        s and s.recovery or 0,s and s.blocked or 0,a and a.region or "-",
        a and a.state or "-",a and a.reason or "-")
end
return A
