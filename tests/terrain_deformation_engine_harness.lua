SpecializationUtil = {
    hasSpecialization = function() return true end,
    registerEventListener = function() end
}
Wheels = {}
g_currentModDirectory = ""
g_currentModName = "FS25_RealismExtensions"

g_specializationManager = {
    getSpecializationByName = function() return {} end,
    addSpecialization = function() error("should not add in harness") end
}
TypeManager = { validateTypes = function() end }
Utils = {
    appendedFunction = function(base, appended)
        return function(...)
            if base ~= nil then base(...) end
            return appended(...)
        end
    end
}

RealismExtensionsConfig = {
    diagnostics = { verbose = true },
    modules = { TerrainDeformation = true, TerrainRecovery = true, TerrainPlasticYield = true }
}

g_currentMission = { time = 1000 }
local contexts = 0
RealismExtensionsState = {
    getWheelContext = function(vehicle, wheel)
        contexts = contexts + 1
        return {
            contextVersion=1,
            grounded=true,
            soilContact=true,
            worldX=wheel.testX,
            worldZ=0,
            structuralRadiusM=0.8,
            supportWidthM=0.6,
            wheelLoadN=20000,
            wheelLoadMeasured=true,
            tirePressureBar=1.0,
            physicalGroundWetness=0.8,
            groundMudPotential=0.7,
            hardFrozen=false,
            speedKph=5,
            wheelSurfaceSpeedMps=2,
            longitudinalSlip=0.3,
            lateralSlip=0.05,
            sinkDepthM=0.02,
            sinkSeverity=0.025
        }
    end
}

RealismExtensionsFootprintModel = {
    compute = function(context)
        return {
            available=true,
            supportWidthM=0.6,
            footprintLengthM=0.4,
            structuralRadiusM=0.8,
            groundPressurePa=100000
        }
    end
}

local lastModelOptions=nil
local lastResponseDtMs=0
RealismExtensionsTerrainResponseModel = {
    compute = function(context, footprint, history, dt, options)
        lastModelOptions=options
        lastResponseDtMs=dt
        local previous = history and history.rutDepthM or 0
        return {
            available=true,
            rutDepthM=previous + 0.005,
            rutWidthM=0.6,
            nextHistory={
                rutDepthM=previous + 0.005,
                longitudinalShearDistanceM=(history and history.longitudinalShearDistanceM or 0)+0.01,
                lateralShearDistanceM=0,
                passCount=(history and history.passCount or 0)+1
            }
        }
    end
}

dofile("scripts/terrain/LoadedContactRegistry.lua")
dofile("scripts/terrain/TerrainActorPolicy.lua")
dofile("scripts/terrain/SurfaceResponse.lua")
dofile("scripts/terrain/SpatialHistory.lua")
dofile("scripts/terrain/TerrainWriter.lua")
dofile("scripts/terrain/TerrainWheelPathContinuity.lua")

local enqueued = 0
RealismExtensionsTerrainRuntime = {
    history = RealismExtensionsSpatialHistory.new({cellSizeM=0.2,maxCells=100}),
    writer = {
        options = { minDepthM = 0.0004 },
        enqueue = function(self, brush)
            enqueued = enqueued + 1
            return true
        end
    }
}

RealismExtensionsTerrainRecovery = {
    protected = false,
    active = false,
    isRecentlyCultivated = function(x,z,nowMs)
        return RealismExtensionsTerrainRecovery.protected == true
    end,
    isRutGenerationSuppressed = function(vehicle,nowMs)
        return RealismExtensionsTerrainRecovery.active == true
    end
}

dofile("scripts/terrain/TerrainDeformationEngine.lua")


-- Central crest diagnostic must be slope-invariant: a planar cross-slope
-- should produce ~0 crest, while a raised center should be measured directly.
local flatSlope = RealismExtensionsTerrainDeformationEngine.computeCentralTerrainCrest(
    {x=-1,z=0},
    {x=1,z=0},
    function(x,z) return 0.1 * x end
)
assert(flatSlope ~= nil)
assert(math.abs(flatSlope.crestHeightM) < 0.000001)
assert(math.abs(flatSlope.axleSpanM - 2.0) < 0.000001)

