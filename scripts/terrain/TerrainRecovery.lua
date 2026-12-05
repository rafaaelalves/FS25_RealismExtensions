RealismExtensionsTerrainRecovery = RealismExtensionsTerrainRecovery or {}
local Recovery = RealismExtensionsTerrainRecovery

Recovery.VERSION = 19
Recovery.DEFAULTS = {
    -- Cultivation repair is a surface-conditioning pass, not a point repair.
    -- Cover the actual GIANTS work-area footprint uniformly and let native
    -- TerrainDeformation smoothing reduce local relief over repeated passes.
    -- Match the game's native Construction "Soften/Amenizar" primitive.
    -- ConstructionBrushSculpt uses a 2 m radius at its default 4 m cursor,
    -- hardness 0.2, smoothing height change 0.05 and effective strength 0.5.
    smoothAmountM = 0.050,
    smoothStrength = 0.50,
    smoothRadiusM = 2.00,
    brushHardness = 0.20,
    -- R3 keeps fill footprints from overlapping along the same rut. R2 used
    -- ~0.30 m center spacing for 0.70 m diameter brushes, guaranteeing stacking.
    targetSpacingFactor = 2.10,
    maxBrushesPerWorkArea = 12,

    -- A centered native-smooth pulse is allowed to continue converging after
    -- the work-area callback has moved on. Manual landscaping succeeds partly
    -- because SOFTEN is applied repeatedly while dragging; machine recovery
    -- needs the same temporal property, but only on RE-owned rut centers.
    convergenceRetryMs = 150,
    convergenceTtlMs = 3000,
    maxConvergencePulses = 8,
    minCenterDeficitM = 0.003,
    minCenterRecoveryM = 0.00015,

    -- R5: bounded local target-plane grading. Runtime R4 proved that additive
    -- RAISE can close a rut but has a coarse/quantized response: useful pulses
    -- jumped 0.22-0.84 m and created large mounds. Current TerraFarm likewise
    -- moved machine RAISE/LOWER with a target into flatten/set-deformation
    -- semantics. Treat setHeightTarget() as the geometric stop and the amount
    -- below as actuator intensity only.
    structuralThresholdM = 0.003,
    structuralRadiusM = 0.40,
    structuralProbeRadiusM = 1.25,
    structuralToleranceM = 0.004,
    structuralMinBoundaryInlierRatio = 0.50,

    structuralTargetAmount = 0.75,
    structuralTargetAmountMax = 1.00,
    structuralTargetNoopGrowth = 1.25,
    structuralTargetStrength = 0.35,
    structuralTargetHardness = 0.20,
    structuralMaxNoops = 2,
    structuralPatchMaxCells = 64,

    structuralRetryMs = 80,
    -- A rejected V2 local plane cannot become trustworthy merely by running
    -- the same probes again next frame. Back off expensive reference probes
    -- without dropping the authorized rut or weakening curvature rejection.
    structuralReferenceRejectedRetryMs = 1200,
    structuralTtlMs = 8000,
    structuralInFlightTimeoutMs = 2000,
    maxStructuralPulses = 6,

    -- Strategy H: agricultural recovery is allowed only where SpatialHistory
    -- still carries RE-attributable rut debt. Candidate rut cells are clustered
    -- into native-smoothing centers instead of smoothing the full implement
    -- footprint blindly.
    historyIntentMaxCells = 512,
    minHistoryIntentRutM = 0.003,

    -- Cultivation owns the final surface state for a short window, mirroring
    -- vanilla Cultivator.processCultivatorArea() erasing tire tracks inside
    -- the worked parallelogram. Front wheels may rut first and are then
    -- repaired; trailing implement wheels cannot immediately undo the pass.
    protectionCellSizeM = 0.40,
    protectionDurationMs = 8000,

    -- A moving implement reports overlapping work areas every update. World
    -- space stamps ensure one physical patch is smoothed once per pass rather
    -- than being recursively re-selected while the callback is in flight.
    stampCellSizeM = 0.40,
    -- Native Construction smooth is continuous while the mouse is held.
    -- Revisit a worked patch during the same agricultural pass at a restrained
    -- cadence instead of giving it only one tiny native smoothing pulse.
    passageCooldownMs = 750,

    -- Recovery requested while a loaded wheel overlaps the smoothing footprint
    -- is not discarded. Keep a bounded, short-lived patch request and retry it
    -- after the vehicle/implement contact clears the area.
    deferredRetryMs = 200,
    deferredTtlMs = 5000,
    maxDeferredPatches = 2048,
    maxDeferredChecksPerUpdate = 16,

    -- While a cultivator is genuinely processing ground, suspend only RE's
    -- persistent rut-writing for the complete tractor/implement combination.
    -- Contact, MR/Mud physics, footprint and visual tyre tracks remain active.
    activeCombinationGraceMs = 1500,

    -- Roughness/relief remain diagnostics. Logical rut debt is reconciled only
    -- from verified reduction of the causal center deficit at the exact
    -- SpatialHistory cell. A broad reduction in roughness is not sufficient.
    minRoughnessImprovementM = 0.00015,
    shallowHistoryFraction = 0.40,
    deepHistoryFraction = 0.30,
    shallowMaxHistoryRecoveryM = 0.025,
    deepMaxHistoryRecoveryM = 0.018,
    minHistoryRutM = 0.003
}

local function newStats()
    return {
        workAreaCalls = 0,
        workedAreaCalls = 0,
        coveragePoints = 0,
        intentCandidateCells = 0,
        intentPoints = 0,
        intentEmptyWorkAreas = 0,
        intentMaxRutM = 0,
        -- Read-only, bounded samples of the same history search performed
        -- during actual tillage. These are evaluations, not unique cells.
        eligibilityEvidenceSamples = 0,
        eligibilityBBoxCells = 0,
        eligibilityHistoryInBBox = 0,
        eligibilityHistoryInArea = 0,
        eligibilityRutInBBox = 0,
        eligibilityRutInArea = 0,
        eligibilityBelowThresholdInArea = 0,
        eligibilityCooldownBlockedInArea = 0,
        eligibilityNoHistoryAreas = 0,
        eligibilityBelowThresholdAreas = 0,
        eligibilityOutsideFootprintAreas = 0,
        eligibilityOtherEmptyAreas = 0,
        eligibilityTruncatedSamples = 0,
        eligibilityMaxRutInAreaM = 0,
        intentDeferredGone = 0,
        stampSkips = 0,
        brushesEnqueued = 0,
        brushesRejected = 0,
        callbacks = 0,
        roughnessVerified = 0,
        roughnessImproved = 0,
        roughnessWorsened = 0,
        roughnessNeutral = 0,
        roughnessImprovementM = 0,
        roughnessWorseningM = 0,
        reliefVerified = 0,
        reliefImproved = 0,
        reliefWorsened = 0,
        reliefNeutral = 0,
        reliefImprovementM = 0,
        reliefWorseningM = 0,
        maxReliefBeforeM = 0,
        maxReliefAfterM = 0,
        centerRaised = 0,
        centerLowered = 0,
        centerDeficitVerified = 0,
        centerDeficitImproved = 0,
        centerDeficitWorsened = 0,
        centerDeficitNeutral = 0,
        centerDeficitReductionM = 0,
        centerDeficitWorseningM = 0,
        maxCenterDeficitBeforeM = 0,
        maxCenterDeficitAfterM = 0,
        convergenceScheduled = 0,
        convergenceApplied = 0,
        convergenceCompleted = 0,
        convergenceStalled = 0,
        convergenceExpired = 0,
        structuralScheduled = 0,
        structuralApplied = 0,
        structuralCompleted = 0,
        structuralStalled = 0,
        structuralOwnershipExhausted = 0,
        structuralDeficitReductionM = 0,
        structuralCenterRaisedM = 0,
        structuralMaxDeficitBeforeM = 0,
        structuralMaxDeficitAfterM = 0,
        structuralLoweringViolations = 0,
        structuralNoopPulses = 0,
        structuralPreflightNoDeficit = 0,
        targetPlaneApplied = 0,
        targetPlaneCompleted = 0,
        targetPlaneNoop = 0,
        targetPlaneImproved = 0,
        targetPlaneWorsened = 0,
        targetPlaneInitialPositiveSkips = 0,
        targetPlaneLowConfidence = 0,
        referenceV2Accepted = 0,
        referenceV2Rejected = 0,
        referenceV2Backoffs = 0,
        referenceV2RetryDeadlineExpiries = 0,
        referenceV2RejectReasons = {},
        referenceV2MaxDriftM = 0,
        referenceV2RejectedMaxDriftM = 0,
        referenceV2RejectedDriftSumM = 0,
        referenceV2RejectedDriftCount = 0,
        referenceV2RejectedDriftAbove100mm = 0,
        targetPlaneSignCrossings = 0,
        targetPlaneResidualReductionM = 0,
        targetPlaneResidualWorseningM = 0,
        targetPlaneMaxAbsBeforeM = 0,
        targetPlaneMaxAbsAfterM = 0,
        targetPlaneCenterRaisedM = 0,
        targetPlaneCenterLoweredM = 0,
        targetPlaneAmountMax = 0,
        targetPatchCellsExamined = 0,
        targetPatchCellsConverged = 0,
        targetPatchCellsRetained = 0,
        targetPatchSampleFailures = 0,
        targetPatchRecoveredDepthM = 0,
        targetPatchMaxResidualM = 0,
        -- Orthogonal diagnostic: native center movement vs fixed pre-command
        -- TARGET and local reference-plane drift. No controller decisions.
        targetOutcomeCount = 0,
        targetOutcomeUnchanged = 0,
        targetOutcomeReached = 0,
        targetOutcomeToward = 0,
        targetOutcomeAway = 0,
        targetOutcomeNoGain = 0,
        targetOutcomeUnmeasured = 0,
        targetOutcomeReferenceDrift = 0,
        targetOutcomeQueueDrift = 0,
        targetOutcomeSamples = 0,
        targetOutcomeSampleKinds = {},
        structuralOvershootCount = 0,
        structuralOvershootM = 0,
        structuralMaxOvershootM = 0,
        structuralCommandSum = 0,
        structuralCommandMax = 0,
        structuralCommandEscalations = 0,
        structuralCommandBackoffs = 0,
        structuralEffectiveCommandMin = nil,
        structuralEffectiveCommandMax = 0,
        structuralNoopsAtMax = 0,
        structuralInFlightTimeouts = 0,
        peakSmoothApplied = 0,
        peakSmoothCompleted = 0,
        peakSmoothStalled = 0,
        peakSmoothCrossedBelow = 0,
        peakSmoothMaxBeforeM = 0,
        peakSmoothMaxAfterM = 0,
        historyRecoveredCells = 0,
        historyRecoveredDepthM = 0,
        protectedCellsMarked = 0,
        protectionSkips = 0,
        loadedContactQueries = 0,
        loadedContactSkips = 0,
        loadedContactMaxLoadN = 0,
        deferredCreated = 0,
        deferredCoalesced = 0,
        deferredChecks = 0,
        deferredStillBlocked = 0,
        deferredApplied = 0,
        deferredExpired = 0,
        deferredSuperseded = 0,
        deferredRejected = 0,
        deferredDroppedCapacity = 0,
        deferredQueuePeak = 0,
        workAreaGeometrySamples = 0,
        minWorkAreaWidthM = nil,
        maxWorkAreaWidthM = 0,
        minWorkAreaDepthM = nil,
        maxWorkAreaDepthM = 0,
        activeCombinationMarks = 0,
        activeCombinationQueries = 0,
        activeCombinationHits = 0,
        physicalWorkAreaCalls = 0,
        changedWorkAreaCalls = 0,
        repeatWorkAreaCalls = 0,
        areaPositiveCalls = 0,
        preSuperActiveMarks = 0,
        changedAreaUnits = 0,
        processedAreaUnits = 0,
        repeatAreaUnits = 0,
        toolProfiles = {}
    }
