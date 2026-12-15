-- Read-only regional admission for the prospective real wheel-demand pilot.
-- Does not call a setter, reserve native jobs, create ownership or promote
-- a local lattice fit into verified map quantum. One fresh 7x7 snapshot,
-- one bounded 3x3 model envelope. Never a reusable execution permission.
RealismExtensionsTerrainRegionalPreflight =
    RealismExtensionsTerrainRegionalPreflight or {}
local F=RealismExtensionsTerrainRegionalPreflight
F.VERSION=6
local function finite(x)
    return type(x)=="number" and x==x and math.abs(x)~=math.huge
end
local function key(x,z)return tostring(x)..":"..tostring(z) end
local function checked(fn,...)
    if type(fn)~="function" then return false end
    local ok,v=pcall(fn,...)
    return ok and v==true
end

-- Fixed, explicitly synthetic recovery specimen. No wheel demand is
-- created or promoted. Two adjacent MAIN vertices, two quanta each.
-- Same added-gradient ceiling as the natural research envelope.
function F.fixturePatch(ix,iz,u,q)
    if not finite(ix) or not finite(iz) or ix~=math.floor(ix) or iz~=math.floor(iz)
        or math.abs(ix)>999996 or math.abs(iz)>999996
        or not finite(u) or u<=0 or not finite(q) or q<0.003 or q>0.006
        or 2*q>0.02*u then return nil,"FIXTURE_GRID_OR_GRADIENT_REFUSED" end
    return {points={
        {ix=ix,iz=iz,key=key(ix,iz),steps=2,targetDepthM=2*q},
        {ix=ix+1,iz=iz,key=key(ix+1,iz),steps=2,targetDepthM=2*q}},
        candidateVertices=2,wholeSteps=4,peakDepthM=2*q,
        state="SYNTHETIC_RECOVERY_FIXTURE_ONLY",doesNotWrite=true,authorizesMainWrite=false}
