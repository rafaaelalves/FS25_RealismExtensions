RealismExtensionsCore = {
    providerRetryMs = 1000,
    providerElapsedMs = 1000,
    tireTrackProbeRetryMs = 1000,
    tireTrackProbeElapsedMs = 1000,
    terrainDiagElapsedMs = 0,
    terrainDiagPrevious = nil
}

local function getModules()
    return RealismExtensionsConfig ~= nil
        and RealismExtensionsConfig.modules or {}
end

local function tireTrackProbeEnabled()
    return getModules().NativeTireTrackProbe == true
end

local function visualTrackCaptureEnabled()
    return getModules().VisualTrackCapture == true
end

local function tireTrackAdapterNeeded()
    return tireTrackProbeEnabled() or visualTrackCaptureEnabled()
end

local function configureTireTrackAdapterProbe()
    if RealismExtensionsNativeTireTrackAdapter ~= nil
        and type(RealismExtensionsNativeTireTrackAdapter.setProbeEnabled) == "function" then
        RealismExtensionsNativeTireTrackAdapter.setProbeEnabled(
            tireTrackProbeEnabled()
        )
    end
end

function RealismExtensionsCore:tryDiscoverProvider()
    if RealismExtensionsState == nil then return false end

    local available = RealismExtensionsState.getProviderStatus()
    if available then return true end

    local ok, reason = RealismExtensionsState.discoverProvider()
    if ok then
        local _, _, info = RealismExtensionsState.getProviderStatus()
        local id = info ~= nil and info.id or "unknown"
        RealismExtensionsDiagnostics.info(
            "normalized state provider active: " .. tostring(id)
        )
        return true
    end

    RealismExtensionsDiagnostics.verbose(
        "normalized state provider unavailable: " .. tostring(reason)
    )
    return false
end

function RealismExtensionsCore:loadMap()
    self.providerElapsedMs = self.providerRetryMs
    self.tireTrackProbeElapsedMs = self.tireTrackProbeRetryMs
    self.terrainDiagElapsedMs = 0
    self.terrainHealthElapsedMs = 0
    self.terrainHealthSnapshot=nil
    self.terrainHealthLast=nil
    self.terrainHealthFull=false
    self.terrainCareerAdmissionFailed=false
    self.terrainFineDensityProbeAttempted=false
    if RealismExtensionsTerrainFineDensityObservation then RealismExtensionsTerrainFineDensityObservation.reset() end
    if RealismExtensionsTerrainFineDensityWitness then RealismExtensionsTerrainFineDensityWitness.reset() end
    if RealismExtensionsTerrainFineRegionalCapture then RealismExtensionsTerrainFineRegionalCapture.reset() end
    if RealismExtensionsTerrainFineDensityReplay then RealismExtensionsTerrainFineDensityReplay.reset() end
    if RealismExtensionsTerrainCareerMainAdmission then RealismExtensionsTerrainCareerMainAdmission.reset() end
    self.terrainDiagPrevious = nil
    self.nativeSpatialProbeElapsedMs = 1000
    self.geometryJournalExpectedFromHistory=false
    self.terrainSaveLoadState=nil
    self.terrainSaveNoticeElapsedMs=0
    if RealismExtensionsTerrainPersistence then
        RealismExtensionsTerrainPersistence.resetSaveSession()
    end

    if RealismExtensionsTerrainRecovery ~= nil
        and type(RealismExtensionsTerrainRecovery.resetRuntimeState) == "function" then
        RealismExtensionsTerrainRecovery.resetRuntimeState()
    end

    self:tryDiscoverProvider()

    if RealismExtensionsTerrainGeometryProbe ~= nil
        and type(RealismExtensionsTerrainGeometryProbe.installCommands)
            == "function" then
        RealismExtensionsTerrainGeometryProbe.installCommands()
    end
    if RealismExtensionsTerrainControlledWriteTrial~=nil then
        RealismExtensionsTerrainControlledWriteTrial.reset()
        RealismExtensionsTerrainControlledWriteTrial.installCommands()
        if RealismExtensionsTerrainControlledWriteTrial.enabled() then
            RealismExtensionsDiagnostics.info(
                "TerrainTrial | OBSERVE_ONLY active; RE native writes blocked. Use console reTerrainTrial probe then reTerrainTrial arm on COPIED save.")
        end
    end

    configureTireTrackAdapterProbe()
    if tireTrackAdapterNeeded()
        and RealismExtensionsNativeTireTrackAdapter ~= nil then
        local ok, reason = RealismExtensionsNativeTireTrackAdapter.installFromMission()
        if ok then
            RealismExtensionsDiagnostics.info(
                "native TireTrack adapter active; probe="
                .. tostring(tireTrackProbeEnabled())
                .. " capture=" .. tostring(visualTrackCaptureEnabled())
            )
        else
            RealismExtensionsDiagnostics.verbose(
                "native TireTrack adapter pending: " .. tostring(reason)
            )
        end
    end

    if RealismExtensionsTerrainRuntime ~= nil then
        RealismExtensionsTerrainRuntime.initialize()
    end

    local tdEnabled = RealismExtensionsConfig ~= nil
        and RealismExtensionsConfig.modules ~= nil
        and RealismExtensionsConfig.modules.TerrainDeformation == true

    if tdEnabled then
        local cfg=RealismExtensionsConfig.modules or {}
        RealismExtensionsDiagnostics.info(string.format(
            "TerrainMode | journalRequested=%s causalRequested=%s legacyTARGET=%s",
            tostring(cfg.TerrainGeometryJournal == true),
            tostring(cfg.TerrainCausalRecovery == true),
            tostring(cfg.TerrainCausalRecovery ~= true)
        ))
    end

    if tdEnabled
        and g_server ~= nil
        and RealismExtensionsTerrainPersistence ~= nil
        and RealismExtensionsTerrainRuntime ~= nil
        and RealismExtensionsTerrainRuntime.history ~= nil then
        local info=g_currentMission and g_currentMission.missionInfo
        local a=RealismExtensionsTerrainPersistence.assessSaveState(info)
        self.terrainSaveLoadState=a
        local bound,bindReason=RealismExtensionsTerrainPersistence.beginSaveSession(info,a)
        if not bound then RealismExtensionsDiagnostics.warn("TerrainSaveSource | "..tostring(bindReason)) end
        local message="TerrainSaveLoad | "..a.state.." reason="..tostring(a.reason)
            .." history="..tostring(a.historyPresent).." geometry="..tostring(a.geometryPresent)
            .."; "..a.message
        if a.restrictAutomatic then
            RealismExtensionsDiagnostics.warn(message)
            -- Current research SHADOW profile is already non-writing.
            -- Preserve its explicit disposable experiments. In other
            -- profiles inhibit the normal native writer for this mission;
            -- do not invent old ownership or force a terrain reset.
            if RealismExtensionsConfig.modules.TerrainPermanentActuator~="SHADOW" then
                RealismExtensionsTerrainRuntime.nativeDamageQuarantined=true
            end
        else RealismExtensionsDiagnostics.info(message) end
        local ok,detail,geometryExpected=RealismExtensionsTerrainPersistence.load(
            g_currentMission ~= nil and g_currentMission.missionInfo or nil,
            RealismExtensionsTerrainRuntime.history
        )
        self.geometryJournalExpectedFromHistory=geometryExpected==true
        if ok then
            RealismExtensionsDiagnostics.info(
                "restored terrain history cells=" .. tostring(detail)
            )
        elseif detail ~= "no persisted terrain history" then
            RealismExtensionsTerrainPersistence.noteLoadFailure(detail)
            RealismExtensionsDiagnostics.verbose(
                "terrain history not restored: " .. tostring(detail)
            )
        end
    end

    self.geometryJournalLoadAttempted = false
    if tdEnabled and g_server ~= nil
        and RealismExtensionsTerrainPersistence ~= nil
        and RealismExtensionsTerrainRuntime ~= nil
        and RealismExtensionsTerrainRuntime.geometryJournal ~= nil then
        self.geometryJournalLoadAttempted = true
        local ok, restored, invalid = RealismExtensionsTerrainPersistence.loadGeometryJournal(
            g_currentMission ~= nil and g_currentMission.missionInfo or nil,
            RealismExtensionsTerrainRuntime.geometryJournal,
            self.geometryJournalExpectedFromHistory
        )
        if ok then
            RealismExtensionsDiagnostics.info(string.format(
                "restored native geometry journal cells=%d rejected=%d legacyOwnershipRevoked=%d loadDriftOwnershipRevoked=%d",
                restored or 0,invalid or 0,
                RealismExtensionsTerrainRuntime.geometryJournal.stats.legacyProvenanceDowngraded or 0,
                RealismExtensionsTerrainRuntime.geometryJournal.stats.reloadOwnershipDriftDowngraded or 0
            ))
        elseif RealismExtensionsTerrainRuntime.geometryJournal.quarantined then
            RealismExtensionsTerrainPersistence.noteLoadFailure(restored)
            RealismExtensionsDiagnostics.warn(
                "Terrain MAIN journal QUARANTINED on load: "
                ..tostring(restored)
                .."; native recovery and new RE MAIN writes denied"
            )
        elseif restored ~= "no persisted geometry journal" then
            RealismExtensionsTerrainPersistence.noteLoadFailure(restored)
            RealismExtensionsDiagnostics.verbose(
                "geometry journal not restored: "..tostring(restored)
            )
        end
    end

    if RealismExtensionsTerrainCausalRecovery ~= nil then
        RealismExtensionsTerrainCausalRecovery.reset()
    end

    if RealismExtensionsTerrainMaintenance ~= nil
        and type(RealismExtensionsTerrainMaintenance.initialize) == "function" then
        RealismExtensionsTerrainMaintenance.initialize()
    end
    if RealismExtensionsTerrainCausalMaintenance ~= nil
        and type(RealismExtensionsTerrainCausalMaintenance.initialize)
            == "function" then
        RealismExtensionsTerrainCausalMaintenance.initialize()
    end

    RealismExtensionsDiagnostics.info(
        "v" .. tostring(RealismExtensionsConfig.version)
        .. " profile=TERRAIN_TEST_COPY_ONLY loaded; TerrainDeformation="
        .. tostring(tdEnabled and "ENABLED" or "disabled")
    )

    local build = RealismExtensionsBuildInfo or {}
    RealismExtensionsDiagnostics.info(string.format(
        "BuildIdentity | branch=%s commit=%s run=%s builtAt=%s",
        tostring(build.branch or "unknown"),
        tostring(build.commit or "unknown"),
        tostring(build.runId or "unknown"),
        tostring(build.builtAtUtc or "unknown")
    ))