end

function Recovery.resetRuntimeState()
    Recovery.processedStamps = {}
    Recovery.pendingStamps = {}
    Recovery.protectedCells = {}
    Recovery.deferredByKey = {}
    Recovery.deferredQueue = {}
    Recovery.deferredQueueHead = 1
    Recovery.deferredCount = 0
    Recovery.structuralInFlightKey = nil
    Recovery.structuralInFlightSinceMs = 0
    Recovery.structuralInFlightMode = nil
    Recovery.activeCombinationUntil = setmetatable({}, { __mode = "k" })
    Recovery._lastStampCleanupMs = 0
    Recovery.stats = newStats()
    if RealismExtensionsTerrainPassTracker ~= nil then
        RealismExtensionsTerrainPassTracker.reset()
    end
    if RealismExtensionsTerrainWorkedPatchShadow ~= nil then
        RealismExtensionsTerrainWorkedPatchShadow.reset()
    end
    local cal=RealismExtensionsTerrainAbsoluteSetterCalibration
    if cal and cal.resetWorkedTrial then cal.resetWorkedTrial() end
end

if Recovery.stats == nil then
    Recovery.resetRuntimeState()
end

local function resolveToolProfile(vehicle, operationKind)
    local profiles = RealismExtensionsTillageRecoveryProfiles
    if profiles ~= nil and type(profiles.resolve) == "function" then
        return profiles.resolve(vehicle, operationKind)
    end

    return {
        id = operationKind == "PLOW" and "PLOW" or "CULTIVATOR",
        targetRadiusM = Recovery.DEFAULTS.structuralRadiusM,
        targetProbeRadiusM = Recovery.DEFAULTS.structuralProbeRadiusM,
        targetAmount = Recovery.DEFAULTS.structuralTargetAmount,
        targetAmountMax = Recovery.DEFAULTS.structuralTargetAmountMax,
        targetStrength = Recovery.DEFAULTS.structuralTargetStrength,
        targetHardness = Recovery.DEFAULTS.structuralTargetHardness,
        maxStructuralPulses = Recovery.DEFAULTS.maxStructuralPulses,
        targetSpacingFactor = Recovery.DEFAULTS.targetSpacingFactor,
        maxBrushesPerWorkArea = Recovery.DEFAULTS.maxBrushesPerWorkArea,
        surfaceRegrade01 = 0.70,
        surfaceFinish01 = 0.75,
        deepCompactionRelief01 = 0.25
    }
end

local function profileStat(profileOrId, field, amount)
    local id = type(profileOrId) == "table"
        and tostring(profileOrId.id or "UNKNOWN")
        or tostring(profileOrId or "UNKNOWN")
    local profiles = Recovery.stats.toolProfiles
    local row = profiles[id]
    if row == nil then
        row = {
            workAreas = 0,
            intentPoints = 0,
            targetScheduled = 0,
            targetApplied = 0
        }
        profiles[id] = row
    end
    row[field] = (tonumber(row[field]) or 0) + (tonumber(amount) or 1)
end

local function enabled()
    return RealismExtensionsConfig ~= nil
        and RealismExtensionsConfig.modules ~= nil
        and RealismExtensionsConfig.modules.TerrainDeformation == true
        and RealismExtensionsConfig.modules.TerrainRecovery == true
end

local function markActiveCombination(vehicle, nowMs)
    local workApi = RealismExtensionsTerrainWorkContext
    local root = workApi ~= nil
        and workApi.getCombinationRoot(vehicle) or vehicle
    if root == nil or nowMs <= 0 then return end

    Recovery.activeCombinationUntil[root] =
        nowMs + Recovery.DEFAULTS.activeCombinationGraceMs
    Recovery.stats.activeCombinationMarks =
        Recovery.stats.activeCombinationMarks + 1
end

function Recovery.isRutGenerationSuppressed(vehicle, nowMs)
    Recovery.stats.activeCombinationQueries =
        Recovery.stats.activeCombinationQueries + 1

    -- In the causal geometry branch, an actively-working cultivator must NOT
    -- immunize the whole tractor/implement combination against rutting.
    -- The tractor's wheels can still damage wet soil ahead of the implement.
    -- Only the *actual* worked geometry receives short-lived protection via
    -- isRecentlyCultivated(x,z,nowMs), which is checked by the rut writer.
    -- Keep the legacy combination guard in the isolated older recovery mode.
    local mods=RealismExtensionsConfig ~= nil
        and RealismExtensionsConfig.modules or nil
    if mods~=nil and mods.TerrainCausalRecovery==true then
        Recovery.stats.causalCombinationSpatialOnly =
            (Recovery.stats.causalCombinationSpatialOnly or 0)+1
        return false
    end

    local workApi = RealismExtensionsTerrainWorkContext
    local root = workApi ~= nil
        and workApi.getCombinationRoot(vehicle) or vehicle
    if root == nil then return false end

    nowMs = tonumber(nowMs)
        or (g_currentMission ~= nil and g_currentMission.time or 0)
    local expires = Recovery.activeCombinationUntil[root]
    if type(expires) ~= "number" then return false end

    if nowMs > 0 and expires < nowMs then
        Recovery.activeCombinationUntil[root] = nil
        return false
    end

    Recovery.stats.activeCombinationHits =
        Recovery.stats.activeCombinationHits + 1
    return true
end

local function pointInParallelogram(x,z,g)
    local det = g.ux * g.vz - g.uz * g.vx
    if math.abs(det) < 0.000001 then return false end
    local dx,dz = x-g.xs,z-g.zs
    local a = (dx*g.vz - dz*g.vx) / det
    local b = (g.ux*dz - g.uz*dx) / det
    return a >= -0.05 and a <= 1.05 and b >= -0.05 and b <= 1.05
end

local function protectionKey(x,z)
    local s=math.max(0.10,Recovery.DEFAULTS.protectionCellSizeM)
    return tostring(math.floor(x/s+0.5))..":"..tostring(math.floor(z/s+0.5))
end

local function protectWorkArea(g,nowMs)
    if nowMs<=0 then return end
    local s=math.max(0.10,Recovery.DEFAULTS.protectionCellSizeM)
    local xo,zo=g.xs+g.ux+g.vx,g.zs+g.uz+g.vz
    local minX=math.min(g.xs,g.xs+g.ux,g.xs+g.vx,xo)
    local maxX=math.max(g.xs,g.xs+g.ux,g.xs+g.vx,xo)
    local minZ=math.min(g.zs,g.zs+g.uz,g.zs+g.vz,zo)
    local maxZ=math.max(g.zs,g.zs+g.uz,g.zs+g.vz,zo)
    local marked=0
    for ix=math.floor(minX/s)-1,math.ceil(maxX/s)+1 do
        for iz=math.floor(minZ/s)-1,math.ceil(maxZ/s)+1 do
            local x,z=ix*s,iz*s
            if pointInParallelogram(x,z,g) then
                Recovery.protectedCells[tostring(ix)..":"..tostring(iz)] =
                    nowMs + Recovery.DEFAULTS.protectionDurationMs
                marked=marked+1
            end
        end
    end
    Recovery.stats.protectedCellsMarked =
        Recovery.stats.protectedCellsMarked + marked
end

function Recovery.isRecentlyCultivated(x,z,nowMs)
    if type(x)~="number" or type(z)~="number" then return false end
    nowMs=tonumber(nowMs) or (g_currentMission~=nil and g_currentMission.time or 0)
    local expires=Recovery.protectedCells[protectionKey(x,z)]
    if type(expires)~="number" then return false end
    if nowMs>0 and expires<nowMs then
        Recovery.protectedCells[protectionKey(x,z)]=nil
        return false
    end
    return true
end

