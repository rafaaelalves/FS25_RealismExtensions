-- Fail-closed, game-session-only one-shot test for the *native additive*
-- RE wheel terrain writer. No actor/terrain writes in default OBSERVE mode.
-- This is a TEST PROFILE, never a substitute for map backups or physics QA.
RealismExtensionsTerrainControlledWriteTrial =
    RealismExtensionsTerrainControlledWriteTrial or {}
local Trial=RealismExtensionsTerrainControlledWriteTrial
Trial.VERSION=1
Trial.MAX_REQUEST_M=0.003001
Trial.MAX_RADIUS_M=0.60
-- Max brush radius 0.60m + 1.35m center offset stays inside
-- the +/-2m per-axis before/after main-terrain snapshot window.
Trial.MAX_MARK_OFFSET_M=1.35

local function finite(v)
    return type(v)=="number" and v==v
        and v~=math.huge and v~=-math.huge
end
local function inMarkedRegion(x,z)
    local p=Trial.armCenter
    if p==nil or not finite(x) or not finite(z) then return false end
    local dx,dz=x-p.x,z-p.z
    return dx*dx+dz*dz<=Trial.MAX_MARK_OFFSET_M^2
end

local function speak(s)
    local msg="RE Terrain Trial | "..tostring(s)
    if type(print)=="function" then print(msg) end
    return msg
end

function Trial.enabled()
    return RealismExtensionsConfig~=nil
        and RealismExtensionsConfig.modules~=nil
        and RealismExtensionsConfig.modules.TerrainControlledWriteTrial==true
end

function Trial.reset()
    Trial.armed=false
    Trial.reserved=nil
    Trial.pending=false
    Trial.nextId=0
    Trial.armCenter=nil
    Trial.stats={intents=0,intentsDenied=0,reservations=0,
        nativeApproved=0,nativeRejected=0,callbackOutcomes=0,
        armRequests=0,deniedArm=0}
end

function Trial.isArmed()
    return Trial.enabled() and Trial.armed and Trial.reserved==nil
        and Trial.pending~=true
end

function Trial.isWithinMarkedRegion(x,z)
    return Trial.enabled() and Trial.armed==true
        and inMarkedRegion(x,z)
end

function Trial.tryReserve(x,z)
    if not Trial.isArmed() or not inMarkedRegion(x,z) then
        Trial.stats.intentsDenied=Trial.stats.intentsDenied+1
        return nil,"TRIAL_NOT_ARMED_OR_RESERVED"
    end
    Trial.nextId=Trial.nextId+1
    local id=Trial.nextId
    Trial.reserved=id
    Trial.stats.intents=Trial.stats.intents+1
    Trial.stats.reservations=Trial.stats.reservations+1
    return id,nil
end

function Trial.abandon(id)
    if Trial.reserved==id and Trial.pending~=true then
        Trial.reserved=nil
        -- A failed enqueue does not grant permission to retry endlessly.
        Trial.armed=false
        Trial.armCenter=nil
        return true
    end
    return false
end

function Trial.beforeNative(mode,brushes,amount)
    if not Trial.enabled() then return true,nil end
    local b=type(brushes)=="table" and brushes[1] or nil
    local validRequest=type(brushes)=="table" and #brushes==1
        and mode=="LOWER" and type(b)=="table"
        and type(b.onApplied)=="function"
        and type(b.trialTicket)=="number"
        and b.trialTicket==Trial.reserved
        and Trial.armed==true and Trial.pending~=true
        and type(amount)=="number" and amount>0
        and amount<=Trial.MAX_REQUEST_M
        and type(b.radiusM)=="number" and b.radiusM>0
        and b.radiusM<=Trial.MAX_RADIUS_M
        and inMarkedRegion(b.x,b.z)
        and g_server~=nil
    if not validRequest then
        Trial.stats.nativeRejected=Trial.stats.nativeRejected+1
        return false,"TRIAL_RE_NATIVE_WRITE_BLOCKED"
    end
    -- Important: consume the one-shot *before* the native submission, even
    -- when a future preflight/engine error prevents the actual write.
    Trial.armed=false
    Trial.pending=true
    Trial.stats.nativeApproved=Trial.stats.nativeApproved+1
    speak(string.format(
        "TerrainTrialNativeSubmit | ticket=%d x=%.3f z=%.3f depth=%.5fm radius=%.3fm (one-shot consumed BEFORE native call)",
        b.trialTicket,tonumber(b.x) or 0,tonumber(b.z) or 0,
        amount,tonumber(b.radiusM) or 0
    ))
    return true,nil
end

function Trial.callback(id,state,volume)
    if type(id)=="number" and Trial.reserved==id then
        Trial.reserved=nil
        Trial.pending=false
        Trial.armed=false
        Trial.armCenter=nil
        Trial.stats.callbackOutcomes=Trial.stats.callbackOutcomes+1
        speak(string.format(
            "TerrainTrialNativeCallback | ticket=%d state=%s volumeM3=%s disarmed=true",
            id,tostring(state),
            type(volume)=="number" and tostring(volume) or "unknown"))
        return true
    end
    return false
end

function Trial.isSinglePlayer()
    if g_server==nil or g_currentMission==nil then
        return false
    end
    local mission=g_currentMission
    local d=mission.missionDynamicInfo
    local i=mission.missionInfo
    if (type(d)=="table" and d.isMultiplayer==true)
        or (type(i)=="table" and i.isMultiplayer==true) then
        return false
    end
    return true
end

