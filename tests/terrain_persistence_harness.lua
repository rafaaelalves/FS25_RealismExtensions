-- TerrainPersistence harness: fake the narrow GIANTS XML surface used by RE.

local files = {}
local function newXml(path)
    local values = {}
    local xml = {}
    function xml:setInt(k,v) values[k]=v end
    function xml:setFloat(k,v) values[k]=tonumber(string.format("%.6f",v)) end
    function xml:setString(k,v) values[k]=v end
    function xml:setBool(k,v) values[k]=v end
    function xml:getBool(k,d) local v=values[k]; if v==nil then return d end; return v end
    function xml:getInt(k,d) local v=values[k]; if v==nil then return d end; return v end
    function xml:getFloat(k,d) local v=values[k]; if v==nil then return d end; return v end
    function xml:getString(k,d) local v=values[k]; if v==nil then return d end; return v end
    function xml:iterate(prefix, fn)
        local indices = {}
        for key in pairs(values) do
            local n = key:match("^" .. prefix:gsub("%.", "%%.") .. "%((%d+)%)#")
            if n ~= nil then indices[tonumber(n)] = true end
        end
        local ordered = {}
        for n in pairs(indices) do ordered[#ordered+1]=n end
        table.sort(ordered)
        for _,n in ipairs(ordered) do fn(n, prefix .. "(" .. n .. ")") end
    end
    function xml:save() files[path]=values end
    function xml:delete() end
    xml._values=values
    return xml
end

XMLFile = {}
function XMLFile.create(_,path,root) return newXml(path) end
function XMLFile.load(_,path)
    if files[path]==nil then return nil end
    local xml=newXml(path)
    xml._values=files[path]
    function xml:getInt(k,d) local v=self._values[k]; if v==nil then return d end; return v end
    function xml:getFloat(k,d) local v=self._values[k]; if v==nil then return d end; return v end
    function xml:getString(k,d) local v=self._values[k]; if v==nil then return d end; return v end
    function xml:getBool(k,d) local v=self._values[k]; if v==nil then return d end; return v end
    function xml:iterate(prefix,fn)
        local indices={}
        for key in pairs(self._values) do
            local n=key:match("^"..prefix:gsub("%.","%%.").."%((%d+)%)#")
            if n~=nil then indices[tonumber(n)]=true end
        end
        local ordered={}; for n in pairs(indices) do ordered[#ordered+1]=n end; table.sort(ordered)
        for _,n in ipairs(ordered) do fn(n,prefix.."("..n..")") end
    end
    return xml
end
function fileExists(path) return files[path]~=nil end

g_server={}
g_terrainNode=42
local terrainHeights={}
function getTerrainHeightAtWorldPos(node,x,y,z)
    return terrainHeights[tostring(x)..":"..tostring(z)] or 100
end
g_currentMission={missionInfo={mapId="testMap",savegameDirectory="/save",isValid=true}}

dofile("scripts/terrain/SpatialHistory.lua")
dofile("scripts/terrain/TerrainPersistence.lua")
dofile("scripts/terrain/TerrainGeometryJournal.lua")

local h=RealismExtensionsSpatialHistory.new({cellSizeM=0.2,maxCells=100})
h:commit(1.0,2.0,{rutDepthM=0.03,longitudinalShearDistanceM=1.2,lateralShearDistanceM=0.2,slipExcavationDistanceM=2.5,deformationExposure=3.4,passCount=7,maintenanceAgePeriods=3})
h:commit(-2.0,4.0,{rutDepthM=0.01,passCount=2})
terrainHeights["1.0:2.0"]=99.97
terrainHeights["-2.0:4.0"]=99.99

local ok,count=RealismExtensionsTerrainPersistence.save(g_currentMission.missionInfo,h)
assert(ok==true and count==2)

local restored=RealismExtensionsSpatialHistory.new({cellSizeM=0.2,maxCells=100})
local loaded,loadedCount,noLegacyWitness=
    RealismExtensionsTerrainPersistence.load(g_currentMission.missionInfo,restored)
assert(loaded==true and loadedCount==2 and noLegacyWitness==false)
assert(restored.count==2)
assert(math.abs(restored:get(1.0,2.0).rutDepthM-0.03)<0.000001)
assert(restored:get(1.0,2.0).passCount==7)
assert(math.abs(restored:get(1.0,2.0).slipExcavationDistanceM-2.5)<0.000001)
assert(math.abs(restored:get(1.0,2.0).deformationExposure-3.4)<0.000001)
assert(restored:get(1.0,2.0).maintenanceAgePeriods==3)

-- If GIANTS reloads a flatter/different heightmap, the sidecar must not
-- restore rut/shear memory into visually incompatible terrain.
terrainHeights["1.0:2.0"]=100
terrainHeights["-2.0:4.0"]=100
local mismatched=RealismExtensionsSpatialHistory.new({cellSizeM=0.2,maxCells=100})
local geometryOk,geometryReason=RealismExtensionsTerrainPersistence.load(g_currentMission.missionInfo,mismatched)
assert(geometryOk==false)
assert(string.find(geometryReason,"geometry mismatch",1,true)~=nil)
assert(mismatched.count==0)

-- Restore saved geometry for the map-identity test.
terrainHeights["1.0:2.0"]=99.97
terrainHeights["-2.0:4.0"]=99.99

-- Same file must not leak spatial state into another map.
g_currentMission.missionInfo.mapId="otherMap"
local foreign=RealismExtensionsSpatialHistory.new({cellSizeM=0.2,maxCells=100})
local accepted,reason=RealismExtensionsTerrainPersistence.load(g_currentMission.missionInfo,foreign)
assert(accepted==false and reason=="map identity mismatch")
assert(foreign.count==0)

-- Native geometry journal persists in a separate sidecar. It stores only
-- successful main-grid lowering, never pending/failed transactions.
local geoApi=RealismExtensionsTerrainGeometryJournal
local nilJournal=geoApi.new(nil,{sample=function() return 100 end})
local nilSaved,why=RealismExtensionsTerrainPersistence.saveGeometryJournal(
    g_currentMission.missionInfo,nilJournal
)
assert(nilSaved==false and string.find(why,"unit unavailable",1,true)~=nil)
local journal=geoApi.new(42,{unitM=1})
local transaction=assert(journal:begin("wheel-1",5,5,0.3))
terrainHeights["5:5"]=99.94
assert(journal:complete(transaction,true).loweredVertices==1)
local geoSave,geoCount=RealismExtensionsTerrainPersistence.saveGeometryJournal(
    g_currentMission.missionInfo,journal
)
assert(geoSave==true and geoCount>=1)
local j2=geoApi.new(42,{unitM=1})
local geoLoad,n,invalid=RealismExtensionsTerrainPersistence.loadGeometryJournal(
    g_currentMission.missionInfo,j2
)
assert(geoLoad and n>=1 and invalid==0)
assert(j2.observations["5:5"].owned==true)
assert(math.abs(j2.observations["5:5"].preREHeightM-100)<0.000001)
-- Simulate loading an old on-disk v1 sidecar from before the new
-- callback-mismatch protection: the height remains, but ownership does not.
local geometryPath=nil
for path in pairs(files) do
    if string.find(path,"realismExtensionsGeometryJournal",1,true) then
        geometryPath=path
        break
    end
end
assert(geometryPath~=nil)
local versionKey=RealismExtensionsTerrainPersistence.GEOMETRY_ROOT..
    "#formatVersion"
assert(files[geometryPath][versionKey]==5)
files[geometryPath][versionKey]=1
local legacyJournal=geoApi.new(42,{unitM=1})
local legacyOk,legacyCount,legacyRejected=
    RealismExtensionsTerrainPersistence.loadGeometryJournal(
        g_currentMission.missionInfo,legacyJournal)
assert(legacyOk and legacyCount>=1 and legacyRejected==0)
assert(legacyJournal.observations["5:5"].owned==false)
assert(legacyJournal:getRecoverablePoint(5,5)==nil)
assert(legacyJournal.stats.legacyProvenanceDowngraded>=1)
assert(terrainHeights["5:5"]==99.94)
-- V2 journals remain readable and preserve previously verified owned
-- geometry; only the new V3 recovered-epoch tombstones are absent.
files[geometryPath][versionKey]=2
local legacyV2=geoApi.new(42,{unitM=1})
local v2ok,v2count,v2bad=
    RealismExtensionsTerrainPersistence.loadGeometryJournal(
        g_currentMission.missionInfo,legacyV2)
assert(v2ok and v2count>=1 and v2bad==0)
assert(legacyV2.observations["5:5"].owned==true)
files[geometryPath][versionKey]=5

-- Imported references must not authorize restore if saved geometry differs
-- from the loaded GIANTS heightmap after a manual landscaping operation.
terrainHeights["5:5"]=99.2
local j3=geoApi.new(42,{unitM=1})
local acceptedJournal,loadedCount,excluded=RealismExtensionsTerrainPersistence.loadGeometryJournal(
    g_currentMission.missionInfo,j3
)
-- V5 preserves the changed vertex as untrusted rather than dropping
-- the old coordinate and later permitting a new source to dig there.
assert(acceptedJournal and excluded==0 and loadedCount>=1)
assert(j3.observations["5:5"]~=nil)
assert(j3.observations["5:5"].owned==false)
assert(j3.stats.importForeignHeightDowngrades>=1)
terrainHeights["5:5"]=99.94
local wrongMap=g_currentMission.missionInfo.mapId
g_currentMission.missionInfo.mapId="anotherMap"
local mapOk,mapWhy=RealismExtensionsTerrainPersistence.loadGeometryJournal(
    g_currentMission.missionInfo,geoApi.new(42,{unitM=1})
)
assert(mapOk==false and mapWhy=="geometry journal map identity mismatch")
g_currentMission.missionInfo.mapId=wrongMap

-- The independent mechanical-history XML records that a native
-- geometry journal SHOULD also exist. A missing companion sidecar must
-- NOT look like an untouched new career after a crash or file removal.
local witnessSaved=RealismExtensionsTerrainPersistence.save(
    g_currentMission.missionInfo,h,{expectGeometryJournal=true})
assert(witnessSaved)
local witnessHistory=RealismExtensionsSpatialHistory.new({
    cellSizeM=0.2,maxCells=100
})
local witnessed,_,isExpected=RealismExtensionsTerrainPersistence.load(
    g_currentMission.missionInfo,witnessHistory)
assert(witnessed and isExpected==true)
files[geometryPath]=nil
local missingJournal=geoApi.new(42,{unitM=1})
local missingOk,missingWhy=
    RealismExtensionsTerrainPersistence.loadGeometryJournal(
        g_currentMission.missionInfo,missingJournal,isExpected)
assert(not missingOk
    and missingWhy=="GEOMETRY_SIDECAR_MISSING_WITH_HISTORY_WITNESS")
assert(missingJournal.quarantined)
assert(select(2,missingJournal:getLoweringBudget(
    5,5,0.3,0.10,0.12))=="GEOMETRY_JOURNAL_QUARANTINED")
assert(RealismExtensionsTerrainPersistence.saveGeometryJournal(
    g_currentMission.missionInfo,missingJournal)==false)
-- Same absence without a previous witness remains allowed for new saves
-- and backward-compatible history XML created before this version.
local freshJournal=geoApi.new(42,{unitM=1})
local newSaveOk,newSaveWhy=
    RealismExtensionsTerrainPersistence.loadGeometryJournal(
        g_currentMission.missionInfo,freshJournal,false)
assert(not newSaveOk and newSaveWhy=="no persisted geometry journal")
assert(freshJournal.quarantined==false)

-- Coherent backup rollback and mixed sidecars, with identical native
-- height at the owned vertex in both generations. A map/height match
-- alone is insufficient to detect a mixed mechanical history.
local P=RealismExtensionsTerrainPersistence
local info=g_currentMission.missionInfo
local historyPath=P.getPath(info)
assert(P.savePair(info,h,journal))
local oldH,oldG=files[historyPath],files[geometryPath]
local status,oldId=P.inspectSavePair(info)
assert(status=="MATCHED")
h:commit(1.0,2.0,{passCount=8,rutDepthM=0.031})
assert(P.savePair(info,h,journal))
local newH,newG=files[historyPath],files[geometryPath]
local newStatus,newId=P.inspectSavePair(info)
assert(newStatus=="MATCHED" and oldId~=newId)
local function assertConflict()
    assert(P.inspectSavePair(info)=="CONFLICT")
    local hist=RealismExtensionsSpatialHistory.new({cellSizeM=0.2,maxCells=100})
    local j=geoApi.new(42,{unitM=1})
    local ok,why,expected=P.load(info,hist)
    assert(not ok and expected and hist.count==0)
    assert(not P.loadGeometryJournal(info,j,expected) and j.quarantined)
    local beforeH,beforeG=files[historyPath],files[geometryPath]
    assert(not P.savePair(info,h,journal))
    assert(not P.save(info,h) and not P.saveGeometryJournal(info,journal))
    assert(files[historyPath]==beforeH and files[geometryPath]==beforeG)
end
files[historyPath]=oldH;files[geometryPath]=newG;assertConflict()
files[historyPath]=newH;files[geometryPath]=oldG;assertConflict()
files[historyPath]=newH;files[geometryPath]=nil;assertConflict()
files[historyPath]=nil;files[geometryPath]=newG;assertConflict()
-- Whole older backup is accepted; no global monotonic generation rule.
files[historyPath]=oldH;files[geometryPath]=oldG
assert(P.inspectSavePair(info)=="MATCHED")
local rollback=RealismExtensionsSpatialHistory.new({cellSizeM=0.2,maxCells=100})
local rj=geoApi.new(42,{unitM=1})
assert(P.load(info,rollback) and P.loadGeometryJournal(info,rj,true))
assert(rollback:get(1.0,2.0).passCount==7 and rj.observations["5:5"].owned)
-- Both RE files can match while the native heightmap is different.
terrainHeights["5:5"]=99.2
local drift=geoApi.new(42,{unitM=1})
assert(P.loadGeometryJournal(info,drift,true))
assert(not drift.observations["5:5"].owned)
terrainHeights["5:5"]=99.94
-- Pending journal cannot overwrite only the history member.
local pending=assert(journal:begin("pending",7,7,0.3))
assert(not P.savePair(info,h,journal))
assert(files[historyPath]==oldH and files[geometryPath]==oldG)
journal:complete(pending,false)
-- Simulate second XML failing after first has been published.
local create=XMLFile.create
XMLFile.create=function(name,path,root)
    local xml=create(name,path,root)
    if path==geometryPath then xml.save=function()return false end end
    return xml
end
assert(not P.savePair(info,h,journal))
XMLFile.create=create
assertConflict()
files[historyPath]=newH;files[geometryPath]=newG
assert(P.inspectSavePair(info)=="MATCHED")

-- An absent pair is ambiguous, not corrupt and not proof of a new
-- career. Begin fresh observation without resurrecting another slot.
files[historyPath]=nil;files[geometryPath]=nil
local a=P.assessSaveState(info)
assert(a.state=="NO_PREVIOUS_STATE" and a.restrictAutomatic)
assert(not a.historyPresent and not a.geometryPresent and a.noticeKey=="re_terrainSaveAbsent")
local empty=RealismExtensionsSpatialHistory.new({cellSizeM=0.2,maxCells=100})
local emptyJ=geoApi.new(42,{unitM=1})
assert(not P.load(info,empty) and empty.count==0)
assert(not P.loadGeometryJournal(info,emptyJ,false) and not emptyJ.quarantined)
assert(emptyJ.observationCount==0 and terrainHeights["5:5"]==99.94)
assert(P.savePair(info,empty,emptyJ))
assert(P.assessSaveState(info).state=="PAIRED")
files[historyPath]=oldH;files[geometryPath]=nil
assert(P.assessSaveState(info).state=="CONFLICT")
-- Legacy incomplete files and paired files are distinguished.
files[historyPath]=oldH;files[geometryPath]=oldG
local oldTagH=oldH[P.ROOT_KEY.."#savePairId"]
local oldTagG=oldG[P.GEOMETRY_ROOT.."#savePairId"]
local oldEncH=oldH[P.ROOT_KEY.."#numberEncoding"]
local oldEncG=oldG[P.GEOMETRY_ROOT.."#numberEncoding"]
oldH[P.ROOT_KEY.."#numberEncoding"]=nil
oldG[P.GEOMETRY_ROOT.."#numberEncoding"]=nil
oldH[P.ROOT_KEY.."#savePairId"]=nil
oldG[P.GEOMETRY_ROOT.."#savePairId"]=nil
assert(P.assessSaveState(info).state=="LEGACY_UNBOUND")
files[geometryPath]=nil
assert(P.assessSaveState(info).state=="LEGACY_INCOMPLETE")
oldH[P.ROOT_KEY.."#savePairId"]=oldTagH
oldG[P.GEOMETRY_ROOT.."#savePairId"]=oldTagG
oldH[P.ROOT_KEY.."#numberEncoding"]=oldEncH
oldG[P.GEOMETRY_ROOT.."#numberEncoding"]=oldEncG
files[geometryPath]=oldG
assert(P.assessSaveState(info).state=="PAIRED")
assert(P.assessSaveState({savegameDirectory=""}).state=="CONFLICT")
-- Notices wait for a HUD and are emitted at most once per load.
FSBaseMission={INGAME_NOTIFICATION_INFO=3}
local notifications=0
local mission={addIngameNotification=function(_,kind,msg)
    assert(kind==3 and msg=="localized");notifications=notifications+1
end}
local i18n={getText=function(_,k)
    assert(k=="re_terrainSaveAbsent");return "localized"
end}
assert(not P.presentLoadNotice(a,mission,i18n) and notifications==0)
mission.hud={}
assert(P.presentLoadNotice(a,mission,i18n) and notifications==1)
assert(not P.presentLoadNotice(a,mission,i18n) and notifications==1)
assert(not P.presentLoadNotice(P.assessSaveState(info),mission,i18n))

-- Exact pair payload verification: change values while preserving BOTH
-- IDs and coordinate manifests. This used to look MATCHED.
files[historyPath]=newH;files[geometryPath]=newG
assert(P.inspectSavePair(info)=="MATCHED")
local row=P.GEOMETRY_ROOT..".cells.cell(0)#preREHeightM"
local savedOriginal=newG[row]
assert(type(savedOriginal)=="string")
newG[row]=string.format("%.17g",tonumber(savedOriginal)+0.00000006)
assertConflict()
newG[row]=savedOriginal
local debt=P.ROOT_KEY..".cells.cell(1)#rutDepthM"
local savedDebt=newH[debt]
assert(type(savedDebt)=="string")
newH[debt]=string.format("%.17g",tonumber(savedDebt)+0.00000006)
assertConflict()
newH[debt]=savedDebt
local field=P.GEOMETRY_ROOT..".cells.cell(0)#owned"
local owned=newG[field];newG[field]=nil;assertConflict();newG[field]=owned
local sample=P.ROOT_KEY..".cells.cell(0)#surfaceHeightM"
local sv=newH[sample];newH[sample]="nan";assertConflict();newH[sample]=sv
assert(P.inspectSavePair(info)=="MATCHED")
-- Exact measured heights survive simulated lossy XML float formatting.
local pj=geoApi.new(42,{unitM=1})
local t=assert(pj:begin("exact",9,9,0.3))
local native=152.5525360107421875
terrainHeights["9:9"]=100
-- Start from a real fresh baseline with a known native binary step.
pj:complete(t,false)
terrainHeights["9:9"]=native
t=assert(pj:begin("exact2",9,9,0.3))
terrainHeights["9:9"]=native-0.0038909912109375
assert(pj:complete(t,true).loweredVertices==1)
assert(P.savePair(info,h,pj))
local exact=geoApi.new(42,{unitM=1})
assert(P.loadGeometryJournal(info,exact,true))
assert(exact.observations["9:9"].preREHeightM==native)
assert(exact.observations["9:9"].observedHeightM==terrainHeights["9:9"])
assert(exact.observations["9:9"].owned)
-- A write which claims success but loses a required field is not PASS.
local createExact=XMLFile.create
XMLFile.create=function(name,path,root)
    local xml=createExact(name,path,root)
    if path==geometryPath then
        local save=xml.save
        xml.save=function(self)
            save(self);files[path][root..".cells.cell(0)#preREHeightM"]=nil
        end
    end
    return xml
end
assert(not P.savePair(info,h,pj))
XMLFile.create=createExact
assertConflict()
files[historyPath]=newH;files[geometryPath]=newG
assert(P.inspectSavePair(info)=="MATCHED")

-- Clients never write authoritative history or geometry journal.
g_server=nil
local clientOk=RealismExtensionsTerrainPersistence.save(g_currentMission.missionInfo,h)
assert(clientOk==false)
assert(RealismExtensionsTerrainPersistence.saveGeometryJournal(
    g_currentMission.missionInfo,journal
)==false)

print("terrain_persistence_harness: OK")