local function buildHistoryGuidedPoints(
    history,
    g,
    radius,
    nowMs,
    spacingFactor,
    maxBrushesPerWorkArea
)
    if history == nil
        or type(history.getRecoveryCandidatesParallelogram) ~= "function" then
        return {}
    end

    -- Instrument existing work-area queries, not the native heightmap.
    -- First 24 plus every 16th area are sampled in development builds;
    -- sampling never authorizes a physical repair or changes the candidate set.
    local diag = RealismExtensionsConfig ~= nil
        and RealismExtensionsConfig.diagnostics or nil
    local areaCalls = Recovery.stats.workedAreaCalls or 0
    local inspectEligibility = diag ~= nil
        and diag.verbose == true
        and (areaCalls <= 24 or areaCalls % 16 == 0)
    local evidence = inspectEligibility and {} or nil

    local candidates = history:getRecoveryCandidatesParallelogram(
        g.xs,
        g.zs,
        g.xs + g.ux,
        g.zs + g.uz,
        g.xs + g.vx,
        g.zs + g.vz,
        {
            minRutM = Recovery.DEFAULTS.minHistoryIntentRutM,
            nowMs = nowMs,
            cooldownMs = 0,
            maxCells = Recovery.DEFAULTS.historyIntentMaxCells,
            eligibilityEvidence = evidence
        }
    ) or {}

    Recovery.stats.intentCandidateCells =
        Recovery.stats.intentCandidateCells + #candidates

    if evidence ~= nil then
        local stats = Recovery.stats
        stats.eligibilityEvidenceSamples =
            stats.eligibilityEvidenceSamples + 1
        stats.eligibilityBBoxCells =
            stats.eligibilityBBoxCells + (evidence.bboxCells or 0)
        stats.eligibilityHistoryInBBox =
            stats.eligibilityHistoryInBBox + (evidence.historyInBBox or 0)
        stats.eligibilityHistoryInArea =
            stats.eligibilityHistoryInArea + (evidence.historyInArea or 0)
        stats.eligibilityRutInBBox =
            stats.eligibilityRutInBBox + (evidence.rutInBBox or 0)
        stats.eligibilityRutInArea =
            stats.eligibilityRutInArea + (evidence.rutInArea or 0)
        stats.eligibilityBelowThresholdInArea =
            stats.eligibilityBelowThresholdInArea
            + (evidence.belowThresholdInArea or 0)
        stats.eligibilityCooldownBlockedInArea =
            stats.eligibilityCooldownBlockedInArea
            + (evidence.cooldownBlockedInArea or 0)
        stats.eligibilityMaxRutInAreaM = math.max(
            stats.eligibilityMaxRutInAreaM,
            evidence.maxRutInAreaM or 0
        )
        if evidence.truncated then
            stats.eligibilityTruncatedSamples =
                stats.eligibilityTruncatedSamples + 1
        end
        if #candidates == 0 then
            if (evidence.historyInArea or 0) == 0 then
                stats.eligibilityNoHistoryAreas =
                    stats.eligibilityNoHistoryAreas + 1
                if (evidence.rutInBBox or 0) > 0 then
                    stats.eligibilityOutsideFootprintAreas =
                        stats.eligibilityOutsideFootprintAreas + 1
                end
            elseif (evidence.rutInArea or 0) == 0 then
                stats.eligibilityBelowThresholdAreas =
                    stats.eligibilityBelowThresholdAreas + 1
            else
                stats.eligibilityOtherEmptyAreas =
                    stats.eligibilityOtherEmptyAreas + 1
            end
        end
    end

    if #candidates == 0 then
        Recovery.stats.intentEmptyWorkAreas =
            Recovery.stats.intentEmptyWorkAreas + 1
        return {}
    end

    local spacing = math.max(
        0.20,
        radius * (
            tonumber(spacingFactor)
                or Recovery.DEFAULTS.targetSpacingFactor
        )
    )
    local groups = {}

    for _, candidate in ipairs(candidates) do
        local x = tonumber(candidate.x)
        local z = tonumber(candidate.z)
        local rut = math.max(0, tonumber(candidate.rutDepthM) or 0)
        if x ~= nil and z ~= nil
            and rut >= Recovery.DEFAULTS.minHistoryIntentRutM then
            local ix = math.floor(x / spacing + 0.5)
            local iz = math.floor(z / spacing + 0.5)
            local key = tostring(ix) .. ":" .. tostring(iz)
            local current = groups[key]
            if current == nil or rut > current.rutDepthM then
                groups[key] = {
                    x = x,
                    z = z,
                    rutDepthM = rut,
                    intentCellKey = candidate.key
                }
            end
            Recovery.stats.intentMaxRutM =
                math.max(Recovery.stats.intentMaxRutM, rut)
        end
    end

    local points = {}
    for _, point in pairs(groups) do
        points[#points + 1] = point
    end

    table.sort(points, function(a, b)
        if a.rutDepthM ~= b.rutDepthM then
            return a.rutDepthM > b.rutDepthM
        end
        if a.x ~= b.x then return a.x < b.x end
        return a.z < b.z
    end)

    local maxBrushes = math.max(
        1,
        math.floor(
            tonumber(maxBrushesPerWorkArea)
                or Recovery.DEFAULTS.maxBrushesPerWorkArea
        )
    )
    while #points > maxBrushes do
        points[#points] = nil
    end

    Recovery.stats.intentPoints =
        Recovery.stats.intentPoints + #points
    return points
end

local function stampKey(x, z)
    local s = math.max(0.10, Recovery.DEFAULTS.stampCellSizeM)
    local ix = math.floor(x / s + 0.5)
    local iz = math.floor(z / s + 0.5)
    return tostring(ix) .. ":" .. tostring(iz)
end

local function stampAvailable(key, nowMs)
    if Recovery.pendingStamps[key] == true then return false end
    local last = Recovery.processedStamps[key]
    return last == nil or nowMs <= 0
        or nowMs - last >= Recovery.DEFAULTS.passageCooldownMs
end

local function cleanupOldStamps(nowMs)
    if nowMs <= 0 then return end
    local lastCleanup = Recovery._lastStampCleanupMs or 0
    if nowMs - lastCleanup < 10000 then return end
    Recovery._lastStampCleanupMs = nowMs
    local maxAge = math.max(20000, Recovery.DEFAULTS.passageCooldownMs * 4)
    for key, stampMs in pairs(Recovery.processedStamps) do
        if Recovery.pendingStamps[key] ~= true
            and type(stampMs) == "number"
            and nowMs - stampMs > maxAge then
            Recovery.processedStamps[key] = nil
        end
    end
    for key,expires in pairs(Recovery.protectedCells) do
        if type(expires)~="number" or expires<nowMs then
            Recovery.protectedCells[key]=nil
        end
    end
end

local function queryLoadedContact(x, z, radius, nowMs)
    local registry = RealismExtensionsLoadedContactRegistry
    if registry == nil or type(registry.overlapsCircle) ~= "function" then
        return false, nil
    end

    Recovery.stats.loadedContactQueries =
        Recovery.stats.loadedContactQueries + 1

    local blocked, contact = registry.overlapsCircle(
        x, z, radius, nowMs
    )

    if blocked then
        Recovery.stats.loadedContactSkips =
            Recovery.stats.loadedContactSkips + 1
        if contact ~= nil then
            Recovery.stats.loadedContactMaxLoadN = math.max(
                Recovery.stats.loadedContactMaxLoadN,
                tonumber(contact.loadN) or 0
            )
        end
    end

    return blocked, contact
end

local scheduleDeferred
local enqueueStructuralRecoveryPoint

local function enqueueRecoveryPoint(runtime, point, key, params, nowMs, deferred, pulseIndex, deferredKind)
    pulseIndex = math.max(1, math.floor(tonumber(pulseIndex) or 1))
    Recovery.pendingStamps[key] = true

    -- Direct work-area requests claim the passage stamp. Convergence retries
    -- intentionally bypass this cadence: they are continuation of the same
    -- authorized repair, not a second agricultural pass.
    if deferredKind ~= "CONVERGENCE" then
        Recovery.processedStamps[key] = nowMs
    end

    local accepted = runtime.writer:enqueue({
        x = point.x,
        z = point.z,
        mode = "SMOOTH",
        smoothAmountM = params.smoothAmount,
        radiusM = params.radius,
        hardness = Recovery.DEFAULTS.brushHardness,
        strength = params.strength,
        source = "RECOVERY",
        probeRadiusM = params.radius * 0.75,
        onApplied = function(state, deltaY, beforeY, afterY, callbackVolume, geometry)
            Recovery.pendingStamps[key] = nil
            Recovery.stats.callbacks = Recovery.stats.callbacks + 1

            if type(deltaY) == "number" then
                if deltaY > 0.00005 then
                    Recovery.stats.centerRaised =
                        Recovery.stats.centerRaised + 1
                elseif deltaY < -0.00005 then
                    Recovery.stats.centerLowered =
                        Recovery.stats.centerLowered + 1
                end
            end

            local beforeRelief = geometry ~= nil
                and tonumber(geometry.reliefBeforeM) or nil
            local afterRelief = geometry ~= nil
                and tonumber(geometry.reliefAfterM) or nil
            if beforeRelief ~= nil and afterRelief ~= nil then
                Recovery.stats.reliefVerified =
                    Recovery.stats.reliefVerified + 1
                Recovery.stats.maxReliefBeforeM = math.max(
                    Recovery.stats.maxReliefBeforeM,
                    beforeRelief
                )
                Recovery.stats.maxReliefAfterM = math.max(
                    Recovery.stats.maxReliefAfterM,
                    afterRelief
                )

                local reliefImprovement = beforeRelief - afterRelief
                local reliefEpsilon =
                    Recovery.DEFAULTS.minRoughnessImprovementM
                if reliefImprovement > reliefEpsilon then
                    Recovery.stats.reliefImproved =
                        Recovery.stats.reliefImproved + 1
                    Recovery.stats.reliefImprovementM =
                        Recovery.stats.reliefImprovementM
                        + reliefImprovement
                elseif reliefImprovement < -reliefEpsilon then
                    Recovery.stats.reliefWorsened =
                        Recovery.stats.reliefWorsened + 1
                    Recovery.stats.reliefWorseningM =
                        Recovery.stats.reliefWorseningM
                        - reliefImprovement
                else
                    Recovery.stats.reliefNeutral =
                        Recovery.stats.reliefNeutral + 1
                end
            end

            -- Roughness remains useful telemetry, but it is no longer allowed
            -- to erase rut ownership. v23 could lower shoulders, improve RMS
            -- roughness, and incorrectly declare the wheel channel recovered.
            local beforeR = geometry ~= nil
                and tonumber(geometry.roughnessBeforeM) or nil
            local afterR = geometry ~= nil
                and tonumber(geometry.roughnessAfterM) or nil
            if beforeR ~= nil and afterR ~= nil then
                Recovery.stats.roughnessVerified =
                    Recovery.stats.roughnessVerified + 1
                local improvement = beforeR - afterR
                local epsilon = Recovery.DEFAULTS.minRoughnessImprovementM
                if improvement > epsilon then
                    Recovery.stats.roughnessImproved =
                        Recovery.stats.roughnessImproved + 1
                    Recovery.stats.roughnessImprovementM =
                        Recovery.stats.roughnessImprovementM + improvement
                elseif improvement < -epsilon then
                    Recovery.stats.roughnessWorsened =
                        Recovery.stats.roughnessWorsened + 1
                    Recovery.stats.roughnessWorseningM =
                        Recovery.stats.roughnessWorseningM - improvement
                else
                    Recovery.stats.roughnessNeutral =
                        Recovery.stats.roughnessNeutral + 1
                end
            else
                Recovery.stats.roughnessNeutral =
                    Recovery.stats.roughnessNeutral + 1
            end

            local beforeDeficit = geometry ~= nil
                and tonumber(geometry.centerDeficitBeforeM) or nil
            local afterDeficit = geometry ~= nil
                and tonumber(geometry.centerDeficitAfterM) or nil

            if beforeDeficit == nil or afterDeficit == nil then
                Recovery.stats.convergenceStalled =
                    Recovery.stats.convergenceStalled + 1
                return
            end

            Recovery.stats.centerDeficitVerified =
                Recovery.stats.centerDeficitVerified + 1
            Recovery.stats.maxCenterDeficitBeforeM = math.max(
                Recovery.stats.maxCenterDeficitBeforeM,
                beforeDeficit
            )
            Recovery.stats.maxCenterDeficitAfterM = math.max(
                Recovery.stats.maxCenterDeficitAfterM,
                afterDeficit
            )

            local centerImprovement = beforeDeficit - afterDeficit
            local centerEpsilon = Recovery.DEFAULTS.minCenterRecoveryM

            if centerImprovement > centerEpsilon then
                Recovery.stats.centerDeficitImproved =
                    Recovery.stats.centerDeficitImproved + 1
                Recovery.stats.centerDeficitReductionM =
                    Recovery.stats.centerDeficitReductionM
                    + centerImprovement

                -- Reconcile only the exact causal history cell represented by
                -- this centered brush. Never erase a 2 m circle merely because
                -- the surrounding region became a little less rough.
                if type(runtime.history.applyRecoveryAt) == "function" then
                    local amount = math.min(
                        params.maxHistoryRecovery,
                        centerImprovement
                    )
                    local applied = runtime.history:applyRecoveryAt(
                        point.x,
                        point.z,
                        amount,
                        {
                            minRutM = Recovery.DEFAULTS.minHistoryRutM,
                            nowMs = g_currentMission ~= nil
                                and g_currentMission.time or nowMs
                        }
                    )
                    if (tonumber(applied) or 0) > 0 then
                        Recovery.stats.historyRecoveredCells =
                            Recovery.stats.historyRecoveredCells + 1
                        Recovery.stats.historyRecoveredDepthM =
                            Recovery.stats.historyRecoveredDepthM
                            + applied
                    end
                end
            elseif centerImprovement < -centerEpsilon then
                Recovery.stats.centerDeficitWorsened =
                    Recovery.stats.centerDeficitWorsened + 1
                Recovery.stats.centerDeficitWorseningM =
                    Recovery.stats.centerDeficitWorseningM
                    - centerImprovement
            else
                Recovery.stats.centerDeficitNeutral =
                    Recovery.stats.centerDeficitNeutral + 1
            end

            -- Once the causal center is physically flat within tolerance,
            -- clear any remaining modeled debt at that exact cell. This
            -- prevents model over-estimation from keeping a repaired patch
            -- alive indefinitely.
            if afterDeficit <= Recovery.DEFAULTS.minCenterDeficitM
                and type(runtime.history.get) == "function"
                and type(runtime.history.applyRecoveryAt) == "function" then
                local h = runtime.history:get(point.x, point.z)
                local remainingRut = h ~= nil
                    and math.max(0, tonumber(h.rutDepthM) or 0) or 0
                if remainingRut >= Recovery.DEFAULTS.minHistoryRutM then
                    local applied = runtime.history:applyRecoveryAt(
                        point.x,
                        point.z,
                        remainingRut,
                        {
                            minRutM = Recovery.DEFAULTS.minHistoryRutM,
                            nowMs = g_currentMission ~= nil
                                and g_currentMission.time or nowMs
                        }
                    )
                    if (tonumber(applied) or 0) > 0 then
                        Recovery.stats.historyRecoveredCells =
                            Recovery.stats.historyRecoveredCells + 1
                        Recovery.stats.historyRecoveredDepthM =
                            Recovery.stats.historyRecoveredDepthM
                            + applied
                    end
                end
                Recovery.stats.convergenceCompleted =
                    Recovery.stats.convergenceCompleted + 1
                return
            end

            -- H2 proved native SMOOTH is excellent finishing work but a poor
            -- structural actuator: in runtime it mostly lowered shoulders.
            -- Once the measured center deficit is deeper than the finishing
            -- band, hand ownership to R1 and target the current local plane.
            if afterDeficit > Recovery.DEFAULTS.structuralThresholdM
                and type(runtime.history.get) == "function"
                and scheduleDeferred ~= nil then
                local h = runtime.history:get(point.x, point.z)
                local remainingRut = h ~= nil
                    and math.max(0, tonumber(h.rutDepthM) or 0) or 0
                local targetY = geometry ~= nil
                    and tonumber(geometry.referenceAfterY) or nil
                local planeAx = geometry ~= nil
                    and tonumber(geometry.planeAxAfter) or nil
                local planeAz = geometry ~= nil
                    and tonumber(geometry.planeAzAfter) or nil

                if remainingRut >= Recovery.DEFAULTS.minHistoryRutM
                    and targetY ~= nil and planeAx ~= nil and planeAz ~= nil then
                    local structuralParams = {
                        radius = Recovery.DEFAULTS.structuralRadiusM,
                        probeRadius = Recovery.DEFAULTS.smoothRadiusM * 0.75,
                        targetY = targetY,
                        targetPlaneAx = planeAx,
                        targetPlaneAz = planeAz,
                        maxStep = math.min(
                            Recovery.DEFAULTS.structuralMaxStepM,
                            remainingRut,
                            afterDeficit
                        ),
                        strength = Recovery.DEFAULTS.structuralStrength,
                        hardness = Recovery.DEFAULTS.structuralHardness,
                        finishParams = params
                    }

                    if scheduleDeferred(
                        point,
                        key,
                        structuralParams,
                        g_currentMission ~= nil
                            and g_currentMission.time or nowMs,
                        "STRUCTURAL",
                        1
                    ) then
                        Recovery.stats.structuralScheduled =
                            Recovery.stats.structuralScheduled + 1
                        return
                    end
                else
                    Recovery.stats.structuralOwnershipExhausted =
                        Recovery.stats.structuralOwnershipExhausted + 1
                end
            end

            -- Manual Landscaping SOFTEN is repeatedly applied while the cursor
            -- is dragged. Reproduce that temporal behavior only for the
            -- history-owned rut center, and stop on material worsening.
            if afterDeficit > Recovery.DEFAULTS.minCenterDeficitM
                and pulseIndex < Recovery.DEFAULTS.maxConvergencePulses
                and centerImprovement >= -centerEpsilon
                and scheduleDeferred ~= nil then
                if scheduleDeferred(
                    point,
                    key,
                    params,
                    g_currentMission ~= nil
                        and g_currentMission.time or nowMs,
                    "CONVERGENCE",
                    pulseIndex + 1
                ) then
                    Recovery.stats.convergenceScheduled =
                        Recovery.stats.convergenceScheduled + 1
                    return
                end
            end

            Recovery.stats.convergenceStalled =
                Recovery.stats.convergenceStalled + 1
        end
    })

    if accepted then
        Recovery.stats.brushesEnqueued =
            Recovery.stats.brushesEnqueued + 1
        if deferredKind == "CONVERGENCE" then
            Recovery.stats.convergenceApplied =
                Recovery.stats.convergenceApplied + 1
        elseif deferred then
            Recovery.stats.deferredApplied =
                Recovery.stats.deferredApplied + 1
        end
        return true
    end

    Recovery.pendingStamps[key] = nil
    if deferredKind ~= "CONVERGENCE" then
        Recovery.processedStamps[key] = nil
    end
    Recovery.stats.brushesRejected =
        Recovery.stats.brushesRejected + 1
    if deferred and deferredKind ~= "CONVERGENCE" then
        Recovery.stats.deferredRejected =
            Recovery.stats.deferredRejected + 1
    end
    return false
end


local function clearRecoveryDebt(history, point, nowMs)
    local h = type(history.get) == "function"
        and history:get(point.x, point.z) or nil
    local debt = h ~= nil
        and math.max(0, tonumber(h.rutDepthM) or 0) or 0
    if debt < Recovery.DEFAULTS.minHistoryRutM then return 0 end
    return history:applyRecoveryAt(
        point.x,
        point.z,
        debt,
        {
            minRutM = Recovery.DEFAULTS.minHistoryRutM,
            nowMs = nowMs
        }
    ) or 0
end

local function recordRecoveredDepth(applied)
    if applied > 0 then
        Recovery.stats.historyRecoveredCells =
            Recovery.stats.historyRecoveredCells + 1
        Recovery.stats.historyRecoveredDepthM =
            Recovery.stats.historyRecoveredDepthM + applied
    end
end

local function targetPlaneHeightAt(point, targetY, planeAx, planeAz, x, z)
    return targetY
        + planeAx * (x - point.x)
        + planeAz * (z - point.z)
end

local function reconcileTargetPatch(
    runtime,
    point,
    targetY,
    planeAx,
    planeAz,
    radiusM,
    toleranceM,
    nowMs
)
    local history = runtime ~= nil and runtime.history or nil
    local writer = runtime ~= nil and runtime.writer or nil
    if history == nil or writer == nil
        or type(history.getRecoveryCellsCircle) ~= "function"
        or type(history.applyRecoveryAt) ~= "function"
        or type(writer.sampleHeightAt) ~= "function" then
        return 0, 0
    end

    local cells = history:getRecoveryCellsCircle(
        point.x,
        point.z,
        radiusM,
        {
            minRutM = Recovery.DEFAULTS.minHistoryRutM,
            maxCells = Recovery.DEFAULTS.structuralPatchMaxCells
        }
    ) or {}

    Recovery.stats.targetPatchCellsExamined =
        Recovery.stats.targetPatchCellsExamined + #cells

    local recoveredCells = 0
    local recoveredDepthM = 0

    for _, cell in ipairs(cells) do
        local terrainY = writer:sampleHeightAt(cell.x, cell.z)
        if type(terrainY) ~= "number" then
            Recovery.stats.targetPatchSampleFailures =
                Recovery.stats.targetPatchSampleFailures + 1
        else
            local expectedY = targetPlaneHeightAt(
                point,
                targetY,
                planeAx,
                planeAz,
                cell.x,
                cell.z
            )
            local residual = terrainY - expectedY
            local absResidual = math.abs(residual)
            Recovery.stats.targetPatchMaxResidualM = math.max(
                Recovery.stats.targetPatchMaxResidualM,
                absResidual
            )

            if absResidual <= toleranceM then
                local h = type(history.get) == "function"
                    and history:get(cell.x, cell.z) or nil
                local debt = h ~= nil
                    and math.max(0, tonumber(h.rutDepthM) or 0) or 0
                if debt >= Recovery.DEFAULTS.minHistoryRutM then
                    local applied = history:applyRecoveryAt(
                        cell.x,
                        cell.z,
                        debt,
                        {
                            minRutM = Recovery.DEFAULTS.minHistoryRutM,
                            nowMs = nowMs
                        }
                    ) or 0
                    if applied > 0 then
                        recoveredCells = recoveredCells + 1
                        recoveredDepthM = recoveredDepthM + applied
                        recordRecoveredDepth(applied)
                    end
                end
            else
                Recovery.stats.targetPatchCellsRetained =
                    Recovery.stats.targetPatchCellsRetained + 1
            end
        end
    end

    Recovery.stats.targetPatchCellsConverged =
        Recovery.stats.targetPatchCellsConverged + recoveredCells
    Recovery.stats.targetPatchRecoveredDepthM =
        Recovery.stats.targetPatchRecoveredDepthM + recoveredDepthM

    return recoveredCells, recoveredDepthM
end

enqueueStructuralRecoveryPoint = function(runtime, point, key, params, nowMs, pulseIndex)
    pulseIndex = math.max(1, math.floor(tonumber(pulseIndex) or 1))
    params = params or {}

    local structuralRadius = math.max(
        0.10,
        tonumber(params.radius) or Recovery.DEFAULTS.structuralRadiusM
    )
    local probeRadius = math.max(
        structuralRadius,
        tonumber(params.probeRadius)
            or Recovery.DEFAULTS.structuralProbeRadiusM
    )
    local targetAmountBase = math.max(
        0.01,
        tonumber(params.targetAmountBase)
            or Recovery.DEFAULTS.structuralTargetAmount
    )
    local targetAmountMax = math.max(
        targetAmountBase,
        tonumber(params.targetAmountMax)
            or Recovery.DEFAULTS.structuralTargetAmountMax
    )
    local targetStrength = math.max(
        0.01,
        math.min(
            1.0,
            tonumber(params.targetStrength)
                or Recovery.DEFAULTS.structuralTargetStrength
        )
    )
    local targetHardness = math.max(
        0.05,
        math.min(
            0.98,
            tonumber(params.targetHardness)
                or Recovery.DEFAULTS.structuralTargetHardness
        )
    )
    local maxStructuralPulses = math.max(
        1,
        math.floor(
            tonumber(params.maxStructuralPulses)
                or Recovery.DEFAULTS.maxStructuralPulses
        )
    )

    if Recovery.structuralInFlightKey ~= nil then
        return false
    end

    local history = runtime.history
    local writer = runtime.writer
    local h = type(history.get) == "function"
        and history:get(point.x, point.z) or nil
    local remainingRut = h ~= nil
        and math.max(0, tonumber(h.rutDepthM) or 0) or 0

    local causalAuthorized = params.causalAuthorized == true
        or remainingRut >= Recovery.DEFAULTS.minHistoryIntentRutM
    if not causalAuthorized then
        Recovery.pendingStamps[key] = nil
        Recovery.stats.structuralOwnershipExhausted =
            Recovery.stats.structuralOwnershipExhausted + 1
        return true
    end
    params.causalAuthorized = true

    local beforeProbe, referenceReason, referenceDrift = nil, nil, nil
    if type(writer.measureRecoveryAt) == "function" then
        beforeProbe, referenceReason, referenceDrift = writer:measureRecoveryAt(
            point.x,
            point.z,
            probeRadius,
            history
        )
    end
    if beforeProbe == nil then
        if RealismExtensionsConfig ~= nil
            and RealismExtensionsConfig.modules ~= nil
            and RealismExtensionsConfig.modules.TerrainRecoveryReferenceV2 == true then
            Recovery.stats.referenceV2Rejected =
                Recovery.stats.referenceV2Rejected + 1
            local reason = tostring(referenceReason or "UNKNOWN")
            local counts = Recovery.stats.referenceV2RejectReasons
            counts[reason] = (counts[reason] or 0) + 1
            if reason == "CURVED_OR_INCONSISTENT"
                and type(referenceDrift) == "number" then
                Recovery.stats.referenceV2RejectedDriftCount =
                    Recovery.stats.referenceV2RejectedDriftCount + 1
                Recovery.stats.referenceV2RejectedDriftSumM =
                    Recovery.stats.referenceV2RejectedDriftSumM + referenceDrift
                Recovery.stats.referenceV2RejectedMaxDriftM = math.max(
                    Recovery.stats.referenceV2RejectedMaxDriftM,
                    referenceDrift
                )
                if referenceDrift > 0.10 then
                    Recovery.stats.referenceV2RejectedDriftAbove100mm =
                        Recovery.stats.referenceV2RejectedDriftAbove100mm + 1
                end
            end
        end
        if referenceReason == "CURVED_OR_INCONSISTENT" then
            -- The existing queue TTL resets whenever an invalid reference
            -- is retried, so absent an absolute deadline V2 can poll forever
            -- long after the implement stopped its physical work.
            params.referenceRetryDeadlineMs =
                tonumber(params.referenceRetryDeadlineMs)
                or (nowMs + Recovery.DEFAULTS.structuralTtlMs)
            -- A fresh *work area* can keep authorizing this spatial key, but
            -- the deferred queue must not undo this minimum retry interval.
            -- A small bounded wait does not claim that old geometry is valid.
            params.referenceRetryUntilMs = math.max(
                tonumber(params.referenceRetryUntilMs) or 0,
                nowMs + Recovery.DEFAULTS.structuralReferenceRejectedRetryMs
            )
            Recovery.stats.referenceV2Backoffs =
                Recovery.stats.referenceV2Backoffs + 1
        end
        Recovery.pendingStamps[key] = nil
        Recovery.stats.structuralStalled =
            Recovery.stats.structuralStalled + 1
        return false
    end

    if beforeProbe.referenceV2 == true then
        Recovery.stats.referenceV2Accepted =
            Recovery.stats.referenceV2Accepted + 1
        Recovery.stats.referenceV2MaxDriftM = math.max(
            Recovery.stats.referenceV2MaxDriftM,
            tonumber(beforeProbe.referenceInterRingDriftM) or 0
        )
    end

    local beforeDeficit = math.max(
        0,
        tonumber(beforeProbe.centerDeficitM) or 0
    )
    local beforeResidual = tonumber(beforeProbe.centerResidualM)
        or -beforeDeficit
    local beforeAbs = math.abs(beforeResidual)
    local tolerance = Recovery.DEFAULTS.structuralToleranceM
    local inlierRatio = tonumber(beforeProbe.boundaryInlierRatio) or 0

    Recovery.stats.structuralMaxDeficitBeforeM = math.max(
        Recovery.stats.structuralMaxDeficitBeforeM,
        beforeDeficit
    )
    Recovery.stats.targetPlaneMaxAbsBeforeM = math.max(
        Recovery.stats.targetPlaneMaxAbsBeforeM,
        beforeAbs
    )

    if inlierRatio < Recovery.DEFAULTS.structuralMinBoundaryInlierRatio then
        Recovery.pendingStamps[key] = nil
        Recovery.stats.targetPlaneLowConfidence =
            Recovery.stats.targetPlaneLowConfidence + 1
        Recovery.stats.structuralStalled =
            Recovery.stats.structuralStalled + 1
        return true
    end

    if beforeAbs <= tolerance then
        local targetY = tonumber(beforeProbe.referenceCenterY)
        local planeAx = tonumber(beforeProbe.planeAx)
        local planeAz = tonumber(beforeProbe.planeAz)
        local patchCells = 0
        if targetY ~= nil and planeAx ~= nil and planeAz ~= nil then
            patchCells = select(1, reconcileTargetPatch(
                runtime,
                point,
                targetY,
                planeAx,
                planeAz,
                structuralRadius,
                tolerance,
                nowMs
            ))
        end
        if patchCells == 0 then
            recordRecoveredDepth(clearRecoveryDebt(history, point, nowMs))
        end
        Recovery.stats.targetPlaneCompleted =
            Recovery.stats.targetPlaneCompleted + 1
        Recovery.stats.structuralCompleted =
            Recovery.stats.structuralCompleted + 1
        Recovery.processedStamps[key] = nowMs
        Recovery.pendingStamps[key] = nil
        return true
    end

    -- A positive residual found before this recovery sequence touched the patch
    -- is not enough evidence that the player wants it graded away. This keeps
    -- legacy/player-authored mounds safe. Once a causal target sequence starts
    -- from a rut, however, later sign changes remain part of that same repair.
    if pulseIndex == 1 and beforeResidual > tolerance then
        local targetY = tonumber(beforeProbe.referenceCenterY)
        local planeAx = tonumber(beforeProbe.planeAx)
        local planeAz = tonumber(beforeProbe.planeAz)
        if targetY ~= nil and planeAx ~= nil and planeAz ~= nil then
            reconcileTargetPatch(
                runtime,
                point,
                targetY,
                planeAx,
                planeAz,
                structuralRadius,
                tolerance,
                nowMs
            )
        end
        -- The selected center itself is physically above the fitted plane.
        -- Clearing only its stale logical rut debt changes no terrain and
        -- prevents this player-authored/current mound from being re-selected.
        recordRecoveredDepth(clearRecoveryDebt(history, point, nowMs))
        Recovery.stats.targetPlaneInitialPositiveSkips =
            Recovery.stats.targetPlaneInitialPositiveSkips + 1
        Recovery.stats.structuralPreflightNoDeficit =
            Recovery.stats.structuralPreflightNoDeficit + 1
        Recovery.stats.structuralCompleted =
            Recovery.stats.structuralCompleted + 1
        Recovery.processedStamps[key] = nowMs
        Recovery.pendingStamps[key] = nil
        return true
    end

    local targetY = tonumber(beforeProbe.referenceCenterY)
    local planeAx = tonumber(beforeProbe.planeAx)
    local planeAz = tonumber(beforeProbe.planeAz)
    if targetY == nil or planeAx == nil or planeAz == nil then
        Recovery.pendingStamps[key] = nil
        Recovery.stats.structuralStalled =
            Recovery.stats.structuralStalled + 1
        return false
    end

    local targetAmount = tonumber(params.targetAmount)
        or targetAmountBase
    targetAmount = math.max(
        targetAmountBase,
        math.min(targetAmountMax, targetAmount)
    )
    params.targetAmount = targetAmount

    Recovery.stats.targetPlaneAmountMax = math.max(
        Recovery.stats.targetPlaneAmountMax,
        targetAmount
    )

    Recovery.pendingStamps[key] = true
    Recovery.structuralInFlightKey = key
    Recovery.structuralInFlightSinceMs = nowMs
    Recovery.structuralInFlightMode = "TARGET"
    if pulseIndex == 1 then
        Recovery.processedStamps[key] = nowMs
    end

    local accepted = writer:enqueue({
        x = point.x,
        z = point.z,
        mode = "TARGET",
        targetY = targetY,
        targetPlaneAx = planeAx,
        targetPlaneAz = planeAz,
        targetAmount = targetAmount,
        radiusM = structuralRadius,
        hardness = targetHardness,
        strength = targetStrength,
        source = "RECOVERY",
        probeRadiusM = probeRadius,
        recoveryPreProbe = beforeProbe,
        recoveryHistory = beforeProbe.referenceV2 == true and history or nil,
        referenceV2 = beforeProbe.referenceV2 == true,
        onApplied = function(state, deltaY, beforeY, afterY, callbackVolume, geometry)
            Recovery.pendingStamps[key] = nil
            if Recovery.structuralInFlightKey == key then
                Recovery.structuralInFlightKey = nil
                Recovery.structuralInFlightSinceMs = 0
                Recovery.structuralInFlightMode = nil
            end
            Recovery.stats.callbacks = Recovery.stats.callbacks + 1
            Recovery.stats.targetPlaneApplied =
                Recovery.stats.targetPlaneApplied + 1
            profileStat(params.toolProfileId, "targetApplied", 1)

            local afterResidual = geometry ~= nil
                and tonumber(geometry.centerResidualAfterM) or nil
            local afterDeficit = geometry ~= nil
                and tonumber(geometry.centerDeficitAfterM) or nil

            -- Never grade against a plane that has shifted after the job.
            -- The original, history-screened TARGET is fixed for this pulse.
            if beforeProbe.referenceV2 == true
                and type(afterY) == "number"
                and afterY == afterY then
                afterResidual = afterY - targetY
                afterDeficit = math.max(0, -afterResidual)
            end

            if afterResidual == nil
                and type(writer.measureRecoveryAt) == "function" then
                local post = writer:measureRecoveryAt(
                    point.x,
                    point.z,
                    probeRadius,
                    beforeProbe.referenceV2 == true and history or nil
                )
                if post ~= nil then
                    afterResidual = tonumber(post.centerResidualM)
                    afterDeficit = tonumber(post.centerDeficitM)
                end
            end

            -- Diagnose the native result against the ORIGINAL fixed target,
            -- independently of the recovery controller's re-fitted plane.
            -- Both center heights are already collected by TerrainWriter;
            -- this introduces no new heightmap probe or physics mutation.
            local outcomeApi = RealismExtensionsRecoveryTargetOutcome
            if outcomeApi ~= nil and type(outcomeApi.classify) == "function" then
                local outcome = outcomeApi.classify({
                    beforeY = beforeY,
                    afterY = afterY,
                    targetY = targetY,
                    queuedCenterY = beforeProbe.centerY,
                    beforeReferenceY = beforeProbe.referenceCenterY,
                    afterReferenceY = geometry ~= nil
                        and geometry.referenceAfterY or nil,
                    residualBeforeM = beforeResidual,
                    residualAfterM = afterResidual
                }, {
                    targetToleranceM = tolerance,
                    motionThresholdM = 0.00005,
                    improvementThresholdM = Recovery.DEFAULTS.minCenterRecoveryM
                })
                Recovery.stats.targetOutcomeCount =
                    Recovery.stats.targetOutcomeCount + 1
                local field = ({
                    CENTER_UNCHANGED = "targetOutcomeUnchanged",
                    TARGET_REACHED = "targetOutcomeReached",
                    TOWARD_TARGET = "targetOutcomeToward",
                    AWAY_FROM_TARGET = "targetOutcomeAway",
                    MOVED_WITHOUT_GAIN = "targetOutcomeNoGain",
                    UNMEASURED = "targetOutcomeUnmeasured"
                })[outcome.kind]
                if field ~= nil then
                    Recovery.stats[field] = (Recovery.stats[field] or 0) + 1
                end
                local refDrift = math.abs(outcome.referenceDriftM or 0)
                local queueDrift = math.abs(outcome.queueDriftM or 0)
                if refDrift > 0.02 then
                    Recovery.stats.targetOutcomeReferenceDrift =
                        Recovery.stats.targetOutcomeReferenceDrift + 1
                end
                if queueDrift > 0.02 then
                    Recovery.stats.targetOutcomeQueueDrift =
                        Recovery.stats.targetOutcomeQueueDrift + 1
                end
                local diag = RealismExtensionsConfig ~= nil
                    and RealismExtensionsConfig.diagnostics or nil
                if diag ~= nil and diag.verbose == true
                    and diag.targetOutcomeSamples ~= false
                    and Recovery.stats.targetOutcomeSamples < 12 then
                    local sampleKey = refDrift > 0.02
                        and "REFERENCE_DRIFT" or outcome.kind
                    local count = Recovery.stats.targetOutcomeSampleKinds[sampleKey] or 0
                    if count < 2 then
                        Recovery.stats.targetOutcomeSampleKinds[sampleKey] = count + 1
                        Recovery.stats.targetOutcomeSamples =
                            Recovery.stats.targetOutcomeSamples + 1
                        local info = string.format(
                            "TerrainTargetSample | kind=%s profile=%s x=%.2f z=%.2f pulse=%d amount=%.3f target=%.4f before=%s after=%s fixedGain=%.4f queueDrift=%.4f refDrift=%.4f residual=%.4f->%s callback=%s",
                            tostring(sampleKey), tostring(params.toolProfileId or "?"),
                            point.x, point.z, pulseIndex, targetAmount,
                            targetY, tostring(beforeY), tostring(afterY),
                            outcome.fixedTargetGainM or 0,
                            outcome.queueDriftM or 0,
                            outcome.referenceDriftM or 0,
                            beforeResidual, tostring(afterResidual), tostring(state)
                        )
                        if RealismExtensionsDiagnostics ~= nil
                            and type(RealismExtensionsDiagnostics.verbose) == "function" then
                            RealismExtensionsDiagnostics.verbose(info)
                        end
                    end
                end
            end

            if afterResidual == nil then
                Recovery.stats.structuralStalled =
                    Recovery.stats.structuralStalled + 1
                return
            end

            local callbackNowMs = g_currentMission ~= nil
                and g_currentMission.time or nowMs
            reconcileTargetPatch(
                runtime,
                point,
                targetY,
                planeAx,
                planeAz,
                structuralRadius,
                tolerance,
                callbackNowMs
            )

            local afterAbs = math.abs(afterResidual)
            Recovery.stats.targetPlaneMaxAbsAfterM = math.max(
                Recovery.stats.targetPlaneMaxAbsAfterM,
                afterAbs
            )
            if afterDeficit ~= nil then
                Recovery.stats.structuralMaxDeficitAfterM = math.max(
                    Recovery.stats.structuralMaxDeficitAfterM,
                    afterDeficit
                )
                Recovery.stats.structuralDeficitReductionM =
                    Recovery.stats.structuralDeficitReductionM
                    + math.max(0, beforeDeficit - afterDeficit)
            end

            local delta = tonumber(deltaY) or 0
            if delta > 0.00005 then
                Recovery.stats.centerRaised =
                    Recovery.stats.centerRaised + 1
                Recovery.stats.targetPlaneCenterRaisedM =
                    Recovery.stats.targetPlaneCenterRaisedM + delta
                Recovery.stats.structuralCenterRaisedM =
                    Recovery.stats.structuralCenterRaisedM + delta
            elseif delta < -0.00005 then
                Recovery.stats.centerLowered =
                    Recovery.stats.centerLowered + 1
                Recovery.stats.targetPlaneCenterLoweredM =
                    Recovery.stats.targetPlaneCenterLoweredM - delta
            end

            if beforeResidual * afterResidual < 0
                and afterAbs > tolerance then
                Recovery.stats.targetPlaneSignCrossings =
                    Recovery.stats.targetPlaneSignCrossings + 1
            end

            local residualImprovement = beforeAbs - afterAbs
            local epsilon = Recovery.DEFAULTS.minCenterRecoveryM

            if afterAbs <= tolerance then
                Recovery.stats.targetPlaneResidualReductionM =
                    Recovery.stats.targetPlaneResidualReductionM
                    + math.max(0, residualImprovement)
                local center = type(history.get) == "function"
                    and history:get(point.x, point.z) or nil
                local centerDebt = center ~= nil
                    and math.max(0, tonumber(center.rutDepthM) or 0) or 0
                if centerDebt >= Recovery.DEFAULTS.minHistoryRutM then
                    recordRecoveredDepth(clearRecoveryDebt(
                        history,
                        point,
                        callbackNowMs
                    ))
                end
                Recovery.stats.targetPlaneCompleted =
                    Recovery.stats.targetPlaneCompleted + 1
                Recovery.stats.structuralCompleted =
                    Recovery.stats.structuralCompleted + 1
                return
            end

            if residualImprovement > epsilon then
                Recovery.stats.targetPlaneImproved =
                    Recovery.stats.targetPlaneImproved + 1
                Recovery.stats.targetPlaneResidualReductionM =
                    Recovery.stats.targetPlaneResidualReductionM
                    + residualImprovement
                params.targetNoops = 0
            elseif residualImprovement < -epsilon then
                Recovery.stats.targetPlaneWorsened =
                    Recovery.stats.targetPlaneWorsened + 1
                Recovery.stats.targetPlaneResidualWorseningM =
                    Recovery.stats.targetPlaneResidualWorseningM
                    - residualImprovement
                Recovery.stats.structuralStalled =
                    Recovery.stats.structuralStalled + 1
                return
            else
                Recovery.stats.targetPlaneNoop =
                    Recovery.stats.targetPlaneNoop + 1
                params.targetNoops = (tonumber(params.targetNoops) or 0) + 1

                if params.targetNoops >= Recovery.DEFAULTS.structuralMaxNoops
                    and targetAmount >= targetAmountMax - 0.000001 then
                    Recovery.stats.structuralStalled =
                        Recovery.stats.structuralStalled + 1
                    return
                end

                params.targetAmount = math.min(
                    targetAmountMax,
                    targetAmount * Recovery.DEFAULTS.structuralTargetNoopGrowth
                )
            end

            if pulseIndex >= maxStructuralPulses then
                Recovery.stats.structuralStalled =
                    Recovery.stats.structuralStalled + 1
                return
            end

            if scheduleDeferred ~= nil and scheduleDeferred(
                point,
                key,
                params,
                g_currentMission ~= nil
                    and g_currentMission.time or nowMs,
                "STRUCTURAL",
                pulseIndex + 1
            ) then
                Recovery.stats.structuralScheduled =
                    Recovery.stats.structuralScheduled + 1
            else
                Recovery.stats.structuralStalled =
                    Recovery.stats.structuralStalled + 1
            end
        end
    })

    if accepted then
        Recovery.stats.brushesEnqueued =
            Recovery.stats.brushesEnqueued + 1
        Recovery.stats.structuralApplied =
            Recovery.stats.structuralApplied + 1
        return true
    end

    Recovery.pendingStamps[key] = nil
    if Recovery.structuralInFlightKey == key then
        Recovery.structuralInFlightKey = nil
        Recovery.structuralInFlightSinceMs = 0
        Recovery.structuralInFlightMode = nil
    end
    if pulseIndex == 1 then
        Recovery.processedStamps[key] = nil
    end
    Recovery.stats.brushesRejected =
        Recovery.stats.brushesRejected + 1
    return false
end

local function compactDeferredQueue()
    local head = Recovery.deferredQueueHead or 1
    local queue = Recovery.deferredQueue
    if head <= 512 or head <= #queue * 0.5 then return end

    local compact = {}
    for i = head, #queue do
        local entry = queue[i]
        if entry ~= nil and entry ~= false then
            compact[#compact + 1] = entry
        end
    end
    Recovery.deferredQueue = compact
    Recovery.deferredQueueHead = 1
end

local function removeDeferred(entry)
    if entry == nil then return end
    if Recovery.deferredByKey[entry.key] == entry then
        Recovery.deferredByKey[entry.key] = nil
        Recovery.deferredCount = math.max(
            0, (Recovery.deferredCount or 0) - 1
        )
    end
end

scheduleDeferred = function(point, key, params, nowMs, kind, pulseIndex)
    kind = kind or "BLOCKED"
    pulseIndex = math.max(1, math.floor(tonumber(pulseIndex) or 1))

    local existing = Recovery.deferredByKey[key]
    if existing ~= nil then
        -- Preserve the temporary reference-failure backoff when a repeated
        -- GIANTS work-area callback refreshes the request's params.
        if kind == "STRUCTURAL" and existing.kind == "STRUCTURAL" then
            params.referenceRetryUntilMs = math.max(
                tonumber(params.referenceRetryUntilMs) or 0,
                tonumber(existing.params.referenceRetryUntilMs) or 0
            )
            -- Overlapping work-area callbacks must not re-arm a previous
            -- refused reference indefinitely through params replacement.
            local oldDeadline = tonumber(
                existing.params.referenceRetryDeadlineMs
            )
            if oldDeadline ~= nil then
                params.referenceRetryDeadlineMs = math.min(
                    tonumber(params.referenceRetryDeadlineMs) or math.huge,
                    oldDeadline
                )
            end
        end
        existing.x = point.x
        existing.z = point.z
        existing.params = params
        existing.kind = kind
        existing.pulseIndex = math.max(
            tonumber(existing.pulseIndex) or 1,
            pulseIndex
        )
        existing.expiresAtMs = nowMs + (
            kind == "CONVERGENCE"
                and Recovery.DEFAULTS.convergenceTtlMs
            or kind == "STRUCTURAL"
                and Recovery.DEFAULTS.structuralTtlMs
            or Recovery.DEFAULTS.deferredTtlMs
        )
        existing.lastRequestedMs = nowMs
        existing.nextAttemptMs = math.max(
            math.min(
                tonumber(existing.nextAttemptMs) or math.huge,
                nowMs + (
                    kind == "CONVERGENCE"
                        and Recovery.DEFAULTS.convergenceRetryMs
                    or kind == "STRUCTURAL"
                        and Recovery.DEFAULTS.structuralRetryMs
                    or Recovery.DEFAULTS.deferredRetryMs
                )
            ),
            kind == "STRUCTURAL"
                and (tonumber(params.referenceRetryUntilMs) or 0) or 0
        )
        Recovery.stats.deferredCoalesced =
            Recovery.stats.deferredCoalesced + 1
        return true
    end

    if (Recovery.deferredCount or 0)
        >= Recovery.DEFAULTS.maxDeferredPatches then
        Recovery.stats.deferredDroppedCapacity =
            Recovery.stats.deferredDroppedCapacity + 1
        return false
    end

    local retryMs = kind == "CONVERGENCE"
        and Recovery.DEFAULTS.convergenceRetryMs
        or kind == "STRUCTURAL"
            and Recovery.DEFAULTS.structuralRetryMs
        or Recovery.DEFAULTS.deferredRetryMs
    local ttlMs = kind == "CONVERGENCE"
        and Recovery.DEFAULTS.convergenceTtlMs
        or kind == "STRUCTURAL"
            and Recovery.DEFAULTS.structuralTtlMs
        or Recovery.DEFAULTS.deferredTtlMs

    local entry = {
        key = key,
        x = point.x,
        z = point.z,
        params = params,
        kind = kind,
        pulseIndex = pulseIndex,
        createdAtMs = nowMs,
        lastRequestedMs = nowMs,
        nextAttemptMs = math.max(
            nowMs + retryMs,
            kind == "STRUCTURAL"
                and (tonumber(params.referenceRetryUntilMs) or 0) or 0
        ),
        expiresAtMs = nowMs + ttlMs
    }

    Recovery.deferredByKey[key] = entry
    Recovery.deferredQueue[#Recovery.deferredQueue + 1] = entry
    Recovery.deferredCount = (Recovery.deferredCount or 0) + 1

    if kind == "BLOCKED" then
        Recovery.stats.deferredCreated =
            Recovery.stats.deferredCreated + 1
    end

    Recovery.stats.deferredQueuePeak = math.max(
        Recovery.stats.deferredQueuePeak,
        Recovery.deferredCount
    )
    return true
end

function Recovery.update(dt)
    if not enabled() then return end

    -- Passive pass lifecycle must advance even with an empty recovery queue.
    -- Otherwise lifting/deleting an implement after finishing its rut would
    -- leave the pass open until a later work-area callback.
    if RealismExtensionsTerrainPassTracker ~= nil then
        RealismExtensionsTerrainPassTracker.expire(
            g_currentMission ~= nil and g_currentMission.time or 0
        )
    end
    if (Recovery.deferredCount or 0) <= 0 then return end

    local runtime = RealismExtensionsTerrainRuntime
    if runtime == nil or runtime.history == nil or runtime.writer == nil then
        return
    end

    local nowMs = g_currentMission ~= nil and g_currentMission.time or 0
    if nowMs <= 0 then return end

    -- One causal fill command at a time. This is intentional control-system
    -- serialization, not a performance accident: every next measurement must
    -- observe the terrain produced by the previous command.
    if Recovery.structuralInFlightKey ~= nil then
        local age = nowMs - (Recovery.structuralInFlightSinceMs or nowMs)
        if age < Recovery.DEFAULTS.structuralInFlightTimeoutMs then
            return
        end
        Recovery.structuralInFlightKey = nil
        Recovery.structuralInFlightSinceMs = 0
        Recovery.stats.structuralInFlightTimeouts =
            Recovery.stats.structuralInFlightTimeouts + 1
        Recovery.stats.structuralStalled =
            Recovery.stats.structuralStalled + 1
    end

    local checks = 0
    local maxChecks = math.max(
        1,
        math.floor(Recovery.DEFAULTS.maxDeferredChecksPerUpdate)
    )

    while checks < maxChecks
        and Recovery.deferredQueueHead <= #Recovery.deferredQueue do
        local index = Recovery.deferredQueueHead
        local entry = Recovery.deferredQueue[index]
        Recovery.deferredQueue[index] = false
        Recovery.deferredQueueHead = index + 1

        if entry ~= nil and entry ~= false
            and Recovery.deferredByKey[entry.key] == entry then
            checks = checks + 1
            Recovery.stats.deferredChecks =
                Recovery.stats.deferredChecks + 1

            local isConvergence = entry.kind == "CONVERGENCE"
            local isStructural = entry.kind == "STRUCTURAL"

            if nowMs > entry.expiresAtMs then
                removeDeferred(entry)
                if isConvergence then
                    Recovery.stats.convergenceExpired =
                        Recovery.stats.convergenceExpired + 1
                elseif isStructural then
                    Recovery.stats.structuralStalled =
                        Recovery.stats.structuralStalled + 1
                else
                    Recovery.stats.deferredExpired =
                        Recovery.stats.deferredExpired + 1
                end
            elseif isStructural
                and type(entry.params) == "table"
                and tonumber(entry.params.referenceRetryDeadlineMs) ~= nil
                and nowMs > tonumber(entry.params.referenceRetryDeadlineMs) then
                -- A rejected local plane must not be re-probed indefinitely
                -- after the latest authorized area has ceased to request it.
                -- Future genuine work-area callbacks can create a new request.
                removeDeferred(entry)
                Recovery.stats.structuralStalled =
                    Recovery.stats.structuralStalled + 1
                Recovery.stats.referenceV2RetryDeadlineExpiries =
                    Recovery.stats.referenceV2RetryDeadlineExpiries + 1
            elseif not isConvergence and not isStructural
                and not stampAvailable(entry.key, nowMs) then
                -- Another direct/deferred brush already handled this blocked
                -- first pulse. Convergence entries deliberately ignore passage
                -- stamps because they continue the same authorized repair.
                removeDeferred(entry)
                Recovery.stats.deferredSuperseded =
                    Recovery.stats.deferredSuperseded + 1
            elseif nowMs < entry.nextAttemptMs then
                Recovery.deferredQueue[#Recovery.deferredQueue + 1] = entry
            else
                local h = type(runtime.history.get) == "function"
                    and runtime.history:get(entry.x, entry.z) or nil
                local remainingRut = h ~= nil
                    and math.max(0, tonumber(h.rutDepthM) or 0) or 0

                -- SpatialHistory authorizes the initial repair location.
                -- Once a CONVERGENCE sequence has started, physical center
                -- deficit is authoritative for completion: logical debt may
                -- reach zero before the actual heightfield channel is flat.
                if not isConvergence and not isStructural
                    and remainingRut < Recovery.DEFAULTS.minHistoryIntentRutM then
                    removeDeferred(entry)
                    Recovery.stats.intentDeferredGone =
                        Recovery.stats.intentDeferredGone + 1
                elseif isStructural
                    and entry.params.causalAuthorized ~= true
                    and remainingRut < Recovery.DEFAULTS.minHistoryIntentRutM then
                    removeDeferred(entry)
                    Recovery.stats.structuralOwnershipExhausted =
                        Recovery.stats.structuralOwnershipExhausted + 1
                else
                    local blocked = queryLoadedContact(
                        entry.x,
                        entry.z,
                        entry.params.radius,
                        nowMs
                    )

                    if blocked then
                        entry.nextAttemptMs = nowMs + (
                            isConvergence
                                and Recovery.DEFAULTS.convergenceRetryMs
                            or isStructural
                                and Recovery.DEFAULTS.structuralRetryMs
                            or Recovery.DEFAULTS.deferredRetryMs
                        )
                        Recovery.deferredQueue[#Recovery.deferredQueue + 1] =
                            entry
                        Recovery.stats.deferredStillBlocked =
                            Recovery.stats.deferredStillBlocked + 1
                    else
                        -- Remove before execution so the completion callback can
                        -- schedule the next convergence pulse under the same
                        -- spatial key without being coalesced into a dying entry.
                        removeDeferred(entry)

                        local accepted
                        if isStructural then
                            accepted = enqueueStructuralRecoveryPoint(
                                runtime,
                                {x=entry.x,z=entry.z},
                                entry.key,
                                entry.params,
                                nowMs,
                                entry.pulseIndex
                            )
                        else
                            accepted = enqueueRecoveryPoint(
                                runtime,
                                {x=entry.x,z=entry.z},
                                entry.key,
                                entry.params,
                                nowMs,
                                true,
                                entry.pulseIndex,
                                entry.kind
                            )
                        end

                        if not accepted then
                            scheduleDeferred(
                                {x=entry.x,z=entry.z},
                                entry.key,
                                entry.params,
                                nowMs,
                                entry.kind,
                                entry.pulseIndex
                            )
                        elseif isStructural then
                            -- Global closed-loop serialization: do not churn
                            -- through unrelated deferred keys while this command
                            -- is waiting for the TerrainDeformation callback.
                            break
                        end
                    end
                end
            end
        end
    end

    compactDeferredQueue()
end

local function recoverWorkedArea(
    vehicle,
    workArea,
    processedArea,
    toolProfile,
    operationKind
)
    if not enabled() or (tonumber(processedArea) or 0) <= 0 then return end

    local runtime = RealismExtensionsTerrainRuntime
    if runtime == nil or runtime.history == nil or runtime.writer == nil
        or type(runtime.history.getRecoveryCandidatesParallelogram) ~= "function"
        or type(runtime.history.applyRecoveryAt) ~= "function" then
        return
    end

    local g = RealismExtensionsTerrainWorkContext ~= nil
        and RealismExtensionsTerrainWorkContext.getWorkAreaGeometry(workArea)
        or nil
    if g == nil then return end

    Recovery.stats.workAreaGeometrySamples =
        Recovery.stats.workAreaGeometrySamples + 1
    Recovery.stats.minWorkAreaWidthM = Recovery.stats.minWorkAreaWidthM == nil
        and g.widthM or math.min(Recovery.stats.minWorkAreaWidthM, g.widthM)
    Recovery.stats.maxWorkAreaWidthM =
        math.max(Recovery.stats.maxWorkAreaWidthM, g.widthM)
    Recovery.stats.minWorkAreaDepthM = Recovery.stats.minWorkAreaDepthM == nil
        and g.depthM or math.min(Recovery.stats.minWorkAreaDepthM, g.depthM)
    Recovery.stats.maxWorkAreaDepthM =
        math.max(Recovery.stats.maxWorkAreaDepthM, g.depthM)

    local profile = toolProfile
        or resolveToolProfile(vehicle, "CULTIVATOR")
    local radius = math.max(
        0.10,
        tonumber(profile.targetRadiusM)
            or Recovery.DEFAULTS.structuralRadiusM
    )
    local baseParams = {
        radius = radius,
        probeRadius = tonumber(profile.targetProbeRadiusM)
            or Recovery.DEFAULTS.structuralProbeRadiusM,
        targetAmountBase = tonumber(profile.targetAmount)
            or Recovery.DEFAULTS.structuralTargetAmount,
        targetAmountMax = tonumber(profile.targetAmountMax)
            or Recovery.DEFAULTS.structuralTargetAmountMax,
        targetStrength = tonumber(profile.targetStrength)
            or Recovery.DEFAULTS.structuralTargetStrength,
        targetHardness = tonumber(profile.targetHardness)
            or Recovery.DEFAULTS.structuralTargetHardness,
        maxStructuralPulses = tonumber(profile.maxStructuralPulses)
            or Recovery.DEFAULTS.maxStructuralPulses,
        toolProfileId = tostring(profile.id or "CULTIVATOR")
    }

    local nowMs = g_currentMission ~= nil and g_currentMission.time or 0
    cleanupOldStamps(nowMs)
    protectWorkArea(g, nowMs)
    -- Tillage may prepare a worked field even when the SHADOW profile has
    -- no real RE rut to grade. Retire only its VOLATILE model exposure
    -- within the verified GIANTS processed footprint; never mark a native
    -- height as recovered or change saved SpatialHistory ownership.
    if RealismExtensionsConfig~=nil
        and RealismExtensionsConfig.modules~=nil
        and RealismExtensionsConfig.modules.TerrainPermanentActuator=="SHADOW"
        and runtime.absoluteShadow~=nil
        and type(runtime.absoluteShadow.onWorkedArea)=="function" then
        local ok=pcall(runtime.absoluteShadow.onWorkedArea,
            runtime.absoluteShadow,g)
        if not ok then
            runtime.stats=runtime.stats or {}
            runtime.stats.absoluteShadowTillageErrors=
                (runtime.stats.absoluteShadowTillageErrors or 0)+1
        end
    end
    if RealismExtensionsConfig ~= nil
        and RealismExtensionsConfig.modules ~= nil
        and RealismExtensionsConfig.modules.TerrainCausalRecovery == true then
        -- An unavailable journal MUST NOT silently fall back to the legacy
        -- R1/R7 TARGET algorithm when causal recovery was explicitly selected.
        -- It is safer to produce no recovery than to grade unknown geography.
        if RealismExtensionsTerrainCausalRecovery ~= nil
            and RealismExtensionsTerrainCausalRecovery.enabled() then
            RealismExtensionsTerrainCausalRecovery.observeWorkedArea(g, profile)
        end
        return
    end
    local points = buildHistoryGuidedPoints(
        runtime.history,
        g,
        radius,
        nowMs,
        profile.targetSpacingFactor,
        profile.maxBrushesPerWorkArea
    )
    Recovery.stats.coveragePoints =
        Recovery.stats.coveragePoints + #points
    profileStat(profile, "workAreas", 1)
    profileStat(profile, "intentPoints", #points)

    for _, point in ipairs(points) do
        local key = stampKey(point.x, point.z)
        -- Only count causal cells seen in the current physical pass.
        -- Never use this metric to gate TARGET or replace the R6 cooldown.
        if RealismExtensionsTerrainPassTracker ~= nil then
            RealismExtensionsTerrainPassTracker.observeCausalCell(
                vehicle, operationKind, key
            )
        end
        if not stampAvailable(key, nowMs) then
            Recovery.stats.stampSkips =
                Recovery.stats.stampSkips + 1
        else
            -- Work-area callbacks only authorize a causal patch. Execution is
            -- deferred so the controller can serialize, re-measure and apply
            -- exactly one fresh command at a time.
            local pointParams = {
                radius = baseParams.radius,
                probeRadius = baseParams.probeRadius,
                causalAuthorized = true,
                targetAmount = baseParams.targetAmountBase,
                targetAmountBase = baseParams.targetAmountBase,
                targetAmountMax = baseParams.targetAmountMax,
                targetStrength = baseParams.targetStrength,
                targetHardness = baseParams.targetHardness,
                maxStructuralPulses = baseParams.maxStructuralPulses,
                toolProfileId = baseParams.toolProfileId,
                targetNoops = 0
            }
            if scheduleDeferred(
                point, key, pointParams, nowMs, "STRUCTURAL", 1
            ) then
                Recovery.stats.structuralScheduled =
                    Recovery.stats.structuralScheduled + 1
                profileStat(profile, "targetScheduled", 1)
            end
        end
    end
end

local function processTillageArea(
    vehicle,
    superFunc,
    workArea,
    dt,
    operationKind
)
    Recovery.stats.workAreaCalls = Recovery.stats.workAreaCalls + 1

    local nowMs = g_currentMission ~= nil and g_currentMission.time or 0
    local workApi = RealismExtensionsTerrainWorkContext
    local pre = nil
    if workApi ~= nil then
        if operationKind == "PLOW"
            and type(workApi.capturePlowPre) == "function" then
            pre = workApi.capturePlowPre(vehicle, nowMs)
        elseif type(workApi.captureCultivatorPre) == "function" then
            pre = workApi.captureCultivatorPre(vehicle, nowMs)
        end
    end

    local preWorking = pre ~= nil and pre.potentiallyWorking == true

    if preWorking then
        markActiveCombination(vehicle, nowMs)
        Recovery.stats.preSuperActiveMarks =
            Recovery.stats.preSuperActiveMarks + 1
    end

    local changedArea, processedArea = superFunc(vehicle, workArea, dt)

    local operation = nil
    if workApi ~= nil then
        if operationKind == "PLOW"
            and type(workApi.capturePlowPost) == "function" then
            operation = workApi.capturePlowPost(
                vehicle,
                workArea,
                changedArea,
                processedArea,
                nowMs,
                pre
            )
        elseif type(workApi.captureCultivatorPost) == "function" then
            operation = workApi.captureCultivatorPost(
                vehicle,
                workArea,
                changedArea,
                processedArea,
                nowMs,
                pre
            )
        end
    end

    -- Observation-only: no change to recovery scheduling or native terrain.
    local passId
    if enabled() and RealismExtensionsTerrainPassTracker ~= nil then
        passId=RealismExtensionsTerrainPassTracker.observe(
            operation or {
                vehicle = vehicle,
                operationKind = operationKind,
                nowMs = nowMs,
                physicallyWorking = false
            }
        )
    end

    local physicallyWorking = operation ~= nil
        and operation.physicallyWorking == true

    if physicallyWorking then
        Recovery.stats.physicalWorkAreaCalls =
            Recovery.stats.physicalWorkAreaCalls + 1

        local changedUnits = operation.changedArea
        local processedUnits = operation.processedArea
        Recovery.stats.changedAreaUnits =
            Recovery.stats.changedAreaUnits + changedUnits
        Recovery.stats.processedAreaUnits =
            Recovery.stats.processedAreaUnits + processedUnits

        if changedUnits <= 0 and processedUnits > 0 then
            Recovery.stats.repeatAreaUnits =
                Recovery.stats.repeatAreaUnits + processedUnits
        end

        if not preWorking then
            markActiveCombination(vehicle, nowMs)
        end

        if operation.changedArea > 0 then
            Recovery.stats.changedWorkAreaCalls =
                Recovery.stats.changedWorkAreaCalls + 1
        else
            Recovery.stats.repeatWorkAreaCalls =
                Recovery.stats.repeatWorkAreaCalls + 1
        end

        if operation.processedArea > 0 then
            Recovery.stats.workedAreaCalls =
                Recovery.stats.workedAreaCalls + 1
            Recovery.stats.areaPositiveCalls =
                Recovery.stats.areaPositiveCalls + 1

            local perfStarted = RealismExtensionsTerrainPerformance ~= nil
                and RealismExtensionsTerrainPerformance.begin() or nil

            local mods=RealismExtensionsConfig and RealismExtensionsConfig.modules
            local rt=RealismExtensionsTerrainRuntime
            local shadow=RealismExtensionsTerrainWorkedPatchShadow
            if g_server~=nil and enabled() and mods
                and mods.TerrainPermanentActuator=="SHADOW"
                and rt and rt.geometryJournal and shadow and passId~=nil then
                local ok=pcall(shadow.observe,operation,passId,rt.geometryJournal)
                if not ok then
                    Recovery.stats.workedPatchShadowErrors=
                        (Recovery.stats.workedPatchShadowErrors or 0)+1
                end
            end
            local career=RealismExtensionsTerrainCareerMainAdmission
            if g_server~=nil and enabled() and passId~=nil and career then
                career.observeWork(operation,passId)
            end
            local cal=RealismExtensionsTerrainAbsoluteSetterCalibration
            if g_server~=nil and enabled() and passId~=nil
                and cal and cal.observeWorkedTrial then
                local ok=pcall(cal.observeWorkedTrial,operation,passId)
                if not ok then
                    Recovery.stats.workedTrialObserveErrors=
                        (Recovery.stats.workedTrialObserveErrors or 0)+1
                    cal.resetWorkedTrial()
                end
            end
            recoverWorkedArea(
                vehicle,
                workArea,
                operation.processedArea,
                operation.toolProfile
                    or resolveToolProfile(vehicle, operationKind),
                operationKind
            )

            if RealismExtensionsTerrainPerformance ~= nil then
                RealismExtensionsTerrainPerformance.finish(
                    "recovery",
                    perfStarted
                )
            end
        end
    end

    return changedArea, processedArea
end

function Recovery.processCultivatorArea(vehicle, superFunc, workArea, dt)
    return processTillageArea(
        vehicle,
        superFunc,
        workArea,
        dt,
        "CULTIVATOR"
    )
end

function Recovery.processPlowArea(vehicle, superFunc, workArea, dt)
    return processTillageArea(
        vehicle,
        superFunc,
        workArea,
        dt,
        "PLOW"
    )
end

function Recovery.getDiagnostics()
    local out = {}
    for k, v in pairs(Recovery.stats) do out[k] = v end
    out.deferredCount = Recovery.deferredCount or 0
    out.structuralInFlight = Recovery.structuralInFlightKey ~= nil
        and 1 or 0
    out.structuralInFlightMode = Recovery.structuralInFlightMode
    if RealismExtensionsTerrainPassTracker ~= nil then
        local pass = RealismExtensionsTerrainPassTracker.getDiagnostics()
        out.passStarted = pass.passStarted
        out.passCompleted = pass.passCompleted
        out.passActive = pass.passActive
        out.passLast = pass.passLast
    end
    return out
end

function Recovery.prerequisitesPresent(specializations)
    local hasCultivator = Cultivator ~= nil
        and SpecializationUtil.hasSpecialization(Cultivator, specializations)
    local hasPlow = Plow ~= nil
        and SpecializationUtil.hasSpecialization(Plow, specializations)
    return hasCultivator or hasPlow
end

function Recovery.registerOverwrittenFunctions(vehicleType)
    local byName = vehicleType ~= nil
        and vehicleType.specializationsByName or nil

    if type(byName) == "table" and byName["cultivator"] ~= nil then
        SpecializationUtil.registerOverwrittenFunction(
            vehicleType,
            "processCultivatorArea",
            Recovery.processCultivatorArea
        )
    end

    if type(byName) == "table" and byName["plow"] ~= nil then
        SpecializationUtil.registerOverwrittenFunction(
            vehicleType,
            "processPlowArea",
            Recovery.processPlowArea
        )
    end
end
