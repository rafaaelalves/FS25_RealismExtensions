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

-- Real FS25 callback uses a temporary sibling directory. An empty
-- destination must not hide a conflict in the loaded source slot.
local src="/profile/savegame2"
local dst="/profile/tempsavegame"
local owner={mapId=info.mapId,savegameDirectory=src,isValid=true}
g_currentMission={missionInfo=owner}
local dest={mapId=owner.mapId,savegameDirectory=dst,isValid=true}
local sh,sg=P.getPath(owner),P.getGeometryPath(owner)
local dh,dg=P.getPath(dest),P.getGeometryPath(dest)
local sm,dm=P.refusalPath(owner),P.refusalPath(dest)
local function cleanStage()
    files[dh]=nil;files[dg]=nil;files[dm]=nil
end
local function begin(ha,ga)
    cleanStage();files[sh]=ha;files[sg]=ga;files[sm]=nil
    owner.savegameDirectory=src
    assert(P.beginSaveSession(owner))
    owner.savegameDirectory=dst
end
local function promote()
    files[sh]=files[dh];files[sg]=files[dg];files[sm]=files[dm]
    cleanStage();owner.savegameDirectory=src
end
begin(oldH,newG)
local ok,why=P.saveSession(dest,h,journal,true)
assert(not ok and why:find("STAGED_REFUSAL_MARKER_WRITTEN",1,true))
assert(files[sh]==oldH and files[sg]==newG)
assert(files[dh]==nil and files[dg]==nil and files[dm])
promote()
assert(P.assessSaveState(owner).state=="CONFLICT")
local rejected=geoApi.new(42,{unitM=1})
assert(not P.loadGeometryJournal(owner,rejected,false) and rejected.quarantined)
local noHistory=RealismExtensionsSpatialHistory.new({cellSizeM=0.2,maxCells=100})
assert(not P.load(owner,noHistory) and noHistory.count==0)
-- Marker propagates even when both old sidecars were lost.
assert(P.beginSaveSession(owner))
owner.savegameDirectory=dst
assert(not P.saveSession(dest,h,journal,true) and files[dm])
-- Coherent older backup is still allowed, then promotion must be
-- observed before a subsequent save. No global counter.
begin(oldH,oldG)
local yes,_,_,_,id,mode=P.saveSession(dest,h,journal,true)
assert(yes and mode=="GIANTS_STAGING" and id)
assert(files[sh]==oldH and files[sg]==oldG and not files[dm])
promote()
assert(P.inspectSavePair(owner)=="MATCHED")
owner.savegameDirectory=dst
assert(P.saveSession(dest,h,journal,true))
promote()
-- Same session cannot silently accept an externally rolled-back pair.
files[sh]=oldH;files[sg]=oldG
owner.savegameDirectory=dst
assert(not P.saveSession(dest,h,journal,true) and files[dm])
-- Refuse a different slot before touching anything there.
begin(newH,newG)
owner.savegameDirectory="/profile/savegame3"
local foreignDest={mapId=owner.mapId,isValid=true,savegameDirectory=owner.savegameDirectory}
assert(not P.saveSession(foreignDest,h,journal,true))
assert(not files[P.refusalPath(foreignDest)] and not files[P.getPath(foreignDest)])
-- Ordinary absent-state fresh installation still succeeds.
begin(nil,nil)
assert(P.saveSession(dest,empty,emptyJ,true))
promote()
assert(P.inspectSavePair(owner)=="MATCHED")
-- No false fresh state after a failed journal export / interrupted save.
begin(newH,newG)
assert(not P.saveSession(dest,h,nil,true) and files[dm])
begin(newH,newG)
P.noteLoadFailure("native history mismatch")
assert(not P.saveSession(dest,h,journal,true) and files[dm])
begin(newH,newG)
assert(not P.saveSession(dest,h,nil,false) and files[dm])
-- Marker write failure is reported and not treated as protection.
begin(oldH,newG)
local oldCreate=XMLFile.create
XMLFile.create=function(name,path,root)
    if path==dm then return nil end
    return oldCreate(name,path,root)
end
local fail,reason=P.saveSession(dest,h,journal,true)
assert(not fail and reason:find("STAGED_REFUSAL_MARKER_FAILED",1,true))
XMLFile.create=oldCreate
-- Explicit recovery of the observed marker-only loss. Preserve source,
-- stage a new empty, fingerprint-bound pair; old runtime stays quarantined.
begin(nil,nil)
owner.savegameDirectory=src
files[sm]={["realismExtensionsTerrainSaveRefused#version"]=1,
    ["realismExtensionsTerrainSaveRefused#mapId"]=owner.mapId,
    ["realismExtensionsTerrainSaveRefused#reason"]="SAVE_INTERRUPTED"}