end

function RealismExtensionsCore:update(dt)
    local fineWitness=RealismExtensionsTerrainFineDensityWitness
    if fineWitness and fineWitness.active and fineWitness.active.rayStart then
        if not pcall(fineWitness.updateRayDiagnostics) then
            fineWitness.active.rayStart=nil
            print("RE FineWitness | RAY_STOP reason=DIAGNOSTIC_EXCEPTION NO_NATIVE_WRITE")
        end
    end
    local replay=RealismExtensionsTerrainFineDensityReplay
    if replay and replay.active() then
        local ok=pcall(replay.update)
        if not ok then replay.abort("UPDATE_EXCEPTION") end
    end
    local cal=RealismExtensionsTerrainAbsoluteSetterCalibration
    if cal and cal.updateSettledPatch then cal.updateSettledPatch() end
    local regional=RealismExtensionsTerrainRegionalSession
    if regional then regional.update() end
    if cal and cal.updateWorkedSettled then cal.updateWorkedSettled() end
    local ray=RealismExtensionsTerrainWheelCollisionProbe
    if ray and ray.updateLag then ray.updateLag() end
    if ray and ray.updateFine then ray.updateFine() end
    local fineRegional=RealismExtensionsTerrainFineRegionalCapture
    if fineRegional and fineRegional.active then
        local ok=pcall(fineRegional.update)
        if not ok then fineRegional.reset() end
    end
    local density=RealismExtensionsTerrainFineDensityObservation
    if density and density.active then
        local ok=pcall(density.update)
        if not ok then density.stop("OBSERVATION_EXCEPTION") end
    end
    local a=self.terrainSaveLoadState
    if a and a.noticeKey and not a.noticeAttempted and g_client~=nil then
        self.terrainSaveNoticeElapsedMs=(self.terrainSaveNoticeElapsedMs or 0)
            +math.max(0,tonumber(dt) or 0)
        if self.terrainSaveNoticeElapsedMs>=3000 then
            RealismExtensionsTerrainPersistence.presentLoadNotice(a,g_currentMission,g_i18n)
        end
    end
    -- Some saves create the server/console after loadMap. Install once when
    -- actually available, otherwise the protected trial would be unusable.
    if RealismExtensionsTerrainControlledWriteTrial~=nil
        and RealismExtensionsTerrainControlledWriteTrial.enabled()
        and RealismExtensionsTerrainControlledWriteTrial.commandsInstalled~=true
        and g_server~=nil then
        RealismExtensionsTerrainControlledWriteTrial.installCommands()
    end
    -- Optional native queue submission observation: an off-by-default
    -- pass-through diagnostic, NOT a global terrain writer or mutex.
    if RealismExtensionsConfig ~= nil
        and RealismExtensionsConfig.modules ~= nil
        and RealismExtensionsConfig.modules.TerrainQueueSubmissionProbe == true
        and RealismExtensionsTerrainNativeQueueProbe ~= nil
        and RealismExtensionsTerrainNativeQueueProbe.owner == nil then
        local queue=g_terrainDeformationQueue or
            (g_currentMission ~= nil and g_currentMission.terrainDeformationQueue)
        if queue~=nil then
            RealismExtensionsTerrainNativeQueueProbe.install(queue)
        end
    end

    if RealismExtensionsConfig ~= nil
        and RealismExtensionsConfig.modules ~= nil
        and RealismExtensionsConfig.modules.TerrainQueueSubmissionProbe == true
        and RealismExtensionsTerrainNativeSpatialProbe ~= nil
        and RealismExtensionsTerrainNativeSpatialProbe.owner == nil then
        -- GIANTS may expose TerrainDeformation after loadMap; throttle the
        -- capability check to 1Hz, never patch 60 times per second.
        self.nativeSpatialProbeElapsedMs =
            (self.nativeSpatialProbeElapsedMs or 1000)
            + math.max(tonumber(dt) or 0,0)
        if self.nativeSpatialProbeElapsedMs>=1000 then
            self.nativeSpatialProbeElapsedMs=0
            RealismExtensionsTerrainNativeSpatialProbe.install(
                TerrainDeformation)
        end
    end

    if RealismExtensionsState ~= nil then
        local available = RealismExtensionsState.getProviderStatus()
        if not available then
            self.providerElapsedMs = self.providerElapsedMs
                + math.max(tonumber(dt) or 0, 0)

            if self.providerElapsedMs >= self.providerRetryMs then
                self.providerElapsedMs = 0
                self:tryDiscoverProvider()
            end
        end
    end

    configureTireTrackAdapterProbe()

    if tireTrackAdapterNeeded()
        and RealismExtensionsNativeTireTrackAdapter ~= nil
        and RealismExtensionsNativeTireTrackAdapter.installed ~= true then
        self.tireTrackProbeElapsedMs = (self.tireTrackProbeElapsedMs or 0)
            + math.max(tonumber(dt) or 0, 0)
        if self.tireTrackProbeElapsedMs >= self.tireTrackProbeRetryMs then
            self.tireTrackProbeElapsedMs = 0
            RealismExtensionsNativeTireTrackAdapter.installFromMission()
        end
    elseif not tireTrackAdapterNeeded()
        and RealismExtensionsNativeTireTrackAdapter ~= nil
        and RealismExtensionsNativeTireTrackAdapter.installed == true then
        if RealismExtensionsVisualTrackRuntime ~= nil then
            RealismExtensionsVisualTrackRuntime.shutdown()
        end
        RealismExtensionsNativeTireTrackAdapter.uninstall()
    end

    if visualTrackCaptureEnabled()
        and RealismExtensionsVisualTrackRuntime ~= nil
        and RealismExtensionsVisualTrackRuntime.active ~= true
        and RealismExtensionsNativeTireTrackAdapter ~= nil
        and RealismExtensionsNativeTireTrackAdapter.installed == true then
        local ok, reason = RealismExtensionsVisualTrackRuntime.initialize(
            RealismExtensionsNativeTireTrackAdapter
        )
        if not ok then
            RealismExtensionsDiagnostics.verbose(
                "visual track capture pending: " .. tostring(reason)
            )
        end
    elseif not visualTrackCaptureEnabled()
        and RealismExtensionsVisualTrackRuntime ~= nil
        and RealismExtensionsVisualTrackRuntime.active == true then
        RealismExtensionsVisualTrackRuntime.shutdown()
    end

    if RealismExtensionsConfig ~= nil
        and RealismExtensionsConfig.modules ~= nil
        and RealismExtensionsConfig.modules.TerrainDeformation == true
        and RealismExtensionsTerrainRuntime ~= nil then
        -- loadMap is earlier than native terrainRootNode creation in some saves.
        -- Once the mission node exists, attach and load the journal precisely
        -- once, before any new wheel rut or tillage operation can use it.
        if self.geometryJournalLoadAttempted ~= true
            and g_server ~= nil
            and RealismExtensionsTerrainRuntime.tryInitializeGeometryJournal ~= nil
            and RealismExtensionsTerrainRuntime.tryInitializeGeometryJournal() then
            self.geometryJournalLoadAttempted = true
            local jp=RealismExtensionsTerrainPersistence
            if jp ~= nil then
                local ok, restored, rejected = jp.loadGeometryJournal(
                    g_currentMission ~= nil and g_currentMission.missionInfo or nil,
                    RealismExtensionsTerrainRuntime.geometryJournal,
                    self.geometryJournalExpectedFromHistory
                )
                if ok then
                    RealismExtensionsDiagnostics.info(string.format(
                        "native journal ready; restored=%d rejected=%d legacyOwnershipRevoked=%d loadDriftOwnershipRevoked=%d",
                        restored or 0,rejected or 0,
                        RealismExtensionsTerrainRuntime.geometryJournal.stats.legacyProvenanceDowngraded or 0,
                        RealismExtensionsTerrainRuntime.geometryJournal.stats.reloadOwnershipDriftDowngraded or 0
                    ))
                elseif RealismExtensionsTerrainRuntime.geometryJournal.quarantined then
                    jp.noteLoadFailure(restored)
                    RealismExtensionsDiagnostics.warn(
                        "Terrain MAIN journal QUARANTINED after deferred load: "
                        ..tostring(restored)
                        .."; native recovery and new RE MAIN writes denied"
                    )
                else
                    if restored~="no persisted geometry journal" then jp.noteLoadFailure(restored) end
                    RealismExtensionsDiagnostics.info(
                        "native journal ready; no trusted sidecar: "..tostring(restored)
                    )
                end
            end
        end
        -- One read-only capability report in normal gameplay after the
        -- native journal becomes available; never arm a trial or write.
        local fineDensity=RealismExtensionsTerrainFineDensityProbe
        if RealismExtensionsConfig.modules.TerrainFineDensityResearch==true
            and not self.terrainFineDensityProbeAttempted and self.geometryJournalLoadAttempted==true
            and g_server~=nil and g_currentMission~=nil and g_terrainNode~=nil and g_terrainNode~=0
            and fineDensity~=nil then
            self.terrainFineDensityProbeAttempted=true
            local ok,detail,reader=pcall(fineDensity.inspect,g_currentMission,g_terrainNode)
            RealismExtensionsDiagnostics.info(ok and detail or "TerrainFineDensity | state=UNSUPPORTED reason=PROBE_EXCEPTION readOnly=true")
            local density=RealismExtensionsTerrainFineDensityObservation
            if ok and reader then
                local witness=RealismExtensionsTerrainFineDensityWitness
                if witness and witness.start(reader) then
                    local loaded,why=pcall(witness.load,g_currentMission.missionInfo)
                    if not loaded then RealismExtensionsDiagnostics.warn("Fine witness readback unavailable: "..tostring(why)) end
                end
                local fineRegional=RealismExtensionsTerrainFineRegionalCapture
                if fineRegional and fineRegional.start(reader) then
                    local loaded,why=pcall(fineRegional.load,g_currentMission.missionInfo)
                    if not loaded then RealismExtensionsDiagnostics.warn("Fine regional load unavailable: "..tostring(why)) end
                end
                if density then density.start(reader) end
            end
        end
        if RealismExtensionsTerrainCausalRecovery ~= nil
            and type(RealismExtensionsTerrainCausalRecovery.update) == "function" then
            RealismExtensionsTerrainCausalRecovery.update(dt)
        end
        if RealismExtensionsTerrainRecovery ~= nil
            and type(RealismExtensionsTerrainRecovery.update) == "function" then
            RealismExtensionsTerrainRecovery.update(dt)
        end

        if RealismExtensionsTerrainMaintenance ~= nil
            and type(RealismExtensionsTerrainMaintenance.update) == "function" then
            RealismExtensionsTerrainMaintenance.update(dt)
        end

        local brushes, jobs = RealismExtensionsTerrainRuntime.flush()
        local career=RealismExtensionsTerrainCareerMainAdmission
        if career and not self.terrainCareerAdmissionFailed then
            local ok,why=pcall(career.update,RealismExtensionsTerrainRuntime,self.geometryJournalLoadAttempted==true)
            if not ok then
                self.terrainCareerAdmissionFailed=true
                career.reset()
                RealismExtensionsDiagnostics.warn("TerrainCareerAdmission | disabled for this mission: "..tostring(why))
            end
        end

        -- Capture detailed diagnostic lines but emit only a changed compact
        -- summary by default. Full snapshot available via terrain trial health.
        self.terrainHealthElapsedMs=(self.terrainHealthElapsedMs or 0)
            +math.max(0,tonumber(dt) or 0)
        if self.terrainHealthElapsedMs>=60000 then
            self.terrainHealthElapsedMs=0
            local lines={}
            local function capture(message) lines[#lines+1]=message end
            local fineRegional=RealismExtensionsTerrainFineRegionalCapture
            if fineRegional and fineRegional.active then capture("FineRegional | OBSERVATION_ONLY "..fineRegional.summary()) end
            local runtime=RealismExtensionsTerrainRuntime
            local journal=runtime.geometryJournal
            local d=runtime.stats or {}
            local js=journal~=nil and journal.stats or {}
            local cs=RealismExtensionsTerrainCausalRecovery ~= nil
                and RealismExtensionsTerrainCausalRecovery.getDiagnostics ~= nil
                and RealismExtensionsTerrainCausalRecovery.getDiagnostics() or {}
            local ws=runtime.writer~=nil and runtime.writer.stats or {}
            capture(string.format(
                "TerrainHealth | causal=%s journalReady=%s unit=%s pending=%d journalJobs=%d lowered=%d noEffect=%d wheelAccepted=%d wheelDeferred=%d wheelConfirmed=%d nativeActualMaxSum=%.4fm nativeRequestedSum=%.4fm nativeAmplified=%d nativeOwnershipRejected=%d trustedVerticesRevoked=%d frozenContexts=%d nativeGuard=%d cap=%d oldHollow=%d untrusted=%d recoveryCandidates=%d queued=%d callback=%d improved=%d closed=%d gained=%.4fm maxGain=%.4fm maxDeficit=%.4fm missingBaselineVisits=%d untrustedVisits=%d byTool=%d/%d/%d/%d unchanged=%d unsafe=%d collateral=%d failed=%d nativeTargetBrushes=%d nativeFailure=%d isolatedNativePending=%s nativeJobs=%d/%d isolatedPendingSkips=%d",
                tostring(RealismExtensionsConfig.modules.TerrainCausalRecovery==true),
                tostring(journal~=nil and journal.unitM~=nil),
                journal~=nil and tostring(journal.unitM) or "-",
                journal~=nil and (journal.pendingCount or 0) or 0,
                js.started or 0,js.loweredVertices or 0,js.noEffect or 0,
                d.brushesAccepted or 0,d.geometryJournalDeferred or 0,
                d.geometryJournalConfirmed or 0,
                d.nativeMeasuredLowerMaxSumM or 0,
                d.nativeMeasuredRequestedSumM or 0,
                d.nativeMeasuredExcessEvents or 0,
                js.anomalousCompletedFootprints or 0,
                js.anomalousOwnershipInvalidated or 0,
                d.freezeContextSamples or 0,
                d.nativeRutGuardBlocked or 0,d.nativeRutGuardCap or 0,
                d.nativeRutGuardOldHollow or 0,d.nativeRutGuardUntrusted or 0,
                cs.considered or 0,cs.pending or 0,cs.completed or 0,
                cs.improved or 0,cs.physicallyClosed or 0,
                cs.gainSumM or 0,cs.maxGainM or 0,cs.maxBeforeDeficitM or 0,
                cs.noBaselineVisits or 0,cs.untrustedVisits or 0,
                cs.toolPLOW or 0,cs.toolSUBSOILER or 0,
                cs.toolCULTIVATOR or 0,cs.toolOTHER or 0,
                cs.unchanged or 0,cs.unsafe or 0,
                cs.collateral or 0,cs.failed or 0,
                ws.recoveryTargetBrushes or 0,ws.failedJobs or 0,
                tostring(runtime.writer~=nil
                    and runtime.writer.nativeCausalPending==true),
                ws.causalNativeStarted or 0,ws.causalNativeFinished or 0,
                ws.causalNativePendingSkips or 0
            ))
            if runtime.absoluteShadow~=nil
                and type(runtime.absoluteShadow.summary)=="function" then
                capture(
                    runtime.absoluteShadow:summary())
                if RealismExtensionsConfig.modules.TerrainPermanentActuator=="SHADOW"
                    and type(runtime.absoluteShadow.regionalSummary)=="function" then
                    local tracker=RealismExtensionsTerrainPassTracker
                    local passes=tracker and type(tracker.getDiagnostics)=="function"
                        and tracker.getDiagnostics() or nil
                    -- The explicitly armed selector owns queue consumption while
                    -- searching; health telemetry must not steal its samples.
                    if career and career.current then
                        local state=career.current
                        capture(career.summary(state))
                        if state.lastReport then
                            capture(runtime.absoluteShadow:regionalSummary(journal,passes,state.lastReport))
                        end
                        local preflight=RealismExtensionsTerrainRegionalPreflight
                        if preflight and state.lastPreflight then capture(preflight.summary(state.lastPreflight)) end
                    elseif not (regional and regional.isSearching()) then
                        local region=runtime.absoluteShadow:regionalReport(journal,passes)
                        capture(runtime.absoluteShadow:regionalSummary(journal,passes,region))
                    end
                    if tracker and type(tracker.admissionSummary)=="function" then
                        capture(tracker.admissionSummary())
                    end
                end
            end
            if RealismExtensionsConfig.modules.TerrainPermanentActuator=="SHADOW"
                and RealismExtensionsTerrainWorkedPatchShadow~=nil then
                capture(
                    RealismExtensionsTerrainWorkedPatchShadow.summary())
            end
            if RealismExtensionsTerrainControlledWriteTrial~=nil
                and RealismExtensionsTerrainControlledWriteTrial.enabled() then
                local t=RealismExtensionsTerrainControlledWriteTrial
                capture(string.format(
                    "TerrainTrialHealth | mode=%s pending=%s approved=%d rejected=%d completed=%d readOnlyWheelSkips=%d",
                    t.armed and "ARMED" or "OBSERVE",
                    tostring(t.pending),
                    t.stats.nativeApproved or 0,
                    t.stats.nativeRejected or 0,
                    t.stats.callbackOutcomes or 0,
                    d.trialReadOnlyWheelSamples or 0
                ))
            end
            if RealismExtensionsConfig.modules.TerrainQueueSubmissionProbe == true
                and RealismExtensionsTerrainNativeQueueProbe ~= nil then
                capture(
                    RealismExtensionsTerrainNativeQueueProbe.formatSnapshot()
                )
                if RealismExtensionsTerrainNativeSpatialProbe~=nil then
                    capture(
                        RealismExtensionsTerrainNativeSpatialProbe.formatSnapshot()
                    )
                end
            end
            if RealismExtensionsConfig.modules.NativeWheelDisplacementObservation==true
                and RealismExtensionsTerrainNativeWheelBridge~=nil then
                local n=RealismExtensionsTerrainNativeWheelBridge.stats or {}
                capture(string.format(
                    "TerrainNativeWheel | passive=true samples=%d distinct=%d ready=%d baseline=%d nonDefault=%d zero=%d changes=%d scaleMin=%s scaleMax=%s foreignMin=%s foreignMax=%s shapeMissing=%d setterMissing=%d noNode=%d unsupported=%d disallowed=%d clients=%d (nativeWheelDisplacementNotMainHeightmap=true)",
                    n.samples or 0,n.distinctWheels or 0,n.ready or 0,
                    n.baseScale or 0,n.nonDefaultScale or 0,n.zeroScale or 0,
                    n.scaleChanges or 0,
                    n.minScale~=nil and string.format("%.3f",n.minScale) or "-",
                    n.maxScale~=nil and string.format("%.3f",n.maxScale) or "-",
                    n.nonDefaultMinScale~=nil and string.format("%.3f",n.nonDefaultMinScale) or "-",
                    n.nonDefaultMaxScale~=nil and string.format("%.3f",n.nonDefaultMaxScale) or "-",
                    n.noNativeShape or 0,n.nativeSetterMissing or 0,
                    n.wheelNodeMissing or 0,n.sinkUnsupported or 0,
                    n.disabledByWheel or 0,n.notServer or 0
                ))
            end
            if RealismExtensionsTerrainCausalMaintenance~=nil
                and RealismExtensionsConfig.modules.TerrainCausalMaintenance==true then
                local m=RealismExtensionsTerrainCausalMaintenance.getDiagnostics()
                capture(string.format(
                    "TerrainWorldMaintenance | periods=%d scanned=%d neighborEligible=%d municipalEligible=%d neighborQueued=%d municipalQueued=%d boundaryRejected=%d surfaceRejected=%d noTrustedNative=%d queueRejected=%d",
                    m.periods or 0,m.scanned or 0,
                    m.eligibleNeighbor or 0,m.eligibleMunicipal or 0,
                    m.queuedNeighbor or 0,m.queuedMunicipal or 0,
                    m.boundaryRejected or 0,m.surfaceRejected or 0,
                    m.notTrusted or 0,m.queueRejected or 0
                ))
            end
            self.terrainHealthSnapshot=lines
            local cfg=RealismExtensionsConfig.diagnostics or {}
            local shadow=runtime.absoluteShadow and runtime.absoluteShadow.stats or {}
            local tracker=RealismExtensionsTerrainPassTracker
            local passes=tracker and tracker.getDiagnostics and tracker.getDiagnostics() or {}
            local summary=string.format("TerrainStatus | journal=%s frozenSamples=%d modelGrowth=%d fine=%d unknown=%d broadSamples=%d instantCoverage=%.3f sweptCoverage=%.3f sweepTiles=%d work=%d passes=%d/%d nativeLowered=%d nativeRecovered=%d mainSettledDown=%d legacyRecovered=%d fixtureDown=%d fixtureUp=%d sweepDivisions=%d sweepCapacity=%d",
                journal and (journal.quarantined and "QUARANTINED" or "READY") or "UNAVAILABLE",
                d.freezeContextSamples or 0,shadow.sourceIncreases or 0,
                shadow.mainFineOnly or 0,shadow.mainGeometryUnknown or 0,
                shadow.mainResearchCandidates or 0,shadow.maxMainCellCoverage01 or 0,
                shadow.maxSweptCoverage01 or 0,runtime.absoluteShadow and runtime.absoluteShadow.sweepTileCount or 0,
                shadow.workedAreas or 0,passes.passCompleted or 0,passes.passStarted or 0,
                js.loweredVertices or 0,js.mainSettledUpSteps or 0,js.mainSettledDownSteps or 0,
                 cs.improved or 0,js.mainFixtureDownSteps or 0,js.mainFixtureUpSteps or 0,
                 runtime.absoluteShadow and runtime.absoluteShadow.sweepDivisions or 0,shadow.sweepTileCapacity or 0)
            if cfg.verbose==true or cfg.profile=="development" or self.terrainHealthFull==true then
                for _,line in ipairs(lines) do RealismExtensionsDiagnostics.info(line) end
            elseif cfg.profile~="minimal" and summary~=self.terrainHealthLast then
                RealismExtensionsDiagnostics.info(summary)
            end
            self.terrainHealthLast=summary

        end

        if RealismExtensionsConfig.diagnostics ~= nil
            and RealismExtensionsConfig.diagnostics.verbose == true then
            self.terrainDiagElapsedMs = (self.terrainDiagElapsedMs or 0)
                + math.max(tonumber(dt) or 0, 0)

            local diagConfig = RealismExtensionsConfig.diagnostics or {}
            local diagWindowMs = math.max(1000, tonumber(diagConfig.windowMs) or 5000)
            if self.terrainDiagElapsedMs >= diagWindowMs then
                self.terrainDiagElapsedMs = 0
                local runtime = RealismExtensionsTerrainRuntime
                local writer = runtime.writer
                local history = runtime.history
                local writerStats = writer ~= nil and writer.stats or {}
                local d = runtime.getDiagnostics ~= nil
                    and runtime.getDiagnostics() or {}
                local r = RealismExtensionsTerrainRecovery ~= nil
                    and RealismExtensionsTerrainRecovery.getDiagnostics() or {}
                local telemetry = RealismExtensionsTerrainTelemetry
                local window, nextSnapshot = {}, nil
                if telemetry ~= nil then
                    window, nextSnapshot = telemetry.buildWindow(
                        self.terrainDiagPrevious, r, d
                    )
                end

                if RealismExtensionsTerrainRecovery ~= nil then
                    -- Summarize actual completed physical tillage passes only
                    -- when the completion counter changes (not each tick).
                    local previousCompleted = self.terrainDiagPrevious ~= nil
                        and self.terrainDiagPrevious.passCompleted or 0
                    local last = r.passLast
                    if last ~= nil
                        and (r.passCompleted or 0) > previousCompleted then
                        RealismExtensionsDiagnostics.verbose(string.format(
                            "TerrainPass | started=%d completed=%d active=%d lastId=%d op=%s profile=%s end=%s calls=%d changed=%d repeat=%d distance=%.2fm duration=%.2fs speed=%.2f/%.2f/%.2fkph causalCells=%d%s",
                            r.passStarted or 0, r.passCompleted or 0,
                            r.passActive or 0,
                            last.passId or 0,
                            tostring(last.operationKind),
                            tostring(last.toolProfileId),
                            tostring(last.reason),
                            last.callbacks or 0,
                            last.changedCallbacks or 0,
                            last.repeatCallbacks or 0,
                            last.distanceM or 0,
                            (last.durationMs or 0) / 1000,
                            last.minSpeedKph or 0,
                            last.meanSpeedKph or 0,
                            last.maxSpeedKph or 0,
                            last.uniqueCausalCells or 0,
                            last.cellsCapped and " CAPPED" or ""
                        ))
                    end
                    RealismExtensionsDiagnostics.verbose(string.format(
                        "TerrainRecovery v32R7 | calls=%d worked=%d intentCells=%d intentPoints=%d intentEmpty=%d intentMaxRut=%.3fm staleDeferred=%d stampSkips=%d enqueued=%d rejected=%d callbacks=%d roughness=%d improved=%d worsened=%d neutral=%d improve=%.4fm worsen=%.4fm centerUp=%d centerDown=%d historyRecoveredCells=%d historyRecoveredDepth=%.3fm deferredCreated=%d deferredApplied=%d deferredBlocked=%d deferredExpired=%d deferredSuperseded=%d deferredRejected=%d deferredQueued=%d deferredPeak=%d protectedMarks=%d workAreas=%d width=%.2f..%.2fm depth=%.2f..%.2fm machineSmoothJobs=%d machineSmoothBrushes=%d activeMarks=%d activeQueries=%d activeHits=%d physical=%d changed=%d repeat=%d areaPositive=%d preMarks=%d changedArea=%.0f processedArea=%.0f repeatArea=%.0f",
                        r.workAreaCalls or 0,
                        r.workedAreaCalls or 0,
                        r.intentCandidateCells or 0,
                        r.intentPoints or 0,
                        r.intentEmptyWorkAreas or 0,
                        r.intentMaxRutM or 0,
                        r.intentDeferredGone or 0,
                        r.stampSkips or 0,
                        r.brushesEnqueued or 0,
                        r.brushesRejected or 0,
                        r.callbacks or 0,
                        r.roughnessVerified or 0,
                        r.roughnessImproved or 0,
                        r.roughnessWorsened or 0,
                        r.roughnessNeutral or 0,
                        r.roughnessImprovementM or 0,
                        r.roughnessWorseningM or 0,
                        r.centerRaised or 0,
                        r.centerLowered or 0,
                        r.historyRecoveredCells or 0,
                        r.historyRecoveredDepthM or 0,
                        r.deferredCreated or 0,
                        r.deferredApplied or 0,
                        r.deferredStillBlocked or 0,
                        r.deferredExpired or 0,
                        r.deferredSuperseded or 0,
                        r.deferredRejected or 0,
                        r.deferredCount or 0,
                        r.deferredQueuePeak or 0,
                        r.protectedCellsMarked or 0,
                        r.workAreaGeometrySamples or 0,
                        r.minWorkAreaWidthM or 0,
                        r.maxWorkAreaWidthM or 0,
                        r.minWorkAreaDepthM or 0,
                        r.maxWorkAreaDepthM or 0,
                        writerStats.recoveryMachineSmoothJobs or 0,
                        writerStats.recoveryMachineSmoothBrushes or 0,
                        r.activeCombinationMarks or 0,
                        r.activeCombinationQueries or 0,
                        r.activeCombinationHits or 0,
                        r.physicalWorkAreaCalls or 0,
                        r.changedWorkAreaCalls or 0,
                        r.repeatWorkAreaCalls or 0,
                        r.areaPositiveCalls or 0,
                        r.preSuperActiveMarks or 0,
                        r.changedAreaUnits or 0,
                        r.processedAreaUnits or 0,
                        r.repeatAreaUnits or 0
                    ))

                    RealismExtensionsDiagnostics.verbose(string.format(
                        "TerrainRecoveryGeometry | relief=%d improved=%d worsened=%d neutral=%d improve=%.4fm worsen=%.4fm maxBefore=%.4fm maxAfter=%.4fm centerDeficit=%d improved=%d worsened=%d neutral=%d reduce=%.4fm worsen=%.4fm maxBefore=%.4fm maxAfter=%.4fm convergence=%d/%d complete=%d stalled=%d expired=%d deferredChecks=%d deferredCoalesced=%d deferredDropped=%d",
                        r.reliefVerified or 0,
                        r.reliefImproved or 0,
                        r.reliefWorsened or 0,
                        r.reliefNeutral or 0,
                        r.reliefImprovementM or 0,
                        r.reliefWorseningM or 0,
                        r.maxReliefBeforeM or 0,
                        r.maxReliefAfterM or 0,
                        r.centerDeficitVerified or 0,
                        r.centerDeficitImproved or 0,
                        r.centerDeficitWorsened or 0,
                        r.centerDeficitNeutral or 0,
                        r.centerDeficitReductionM or 0,
                        r.centerDeficitWorseningM or 0,
                        r.maxCenterDeficitBeforeM or 0,
                        r.maxCenterDeficitAfterM or 0,
                        r.convergenceScheduled or 0,
                        r.convergenceApplied or 0,
                        r.convergenceCompleted or 0,
                        r.convergenceStalled or 0,
                        r.convergenceExpired or 0,
                        r.deferredChecks or 0,
                        r.deferredCoalesced or 0,
                        r.deferredDroppedCapacity or 0
                    ))

                    RealismExtensionsDiagnostics.verbose(string.format(
                        "TerrainRecoveryTarget | scheduled=%d applied=%d complete=%d stalled=%d ownershipExhausted=%d targetApplied=%d targetComplete=%d noOp=%d improved=%d worsened=%d initialPositiveSkip=%d lowConfidence=%d signCross=%d residualReduce=%.4fm residualWorsen=%.4fm maxAbs=%.4f->%.4fm centerRaise=%.4fm centerLower=%.4fm amountMax=%.3f patch=%d/%d retained=%d sampleFail=%d patchDepth=%.4fm patchMaxResidual=%.4fm inFlight=%d timeouts=%d targetJobs=%d targetBrushes=%d targetRaised=%d targetLowered=%d targetAbsDelta=%.4fm targetMaxDelta=%.4fm machineTargetJobs=%d machineTargetBrushes=%d preProbeReuse=%d raiseJobs=%d smoothJobs=%d",
                        r.structuralScheduled or 0,
                        r.structuralApplied or 0,
                        r.structuralCompleted or 0,
                        r.structuralStalled or 0,
                        r.structuralOwnershipExhausted or 0,
                        r.targetPlaneApplied or 0,
                        r.targetPlaneCompleted or 0,
                        r.targetPlaneNoop or 0,
                        r.targetPlaneImproved or 0,
                        r.targetPlaneWorsened or 0,
                        r.targetPlaneInitialPositiveSkips or 0,
                        r.targetPlaneLowConfidence or 0,
                        r.targetPlaneSignCrossings or 0,
                        r.targetPlaneResidualReductionM or 0,
                        r.targetPlaneResidualWorseningM or 0,
                        r.targetPlaneMaxAbsBeforeM or 0,
                        r.targetPlaneMaxAbsAfterM or 0,
                        r.targetPlaneCenterRaisedM or 0,
                        r.targetPlaneCenterLoweredM or 0,
                        r.targetPlaneAmountMax or 0,
                        r.targetPatchCellsExamined or 0,
                        r.targetPatchCellsConverged or 0,
                        r.targetPatchCellsRetained or 0,
                        r.targetPatchSampleFailures or 0,
                        r.targetPatchRecoveredDepthM or 0,
                        r.targetPatchMaxResidualM or 0,
                        r.structuralInFlight or 0,
                        r.structuralInFlightTimeouts or 0,
                        writerStats.recoveryTargetJobs or 0,
                        writerStats.recoveryTargetBrushes or 0,
                        writerStats.recoveryTargetRaisedSamples or 0,
                        writerStats.recoveryTargetLoweredSamples or 0,
                        writerStats.recoveryTargetAbsDeltaM or 0,
                        writerStats.recoveryTargetMaxDeltaM or 0,
                        writerStats.recoveryMachineTargetJobs or 0,
                        writerStats.recoveryMachineTargetBrushes or 0,
                        writerStats.recoveryPreProbeReused or 0,
                        writerStats.recoveryRaiseJobs or 0,
                        writerStats.recoverySmoothJobs or 0
                    ))

                    -- Read-only outcome split: distinguish a wrong reference
                    -- from a native TARGET center that did not physically move.
                    if (r.targetOutcomeCount or 0) > 0 then
                        RealismExtensionsDiagnostics.verbose(string.format(
                            "TerrainTargetOutcome | total=%d unchanged=%d reached=%d toward=%d away=%d movedNoGain=%d unmeasured=%d refDriftGt2cm=%d queueDriftGt2cm=%d samples=%d",
                            r.targetOutcomeCount or 0,
                            r.targetOutcomeUnchanged or 0,
                            r.targetOutcomeReached or 0,
                            r.targetOutcomeToward or 0,
                            r.targetOutcomeAway or 0,
                            r.targetOutcomeNoGain or 0,
                            r.targetOutcomeUnmeasured or 0,
                            r.targetOutcomeReferenceDrift or 0,
                            r.targetOutcomeQueueDrift or 0,
                            r.targetOutcomeSamples or 0
                        ))
                    end

                    if RealismExtensionsConfig.modules ~= nil
                        and RealismExtensionsConfig.modules.TerrainRecoveryReferenceV2 == true then
                        RealismExtensionsDiagnostics.verbose(string.format(
                            "TerrainReferenceV2 | accepted=%d rejected=%d acceptedMaxDrift=%.4fm rejectedMeanDrift=%.4fm rejectedMaxDrift=%.4fm rejectedAbove100mm=%d referenceBackoffs=%d retryDeadlineExpired=%d",
                            r.referenceV2Accepted or 0,
                            r.referenceV2Rejected or 0,
                            r.referenceV2MaxDriftM or 0,
                            (r.referenceV2RejectedDriftSumM or 0)
                                / math.max(1, r.referenceV2RejectedDriftCount or 0),
                            r.referenceV2RejectedMaxDriftM or 0,
                            r.referenceV2RejectedDriftAbove100mm or 0,
                            r.referenceV2Backoffs or 0,
                            r.referenceV2RetryDeadlineExpiries or 0
                        ))
                        local reasons = {}
                        for reason, count in pairs(r.referenceV2RejectReasons or {}) do
                            reasons[#reasons + 1] = tostring(reason) .. "=" .. tostring(count)
                        end
                        table.sort(reasons)
                        if #reasons > 0 then
                            RealismExtensionsDiagnostics.verbose(
                                "TerrainReferenceV2Reject | " .. table.concat(reasons, " ")
                            )
                        end
                    end

                    -- Sampled attribution for empty recovery footprints.
                    -- Counts are observations across repeated work-area queries,
                    -- not unique world-space cells or physical mesh changes.
                    if (r.eligibilityEvidenceSamples or 0) > 0 then
                        RealismExtensionsDiagnostics.verbose(string.format(
                            "TerrainEligibility | sampledAreas=%d emptyNoHistory=%d emptyLowRut=%d emptyOffFootprint=%d emptyOther=%d bboxCells=%d historyBBox=%d historyArea=%d rutBBox=%d rutArea=%d belowMin=%d cooldown=%d truncated=%d maxRutArea=%.4fm",
                            r.eligibilityEvidenceSamples or 0,
                            r.eligibilityNoHistoryAreas or 0,
                            r.eligibilityBelowThresholdAreas or 0,
                            r.eligibilityOutsideFootprintAreas or 0,
                            r.eligibilityOtherEmptyAreas or 0,
                            r.eligibilityBBoxCells or 0,
                            r.eligibilityHistoryInBBox or 0,
                            r.eligibilityHistoryInArea or 0,
                            r.eligibilityRutInBBox or 0,
                            r.eligibilityRutInArea or 0,
                            r.eligibilityBelowThresholdInArea or 0,
                            r.eligibilityCooldownBlockedInArea or 0,
                            r.eligibilityTruncatedSamples or 0,
                            r.eligibilityMaxRutInAreaM or 0
                        ))
                    end

                    local toolParts = {}
                    local toolOrder = {
                        "CULTIVATOR",
                        "SHALLOW_DISC",
                        "POWER_HARROW",
                        "SUBSOILER",
                        "PLOW",
                        "PLOW_PACKER"
                    }
                    local toolStats = r.toolProfiles or {}
                    for _, id in ipairs(toolOrder) do
                        local t = toolStats[id]
                        if t ~= nil then
                            toolParts[#toolParts + 1] = string.format(
                                "%s=%d/%d/%d/%d",
                                id,
                                t.workAreas or 0,
                                t.intentPoints or 0,
                                t.targetScheduled or 0,
                                t.targetApplied or 0
                            )
                        end
                    end
                    if #toolParts > 0 then
                        RealismExtensionsDiagnostics.verbose(
                            "TerrainRecoveryTools | "
                            .. "profile=workAreas/intentPoints/scheduled/applied "
                            .. table.concat(toolParts, " ")
                        )
                    end

                    if diagConfig.causalWindows ~= false then
                        RealismExtensionsDiagnostics.verbose(string.format(
                        "TerrainWindow %dms | work=%d changed=%d repeat=%d processedArea=%.0f repeatArea=%.0f smooth=%d callbacks=%d improved=%d worsened=%d rutBlocked=%d protected=%d rutAccepted=%d",
                        diagWindowMs,
                        window.work or 0,
                        window.changed or 0,
                        window.repeatWork or 0,
                        window.processedArea or 0,
                        window.repeatArea or 0,
                        window.smooth or 0,
                        window.callbacks or 0,
                        window.improved or 0,
                        window.worsened or 0,
                        window.rutBlocked or 0,
                        window.protected or 0,
                        window.rutAccepted or 0
                        ))
                    end
                end

                if RealismExtensionsTerrainPerformance ~= nil then
                    local p = RealismExtensionsTerrainPerformance.snapshot()
                    local vu, fl, cb, rc = p.vehicleUpdate, p.flush, p.callback, p.recovery
                    RealismExtensionsDiagnostics.verbose(string.format(
                        "TerrainPerf | timer=%s vehicleUpdate=%d avg=%.4fms max=%.3fms total=%.1fms flushInclusive=%d avg=%.4fms max=%.3fms total=%.1fms callbackNested=%d avg=%.4fms max=%.3fms total=%.1fms recovery=%d avg=%.4fms max=%.3fms total=%.1fms",
                        tostring(p.timerAvailable),
                        vu.samples or 0, vu.avgMs or 0, vu.maxMs or 0, vu.totalMs or 0,
                        fl.samples or 0, fl.avgMs or 0, fl.maxMs or 0, fl.totalMs or 0,
                        cb.samples or 0, cb.avgMs or 0, cb.maxMs or 0, cb.totalMs or 0,
                        rc.samples or 0, rc.avgMs or 0, rc.maxMs or 0, rc.totalMs or 0
                    ))
                end

                RealismExtensionsDiagnostics.verbose(string.format(
                    "TerrainDeformation runtime | vehicles=%d wheels=%d vehicleUpdates=%d wheelTicks=%d sampleTicks=%d activitySkips=%d wheelspinCandidates=%d context=%d/%d noGround=%d noSoil=%d noContact=%d footprint=%d/%d samples=%d activeCultivatorRutSkips=%d cultivationProtected=%d responseRejects=%d belowThreshold=%d brushesAccepted=%d cells=%d retired=%d queue=%d enqueued=%d coalesced=%d submittedBrushes=%d submittedJobs=%d failedJobs=%d nativeBrushesAvoided=%d callbackJobs=%d displacedVolume=%.3f maxJobVolume=%.3f volumeMissing=%d geometryProbe=%d shallowProbe=%d zeroProbe=%d additiveDepth=%.3f observedLoweringProbe=%.3f maxAdditive=%.3f maxLoweringProbe=%.3f targetIntensity=%d/%.3f/max%.3f preProbeReuse=%d modelRut=%.3f modelCap=%.3f staticCap=%.3f slipCap=%.3f slipMult=%.2f stationaryBrushes=%d stationaryApplied=%.3f stationaryRut=%.3f stationaryCap=%.3f lastFlush=%d/%d",
                    d.vehiclesLoaded or 0,
                    d.wheelsAttached or 0,
                    d.vehicleUpdateCalls or 0,
                    d.wheelTicks or 0,
                    d.sampleTicks or 0,
                    d.activityGateSkips or 0,
                    d.stationaryWheelspinCandidates or 0,
                    d.contextAccepted or 0,
                    d.contextRequests or 0,
                    d.notGrounded or 0,
                    d.notSoilContact or 0,
                    d.missingContactPosition or 0,
                    d.footprintAccepted or 0,
                    d.contextAccepted or 0,
                    d.samplesProcessed or 0,
                    d.activeCultivatorRutSkips or 0,
                    d.cultivationProtectionSkips or 0,
                    d.responseRejects or 0,
                    d.belowBrushThreshold or 0,
                    d.brushesAccepted or 0,
                    history ~= nil and (history.count or 0) or 0,
                    history ~= nil and (history.retiredCount or 0) or 0,
                    writer ~= nil and type(writer.getQueueSize) == "function"
                        and writer:getQueueSize()
                        or 0,
                    writerStats.enqueued or 0,
                    writerStats.coalescedBrushes or 0,
                    writerStats.submittedBrushes or 0,
                    writerStats.submittedJobs or 0,
                    writerStats.failedJobs or 0,
                    writerStats.coalescedBrushes or 0,
                    writerStats.callbackSuccessJobs or 0,
                    writerStats.callbackDisplacedVolumeM3 or 0,
                    writerStats.callbackMaxDisplacedVolumeM3 or 0,
                    writerStats.callbackVolumeMissing or 0,
                    writerStats.geometrySamples or 0,
                    writerStats.geometryShallowSamples or 0,
                    writerStats.geometryZeroChangeSamples or 0,
                    writerStats.geometryRequestedDepthM or 0,
                    writerStats.geometryObservedLoweringM or 0,
                    writerStats.maxRequestedDepthM or 0,
                    writerStats.maxObservedLoweringM or 0,
                    writerStats.targetIntensitySamples or 0,
                    writerStats.targetIntensitySum or 0,
                    writerStats.targetIntensityMax or 0,
                    writerStats.recoveryPreProbeReused or 0,
                    d.maxRutDepthM or 0,
                    d.maxRutCapacityM or 0,
                    d.maxStaticRutCapacityM or 0,
                    d.maxSlipRutCapacityM or 0,
                    d.maxSlipSinkageMultiplier or 0,
                    d.stationaryBrushesAccepted or 0,
                    d.stationaryAppliedDepthM or 0,
                    d.stationaryMaxRutDepthM or 0,
                    d.stationaryMaxRutCapacityM or 0,
                    brushes or 0,
                    jobs or 0
                ))

                -- Experimental future-only original-height observation. This
                -- data is intentionally NOT used to control terrain recovery.
                local heightmapUnitM = -1
                local terrainNode = g_currentMission ~= nil
                    and g_currentMission.terrainRootNode or g_terrainNode
                if type(getTerrainHeightmapUnitSize) == "function"
                    and terrainNode ~= nil and terrainNode ~= 0 then
                    local ok, unit = pcall(getTerrainHeightmapUnitSize, terrainNode)
                    if ok and type(unit) == "number" then
                        heightmapUnitM = unit
                    end
                end
                RealismExtensionsDiagnostics.verbose(string.format(
                    "TerrainPreDeformReference | captured=%d preserved=%d legacyOrUnavailable=%d sampleUnavailable=%d terrainUnit=%.4fm (observationOnly=true)",
                    d.preDeformReferenceCaptured or 0,
                    d.preDeformReferencePreserved or 0,
                    d.preDeformReferenceLegacyOrUnavailable or 0,
                    d.preDeformReferenceUnavailable or 0,
                    heightmapUnitM
                ))

                local actorKinds = {
                    "PLAYER",
                    "AI_FIELD",
                    "AI_GENERIC"
                }
                local actorParts = {}
                for _, kind in ipairs(actorKinds) do
                    local samples = d["actorSamples_" .. kind] or 0
                    local brushesForActor = d["actorBrushes_" .. kind] or 0
                    local depthForActor = d["actorAppliedDepth_" .. kind] or 0
                    if samples > 0 or brushesForActor > 0 then
                        actorParts[#actorParts + 1] = string.format(
                            "%s=%d/%d/%.3f",
                            kind,
                            samples,
                            brushesForActor,
                            depthForActor
                        )
                    end
                end
                local aiTurnSkips = d.actorSuppressed_AI_TURN or 0
                local aiSpinSkips = d.actorSuppressed_AI_STATIONARY_SPIN or 0
                if #actorParts > 0 or aiTurnSkips > 0 or aiSpinSkips > 0 then
                    RealismExtensionsDiagnostics.verbose(
                        "TerrainActors | samples/brushes/depthM "
                        .. table.concat(actorParts, " ")
                        .. string.format(
                            " suppressedTurn=%d suppressedSpin=%d",
                            aiTurnSkips,
                            aiSpinSkips
                        )
                    )
                end

                if RealismExtensionsTerrainMaintenance ~= nil
                    and type(RealismExtensionsTerrainMaintenance.getDiagnostics)
                        == "function" then
                    local m = RealismExtensionsTerrainMaintenance.getDiagnostics()
                    if (m.periods or 0) > 0
                        or (m.pending or 0) > 0
                        or (m.targetApplied or 0) > 0 then
                        RealismExtensionsDiagnostics.verbose(string.format(
                            "TerrainMaintenance v1 | periods=%d scanned=%d eligible=%d/%d buckets=%d/%d queued=%d/%d started=%d target=%d complete=%d neighbor=%d municipal=%d stale=%d blocked=%d/%d boundaryReject=%d surfaceReject=%d ownershipChanged=%d historyGone=%d probeFail=%d targetReject=%d callbackFail=%d patch=%d/%d depth=%.3fm pending=%d inFlight=%d maxQueue=%d",
                            m.periods or 0,
                            m.historyScanned or 0,
                            m.eligibleNeighborCells or 0,
                            m.eligibleMunicipalCells or 0,
                            m.neighborBuckets or 0,
                            m.municipalBuckets or 0,
                            m.queuedNeighbor or 0,
                            m.queuedMunicipal or 0,
                            m.tasksStarted or 0,
                            m.targetApplied or 0,
                            m.completed or 0,
                            m.neighborCompleted or 0,
                            m.municipalCompleted or 0,
                            m.staleDebtCleared or 0,
                            m.blockedContacts or 0,
                            m.blockedExpired or 0,
                            m.boundaryRejected or 0,
                            m.surfaceRejected or 0,
                            m.ownershipChanged or 0,
                            m.historyGone or 0,
                            m.probeFailed or 0,
                            m.targetRejected or 0,
                            m.callbackFailed or 0,
                            m.patchCellsExamined or 0,
                            m.patchCellsRecovered or 0,
                            m.patchRecoveredDepthM or 0,
                            m.pending or 0,
                            m.inFlight or 0,
                            m.maxQueue or 0
                        ))
                    end
                end

                local categories = {
                    "FIELD_SOFT", "FIELD", "FIELD_FIRM",
                    "MUD", "DIRT_WET", "DIRT_COMPACTED",
                    "GRAVEL_WET", "GRAVEL", "HARD", "UNKNOWN"
                }
                local parts = {}
                for _, category in ipairs(categories) do
                    local seen = d["surfaceSeen_" .. category] or 0
                    local brushesForSurface = d["surfaceBrushes_" .. category] or 0
                    local depthForSurface = d["surfaceAppliedDepth_" .. category] or 0
                    if seen > 0 or brushesForSurface > 0 then
                        parts[#parts + 1] = string.format(
                            "%s=%d/%d/%.3f",
                            category,
                            seen,
                            brushesForSurface,
                            depthForSurface
                        )
                    end
                end
                if #parts > 0 then
                    RealismExtensionsDiagnostics.verbose(
                        "SurfaceResponse runtime | seen/brushes/appliedDepthM "
                        .. table.concat(parts, " ")
                    )
                end

                if diagConfig.writerAttribution ~= false
                    and telemetry ~= nil
                    and (#(window.writers or {}) > 0
                        or #(window.rootWriters or {}) > 0) then
                    RealismExtensionsDiagnostics.verbose(
                        "RutWriters runtime | vehicles=["
                        .. telemetry.formatWriters(window.writers,5)
                        .. "] roots=["
                        .. telemetry.formatWriters(window.rootWriters,5)
                        .. "]"
                    )
                end
                if nextSnapshot ~= nil then
                    self.terrainDiagPrevious = nextSnapshot
                end

                if (d.footprintAccepted or 0) > 0 then
                    RealismExtensionsDiagnostics.verbose(string.format(
                        "Footprint runtime | contexts=%d wideSupport=%d maxBaseWidth=%.3f maxSupportWidth=%.3f maxWidthRatio=%.2f maxLoadN=%.0f maxArea=%.3f pressurePa=%.0f..%.0f maxInflationBar=%.2f",
                        d.footprintAccepted or 0,
                        d.wideSupportContexts or 0,
                        d.maxBaseTireWidthM or 0,
                        d.maxSupportWidthM or 0,
                        d.maxSupportWidthRatio or 0,
                        d.maxWheelLoadN or 0,
                        d.maxContactAreaM2 or 0,
                        d.minGroundPressurePa or 0,
                        d.maxGroundPressurePa or 0,
                        d.maxInflationPressureBar or 0
                    ))
                end

                if RealismExtensionsConfig ~= nil
                    and RealismExtensionsConfig.modules ~= nil
                    and RealismExtensionsConfig.modules.TerrainPlasticYield == true then
                    RealismExtensionsDiagnostics.verbose(string.format(
                        "TerrainPlasticYield | supported=%d yielded=%d maxYield=%.3f maxDemandBearing=%.2f",
                        d.plasticSupportedSamples or 0,
                        d.plasticYieldSamples or 0,
                        d.plasticYieldMax01 or 0,
                        d.plasticDemandBearingRatioMax or 0
                    ))
                end

                if (d.axleCrestSamples or 0) > 0 then
                    RealismExtensionsDiagnostics.verbose(string.format(
                        "TerrainClearance runtime | axleSamples=%d maxSpan=%.2f maxCentralCrest=%.3f crest>5cm=%d crest>10cm=%d crest>15cm=%d",
                        d.axleCrestSamples or 0,
                        d.maxAxleSpanM or 0,
                        d.maxCentralTerrainCrestM or 0,
                        d.centralCrestOver5cm or 0,
                        d.centralCrestOver10cm or 0,
                        d.centralCrestOver15cm or 0
                    ))
                end

                if (d.samplesProcessed or 0) > 0 then
                    RealismExtensionsDiagnostics.verbose(string.format(
                        "TerrainPlasticity sample | wet=%.2f slip=%.3f instantSink=%.3f transfer=%.2f persistentSink=%.3f staticCap=%.3f slipCap=%.3f rut=%.3f maxInstant=%.3f maxPersistent=%.3f maxTransfer=%.2f",
                        d.lastPlasticWetness01 or 0,
                        d.lastPlasticSlip01 or 0,
                        d.lastObservedSinkDepthM or 0,
                        d.lastSinkPlasticTransfer01 or 0,
                        d.lastPersistentSinkDepthM or 0,
                        d.lastStaticRutCapacityM or 0,
                        d.lastSlipRutCapacityM or 0,
                        d.lastRutDepthM or 0,
                        d.maxObservedSinkDepthM or 0,
                        d.maxPersistentSinkDepthM or 0,
                        d.maxSinkPlasticTransfer or 0
                    ))

                    RealismExtensionsDiagnostics.verbose(string.format(
                        "TerrainSinkHandoffProbe | observed=%.3f historyRepresented=%.3f residual=%.3f maxRepresented=%.3f maxResidual=%.3f loadedContacts=%d maxContactRadius=%.2f",
                        d.lastSinkObservedProxyM or 0,
                        d.lastSinkRepresentedByHistoryProxyM or 0,
                        d.lastSinkResidualProxyM or 0,
                        d.maxSinkRepresentedByHistoryProxyM or 0,
                        d.maxSinkResidualProxyM or 0,
                        d.loadedContactRecords or 0,
                        d.maxLoadedContactRadiusM or 0
                    ))
                end

                if (r.loadedContactQueries or 0) > 0 then
                    RealismExtensionsDiagnostics.verbose(string.format(
                        "TerrainRecoveryContactGuard | queries=%d blocked=%d maxBlockingLoadN=%.0f",
                        r.loadedContactQueries or 0,
                        r.loadedContactSkips or 0,
                        r.loadedContactMaxLoadN or 0
                    ))
                end

                if RealismExtensionsVisualTrackRuntime ~= nil
                    and RealismExtensionsConfig.modules.VisualTrackCapture == true then
                    local v = RealismExtensionsVisualTrackRuntime.getDiagnostics()
                    -- One bounded, periodic summary even without verbose
                    -- diagnostics. Visual TireTrack capture != readback of
                    -- native 0.125m wheel-sink geometry or ownership.
                    RealismExtensionsDiagnostics.info(string.format(
                        "VisualTrackCapture | active=%s tracks=%d reused=%d trackedNativeIds=%d nativeIdEvictions=%d nativeIdCapRefusals=%d points=%d accepted=%d deferred=%d cuts=%d segmented=%d fragments=%d chunkRefs=%d retained=%d chunks=%d evicted=%d evictedPointRefs=%d overflow=%d visualDepthSamples=%d visualDepthNonzero=%d visualDepthMin=%s visualDepthMax=%s rejected=%d observerSinkErrors=%d (visualOnly=true, nativeFineRutDepthUnverified=true)",
                        tostring(v.active),
                        v.creates or 0,
                        v.nativeIdReuses or 0,
                        v.trackedNativeIds or 0,
                        v.nativeIdEvictions or 0,
                        v.nativeIdCapRefusals or 0,
                        v.pointsSeen or 0,
                        v.pointsAccepted or 0,
                        v.pointsDeferred or 0,
                        v.cuts or 0,
                        v.boundedSegmentSplits or 0,
                        v.chunkFragments or 0,
                        v.chunkPointReferences or 0,
                        v.retainedPoints or 0,
                        v.chunkCount or 0,
                        v.chunkEvictedFragments or 0,
                        v.chunkEvictedPointReferences or 0,
                        v.chunkOverflowRefusals or 0,
                        v.visualGroundDepthSamples or 0,
                        v.visualGroundDepthNonZero or 0,
                        v.visualGroundDepthMin~=nil
                            and string.format("%.5f",v.visualGroundDepthMin)
                            or "-",
                        v.visualGroundDepthMax~=nil
                            and string.format("%.5f",v.visualGroundDepthMax)
                            or "-",
                        v.rejectedCalls or 0,
                        v.sinkErrors or 0
                    ))
                end

                if RealismExtensionsAIVisualTrackPolicy ~= nil
                    and type(RealismExtensionsAIVisualTrackPolicy.getDiagnostics) == "function" then
                    local a = RealismExtensionsAIVisualTrackPolicy.getDiagnostics()
                    RealismExtensionsDiagnostics.verbose(string.format(
                        "AIVisualTracks | enabled=%s AIImplement=%s AIJobVehicle=%s calls=%d baseAllowed=%d baseDenied=%d",
                        tostring(a.enabled),
                        tostring(a.aiImplementPatched),
                        tostring(a.aiJobVehiclePatched),
                        a.calls or 0,
                        a.baseAllowed or 0,
                        a.baseDenied or 0
                    ))
                end

                if RealismExtensionsNativeTireTrackAdapter ~= nil
                    and RealismExtensionsConfig.modules.NativeTireTrackProbe == true then
                    local t = RealismExtensionsNativeTireTrackAdapter.getDiagnostics()
                    RealismExtensionsDiagnostics.verbose(string.format(
                        "TireTrackProbe | installed=%s integrity=%s create=%d point=%d cut=%d maxArgs=%d/%d/%d observerErrors=%d drift=%d bootstrapPreLoad=%d bootstrapInstalls=%d captureBootstrap=%d captureFailures=%d",
                        tostring(t.installed),
                        tostring(t.integrity),
                        t.createTrackCalls or 0,
                        t.addTrackPointCalls or 0,
                        t.cutTrackCalls or 0,
                        t.maxCreateArgs or 0,
                        t.maxPointArgs or 0,
                        t.maxCutArgs or 0,
                        t.observerErrors or 0,
                        t.pointerDrift or 0,
                        RealismExtensionsNativeTireTrackBootstrap ~= nil
                            and (RealismExtensionsNativeTireTrackBootstrap.stats.preLoadCalls or 0) or 0,
                        RealismExtensionsNativeTireTrackBootstrap ~= nil
                            and (RealismExtensionsNativeTireTrackBootstrap.stats.adapterInstalls or 0) or 0,
                        RealismExtensionsNativeTireTrackBootstrap ~= nil
                            and (RealismExtensionsNativeTireTrackBootstrap.stats.captureInitializations or 0) or 0,
                        RealismExtensionsNativeTireTrackBootstrap ~= nil
                            and (RealismExtensionsNativeTireTrackBootstrap.stats.captureInitFailures or 0) or 0
                    ))
                end

                if (writerStats.massTransportSourceVolumeM3 or 0) > 0 then
                    local target = writerStats.massTransportTargetVolumeM3 or 0
                    local raised = writerStats.massTransportRaisedVolumeM3 or 0
                    local errorM3 = raised - target
                    local realization = target > 0 and raised / target or 0
                    RealismExtensionsDiagnostics.verbose(string.format(
                        "SoilMassTransport runtime | source=%.3f targetTransport=%.3f raised=%.3f realization=%.2f compaction=%.3f balanceError=%+.3f berms=%d raiseJobs=%d rejects=%d recoveryRaised=%.3f recoveryRaiseJobs=%d otherRaised=%.3f otherRaiseJobs=%d",
                        writerStats.massTransportSourceVolumeM3 or 0,
                        target,
                        raised,
                        realization,
                        writerStats.massTransportCompactionVolumeM3 or 0,
                        errorM3,
                        writerStats.massTransportBermsEnqueued or 0,
                        writerStats.massTransportRaiseJobs or 0,
                        writerStats.massTransportModelRejects or 0,
                        writerStats.recoveryRaisedVolumeM3 or 0,
                        writerStats.recoveryRaiseJobs or 0,
                        writerStats.unclassifiedRaisedVolumeM3 or 0,
                        writerStats.unclassifiedRaiseJobs or 0
                    ))
                end
            end
        end
    end
end

function RealismExtensionsCore:deleteMap()
    if RealismExtensionsTerrainFineDensityObservation then RealismExtensionsTerrainFineDensityObservation.reset() end
    if RealismExtensionsTerrainFineDensityWitness then RealismExtensionsTerrainFineDensityWitness.reset() end
    if RealismExtensionsTerrainFineRegionalCapture then RealismExtensionsTerrainFineRegionalCapture.reset() end
    if RealismExtensionsTerrainFineDensityReplay then RealismExtensionsTerrainFineDensityReplay.reset() end
    if RealismExtensionsTerrainCareerMainAdmission then RealismExtensionsTerrainCareerMainAdmission.reset() end
    local cal=RealismExtensionsTerrainAbsoluteSetterCalibration
    if cal and cal.resetSettledPatch then cal.resetSettledPatch() end
    if cal and cal.resetWorkedTrial then cal.resetWorkedTrial() end
    local regional=RealismExtensionsTerrainRegionalSession
    if regional then regional.reset() end
    local ray=RealismExtensionsTerrainWheelCollisionProbe
    if ray and ray.resetLag then ray.resetLag() end
    if ray and ray.resetFine then ray.resetFine() end
    if RealismExtensionsTerrainControlledWriteTrial~=nil then
        RealismExtensionsTerrainControlledWriteTrial.uninstallCommands()
    end
    if RealismExtensionsTerrainNativeSpatialProbe~=nil then
        RealismExtensionsTerrainNativeSpatialProbe.shutdown()
        RealismExtensionsTerrainNativeSpatialProbe.reset()
    end
    self.nativeSpatialProbeElapsedMs=1000
    if RealismExtensionsTerrainNativeQueueProbe~=nil then
        RealismExtensionsTerrainNativeQueueProbe.shutdown()
        RealismExtensionsTerrainNativeQueueProbe.reset()
    end
    if RealismExtensionsTerrainGeometryProbe ~= nil
        and type(RealismExtensionsTerrainGeometryProbe.uninstallCommands)
            == "function" then
        RealismExtensionsTerrainGeometryProbe.uninstallCommands()
    end
    if RealismExtensionsVisualTrackRuntime ~= nil then
        RealismExtensionsVisualTrackRuntime.shutdown()
    end
    if RealismExtensionsNativeTireTrackAdapter ~= nil then
        RealismExtensionsNativeTireTrackAdapter.uninstall()
        RealismExtensionsNativeTireTrackAdapter.resetProbe()
    end
    RealismExtensionsState.clearProvider()
    self.providerElapsedMs = self.providerRetryMs
    self.tireTrackProbeElapsedMs = self.tireTrackProbeRetryMs
    self.terrainDiagElapsedMs = 0
    self.terrainDiagPrevious = nil
    self._terrainDiagNextSnapshot = nil
    self.geometryJournalLoadAttempted = false
    self.geometryJournalExpectedFromHistory=false
    self.terrainSaveLoadState=nil
    self.terrainSaveNoticeElapsedMs=0
    if RealismExtensionsTerrainPersistence then
        RealismExtensionsTerrainPersistence.resetSaveSession()
    end

    if RealismExtensionsTerrainRecovery ~= nil
        and type(RealismExtensionsTerrainRecovery.resetRuntimeState) == "function" then
        RealismExtensionsTerrainRecovery.resetRuntimeState()
    end

    if RealismExtensionsTerrainMaintenance ~= nil
        and type(RealismExtensionsTerrainMaintenance.shutdown) == "function" then
        RealismExtensionsTerrainMaintenance.shutdown()
    end
    if RealismExtensionsTerrainCausalMaintenance ~= nil
        and type(RealismExtensionsTerrainCausalMaintenance.shutdown)
            == "function" then
        RealismExtensionsTerrainCausalMaintenance.shutdown()
    end

    if RealismExtensionsTerrainCausalRecovery ~= nil then
        RealismExtensionsTerrainCausalRecovery.reset()
    end
    if RealismExtensionsTerrainRuntime ~= nil then
        RealismExtensionsTerrainRuntime.clear()
    end
end

addModEventListener(RealismExtensionsCore)


function RealismExtensionsCore.saveToXMLFile(missionInfo)
    local replay=RealismExtensionsTerrainFineDensityReplay
    if replay and replay.active() then replay.abort("SAVE_INTERRUPTED_REPLAY") end
    local career=RealismExtensionsTerrainCareerMainAdmission
    if career then career.beforeSave(true) end
    local researchCal=RealismExtensionsTerrainAbsoluteSetterCalibration
    if researchCal and researchCal.abortSettledPatch then researchCal.abortSettledPatch("SAVE_CALLBACK_INTERRUPTED_RESEARCH") end
    if researchCal and researchCal.abortWorkedSettled then researchCal.abortWorkedSettled("SAVE_CALLBACK_INTERRUPTED_WORKED_SETTLEMENT") end
    if RealismExtensionsConfig == nil
        or RealismExtensionsConfig.modules == nil
        or RealismExtensionsConfig.modules.TerrainDeformation ~= true
        or RealismExtensionsTerrainPersistence == nil
        or RealismExtensionsTerrainRuntime == nil
        or RealismExtensionsTerrainRuntime.history == nil then
        return
    end

    local requiresGeometry=getModules().TerrainGeometryJournal==true
        or RealismExtensionsTerrainRuntime.geometryJournal~=nil
        or RealismExtensionsCore.geometryJournalExpectedFromHistory==true
    local persistence=RealismExtensionsTerrainPersistence
    local rt=RealismExtensionsTerrainRuntime
    local pairSaved=false
    local pairId=nil
    if requiresGeometry then
        -- Check the loaded source as well as the actual callback path.
        -- GIANTS save remains independent. Refused staging is marked so
        -- promotion cannot silently turn known loss into a fresh state.
        local ok,detail,geoCount,unknown,id,mode=persistence.saveSession(
            missionInfo,rt.history,rt.geometryJournal,true)
        if ok then
            pairSaved=true;pairId=id
            RealismExtensionsDiagnostics.info(string.format(
                "TerrainSavePair | MATCHED id=%s history=%d geometry=%d unknown=%d pathMode=%s",
                tostring(id),detail or 0,geoCount or 0,unknown or 0,tostring(mode)))
        else
            RealismExtensionsDiagnostics.warn(
                "TerrainSavePair | RE sidecar save refused or incomplete: "
                ..tostring(detail).."; GIANTS save unaffected; do not assume coherent RE backup")
        end
    else
        local ok,detail=persistence.saveSession(missionInfo,rt.history,nil,false)
        if ok then
            RealismExtensionsDiagnostics.verbose("saved terrain history cells="..tostring(detail))
        else
            RealismExtensionsDiagnostics.warn("terrain history not saved: "..tostring(detail))
        end
    end
    if pairSaved and RealismExtensionsTerrainFineDensityWitness and RealismExtensionsTerrainFineDensityWitness.active then
        local ran,saved,reason=pcall(RealismExtensionsTerrainFineDensityWitness.save,missionInfo,pairId)
        if not ran or not saved then
            RealismExtensionsDiagnostics.warn("Fine witness not saved: "..tostring(ran and reason or saved).."; MAIN pair unaffected")
        end
    end
    if pairSaved and RealismExtensionsTerrainFineRegionalCapture and RealismExtensionsTerrainFineRegionalCapture.active then
        local ran,saved,reason=pcall(RealismExtensionsTerrainFineRegionalCapture.save,missionInfo,pairId)
        if not ran or not saved then
            RealismExtensionsDiagnostics.warn("Fine regional archive not saved: "..tostring(ran and reason or saved).."; MAIN pair unaffected")
        end
    end
    if career and career.afterSave then career.afterSave(pairSaved,pairId) end
    -- Experimental-only persistence witness. Nothing is written unless a
    -- specific post-calibration cloned-save confirmation was explicitly
    -- armed by the player, in a singleplayer save.
    local cal=RealismExtensionsTerrainAbsoluteSetterCalibration
    if cal~=nil and cal.persistRequested==true
        and type(cal.saveWitness)=="function" then
        local saved,reason=cal.saveWitness(missionInfo)
        RealismExtensionsDiagnostics.info(
            "absolute height witness save "..(saved and "PASS" or
                "REFUSED: "..tostring(reason)))
        if pairSaved and saved then
            RealismExtensionsDiagnostics.info("PERSIST SEQUENCE SAVE_OK; RE pair and witness verified in save callback directory; wait for Game saved successfully; native restart still required")
        else
            RealismExtensionsDiagnostics.warn("PERSIST SEQUENCE SAVE_INCOMPLETE pair="
                ..tostring(pairSaved).." witness="..tostring(saved)
                .."; do not proceed to UP; preserve log and copied save")
        end
    end
end

FSCareerMissionInfo.saveToXMLFile = Utils.appendedFunction(
    FSCareerMissionInfo.saveToXMLFile,
    RealismExtensionsCore.saveToXMLFile
)
