-- Dec 24 counts, synthetic compact field. Exercise the actual single-cell
-- modifier adapter, staged reload and user command without a patch witness.
dofile("scripts/Config.lua")
local Trial=dofile("scripts/terrain/TerrainControlledWriteTrial.lua")
dofile("scripts/terrain/TerrainCareerMainAdmission.lua")
dofile("scripts/terrain/TerrainRegionalPreflight.lua")
dofile("scripts/terrain/TerrainFineDensityProbe.lua")
local Probe=RealismExtensionsTerrainFineDensityProbe
local W=dofile("scripts/terrain/TerrainFineDensityWitness.lua")
local Replay=dofile("scripts/terrain/TerrainFineDensityReplay.lua")
local Capture=dofile("scripts/terrain/TerrainFineRegionalCapture.lua")
dofile("scripts/terrain/TerrainFineRegionalRestore.lua")
local files=dofile("tests/terrain_xml_fixture.lua")
local info={isValid=true,mapId="field",savegameDirectory="copy"}
local m={missionInfo=info,terrainRootNode=7,terrainSize=2048,time=0,getFarmId=function()return 1 end}
g_currentMission,g_server,g_terrainNode=m,{},7
local pair,occupied,owner="pair",false,1
RealismExtensionsTerrainPersistence={inspectSavePair=function()return "MATCHED",pair end}
g_localPlayer={getCurrentVehicle=function()return {rootNode=12} end}
function getWorldTranslation()return 242,0,383 end
g_farmlandManager={getFarmlandIdAtWorldPosition=function()return 21 end,getFarmlandOwner=function()return owner end}
local tracker={started=0,getDiagnostics=function()return {passActive=0,shadowCloseErrors=0} end}
RealismExtensionsTerrainPassTracker=tracker
local rt={geometryJournal={unitM=1,paidPairVerified=true,pendingCount=0,reservedObservationSlots=0,
    pendingByVertex={},recoveryProofs={}},writer={getQueueSize=function()return 0 end}}
RealismExtensionsTerrainRuntime=rt
RealismExtensionsLoadedContactRegistry={overlapsCircle=function()return occupied end}
RealismExtensionsTerrainAbsoluteSetterCalibration={}
RealismExtensionsTerrainNativeQueueProbe={owner={},stats={submissions=0},pollIntegrity=function()return true end}
RealismExtensionsTerrainNativeSpatialProbe={owner={},stats={directSubmissions=0,queueSubmissions=0},
    install=function()end,checkIntegrity=function()return true end}
local raw,writes,partial,spill={},0,false,false
local function key(x,z)return z*16384+x end
local function at(x,z)return key(math.floor((x+1024)*8),math.floor((z+1024)*8)) end
function getTerrainDataPlaneByName()return 9,1 end
function getDensityMapSize()return 16384 end
function getTerrainDetailNumChannels()return 6 end
function getDensityAtWorldPos(_,x,_,z)return raw[at(x,z)] or 32 end
function getTerrainHeightAtWorldPos(_,x,_,z)return 50+x/100+z/200 end
DensityCoordType={POINT_POINT_POINT=1}
DensityMapModifier={new=function(_,first,width)
    assert(first==0 and width==6)
    local k
    return {
        setParallelogramWorldCoords=function(_,x,z) k=at(x,z) end,
        executeGet=function()return (raw[k] or 32)%64,1,1 end,
        executeSet=function(_,v)
            assert(raw[k] and raw[k]%64==32 and v~=32)
            raw[k]=raw[k]-32+v
            writes=writes+1
            if spill then raw[k-16384]=23 end
            if partial then return 32,1 end
            -- FS25 returned nil,nil,nil in the supplied single-cell trial.
        end
    }
end}
local _,reader=Probe.inspect(m,7)
assert(Capture.start(reader))
local keys,targets={},{}
for i=1,3441 do
    local tile=math.floor((i-1)/34)
    if i==3441 then tile=102 end
    local tx,tz=1276+tile%11,1404+math.floor(tile/11)
    local k=tx..":"..tz
    local t=Capture.active.tiles[k] or {tx=tx,tz=tz,values={}}
    Capture.active.tiles[k]=t
    local slot=(i-1)%34+8
    keys[i]=key(tx*8+slot%8,tz*8+math.floor(slot/8))
    targets[i]=i<=8 and 0 or i%31+(i%2)*64
    raw[keys[i]]=targets[i]
    t.values[slot]=targets[i]
