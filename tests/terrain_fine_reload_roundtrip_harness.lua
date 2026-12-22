-- Reproduce the two 5x5 reload outcomes documented on 17 Dec 2026.
-- Coordinates and counts follow the report. Codes, heights and placement
-- within each patch are synthetic. No files or native terrain are touched.
dofile("scripts/Config.lua")
local Trial = dofile("scripts/terrain/TerrainControlledWriteTrial.lua")
dofile("scripts/terrain/TerrainCareerMainAdmission.lua")
dofile("scripts/terrain/TerrainRegionalPreflight.lua")
dofile("scripts/terrain/TerrainFineDensityProbe.lua")
dofile("scripts/terrain/TerrainFineDensityObservation.lua")
local Probe = RealismExtensionsTerrainFineDensityProbe
local Observation = RealismExtensionsTerrainFineDensityObservation
local Witness = dofile("scripts/terrain/TerrainFineDensityWitness.lua")
local Replay = dofile("scripts/terrain/TerrainFineDensityReplay.lua")

local info = {isValid=true, mapId="fixture", savegameDirectory="copy"}
local mission = {missionInfo=info, terrainRootNode=7, terrainSize=2048, time=0}
g_currentMission, g_server, g_terrainNode = mission, {}, 7
local pair = "matching-main-pair"
RealismExtensionsTerrainPersistence = {
    inspectSavePair=function() return "MATCHED", pair end
}

-- The actual witness serializer, fingerprint, save-time recheck and loader
-- run against a key-value substitute for the GIANTS XML API.
local files = {}
local function xmlHandle(path, fields)
    local xml = {}
    for _, kind in ipairs({"Int", "String", "Bool"}) do
        xml["set"..kind] = function(_, key, value) fields[key] = value end
        xml["get"..kind] = function(_, key) return fields[key] end
    end
    function xml:save() files[path] = fields; return true end
    function xml:delete() end
    return xml
end
XMLFile = {
    create=function(_, path) return xmlHandle(path, {}) end,
    load=function(_, path) return xmlHandle(path, assert(files[path])) end
}
function fileExists(path) return files[path] ~= nil end

-- Keep the high flag set and expose no displacement ray.
local raw, writes = {}, {}
local noReceipt = false
local function key(ix, iz) return iz * 16384 + ix end
local function at(x, z)
    return key(math.floor((x+1024)*8), math.floor((z+1024)*8))
end
function getTerrainDataPlaneByName() return 9, 1 end
function getDensityMapSize() return 16384 end
function getTerrainDetailNumChannels() return 6 end
local rawReads, mainReads = {}, {}
function getDensityAtWorldPos(_, x, _, z)
    rawReads[at(x,z)] = true
    return raw[at(x,z)] or 96
end
function getTerrainHeightAtWorldPos(_, x, _, z)
    mainReads[at(x,z)] = true
    return 50 + x/100 + z/200