assert(P.beginSaveSession(owner))
local lostH=RealismExtensionsSpatialHistory.new({cellSizeM=0.2,maxCells=100})
local lostJ=geoApi.new(42,{unitM=1})
assert(not P.loadGeometryJournal(owner,lostJ,false) and lostJ.quarantined)
assert(not P.armRebaseline(owner,lostH,lostJ,"NO"))
assert(P.armRebaseline(owner,lostH,lostJ,"BACKUP"))
assert(not P.armRebaseline(owner,lostH,lostJ,"BACKUP"))
local savedMarker=files[sm]
owner.savegameDirectory=dst
local recovered,hc,gc,_,rebaseId,rebaseMode=P.saveSession(dest,lostH,lostJ,true)
assert(recovered and hc==0 and gc==0 and rebaseMode=="GIANTS_STAGING_REBASELINE")
assert(files[sm]==savedMarker and not files[sh] and not files[sg] and not files[dm])
assert(lostJ.quarantined and lostH.count==0)
assert(P.assessSaveState(dest).originPolicy=="UNKNOWN_PREEXISTING_GEOMETRY_V1")
promote()
assert(not files[sm] and P.assessSaveState(owner).reason==rebaseId)
owner.savegameDirectory=dst
assert(P.saveSession(dest,lostH,lostJ,true))
promote()
assert(P.beginSaveSession(owner))
local newHistory=RealismExtensionsSpatialHistory.new({cellSizeM=0.2,maxCells=100})
local newJournal=geoApi.new(42,{unitM=1})
assert(P.load(owner,newHistory) and newHistory.count==0)
assert(P.loadGeometryJournal(owner,newJournal,true) and not newJournal.quarantined)
assert(newJournal.observationCount==0 and newJournal.recoveryFenceCount==0)
assert(not P.armRebaseline(owner,newHistory,newJournal,"BACKUP"))
owner.savegameDirectory=dst
assert(P.saveSession(dest,newHistory,newJournal,true))
promote()
assert(P.assessSaveState(owner).originPolicy=="UNKNOWN_PREEXISTING_GEOMETRY_V1")
-- Tampering with the provenance flag is detected by the pair fingerprint.
local policyKey="realismExtensionsTerrain#originPolicy"
files[sh][policyKey]=nil
assert(P.inspectSavePair(owner)=="CONFLICT")
-- Surviving sidecars must not be discarded by marker-only recovery.
files[sm]=savedMarker
assert(P.beginSaveSession(owner))
assert(not P.armRebaseline(owner,lostH,lostJ,"BACKUP"))
-- Interrupted rebaseline leaves the source marker intact and a staging
-- refusal, rather than silently presenting the partial pair as fresh.
begin(nil,nil);owner.savegameDirectory=src;files[sm]=savedMarker
assert(P.beginSaveSession(owner))
assert(P.armRebaseline(owner,lostH,lostJ,"BACKUP"))
owner.savegameDirectory=dst
XMLFile.create=function(name,path,root)
    if path==dg then return nil end
    return oldCreate(name,path,root)
end
assert(not P.saveSession(dest,lostH,lostJ,true))
XMLFile.create=oldCreate
assert(files[sm]==savedMarker and files[dm] and P.inspectSavePair(dest)=="CONFLICT")
P.resetSaveSession()
assert(not P.saveSession(dest,h,journal,true))
g_currentMission={missionInfo=info}
-- Exact staged pair must carry ONLY collision-settled paid geometry.
dofile("scripts/terrain/TerrainQuantizedHeightBudget.lua")
dofile("scripts/terrain/TerrainAbsoluteVertexCandidate.lua")
dofile("scripts/terrain/TerrainMainSettledSequence.lua")
local B=RealismExtensionsTerrainQuantizedHeightBudget
local D=RealismExtensionsTerrainAbsoluteVertexCandidate
local S=RealismExtensionsTerrainMainSettledSequence
local q=255/65535
local measured=0.0038909912109375
local py=140
local heights={}
local function get(x,z) return heights[tostring(x)..":"..tostring(z)] or py end
local paidJ=geoApi.new(42,{unitM=1,sample=get})
local paidB=assert(B.new({quantumM=q,clock=function()return 1000 end}))
local candidate=assert(D.new({journal=paidJ,budget=paidB,explicitWrite=true,
    verifyExclusive=function()return true end,writeHeight=function(x,z,target)
        heights[tostring(x)..":"..tostring(z)]=get(x,z)-measured;return true end}))
