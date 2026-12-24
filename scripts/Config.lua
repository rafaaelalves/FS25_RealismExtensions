RealismExtensionsConfig = {
    version = "0.0.1.7",
    -- Explicitly NOT the production main release profile.
    releaseChannel = "terrain-integrated-playtest",
    diagnostics = {
        -- development: causal runtime telemetry enabled for active research.
        -- stabilization: retain cheap health/perf telemetry, reduce research noise.
        -- minimal: errors/startup identity only.
        profile = "stabilization",
        -- Full historical research trace remains opt-in via verbose=true.
        verbose = false,
        ptoWorkerEvents = true,
        windowMs = 60000,
        causalWindows = true,
        writerAttribution = true,
        -- Bounded per-operation causal samples (12 TARGET, 18 rut max).
        targetOutcomeSamples = false,
        rutCausalSamples = false,
        expensiveGeometry = false,
        performanceTiming = false
    },
    ptoHud = {
        enabled = true,
        -- Pixel-space layout relative to the vanilla speed-gauge centre.
        -- RMS uses the same anchor for its dashboard additions, so this stays
        -- independent from RMS internals while fitting the same cluster.
        offsetXPx = -53,
        offsetYPx = -11,
        iconWidthPx = 30,
        iconHeightPx = 18.75,
        modeTextSizePx = 9,
        modeTextGapPx = 5,
        showEstimatedRpm = true,
        showUnlinkedPowerHint = true,
        rpmTextSizePx = 8,
        rpmTextGapPx = 3,
        rpmSmoothingMs = 350,

        -- Advisory presentation only: no PTO physics or vehicle control is
        -- changed when this threshold is exceeded.
        transportWarningKph = 25,
        warningBlinkIntervalMs = 600
    },
    -- Explicit opt-in for the copied-save gameplay candidate only.
    -- Never infer COPY from a save slot number or map name. The operator
    -- supplies the exact mission map ID, full save directory and measured
    -- MAIN quantum; no setting is enabled or populated by default.
    terrainCareerPlaytest = {
        enabled = false,
        continuous = true,
        -- Optional stronger MAIN research envelope. Still requires
        -- explicit exact copied-save authorization. Standard is default.
        strong = false,
        confirmation = "",
        mapId = "",
        savegameDirectory = "",
        quantumM = nil
    },
    modules = {
        -- Read-only discovery/witness in this experimental branch.
        -- Passive regional capture on owned soil is independent of MAIN COPY
        -- authorization. It records raw observations, never restores geometry.
        -- FINE edits require separate explicit COPY commands. No automatic replay.
        TerrainFineDensityResearch = true,
        TerrainFineRegionalPassiveObservation = true,
        PTOControl = true,
        TerrainDeformation = true,
        -- OBSERVATION ONLY: record the native fine wheel-displacement
        -- capability/scale without changing physics or geometry.
        NativeWheelDisplacementObservation = true,
        -- Manual research toggle only. Two independent pass-through hooks:
        -- shared native queue and GIANTS TerrainDeformation brush/apply
        -- methods, to detect direct jobs (TerraFarm-like) and footprint
        -- overlap candidates. No physical writes, NEVER source proof.
        TerrainQueueSubmissionProbe = false,
        -- Integrated playtest: defaults to OBSERVE ONLY. Native MAIN
        -- transactions require explicit copied-save authorization.
        -- Intended for a disposable save, not production.
        TerrainControlledWriteTrial = true,
        -- Passive research: predict how much geometry would accumulate on
        -- 1m MAIN vertices. NO writes and no assumed map height quantum.
        TerrainAbsoluteHeightShadow = true,
        -- Never re-enable the disproportional additive wheel writer simply
        -- by turning off trial instrumentation. Research profile remains
        -- NON-WRITING until the replacement actuator is physically proven.
        TerrainPermanentActuator = "SHADOW",
        -- Experimental causal geometry ownership: native callbacks before mechanical debt commit.
        -- NOT production-ready until journal save/restore and recovery are validated.
        TerrainGeometryJournal = true,
        -- The experimental branch actively exercises causal restoration.
        -- Production main remains protected; only use this on a copied save.
        TerrainCausalRecovery = true,
        TerrainRecovery = true,
        -- Experimental correction: refuse unsupported terrain reference planes.
        -- Turn OFF to reproduce the pre-fix annular estimator in A/B tests.
        TerrainRecoveryReferenceV2 = true,
        -- EXPERIMENTAL v1. Pure bearing-pressure gate for RE persistent ruts;
        -- toggle false to compare original R6 behavior on the same backup save.
        TerrainPlasticYield = true,
        -- Isolate the legacy R1 maintenance writer during causal v1 trial.
        TerrainMaintenance = false,
        -- Verified RE-owned native journal repair on NPC fields (1 period)
        -- and municipal dirt/gravel (2 periods), never legacy annular TARGET.
        TerrainCausalMaintenance = true,
        SoilMassTransport = false,
        NativeTireTrackProbe = true,
        AIVisualTireTracks = true,
        VisualTrackCapture = true
    }
}