local centerRidge = RealismExtensionsTerrainDeformationEngine.computeCentralTerrainCrest(
    {x=-1,z=0},
    {x=1,z=0},
    function(x,z)
        if math.abs(x) < 0.001 then return 0.12 end
        return 0
    end
)
assert(centerRidge ~= nil)
assert(math.abs(centerRidge.crestHeightM - 0.12) < 0.000001)

local wheelA = { physics = {}, testX = 0 }
local wheelB = { physics = {}, testX = 0.5 }
local bodySpeedKph = 5
local vehicle = {
    isServer = true,
    spec_wheels = { wheels = { wheelA, wheelB } },
    getWheels = function(self) return self.spec_wheels.wheels end,
    getLastSpeed = function(self) return bodySpeedKph end
}

RealismExtensionsTerrainDeformationEngine.onLoad(vehicle)
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle, 250)

assert(contexts == 2)
assert(enqueued == 2)
assert(RealismExtensionsTerrainRuntime.history.count == 2)
local contactStats=RealismExtensionsLoadedContactRegistry.getStats(0)
assert(contactStats.activeContacts==2)
assert(contactStats.maxLoadN>=20000)

-- Exercise the actual specialization's passive bridge call rather than
-- only unit-testing the bridge in isolation. The harness wheels have no
-- native shape/scales; observe() must never write, allocate a brush, or
-- prevent the normal terrain update from proceeding.
dofile("scripts/terrain/TerrainNativeWheelBridge.lua")
RealismExtensionsConfig.modules.NativeWheelDisplacementObservation=true

-- Move each wheel forward: only this vehicle's two wheels are processed.
wheelA.testX = 0.4
wheelB.testX = 0.9
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle, 250)
assert(contexts == 4)
assert(enqueued > 2)
assert(RealismExtensionsTerrainNativeWheelBridge.stats.samples==2)
assert(RealismExtensionsTerrainNativeWheelBridge.stats.scaleUnavailable==2)
RealismExtensionsConfig.modules.NativeWheelDisplacementObservation=false

-- A reset-to-shop / teleport must not interpolate old wheel X to new X.
-- Exactly one sample is allowed at each observed current wheel location.
local beforeTeleportWrites=enqueued
wheelA.testX=100.4
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle,250)
assert((RealismExtensionsTerrainRuntime.stats.wheelPathResets or 0)>=1)
assert(enqueued-beforeTeleportWrites<=2)
-- The next ordinary measurement cannot reconnect the old 0.4m point.
wheelA.testX=100.6
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle,250)
assert((RealismExtensionsTerrainRuntime.stats.wheelPathResets or 0)>=1)

-- A paused frame is unknown wheel-contact time, not additional shear.
wheelA.testX=101
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle,5000)
assert(lastResponseDtMs<=RealismExtensionsTerrainDeformationEngine.DEFAULTS.sampleIntervalMs)
assert((RealismExtensionsTerrainRuntime.stats.wheelPathResets or 0)>=3)

-- Stationary wheelspin must still pass the cheap gate: body at rest, wheel
-- surface moving. This is the "tractor against a pillar" class of scenario.
bodySpeedKph = 0
wheelA.physics.mrLastWheelSpeed = 2.5
wheelB.physics.mrLastWheelSpeed = 2.5
local beforeStationary = contexts
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle, 250)
assert(contexts == beforeStationary + 2)
assert((RealismExtensionsTerrainRuntime.stats.stationaryWheelspinCandidates or 0) >= 2)
assert((RealismExtensionsTerrainRuntime.stats.stationaryContactSamples or 0) >= 2)

-- A stationary, non-spinning but still loaded wheel must remain in the
-- recovery safety registry. Only the low-cadence contact refresh should query
-- the provider; ordinary rut processing remains activity-gated.
wheelA.physics.mrLastWheelSpeed = 0
wheelB.physics.mrLastWheelSpeed = 0
local beforeGuardRefresh = contexts
local beforeGuardRefreshWrites = enqueued
for _ = 1, 3 do
    g_currentMission.time = g_currentMission.time + 250
    RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle, 250)
end
assert(contexts == beforeGuardRefresh)
g_currentMission.time = g_currentMission.time + 250
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle, 250)
assert(contexts == beforeGuardRefresh + 2)
assert(enqueued == beforeGuardRefreshWrites)
assert((RealismExtensionsTerrainRuntime.stats.loadedContactRefreshes or 0) >= 2)
assert((RealismExtensionsTerrainRuntime.stats.loadedContactRefreshOnly or 0) >= 2)
assert(RealismExtensionsLoadedContactRegistry.getStats(g_currentMission.time).activeContacts == 2)