end
function F.inspect(planner,report,journal,ctx,fixture,reentry,allowFixedCompleted,gradient)
    local r={state="REFUSED",reason="NO_BROAD_REGION",region="-",map="-",
        heightSamples=0,lattice="NOT_CHECKED",hypothesisQuantumM=nil,
        candidateVertices=0,wholeSteps=0,peakDepthM=0,
        contact="NOT_CHECKED",shape="NOT_CHECKED",key="-",
        doesNotWrite=true,authorizesMainWrite=false}
    local function stop(why,k)
        r.reason=why;r.key=k or "-";return r
    end
    if type(report)~="table" then return r end
    r.region=report.region or "-"
    if fixture==true then
        if report.state~="RECOVERY_FIXTURE_ONLY" then return stop("FIXTURE_REPORT_REQUIRED") end
    elseif report.state~="SAMPLED_NOT_AUTHORIZED" or not finite(report.broad)
        or report.broad<=0 then return r end
    local ix,iz=report.regionIx,report.regionIz
    local u=planner and planner.unitM
    if not finite(u) or u<0.125 or u>4 or not finite(ix) or not finite(iz)
        or ix~=math.floor(ix) or iz~=math.floor(iz)
        or math.abs(ix)>1e7-4 or math.abs(iz)>1e7-4
        or key(ix,iz)~=report.region
        or type(planner.planMainPatch)~="function" then
        return stop("REGION_GRID_UNAVAILABLE")
    end
    if type(ctx)~="table" or type(ctx.mapId)~="string" or ctx.mapId==""
        or ctx.terrain~= (journal and journal.terrain)
        or not finite(ctx.terrain) or ctx.terrain<=0
        or not finite(ctx.nowMs) or ctx.nowMs<0 or ctx.shadow~=true
        or ctx.server~=true then
        return stop("MAP_OR_SERVER_CONTEXT_UNAVAILABLE")
    end
    r.map=ctx.mapId
    if type(journal)~="table" or journal.unitM~=u
        or type(journal.getHeight)~="function"
        or type(journal.observations)~="table"
        or type(journal.pendingByVertex)~="table"
        or type(journal.recoveryFences)~="table"
        or type(journal.recoveryProofs)~="table" then
        return stop("JOURNAL_UNAVAILABLE")
    end
    if journal.quarantined~=false then return stop("JOURNAL_QUARANTINED") end
    if journal.pendingCount~=0 or journal.reservedObservationSlots~=0
        or ctx.writerIdle~=true or ctx.trialIdle~=true then
        return stop("WRITER_OR_TRIAL_NOT_IDLE")
    end
    if ctx.workIdle~=true then return stop("TRACKED_WORK_NOT_IDLE") end
    if not checked(ctx.observersIntact) then return stop("NATIVE_OBSERVERS_UNVERIFIED") end
    -- Exclude ANY historic observation/fence/proof in the entire halo,
    -- including unowned records: fresh pilot only, never repair old ruts.
    local heights,points={},{}
    for x=ix-3,ix+3 do for z=iz-3,iz+3 do
        local k=key(x,z)
        if journal.observations[k]~=nil then return stop("HALO_OBSERVED",k) end
        if journal.recoveryFences[k]~=nil and not reentry then return stop("HALO_FENCED",k) end
        if journal.pendingByVertex[k]~=nil then return stop("HALO_PENDING",k) end
        if journal.recoveryProofs[k]~=nil then return stop("HALO_RECOVERY_PROOF",k) end
    end end
    if type(ctx.contactClear)~="function" then return stop("CONTACT_REGISTRY_UNAVAILABLE") end
    if not checked(ctx.contactClear,ix*u,iz*u,4.5*u,ctx.nowMs) then
        r.contact="BLOCKED_OR_UNKNOWN";return stop("CONTACT_NOT_CLEAR")
    end
    r.contact="OBSERVED_CLEAR_NOT_COMPLETE"
    for x=ix-3,ix+3 do for z=iz-3,iz+3 do
        local k=key(x,z)
        local ok,y=pcall(journal.getHeight,journal,x*u,z*u)
        if not ok or not finite(y) then return stop("HALO_HEIGHT_UNAVAILABLE",k) end
        heights[#heights+1]=y
        points[#points+1]={key=k,x=x*u,z=z*u,y=y}
        r.heightSamples=#heights
    end end
    local probe=RealismExtensionsTerrainMainHeightLatticeProbe
    if not probe or type(probe.analyzeHeights)~="function" then
        return stop("LATTICE_ANALYZER_UNAVAILABLE")
    end
    local lattice,why=probe.analyzeHeights(heights)
    if not lattice then r.lattice=why or "UNAVAILABLE";return stop("LATTICE_UNAVAILABLE") end
    r.lattice=lattice.status
    local q=lattice.best and lattice.best.quantumM
    if lattice.status~="ONE_LATTICE_CANDIDATE" or not finite(q)
        or q<0.00025 or q>0.05 then return stop("LOCAL_QUANTUM_UNRESOLVED") end
    if reentry then
        -- Independently resolve exact saved q from the already sampled
        -- halo. Allow only decimal representation tolerance versus the
        -- measured lattice; never change saved proof/receipt identity.
        local savedQ
        local J=RealismExtensionsTerrainGeometryJournal
        for _,p in ipairs(points) do
            local f=journal.recoveryFences[p.key]
            if f then
                if not J or not J.validPaidCompleted(f)
                    or math.abs(f.paidQuantumM-q)>1e-12
                    or (savedQ and savedQ~=f.paidQuantumM) then
                    return stop("COMPLETED_EPOCH_LATTICE_MISMATCH",p.key)
                end
                savedQ=f.paidQuantumM
            end
        end
        if not savedQ then return stop("COMPLETED_EPOCH_REFERENCE_MISSING") end
        q=savedQ
        local e,why=planner:completedEpochReport(journal,ix,iz,q)
        if not e or (allowFixedCompleted and e.haloReferences<1)
            or (not allowFixedCompleted and (e.references<1 or e.references~=e.haloReferences or e.ready~=e.references)) then
            return stop(why or "COMPLETED_EPOCH_FULL_SUPPORT_REQUIRED")
        end
    end
    r.hypothesisQuantumM=q
    local patch,reason
    if fixture==true then patch,reason=F.fixturePatch(ix,iz,u,q)
    else patch,reason=planner:planMainPatch(ix,iz,1,q,gradient==0.04 and 0.04 or 0.02) end
    if not patch then return stop(reason or "MODEL_ENVELOPE_UNAVAILABLE") end
    r.shape=fixture==true and "SYNTHETIC_FIXTURE_ONLY" or "MODEL_ENVELOPE_ONLY"
    r.candidateVertices=patch.candidateVertices
    r.wholeSteps=patch.wholeSteps
    r.peakDepthM=patch.peakDepthM
    if patch.wholeSteps<=0 then return stop("NO_WHOLE_SUPPORTED_PATCH") end
    -- This is input to a future explicit disposable pilot. No candidate
    -- can use this snapshot as a live guard; it expires immediately.
    r.state="RESEARCH_PLAN_ONLY"
    r.reason="QUANTUM_PROVENANCE_AND_EXECUTION_GATES_REQUIRED"
    r.snapshot={points=points,patch=patch,terrain=ctx.terrain,
        mapId=ctx.mapId,observedMs=ctx.nowMs,expiresImmediately=true}
    return r
end

-- Runtime adapter is deliberately narrower than a production writer.
-- No fallback to nominal historic calibration, no synthetic demand.
function F.runtimeContext(rt,passes)
    local m=g_currentMission
    local info=m and m.missionInfo
    local j=rt and rt.geometryJournal
    local writer=rt and rt.writer
    local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules
    local tr=RealismExtensionsTerrainControlledWriteTrial
    local qp=RealismExtensionsTerrainNativeQueueProbe
    local sp=RealismExtensionsTerrainNativeSpatialProbe
    local contacts=RealismExtensionsLoadedContactRegistry
    local map=info and (info.mapId or info.mapTitle)
    local ctx={
        mapId=info and info.isValid==true and map or nil,
        terrain=m and m.terrainRootNode,nowMs=m and m.time,
        server=g_server~=nil,shadow=cfg and cfg.TerrainPermanentActuator=="SHADOW",
        writerIdle=writer~=nil and rt.nativeDamageQuarantined~=true
            and rt.absoluteHeightBudget==nil and writer.nativeCausalPending~=true
            and checked(function() return writer:getQueueSize()==0 end),
        trialIdle=tr~=nil and not tr.armed and not tr.pending and not tr.reserved
            and checked(tr.isSinglePlayer),
        workIdle=type(passes)=="table" and passes.passActive==0
            and passes.shadowCloseErrors==0,
        observersIntact=function()
            return qp~=nil and sp~=nil and checked(qp.pollIntegrity)
                and checked(sp.checkIntegrity)
        end,
        contactClear=contacts and type(contacts.overlapsCircle)=="function"
            and function(x,z,radius,ms)
                return contacts.overlapsCircle(x,z,radius,ms)==false
            end or nil
    }
    return ctx
end
function F.inspectRuntime(planner,report,rt,passes)
    return F.inspect(planner,report,rt and rt.geometryJournal,F.runtimeContext(rt,passes))
end

function F.summary(r)
    return string.format(
        "TerrainRegionalPreflight | NO_WRITE state=%s reason=%s region=%s key=%s map=%q heights=%d lattice=%s hypothesisQ=%s vertices=%d wholeSteps=%d peakM=%.6f contact=%s shape=%s authority=false",
        r.state,r.reason,r.region,r.key,r.map,r.heightSamples,r.lattice,
        r.hypothesisQuantumM and string.format("%.12f",r.hypothesisQuantumM) or "-",
        r.candidateVertices,r.wholeSteps,r.peakDepthM,r.contact,r.shape)
end
return F