local seq=assert(S.new({unitM=1,quantumM=q,explicitResearchPermission=true,
    disposableSaveConfirmed=true,privateLedgerConfirmed=true,measuredSingleDown=true,
    steps={{x=10,z=20,beforeY=py,afterY=py-q,direction="DOWN"}},
    verifyExclusive=function()return true end,readHeight=get,
    scanRay=function(x,z,u)
        local out={x=x,z=z,unitM=u,valid=9,state="OBSERVED",points={}}
        for dx=-1,1 do for dz=-1,1 do
            local a,b=x+dx,z+dz
            out.points[#out.points+1]={x=a,z=b,mainY=get(a,b),rayY=get(a,b),spanM=0}
        end end
        return out
    end,applyVerifiedStep=function()return candidate:applyOne(10,20,q,"CUMULATIVE") end}))
assert(seq:update(1000))
assert(not paidB:sealSettledDown(paidJ,"10:20",{seq}))
for _,ms in ipairs({1016,1066,1116,1132}) do assert(seq:update(ms)) end
assert(seq.state=="COMPLETE")
assert(paidB:sealSettledDown(paidJ,"10:20",{seq}))
assert(paidJ.observations["10:20"].paidDepthM==measured)
local originalReceipt=seq.receipts[1].candidateReceipt
seq.receipts[1].candidateReceipt={}
assert(not paidB:sealSettledDown(paidJ,"10:20",{seq}))
seq.receipts[1].candidateReceipt=originalReceipt
assert(paidB:sealSettledDown(paidJ,"10:20",{seq}))
-- Stage and promote as GIANTS would; reconstruct only from exact pair.
g_currentMission={missionInfo=owner}
begin(nil,nil)
assert(P.saveSession(dest,empty,paidJ,true))
promote()
local loadedPaid=geoApi.new(42,{unitM=1,sample=get})
assert(P.loadGeometryJournal(owner,loadedPaid,true))
local restoredPaid=assert(B.new({quantumM=q}))
assert(restoredPaid:seedSettledPersisted(loadedPaid,"10:20"))
local item=restoredPaid.entries["10:20"]
assert(item.committedM==measured and item.debtM==0 and item.demandTargetM==measured)
assert(not restoredPaid:requestTarget("10:20",2*q,0.1))
assert(restoredPaid:preflightRecovery("10:20",measured,q))
assert(not restoredPaid:seedSettledPersisted(loadedPaid,"10:20"))
assert(not assert(B.new({quantumM=0.004})):seedSettledPersisted(loadedPaid,"10:20"))
local bare=geoApi.new(42,{unitM=1,sample=get})
assert(bare:importSnapshot(assert(loadedPaid:exportSnapshot())))
assert(not assert(B.new({quantumM=q})):seedSettledPersisted(bare,"10:20"))
local paidField=P.GEOMETRY_ROOT..".cells.cell(0)#paidDepthM"
local oldPaid=files[sg][paidField]
assert(oldPaid~=nil)
files[sg][paidField]=nil
assert(P.inspectSavePair(owner)=="CONFLICT")
files[sg][paidField]=oldPaid
assert(P.inspectSavePair(owner)=="MATCHED")
heights["10:20"]=get(10,20)+0.00000006
local drifted=geoApi.new(42,{unitM=1,sample=get})
assert(P.loadGeometryJournal(owner,drifted,true))
assert(not assert(B.new({quantumM=q})):seedSettledPersisted(drifted,"10:20"))
assert(drifted.observations["10:20"].paidDepthM==nil)
-- Second verified DOWN, partial UP, save/reload, fresh work only.
heights["10:20"]=py-measured
local seq2=assert(S.new({unitM=1,quantumM=q,explicitResearchPermission=true,
    disposableSaveConfirmed=true,privateLedgerConfirmed=true,measuredSingleDown=true,
    steps={{x=10,z=20,beforeY=get(10,20),afterY=get(10,20)-q,direction="DOWN"}},
    verifyExclusive=function()return true end,readHeight=get,scanRay=seq.scanRay,
    applyVerifiedStep=function()return candidate:applyOne(10,20,2*q,"CUMULATIVE") end}))
for _,ms in ipairs({2000,2016,2066,2116,2132}) do assert(seq2:update(ms)) end
assert(paidB:sealSettledDown(paidJ,"10:20",{seq,seq2}))
dofile("scripts/terrain/TerrainAbsoluteRecoveryCandidate.lua")
local U=RealismExtensionsTerrainAbsoluteRecoveryCandidate
local up=assert(U.new({journal=paidJ,budget=paidB,quantumM=q,
    explicitResearchPermission=true,disposableSaveConfirmed=true,verifyExclusive=function()return true end,
    writeHeight=function(x,z,target) heights["10:20"]=get(x,z)+measured;return true end}))
local upSeq=assert(S.new({unitM=1,quantumM=q,explicitResearchPermission=true,
    disposableSaveConfirmed=true,privateLedgerConfirmed=true,
    steps={{x=10,z=20,beforeY=get(10,20),afterY=get(10,20)+measured,direction="UP"}},
    verifyExclusive=function()return true end,readHeight=get,scanRay=seq.scanRay,
    applyVerifiedStep=function()return up:applyOnce(10,20) end}))
assert(upSeq:update(3000))
assert(not paidB:sealSettledPartial(paidJ,"10:20",upSeq))
for _,ms in ipairs({3016,3066,3116,3132}) do assert(upSeq:update(ms)) end
assert(paidB:sealSettledPartial(paidJ,"10:20",upSeq))
assert(paidJ.recoveryFences["10:20"].paidRemainingM==measured)
begin(files[sh],files[sg])
assert(P.saveSession(dest,empty,paidJ,true))
promote()
local partialJ=geoApi.new(42,{unitM=1,sample=get})
assert(P.loadGeometryJournal(owner,partialJ,true))
local partialB=assert(B.new({quantumM=q,clock=function()return 4000 end}))
assert(partialB:seedSettledPartial(partialJ,"10:20"))
assert(not partialB:requestTarget("10:20",2*q,0.1))
assert(not partialB:observeFreshDamage("10:20",partialJ,{}))
dofile("scripts/terrain/TerrainWorkedPatchShadow.lua")
local W=RealismExtensionsTerrainWorkedPatchShadow
local observer=W.newObserver({privateContinuation=true})
assert(observer.restorePersistedPartial(partialJ,"10:20",partialB,4000))
assert(not observer.previewCredit(partialJ,"10:20",q))
assert(not observer.measuredTerminal(partialJ,"10:20",q,partialB))
assert(not W.restorePersistedPartial(partialJ,"10:20",partialB,4000))
local vehicle={rootNode=1}
local travel=0
local previousTranslation=getWorldTranslation
getWorldTranslation=function()return travel,0,0 end
local op={vehicle=vehicle,physicallyWorking=true,processedArea=1,speedKph=5,
    operationKind="CULTIVATOR",geometry={xs=9.5,zs=19.5,ux=1,uz=0,vx=0,vz=1},
    toolProfile={id="TEST",surfaceRegrade01=1},nowMs=4000}
assert(not observer.observe(op,1,partialJ))
for i=1,3 do
    op.nowMs=4000+i*300;travel=i*0.5
    assert(observer.observe(op,2,partialJ))
end
assert(observer.closePass(vehicle,"CULTIVATOR",{passId=2,reason="INACTIVE",
    startedMs=4300,lastActiveMs=4900,distanceM=1.2})==1)
assert(observer.measuredTerminal(partialJ,"10:20",q,partialB).raiseM==measured)
getWorldTranslation=previousTranslation
local partialField=P.GEOMETRY_ROOT..".recoveryFences.fence(0)#paidLastRaiseM"
local previous=files[sg][partialField]
assert(previous)
files[sg][partialField]=nil;assert(P.inspectSavePair(owner)=="CONFLICT")
files[sg][partialField]=previous;assert(P.inspectSavePair(owner)=="MATCHED")
heights["10:20"]=get(10,20)+0.00000006
local changedJ=geoApi.new(42,{unitM=1,sample=get})
assert(P.loadGeometryJournal(owner,changedJ,true))
assert(not assert(B.new({quantumM=q})):seedSettledPartial(changedJ,"10:20"))
-- Resume the exact original-height closure after restart, with current
-- neighbors, no invented historical envelope, fresh work only.
heights["10:20"]=py-measured
dofile("scripts/terrain/TerrainWorkedRecoveryPlanner.lua")
dofile("scripts/terrain/TerrainWorkedRecoveryExecutor.lua")
local Planner=RealismExtensionsTerrainWorkedRecoveryPlanner
local Executor=RealismExtensionsTerrainWorkedRecoveryExecutor
assert(observer.persistedPartialReference(partialJ,"10:20",partialB))
local plan=assert(Planner.plan(partialJ,10,20,1,q,0.02,1,observer,nil,true))
assert(not plan.hasPreDamageSnapshot and #plan.steps==1 and plan.steps[1].measuredTerminal)
-- An external hill at a neighbor may not be silently restored. Current
-- envelope is captured and guarded by executor + collision sequence.
local calls=0
local terminalSeq=assert(S.new({unitM=1,quantumM=q,explicitResearchPermission=true,
    disposableSaveConfirmed=true,privateLedgerConfirmed=true,
    steps={{x=10,z=20,beforeY=get(10,20),afterY=py,direction="UP"}},
    verifyExclusive=function()return true end,readHeight=get,scanRay=seq.scanRay,
    applyVerifiedStep=function()
        local exec=assert(Executor.new({journal=partialJ,budget=partialB,quantumM=q,
            ix=10,iz=20,radius=1,gradient=0.02,maxCalls=1,observer=observer,
            allowMeasuredTerminal=true,continuationClock=function()return 5100 end,
            explicitResearchPermission=true,disposableSaveConfirmed=true,privateLedgerConfirmed=true,
            verifyExclusive=function()return true end,
            writeHeight=function(x,z,target) calls=calls+1;heights["10:20"]=py;return true end}))
        local out=assert(exec:run())
        assert(out.state=="VERIFIED_PREFIX" and out.calls==1 and out.receipts[1].completed)
        return out.receipts[1].candidateReceipt
    end}))
for _,ms in ipairs({5100,5116,5166,5216,5232}) do assert(terminalSeq:update(ms)) end
assert(terminalSeq.state=="COMPLETE" and calls==1 and get(10,20)==py)
assert(partialJ.observations["10:20"]==nil and partialJ.recoveryFences["10:20"].completed)
assert(partialB:sealSettledCompleted(partialJ,"10:20",terminalSeq))
assert(not observer.previewCredit(partialJ,"10:20",q))
assert(not partialB:requestTarget("10:20",2*q,0.1))
begin(files[sh],files[sg])
assert(P.saveSession(dest,empty,partialJ,true))
promote()
local finalJ=geoApi.new(42,{unitM=1,sample=get})
assert(P.loadGeometryJournal(owner,finalJ,true))
assert(finalJ.observations["10:20"]==nil and finalJ.recoveryFences["10:20"].completed
    and finalJ.recoveryFences["10:20"].accounted)
assert(not assert(B.new({quantumM=q})):seedSettledPartial(finalJ,"10:20"))
local completedB=assert(B.new({quantumM=q,clock=function()return 6000 end}))
assert(completedB:seedSettledCompleted(finalJ,"10:20"))
assert(not completedB:requestTarget("10:20",q,0.1))
assert(not completedB:observeFreshDamage("10:20",finalJ,{}))
local completedObserver=W.newObserver({privateContinuation=true,multiContinuation=true})
assert(completedObserver.restorePersistedRegion(finalJ,{"10:20"},completedB,6000))
assert(completedObserver.completedReference(finalJ,"10:20",completedB))
assert(not completedObserver.previewCredit(finalJ,"10:20",q))
local completeField=P.GEOMETRY_ROOT..".recoveryFences.fence(0)#paidRemainingM"
assert(files[sg][completeField]=="0")
files[sg][completeField]="0.001";assert(P.inspectSavePair(owner)=="CONFLICT")
files[sg][completeField]="0";assert(P.inspectSavePair(owner)=="MATCHED")
-- Mixed partial/completed region in the exact staged pair. Build a
-- second independent real candidate chain on adjacent native vertex.
local nextJ=finalJ
local nextB=assert(B.new({quantumM=q,clock=function()return 7000 end}))
local nextD=assert(D.new({journal=nextJ,budget=nextB,explicitWrite=true,
    verifyExclusive=function()return true end,
    writeHeight=function(x,z,target)heights["11:20"]=get(x,z)-measured;return true end}))
local chain={}
local function downAdjacent(i,t)
    local before=get(11,20)
    local s=assert(S.new({unitM=1,quantumM=q,explicitResearchPermission=true,
        disposableSaveConfirmed=true,privateLedgerConfirmed=true,measuredSingleDown=true,
        steps={{x=11,z=20,beforeY=before,afterY=before-q,direction="DOWN"}},
        verifyExclusive=function()return true end,readHeight=get,scanRay=seq.scanRay,
        applyVerifiedStep=function()return nextD:applyOne(11,20,i*q,"CUMULATIVE") end}))
    for _,dt in ipairs({0,16,66,116,132}) do assert(s:update(t+dt)) end
    chain[#chain+1]=s;assert(nextB:sealSettledDown(nextJ,"11:20",chain))
end
downAdjacent(1,7000);downAdjacent(2,7200)
local nextUp=assert(U.new({journal=nextJ,budget=nextB,quantumM=q,
    explicitResearchPermission=true,disposableSaveConfirmed=true,verifyExclusive=function()return true end,
    writeHeight=function(x,z,target)heights["11:20"]=get(x,z)+measured;return true end}))
local nseq=assert(S.new({unitM=1,quantumM=q,explicitResearchPermission=true,
    disposableSaveConfirmed=true,privateLedgerConfirmed=true,
    steps={{x=11,z=20,beforeY=get(11,20),afterY=get(11,20)+measured,direction="UP"}},
    verifyExclusive=function()return true end,readHeight=get,scanRay=seq.scanRay,
    applyVerifiedStep=function()return nextUp:applyOnce(11,20) end}))
for _,dt in ipairs({0,16,66,116,132}) do assert(nseq:update(7400+dt)) end
assert(nextB:sealSettledPartial(nextJ,"11:20",nseq))
begin(files[sh],files[sg]);assert(P.saveSession(dest,empty,nextJ,true));promote()
local mixedJ=geoApi.new(42,{unitM=1,sample=get})
assert(P.loadGeometryJournal(owner,mixedJ,true))
local mixedB=assert(B.new({quantumM=q,clock=function()return 8000 end}))
assert(mixedB:seedSettledCompleted(mixedJ,"10:20"))
assert(mixedB:seedSettledPartial(mixedJ,"11:20"))
local mixedW=W.newObserver({privateContinuation=true,multiContinuation=true})
assert(not mixedW.restorePersistedRegion(mixedJ,{"10:20","bad"},mixedB,8000))
assert(mixedW.creditJournal==nil)
assert(mixedW.restorePersistedRegion(mixedJ,{"10:20","11:20"},mixedB,8000))
assert(mixedW.completedReference(mixedJ,"10:20",mixedB))
assert(mixedW.persistedPartialReference(mixedJ,"11:20",mixedB))
assert(not mixedW.previewCredit(mixedJ,"11:20",q))
assert(not mixedW.previewCredit(mixedJ,"10:20",q))
-- New pass after restart; completed neighbor must not block planning.
getWorldTranslation=function()return travel,0,0 end
op.geometry.xs=10.5
for i=1,3 do op.nowMs=8000+i*300;travel=travel+0.5;assert(mixedW.observe(op,3,mixedJ)) end
assert(mixedW.closePass(vehicle,"CULTIVATOR",{passId=3,reason="INACTIVE",
    startedMs=8300,lastActiveMs=8900,distanceM=1.2})==1)
getWorldTranslation=previousTranslation
local mixedPlan=assert(Planner.plan(mixedJ,11,20,1,q,0.02,1,mixedW,nil,true))
assert(#mixedPlan.steps==1 and mixedPlan.steps[1].key=="11:20" and mixedPlan.steps[1].measuredTerminal)
-- Career-bound admission reads this real matched pair, not a copy of
-- an experimental ledger. Local failure must not quarantine the map.
dofile("scripts/terrain/TerrainCareerMainAdmission.lua")
local A=RealismExtensionsTerrainCareerMainAdmission
local admission=A.inspectRegion(mixedJ,11,20,9000)
assert(admission.state=="RECOVERY_REFERENCE_READY" and admission.partial==1
    and admission.completed==1 and admission.depthSumM==measured)
assert(admission.savedQuantumM==q and admission.authorizesMainWrite==false)
-- Save interrupted native 3x3 footprint as unknown next to a separate
-- certified partial/completed region. The exact pair must still load.
;(function()
local uncertain={}
for x=99,101 do for z=99,101 do
    uncertain[#uncertain+1]={key=x..":"..z,x=x,z=z,beforeY=get(x,z)}
end end
heights["100:100"]=py-measured
assert(mixedJ:denyUnsettledAbsolute(uncertain,"SAVE_INTERRUPTED_TEST"))
begin(files[sh],files[sg]);assert(P.saveSession(dest,empty,mixedJ,true));promote()
local interruptedJ=geoApi.new(42,{unitM=1,sample=get})
assert(P.loadGeometryJournal(owner,interruptedJ,true))
assert(interruptedJ.paidPairVerified and not interruptedJ.quarantined)
assert(A.inspectRegion(interruptedJ,100,100,9000).reason=="LOCAL_UNCERTIFIED_REFERENCE")
assert(A.inspectRegion(interruptedJ,11,20,9000).state=="RECOVERY_REFERENCE_READY")
assert(A.inspectRegion(interruptedJ,200,200,9000).state=="FRESH_MODEL_REGION")
for _,v in ipairs(uncertain) do assert(interruptedJ.observations[v.key].owned==false) end
end)()
heights["11:20"]=get(11,20)+0.00000006
assert(A.inspectRegion(mixedJ,11,20,9000).reason=="LOCAL_HEIGHT_CHANGED")
assert(not mixedJ.quarantined)
assert(A.inspectRegion(mixedJ,100,100,9000).reason=="LOCAL_UNCERTIFIED_REFERENCE")
assert(A.inspectRegion(mixedJ,200,200,9000).state=="FRESH_MODEL_REGION")
heights["11:20"]=py-measured
-- Actual paired region restart through the authoritative mission adapter.
;(function()
    dofile("scripts/terrain/TerrainMainFootprintGate.lua")
    dofile("scripts/terrain/TerrainAbsoluteHeightPlanner.lua")
    dofile("scripts/terrain/TerrainRegionalPreflight.lua")
    dofile("scripts/terrain/TerrainRegionalPilot.lua")
    -- Save a one-step DOWN beside the already partial/completed pair.
    heights["11:20"]=py-measured
    local oneJ=geoApi.new(42,{unitM=1,sample=get})
    assert(P.loadGeometryJournal(owner,oneJ,true))
    local oneB=assert(B.new({quantumM=q,clock=function()return 9500 end}))
    local oneD=assert(D.new({journal=oneJ,budget=oneB,explicitWrite=true,
        verifyExclusive=function()return true end,
        writeHeight=function(x,z,target)heights[x..":"..z]=get(x,z)-measured;return true end}))
    local one=assert(S.new({unitM=1,quantumM=q,explicitResearchPermission=true,
        disposableSaveConfirmed=true,privateLedgerConfirmed=true,measuredSingleDown=true,
        steps={{x=12,z=20,beforeY=py,afterY=py-q,direction="DOWN"}},
        verifyExclusive=function()return true end,readHeight=get,scanRay=seq.scanRay,
        applyVerifiedStep=function()return oneD:applyOne(12,20,q,"CUMULATIVE") end}))
    for _,dt in ipairs({0,16,66,116,132}) do assert(one:update(9500+dt)) end
    assert(oneB:sealSettledDown(oneJ,"12:20",{one}))
    -- Also persist a full two-step DOWN that has never been cultivated.
    local chain={}
    for n=1,2 do
        local y=get(11,21)
        local s=assert(S.new({unitM=1,quantumM=q,explicitResearchPermission=true,
            disposableSaveConfirmed=true,privateLedgerConfirmed=true,measuredSingleDown=true,
            steps={{x=11,z=21,beforeY=y,afterY=y-q,direction="DOWN"}},
            verifyExclusive=function()return true end,readHeight=get,scanRay=seq.scanRay,
            applyVerifiedStep=function()return oneD:applyOne(11,21,n*q,"CUMULATIVE") end}))
        for _,dt in ipairs({0,16,66,116,132}) do assert(s:update(9800+n*200+dt)) end
        chain[#chain+1]=s;assert(oneB:sealSettledDown(oneJ,"11:21",chain))
    end
    begin(files[sh],files[sg]);assert(P.saveSession(dest,empty,oneJ,true));promote()
    local loaded=geoApi.new(42,{unitM=1,sample=get})
    assert(P.loadGeometryJournal(owner,loaded,true))
    local rt={geometryJournal=loaded,absoluteShadow=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1})),
        writer={getQueueSize=function()return 0 end}}
    RealismExtensionsTerrainRuntime=rt
    g_currentMission={terrainRootNode=42,time=0,missionInfo={isValid=true,mapId="test",savegameDirectory="copy"}}
    RealismExtensionsConfig={modules={TerrainDeformation=true,TerrainPermanentActuator="SHADOW"}}
    RealismExtensionsTerrainPassTracker={started=0,getDiagnostics=function()return {passActive=0,shadowCloseErrors=0} end}
    RealismExtensionsTerrainNativeQueueProbe={owner={},stats={submissions=0},pollIntegrity=function()return true end}
    RealismExtensionsTerrainNativeSpatialProbe={owner={},stats={directSubmissions=0,queueSubmissions=0},
        checkIntegrity=function()return true end}
    RealismExtensionsLoadedContactRegistry={overlapsCircle=function()return false end}
    RealismExtensionsTerrainControlledWriteTrial={isSinglePlayer=function()return true end}
    RealismExtensionsTerrainAbsoluteSetterCalibration={}
    RealismExtensionsTerrainRegionalSession={isSearching=function()return false end}
    local mission=g_currentMission
    RealismExtensionsTerrainWheelCollisionProbe={scanMainRay=function(m,x,z,u)
        if m~=mission or m~=g_currentMission or type(x)~="number"
            or type(z)~="number" or u~=1 then return nil,"RAY_CONTEXT_UNAVAILABLE" end
        return seq.scanRay(x,z,u)
    end}
    local calls=0
    setTerrainHeightAtWorldPos=function(node,x,y,z,target)
        assert(node==42 and y==0)
        calls=calls+1;heights[x..":"..z]=get(x,z)+measured;return true
    end
    A.reset()
    assert(not A.resumeAuthoritative(rt,true,11,20,q,"NO"))
    assert(not A.resumeAuthoritative(rt,true,11,20,0.004,"COPY"))
    assert(not A.resumeAuthoritative(rt,true,100,100,q,"COPY"))
    local ok,why=A.resumeAuthoritative(rt,true,11,20,q,"COPY")
    assert(ok,why)
    local pilot=A.transaction.pilot
    assert(pilot.resumed and pilot.j==loaded and pilot.state=="WAIT_WORK" and #pilot.selected==3)
    assert(not pilot.work.previewCredit(loaded,"11:20",q))
    assert(not pilot.work.previewCredit(loaded,"12:20",q))
    assert(not pilot.b:requestTarget("12:20",2*q,0.1))
    for tm=16,800,16 do g_currentMission.time=tm;A.update(rt,true) end
    assert(calls==0)
    local now=g_currentMission.time
    getWorldTranslation=function()return travel,0,0 end
    for id,point in ipairs({{11,20},{12,20},{11,21},{11,21}}) do
        local x,z=point[1],point[2]
        local k=x..":"..z
        RealismExtensionsTerrainPassTracker.started=id
        local start=now+300
        op.geometry.xs=x-0.5;op.geometry.zs=z-0.5
        for i=0,2 do now=start+i*300;g_currentMission.time=now;op.nowMs=now;travel=travel+0.5
            assert(A.observeWork(op,id)) end
        assert(A.closeWork(vehicle,"CULTIVATOR",{passId=id,reason="INACTIVE",
            startedMs=start,lastActiveMs=now,distanceM=1.2})==1)
        local deadline=now+3000
        while A.active() and calls<id and now<deadline do
            now=now+16;g_currentMission.time=now;A.update(rt,true)
        end
        while A.active() and pilot.recoverySettled<id and now<deadline do
            now=now+16;g_currentMission.time=now;A.update(rt,true)
        end
        assert(pilot.recoverySettled==id,pilot.reason or pilot.state)
        if id==3 then
            assert(get(x,z)==py-measured and geoApi.validPaidPartial(loaded.recoveryFences[k]))
            assert(pilot.work.persistedPartialReference(loaded,k,pilot.b))
            -- An idle tick may not spend the rest of the same pass.
            for _=1,50 do now=now+16;g_currentMission.time=now;A.update(rt,true) end
            assert(calls==3 and A.active())
        else
            assert(get(x,z)==py and geoApi.validPaidCompleted(loaded.recoveryFences[k]))
        end
    end
    assert(not A.active() and calls==4 and A.lastTransaction.state=="COMPLETE")
    assert(not loaded.quarantined and loaded.observations["100:100"].owned==false)
    getWorldTranslation=previousTranslation
    RealismExtensionsTerrainRuntime=nil;A.reset()
    g_currentMission={missionInfo=owner}
    begin(files[sh],files[sg]);assert(P.saveSession(dest,empty,loaded,true));promote()
    local done=geoApi.new(42,{unitM=1,sample=get})
    assert(P.loadGeometryJournal(owner,done,true))
    for x=10,12 do assert(geoApi.validPaidCompleted(done.recoveryFences[x..":20"])) end
    assert(geoApi.validPaidCompleted(done.recoveryFences["11:21"]))
    print("authoritative mixed paired restart: exact terminal and resumed two-step recovery PASS")
end)()
g_currentMission={missionInfo=info}
-- Clients never write authoritative history or geometry journal.
g_server=nil
local clientOk=RealismExtensionsTerrainPersistence.save(g_currentMission.missionInfo,h)
assert(clientOk==false)
assert(RealismExtensionsTerrainPersistence.saveGeometryJournal(
    g_currentMission.missionInfo,journal
)==false)

print("terrain_persistence_harness: OK")