-- An actively working repair implement suppresses RE rut writing for the whole
-- combination before spatial protection is even needed.
bodySpeedKph = 5
RealismExtensionsTerrainRecovery.active = true
wheelA.testX = 1.0
wheelB.testX = 1.5
local beforeActiveContexts = contexts
local beforeActiveEnqueued = enqueued
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle,250)
assert(contexts == beforeActiveContexts + 2)
assert(enqueued == beforeActiveEnqueued)
assert((RealismExtensionsTerrainRuntime.stats.activeCultivatorRutSkips or 0) >= 2)
RealismExtensionsTerrainRecovery.active = false

-- A freshly cultivated strip owns its final geometry. Wheel/Mud physics may
-- continue upstream, but RE must not write a new persistent rut in that patch.
bodySpeedKph = 5
RealismExtensionsTerrainRecovery.protected = true
wheelA.testX = 1.2
wheelB.testX = 1.7
local beforeProtectedContexts = contexts
local beforeProtectedEnqueued = enqueued
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle,250)
assert(contexts == beforeProtectedContexts + 2)
assert(enqueued == beforeProtectedEnqueued)
assert((RealismExtensionsTerrainRuntime.stats.cultivationProtectionSkips or 0) >= 2)
RealismExtensionsTerrainRecovery.protected = false

-- AI field work keeps normal load-driven terrain consequences while
-- receiving only the anti-pathology model overrides for steering/slip.
RealismExtensionsTerrainRecovery.active = false
RealismExtensionsTerrainRecovery.protected = false
bodySpeedKph = 5
vehicle.getIsAIActive = function() return true end
vehicle.getIsFieldWorkActive = function() return true end
vehicle.getAIFieldWorkerIsTurning = function() return false end
wheelA.testX = 1.6
wheelB.testX = 2.1
local beforeAIStraight = enqueued
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle,250)
assert(enqueued > beforeAIStraight)
assert(lastModelOptions ~= nil)
assert(lastModelOptions.plasticYieldEnabled == true)
assert(lastModelOptions.surfaceCategory == "FIELD")
assert(lastModelOptions.longitudinalPassWeight==nil)
assert(lastModelOptions.lateralPassWeight==nil)
assert(lastModelOptions.plasticSinkSlipBoost==nil)
assert((RealismExtensionsTerrainRuntime.stats.actorBrushes_AI_FIELD or 0)>=2)

-- A GIANTS field-worker turn is navigation geometry, not player-authored
-- driving. Context/footprint remain alive but no persistent rut is written.
vehicle.getAIFieldWorkerIsTurning = function() return true end
wheelA.testX = 2.0
wheelB.testX = 2.5
local beforeAITurnContexts = contexts
local beforeAITurn = enqueued
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle,250)
assert(contexts == beforeAITurnContexts + 2)
assert(enqueued == beforeAITurn)
assert((RealismExtensionsTerrainRuntime.stats.actorSuppressed_AI_TURN or 0)>=2)

-- A blocked AI worker may spin while its drive strategy recovers. Do not turn
-- that waiting time into permanent excavation.
vehicle.getAIFieldWorkerIsTurning = function() return false end
bodySpeedKph = 0
wheelA.physics.mrLastWheelSpeed = 2.5
wheelB.physics.mrLastWheelSpeed = 2.5
local beforeAISpinContexts = contexts
local beforeAISpin = enqueued
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle,250)
assert(contexts == beforeAISpinContexts + 2)
assert(enqueued == beforeAISpin)
assert((RealismExtensionsTerrainRuntime.stats.actorSuppressed_AI_STATIONARY_SPIN or 0)>=2)

-- Return to player semantics for the remaining module/client gates.
vehicle.getIsAIActive = nil
vehicle.getIsFieldWorkActive = nil
vehicle.getAIFieldWorkerIsTurning = nil
bodySpeedKph = 5
wheelA.physics.mrLastWheelSpeed = 0
wheelB.physics.mrLastWheelSpeed = 0
local afterActorPolicyContexts = contexts

-- Disabled module means zero further provider calls.
RealismExtensionsConfig.modules.TerrainDeformation = false
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle, 250)
assert(contexts == afterActorPolicyContexts)

