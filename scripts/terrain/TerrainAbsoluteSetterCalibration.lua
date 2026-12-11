-- Research-only native ABSOLUTE-height command, not ADDITIVE deformation.
-- One voluntary, destructive-to-the-disposable-save experiment. No wheel
-- pass, no inferred map quantum, no automatic retries, no recovery ownership.
-- The SHADOW production wheel path remains entirely non-writing.
RealismExtensionsTerrainAbsoluteSetterCalibration =
    RealismExtensionsTerrainAbsoluteSetterCalibration or {}
local Cal=RealismExtensionsTerrainAbsoluteSetterCalibration
Cal.REQUEST_M=0.0015
Cal.used=Cal.used==true
Cal.VERSION=12
Cal.pendingWitness=nil
Cal.persistRequested=false
Cal.witnessSaveAttempted=false
Cal.witnessOriginMission=nil
Cal.witnessOriginInfo=nil
Cal.witnessOriginDirectory=nil

local function finite(v)
    return type(v)=="number" and v==v
        and v~=-math.huge and v~=math.huge
end
local function report(s)
    local line="RE Absolute Cal | "..tostring(s)
    if type(print)=="function" then print(line) end
    return line
end
local function absoluteContext(requiredDepthM)
    if Cal.used then return nil,"SESSION_ONE_SHOT_ALREADY_CONSUMED" end
    local selector=RealismExtensionsTerrainRegionalSession
    if selector and selector.isSearching() then return nil,"REGIONAL_SEARCH_ACTIVE" end
    requiredDepthM=requiredDepthM or Cal.REQUEST_M
    if not finite(requiredDepthM) or requiredDepthM<=0
        or requiredDepthM>0.012 then
        return nil,"INVALID_RESEARCH_DEPTH"
    end
    local cfg=RealismExtensionsConfig
    local m=cfg~=nil and cfg.modules or nil
    if m==nil or m.TerrainPermanentActuator~="SHADOW"
        or m.TerrainControlledWriteTrial~=true then
        return nil,"SHADOW_TRIAL_PROFILE_REQUIRED"
    end
    local trial=RealismExtensionsTerrainControlledWriteTrial
    if trial==nil or type(trial.isSinglePlayer)~="function"
        or not trial.isSinglePlayer()
        or trial.armed==true or trial.pending==true
        or trial.reserved~=nil then
        return nil,"SINGLEPLAYER_IDLE_TRIAL_REQUIRED"
    end
    local rt=RealismExtensionsTerrainRuntime
    local gp=RealismExtensionsTerrainGeometryProbe
    local journal=rt~=nil and rt.geometryJournal or nil
    local writer=rt~=nil and rt.writer or nil
    if rt==nil or rt.nativeDamageQuarantined==true
        or journal==nil or writer==nil
        or not finite(journal.unitM) or journal.unitM<=0
        or not finite(journal.terrain) or journal.terrain<=0
        or type(journal.getLoweringBudget)~="function"
        or type(journal.enumerateVertices)~="function"
        or type(journal.begin)~="function"
        or type(journal.complete)~="function"
        or type(journal.validateBeforeSubmit)~="function"
        or type(journal.getHeight)~="function"
        or type(writer.getQueueSize)~="function"
        or writer.nativeCausalPending==true or writer:getQueueSize()~=0 then
        return nil,"NATIVE_GEOMETRY_OR_WRITER_NOT_IDLE"
    end
    local q=RealismExtensionsTerrainNativeQueueProbe
    local sp=RealismExtensionsTerrainNativeSpatialProbe
    if q==nil or sp==nil or q.owner==nil or sp.owner==nil
        or type(q.pollIntegrity)~="function"
        or type(sp.checkIntegrity)~="function"
        or q.pollIntegrity()~=true
        or sp.checkIntegrity()~=true then
        return nil,"NATIVE_OBSERVERS_NOT_INSTALLED_OR_INTACT"
    end
    if gp==nil or gp.position==nil or gp.previous==nil
        or not finite(gp.position.x) or not finite(gp.position.z)
        or not finite(gp.previous.x) or not finite(gp.previous.z)
        or math.abs(gp.position.x-gp.previous.x)>0.001
        or math.abs(gp.position.z-gp.previous.z)>0.001
        or type(gp.previous.label)~="string"
        or not gp.previous.label:lower():find("beforeabsolute",1,true) then
        return nil,"REQUIRES_FRESH_REGEOMARK_AND_BEFOREABSOLUTE_SNAPSHOT"
    end
    if type(setTerrainHeightAtWorldPos)~="function" then
        return nil,"GIANTS_ABSOLUTE_SETTER_MISSING"
    end
    local unit=journal.unitM
    local x=math.floor(gp.position.x/unit+0.5)*unit
    local z=math.floor(gp.position.z/unit+0.5)*unit
    -- The on-foot position may be between 1m vertices. Refuse a mark
    -- too far from its chosen exact native vertex.
    local dx,dz=x-gp.position.x,z-gp.position.z
    if dx*dx+dz*dz>(0.75*unit)^2 then
        return nil,"MARK_TOO_FAR_FROM_MAIN_GRID_VERTEX"
    end
    local radius=unit*0.70
    -- A vehicle contact on the intended patch makes the measurement
    -- ambiguous and can destabilize the collision body if geometry moves.
    -- Require the existing loaded-wheel registry; don't infer that an
    -- unavailable registry means the patch is clear.
    local contacts=RealismExtensionsLoadedContactRegistry
    if contacts==nil or type(contacts.overlapsCircle)~="function" then
        return nil,"LOADED_WHEEL_CONTACT_REGISTRY_UNAVAILABLE"
    end
    local missionMs=tonumber(g_currentMission.time) or 0
    local callOk,overlap=pcall(contacts.overlapsCircle,
        x,z,unit*1.60,missionMs)
    if not callOk or overlap~=false then
        return nil,"LOADED_WHEEL_CONTACT_NEAR_CALIBRATION"
    end
    local vertices=journal:enumerateVertices(x,z,radius)
    if vertices==nil or #vertices~=9 then
        return nil,"COMPLETE_THREE_BY_THREE_NEIGHBORHOOD_UNAVAILABLE"
    end
    local remaining,why=journal:getLoweringBudget(x,z,radius,0.10,0.12)
    if not finite(remaining) or remaining<requiredDepthM then
        return nil,"UNTRUSTED_OR_EXHAUSTED_TERRAIN_"..tostring(why or remaining)
    end
    return {rt=rt,journal=journal,writer=writer,
        x=x,z=z,radius=radius,unitM=unit,points=vertices},nil
end