end
DensityCoordType = {POINT_POINT_POINT=1}
DensityMapModifier = {}
function DensityMapModifier.new(_, first, width)
    assert(first == 0 and width == 6)
    local selected
    return {
        setParallelogramWorldCoords=function(_, x1,z1,x2,z2,x3,z3)
            selected = at(x1,z1)
            assert(selected == at(x2,z2) and selected == at(x3,z3))
        end,
        executeGet=function() return (raw[selected] or 96)%64, 1, 1 end,
        executeSet=function(_, value)
            local before = raw[selected] or 96
            raw[selected] = before - before%64 + value
            writes[#writes+1] = {id=selected, before=before, after=raw[selected]}
            if noReceipt then return end
            return before%64, 1, 1
        end
    }
end

local function startWitness()
    local detail, reader = Probe.inspect(mission, g_terrainNode)
    assert(reader and Witness.start(reader), detail)
    return reader
end
local reader = startWitness()
local function record(ix, iz)
    local before = assert(Observation.capture(reader, ix, iz))
    for i, cell in ipairs(before) do
        raw[key(cell.ix,cell.iz)] = i <= 14 and 80+i or 96
    end
    local after = assert(Observation.capture(reader, ix, iz))
    local stable = assert(Observation.capture(reader, ix, iz))
    assert(Witness.observe(reader, ix, iz, before, after, stable, true))
    return before
end
local conflicting = record(10213, 11214)
local clean = record(10292, 11208)
local saved, count = Witness.save(info, pair)
assert(saved and count == 2 and #writes == 0)

-- All 14 changed words in each patch revert. Eleven unmarked neighbors
-- in the nearer patch change independently. Neither patch has ray proof.
for i, cell in ipairs(conflicting) do
    raw[key(cell.ix,cell.iz)] = i <= 14 and cell.raw or 95
end
for _, cell in ipairs(clean) do raw[key(cell.ix,cell.iz)] = cell.raw end
local tracker = {started=0, getDiagnostics=function() return {passActive=0, shadowCloseErrors=0} end}
RealismExtensionsTerrainPassTracker = tracker
startWitness()
local loaded, patches = Witness.load(info)
assert(loaded and patches == 2)
local rejected, eligible = Witness.active.loaded[1], Witness.active.loaded[2]
assert(rejected.result.lost == 14 and rejected.result.conflict == 11)
assert(eligible.result.lost == 14 and eligible.result.conflict == 0)
assert(#Witness.replayPlan() == 0, "no physical replay without independent rays")
local plans = Witness.replayPlan(true)
assert(#plans == 1 and plans[1].ix == 10292 and plans[1].iz == 11208,
    "the whole conflicting patch must be excluded")
assert(#plans[1].cells == 14 and not plans[1].authorizesNativeWrite)

-- Real console routing, local ownership checks, preflight and replay guards.
function mission:getFarmId() return 1 end
g_localPlayer = {getCurrentVehicle=function() return {rootNode=12} end}
function getWorldTranslation() return 245, 0, 377.0625 end
g_farmlandManager = {
    getFarmlandIdAtWorldPosition=function() return 21 end,
    getFarmlandOwner=function() return 1 end
}
RealismExtensionsTerrainRuntime = {
    geometryJournal={unitM=1, paidPairVerified=true, pendingCount=0,
        reservedObservationSlots=0, pendingByVertex={}, recoveryProofs={}},
    writer={getQueueSize=function() return 0 end}
}
RealismExtensionsLoadedContactRegistry = {overlapsCircle=function() return false end}
RealismExtensionsTerrainAbsoluteSetterCalibration = {}
RealismExtensionsTerrainNativeQueueProbe = {
    owner={}, stats={submissions=0}, pollIntegrity=function() return true end
}
RealismExtensionsTerrainNativeSpatialProbe = {
    owner={}, stats={directSubmissions=0, queueSubmissions=0},
    install=function() end, checkIntegrity=function() return true end
}
local function refuse(action, token)
    Trial:consoleCommand(action, token)
    assert(not Replay.active() and #writes == 0)
end
refuse("fineRawRoundTrip", "COPYreTerrainTrial")
refuse("fineReplay", "COPY")
pair = "different-pair"
refuse("fineRawRoundTrip", "COPY")
pair = "matching-main-pair"
tracker.started = 1
refuse("fineRawRoundTrip", "COPY")
tracker.started = 0

local function tick(ms)
    mission.time = ms
    Replay.update()
end
local function verifySettlingTick(ms)
    rawReads, mainReads = {}, {}
    tick(ms)
    for _, cell in ipairs(clean) do
        local id = key(cell.ix, cell.iz)
        assert(rawReads[id] and mainReads[id], "missing raw or MAIN readback at "..ms.." ms")
    end
end
assert(Trial:consoleCommand("fineRawRoundTrip", "COPY"):find("FINE_RAW_ROUNDTRIP_ARMED"))
tick(499)
assert(#writes == 0)
tick(500)
-- Nearest eligible center to (245,377.0625) is the left edge in row three.
local target = key(10290,11208)
assert(#writes == 1 and writes[1].id == target)
assert(writes[1].before == 96 and writes[1].after == 91)
verifySettlingTick(600)
verifySettlingTick(700)
assert(#writes == 1 and Replay.status() == "SETTLING")
verifySettlingTick(800)
assert(#writes == 2 and writes[2].id == target, "must restore exactly the selected cell")
assert(writes[2].before == 91 and writes[2].after == 96)
verifySettlingTick(900)
verifySettlingTick(1000)
assert(Replay.status() == "RESTORE_SETTLING")
verifySettlingTick(1100)
assert(Replay.status() == "PASS_RAW_ROUNDTRIP_PHYSICAL_UNVERIFIED")
assert(not RealismExtensionsTerrainRuntime.nativeDamageQuarantined)
for _, entry in ipairs({rejected, eligible}) do
    local current = assert(Witness.readPatch(Witness.active.reader, entry.patch))
    for i, cell in ipairs(current) do
        assert(cell.raw == entry.actual[i].raw and cell.main == entry.actual[i].main)
    end
end
assert(Trial:consoleCommand("fineRawRoundTrip", "COPY"):find("COPY_AND_UNUSED_REQUIRED"))
assert(not Replay.active() and #writes == 2)
print("FINE reload: only the clean patch permits one reversible raw trial, no physical claim: OK")

-- Same saved pair, fresh simulated load with the #2162 setter contract.
Replay.reset()
startWitness()
assert(Witness.load(info))
noReceipt = true
writes = {}
assert(Trial:consoleCommand("fineRawRoundTrip","COPY"):find("FINE_RAW_ROUNDTRIP_ARMED"))
tick(1600)
assert(#writes==1 and writes[1].id==target and Replay.status()=="SETTLING")
for _,ms in ipairs({1700,1800,1900}) do verifySettlingTick(ms) end
assert(#writes==2 and writes[2].id==target and Replay.status()=="RESTORE_SETTLING")
for _,ms in ipairs({2000,2100,2200}) do verifySettlingTick(ms) end
assert(raw[target]==96 and #writes==2 and not Replay.active())
assert(Replay.status()=="PASS_RAW_ROUNDTRIP_PHYSICAL_UNVERIFIED")
assert(not RealismExtensionsTerrainRuntime.nativeDamageQuarantined)
assert(not Replay.arm("COPY",true))
print("FINE paired reload: no receipt, six stable scans and one exact inverse: OK")

-- No console command. Re-read the saved corners and centers only. A late
-- diagnostic hit must not become evidence for the stored replay plan.
do
    Replay.reset()
    writes={}
    local Ray=dofile("scripts/terrain/TerrainWheelCollisionProbe.lua")
    FSCareerMissionInfo={}
    addModEventListener=function()end
    Utils={appendedFunction=function()end}
    dofile("scripts/Core.lua")
    Trial.commandsInstalled=true
    RealismExtensionsTerrainRuntime=nil
    local function frame(ms)
        mission.time=ms
        RealismExtensionsCore:update(16)
    end
    local trace,emit={},print
    print=function(s)
        if s:find("RAY_PAIR ",1,true) then trace[#trace+1]=s end
    end
    local late=false
    local calls=0
    CollisionFlag={TERRAIN=16,TERRAIN_DISPLACEMENT=32}
    raycastClosest=function(x,y,z,dx,dy,dz,len,cb,obj,mask)
        calls=calls+1
        if mask==32 and not late then return 0 end
        local hy=getTerrainHeightAtWorldPos(7,x,0,z)-(mask==32 and .02 or 0)
        obj[cb](obj,7,x,hy,z,y-hy,0,1,0,0,7,true)
        return 1
    end
    startWitness()
    assert(Witness.load(info))
    assert(#trace==10 and calls==50+20, "expected five paired points per saved patch")
    assert(table.concat(trace,"\n"):find("cell=10290:11210",1,true))
    frame(7199)
    assert(#trace==10 and calls==70)
    late=true
    frame(7200)
    frame(18000)
    assert(#trace==20 and calls==90)
    for i=1,10 do
        local a,b=trace[i],trace[i+10]
        assert(a:find("phase=LOAD",1,true) and a:find("fineRay=NO_HIT",1,true))
        assert(b:find("phase=DELAYED",1,true) and b:find("fineRay=OK",1,true))
        assert(a:match("cell=(%d+:%d+)")==b:match("cell=(%d+:%d+)"))
        assert(a:find("mainRay=OK",1,true) and b:find("mainRay=OK",1,true))
    end
    assert(Witness.active.loaded[2].actual[13].ray==nil and #Witness.replayPlan()==0)
    assert(not Replay.active() and #writes==0)
    startWitness()
    assert(Witness.load(info))
    local before=calls
    pair="different"
    frame(23000)
    pair="matching-main-pair"
    frame(30000)
    assert(calls==before and #trace==30)
    startWitness()
    assert(Witness.load(info))
    before=calls
    mission.missionDynamicInfo={isMultiplayer=true}
    frame(35000)
    mission.missionDynamicInfo=nil
    frame(40000)
    assert(calls==before and #trace==40)
    Ray.diagnoseRayPair=function()error("diagnostic unavailable")end
    startWitness()
    local success,n=Witness.load(info)
    assert(success and n==2 and #writes==0)
    Witness.reset()
    frame(46000)
    assert(#writes==0)
    print=emit
end
print("FINE automatic ray comparison: bounded, delayed, isolated and read-only OK")