-- Client vehicles never write terrain.
RealismExtensionsConfig.modules.TerrainDeformation = true
vehicle.isServer = false
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle, 250)
assert(contexts == afterActorPolicyContexts)

-- Causal journal path: accepting the queue MUST NOT create physical debt.
-- The second wheel is deliberately distant to avoid vertex overlap.
dofile("scripts/terrain/TerrainGeometryJournal.lua")
local liveHeights={}
local function heightKey(x,z)
    return string.format("%.1f:%.1f",x,z)
end
local sampleHeight=function(x,z)
    return liveHeights[heightKey(x,z)] or 100
end
local journal=RealismExtensionsTerrainGeometryJournal.new(
    42,{unitM=1,sample=sampleHeight}
)
RealismExtensionsTerrainRuntime.geometryJournal=journal
RealismExtensionsConfig.modules.TerrainGeometryJournal=true
local callbacks={}
RealismExtensionsTerrainRuntime.writer={
    options={minDepthM=0.0004},
    enqueue=function(self,brush)
        assert(type(brush.onApplied)=="function")
        callbacks[#callbacks+1]=brush
        return true
    end
}
TerrainDeformation={STATE_SUCCESS=1}
vehicle.isServer=true
wheelA.testX=20
wheelB.testX=100
-- Reset motion anchors: moving from the earlier 2m positions is a
-- teleport in this harness, not a continuous tire rut.
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelA].lastX=nil
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelA].lastZ=nil
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelB].lastX=nil
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelB].lastZ=nil
bodySpeedKph=5
g_currentMission.time=g_currentMission.time+1000
local historyBefore=RealismExtensionsTerrainRuntime.history.count
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle,250)
assert(#callbacks==2)
assert(RealismExtensionsTerrainRuntime.history.count==historyBefore)
assert(journal.pendingCount==2, "journal pending="..tostring(journal.pendingCount).." active="..tostring((function() local n=0 for _ in pairs(journal.pendingByLogicalKey) do n=n+1 end return n end)()))
local requeued=#callbacks
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle,250)
assert(#callbacks==requeued) -- still pending: no duplicate native jobs
callbacks[1].onApplied(false) -- failed submit/engine: no debt
assert(journal.pendingCount==1)
assert(RealismExtensionsTerrainRuntime.history.count==historyBefore)
liveHeights[heightKey(100,0)]=99.988
callbacks[2].onApplied(1)
assert(journal.pendingCount==0)
-- The 12mm observation is EXCESSIVE relative to the submitted 3mm.
-- Do not claim somebody else's possibly concurrent native movement,
-- and do not automatically authorize restoration of that height.
assert(RealismExtensionsTerrainRuntime.history.count==historyBefore)
assert(RealismExtensionsTerrainRuntime.history:get(100,0)==nil)
assert(journal.observations["100:0"].owned==false)
assert(journal:getRecoverablePoint(100,0)==nil)
assert((journal.stats.anomalousCompletedFootprints or 0)==1)
-- The simulated native result moved 12mm despite a 3mm maximum command.
-- This event must be measured from the callback, not inferred from intent.
assert((RealismExtensionsTerrainRuntime.stats.nativeMeasuredExcessEvents or 0)==1)
assert((RealismExtensionsTerrainRuntime.stats.nativeMeasuredLowerMaxSumM or 0)>=0.0119)
assert((RealismExtensionsTerrainRuntime.stats.nativeMeasuredRequestedSumM or 0)<=0.00301)
local countAfter=RealismExtensionsTerrainRuntime.history.count
callbacks[2].onApplied(1) -- duplicate callback ignored by journal
assert(RealismExtensionsTerrainRuntime.history.count==countAfter)
-- Note: the existing logger sees this case as failed journal confirmation.

-- A clean <=3mm native change remains eligible for verified ownership
-- and physical debt, proving that the new mismatch gate is not blanket
-- disabling causal journaling.
wheelA.testX=140
wheelB.testX=160
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelA].lastX=nil
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelB].lastX=nil
g_currentMission.time=g_currentMission.time+1000
local beforeClean=#callbacks
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle,250)
assert(#callbacks==beforeClean+2)
callbacks[beforeClean+1].onApplied(false)
liveHeights[heightKey(160,0)]=99.997
callbacks[beforeClean+2].onApplied(1)
assert(RealismExtensionsTerrainRuntime.history.count==historyBefore+1)
assert(journal.observations["160:0"].owned==true)
assert(journal.observations["160:0"].preREHeightM==100)
-- Any subsequent repair still requires a distinct causal recovery test.

-- Excessive native movement quarantines all further causal wheel
-- excavation in this game session. This is an experimental save-safety gate,
-- NOT a claim that the native actuator's amplification is fixed.
RealismExtensionsConfig.modules.TerrainCausalRecovery=true
wheelA.testX=220
wheelB.testX=320
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelA].lastX=nil
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelA].lastZ=nil
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelB].lastX=nil
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelB].lastZ=nil
g_currentMission.time=g_currentMission.time+1000
local preFault=#callbacks
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle,250)
assert(#callbacks==preFault+2)
callbacks[preFault+1].onApplied(false)
-- A parallel GIANTS queue job is visible *as a submission*, but without a
-- per-brush area we MUST NOT claim it dug the measured rut.
local recordedInfo={}
RealismExtensionsDiagnostics={
    info=function(message)
        recordedInfo[#recordedInfo+1]=message
    end
}
RealismExtensionsTerrainNativeQueueProbe={
    enabled=true,stats={externalDuringREPending=7}
}
RealismExtensionsTerrainNativeSpatialProbe={
    owner={},stats={
        directDuringREPending=4,
        spatialOverlapQueue=8,
        spatialOverlapDirect=10
    }
}
callbacks[preFault+2].onSubmitted()
RealismExtensionsTerrainNativeQueueProbe.stats.externalDuringREPending=8
RealismExtensionsTerrainNativeSpatialProbe.stats.directDuringREPending=6
RealismExtensionsTerrainNativeSpatialProbe.stats.spatialOverlapQueue=9
RealismExtensionsTerrainNativeSpatialProbe.stats.spatialOverlapDirect=12
liveHeights[heightKey(320,0)]=99.945
-- Native displacement volume is an independent callback measurement.
callbacks[preFault+2].onApplied(1,nil,nil,nil,0.00014)
local anomalyLog=false
for _,line in ipairs(recordedInfo) do
    if line:find("TerrainNativeQuarantine",1,true)
        and line:find("nativeCallbackVolumeM3=0.0001400",1,true)
        and line:find("nominalCylinderM3=",1,true)
        and line:find("volumeRatio=",1,true)
        and line:find("otherQueuedWhilePending=1",1,true)
        and line:find("otherDirectWhilePending=2",1,true)
        and line:find("overlappingQueueBrushes=1",1,true)
        and line:find("overlappingDirectBrushes=2",1,true) then
        anomalyLog=true
    end
end
assert(anomalyLog==true)
RealismExtensionsTerrainNativeQueueProbe=nil
RealismExtensionsTerrainNativeSpatialProbe=nil
RealismExtensionsDiagnostics=nil
assert(RealismExtensionsTerrainRuntime.nativeDamageQuarantined==true)
assert((RealismExtensionsTerrainRuntime.stats.nativeAmplitudeQuarantineTriggers or 0)==1)
assert(journal.pendingCount==0)
assert(journal.observations["320:0"].owned==false)
assert(journal:getRecoverablePoint(320,0)==nil)
assert(RealismExtensionsTerrainRuntime.history:get(320,0)==nil)

-- Even before the writer flushes queued wheels, the no-more-writes gate
-- should block new wheel samples from introducing further native requests.
wheelA.testX=400
wheelB.testX=500
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelA].lastX=nil
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelB].lastX=nil
g_currentMission.time=g_currentMission.time+1000
local preBlocked=#callbacks
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle,250)
assert(#callbacks==preBlocked)
assert((RealismExtensionsTerrainRuntime.stats.nativeAmplitudeQuarantineSkips or 0)>=1)
RealismExtensionsTerrainRuntime.nativeDamageQuarantined=false

-- A missing native journal is NOT permission to fall back to pre-callback
-- geometry debt when causal restoration is requested.
RealismExtensionsConfig.modules.TerrainCausalRecovery=true
RealismExtensionsTerrainRuntime.geometryJournal=nil
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelA].lastX=nil
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelB].lastX=nil
wheelA.testX=30
wheelB.testX=120
g_currentMission.time=g_currentMission.time+1000
local beforeUnavailable=#callbacks
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle,250)
assert(#callbacks==beforeUnavailable)
assert((RealismExtensionsTerrainRuntime.stats.geometryJournalFailClosed or 0)>0)
RealismExtensionsConfig.modules.TerrainCausalRecovery=false

-- Observe-only mode must be enforced in the REAL vehicle-specialization
-- path before any history or native writer enqueue, even with no journal.
RealismExtensionsTerrainControlledWriteTrial={
    enabled=function()return true end,
    isArmed=function()return false end
}
local observedPatch={context=0,eligible=0}
RealismExtensionsTerrainGeometryProbe={
    observeWheelContact=function(x,z,stage)
        assert(type(x)=="number" and type(z)=="number")
        observedPatch[stage]=(observedPatch[stage] or 0)+1
    end
}
bodySpeedKph=5
RealismExtensionsTerrainRecovery.active=false
RealismExtensionsTerrainRecovery.protected=false
wheelA.testX=610
wheelB.testX=650
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelA].lastX=nil
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelB].lastX=nil
g_currentMission.time=g_currentMission.time+1000
local beforeObserveWrites=#callbacks
local beforeObserveHistory=RealismExtensionsTerrainRuntime.history.count
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle,250)
assert(#callbacks==beforeObserveWrites)
assert(RealismExtensionsTerrainRuntime.history.count==beforeObserveHistory)
assert((RealismExtensionsTerrainRuntime.stats.trialReadOnlyWheelSamples or 0)>=1)
assert(observedPatch.context>=1 and observedPatch.eligible>=1)

-- Regression: while an armed one-shot targets a different marked patch,
-- off-site wheels must not enter journals, mutate logical history or queue
-- a writer callback even when the model requests plastic yield.
RealismExtensionsTerrainControlledWriteTrial={
    enabled=function()return true end,
    isArmed=function()return true end,
    isWithinMarkedRegion=function(x,z)return false end
}
wheelA.testX=690
wheelB.testX=710
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelA].lastX=nil
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelB].lastX=nil
g_currentMission.time=g_currentMission.time+1000
local beforeOffsiteHistory=RealismExtensionsTerrainRuntime.history.count
local beforeOffsiteWrites=#callbacks
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle,250)
assert(#callbacks==beforeOffsiteWrites)
assert(RealismExtensionsTerrainRuntime.history.count==beforeOffsiteHistory)
assert((observedPatch.outsideTrial or 0)>=1)
RealismExtensionsTerrainControlledWriteTrial=nil
RealismExtensionsTerrainGeometryProbe=nil

-- Even without the experimental console profile, the branch-wide SHADOW
-- policy must independently refuse geometry and history writes. It still
-- passes valid model targets to the pure absolute-height planner.
local shadowObservations=0
RealismExtensionsTerrainRuntime.absoluteShadow={
    getModelHistory=function(self,key,x,z,realHistory)
        return realHistory
    end,
    observe=function(self,key,x,z,target,baseline,nextHistory)
        assert(type(key)=="string")
        assert(type(x)=="number" and type(z)=="number")
        assert(target>=0 and baseline>=0)
        shadowObservations=shadowObservations+1
    end
}
RealismExtensionsConfig.modules.TerrainPermanentActuator="SHADOW"
wheelA.testX=730
wheelB.testX=750
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelA].lastX=nil
vehicle[RealismExtensionsTerrainDeformationEngine.SPEC_FIELD]
    .states[wheelB].lastX=nil
g_currentMission.time=g_currentMission.time+1000
local shadowHistory=RealismExtensionsTerrainRuntime.history.count
local shadowNative=#callbacks
RealismExtensionsTerrainDeformationEngine.onUpdate(vehicle,250)
assert(shadowObservations>0)
assert(lastModelOptions.surfaceDeformability01~=nil
    and lastModelOptions.surfaceDeformability01>0 and lastModelOptions.surfaceDeformability01<=1)
assert(#callbacks==shadowNative)
assert(RealismExtensionsTerrainRuntime.history.count==shadowHistory)
RealismExtensionsConfig.modules.TerrainPermanentActuator=nil
RealismExtensionsTerrainRuntime.absoluteShadow=nil

RealismExtensionsTerrainDeformationEngine.onDelete(vehicle)
assert(RealismExtensionsLoadedContactRegistry.getStats(0).activeContacts==0)

print("terrain_deformation_engine_harness: OK")