function Cal.inspect()
    local ctx,why=absoluteContext()
    if ctx==nil then
        return false,report("CHECK REFUSED: "..tostring(why))
    end
    local hs={}
    for _,v in ipairs(ctx.points) do
        local y=ctx.journal:getHeight(v.x,v.z)
        if not finite(y) then
            return false,report("CHECK REFUSED: HEIGHT_UNAVAILABLE")
        end
        hs[#hs+1]=y
    end
    -- Point samples expose heights but do not certify the vertical quantum.
    return true,report(string.format(
        "CHECK READY x=%.3f z=%.3f mainUnitM=%.4f vertices=9 centerY=%.6f LEGACY_requestedAbsoluteDownM=%.5f quantum=UNVERIFIED consumed=false. NO WRITE. Legacy sub-quantum 'absolute' console test DISABLED. For ONE-STEP acceptance on disposable clone use reTerrainTrial absoluteStep <candidate_q_m> COPY.",
        ctx.x,ctx.z,ctx.unitM,hs[5],Cal.REQUEST_M))
end

function Cal.run()
    local ctx,why=absoluteContext()
    if ctx==nil then
        return false,report("REFUSED before any write: "..tostring(why))
    end
    local j=ctx.journal
    local rt=ctx.rt
    local token,reason=j:begin(
        "ABSOLUTE_CAL:"..string.format("%.3f:%.3f",ctx.x,ctx.z),
        ctx.x,ctx.z,ctx.radius)
    if token==nil then
        return false,report("REFUSED: "..tostring(reason))
    end
    local function abort(msg)
        j:complete(token,false)
        return false,report("REFUSED before any write: "..tostring(msg))
    end
    local good,preWhy=j:validateBeforeSubmit(token)
    if good~=true then return abort(preWhy) end
    -- Check the same session and job state immediately before the setter.
    local check,reasonNow=absoluteContext()
    if check==nil or check.x~=ctx.x or check.z~=ctx.z
        or check.journal~=j or check.rt~=rt then
        return abort(reasonNow or "ENVIRONMENT_CHANGED")
    end
    local centerY=j:getHeight(ctx.x,ctx.z)
    if not finite(centerY) then return abort("PRE_HEIGHT_UNAVAILABLE") end
    local requestedTarget=centerY-Cal.REQUEST_M

    -- Consume permission BEFORE calling native C++: even a Lua error or a
    -- deferred/no-op setter must NEVER be retried in this loaded session.
    Cal.used=true
    local ok,nativeReturn=pcall(setTerrainHeightAtWorldPos,
        j.terrain,ctx.x,0,ctx.z,requestedTarget)
    if ok and nativeReturn==false then ok=false end
    local moved,lower,raise,valid,centerDelta=0,0,0,0,nil
    for _,v in ipairs(token.points or {}) do
        local now=j:getHeight(v.x,v.z)
        if finite(now) then
            valid=valid+1
            local delta=now-v.beforeY
            if v.x==ctx.x and v.z==ctx.z then centerDelta=delta end
            if math.abs(delta)>0.00005 then
                moved=moved+1
                lower=math.max(lower,-delta)
                raise=math.max(raise,delta)
            end
            -- A diagnostic attempt never acquires ownership or recovery
            -- rights, even if readback matches the requested millimeters.
            local entry=j.observations and j.observations[v.key] or nil
            if entry~=nil and math.abs(delta)>0.00005 then
                entry.owned=false
                entry.observedHeightM=now
            end
        else
            local entry=j.observations and j.observations[v.key] or nil
            if entry~=nil then entry.owned=false end
        end
    end
    -- Only isolated observed CENTER movement with no surrounding vertex
    -- changes can be used to prepare a persistence comparison. This does
    -- NOT prove collision, fine-wheel mesh or gameplay-level recoverability.
    local Witness=RealismExtensionsTerrainAbsolutePersistenceWitness
    local witness,witnessReason=nil,"WITNESS_MODULE_UNAVAILABLE"
    if ok and Witness~=nil
        and type(Witness.capture)=="function" then
        witness,witnessReason=Witness.capture(
            j,token,ctx.x,ctx.z,Cal.REQUEST_M,
            g_currentMission~=nil and g_currentMission.missionInfo or nil)
    end
    Cal.pendingWitness=witness
    Cal.persistRequested=false
    Cal.witnessSaveAttempted=false
    Cal.witnessOriginMission=witness~=nil and g_currentMission or nil
    Cal.witnessOriginInfo=witness~=nil and g_currentMission~=nil
        and g_currentMission.missionInfo or nil
    Cal.witnessOriginDirectory=witness~=nil
        and g_currentMission~=nil
        and g_currentMission.missionInfo~=nil
        and g_currentMission.missionInfo.savegameDirectory or nil
    j:complete(token,false)
    -- Session-wide failsafe, regardless of apparent setter success: this
    -- research test cannot inadvertently resume ordinary native writes.
    rt.nativeDamageQuarantined=true
    report(string.format(
        "RESULT attempted=true setterCallOk=%s nativeReturn=%s x=%.3f z=%.3f requestedM=%.5f beforeY=%.6f targetY=%.6f centerDeltaM=%s maxLowerM=%.6f maxRaiseM=%.6f movedVertices=%d sampled=%d/9 quarantined=true quantum=UNVERIFIED. Immediate readback is NOT proof of persistence or collision. COPIED SAVE ONLY; quit WITHOUT SAVING.",
        tostring(ok),tostring(nativeReturn),ctx.x,ctx.z,
        Cal.REQUEST_M,centerY,requestedTarget,
        finite(centerDelta) and string.format("%+.6f",centerDelta) or "UNAVAILABLE",
        lower,raise,moved,valid))
    report("WITNESS status="..(witness~=nil and "READY_NOT_SAVED" or tostring(witnessReason))
        ..". Default remains QUIT WITHOUT SAVING. Optional cloned-save persistence test requires explicit reTerrainTrial absolutePersist COPY before user manually saves.")
    return true,nil
end

-- A controlled ONE-QUANTUM experiment, unlike the legacy sub-quantum
-- 1.5mm diagnostic. Caller supplies a CANDIDATE q from independent map
-- evidence; this does NOT certify the map's heightScale/rounding policy.
-- The only accepted place to execute this is a real DISPOSABLE CLONED SAVE.
-- Never invoke as an autonomous wheel-writer or on a normal game save.
function Cal.runOneStep(quantumInput,confirmation)
    if confirmation~="COPY" then
        return false,report("ONE STEP REFUSED: explicit quantum in METERS and COPY acknowledgement required; copied disposable save ONLY")
    end
    local q=tonumber(quantumInput)
    if not finite(q) or q<0.00025 or q>0.012 then
        return false,report("ONE STEP REFUSED: invalid candidate vertical quantum (meters). NO WRITE.")
    end
    local ctx,why=absoluteContext(q)
    if ctx==nil then
        return false,report("ONE STEP REFUSED BEFORE WRITE: "..tostring(why))
    end
    local B=RealismExtensionsTerrainQuantizedHeightBudget
    local Candidate=RealismExtensionsTerrainAbsoluteVertexCandidate
    local W=RealismExtensionsTerrainAbsolutePersistenceWitness
    if B==nil or Candidate==nil or W==nil
        or type(B.new)~="function"
        or type(Candidate.new)~="function"
        or type(W.capture)~="function" then
        return false,report("ONE STEP REFUSED: research modules unavailable")
    end
    local budget,reason=B.new({quantumM=q,toleranceM=0.00005})
    if budget==nil then
        return false,report("ONE STEP REFUSED: "..tostring(reason))
    end
    local mission=g_currentMission
    local info=mission~=nil and mission.missionInfo or nil
    local snapshot={}
    for _,v in ipairs(ctx.points) do
        local y=ctx.journal:getHeight(v.x,v.z)
        if not finite(y) then
            return false,report("ONE STEP REFUSED: PRE_HEIGHT_UNAVAILABLE")
        end
        snapshot[#snapshot+1]={key=v.key,x=v.x,z=v.z,beforeY=y}
    end
    local candidate,candidateWhy=Candidate.new({
        budget=budget,journal=ctx.journal,explicitWrite=true,
        verifyExclusive=function()
            local rt=RealismExtensionsTerrainRuntime
            local tr=RealismExtensionsTerrainControlledWriteTrial
            local gp=RealismExtensionsTerrainGeometryProbe
            if rt~=ctx.rt or rt.geometryJournal~=ctx.journal
                or rt.nativeDamageQuarantined==true
                or g_currentMission~=mission
                or tr==nil or type(tr.isSinglePlayer)~="function"
                or tr.isSinglePlayer()~=true
                or tr.armed or tr.pending or tr.reserved~=nil
                or ctx.writer.nativeCausalPending==true
                or ctx.writer:getQueueSize()~=0
                or gp==nil or gp.position==nil
                or gp.previous==nil
                or math.abs(gp.position.x-ctx.x)>ctx.unitM
                or math.abs(gp.position.z-ctx.z)>ctx.unitM
                or gp.previous.label~="beforeAbsolute" then
                return false
            end
            return true
        end,
        writeHeight=function(x,z,target)
            return setTerrainHeightAtWorldPos(ctx.journal.terrain,
                x,0,z,target)
        end
    })
    if candidate==nil then
        return false,report("ONE STEP REFUSED: "..tostring(candidateWhy))
    end

    -- The game mission may move to a new save session after a failure.
    -- Consume THIS one-shot BEFORE the very first call which could write.
    Cal.used=true
    Cal.pendingWitness=nil
    Cal.persistRequested=false
    Cal.witnessSaveAttempted=false
    Cal.witnessOriginMission=nil
    Cal.witnessOriginInfo=nil
    Cal.witnessOriginDirectory=nil
    local result,whyStep=candidate:applyOne(ctx.x,ctx.z,q,"CUMULATIVE")
    ctx.rt.nativeDamageQuarantined=true
    -- A research setter can NEVER grant recovery ownership, even if a
    -- one-step match happened at the center. Foreign writers may run.
    for _,v in ipairs(snapshot) do
        local e=ctx.journal.observations[v.key]
        if e~=nil then e.owned=false end
    end
    local oneStepMatched=result~=nil and result.verified==true
    local witness,witnessWhy=nil,"ONE_STEP_NOT_VERIFIED"
    if oneStepMatched then
        -- A one-step *acceptance* witness must not reuse the legacy
        -- 0.5mm exploratory readback allowance. Reject >10um drift on
        -- save/reload even when the central quantum looked correct.
        witness,witnessWhy=W.capture(ctx.journal,
            {points=snapshot},ctx.x,ctx.z,q,info,0.00001)
    end
    if witness~=nil then
        Cal.pendingWitness=witness
        Cal.witnessOriginMission=mission
        Cal.witnessOriginInfo=info
        Cal.witnessOriginDirectory=info~=nil
            and info.savegameDirectory or nil
    end
    report(string.format(
        "ONE STEP RESULT experimental=true matched=%s error=%s proposedQuantumM=%.8f actualLowerM=%s centerBeforeM=%s centerAfterM=%s witness=%s singleShotConsumed=true quarantined=true; NEVER production authorization",
        tostring(oneStepMatched),tostring(whyStep),
        q,
        result~=nil and finite(result.beforeY)
            and finite(result.afterY)
            and string.format("%.8f",result.beforeY-result.afterY)
            or "-",
        result~=nil and tostring(result.beforeY) or "-",
        result~=nil and tostring(result.afterY) or "-",
        witness~=nil and "READY_NOT_SAVED" or tostring(witnessWhy)))
    if witness~=nil then
        report("EXPLICIT CLONED-SAVE PERSISTENCE OPTION: reTerrainTrial absolutePersist COPY; manually SAVE cloned game; quit and RELOAD cloned save; then reTerrainTrial absoluteVerify. Without that opt-in, QUIT WITHOUT SAVING.")
    else
        report("ONE STEP NOT VERIFIED. Do not save this test; quit disposable copy without saving. No native retry is permitted in this session.")
    end
    return oneStepMatched,witness~=nil and "ONE_STEP_MATCHED_NOT_PERSISTED"
        or (whyStep or witnessWhy)
end

-- Reversible MAIN research: exactly one verified down step, then at
-- most one verified up step. A private, non-persisted journal owns the
-- temporary reference; no live career recovery permission is issued.
-- COPY is an operator declaration, NOT proof of a disposable save.
function Cal.runRoundTrip(quantumInput,confirmation,stage)
    if stage~=nil and stage~="RECOVERY_DOWN" and stage~="RECOVERY_UP" then
        return false,report("INVALID_RECOVERY_STAGE")
    end
    if confirmation~="COPY" then return false,report("ROUNDTRIP COPY_REQUIRED") end
    local q=tonumber(quantumInput)
    if not finite(q) or q<0.003 or q>0.012 then
        return false,report("ROUNDTRIP INVALID_CANDIDATE_QUANTUM")
    end
    local ctx,why=absoluteContext(q)
    if ctx==nil then return false,report("ROUNDTRIP REFUSED "..tostring(why)) end
    local J=RealismExtensionsTerrainGeometryJournal
    local B=RealismExtensionsTerrainQuantizedHeightBudget
    local D=RealismExtensionsTerrainAbsoluteVertexCandidate
    local U=RealismExtensionsTerrainAbsoluteRecoveryCandidate
    if J==nil or B==nil or D==nil or U==nil
        or ctx.journal.quarantined or ctx.journal.pendingCount~=0
        or ctx.rt.absoluteHeightBudget~=nil then
        return false,report("ROUNDTRIP IDLE_RESEARCH_MODULES_REQUIRED")
    end
    local mission=g_currentMission
    local info=mission and mission.missionInfo
    local directory=info and info.savegameDirectory
    local map=info and (info.mapId or info.mapTitle)
    if not info or info.isValid~=true or type(directory)~="string"
        or directory=="" or map==nil then
        return false,report("ROUNDTRIP SAVE_IDENTITY_REQUIRED")
    end
    local W=RealismExtensionsTerrainAbsolutePersistenceWitness
    local savedBase=nil
    if stage~=nil then
        if W==nil or type(W.capture)~="function" then
            return false,report("STAGED_WITNESS_UNAVAILABLE")
        end
        if stage=="RECOVERY_DOWN" then
            local path=W.path(info)
            if path==nil or type(fileExists)~="function" or fileExists(path) then
                return false,report("RECOVERY_DOWN_REQUIRES_FRESH_COPY_WITHOUT_WITNESS")
            end
        else
            if Cal.witnessOriginMission==mission then
                return false,report("RECOVERY_UP_REQUIRES_RELOAD")
            end
            savedBase,why=W.readRecoveryBase(info,ctx.journal)
            if savedBase==nil or savedBase.x~=ctx.x or savedBase.z~=ctx.z
                or savedBase.requestedM~=q then
                return false,report("RECOVERY_UP_BASE_REFUSED "..tostring(why))
            end
        end
    end
    local original={}
    local baseByKey={}
    local key
    for _,v in ipairs(ctx.points) do
        if ctx.journal.observations[v.key]~=nil
            or ctx.journal.recoveryFences[v.key]~=nil then
            return false,report("ROUNDTRIP FRESH_UNOWNED_PATCH_REQUIRED")
        end
        local y=ctx.journal:getHeight(v.x,v.z)
        if not finite(y) then return false,report("ROUNDTRIP HEIGHT_UNAVAILABLE") end
        local originalY=y
        if savedBase~=nil then
            local found
            for _,p in ipairs(savedBase.points) do
                if p.x==v.x and p.z==v.z then found=p;break end
            end
            if not found or y~=found.afterY then
                return false,report("RECOVERY_UP_BASE_HEIGHT_MISMATCH")
            end
            originalY=found.beforeY
        end
        original[#original+1]={x=v.x,z=v.z,key=v.key,y=originalY}
        baseByKey[v.key]=originalY
        if v.x==ctx.x and v.z==ctx.z then key=v.key end
    end
    if key==nil then return false,report("ROUNDTRIP CENTER_UNAVAILABLE") end
    -- Reconstruct the historical baseline in a PRIVATE journal ONLY
    -- from the strict DOWN receipt; never inject ownership into career data.
    local readHistorical=savedBase~=nil
    local journal=J.new(ctx.journal.terrain,{unitM=ctx.unitM,
        maxObservations=9,maxRecoveryFences=1,
        sample=function(x,z)
            if readHistorical then
                local ix,iz=math.floor(x/ctx.unitM+0.5),math.floor(z/ctx.unitM+0.5)
                return baseByKey[tostring(ix)..":"..tostring(iz)]
            end
            return ctx.journal:getHeight(x,z)
        end})
    local budget,err=B.new({quantumM=q,toleranceM=0.00005})
    if budget==nil then return false,report("ROUNDTRIP "..tostring(err)) end
    local phase=savedBase~=nil and "UP" or "DOWN"
    local calls=0
    local lower,upper
    local witnessSnapshot=nil
    if savedBase~=nil then
        local token,tokenWhy=journal:begin("PRIVATE_SAVED_DOWN",ctx.x,ctx.z,ctx.radius)
        readHistorical=false
        if token==nil then return false,report(tostring(tokenWhy)) end
        local receipt=journal:complete(token,true,0.000001)
        local center=ctx.journal:getHeight(ctx.x,ctx.z)
        local depth=baseByKey[key]-center
        if receipt==nil or receipt.movedVertices~=1 or receipt.loweredVertices~=1
            or math.abs(depth-q)>0.00001 or depth>q+0.000000001
            or not budget:seedOwnedTarget(key,depth) then
            return false,report("RECOVERY_UP_PRIVATE_BASE_REFUSED")
        end
        lower={beforeY=baseByKey[key],afterY=center}
        witnessSnapshot={}
        for _,p in ipairs(savedBase.points) do
            witnessSnapshot[#witnessSnapshot+1]={x=p.x,z=p.z,beforeY=p.afterY}
        end
    end
    local function matches(centerY)
        for _,v in ipairs(original) do
            local y=ctx.journal:getHeight(v.x,v.z)
            local expected=v.key==key and centerY or v.y
            if not finite(y) or (stage~=nil and y~=expected)
                or math.abs(y-expected)>0.000001 then return false end
        end
        return true
    end
    local function exclusive()
        local tr=RealismExtensionsTerrainControlledWriteTrial
        local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules
        local qp=RealismExtensionsTerrainNativeQueueProbe
        local sp=RealismExtensionsTerrainNativeSpatialProbe
        local contacts=RealismExtensionsLoadedContactRegistry
        if g_currentMission~=mission or mission.missionInfo~=info
            or info.isValid~=true or info.savegameDirectory~=directory
            or (info.mapId or info.mapTitle)~=map
            or RealismExtensionsTerrainRuntime~=ctx.rt
            or ctx.rt.geometryJournal~=ctx.journal or ctx.rt.writer~=ctx.writer
            or ctx.rt.nativeDamageQuarantined==true or ctx.journal.quarantined
            or ctx.rt.absoluteHeightBudget~=nil or ctx.journal.pendingCount~=0
            or not cfg or cfg.TerrainPermanentActuator~="SHADOW"
            or cfg.TerrainControlledWriteTrial~=true
            or not tr or not tr.isSinglePlayer() or tr.armed or tr.pending
            or tr.reserved~=nil or ctx.writer.nativeCausalPending
            or ctx.writer:getQueueSize()~=0
            or not qp or not qp.owner or not qp.pollIntegrity()
            or not sp or not sp.owner or not sp.checkIntegrity()
            or not contacts or type(contacts.overlapsCircle)~="function"
            or contacts.overlapsCircle(ctx.x,ctx.z,ctx.unitM*1.60,
                tonumber(mission.time) or 0)~=false then return false end
        for _,v in ipairs(original) do
            if ctx.journal.observations[v.key]~=nil
                or ctx.journal.recoveryFences[v.key]~=nil then return false end
        end
        if phase=="DOWN" then return calls==0 and matches(nil) end
        return calls==(savedBase~=nil and 0 or 1)
            and lower~=nil and matches(lower.afterY)
    end
    local function setter(x,z,target)
        if not exclusive() then return false end
        calls=calls+1
        return setTerrainHeightAtWorldPos(ctx.journal.terrain,x,0,z,target)
    end
    local down,downWhy=D.new({journal=journal,budget=budget,
        explicitWrite=true,verifyExclusive=exclusive,writeHeight=setter})
    local up,upWhy=U.new({journal=journal,budget=budget,quantumM=q,
        explicitResearchPermission=true,disposableSaveConfirmed=true,
        verifyExclusive=exclusive,writeHeight=setter})
    if down==nil or up==nil then
        return false,report("ROUNDTRIP CANDIDATE_REFUSED "..tostring(downWhy or upWhy))
    end
    Cal.used=true
    Cal.pendingWitness=nil
    Cal.persistRequested=false
    Cal.witnessSaveAttempted=false
    Cal.witnessOriginMission=nil
    Cal.witnessOriginInfo=nil
    Cal.witnessOriginDirectory=nil
    -- Catch even unexpected Lua failures; never retry a native setter.
    local ok,matched,reason=pcall(function()
        if savedBase==nil then
            local errDown
            lower,errDown=down:applyOne(ctx.x,ctx.z,q,"CUMULATIVE")
            if lower==nil or not lower.verified or calls~=1
                or not matches(lower.afterY) then
                return false,errDown or "DOWN_READBACK_NOT_VERIFIED"
            end
            if stage=="RECOVERY_DOWN" then
                witnessSnapshot={}
                for _,p in ipairs(original) do
                    witnessSnapshot[#witnessSnapshot+1]={x=p.x,z=p.z,beforeY=p.y}
                end
                return true,"RECOVERY_DOWN_IMMEDIATE_ONLY"
            end
        end
        phase="UP"
        local errUp
        upper,errUp=up:applyOnce(ctx.x,ctx.z)
        if upper==nil or not upper.verified or not upper.completed
            or calls~=(savedBase~=nil and 1 or 2) or not matches(nil) then
            return false,errUp or "UP_OR_ORIGINAL_3X3_NOT_VERIFIED"
        end
        local item=budget.entries[key]
        if item==nil or item.recoveryEpochPending~=true
            or math.abs(item.committedM)>0.000001
            or journal.pendingCount~=0 then
            return false,"ROUNDTRIP_ACCOUNTING_NOT_CLOSED"
        end
        return true,savedBase~=nil and "RECOVERY_UP_IMMEDIATE_ONLY"
            or "MAIN_ROUNDTRIP_IMMEDIATE_ONLY"
    end)
    ctx.rt.nativeDamageQuarantined=true
    local safe=ok and matched==true
    if safe and stage~=nil then
        local captureOk,record,recordWhy=pcall(W.capture,ctx.journal,
            {points=witnessSnapshot},ctx.x,ctx.z,q,info,0.000001,stage)
        if captureOk and record~=nil then
            Cal.pendingWitness=record
            Cal.witnessOriginMission=mission
            Cal.witnessOriginInfo=info
            Cal.witnessOriginDirectory=directory
        else
            safe=false
            reason=captureOk and recordWhy or record
        end
    end
    if not safe and calls>0 then
        -- An unknown physical change must not become a new career baseline.
        ctx.journal:quarantine("DISPOSABLE_ROUNDTRIP_UNVERIFIED")
    end
    report(string.format("ROUNDTRIP RESULT matched=%s calls=%d phase=%s q=%.9f x=%.3f z=%.3f down=%s up=%s reason=%s. PRIVATE JOURNAL ONLY; witness=%s. NOT COLLISION OR FINE MESH PROOF.",
        tostring(safe),calls,phase,q,ctx.x,ctx.z,
        tostring(lower and lower.beforeY and lower.afterY
            and lower.beforeY-lower.afterY),
        tostring(upper and upper.actualRaiseM),tostring(ok and reason or matched),
        Cal.pendingWitness~=nil and stage or "NONE_QUIT_WITHOUT_SAVE"))
    if Cal.pendingWitness~=nil then
        report("STAGED WITNESS READY: absolutePersist COPY; manually save disposable copy; quit and reload; absoluteVerify. Never save without explicit opt-in.")
    end
    return safe,ok and reason or tostring(matched)
end

-- Controlled two-vertex actuator experiment, NOT a wheel rut or proof of
-- MAIN representability of a real tyre. A fixed synthetic q-sized demand
-- exercises the same envelope/reconciliation/executor in the live engine.
-- Share the absolute calibration one-shot; never persist this experiment.
function Cal.runPatchRoundTrip(quantumInput,confirmation)
    if confirmation~="COPY" then return false,report("PATCH ROUNDTRIP COPY_REQUIRED") end
    local q=tonumber(quantumInput)
    if not finite(q) or q<0.003 or q>0.012 then
        return false,report("PATCH ROUNDTRIP INVALID_CANDIDATE_QUANTUM")
    end
    local ctx,why=absoluteContext(q)
    if not ctx then return false,report("PATCH ROUNDTRIP REFUSED "..tostring(why)) end
    local E=RealismExtensionsTerrainMainPatchExecutor
    local P=RealismExtensionsTerrainAbsoluteHeightPlanner
    if not E or not P or ctx.rt.absoluteHeightBudget~=nil
        or ctx.journal.quarantined or ctx.journal.pendingCount~=0 then
        return false,report("PATCH ROUNDTRIP IDLE_MODULES_REQUIRED")
    end
    local mission=g_currentMission
    local info=mission and mission.missionInfo
    local directory=info and info.savegameDirectory
    local map=info and (info.mapId or info.mapTitle)
    if not info or info.isValid~=true or type(directory)~="string"
        or directory=="" or map==nil then
        return false,report("PATCH ROUNDTRIP SAVE_IDENTITY_REQUIRED")
    end
    local u=ctx.unitM
    local ix,iz=math.floor(ctx.x/u+0.5),math.floor(ctx.z/u+0.5)
    local planner=assert(P.new({unitM=u}))
    function planner:projectMain(x,z)
        local selected=z==iz and (x==ix or x==ix+1)
        return {researchTargetM=selected and q or nil,
            broadModeledCoverage01=selected and 1 or 0,inspectedMembers=0}
    end
    local plan,planWhy=planner:planMainPatch(ix,iz,1,q,0.02)
    if not plan or plan.wholeSteps~=2 or plan.candidateVertices~=2 then
        return false,report("PATCH ROUNDTRIP TWO_STEP_PLAN_REFUSED "..tostring(planWhy))
    end
    local function guard()
        local tr=RealismExtensionsTerrainControlledWriteTrial
        local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules
        local qp=RealismExtensionsTerrainNativeQueueProbe
        local sp=RealismExtensionsTerrainNativeSpatialProbe
        local contacts=RealismExtensionsLoadedContactRegistry
        if g_currentMission~=mission or mission.missionInfo~=info
            or info.isValid~=true or info.savegameDirectory~=directory
            or (info.mapId or info.mapTitle)~=map
            or RealismExtensionsTerrainRuntime~=ctx.rt
            or ctx.rt.geometryJournal~=ctx.journal or ctx.rt.writer~=ctx.writer
            or ctx.rt.nativeDamageQuarantined==true or ctx.journal.quarantined
            or ctx.rt.absoluteHeightBudget~=nil or ctx.journal.pendingCount~=0
            or ctx.writer.nativeCausalPending or ctx.writer:getQueueSize()~=0
            or not cfg or cfg.TerrainPermanentActuator~="SHADOW"
            or cfg.TerrainControlledWriteTrial~=true
            or not tr or not tr.isSinglePlayer() or tr.armed or tr.pending
            or tr.reserved~=nil
            or not qp or not qp.owner or not qp.pollIntegrity()
            or not sp or not sp.owner or not sp.checkIntegrity()
            or not contacts or type(contacts.overlapsCircle)~="function" then
            return false
        end
        -- 5x5 monitored halo extends sqrt(8)*unit from the center;
        -- check the entire halo, not only the initial 3x3 calibration.
        return contacts.overlapsCircle(ctx.x,ctx.z,3.5*u,
            tonumber(mission.time) or 0)==false
    end
    local ok,clear=pcall(guard)
    if not ok or not clear then
        return false,report("PATCH ROUNDTRIP FULL_HALO_EXCLUSIVITY_REQUIRED")
    end
    local calls=0
    local executor,err=E.new({liveJournal=ctx.journal,planner=planner,
        ix=ix,iz=iz,radius=1,quantumM=q,gradient=0.02,maxCalls=4,
        roundTrip=true,explicitResearchPermission=true,
        disposableSaveConfirmed=true,verifyExclusive=guard,
        writeHeight=function(x,z,target)
            if calls>=4 or not guard() then return false end
            calls=calls+1
            return setTerrainHeightAtWorldPos(ctx.journal.terrain,x,0,z,target)
        end})
    if not executor then return false,report("PATCH ROUNDTRIP "..tostring(err)) end
    Cal.used=true
    Cal.pendingWitness=nil
    Cal.persistRequested=false
    Cal.witnessSaveAttempted=false
    Cal.witnessOriginMission=nil
    Cal.witnessOriginInfo=nil
    Cal.witnessOriginDirectory=nil
    local ran,out,runWhy=pcall(executor.run,executor)
    ctx.rt.nativeDamageQuarantined=true
    local matched=ran and type(out)=="table" and out.state=="RESTORED"
        and out.downState=="COMPLETE" and out.verified==2
        and out.recovered==2 and out.calls==4 and calls==4
    if not matched and calls>0 then
        ctx.journal:quarantine("DISPOSABLE_PATCH_ROUNDTRIP_UNVERIFIED")
    end
    if ran and type(out)=="table" then
        for _,p in ipairs(out.receipts or {}) do
            report(string.format("PATCH DOWN vertex=%s before=%.12f after=%.12f actualM=%.12f",
                p.key,p.beforeY,p.afterY,p.actualLowerM))
        end
        for _,p in ipairs(out.recoveryReceipts or {}) do
            report(string.format("PATCH UP vertex=%s before=%.12f after=%.12f actualM=%.12f",
                p.key,p.beforeY,p.afterY,p.actualRaiseM))
        end
    end
    report(string.format("PATCH ROUNDTRIP RESULT matched=%s calls=%d state=%s downState=%s verified=%s recovered=%s x=%.3f z=%.3f q=%.9f reason=%s SYNTHETIC_TARGET MAIN_ONLY PRIVATE_JOURNAL NO_WITNESS QUIT_COPY_WITHOUT_SAVE",
        tostring(matched),calls,tostring(ran and out and out.state),
        tostring(ran and out and out.downState),tostring(ran and out and out.verified),
        tostring(ran and out and out.recovered),ctx.x,ctx.z,q,
        tostring(ran and out and out.reason or runWhy or out)))
    return matched,matched and "PATCH_MAIN_ROUNDTRIP_IMMEDIATE_ONLY"
        or "PATCH_ROUNDTRIP_NOT_VERIFIED"
end

-- Explicit asynchronous private two-vertex trial. No automatic start,
-- persistence witness, gameplay writer or agricultural authority.
local settledTrial
local function settledFinish(s,reason)
    if s.finished then return end
    if reason and s.adapter.state~="BLOCKED" then s.adapter:abort(reason) end
    s.finished=true
    local out=s.adapter:status()
    local matched=not reason and out.state=="COMPLETE" and out.nativeCalls==4 and out.settled==4
    if not matched and out.nativeCalls>0 then
        s.ctx.journal:quarantine("DISPOSABLE_SETTLED_PATCH_UNVERIFIED")
    end
    report(string.format("SETTLED PATCH RESULT matched=%s state=%s calls=%d verified=%d settled=%d reason=%s PRIVATE MAIN_RAY_ONLY NO_WITNESS QUIT_COPY_WITHOUT_SAVE",
        tostring(matched),out.state,out.nativeCalls,out.verified,out.settled,tostring(reason or out.reason)))
end
function Cal.abortSettledPatch(reason)
    local s=settledTrial
    if s and not s.finished then settledFinish(s,reason or "CANCELLED") end
end
function Cal.resetSettledPatch()
    Cal.abortSettledPatch("MISSION_UNLOAD")
    settledTrial=nil
end
function Cal.startSettledPatch(quantumInput,confirmation)
    if confirmation~="COPY" then return false,report("SETTLED PATCH COPY_REQUIRED") end
    local q=tonumber(quantumInput)
    if not finite(q) or q<0.003 or q>0.012 then return false,report("SETTLED PATCH INVALID_QUANTUM") end
    if settledTrial and not settledTrial.finished then return false,report("SETTLED PATCH ALREADY_ACTIVE") end
    local ctx,why=absoluteContext(q)
    if not ctx then return false,report("SETTLED PATCH REFUSED "..tostring(why)) end
    local A=RealismExtensionsTerrainMainSettledPatch
    local ray=RealismExtensionsTerrainWheelCollisionProbe
    local qp=RealismExtensionsTerrainNativeQueueProbe
    local sp=RealismExtensionsTerrainNativeSpatialProbe
    local mission=g_currentMission
    local info=mission.missionInfo
    local j,rt,w=ctx.journal,ctx.rt,ctx.writer
    local contacts=RealismExtensionsLoadedContactRegistry
    if not A or not ray or type(ray.scanMainRay)~="function"
        or not info or info.isValid~=true or type(info.savegameDirectory)~="string"
        or info.savegameDirectory=="" or not (info.mapId or info.mapTitle)
        or not finite(mission.time) or mission.terrainRootNode~=j.terrain
        or not qp.stats or not sp.stats or not finite(qp.stats.submissions)
        or not finite(sp.stats.directSubmissions) or not finite(sp.stats.queueSubmissions)
        or rt.absoluteHeightBudget~=nil then return false,report("SETTLED PATCH CONTEXT_UNAVAILABLE") end
    local u=ctx.unitM
    local directory,map=info.savegameDirectory,info.mapId or info.mapTitle
    local qo,so,qs,ss=qp.owner,sp.owner,qp.stats,sp.stats
    local qc,dc,sc=qs.submissions,ss.directSubmissions,ss.queueSubmissions
    local terrain=j.terrain
    local setter,scan=setTerrainHeightAtWorldPos,ray.scanMainRay
    local started,last=mission.time,mission.time
    local active=false
    local function guard()
        local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules
        local tr=RealismExtensionsTerrainControlledWriteTrial
        if g_currentMission~=mission or mission.missionInfo~=info
            or info.isValid~=true or info.savegameDirectory~=directory
            or (info.mapId or info.mapTitle)~=map or mission.terrainRootNode~=terrain
            or not finite(mission.time) or mission.time<last or mission.time-started>245000
            or RealismExtensionsTerrainRuntime~=rt or rt.geometryJournal~=j or rt.writer~=w
            or j.terrain~=terrain or j.unitM~=u or j.quarantined
            or j.pendingCount~=0 or j.reservedObservationSlots~=0 or rt.absoluteHeightBudget~=nil
            or (rt.nativeDamageQuarantined==true)~=active
            or w.nativeCausalPending or w:getQueueSize()~=0
            or not cfg or cfg.TerrainPermanentActuator~="SHADOW" or cfg.TerrainControlledWriteTrial~=true
            or not tr or not tr.isSinglePlayer() or tr.armed or tr.pending or tr.reserved~=nil
            or RealismExtensionsTerrainNativeQueueProbe~=qp or RealismExtensionsTerrainNativeSpatialProbe~=sp
            or qp.owner~=qo or sp.owner~=so or not qp.pollIntegrity() or not sp.checkIntegrity()
            or qp.stats~=qs or sp.stats~=ss or qs.submissions~=qc
            or ss.directSubmissions~=dc or ss.queueSubmissions~=sc
            or RealismExtensionsLoadedContactRegistry~=contacts
            or setTerrainHeightAtWorldPos~=setter
            or RealismExtensionsTerrainWheelCollisionProbe~=ray or ray.scanMainRay~=scan then return false end
        last=mission.time
        return contacts.overlapsCircle(ctx.x,ctx.z,3.5*u,mission.time)==false
    end
    local safe,clear=pcall(guard)
    if not safe or clear~=true then return false,report("SETTLED PATCH EXCLUSIVITY_REQUIRED") end
    local ok,adapter,err=pcall(A.new,{liveJournal=j,ix=math.floor(ctx.x/u+0.5),
        iz=math.floor(ctx.z/u+0.5),quantumM=q,explicitResearchPermission=true,
        disposableSaveConfirmed=true,verifyExclusive=guard,
        scanRay=function(x,z,unit)return scan(mission,x,z,unit) end,
        writeHeight=function(x,z,target)
            if not guard() then return false end
            return setter(terrain,x,0,z,target)
        end})
    if not ok or not adapter then return false,report("SETTLED PATCH REFUSED "..tostring(ok and err or adapter)) end
    Cal.used=true
    Cal.pendingWitness=nil;Cal.persistRequested=false
    Cal.witnessSaveAttempted=false;Cal.witnessOriginMission=nil
    Cal.witnessOriginInfo=nil;Cal.witnessOriginDirectory=nil
    rt.nativeDamageQuarantined=true;active=true
    settledTrial={adapter=adapter,ctx=ctx,mission=mission,lastState="READY",
        lastVerified=0,lastSettled=0}
    return true,report(string.format("SETTLED PATCH ARMED x=%.6f z=%.6f q=%.12f; four bounded steps in mission updates; do not move vehicles or save; wait for RESULT",
        ctx.x,ctx.z,q))
end
function Cal.updateSettledPatch()
    local s=settledTrial
    if not s or s.finished then return end
    local ok,advanced,why=pcall(s.adapter.update,s.adapter,s.mission.time)
    if not ok or not advanced then settledFinish(s,ok and why or advanced);return end
    local out=s.adapter:status()
    if out.verified~=s.lastVerified or out.settled~=s.lastSettled or out.state~=s.lastState then
        report(string.format("SETTLED PATCH PROGRESS state=%s calls=%d verified=%d settled=%d",
            out.state,out.nativeCalls,out.verified,out.settled))
        s.lastState=out.state;s.lastVerified=out.verified;s.lastSettled=out.settled
    end
    if out.state=="COMPLETE" then settledFinish(s) end
end
function Cal.settledPatchStatus()
    local s=settledTrial
    if not s then return false,report("SETTLED PATCH IDLE") end
    local out=s.adapter:status()
    return true,report(string.format("SETTLED PATCH STATUS state=%s calls=%d verified=%d settled=%d reason=%s NO_SAVE",
        out.state,out.nativeCalls,out.verified,out.settled,tostring(out.reason)))
end

-- Multi-phase disposable agricultural experiment. One synthetic depression
-- (two verified DOWN calls), real observed tillage, at most one UP per
-- explicit confirmation; full mode allows two verified UP calls total.
-- No automatic writer, synthetic work evidence, or persisted private ledger.
-- Real work may alter MAIN or another writer may submit: any such evidence
-- invalidates the trial instead of rebasing the reference.
local worked
local WORK_EPS=0.000001
-- Inform the local researcher without requiring an open console.
-- Advisory only: missing HUD/localization or failed notification must
-- never change admission or the physical transaction result.
local AUTO_NOTICE={
    ready="RE trial: ready. Work the marked point, lift and drive clear.",
    clear="RE trial: enough work. Lift the implement and drive clear.",
    partial="RE trial: partial recovery confirmed. Make another pass.",
    complete="RE trial: recovery confirmed. Exit without saving.",
    failed="RE trial stopped. Exit without saving; see log."
}
local function autoNotice(s,event)
    local a=s.auto
    if not a or g_currentMission~=s.mission then return end
    local mission=s.mission
    if not mission.hud or type(mission.addIngameNotification)~="function"
        or not FSBaseMission or FSBaseMission.INGAME_NOTIFICATION_INFO==nil then return end
    local k=event
    if event=="clear" then k=k..tostring(s.completedUps) end
    if a.notices[k] then return end
    a.notices[k]=true
    local msg=AUTO_NOTICE[event]
    if not msg then return end
    if g_i18n and type(g_i18n.getText)=="function" then
        local key="re_workedAuto_"..event
        local ok,v=pcall(g_i18n.getText,g_i18n,key)
        if ok and type(v)=="string" and v~="" and v~=key then msg=v end
    end
    if s.regional and event=="ready" then
        msg=msg..string.format(" X %.1f / Z %.1f",s.ctx.x,s.ctx.z)
    end
    pcall(mission.addIngameNotification,mission,FSBaseMission.INGAME_NOTIFICATION_INFO,msg)
end
local function workFail(s,why)
    s.state="FAILED";s.reason=why
    s.j:quarantine("WORKED_TRIAL_"..tostring(why))
    s.b.quarantined=true
    report("WORKED TRIAL FAILED "..tostring(why).." QUIT_COPY_WITHOUT_SAVE")
    autoNotice(s,"failed")
    return false
end
function Cal.resetWorkedTrial()
    if Cal.abortWorkedSettled then Cal.abortWorkedSettled("MISSION_UNLOAD") end
    worked=nil
end
local function workGuard(s,clearContacts)
    local mission=g_currentMission
    local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules
    local tr=RealismExtensionsTerrainControlledWriteTrial
    local qp=RealismExtensionsTerrainNativeQueueProbe
    local sp=RealismExtensionsTerrainNativeSpatialProbe
    local rt=s.ctx.rt
    local j=s.ctx.journal
    if mission~=s.mission or not mission or mission.missionInfo~=s.info
        or s.info.isValid~=true or s.info.savegameDirectory~=s.directory
        or (s.info.mapId or s.info.mapTitle)~=s.map
        or not finite(mission.time) or mission.time<s.started
        or mission.time-s.started>s.maxDurationMs
        or RealismExtensionsTerrainRuntime~=rt or rt.geometryJournal~=j
        or rt.writer~=s.ctx.writer or j.quarantined or j.pendingCount~=0
        or j.reservedObservationSlots~=0 or rt.absoluteHeightBudget~=nil
        or j.terrain~=s.terrain or j.unitM~=s.unit
        or rt.writer.nativeCausalPending or rt.writer:getQueueSize()~=0
        or not cfg or cfg.TerrainPermanentActuator~="SHADOW"
        or cfg.TerrainControlledWriteTrial~=true or cfg.TerrainRecovery~=true
        or cfg.TerrainDeformation~=true or cfg.TerrainCausalRecovery~=true
        or not tr or not tr.isSinglePlayer() or tr.armed or tr.pending or tr.reserved
        or not qp or qp.owner~=s.queueOwner or not qp.pollIntegrity()
        or not sp or sp.owner~=s.spatialOwner or not sp.checkIntegrity()
        or not qp.stats or not sp.stats or qp.stats~=s.queueStats
        or sp.stats~=s.spatialStats
        or qp.stats.submissions~=s.queueCount
        or sp.stats.directSubmissions~=s.directCount
        or sp.stats.queueSubmissions~=s.spatialCount
        or (s.state~="PREPARING" and rt.nativeDamageQuarantined~=true)
        or s.j.quarantined or s.b.quarantined then return false end
    if clearContacts then
        local contacts=RealismExtensionsLoadedContactRegistry
        if not contacts or type(contacts.overlapsCircle)~="function"
            or contacts.overlapsCircle(s.ctx.x,s.ctx.z,4.5*s.unit,mission.time)~=false then
            return false
        end
    end
    for _,v in ipairs(s.points) do
        local y=j:getHeight(v.x,v.z)
        if not finite(y) or math.abs(y-v.y)>WORK_EPS or (s.auto and y~=v.y)
            or j.observations[v.key]~=nil or j.recoveryFences[v.key]~=nil
            or j.pendingByVertex[v.key]~=nil or j.recoveryProofs[v.key]~=nil then return false end
    end
    return true
end
local function workedPrepared(s)
    s.state="OBSERVING";s.readyMs=s.mission.time
    if s.full then
        report(string.format("WORKED FULL START maxCalls=4 maxDurationMs=%d measuredDownM=%.12f NO_SAVE",s.maxDurationMs,s.measuredDownM))
    end
    report(string.format("WORKED START READY key=%s x=%.3f z=%.3f original=%.12f depthM=%.12f calls=2 PRIVATE NO_SAVE WAIT_REAL_PASS",
        s.key,s.ctx.x,s.ctx.z,s.originalY,s.originalY-s.center.y))
    if s.auto then
        report("WORKED AUTO WAIT_PASS; perform real tillage, lift implement and move clear; UP admission automatic, do not save")
        autoNotice(s,"ready")
    end
    return true,"WORKED_START_READY"
end
-- DOWN preparation runs on the same one-step sequence as UP, but
-- before any agricultural evidence exists. First measured quantum
-- becomes the exact second target; no rebasing of original terrain.
local function prepContext(s,a)
    if not workGuard(s,true) or s.mission.terrainRootNode~=s.terrain
        or setTerrainHeightAtWorldPos~=a.setter
        or RealismExtensionsTerrainWheelCollisionProbe~=a.ray
        or a.ray.scanMainRay~=a.scan
        or RealismExtensionsTerrainNativeQueueProbe~=a.qp
        or RealismExtensionsTerrainNativeSpatialProbe~=a.sp
        or s.j~=a.j or s.b~=a.b or s.observer~=a.observer then return false end
    for _,v in ipairs(s.points) do
        if s.ctx.journal:getHeight(v.x,v.z)~=v.y
            or (v.key~=s.key and (s.j.observations[v.key]~=nil
                or s.j.recoveryFences[v.key]~=nil or s.b.entries[v.key]~=nil)) then return false end
    end
    return true
end
local function prepReference(s,a)
    if not prepContext(s,a) or s.j.pendingCount~=0 or s.j.reservedObservationSlots~=0
        or s.observer.creditCount~=0 or s.calls~=a.expectedCalls
        or s.j.observationCount~=(s.calls==0 and 0 or 1)
        or next(s.j.recoveryFences)~=nil or next(s.j.pendingByVertex)~=nil
        or next(s.j.recoveryProofs)~=nil then return false end
    local owner,item=s.j.observations[s.key],s.b.entries[s.key]
    if s.calls==0 then return owner==nil and item==nil end
    local f=a.paid
    return owner==a.owner and owner and owner.owned==true
        and owner.x==s.ctx.x and owner.z==s.ctx.z
        and owner.preREHeightM==s.originalY and owner.observedHeightM==s.center.y
        and item==a.item and item and f and item.mode=="TARGET"
        and not item.pending and not item.recoveryEpochPending and not item.epochTicket
        and item.committedM==s.originalY-s.center.y
        and item.demandTargetM==f.target and item.debtM==f.debt
        and item.authorizedTargetM==f.authorized
end
local function armPreparationStep(s,a)
    local S=RealismExtensionsTerrainMainSettledSequence
    local D=RealismExtensionsTerrainAbsoluteVertexCandidate
    local i=s.calls+1
    if i>2 or not prepReference(s,a) then return false,"DOWN_PREPARATION_REFERENCE_CHANGED" end
    local before=s.center.y
    local after=i==1 and before-s.q or before-s.measuredDownM
    local sequence,why=S.new({unitM=s.unit,quantumM=s.q,
        steps={{x=s.ctx.x,z=s.ctx.z,beforeY=before,afterY=after,direction="DOWN"}},
        measuredSingleDown=i==1,explicitResearchPermission=true,
        disposableSaveConfirmed=true,privateLedgerConfirmed=true,
        readHeight=function(x,z)return s.ctx.journal:getHeight(x,z) end,
        verifyExclusive=function()return prepReference(s,a)==true end,
        scanRay=function(x,z,u)return a.scan(s.mission,x,z,u) end,
        applyVerifiedStep=function(step)
            if not prepReference(s,a) or step.beforeY~=before then
                return nil,"DOWN_PREPARATION_REFERENCE_CHANGED"
            end
            local candidate,reason=D.new({journal=s.j,budget=s.b,explicitWrite=true,
                verifyExclusive=function()return prepContext(s,a) end,
                writeHeight=function(x,z,target)
                    if s.calls~=i-1 or x~=s.ctx.x or z~=s.ctx.z
                        or not prepContext(s,a)
                        or math.abs(target-(before-0.75*s.q))>WORK_EPS then return false end
                    s.calls=s.calls+1
                    return a.setter(s.terrain,x,0,z,target)
                end})
            if not candidate then return nil,reason end
            local v,err=candidate:applyOne(s.ctx.x,s.ctx.z,i*s.q,"CUMULATIVE")
            if not v or not v.verified or s.calls~=i or v.beforeY~=before
                or not finite(v.afterY) then return nil,err or "DOWN_PREPARATION_RECEIPT" end
            local measured=before-v.afterY
            if measured<0.003 or measured>s.q+0.000000001
                or math.abs(measured-s.q)>WORK_EPS
                or (i==2 and (measured~=s.measuredDownM or v.afterY~=after)) then
                return nil,"DOWN_PREPARATION_MEASURED_QUANTUM"
            end
            if i==1 then s.measuredDownM=measured end
            s.center.y=v.afterY
            a.expectedCalls=i;a.owner=s.j.observations[s.key];a.item=s.b.entries[s.key]
            if not a.item then return nil,"DOWN_PREPARATION_PAID_MISSING" end
            a.paid={target=a.item.demandTargetM,debt=a.item.debtM,authorized=a.item.authorizedTargetM}
            if not prepReference(s,a) then return nil,"DOWN_PREPARATION_POST_REFERENCE" end
            report(string.format("WORKED SETTLED DOWN step=%d key=%s before=%.12f after=%.12f",i,s.key,before,v.afterY))
            return v
        end})
    if not sequence then return false,why end
    a.sequence=sequence
    return true
end
local function beginWorkedPreparation(s)
    local ray=RealismExtensionsTerrainWheelCollisionProbe
    local a={expectedCalls=0,j=s.j,b=s.b,observer=s.observer,
        ray=ray,scan=ray.scanMainRay,setter=setTerrainHeightAtWorldPos,
        qp=RealismExtensionsTerrainNativeQueueProbe,sp=RealismExtensionsTerrainNativeSpatialProbe}
    s.state="PREPARING_SETTLED";s.preparing=a;s.settledMode=true
    local ran,ok,why=pcall(armPreparationStep,s,a)
    if not ran or not ok then
        s.preparing=nil
        return workFail(s,ran and why or ok)
    end
    return true,report("WORKED SETTLED PREPARATION ARMED; two bounded DOWN steps; keep area clear until WORKED START READY")
end
function Cal.startWorkedTrial(quantumInput,confirmation,full,settledPreparation,automatic)
    if automatic and (not full or not settledPreparation) then
        return false,report("WORKED AUTO_FULL_SETTLED_REQUIRED")
    end
    if confirmation~="COPY" then return false,report("WORKED START COPY_REQUIRED") end
    local q=tonumber(quantumInput)
    if not finite(q) or q<0.003 or q>0.006 then
        return false,report("WORKED START INVALID_QUANTUM")
    end
    local ctx,why=absoluteContext(2*q)
    if not ctx then return false,report("WORKED START REFUSED "..tostring(why)) end
    local J=RealismExtensionsTerrainGeometryJournal
    local B=RealismExtensionsTerrainQuantizedHeightBudget
    local D=RealismExtensionsTerrainAbsoluteVertexCandidate
    local W=RealismExtensionsTerrainWorkedPatchShadow
    local E=RealismExtensionsTerrainWorkedRecoveryExecutor
    local qp=RealismExtensionsTerrainNativeQueueProbe
    local sp=RealismExtensionsTerrainNativeSpatialProbe
    local mission=g_currentMission
    local info=mission and mission.missionInfo
    if not J or not B or not D or not E or not W or type(W.newObserver)~="function"
        or not info or info.isValid~=true or type(info.savegameDirectory)~="string"
        or info.savegameDirectory=="" or not (info.mapId or info.mapTitle)
        or not finite(mission.time) or not qp.stats or not sp.stats
        or not finite(qp.stats.submissions) or not finite(sp.stats.directSubmissions)
        or not finite(sp.stats.queueSubmissions) then
        return false,report("WORKED START CONTEXT_OR_OBSERVERS_UNAVAILABLE")
    end
    if settledPreparation then
        local ray=RealismExtensionsTerrainWheelCollisionProbe
        if not full or not RealismExtensionsTerrainMainSettledSequence
            or not ray or type(ray.scanMainRay)~="function"
            or mission.terrainRootNode~=ctx.journal.terrain then
            return false,report("WORKED SETTLED PREPARATION_CONTEXT_REQUIRED")
        end
    end
    local tracker=RealismExtensionsTerrainPassTracker
    local contacts=RealismExtensionsLoadedContactRegistry
    if automatic and (not tracker or type(tracker.active)~="table"
        or next(tracker.active)~=nil or not finite(tracker.started)
        or not finite(tracker.shadowCloseErrors)
        or not contacts or type(contacts.overlapsCircle)~="function") then
        return false,report("WORKED AUTO_IDLE_TRACKER_REQUIRED")
    end
    local u=ctx.unitM
    local ix,iz=math.floor(ctx.x/u+0.5),math.floor(ctx.z/u+0.5)
    local s={state="PREPARING",ctx=ctx,mission=mission,info=info,
        directory=info.savegameDirectory,map=info.mapId or info.mapTitle,
        started=mission.time,unit=u,terrain=ctx.journal.terrain,q=q,
        full=full==true,maxDurationMs=full==true and 600000 or 300000,
        completedUps=0,passesAtLastUp=0,
        ix=ix,iz=iz,key=tostring(ix)..":"..tostring(iz),
        points={},preDamage={},calls=0,queueOwner=qp.owner,spatialOwner=sp.owner,
        queueStats=qp.stats,spatialStats=sp.stats,queueCount=qp.stats.submissions,
        directCount=sp.stats.directSubmissions,spatialCount=sp.stats.queueSubmissions,
        observer=W.newObserver({privateContinuation=full==true})}
    if automatic then
        s.auto={tracker=tracker,active=tracker.active,errors=tracker.shadowCloseErrors,
            contacts=contacts,overlap=contacts.overlapsCircle,
            setter=setTerrainHeightAtWorldPos,ray=RealismExtensionsTerrainWheelCollisionProbe,
            lastClock=mission.time,prepStarted=tracker.started,lastStarted=tracker.started,
            notices={}}
        s.auto.scan=s.auto.ray.scanMainRay
    end
    for x=ix-3,ix+3 do for z=iz-3,iz+3 do
        local k=tostring(x)..":"..tostring(z)
        local y=ctx.journal:getHeight(x*u,z*u)
        local refusal=not finite(y) and "HEIGHT_UNAVAILABLE"
            or ctx.journal.observations[k]~=nil and "OBSERVED"
            or ctx.journal.recoveryFences[k]~=nil and "FENCED"
            or ctx.journal.pendingByVertex[k]~=nil and "PENDING"
            or ctx.journal.recoveryProofs[k]~=nil and "RECOVERY_PROOF"
        if refusal then
            return false,report("WORKED START FRESH_HALO_REQUIRED "..k.." reason="..refusal)
        end
        local v={key=k,x=x*u,z=z*u,y=y}
        s.preDamage[k]=y
        s.points[#s.points+1]=v
        if k==s.key then s.center=v;s.originalY=y end
    end end
    s.j=J.new(s.terrain,{unitM=u,maxObservations=49,maxRecoveryFences=1,
        sample=function(x,z)return ctx.journal:getHeight(x,z) end})
    s.b=assert(B.new({quantumM=q,toleranceM=0.00005}))
    local ok,clear=pcall(workGuard,s,true)
    if not ok or not clear then return false,report("WORKED START FULL_HALO_NOT_CLEAR") end
    Cal.used=true
    Cal.pendingWitness=nil;Cal.persistRequested=false
    Cal.witnessSaveAttempted=false;Cal.witnessOriginMission=nil
    Cal.witnessOriginInfo=nil;Cal.witnessOriginDirectory=nil
    worked=s
    -- Even during waiting, normal native writers stay quarantined.
    ctx.rt.nativeDamageQuarantined=true
    if settledPreparation then return beginWorkedPreparation(s) end
    local function lower()
        local Dn=assert(D.new({journal=s.j,budget=s.b,explicitWrite=true,
            verifyExclusive=function()return workGuard(s,true) end,
            writeHeight=function(x,z,target)
                if s.calls>=2 or x~=ctx.x or z~=ctx.z or not workGuard(s,true)
                    or math.abs(target-(s.center.y-0.75*q))>WORK_EPS then return false end
                s.calls=s.calls+1
                return setTerrainHeightAtWorldPos(s.terrain,x,0,z,target)
            end}))
        for i=1,2 do
            local before=s.center.y
            local result,reason=Dn:applyOne(ctx.x,ctx.z,i*q,"CUMULATIVE")
            if not result or result.verified~=true or s.calls~=i
                or not finite(result.afterY) or math.abs(result.beforeY-before)>WORK_EPS
                or math.abs((before-result.afterY)-q)>WORK_EPS then
                return false,reason or "DOWN_RECEIPT_MISMATCH"
            end
            s.center.y=result.afterY
            if not workGuard(s,true) then return false,"DOWN_HALO_CHANGED" end
            local owner=s.j.observations[s.key]
            local b=s.b.entries[s.key]
            if not owner or owner.owned~=true or owner.preREHeightM~=s.originalY
                or math.abs(owner.observedHeightM-s.center.y)>WORK_EPS
                or not b or math.abs(b.committedM-(s.originalY-s.center.y))>WORK_EPS then
                return false,"DOWN_PAID_REFERENCE_MISMATCH"
            end
            if s.full then
                local measured=before-result.afterY
                if i==1 then s.measuredDownM=measured
                elseif measured~=s.measuredDownM then return false,"FULL_DOWN_STEPS_DIFFER" end
            end
            report(string.format("WORKED DOWN step=%d key=%s before=%.12f after=%.12f",
                i,s.key,before,s.center.y))
        end
        return true
    end
    local ran,success,reason=pcall(lower)
    if not ran or not success then
        if s.calls>0 then ctx.journal:quarantine("DISPOSABLE_WORKED_DOWN_UNVERIFIED") end
        return workFail(s,ran and reason or success)
    end
    return workedPrepared(s)
end
-- Internal entry point for a future explicit regional session selector.
-- No console entry point yet. Uses the existing one-shot COPY permission,
-- guard identities, automatic agricultural state machine and save abort.
-- A single measured DOWN may fall just below nominal q and has no valid
-- first-UP credit path; require two genuinely funded steps in this scope.
function Cal.startRegionalWorkedTrial(region,calibration,confirmation)
    if confirmation~="COPY" or Cal.used then return false,report("REGIONAL WORKED COPY_AND_UNUSED_REQUIRED") end
    local selector=RealismExtensionsTerrainRegionalSession
    if selector and selector.isSearching() then return false,report("REGIONAL SEARCH ACTIVE") end
    local mission=g_currentMission
    local info=mission and mission.missionInfo
    local rt=RealismExtensionsTerrainRuntime
    local live=rt and rt.geometryJournal
    local writer=rt and rt.writer
    local planner=rt and rt.absoluteShadow
    local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules
    local tr=RealismExtensionsTerrainControlledWriteTrial
    local qp=RealismExtensionsTerrainNativeQueueProbe
    local sp=RealismExtensionsTerrainNativeSpatialProbe
    local tracker=RealismExtensionsTerrainPassTracker
    local contacts=RealismExtensionsLoadedContactRegistry
    local ray=RealismExtensionsTerrainWheelCollisionProbe
    local P=RealismExtensionsTerrainRegionalPilot
    local W=RealismExtensionsTerrainWorkedPatchShadow
    local map=info and (info.mapId or info.mapTitle)
    if g_server==nil or not info or info.isValid~=true
        or type(info.savegameDirectory)~="string" or info.savegameDirectory==""
        or type(map)~="string" or map=="" or not finite(mission.time)
        or not live or mission.terrainRootNode~=live.terrain or not writer or not planner
        or rt.nativeDamageQuarantined==true or rt.absoluteHeightBudget~=nil
        or not cfg or cfg.TerrainPermanentActuator~="SHADOW"
        or cfg.TerrainControlledWriteTrial~=true or cfg.TerrainDeformation~=true
        or cfg.TerrainRecovery~=true or cfg.TerrainCausalRecovery~=true
        or not tr or type(tr.isSinglePlayer)~="function" or not tr.isSinglePlayer()
        or tr.armed or tr.pending or tr.reserved
        or not qp or not sp or not qp.owner or not sp.owner
        or type(qp.pollIntegrity)~="function" or type(sp.checkIntegrity)~="function"
        or not qp.stats or not sp.stats or not finite(qp.stats.submissions)
        or not finite(sp.stats.directSubmissions) or not finite(sp.stats.queueSubmissions)
        or not tracker or type(tracker.active)~="table" or next(tracker.active)~=nil
        or not finite(tracker.started) or not finite(tracker.shadowCloseErrors)
        or not contacts or type(contacts.overlapsCircle)~="function"
        or not ray or type(ray.scanMainRay)~="function"
        or type(setTerrainHeightAtWorldPos)~="function" or not P or not W then
        return false,report("REGIONAL WORKED CONTEXT_UNAVAILABLE")
    end
    local directory,terrain,started=info.savegameDirectory,live.terrain,mission.time
    local queueOwner,spatialOwner,queueStats,spatialStats=qp.owner,sp.owner,qp.stats,sp.stats
    local queueCount,directCount,spatialCount=queueStats.submissions,spatialStats.directSubmissions,spatialStats.queueSubmissions
    local active,starts,errors=tracker.active,tracker.started,tracker.shadowCloseErrors
    local setter,scan,overlap=setTerrainHeightAtWorldPos,ray.scanMainRay,contacts.overlapsCircle
    local armed=false
    local function identity()
        return g_currentMission==mission and g_server~=nil and mission.missionInfo==info
            and info.isValid==true and info.savegameDirectory==directory
            and (info.mapId or info.mapTitle)==map and mission.terrainRootNode==terrain
            and RealismExtensionsTerrainRuntime==rt and rt.geometryJournal==live
            and rt.absoluteShadow==planner and rt.writer==writer and rt.absoluteHeightBudget==nil
            and (rt.nativeDamageQuarantined==true)==armed
            and RealismExtensionsConfig.modules==cfg and cfg.TerrainPermanentActuator=="SHADOW"
            and cfg.TerrainControlledWriteTrial==true and cfg.TerrainDeformation==true
            and cfg.TerrainRecovery==true and cfg.TerrainCausalRecovery==true
            and RealismExtensionsTerrainControlledWriteTrial==tr and tr.isSinglePlayer()
            and not tr.armed and not tr.pending and not tr.reserved
            and RealismExtensionsTerrainNativeQueueProbe==qp and qp.owner==queueOwner
            and qp.stats==queueStats and queueStats.submissions==queueCount
            and RealismExtensionsTerrainNativeSpatialProbe==sp and sp.owner==spatialOwner
            and sp.stats==spatialStats and spatialStats.directSubmissions==directCount
            and spatialStats.queueSubmissions==spatialCount
            and RealismExtensionsTerrainPassTracker==tracker and tracker.active==active
            and tracker.started==starts and tracker.shadowCloseErrors==errors and next(active)==nil
            and RealismExtensionsLoadedContactRegistry==contacts and contacts.overlapsCircle==overlap
            and RealismExtensionsTerrainWheelCollisionProbe==ray and ray.scanMainRay==scan
            and setTerrainHeightAtWorldPos==setter
    end
    local function getContext()
        return {mapId=map,terrain=terrain,nowMs=mission.time,server=g_server~=nil,
            shadow=cfg.TerrainPermanentActuator=="SHADOW",
            writerIdle=rt.absoluteHeightBudget==nil and not writer.nativeCausalPending
                and writer:getQueueSize()==0,
            trialIdle=tr.isSinglePlayer() and not tr.armed and not tr.pending and not tr.reserved,
            workIdle=tracker.started==starts and next(active)==nil and tracker.shadowCloseErrors==errors,
            observersIntact=function()return qp.pollIntegrity() and sp.checkIntegrity() end,
            contactClear=function(x,z,r,ms)return overlap(x,z,r,ms)==false end}
    end
    -- Copy selector coordinates; later scheduler updates cannot move the target.
    local selected=type(region)=="table" and {region=region.region,
        regionIx=region.regionIx,regionIz=region.regionIz,state=region.state,broad=region.broad} or nil
    local ok,p,why=pcall(P.new,{planner=planner,liveJournal=live,region=selected,
        calibration=calibration,explicitResearchPermission=true,disposableSaveConfirmed=true,
        requireTwoSteps=true,verifyExclusive=identity,getContext=getContext,
        writeHeight=function(x,z,target)return setter(terrain,x,0,z,target) end,
        scanRay=function(x,z,u)return scan(mission,x,z,u) end})
    if not ok or not p then return false,report("REGIONAL WORKED REFUSED "..tostring(ok and why or p)) end
    local v,u=p.vertex,p.unit
    local s={state="REGIONAL_PREPARING",ctx={rt=rt,journal=live,writer=writer,x=v.x,z=v.z,unitM=u},
        mission=mission,info=info,directory=directory,map=map,terrain=terrain,unit=u,
        started=started,maxDurationMs=600000,q=p.q,full=true,settledMode=true,
        completedUps=0,passesAtLastUp=0,ix=math.floor(v.x/u+0.5),iz=math.floor(v.z/u+0.5),
        key=v.key,points=p.points,preDamage={},center=v,originalY=v.original,
        j=p.j,b=p.b,calls=0,regionalPilot=p,regional=true,
        queueOwner=queueOwner,spatialOwner=spatialOwner,queueStats=queueStats,spatialStats=spatialStats,
        queueCount=queueCount,directCount=directCount,spatialCount=spatialCount,
        observer=W.newObserver({privateContinuation=true}),
        auto={tracker=tracker,active=active,errors=errors,contacts=contacts,overlap=overlap,
            setter=setter,ray=ray,scan=scan,lastClock=mission.time,prepStarted=starts,
            lastStarted=starts,notices={}}}
    for _,point in ipairs(s.points) do s.preDamage[point.key]=point.original end
    Cal.used=true;Cal.pendingWitness=nil;Cal.persistRequested=false
    Cal.witnessSaveAttempted=false;Cal.witnessOriginMission=nil
    Cal.witnessOriginInfo=nil;Cal.witnessOriginDirectory=nil
    worked=s;rt.nativeDamageQuarantined=true;armed=true
    report(string.format("REGIONAL WORKED ARMED key=%s modelFundedSteps=%d NO_SAVE",s.key,p.limit))
    return true,"REGIONAL_WORKED_ARMED"
end

-- Invoked only from real tillage post callback; private observer receives
-- the same operation, never replaces the live observer or tracker.
function Cal.observeWorkedTrial(operation,passId)
    local s=worked
    if not s or s.state~="OBSERVING" then return end
    if not workGuard(s,false) then workFail(s,"OBSERVATION_CONTEXT_CHANGED");return end
    if not finite(operation.nowMs) or operation.nowMs<=s.readyMs then return end
    s.observer.observe(operation,passId,s.j)
end
function Cal.closeWorkedTrial(vehicle,kind,summary)
    local s=worked
    if not s or s.state~="OBSERVING" then return end
    if not workGuard(s,false) then workFail(s,"PASS_CLOSE_CONTEXT_CHANGED");return end
    if not finite(summary.startedMs) or summary.startedMs<=s.readyMs then
        -- A pass that started before the synthetic depression is not
        -- evidence of work performed entirely after its creation.
        s.observer.byVehicle[vehicle]=nil
        return
    end
    local count=s.observer.closePass(vehicle,kind,summary)
    if count>0 then
        local p=s.observer.previewCredit(s.j,s.key,s.q)
        if p then report(string.format("WORKED PASS CREDIT key=%s passes=%d creditM=%.12f steps=%d NO_WRITE",
            s.key,p.passes,p.creditM,p.nominalWholeSteps)) end
    end
end
-- One fresh completed pass after the first UP is mandatory in full
-- mode, even if earlier work had already earned enough residual credit.
local function workedReadiness(s)
    local p=s.observer.previewCredit(s.j,s.key,s.q)
    if not p then return nil,false,false end
    local terminal=s.full and s.completedUps==1
        and s.observer.measuredTerminal(s.j,s.key,s.q,s.b)~=nil
    local fresh=not s.full or s.completedUps==0 or p.passes>s.passesAtLastUp
    return p,fresh and (p.nominalWholeSteps>=1 or terminal),terminal
end
function Cal.workedStatus()
    local s=worked
    if not s then return false,report("WORKED STATUS NO_SESSION") end
    if s.state=="OBSERVING" then
        local ok,valid=pcall(workGuard,s,false)
        if not ok or not valid then workFail(s,"STATUS_CONTEXT_CHANGED") end
    end
    local p,ready,terminal
    if s.state=="OBSERVING" then p,ready,terminal=workedReadiness(s) end
    if s.auto then
        report(string.format("WORKED AUTO STATUS phase=%s gate=%s ready=%s clearSince=%s NO_WRITE",
            s.state,tostring(s.auto.gate),tostring(ready==true),tostring(s.auto.clearSince)))
    end
    report(string.format("WORKED STATUS state=%s key=%s calls=%d creditM=%.12f steps=%d passes=%d NO_WRITE",
        s.state,s.key,s.calls,p and p.creditM or 0,p and p.nominalWholeSteps or 0,p and p.passes or 0))
    if s.full then
        report(string.format("WORKED FULL STATUS state=%s ups=%d depthM=%.12f ready=%s measuredTerminal=%s newPassRequired=%s NO_WRITE",
            s.state,s.completedUps,s.originalY-s.center.y,tostring(ready==true),
            tostring(terminal==true),tostring(s.state=="OBSERVING" and s.completedUps==1
                and (not p or p.passes<=s.passesAtLastUp))))
    end
    report(s.observer.summary())
    return s.state=="OBSERVING" and ready==true
end
local function executeWorkedUp(s,beforeCalls,final)
    s.state="APPLYING" -- consume before calling the executor
    local E=RealismExtensionsTerrainWorkedRecoveryExecutor
    local up=E.new({journal=s.j,budget=s.b,observer=s.observer,preDamage=s.preDamage,
        quantumM=s.q,ix=s.ix,iz=s.iz,radius=1,gradient=0.02,maxCalls=1,
        continuationClock=s.full and function()return s.mission.time end or nil,
        allowMeasuredTerminal=final==true,
        explicitResearchPermission=true,disposableSaveConfirmed=true,privateLedgerConfirmed=true,
        verifyExclusive=function()return workGuard(s,true) end,
        writeHeight=function(x,z,target)
            if s.calls~=beforeCalls or s.calls>=(s.full and 4 or 3)
                or x~=s.ctx.x or z~=s.ctx.z
                or not workGuard(s,true) then return false end
            s.calls=s.calls+1
            local result=setTerrainHeightAtWorldPos(s.terrain,x,0,z,target)
            -- The executor independently reads the actual result and checks
            -- the full frozen halo. External guard now expects that center
            -- readback only, not a nominal or invented height.
            local after=s.ctx.journal:getHeight(x,z)
            if not finite(after) then return false end
            s.center.y=after
            return result
        end})
    if not up then return workFail(s,"EXECUTOR_UNAVAILABLE") end
    local ran,out=pcall(up.run,up)
    local matched=ran and type(out)=="table" and out.state=="VERIFIED_PREFIX"
        and out.verified==1 and out.calls==1 and s.calls==beforeCalls+1
        and (not s.full or out.creditTransferred==true)
    if not matched then
        if ran and type(out)=="table" then
            report(string.format("WORKED PLAN state=%s requested=%s planned=%s baseline=%s",
                tostring(out.planState),tostring(out.requestedSteps),tostring(out.plannedSteps),
                tostring(out.hasPreDamageSnapshot)))
            for _,block in ipairs(out.blockers or {}) do
                report("WORKED PLAN BLOCK key="..block.key.." reason="..block.reason)
            end
        end
        if s.calls>=3 then s.ctx.journal:quarantine("DISPOSABLE_WORKED_UP_UNVERIFIED") end
        return workFail(s,ran and out and out.reason or out)
    end
    return true,out.receipts[1]
end
local function finishWorkedUp(s,receipt,final,terminal)
    s.completedUps=s.completedUps+1
    if s.full then
        if not final then
            local remaining=s.originalY-receipt.afterY
            local retained=s.observer.previewCredit(s.j,s.key,s.q)
            if receipt.completed or remaining~=s.measuredDownM
                or receipt.actualRaiseM~=s.measuredDownM
                or not retained or retained.depthM~=remaining
                or math.abs(retained.creditM-receipt.remainingCreditM)>0.000000001
                or not s.observer.partialReference(s.j,s.key,s.b) then
                s.ctx.journal:quarantine("DISPOSABLE_WORKED_PARTIAL_UNVERIFIED")
                return workFail(s,"FULL_PARTIAL_SETTLEMENT_MISMATCH")
            end
            s.passesAtLastUp=retained.passes
            s.readyMs=s.mission.time
            s.state="OBSERVING"
            report(string.format("WORKED FULL PARTIAL matched=true calls=3 down=2 up=1 key=%s actualRaiseM=%.12f remainingDepthM=%.12f retainedCreditM=%.12f WAIT_FRESH_PASS PRIVATE NO_SAVE",
                s.key,receipt.actualRaiseM,remaining,retained.creditM))
            return true,"WORKED_FULL_WAIT_FRESH_PASS"
        end
        local f=s.j.recoveryFences[s.key]
        local item=s.b.entries[s.key]
        if not receipt.completed or receipt.afterY~=s.originalY
            or receipt.actualRaiseM~=s.measuredDownM or receipt.remainingCreditM~=0
            or receipt.measuredTerminal~=terminal or s.calls~=4
            or s.j.observations[s.key]~=nil or not f or not f.completed
            or not f.trusted or not f.accounted or f.pendingProof
            or not item or item.committedM~=0 or not item.recoveryEpochPending
            or s.observer.creditCount~=0 or not workGuard(s,true) then
            s.ctx.journal:quarantine("DISPOSABLE_WORKED_FULL_UNVERIFIED")
            return workFail(s,"FULL_TERMINAL_SETTLEMENT_MISMATCH")
        end
        for _,v in ipairs(s.points) do
            if s.ctx.journal:getHeight(v.x,v.z)~=s.preDamage[v.key] then
                s.ctx.journal:quarantine("DISPOSABLE_WORKED_FULL_HALO_UNVERIFIED")
                return workFail(s,"FULL_ORIGINAL_HALO_MISMATCH")
            end
        end
        s.state="COMPLETE"
        report(string.format("WORKED FULL RESULT matched=true calls=4 down=2 up=2 key=%s actualRaiseM=%.12f remainingDepthM=0 remainingCreditM=0 measuredTerminal=%s ORIGINAL_HALO_EXACT MAIN_ONLY PRIVATE NO_WITNESS QUIT_COPY_WITHOUT_SAVE",
            s.key,receipt.actualRaiseM,tostring(receipt.measuredTerminal)))
        return true,"WORKED_FULL_IMMEDIATE_PRIVATE_ONLY"
    end
    s.state="COMPLETE"
    report(string.format("WORKED RESULT matched=true calls=3 down=2 up=1 key=%s actualRaiseM=%.12f remainingDepthM=%.12f remainingCreditM=%.12f MAIN_ONLY PRIVATE NO_WITNESS QUIT_COPY_WITHOUT_SAVE",
        s.key,receipt.actualRaiseM,s.originalY-receipt.afterY,receipt.remainingCreditM))
    return true,"WORKED_IMMEDIATE_PRIVATE_ONLY"
end

-- Optional asynchronous UP admission for the existing full private
-- experiment. DOWN preparation remains the already validated immediate
-- two-step path. No new work credit while a pending UP settles.
local function settledWorkedFail(s,reason)
    if s.settling then s.settling.sequence:stop(reason) end
    if s.preparing and s.preparing.sequence then s.preparing.sequence:stop(reason) end
    if s.regionalPilot then s.regionalPilot:abort(reason);s.regionalPilot=nil end
    s.settling=nil;s.preparing=nil
    s.ctx.journal:quarantine("DISPOSABLE_WORKED_SETTLEMENT_UNVERIFIED")
    return workFail(s,reason)
end
local function settledWorkedReference(s,a)
    if not workGuard(s,true) or s.mission.terrainRootNode~=s.terrain
        or setTerrainHeightAtWorldPos~=a.setter
        or RealismExtensionsTerrainWheelCollisionProbe~=a.ray
        or a.ray.scanMainRay~=a.scan
        or RealismExtensionsTerrainNativeQueueProbe~=a.qp
        or RealismExtensionsTerrainNativeSpatialProbe~=a.sp
        or s.j~=a.j or s.b~=a.b or s.observer~=a.observer
        or s.j.pendingCount~=0 or s.j.reservedObservationSlots~=0
        or s.j.recoveryProofs[s.key]~=nil then return false end
    -- The outer full 7x7 expected envelope is exact in this opt-in
    -- path, not just the sequence's central 3x3 or WORK_EPS.
    for _,v in ipairs(s.points) do
        if s.ctx.journal:getHeight(v.x,v.z)~=v.y
            or s.j.pendingByVertex[v.key]~=nil then return false end
        if v.key~=s.key and (s.j.observations[v.key]~=nil
            or s.j.recoveryFences[v.key]~=nil or s.b.entries[v.key]~=nil) then return false end
    end
    local item=s.b.entries[s.key]
    local owner=s.j.observations[s.key]
    local f=s.j.recoveryFences[s.key]
    if item~=a.item or not item or item.mode~="TARGET" or item.pending
        or item.epochTicket or item.committedM~=s.originalY-s.center.y then return false end
    if not a.receipt then
        local p,ready,terminal=workedReadiness(s)
        return s.calls==a.beforeCalls and s.center.y==a.beforeY
            and owner==a.owner and f==a.fence
            and owner and owner.owned==true and owner.preREHeightM==s.originalY
            and owner.observedHeightM==a.beforeY
            and ready and terminal==a.terminal and p
            and p.beforeY==a.beforeY and p.creditM==a.credit and p.passes==a.passes
            and s.observer.credits[s.key]==a.creditRow
    end
    local v=a.receipt
    local anchor=item.recoveryAnchor
    if s.calls~=a.beforeCalls+1 or s.center.y~=v.afterY
        or f~=a.postFence or anchor~=a.postAnchor or not f or not anchor
        or f.trusted~=true or f.accounted~=true or f.pendingProof
        or f.completed~=v.completed or f.originalY~=s.originalY
        or f.observedHeightM~=v.afterY or f.x~=s.ctx.x or f.z~=s.ctx.z
        or item.recoveryEpochPending~=true or item.debtM~=0
        or item.demandTargetM~=item.committedM or item.authorizedTargetM~=nil
        or anchor.journal~=s.j or anchor.key~=s.key
        or anchor.originalY~=s.originalY or anchor.afterY~=v.afterY
        or anchor.recoveredDepthM~=item.committedM or anchor.completed~=v.completed
        or anchor.x~=f.x or anchor.z~=f.z then return false end
    if a.final then
        return owner==nil and item.committedM==0 and s.observer.creditCount==0
            and s.observer.credits[s.key]==nil
    end
    local p=s.observer.previewCredit(s.j,s.key,s.q)
    return owner==a.owner and s.observer.partialReference(s.j,s.key,s.b)
        and p and p.beforeY==v.afterY and p.creditM==v.remainingCreditM
        and p.passes==a.passes and s.observer.creditCount==1
end
local function armWorkedSettled(s,p,terminal,final)
    local S=RealismExtensionsTerrainMainSettledSequence
    local ray=RealismExtensionsTerrainWheelCollisionProbe
    if not s.full or not S or not ray or type(ray.scanMainRay)~="function"
        or s.mission.terrainRootNode~=s.terrain or not finite(s.measuredDownM) then
        return false,report("WORKED SETTLED FULL_CONTEXT_REQUIRED")
    end
    local after=final and s.originalY or s.originalY-s.measuredDownM
    if after-s.center.y~=s.measuredDownM or p.creditM<s.measuredDownM then
        return false,report("WORKED SETTLED EXACT_MEASURED_STEP_REQUIRED")
    end
    local a={beforeCalls=s.calls,beforeY=s.center.y,afterY=after,
        final=final,terminal=terminal,credit=p.creditM,passes=p.passes,
        item=s.b.entries[s.key],owner=s.j.observations[s.key],fence=s.j.recoveryFences[s.key],
        creditRow=s.observer.credits[s.key],j=s.j,b=s.b,observer=s.observer,
        ray=ray,scan=ray.scanMainRay,setter=setTerrainHeightAtWorldPos,
        qp=RealismExtensionsTerrainNativeQueueProbe,sp=RealismExtensionsTerrainNativeSpatialProbe}
    local function guard()return settledWorkedReference(s,a)==true end
    local seq,why=S.new({unitM=s.unit,quantumM=s.q,
        steps={{x=s.ctx.x,z=s.ctx.z,beforeY=a.beforeY,afterY=after,direction="UP"}},
        explicitResearchPermission=true,disposableSaveConfirmed=true,privateLedgerConfirmed=true,
        readHeight=function(x,z)return s.ctx.journal:getHeight(x,z) end,
        verifyExclusive=guard,
        scanRay=function(x,z,u)return a.scan(s.mission,x,z,u) end,
        applyVerifiedStep=function(step)
            if not guard() or step.beforeY~=a.beforeY or step.afterY~=a.afterY then
                return nil,"WORKED_SETTLED_PRECONDITION_CHANGED"
            end
            local ok,v=executeWorkedUp(s,a.beforeCalls,a.final)
            if not ok then return nil,"WORKED_SETTLED_EXECUTOR_FAILED" end
            if not v or v.beforeY~=a.beforeY or v.afterY~=a.afterY
                or v.actualRaiseM~=s.measuredDownM or v.completed~=a.final then
                return nil,"WORKED_SETTLED_EXACT_RECEIPT_MISMATCH"
            end
            a.receipt=v;a.postFence=s.j.recoveryFences[s.key];a.postAnchor=a.item.recoveryAnchor
            s.state="SETTLING"
            if not guard() then return nil,"WORKED_SETTLED_POST_REFERENCE_CHANGED" end
            return v.candidateReceipt or {verified=true,beforeY=v.beforeY,afterY=v.afterY}
        end})
    if not seq then return false,report("WORKED SETTLED REFUSED "..tostring(why)) end
    a.sequence=seq;s.settling=a;s.state="SETTLING"
    -- Do not accept another pass or manual UP until collision settlement.
    s.settledMode=true
    return true,report("WORKED SETTLED ARMED; one funded UP on next update, then read-only collision verification; keep area clear")
end
function Cal.applyWorkedTrial(confirmation,settled)
    local s=worked
    if confirmation~="COPY" or not s or s.state~="OBSERVING" then
        return false,report("WORKED APPLY OBSERVING_COPY_REQUIRED")
    end
    if s.auto then return false,report("WORKED AUTO ACTIVE; manual UP not admitted") end
    local ok,clear=pcall(workGuard,s,false)
    if not ok or not clear then return workFail(s,"APPLY_CONTEXT_CHANGED") end
    local p,ready,terminal=workedReadiness(s)
    if not ready then return false,report("WORKED APPLY NO_COMPLETED_PASS_QUANTUM_OR_FRESH_PASS") end
    if s.calls~=2+s.completedUps or s.completedUps>=(s.full and 2 or 1) then
        return workFail(s,"APPLY_CALL_LIMIT_CHANGED")
    end
    local beforeCalls=s.calls
    local final=s.full and s.completedUps==1
    ok,clear=pcall(workGuard,s,true)
    if not ok or not clear then return false,report("WORKED APPLY WAIT_CLEAR_CONTACTS") end
    if settled or s.settledMode then
        -- Once selected, never fall back to unsynchronized UP.
        return armWorkedSettled(s,p,terminal,final)
    end
    local ran,receipt=executeWorkedUp(s,beforeCalls,final)
    if not ran then return false end
    return finishWorkedUp(s,receipt,final,terminal)
end
-- Admission is deliberately more conservative than a future regional
-- scheduler: any active tracked tillage pass blocks automatic UP.
-- This is not a complete registry of all possible native contacts.
local function autoGate(s,gate)
    local a=s.auto
    if a.gate~=gate then
        a.gate=gate
        report("WORKED AUTO GATE "..gate)
        if gate=="WAIT_CLEAR_CONTACTS" or gate=="WAIT_ACTIVE_PASS_END"
            or gate=="WAIT_CLEAR_INTERVAL" then autoNotice(s,"clear") end
    end
end
local function autoContext(s)
    local a=s.auto
    local tr=RealismExtensionsTerrainPassTracker
    return workGuard(s,false) and g_server~=nil
        and tr==a.tracker and tr.active==a.active and tr.shadowCloseErrors==a.errors
        and finite(tr.started) and tr.started>=a.lastStarted
        and RealismExtensionsLoadedContactRegistry==a.contacts
        and a.contacts.overlapsCircle==a.overlap
        and setTerrainHeightAtWorldPos==a.setter
        and RealismExtensionsTerrainWheelCollisionProbe==a.ray
        and a.ray.scanMainRay==a.scan
        and s.mission.terrainRootNode==s.terrain
end
local function autoAdmission(s,now)
    local a=s.auto
    -- Idle polling is amortized; once a clearance window exists,
    -- every distinct update must observe eligibility. A contact that
    -- appears for one frame must invalidate even a sub-100ms window.
    if not a.clearSince and a.lastPoll and now-a.lastPoll<100 then return end
    a.lastPoll=now
    local p,ready,terminal=workedReadiness(s)
    if not ready then
        a.clearSince=nil
        autoGate(s,"WAIT_FRESH_FUNDED_PASS")
        return
    end
    if s.calls~=2+s.completedUps or s.completedUps>=2 then
        return settledWorkedFail(s,"AUTO_CALL_LIMIT_CHANGED")
    end
    -- The credit is not reserved/debited while waiting. Reset the
    -- clear interval on changed pass/credit or any active tracker.
    if next(a.active)~=nil then
        a.clearSince=nil
        autoGate(s,"WAIT_ACTIVE_PASS_END")
        return
    end
    local ok,clear=pcall(a.overlap,s.ctx.x,s.ctx.z,4.5*s.unit,now)
    if not ok or type(clear)~="boolean" then return settledWorkedFail(s,"AUTO_CONTACT_QUERY_FAILED") end
    if clear then
        a.clearSince=nil
        autoGate(s,"WAIT_CLEAR_CONTACTS")
        return
    end
    if not a.clearSince or a.clearCredit~=p.creditM or a.clearPasses~=p.passes
        or a.clearStarted~=a.tracker.started then
        a.clearSince=now;a.clearCredit=p.creditM;a.clearPasses=p.passes
        a.clearStarted=a.tracker.started
        autoGate(s,"WAIT_CLEAR_INTERVAL")
        return
    end
    if now-a.clearSince<500 then return end
    local final=s.completedUps==1
    local ran,armed,why=pcall(armWorkedSettled,s,p,terminal,final)
    if not ran or not armed then
        return settledWorkedFail(s,"AUTO_ADMISSION_REFUSED:"..tostring(ran and why or armed))
    end
    a.clearSince=nil;a.armedStarted=a.tracker.started
    s.settling.sequence.lastClock=now
    autoGate(s,"UP_ARMED")
    report(string.format("WORKED AUTO ADMITTED up=%d passes=%d creditM=%.12f clearMs>=500",
        s.completedUps+1,p.passes,p.creditM))
end
function Cal.updateWorkedSettled()
    local s=worked
    if s and s.auto and s.state~="FAILED" and s.state~="COMPLETE" then
        local a=s.auto
        local now=s.mission.time
        if not finite(now) or now<a.lastClock then return settledWorkedFail(s,"AUTO_CLOCK_REWIND") end
        if now==a.lastClock then return end
        a.lastClock=now
        local ran,valid=pcall(autoContext,s)
        if not ran or not valid then return settledWorkedFail(s,"AUTO_CONTEXT_CHANGED") end
        a.lastStarted=a.tracker.started
        if s.regionalPilot or s.preparing or s.settling then
            if next(a.active)~=nil
                or ((s.regionalPilot or s.preparing) and a.tracker.started~=a.prepStarted)
                or (s.settling and a.tracker.started~=a.armedStarted) then
                return settledWorkedFail(s,"AUTO_CONCURRENT_TILLAGE")
            end
        elseif s.state=="OBSERVING" then
            local ok,err=pcall(autoAdmission,s,now)
            if not ok then return settledWorkedFail(s,"AUTO_ADMISSION_EXCEPTION:"..tostring(err)) end
            return -- never execute setter in admission update
        end
    end
    local regional=s and s.regionalPilot
    if regional then
        local ran,advanced,why=pcall(regional.update,regional,s.mission.time)
        s.calls=regional.calls
        if not ran or not advanced then return settledWorkedFail(s,ran and why or advanced) end
        if regional.state=="READY_FOR_WORK" then
            local checked,valid=pcall(regional.idle)
            if not checked or not valid or regional.calls~=2 or regional.settled~=2
                or regional.j~=s.j or regional.b~=s.b or regional.vertex~=s.center
                or not finite(regional.measured) or s.originalY-s.center.y~=2*regional.measured
                or not workGuard(s,true) then
                return settledWorkedFail(s,"REGIONAL_WORKED_HANDOFF_UNVERIFIED")
            end
            s.measuredDownM=regional.measured
            s.regionalPilot=nil
            report("REGIONAL WORKED HANDOFF realDemand=true down=2 settled=2 SAME_PRIVATE_LEDGER")
            return workedPrepared(s)
        end
        return
    end
    local prep=s and s.preparing
    if prep then
        local ran,advanced,why=pcall(prep.sequence.update,prep.sequence,s.mission.time)
        if not ran or not advanced then return settledWorkedFail(s,ran and why or advanced) end
        if prep.sequence.state=="COMPLETE" then
            local ok,valid=pcall(prepReference,s,prep)
            if not ok or not valid or prep.sequence.settled~=1 then
                return settledWorkedFail(s,"DOWN_PREPARATION_FINAL_REFERENCE_CHANGED")
            end
            report(string.format("WORKED SETTLED DOWN CONFIRMED step=%d confirmedMs=%.3f MAIN_RAY_ONLY",
                s.calls,prep.sequence.receipts[1].confirmedMs))
            if s.calls==1 then
                local built,ready,reason=pcall(armPreparationStep,s,prep)
                if not built or not ready then return settledWorkedFail(s,built and reason or ready) end
                -- The next sequence starts only in a later update, even
                -- if Core.update is invoked again at the same mission time.
                prep.sequence.lastClock=s.mission.time
            elseif s.calls==2 then
                s.preparing=nil
                return workedPrepared(s)
            else return settledWorkedFail(s,"DOWN_PREPARATION_CALL_LIMIT") end
        end
        return
    end
    local a=s and s.settling
    if not a then return end
    local ok,advanced,why=pcall(a.sequence.update,a.sequence,s.mission.time)
    if not ok or not advanced then return settledWorkedFail(s,ok and why or advanced) end
    if a.sequence.state=="COMPLETE" then
        local checked,valid=pcall(settledWorkedReference,s,a)
        if not checked or not valid or not a.receipt or a.sequence.settled~=1 then
            return settledWorkedFail(s,"WORKED_SETTLED_FINAL_REFERENCE_CHANGED")
        end
        -- Only regional DOWN has the strict paid seal. Older synthetic
        -- experiments retain their existing disposable behavior.
        if s.regional then
            local sealed,err
            if a.final then sealed,err=s.b:sealSettledCompleted(s.j,s.key,a.sequence)
            else sealed,err=s.b:sealSettledPartial(s.j,s.key,a.sequence) end
            if not sealed then return settledWorkedFail(s,err) end
        end
        s.settling=nil
        report(string.format("WORKED SETTLED CONFIRMED key=%s actualRaiseM=%.12f confirmedMs=%.3f creditRemainingM=%.12f MAIN_RAY_ONLY",
            s.key,a.receipt.actualRaiseM,a.sequence.receipts[1].confirmedMs,a.receipt.remainingCreditM))
        -- The fresh-pass boundary now follows collision confirmation,
        -- rather than the earlier geometry receipt.
        local finished,detail=finishWorkedUp(s,a.receipt,a.final,a.terminal)
        if finished and s.auto then
            s.auto.clearSince=nil
            autoGate(s,s.state=="COMPLETE" and "COMPLETE" or "WAIT_FRESH_FUNDED_PASS")
            autoNotice(s,s.state=="COMPLETE" and "complete" or "partial")
        end
        return finished,detail
    end
end
function Cal.abortWorkedSettled(reason)
    local selector=RealismExtensionsTerrainRegionalSession
    if selector then selector.abort(reason or "CANCELLED") end
    local s=worked
    if s and (s.regionalPilot or s.settling or s.preparing
        or (s.auto and s.state=="OBSERVING")) then
        return settledWorkedFail(s,reason or "CANCELLED")
    end
end

-- Explicit second confirmation AFTER the destructive calibration. Merely
-- running the old 'absolute' command can never create/save a witness file.
function Cal.armPersistence(confirmation)
    if confirmation~="COPY" then
        return false,report("WITNESS REFUSED: explicit 'reTerrainTrial absolutePersist COPY' required; only on a DISPOSABLE SAVE")
    end
    local mission=g_currentMission
    local info=mission~=nil and mission.missionInfo or nil
    local trial=RealismExtensionsTerrainControlledWriteTrial
    if Cal.used~=true or Cal.pendingWitness==nil
        or Cal.persistRequested==true
        or Cal.witnessSaveAttempted==true
        or Cal.witnessOriginMission~=mission
        or Cal.witnessOriginInfo~=info
        or Cal.witnessOriginDirectory==nil
        or g_server==nil or info==nil or info.isValid~=true
        or info.savegameDirectory~=Cal.witnessOriginDirectory
        or trial==nil or type(trial.isSinglePlayer)~="function"
        or trial.isSinglePlayer()~=true
        or RealismExtensionsConfig==nil
        or RealismExtensionsConfig.modules==nil
        or RealismExtensionsConfig.modules.TerrainPermanentActuator~="SHADOW" then
        return false,report("WITNESS REFUSED: no validated isolated absolute event / singleplayer cloned-save context")
    end
    Cal.persistRequested=true
    return true,report("WITNESS SAVE ARMED for cloned save. NEXT manual in-game save stores ONLY 3x3 read-only evidence; RE native writer remains quarantined. After reload run reTerrainTrial absoluteVerify. THIS IS NOT A PRODUCTION SAVE PROCEDURE.")
end

local function witnessInfoMapId(info)
    if type(info)~="table" then return nil end
    local id=tostring(info.mapId or info.mapTitle or "")
    return id~="" and id or nil
end

-- A career save may temporarily point to GIANTS' sibling tempsavegame.
-- Accept only the exact staging destination of the original profile
-- and only with the same live mission-info owner. Never infer arbitrary
-- backup/slot directories, or write to the old final path during staging.
local function normalizedSaveDirectory(path)
    if type(path)~="string" or path=="" then return nil end
    local s=path:gsub("\\","/"):gsub("/+$","")
    if s=="" or s:find("/../",1,true) or s:find("/./",1,true)
        or s:sub(-3)=="/.." or s:sub(-2)=="/." then return nil end
    return s
end

-- The FSCareerMissionInfo:saveToXMLFile appended callback may pass an
-- equivalent save context that is NOT the SAME TABLE/OBJECT REFERENCE as
-- g_currentMission.missionInfo. The old triple reference equality guard
-- refused a genuine game save despite matching mission+map+directory.
-- Require the SAME live mission, exact immutable path and map identity,
-- and positive singleplayer/server policy; never use object equality as
-- a substitute for verifying save identity. One-shot consent is consumed
-- on ANY callback, including a refusal. No silent retry.
local function witnessSaveContextStatus(info)
    local mission=g_currentMission
    if mission==nil or mission~=Cal.witnessOriginMission then
        return false,"WITNESS_SAVE_MISSION_CHANGED"
    end
    local currentInfo=mission.missionInfo
    local original=Cal.witnessOriginInfo
    local expected=Cal.pendingWitness
    if g_server==nil or type(info)~="table"
        or type(currentInfo)~="table" or type(original)~="table"
        or type(expected)~="table"
        or info.isValid~=true or currentInfo.isValid~=true
        or original.isValid~=true then
        return false,"WITNESS_SAVE_CONTEXT_INVALID"
    end
    local origin=normalizedSaveDirectory(Cal.witnessOriginDirectory)
    local dest=normalizedSaveDirectory(info.savegameDirectory)
    local current=normalizedSaveDirectory(currentInfo.savegameDirectory)
    local originalDir=normalizedSaveDirectory(original.savegameDirectory)
    if not origin or not dest or not current or not originalDir then
        return false,"WITNESS_SAVE_DIRECTORY_INVALID"
    end
    local mode="DIRECT"
    if dest~=origin or current~=origin or originalDir~=origin then
        local parent=origin:match("^(.*)/savegame%d+$")
        if not parent or parent=="" or dest~=parent.."/tempsavegame"
            or current~=dest or originalDir~=dest or currentInfo~=original then
            report("WITNESS PATH REFUSED origin="..tostring(origin)
                .." callback="..tostring(dest).." current="..tostring(current)
                .." originalInfo="..tostring(originalDir))
            return false,"WITNESS_SAVE_DIRECTORY_CHANGED"
        end
        mode="GIANTS_STAGING"
    end
    local mapId=expected.mapId
    if type(mapId)~="string" or mapId==""
        or witnessInfoMapId(info)~=mapId
        or witnessInfoMapId(currentInfo)~=mapId
        or witnessInfoMapId(original)~=mapId then
        return false,"WITNESS_SAVE_MAP_CHANGED"
    end
    local trial=RealismExtensionsTerrainControlledWriteTrial
    if trial==nil or type(trial.isSinglePlayer)~="function"
        or trial.isSinglePlayer()~=true
        or RealismExtensionsConfig==nil
        or RealismExtensionsConfig.modules==nil
        or RealismExtensionsConfig.modules.TerrainPermanentActuator~="SHADOW" then
        return false,"WITNESS_SAVE_POLICY_CHANGED"
    end
    report("WITNESS SAVE PATH mode="..mode.." origin="..origin.." destination="..dest)
    return true,mode
end

function Cal.saveWitness(info)
    if Cal.persistRequested~=true or Cal.pendingWitness==nil then
        return false,"WITNESS_NOT_ARMED"
    end
    -- First callback consumes approval BEFORE any disk/API access.
    Cal.persistRequested=false
    Cal.witnessSaveAttempted=true
    local valid,reason=witnessSaveContextStatus(info)
    if not valid then
        report("WITNESS SAVE REFUSED: "..tostring(reason))
        return false,reason
    end
    local W=RealismExtensionsTerrainAbsolutePersistenceWitness
    local rt=RealismExtensionsTerrainRuntime
    if W==nil or type(W.save)~="function"
        or rt==nil or rt.geometryJournal==nil then
        return false,"WITNESS_MODULE_NOT_READY"
    end
    -- A second, delayed collision sample at the precise saved vertex.
    -- No mark movement, no physical edit, no effect on save authorization.
    local ray=RealismExtensionsTerrainWheelCollisionProbe
    local data=Cal.pendingWitness
    if data.stage and ray and type(ray.consoleMainRay)=="function" then
        local label=data.stage=="RECOVERY_DOWN" and "beforeSaveDown" or "beforeSaveUp"
        local ran,ok=pcall(ray.consoleMainRay,label,data.x,data.z)
        if not ran or not ok then report("WITNESS SAVE optional delayed ray incomplete "..label) end
    end
    local saved,reason=W.save(info,Cal.pendingWitness,rt.geometryJournal)
    if saved then
        report("WITNESS SAVED in copied save, separate from native geometry journal")
    else
        report("WITNESS SAVE REFUSED: "..tostring(reason))
    end
    return saved,reason
end

function Cal.verifyReload()
    -- Read-only and intentionally usable in a fresh reloaded session.
    local mission=g_currentMission
    local info=mission~=nil and mission.missionInfo or nil
    local rt=RealismExtensionsTerrainRuntime
    local W=RealismExtensionsTerrainAbsolutePersistenceWitness
    local trial=RealismExtensionsTerrainControlledWriteTrial
    if W==nil or type(W.verifyReload)~="function"
        or trial==nil or type(trial.isSinglePlayer)~="function"
        or trial.isSinglePlayer()~=true
        or info==nil or rt==nil or rt.geometryJournal==nil then
        return false,report("RELOAD VERIFICATION REFUSED: no singleplayer MAIN-height context")
    end
    -- A player can type 'absoluteVerify' immediately after 'absolutePersist'
    -- in the same session. Even a freshly written sidecar cannot certify a
    -- save/reload when the same mission remains resident in RAM.
    if Cal.witnessOriginMission~=nil and mission==Cal.witnessOriginMission then
        report("RELOAD WITNESS status=RELOAD_NOT_YET_OBSERVED match=false. This is the ORIGINAL session, even if the witness was saved. Quit/reload the COPIED save before claiming persistence.")
        return false,"RELOAD_NOT_YET_OBSERVED"
    end
    local ok,status,d=W.verifyReload(info,rt.geometryJournal)
    report(string.format(
        "RELOAD WITNESS status=%s match=%s stage=%s centerDeltaM=%s maxDriftM=%s neighborsChanged=%s exactStage=%s version=%s. MAIN height ONLY; command does NOT establish fine mesh persistence, collision, or actual process restart.",
        tostring(status),tostring(ok),d~=nil and tostring(d.stage) or "-",
        d~=nil and tostring(d.centerDeltaM) or "UNAVAILABLE",
        d~=nil and tostring(d.maxDriftM) or "UNAVAILABLE",
        d~=nil and tostring(d.neighborsChanged) or "UNAVAILABLE",
        d~=nil and tostring(d.exactStage) or "-",
        d~=nil and tostring(d.witnessVersion) or "-"))
    return ok,status,d
end

return Cal