end
Capture.active.count=103
assert(Capture.save(info,pair))
local path="copy/"..Capture.FILE_NAME
local original=files[path]
local function tick()
    m.time=m.time+100
    Replay.update()
end
local function setup()
    writes,occupied,owner,partial,spill,tracker.started,pair=0,false,1,false,false,0,"pair"
    rt.nativeDamageQuarantined=nil
    Replay.reset()
    raw={}
    files[path]=original
    for i,k in ipairs(keys) do raw[k]=i<=3071 and math.floor(targets[i]/64)*64+32 or targets[i] end
    assert(W.start(reader) and Capture.start(reader) and Capture.load(info))
    while Capture.active.loaded do m.time=m.time+16;Capture.update() end
    assert(Capture.active.stats.resetCandidates==3071 and writes==0)
end
local function arm()
    assert(Trial:consoleCommand("fineRestore","COPY"):find("FINE_RESTORE_ARMED"))
end
local function finish()
    for i=1,2000 do if not Replay.active() then return end;tick() end
    error("restore did not finish")
end
setup()
Trial:consoleCommand("fineRestore","COPY","extra")
Trial:consoleCommand("fineRestore","copy")
assert(not Replay.active() and writes==0)
arm()
for i=1,4 do tick() end
assert(writes==0)
finish()
assert(Replay.status()=="PASS_REGIONAL_CODES_PHYSICAL_UNVERIFIED",Replay.status())
assert(writes==3071 and not rt.nativeDamageQuarantined)
for i,k in ipairs(keys) do assert(raw[k]==targets[i]) end
m.time=m.time+60000
tick()
assert(writes==3071 and not next(Capture.active.missing))
Trial:consoleCommand("fineRestore","COPY")
assert(not Replay.active())
local ok,live,absent=Capture.save(info,pair)
assert(ok and live==3441 and absent==0)
setup()
occupied=true
Trial:consoleCommand("fineRestore","COPY")
assert(not Replay.active() and writes==0)
occupied=false
tracker.started=1
Trial:consoleCommand("fineRestore","COPY")
assert(not Replay.active() and writes==0)
setup()
arm()
owner=2
finish()
assert(writes==0)
setup()
arm()
pair="changed"
finish()
assert(writes==0)
setup()
arm()
partial=true
finish()
assert(writes==1 and rt.nativeDamageQuarantined)
setup()
arm()
spill=true
finish()
assert(writes==1 and rt.nativeDamageQuarantined)
setup()
arm()
while writes==0 and Replay.active() do tick() end
local n=writes
occupied=true
finish()
assert(n>0 and n<=8 and writes==n and rt.nativeDamageQuarantined)
setup()
arm()
Trial:consoleCommand("cancel")
finish()
assert(writes==0)
print("FINE regional restore: 3071 writes, 370 controls, guards, no automatic edit or inverse OK")
setup()
RealismExtensionsConfig.modules.TerrainRecovery=false
Trial:consoleCommand("fineRestore","COPY")
assert(not Replay.active() and writes==0,"disabled contact tracking")
RealismExtensionsConfig.modules.TerrainRecovery=true
arm()
local first=Replay.trial.rows[1].cells[1]
while Replay.active() and Replay.trial.index==1 do tick() end
assert(Replay.active())
raw[key(first.ix,first.iz)]=first.before
finish()
assert(Replay.status()=="STOP REGIONAL_FINAL_DRIFT" and rt.nativeDamageQuarantined)
setup()
arm()
raw[key(Replay.trial.row.cells[1].ix,Replay.trial.row.cells[1].iz)]=23
finish()
assert(writes==0)
setup()
arm()
local changed=files[path]["fineRegional#fingerprint"]
files[path]["fineRegional#fingerprint"]="invalid"
finish()
files[path]["fineRegional#fingerprint"]=changed
assert(writes==0)
setup()
arm()
while writes==0 and Replay.active() do tick() end
local partialCount=writes
Trial:consoleCommand("cancel")
finish()
assert(partialCount>0 and writes==partialCount and rt.nativeDamageQuarantined)
print("FINE source, tracking, cancel and final sweep OK")
