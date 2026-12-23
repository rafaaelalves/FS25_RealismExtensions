-- Career profile. PTO registration and per-vehicle persistence are handled
-- by PTOBootstrap and PTOControl. No mission save callback is needed.
RealismExtensionsCore = {}

function RealismExtensionsCore:loadMap()
    local build = RealismExtensionsBuildInfo or {}
    RealismExtensionsDiagnostics.info(string.format(
        "BuildIdentity | branch=%s commit=%s run=%s builtAt=%s",
        tostring(build.branch or "unknown"),
        tostring(build.commit or "unknown"),
        tostring(build.runId or "unknown"),
        tostring(build.builtAtUtc or "unknown")
    ))

    RealismExtensionsDiagnostics.info(
        "v" .. tostring(RealismExtensionsConfig.version)
        .. " profile=PTO_ONLY TerrainDeformation=disabled"
    )
end

addModEventListener(RealismExtensionsCore)