-- Explicit per-session orchestration; no auto-save, no startup writer,
-- no bypass of any existing absolute setter or witness guard. Use typed
-- return values, never parse printed console text to decide success.
function Trial.persistenceSequence(stage,quantum,confirmation,lagOnly)
    local function stop(reason)
        return false,speak("PERSIST SEQUENCE STOP stage="..tostring(stage)
            .." reason="..tostring(reason).."; NO SAVE OR AUTOMATIC RETRY")
    end
    if stage~="DOWN" and stage~="UP" and stage~="CHECK" then
        return stop("INVALID_STAGE")
    end
    if stage~="CHECK" and confirmation~="COPY" then return stop("COPY_REQUIRED") end
    if lagOnly and stage~="DOWN" then return stop("INVALID_LAG_STAGE") end
    local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules
    local cal=RealismExtensionsTerrainAbsoluteSetterCalibration
    local gp=RealismExtensionsTerrainGeometryProbe
    local W=RealismExtensionsTerrainAbsolutePersistenceWitness
    local P=RealismExtensionsTerrainPersistence
    local ray=RealismExtensionsTerrainWheelCollisionProbe
    local rt=RealismExtensionsTerrainRuntime
    local mission=g_currentMission
    local info=mission and mission.missionInfo
    local j=rt and rt.geometryJournal
    if not Trial.enabled() or not Trial.isSinglePlayer()
        or not cfg or cfg.TerrainPermanentActuator~="SHADOW"
        or not cal or not gp or not W or not P or not j
        or not info or info.isValid~=true or type(fileExists)~="function" then
        return stop("RESEARCH_CONTEXT_UNAVAILABLE")
    end
    if stage~="CHECK" and (cal.used or Trial.armed or Trial.pending
        or Trial.reserved~=nil or j.quarantined or rt.nativeDamageQuarantined) then
        return stop("SESSION_NOT_IDLE_OR_ALREADY_USED")
    end
    local disk=P.assessSaveState(info)
    speak("PERSIST SEQUENCE disk="..disk.state.." reason="..tostring(disk.reason))
    if disk.state=="CONFLICT" then return stop(disk.reason) end
    local q,x,z
    if stage=="DOWN" then
        q=tonumber(quantum)
        if not finite(q) or q<0.003 or q>0.012 then return stop("INVALID_QUANTUM") end
        local path=W.path(info)
        if not path or fileExists(path) then return stop("FRESH_COPY_WITHOUT_WITNESS_REQUIRED") end
    else
        if disk.state~="PAIRED" then return stop("PAIRED_SAVE_REQUIRED") end
        local ok,why,evidence=cal.verifyReload()
        if not ok then return stop(why) end
        local expected=stage=="UP" and "RECOVERY_DOWN" or "RECOVERY_UP"
        if not evidence or evidence.stage~=expected or evidence.exactStage~=true
            or evidence.witnessVersion~=W.VERSION or evidence.maxDriftM~=0
            or evidence.matchedVertices~=9 or evidence.unitM~=j.unitM
            or not finite(evidence.x) or not finite(evidence.z)
            or not finite(evidence.requestedM) then return stop("WRONG_OR_INEXACT_WITNESS_STAGE") end
        q,x,z=evidence.requestedM,evidence.x,evidence.z
    end
    -- Never reuse a previous mark after a failed player-position query.
    gp.position=nil;gp.previous=nil
    if x~=nil then gp:consoleMark(x,z) else gp:consoleMark() end
    if not gp.position or (x~=nil and (gp.position.x~=x or gp.position.z~=z)) then
        return stop("MARK_FAILED")
    end
    local function observe(label)
        if not ray or type(ray.consoleMainRay)~="function" then
            speak("PERSIST SEQUENCE RAY_OPTIONAL_UNAVAILABLE "..label)
            return
        end
        local ran,ok,reason,result=pcall(ray.consoleMainRay,label)
        if not ran or not ok then
            speak("PERSIST SEQUENCE RAY_OPTIONAL_INCOMPLETE "..label.." "..tostring(ran and reason or ok))
        end
        return ran and ok and result or nil
    end
    if stage=="CHECK" then
        observe("reloadedUp")
        return true,speak("PERSIST SEQUENCE COMPLETE exact UP readback; no save required; QUIT WITHOUT SAVING. Ray evidence separate.")
    end
    Trial:consoleCommand("probe")
    Trial:consoleCommand("status")
    if not gp.capture("beforeAbsolute") then return stop("BASELINE_SNAPSHOT_FAILED") end
    local ok,why=cal.inspect()
    if not ok then return stop(why or "PREFLIGHT_FAILED") end
    local baseline=observe(stage=="DOWN" and "beforeDown" or "reloadedDown")
    if lagOnly then
        if not ray or type(ray.canStartLag)~="function" or type(ray.startLag)~="function"
            or not ray.canStartLag(baseline) then return stop("LAG_BASELINE_REQUIRED") end
    end
    ok,why=cal.runRoundTrip(q,"COPY",stage=="DOWN" and "RECOVERY_DOWN" or "RECOVERY_UP")
    if not ok then return stop(why or "PHYSICAL_STEP_FAILED") end
    local immediate=observe(stage=="DOWN" and "afterDown" or "afterUp")
    local witness=cal.pendingWitness
    -- Lag-only is deliberately non-persistable, even if a user later
    -- tries the old absolutePersist command. Keep the consumed one-shot.
    if lagOnly then cal.pendingWitness=nil end
    local watching=false
    if baseline and immediate and witness and ray and type(ray.startLag)=="function" then
        local ran,started,detail=pcall(ray.startLag,witness,baseline,immediate)
        watching=ran and started==true
        if not watching then speak("MAIN RAY LAG unavailable "..tostring(ran and detail or started)) end
    end
    local snap=gp.capture(stage=="DOWN" and "afterStageDown" or "afterStageUp")
    if not snap then
        -- A valid physical receipt can exist, but this sequence must
        -- never arm persistence after a failed required diagnostic.
        return stop("POST_SNAPSHOT_FAILED")
    end
    if lagOnly then
        if not watching then return stop("LAG_OBSERVATION_UNAVAILABLE_AFTER_WRITE") end
        return true,speak("MAIN RAY LAG OBSERVING; leave game running until RESULT (max 60 mission seconds); QUIT COPY WITHOUT SAVING. No additional commands required.")
    end
    ok,why=cal.armPersistence("COPY")
    if not ok then return stop(why or "WITNESS_ARM_FAILED") end
    return true,speak("PERSIST SEQUENCE READY_TO_SAVE stage="..stage
        .."; manually save ONCE, confirm PERSIST SEQUENCE SAVE_OK, quit and restart SAME copy. Next: reTerrainTrial "
        ..(stage=="DOWN" and "persistUp COPY" or "persistCheck"))
end

function Trial:consoleCommand(action,confirmation,extraConfirmation)
    if not Trial.enabled() then
        return speak("Inactive in this build; no trial controls installed")
    end
    action=tostring(action or "status"):lower()
    local fine=RealismExtensionsTerrainFineDensityReplay
    if action=="validation" then
        local career=RealismExtensionsTerrainCareerMainAdmission
        if not career or not career.validationStatus then return speak("VALIDATION_UNAVAILABLE") end
        local ok,msg=pcall(career.validationStatus,RealismExtensionsTerrainRuntime)
        return speak(ok and msg or ("VALIDATION_UNAVAILABLE "..tostring(msg)))
    end
    if action=="finereplaystatus" then return speak(fine and fine.status() or "FINE_REPLAY_UNAVAILABLE") end
    if fine and fine.active() then
        if action=="cancel" then local _,msg=fine.cancel();return speak(msg) end
        return speak("FINE_REPLAY_ACTIVE; fineReplayStatus or cancel only")
    end
    local career=RealismExtensionsTerrainCareerMainAdmission
    if action=="careerstatus" then
        return speak(career and career.copyStatus() or "CAREER COPY UNAVAILABLE")
    end
    if career and action=="cancel" and (career.active() or career.copyActive() or career.playtestPending()) then
        career.cancelPlaytest();return speak("CAREER COPY STOPPED; explicit rearm required")
    end
    if career and (career.active() or career.copyActive()) then
        if action=="status" then return speak(career.copyStatus()) end
        if action~="health" and action~="savestate" then
            return speak("CAREER COPY ACTIVE; careerStatus, health, saveState or cancel only")
        end
    end
    local regional=RealismExtensionsTerrainRegionalSession
    if regional and regional.isSearching() and action~="regionalstatus"
        and action~="status" and action~="workedstatus" and action~="health"
        and action~="cancel" and action~="observe" then
        return speak("REGIONAL SEARCH ACTIVE; status or cancel only")
    end
    if action=="finereplay" or action=="finerawroundtrip" or action=="finepatchpreview" or action=="finerestore" then
        if not fine then return speak("FINE_REPLAY_UNAVAILABLE") end
        if confirmation~="COPY" or (extraConfirmation~=nil and extraConfirmation~="") then return speak("COPY_REQUIRED") end
        Trial:consoleCommand("probe")
        if action=="finerestore" then
            local ran,ok,why=pcall(fine.armRegion,confirmation)
            return speak(ran and why or ("FINE_RESTORE_REFUSED "..tostring(ok)))
        end
        local ran,ok,why=pcall(fine.arm,confirmation,action~="finereplay",action=="finepatchpreview")
        return speak(ran and why or ("FINE_REPLAY_REFUSED "..tostring(ok)))
    elseif action=="careerplaytest" or action=="careerplayteststrong" then
        -- GIANTS can pass a duplicated paste as COPYreTerrainTrial.
        -- Never silently normalize malformed write consent or probe hooks.
        local q=tonumber(confirmation)
        if extraConfirmation~="COPY" or not finite(q) or q<0.003 or q>0.006 then
            return speak("PLAYTEST_EXACT_Q_AND_COPY_REQUIRED; no write authorized; type the command once, end with COPY")
        end
        local core=RealismExtensionsCore
        if not career or not core or core.geometryJournalLoadAttempted~=true or core.terrainCareerAdmissionFailed
            or not Trial.isSinglePlayer() then return speak("CAREER PLAYTEST CONTEXT_REQUIRED") end
        Trial:consoleCommand("probe")
        local ran,ok,why=pcall(career.authorizePlaytest,tonumber(confirmation),extraConfirmation,action=="careerplayteststrong")
        return speak(ran and why or ("CAREER PLAYTEST REFUSED "..tostring(ok)))
    elseif action=="careerauto" or action=="careerfixture" or action=="careermulti" or action=="careerdeep" then
        local q=tonumber(confirmation)
        local core=RealismExtensionsCore
        if not career or extraConfirmation~="COPY" or not finite(q) or q<0.003 or q>0.006
            or not core or core.geometryJournalLoadAttempted~=true or core.terrainCareerAdmissionFailed
            or not Trial.isSinglePlayer() then return speak("CAREER AUTO EXPLICIT_MAP_Q_AND_COPY_REQUIRED") end
        Trial:consoleCommand("probe")
        local ran,ok,why=pcall(career.armCopy,RealismExtensionsTerrainRuntime,true,q,extraConfirmation,true,action=="careerfixture",action=="careermulti" or action=="careerdeep",action=="careerdeep")
        return speak(ran and why or ("CAREER AUTO REFUSED "..tostring(ok)))
    elseif action=="regionalauto" or action=="regionalstatus" then
        if not regional then return speak("REGIONAL SESSION UNAVAILABLE") end
        if action=="regionalstatus" then local _,msg=regional.status();return msg end
        local q=tonumber(confirmation)
        if extraConfirmation~="COPY" or not finite(q) or q<0.003 or q>0.006
            or not Trial.isSinglePlayer() then return speak("REGIONAL AUTO EXPLICIT_MAP_Q_AND_COPY_REQUIRED") end
        Trial:consoleCommand("probe")
        local ok,armed,msg=pcall(regional.arm,q,extraConfirmation)
        return ok and msg or speak("REGIONAL AUTO REFUSED "..tostring(armed))
    elseif action=="collisionlag" or action=="persistdown" or action=="persistup" or action=="persistcheck" then
        local stage=(action=="persistdown" or action=="collisionlag") and "DOWN" or action=="persistup" and "UP" or "CHECK"
        local ran,ok,msg=pcall(Trial.persistenceSequence,stage,
            stage=="DOWN" and confirmation or nil,
            stage=="DOWN" and extraConfirmation or confirmation,action=="collisionlag")
        if not ran then return speak("PERSIST SEQUENCE STOP exception="..tostring(ok).."; NO SAVE OR AUTOMATIC RETRY") end
        return msg
    elseif action=="status" then
        local q=RealismExtensionsTerrainNativeQueueProbe
        local sp=RealismExtensionsTerrainNativeSpatialProbe
        return speak(string.format(
            "mode=%s armed=%s reserved=%s pending=%s approved=%d rejected=%d callbacks=%d queueProbe=%s spatialProbe=%s markedCenter=%s scopeRadius=%.2fm absoluteUsed=%s. OBSERVE is non-writing; legacy 1.5mm absolute CLI DISABLED; absoluteStep <candidate_q_m> COPY is a SINGLE disposable-clone physical trial.",
            Trial.armed and "ONE_SHOT_ARMED" or "OBSERVE",
            tostring(Trial.armed),tostring(Trial.reserved or "-"),
            tostring(Trial.pending),Trial.stats.nativeApproved or 0,
            Trial.stats.nativeRejected or 0,
            Trial.stats.callbackOutcomes or 0,
            tostring(q~=nil and q.owner~=nil),
            tostring(sp~=nil and sp.owner~=nil),
            Trial.armCenter~=nil
                and string.format("%.2f,%.2f",Trial.armCenter.x,Trial.armCenter.z)
                or "none",Trial.MAX_MARK_OFFSET_M,
            tostring(RealismExtensionsTerrainAbsoluteSetterCalibration~=nil
                and RealismExtensionsTerrainAbsoluteSetterCalibration.used==true)
        ))
    elseif action=="fineauto" or action=="finebegin" or action=="fineend" then
        local probe=RealismExtensionsTerrainWheelCollisionProbe
        if not probe or not Trial.isSinglePlayer() then return speak("FINE_UNAVAILABLE") end
        local ok,why
        if action=="finebegin" or action=="fineauto" then
            local gp=RealismExtensionsTerrainGeometryProbe
            if not gp then return speak("FINE_MARK_UNAVAILABLE") end
            Trial:consoleCommand("probe")
            gp.position=nil;gp.previous=nil
            gp:consoleMark()
            if not gp.position then return speak("FINE_MARK_FAILED") end
            if action=="fineauto" then ok,why=probe.armFineAuto(gp.position.x,gp.position.z)
            else ok,why=probe.beginFine(gp.position.x,gp.position.z) end
        else ok,why=probe.finishFine() end
        return speak((ok and "FINE " or "FINE REFUSED ")..tostring(why))
    elseif action=="collisionlagstatus" then
        local probe=RealismExtensionsTerrainWheelCollisionProbe
        if not probe or not probe.lagStatus then return speak("LAG_UNAVAILABLE") end
        local s=probe.lagStatus()
        return speak(string.format("MAIN RAY LAG state=%s reason=%s samples=%s lastMismatchMs=%s firstAgreeMs=%s confirmedMs=%s NO_WRITE",
            s.state,tostring(s.reason),tostring(s.samples),tostring(s.lastMismatchMs),
            tostring(s.firstAgreeMs),tostring(s.confirmedMs)))
    elseif action=="collisionmain" then
        local probe=RealismExtensionsTerrainWheelCollisionProbe
        if not probe then return speak("MAIN_RAY_UNAVAILABLE") end
        local ok,why=probe.consoleMainRay(confirmation)
        if not ok then return speak("MAIN_RAY_INCOMPLETE "..tostring(why)) end
        return speak("MAIN_RAY_OBSERVED; compare fixed-coordinate snapshots; no write")
    elseif action=="health" then
        local core=RealismExtensionsCore
        if not core then return speak("HEALTH_UNAVAILABLE") end
        if confirmation=="FULL" then
            core.terrainHealthFull=true
            return speak("HEALTH full periodic telemetry enabled for this session")
        elseif confirmation=="QUIET" then
            core.terrainHealthFull=false
            return speak("HEALTH compact periodic telemetry requested")
        end
        local snapshot=core.terrainHealthSnapshot
        if not snapshot then return speak("HEALTH no periodic snapshot yet") end
        for _,line in ipairs(snapshot) do speak(line) end
        return speak("HEALTH latest periodic snapshot; not a live measurement")
    elseif action=="rebaseline" then
        local p=RealismExtensionsTerrainPersistence
        local rt=RealismExtensionsTerrainRuntime
        local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules
        local cal=RealismExtensionsTerrainAbsoluteSetterCalibration
        if confirmation~="BACKUP" or not Trial.isSinglePlayer()
            or Trial.armed or Trial.pending or Trial.reserved or not cal or cal.used
            or not cfg or cfg.TerrainPermanentActuator~="SHADOW"
            or not p or not rt or not rt.writer or rt.writer.nativeCausalPending
            or rt.writer:getQueueSize()~=0 or rt.absoluteHeightBudget~=nil then
            return speak("REBASELINE_REFUSED: whole-slot backup, idle SHADOW, unused research session required")
        end
        local ran,ok,why=pcall(p.armRebaseline,g_currentMission.missionInfo,rt.history,
            rt.geometryJournal,confirmation)
        return speak(ran and tostring(why) or "REBASELINE_EXCEPTION:"..tostring(ok))
    elseif action=="savestate" then
        local persistence=RealismExtensionsTerrainPersistence
        local core=RealismExtensionsCore
        if not persistence then return speak("SAVE_STATE_UNAVAILABLE") end
        local info=g_currentMission and g_currentMission.missionInfo
        local disk=persistence.assessSaveState(info)
        local boot=core and core.terrainSaveLoadState
        return speak("SAVE STATE boot="..tostring(boot and boot.state or "UNKNOWN")
            .." disk="..disk.state.." reason="..tostring(disk.reason)
            .." history="..tostring(disk.historyPresent).." geometry="..tostring(disk.geometryPresent)
            .." NO_WRITE; "..(boot and boot.message or disk.message)
            .." Files are inside savegameDirectory, not modSettings.")
    elseif action=="probe" then
        RealismExtensionsConfig.modules.TerrainQueueSubmissionProbe=true
        local q=RealismExtensionsTerrainNativeQueueProbe
        local sp=RealismExtensionsTerrainNativeSpatialProbe
        local queue=g_terrainDeformationQueue
            or (g_currentMission~=nil and g_currentMission.terrainDeformationQueue)
        if q~=nil and queue~=nil then q.install(queue) end
        if sp~=nil then sp.install(TerrainDeformation) end
        return speak("Pass-through queue/direct observers requested. Check reTerrainTrial status; they can be unavailable if GIANTS class methods cannot be hooked.")
    elseif action=="calibrate" then
        local c=RealismExtensionsTerrainNativeBrushCalibration
        if c==nil or type(c.run)~="function" then
            return speak("CALIBRATION_UNAVAILABLE")
        end
        local ok,reason=c.run()
        return ok and speak("Calibration queued with isolated native writer")
            or speak("Calibration refused; check native journal and RE Terrain Calibration output")
    elseif action=="projection" then
        local rt=RealismExtensionsTerrainRuntime
        local gp=RealismExtensionsTerrainGeometryProbe
        local planner=rt and rt.absoluteShadow
        if not planner or type(planner.projectMain)~="function"
            or not gp or not gp.position then
            return speak("PROJECTION_REQUIRES_SHADOW_AND_REGEOMARK")
        end
        local u=planner.unitM
        local x,z=gp.position.x,gp.position.z
        if type(x)~="number" or type(z)~="number" or x~=x or z~=z then
            return speak("PROJECTION_INVALID_MARK")
        end
        local result,why=planner:projectMain(math.floor(x/u+0.5),
            math.floor(z/u+0.5))
        if not result then return speak("PROJECTION_REFUSED "..tostring(why)) end
        return speak(string.format("PROJECTION x=%.3f z=%.3f cells=%d inspected=%d coverage=%.4f broadCoverage=%.4f areaDepthM=%.8f peakDepthM=%.8f broadDepthM=%.8f researchTargetM=%s state=%s NO_WRITE NOT_NATIVE_SURFACE",
            result.x,result.z,result.cellCount,result.inspectedMembers,
            result.modeledCoverage01,result.broadModeledCoverage01,
            result.projectedNewDepthM,result.maxSourceDepthM,
            result.broadProjectedDepthM,tostring(result.researchTargetM),result.state))
    elseif action=="workedauto" or action=="workedstartsettled" or action=="workedstart" or action=="workedstartfull" or action=="workedstatus" or action=="workedapply" or action=="workedapplysettled" then
        local cal=RealismExtensionsTerrainAbsoluteSetterCalibration
        if not cal then return speak("WORKED_TRIAL_UNAVAILABLE") end
        local ok,why
        if action=="workedstartsettled" or action=="workedauto" then
            local gp=RealismExtensionsTerrainGeometryProbe
            if not gp or extraConfirmation~="COPY" or not Trial.isSinglePlayer() or cal.used then
                return speak("WORKED_SETTLED_COPY_AND_IDLE_REQUIRED")
            end
            Trial:consoleCommand("probe")
            gp.position=nil;gp.previous=nil
            gp:consoleMark()
            if not gp.position or not gp.capture("beforeAbsolute") then return speak("WORKED_SETTLED_MARK_FAILED") end
            ok,why=cal.startWorkedTrial(confirmation,extraConfirmation,true,true,action=="workedauto")
        elseif action=="workedstart" or action=="workedstartfull" then
            ok,why=cal.startWorkedTrial(confirmation,extraConfirmation,action=="workedstartfull")
        elseif action=="workedstatus" then ok,why=cal.workedStatus()
        else ok,why=cal.applyWorkedTrial(confirmation,action=="workedapplysettled") end
        return speak("WORKED TRIAL "..tostring(ok).." "..tostring(why))
    elseif action=="workedplan" then
        local rt=RealismExtensionsTerrainRuntime
        local gp=RealismExtensionsTerrainGeometryProbe
        local P=RealismExtensionsTerrainWorkedRecoveryPlanner
        local j=rt and rt.geometryJournal
        local q,g=tonumber(confirmation),tonumber(extraConfirmation)
        local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules
        if not P or not j or not gp or not gp.position or not j.unitM
            or j.unitM<=0 or not cfg or cfg.TerrainPermanentActuator~="SHADOW" then
            return speak("WORKEDPLAN_REQUIRES_MARK_AND_SHADOW_JOURNAL")
        end
        local x,z=gp.position.x,gp.position.z
        if type(x)~="number" or type(z)~="number" or x~=x or z~=z
            or math.abs(x)==math.huge or math.abs(z)==math.huge then
            return speak("WORKEDPLAN_INVALID_MARK")
        end
        local p,why=P.plan(j,math.floor(x/j.unitM+0.5),
            math.floor(z/j.unitM+0.5),2,q,g,16)
        if not p then return speak("WORKEDPLAN_REFUSED "..tostring(why).." NO_WRITE") end
        for i,v in ipairs(p.steps) do
            speak(string.format("WORKEDPLAN step=%d key=%s before=%.9f nominalAfter=%.9f original=%.9f NO_WRITE",
                i,v.key,v.beforeY,v.nominalAfterY,v.originalY))
        end
        return speak(string.format("WORKEDPLAN RESULT state=%s vertices=%d credits=%d requested=%d planned=%d remaining=%d locallyWithheld=%d terminal=%d NOMINAL_ONLY NO_WRITE",
            p.state,#p.points,p.creditVertices,p.requestedSteps,p.plannedSteps,
            p.remainingSteps,p.locallyWithheldSteps,p.terminalCandidates))
    elseif action=="workedcredit" then
        local rt=RealismExtensionsTerrainRuntime
        local gp=RealismExtensionsTerrainGeometryProbe
        local W=RealismExtensionsTerrainWorkedPatchShadow
        local j=rt and rt.geometryJournal
        local q=tonumber(confirmation)
        if not W or not j or not gp or not gp.position
            or not j.unitM or j.unitM<=0 then
            return speak("WORKEDCREDIT_REQUIRES_MARK_AND_SHADOW_JOURNAL")
        end
        local x,z=gp.position.x,gp.position.z
        if type(x)~="number" or type(z)~="number" or x~=x or z~=z
            or math.abs(x)==math.huge or math.abs(z)==math.huge then
            return speak("WORKEDCREDIT_INVALID_MARK")
        end
        local k=tostring(math.floor(x/j.unitM+0.5))..":"..tostring(math.floor(z/j.unitM+0.5))
        local p,why=W.previewCredit(j,k,q)
        if not p then return speak("WORKEDCREDIT "..tostring(why).." NO_WRITE") end
        return speak(string.format("WORKEDCREDIT key=%s passes=%d depthM=%.9f creditM=%.9f nominalSteps=%d subQuantumM=%.9f terminalMeasuredCandidate=%s NO_WRITE",
            p.key,p.passes,p.depthM,p.creditM,p.nominalWholeSteps,
            p.subQuantumM,tostring(p.terminalMeasuredCandidate)))
    elseif action=="patchreconcile" then
        local rt=RealismExtensionsTerrainRuntime
        local gp=RealismExtensionsTerrainGeometryProbe
        local R=RealismExtensionsTerrainMainPatchReconciliation
        local planner=rt and rt.absoluteShadow
        local j=rt and rt.geometryJournal
        local q,gradient=tonumber(confirmation),tonumber(extraConfirmation)
        if not R or not planner or not j or not gp or not gp.position
            or not q or q~=q or not gradient or gradient~=gradient then
            return speak("PATCHRECONCILE_REQUIRES_SHADOW_MARK_Q_GRADIENT")
        end
        local u=planner.unitM
        local x,z=gp.position.x,gp.position.z
        if type(x)~="number" or type(z)~="number" or x~=x or z~=z
            or math.abs(x)==math.huge or math.abs(z)==math.huge then
            return speak("PATCHRECONCILE_INVALID_MARK")
        end
        local a,why=R.capture(planner,j,math.floor(x/u+0.5),
            math.floor(z/u+0.5),2,q,gradient,rt.absoluteHeightBudget)
        if not a then return speak("PATCHRECONCILE_REFUSED "..tostring(why)) end
        for _,b in ipairs(a.blockers) do
            speak("PATCHRECONCILE blocker="..b.key.." reason="..b.reason)
        end
        speak(string.format("PATCHRECONCILE state=%s vertices=%d owned=%d existingDepthSumM=%.8f blockers=%d NO_WRITE",
            a.state,#a.points,a.ownedCount,a.existingDepthSumM,#a.blockers))
        if a.state~="FRESH_RESEARCH_ANCHOR" then return end
        local next,reason=R.previewNext(a,j,rt.absoluteHeightBudget)
        if not next then return speak("PATCHRECONCILE_REFUSED "..tostring(reason)) end
        return speak(string.format("PATCHRECONCILE preview=%s paidSteps=%d remainingSteps=%d nextVertex=%s NO_WRITE ANCHOR_DISCARDED",
            next.state,next.paidSteps,next.remainingSteps,
            next.nextStep and next.nextStep.key or "-"))
    elseif action=="patchplan" then
        local rt=RealismExtensionsTerrainRuntime
        local gp=RealismExtensionsTerrainGeometryProbe
        local planner=rt and rt.absoluteShadow
        if not planner or type(planner.planMainPatch)~="function"
            or not gp or not gp.position then
            return speak("PATCHPLAN_REQUIRES_SHADOW_AND_REGEOMARK")
        end
        local u=planner.unitM
        local x,z=gp.position.x,gp.position.z
        if type(x)~="number" or type(z)~="number" or x~=x or z~=z
            or math.abs(x)==math.huge or math.abs(z)==math.huge then
            return speak("PATCHPLAN_INVALID_MARK")
        end
        local result,why=planner:planMainPatch(math.floor(x/u+0.5),
            math.floor(z/u+0.5),2,tonumber(confirmation),
            tonumber(extraConfirmation))
        if not result then return speak("PATCHPLAN_REFUSED "..tostring(why)) end
        for _,p in ipairs(result.points) do
            if p.rawTargetM>0 then
                speak(string.format("PATCHPLAN vertex=%s rawM=%.8f rawSteps=%d plannedSteps=%d plannedM=%.8f withheldM=%.8f broadCoverage=%.4f",
                    p.key,p.rawTargetM,p.rawSteps,p.steps,p.targetDepthM,
                    p.withheldM,p.broadCoverage01 or 0))
            end
        end
        return speak(string.format("PATCHPLAN RESULT state=%s q=%.9f gradientLimit=%.5f maxAddedGradient=%.5f vertices=%d steps=%d rawDepthSumM=%.8f plannedDepthSumM=%.8f quantizationWithheldM=%.8f slopeWithheldM=%.8f sweeps=%d NO_WRITE NEW_DEPTH_ONLY NOT_EXECUTION_PLAN",
            result.state,result.quantumM,result.gradientLimit,
            result.maxAddedGradient,result.candidateVertices,result.wholeSteps,
            result.rawDepthSumM,result.plannedDepthSumM,
            result.quantizationWithheldM,result.slopeWithheldM,result.sweeps))
    elseif action=="settledpatchstatus" then
        local cal=RealismExtensionsTerrainAbsoluteSetterCalibration
        if not cal or not cal.settledPatchStatus then return speak("SETTLED_PATCH_UNAVAILABLE") end
        local _,msg=cal.settledPatchStatus()
        return speak(msg)
    elseif action=="settledpatch" then
        local cal=RealismExtensionsTerrainAbsoluteSetterCalibration
        local gp=RealismExtensionsTerrainGeometryProbe
        if not cal or not cal.startSettledPatch or not gp or extraConfirmation~="COPY"
            or not Trial.isSinglePlayer() or cal.used then return speak("SETTLED_PATCH_COPY_AND_IDLE_REQUIRED") end
        Trial:consoleCommand("probe")
        gp.position=nil;gp.previous=nil
        gp:consoleMark()
        if not gp.position or not gp.capture("beforeAbsolute") then return speak("SETTLED_PATCH_MARK_FAILED") end
        local ran,ok,msg=pcall(cal.startSettledPatch,confirmation,extraConfirmation)
        return speak(ran and msg or ("SETTLED_PATCH_EXCEPTION "..tostring(ok)))
    elseif action=="patchroundtrip" then
        local c=RealismExtensionsTerrainAbsoluteSetterCalibration
        if not c or type(c.runPatchRoundTrip)~="function" then
            return speak("PATCH_ROUNDTRIP_UNAVAILABLE")
        end
        local matched,why=c.runPatchRoundTrip(confirmation,extraConfirmation)
        return speak("PATCH ROUNDTRIP "..tostring(matched).." "..tostring(why)
            .."; QUIT DISPOSABLE COPY WITHOUT SAVING")
    elseif action=="absoluteroundtrip" then
        local c=RealismExtensionsTerrainAbsoluteSetterCalibration
        if c==nil or type(c.runRoundTrip)~="function" then
            return speak("ROUNDTRIP_UNAVAILABLE")
        end
        local matched,why=c.runRoundTrip(confirmation,extraConfirmation)
        return speak("ROUNDTRIP "..tostring(matched).." "..tostring(why)
            .."; QUIT DISPOSABLE COPY WITHOUT SAVING")
    elseif action=="absolutestagedown" or action=="absolutestageup" then
        local c=RealismExtensionsTerrainAbsoluteSetterCalibration
        if c==nil or type(c.runRoundTrip)~="function" then
            return speak("STAGED_RECOVERY_UNAVAILABLE")
        end
        local stage=action=="absolutestagedown" and "RECOVERY_DOWN" or "RECOVERY_UP"
        local matched,why=c.runRoundTrip(confirmation,extraConfirmation,stage)
        return speak(stage.." "..tostring(matched).." "..tostring(why)
            ..(matched and "; see explicit persistence option" or "; QUIT COPY WITHOUT SAVING"))
    elseif action=="absolutestep" then
        local c=RealismExtensionsTerrainAbsoluteSetterCalibration
        if c==nil or type(c.runOneStep)~="function" then
            return speak("ONE_QUANTUM_ACCEPTANCE_UNAVAILABLE")
        end
        -- Requires explicit candidate quantum in METERS and literal COPY.
        -- The numeric argument does not certify the map's heightScale.
        local matched,why=c.runOneStep(confirmation,extraConfirmation)
        return speak(matched and
            "ONE QUANTUM MATCHED IN THIS SESSION, NOT VERIFIED PERSISTENT. Check RE Absolute Cal lines for strict result and optional copied-save witness."
            or "ONE QUANTUM NOT CERTIFIED: "..tostring(why)
                ..". Do not save the disposable test.")
    elseif action=="absolutecheck" or action=="absolute" then
        local c=RealismExtensionsTerrainAbsoluteSetterCalibration
        if c==nil then return speak("ABSOLUTE_DIAGNOSTIC_UNAVAILABLE") end
        if action=="absolutecheck" then
            c.inspect()
            return speak("Absolute 3x3 research preflight checked, NO WRITE")
        end
        -- The older 1.5mm destructive diagnostic has been repeated twice
        -- and predictably rounded to ~3.891mm; it is not a useful
        -- release acceptance test. Keep its old source for regression
        -- harnesses, but DO NOT expose it as an interactive write action.
        return speak("LEGACY_SUB_QUANTUM_CALIBRATION_DISABLED. Use reTerrainTrial absoluteStep <quantum_m> COPY ONLY in a verified disposable singleplayer clone. No write.")
    elseif action=="lattice" then
        local c=RealismExtensionsTerrainMainHeightLatticeProbe
        if c==nil or type(c.consoleAtMarkedArea)~="function" then
            return speak("MAIN_LATTICE_OBSERVER_UNAVAILABLE")
        end
        local ok,result=c.consoleAtMarkedArea(confirmation)
        return speak(ok and "MAIN vertex lattice comparison completed (READ ONLY; quantum NOT VERIFIED). See RE Main Lattice lines"
            or "MAIN lattice probe refused: "..tostring(result))
    elseif action=="contact" then
        local c=RealismExtensionsTerrainWheelCollisionProbe
        if c==nil or type(c.consoleAtMarkedArea)~="function" then
            return speak("NATIVE_CONTACT_OBSERVER_UNAVAILABLE")
        end
        local ok,report=c.consoleAtMarkedArea()
        return speak(ok and "Wheel contact/MAIN comparison completed (READ ONLY). See RE CollisionProbe lines"
            or "Wheel contact probe refused: "..tostring(report))
    elseif action=="absolutepersist" or action=="absoluteverify" then
        local c=RealismExtensionsTerrainAbsoluteSetterCalibration
        if c==nil then return speak("ABSOLUTE_WITNESS_MODULE_UNAVAILABLE") end
        if action=="absolutepersist" then
            local ok=c.armPersistence(confirmation)
            return speak(ok and "Witness save explicitly ARMED for copied save only"
                or "Witness save REFUSED; no witness file will be written")
        end
        local ok,status=c.verifyReload()
        return speak("MAIN absolute witness reload comparison: "
            ..tostring(status).." (read-only)")
    elseif action=="cancel" or action=="observe" then
        local cal=RealismExtensionsTerrainAbsoluteSetterCalibration
        if cal and cal.abortSettledPatch then cal.abortSettledPatch("USER_CANCELLED") end
        if cal and cal.abortWorkedSettled then cal.abortWorkedSettled("USER_CANCELLED") end
        if Trial.pending then
            return speak("A native RE job is already in flight; cannot undo it. Further RE writes remain disarmed.")
        end
        Trial.armed=false
        Trial.reserved=nil
        Trial.armCenter=nil
        return speak("OBSERVE: native terrain writes from RE are blocked")
    elseif action=="arm" then
        Trial.stats.armRequests=Trial.stats.armRequests+1
        local q=RealismExtensionsTerrainNativeQueueProbe
        local sp=RealismExtensionsTerrainNativeSpatialProbe
        if not Trial.isSinglePlayer()
            or Trial.reserved~=nil or Trial.pending==true
            or RealismExtensionsTerrainRuntime==nil
            or RealismExtensionsTerrainRuntime.nativeDamageQuarantined==true
            or q==nil or q.owner==nil or q.enabled~=true
            or sp==nil or sp.owner==nil
            or type(sp.checkIntegrity)~="function"
            or sp.checkIntegrity()~=true
            or type(q.pollIntegrity)~="function"
            or q.pollIntegrity()~=true then
            Trial.stats.deniedArm=Trial.stats.deniedArm+1
            return speak("ARM REFUSED: need single-player server, healthy native journal, no native quarantine, idle trial and both intact queue/direct observers; run reTerrainTrial probe first.")
        end
        local journal=RealismExtensionsTerrainRuntime.geometryJournal
        if journal==nil or journal.unitM==nil
            or RealismExtensionsConfig.modules.TerrainCausalRecovery~=true then
            Trial.stats.deniedArm=Trial.stats.deniedArm+1
            return speak("ARM REFUSED: causal native journal unavailable")
        end
        local gp=RealismExtensionsTerrainGeometryProbe
        local mark=gp~=nil and gp.position or nil
        local snap=gp~=nil and gp.previous or nil
        if mark==nil or snap==nil or not finite(mark.x)
            or not finite(mark.z) or not finite(snap.x)
            or not finite(snap.z)
            or math.abs(mark.x-snap.x)>0.001
            or math.abs(mark.z-snap.z)>0.001 then
            Trial.stats.deniedArm=Trial.stats.deniedArm+1
            return speak("ARM REFUSED: run reGeoMark and reGeoSnap beforeOneShot at the chosen patch first; no native write permission granted.")
        end
        Trial.armCenter={x=mark.x,z=mark.z}
        Trial.armed=true
        return speak(string.format(
            "ONE-SHOT ARMED ONLY near x=%.3f z=%.3f (wheel center within %.2fm). One <=3mm, <=0.60m-radius LOWER, then auto-disarm. COPIED SAVE ONLY.",
            mark.x,mark.z,Trial.MAX_MARK_OFFSET_M))
    end
    return speak("Usage: reTerrainTrial [status|saveState|health [FULL|QUIET]|rebaseline BACKUP|persistDown <q_m> COPY|persistUp COPY|persistCheck|collisionMain [label]|collisionLag <q_m> COPY|collisionLagStatus|fineAuto|fineBegin|fineEnd|fineReplay COPY|fineRawRoundTrip COPY|finePatchPreview COPY|fineRestore COPY|fineReplayStatus|probe|arm|calibrate|absoluteCheck|absoluteStep <quantum_m> COPY|absoluteRoundTrip <quantum_m> COPY|absoluteStageDown <quantum_m> COPY|absoluteStageUp <quantum_m> COPY|projection|patchPlan <candidate_q_m> <max_added_gradient>|patchReconcile <candidate_q_m> <max_added_gradient>|workedCredit <candidate_q_m>|workedPlan <candidate_q_m> <max_gradient>|workedStart <quantum_m> COPY|workedStartFull <quantum_m> COPY|workedStartSettled <quantum_m> COPY|workedAuto <quantum_m> COPY|careerAuto <map_quantum_m> COPY (owned parcel, 30m from controlled vehicle)|careerFixture <map_quantum_m> COPY (synthetic local recovery only)|careerMulti <map_quantum_m> COPY (local multi-region research)|careerDeep <map_quantum_m> COPY (up to 5 supported steps per vertex)|careerPlaytest <map_quantum_m> COPY (continuous copied-save gameplay)|careerPlaytestStrong <map_quantum_m> COPY (stronger experimental MAIN)|careerStatus|validation|regionalAuto <map_quantum_m> COPY|regionalStatus|workedStatus|workedApply COPY|workedApplySettled COPY|patchRoundTrip <candidate_q_m> COPY|settledPatch <candidate_q_m> COPY|settledPatchStatus|absolutePersist COPY|absoluteVerify|contact|lattice [heightScale]|cancel]")
end

function Trial.installCommands()
    if Trial.commandsInstalled or not Trial.enabled()
        or type(addConsoleCommand)~="function" or g_server==nil then
        return false
    end
    addConsoleCommand("reTerrainTrial",
        "Protected RE terrain A/B test: observe, additive or isolated absolute diagnostic",
        "consoleCommand",Trial,"[status|saveState|health [FULL|QUIET]|rebaseline BACKUP|persistDown <q_m> COPY|persistUp COPY|persistCheck|collisionMain [label]|collisionLag <q_m> COPY|collisionLagStatus|fineAuto|fineBegin|fineEnd|fineReplay COPY|fineRawRoundTrip COPY|finePatchPreview COPY|fineRestore COPY|fineReplayStatus|probe|arm|calibrate|absoluteCheck|absoluteStep <quantum_m> COPY|absoluteRoundTrip <quantum_m> COPY|absoluteStageDown <quantum_m> COPY|absoluteStageUp <quantum_m> COPY|projection|patchPlan <candidate_q_m> <max_added_gradient>|patchReconcile <candidate_q_m> <max_added_gradient>|workedCredit <candidate_q_m>|workedPlan <candidate_q_m> <max_gradient>|workedStart <quantum_m> COPY|workedStartFull <quantum_m> COPY|workedStartSettled <quantum_m> COPY|workedAuto <quantum_m> COPY|careerAuto <map_quantum_m> COPY (owned parcel, 30m from controlled vehicle)|careerFixture <map_quantum_m> COPY (synthetic local recovery only)|careerMulti <map_quantum_m> COPY (local multi-region research)|careerDeep <map_quantum_m> COPY (up to 5 supported steps per vertex)|careerPlaytest <map_quantum_m> COPY (continuous copied-save gameplay)|careerPlaytestStrong <map_quantum_m> COPY (stronger experimental MAIN)|careerStatus|validation|regionalAuto <map_quantum_m> COPY|regionalStatus|workedStatus|workedApply COPY|workedApplySettled COPY|patchRoundTrip <candidate_q_m> COPY|settledPatch <candidate_q_m> COPY|settledPatchStatus|absolutePersist COPY|absoluteVerify|contact|lattice [heightScale]|cancel]")
    Trial.commandsInstalled=true
    return true
end

function Trial.uninstallCommands()
    if Trial.commandsInstalled and type(removeConsoleCommand)=="function" then
        removeConsoleCommand("reTerrainTrial")
    end
    Trial.commandsInstalled=false
    Trial.reset()
end
Trial.reset()
return Trial
