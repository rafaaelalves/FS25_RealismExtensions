RealismExtensionsTerrainPersistence = {
    FILE_NAME = "realismExtensionsTerrain.xml",
    ROOT_KEY = "realismExtensionsTerrain",
    FORMAT_VERSION = 2
}

local Persistence = RealismExtensionsTerrainPersistence

Persistence.GEOMETRY_SAMPLE_LIMIT = 512
Persistence.GEOMETRY_TOLERANCE_M = 0.005
Persistence.GEOMETRY_MISMATCH_RATIO = 0.10

local function sampleTerrainHeight(x, z)
    if getTerrainHeightAtWorldPos == nil
        or g_terrainNode == nil
        or g_terrainNode == 0 then
        return nil
    end
    local ok, value = pcall(getTerrainHeightAtWorldPos, g_terrainNode, x, 0, z)
    if ok and type(value) == "number" then return value end
    return nil
end

local function getMapIdentity()
    local mission = g_currentMission
    local info = mission ~= nil and mission.missionInfo or nil
    if info == nil then return nil end
    return tostring(info.mapId or info.mapTitle or "")
end

function Persistence.getPath(missionInfo)
    if missionInfo == nil or type(missionInfo.savegameDirectory)~="string"
        or missionInfo.savegameDirectory=="" then return nil end
    return missionInfo.savegameDirectory .. "/" .. Persistence.FILE_NAME
end

-- Cohort identity is a deterministic content fingerprint of BOTH
-- snapshots, not an ever-increasing counter (backups can fork history).
-- This is a mismatch detector, not authentication or a GIANTS save ID.
-- Old formats stay readable; no global registry outside the save folder.
local function cohort(map,history,geometry)
    local a,b=0,0
    local function feed(s)
        for i=1,#s do
            local n=s:byte(i)
            a=(a*131+n)%2147483647
            b=(b*137+n)%2147483629
        end
    end
    local function encode(v)
        local t=type(v)
        if t=="table" then
            local keys={}
            for k in pairs(v) do keys[#keys+1]=k end
            table.sort(keys,function(x,y)
                if type(x)==type(y) then return x<y end
                return type(x)<type(y)
            end)
            feed("{")
            for _,k in ipairs(keys) do encode(k);encode(v[k]) end
            feed("}")
        elseif t=="string" or t=="number" or t=="boolean" then
            if t=="number" and (v~=v or math.abs(v)==math.huge) then
                error("nonfinite snapshot")
            end
            local s=t=="number" and string.format("%.17g",v) or tostring(v)
            feed(t..":"..#s..":"..s..";")
        else error("unsupported snapshot value") end
    end
    encode(map);encode(history);encode(geometry)
    return string.format("REPAIR1-%d-%d",a,b)
end
local function pairHeader(path,root)
    if not path or not fileExists(path) then return "",false end
    local ok,xml=pcall(XMLFile.load,root,path)
    if not ok or not xml then return nil,true end
    local read,id=pcall(xml.getString,xml,root.."#savePairId","")
    pcall(xml.delete,xml)
    if not read or type(id)~="string" then return nil,true end
    if id~="" and not id:match("^REPAIR1%-%d+%-%d+$") then return nil,true end
    return id,true
end
function Persistence.inspectSavePair(info)
    local hp,gp=Persistence.getPath(info),Persistence.getGeometryPath(info)
    if not hp or not gp then return "CONFLICT","RE_SAVE_PATH_UNAVAILABLE" end
    local h,he=pairHeader(hp,Persistence.ROOT_KEY)
    local g,ge=pairHeader(gp,Persistence.GEOMETRY_ROOT)
    local presence={history=he,geometry=ge}
    if h==nil or g==nil then return "CONFLICT","RE_SAVE_PAIR_HEADER_UNREADABLE",presence end
    if h=="" and g=="" then return "LEGACY",he and ge and "UNBOUND_PAIR" or "UNBOUND_OR_NEW",presence end
    if not he or not ge or h=="" or g=="" or h~=g then
        return "CONFLICT","RE_SAVE_PAIR_MISMATCH",presence
    end
    return "MATCHED",h,presence
end

-- Distinguish missing state from a proven mismatch. Missing files are
-- not evidence that the save is new. Never read a different slot or
-- resurrect files from modSettings or a newer backup.
function Persistence.assessSaveState(info)
    local status,reason,present=Persistence.inspectSavePair(info)
    local a={pairStatus=status,reason=reason,
        historyPresent=present and present.history==true or false,
        geometryPresent=present and present.geometry==true or false}
    if status=="CONFLICT" then
        a.state="CONFLICT"
        a.message="RE terrain sidecars inconsistent or unreadable; keep both files from the same backup. No trusted MAIN restore."
        a.noticeKey="re_terrainSaveConflict"
        a.restrictAutomatic=true
    elseif status=="MATCHED" then
        a.state="PAIRED"
        a.message="RE terrain sidecar IDs match; native height and provenance checks still required."
    elseif not a.historyPresent and not a.geometryPresent then
        a.state="NO_PREVIOUS_STATE"
        a.message="No RE terrain XMLs in this save. New installation or backup without RE state; earlier deformation references are unknown. Start new observations only; no reconstruction of old ruts. Back up the whole savegame folder."
        a.noticeKey="re_terrainSaveAbsent"
        a.restrictAutomatic=true
    elseif not a.historyPresent or not a.geometryPresent then
        a.state="LEGACY_INCOMPLETE"
        a.message="Only one legacy RE terrain XML exists; earlier state may be incomplete. Existing legacy checks apply; no automatic MAIN writes this session."
        a.noticeKey="re_terrainSaveIncomplete"
        a.restrictAutomatic=true
    else
        a.state="LEGACY_UNBOUND"
        a.message="Legacy RE terrain XMLs have no shared pair identity; existing native/provenance checks apply."
    end
    return a
end
-- One nonblocking local notification per load. The log remains the
-- authoritative detailed message, including on dedicated servers.
-- Called from update after HUD exists, not from save/load callbacks.
function Persistence.presentLoadNotice(a,mission,i18n)
    if not a or not a.noticeKey or a.noticeAttempted or not mission
        or not mission.hud or type(mission.addIngameNotification)~="function"
        or not FSBaseMission or FSBaseMission.INGAME_NOTIFICATION_INFO==nil then
        return false
    end
    local msg=a.message
    if i18n and type(i18n.getText)=="function" then
        local ok,v=pcall(i18n.getText,i18n,a.noticeKey)
        if ok and type(v)=="string" and v~="" and v~=a.noticeKey then msg=v end
    end
    a.noticeAttempted=true
    local ok,v=pcall(mission.addIngameNotification,mission,
        FSBaseMission.INGAME_NOTIFICATION_INFO,msg)
    return ok and v~=false
end
-- Internal capability for the two writers; no standalone update of
-- one member of a bound pair. Pre-export both before opening either XML.
local pairedWrite
function Persistence.savePair(info,history,journal)
    if g_server==nil or not info or info.isValid~=true or not history or not journal then
        return false,"RE_SAVE_PAIR_CONTEXT_UNAVAILABLE"
    end
    local status,why=Persistence.inspectSavePair(info)
    if status=="CONFLICT" then return false,why end
    local hs=history:exportSnapshot()
    local gs,reason=journal:exportSnapshot()
    if not gs then return false,reason end
    local ok,id=pcall(cohort,getMapIdentity() or "",hs,gs)
    if not ok then return false,"RE_SAVE_PAIR_FINGERPRINT_FAILED" end
    pairedWrite={id=id,history=hs,geometry=gs}
    local ran,saved,detail,geoCount,unknown=pcall(function()
        local good,n=Persistence.save(info,history,{expectGeometryJournal=true})
        if not good then return false,n end
        local geoOk,g,u=Persistence.saveGeometryJournal(info,journal)
        if not geoOk then return false,g end
        return true,n,g,u
    end)
    pairedWrite=nil
    if not ran then return false,"RE_SAVE_PAIR_WRITE_EXCEPTION:"..tostring(saved) end
    if not saved then return false,detail end
    local verified,actual=Persistence.inspectSavePair(info)
    if verified~="MATCHED" or actual~=id then
        return false,"RE_SAVE_PAIR_READBACK_MISMATCH"
    end
    return true,detail,geoCount,unknown,id
end
function Persistence.save(missionInfo, history, options)
    if g_server == nil or history == nil or missionInfo == nil
        or missionInfo.isValid ~= true then
        return false, "not authoritative save context"
    end

    local path = Persistence.getPath(missionInfo)
    if path == nil then return false, "savegame directory unavailable" end

    if not pairedWrite then
        local status=Persistence.inspectSavePair(missionInfo)
        if status~="LEGACY" then return false,"RE_SAVE_PAIR_REQUIRES_BOTH_SIDECARS" end
    end
    local snapshot = pairedWrite and pairedWrite.history or history:exportSnapshot()
    local xmlFile = XMLFile.create(
        "realismExtensionsTerrain",
        path,
        Persistence.ROOT_KEY
    )
    if xmlFile == nil then return false, "unable to create terrain history XML" end

    local root = Persistence.ROOT_KEY
    xmlFile:setInt(root .. "#formatVersion", Persistence.FORMAT_VERSION)
    if pairedWrite then xmlFile:setString(root.."#savePairId",pairedWrite.id) end
    xmlFile:setString(root .. "#mapId", getMapIdentity() or "")
    xmlFile:setFloat(root .. "#cellSizeM", snapshot.cellSizeM)
    xmlFile:setInt(root .. "#historyVersion", snapshot.version)
    -- This non-atomic cross-sidecar presence witness prevents an expected
    -- recovered MAIN journal from disappearing silently after a crash.
    -- No mechanical XML format upgrade; absent field in old files is false.
    xmlFile:setBool(root .. "#geometryJournalExpected",
        type(options)=="table" and options.expectGeometryJournal==true)

    for i, cell in ipairs(snapshot.cells) do
        local key = string.format("%s.cells.cell(%d)", root, i - 1)
        xmlFile:setInt(key .. "#ix", cell.ix)
        xmlFile:setInt(key .. "#iz", cell.iz)

        local h = cell.history or {}
        -- Optional v3 observation; do not interpret legacy #surfaceHeightM
        -- (post-save geometry consistency check) as a pre-deformation target.
        if h.preDeformHeightM ~= nil then
            xmlFile:setFloat(key .. "#preDeformHeightM", h.preDeformHeightM)
        end
        if h.rutDepthM ~= nil then xmlFile:setFloat(key .. "#rutDepthM", h.rutDepthM) end
        if h.longitudinalShearDistanceM ~= nil then xmlFile:setFloat(key .. "#longitudinalShearDistanceM", h.longitudinalShearDistanceM) end
        if h.lateralShearDistanceM ~= nil then xmlFile:setFloat(key .. "#lateralShearDistanceM", h.lateralShearDistanceM) end
        if h.slipExcavationDistanceM ~= nil then xmlFile:setFloat(key .. "#slipExcavationDistanceM", h.slipExcavationDistanceM) end
        if h.deformationExposure ~= nil then xmlFile:setFloat(key .. "#deformationExposure", h.deformationExposure) end
        if h.passCount ~= nil then xmlFile:setInt(key .. "#passCount", h.passCount) end
        if h.maintenanceAgePeriods ~= nil then
            xmlFile:setInt(
                key .. "#maintenanceAgePeriods",
                math.max(0, math.floor(h.maintenanceAgePeriods))
            )
        end

        local worldX = cell.ix * snapshot.cellSizeM
        local worldZ = cell.iz * snapshot.cellSizeM
        local surfaceHeightM = sampleTerrainHeight(worldX, worldZ)
        if surfaceHeightM ~= nil then
            xmlFile:setFloat(key .. "#surfaceHeightM", surfaceHeightM)
        end
    end

    local saved,result=pcall(xmlFile.save,xmlFile)
    xmlFile:delete()
    if not saved or result==false then return false,"TERRAIN_HISTORY_XML_SAVE_FAILED" end
    return true, #snapshot.cells
end

function Persistence.load(missionInfo, history)
    if g_server == nil or history == nil then
        return false, "not authoritative load context"
    end

    local status,why=Persistence.inspectSavePair(missionInfo)
    if status=="CONFLICT" then return false,why,true end
    local path = Persistence.getPath(missionInfo)
    if path == nil or fileExists(path) ~= true then
        return false, "no persisted terrain history"
    end

    local xmlFile = XMLFile.load("realismExtensionsTerrain", path)
    if xmlFile == nil then return false, "unable to load terrain history XML" end

    local root = Persistence.ROOT_KEY
    local formatVersion = xmlFile:getInt(root .. "#formatVersion", 0)
    local mapId = xmlFile:getString(root .. "#mapId", "")
    local cellSizeM = xmlFile:getFloat(root .. "#cellSizeM", -1)
    local historyVersion = xmlFile:getInt(root .. "#historyVersion", 0)
    local geometryExpected=xmlFile:getBool(
        root .. "#geometryJournalExpected",false)==true

    if formatVersion ~= Persistence.FORMAT_VERSION then
        xmlFile:delete()
        return false, "format version mismatch",geometryExpected
    end
    if mapId ~= (getMapIdentity() or "") then
        xmlFile:delete()
        return false, "map identity mismatch",geometryExpected
    end

    local snapshot = {
        version = historyVersion,
        cellSizeM = cellSizeM,
        cells = {}
    }

    xmlFile:iterate(root .. ".cells.cell", function(_, key)
        local cell = {
            ix = xmlFile:getInt(key .. "#ix"),
            iz = xmlFile:getInt(key .. "#iz"),
            history = {},
            surfaceHeightM = xmlFile:getFloat(key .. "#surfaceHeightM")
        }
        if cell.ix == nil or cell.iz == nil then return end

        local h = cell.history
        h.preDeformHeightM = xmlFile:getFloat(key .. "#preDeformHeightM")
        h.rutDepthM = xmlFile:getFloat(key .. "#rutDepthM")
        h.longitudinalShearDistanceM = xmlFile:getFloat(key .. "#longitudinalShearDistanceM")
        h.lateralShearDistanceM = xmlFile:getFloat(key .. "#lateralShearDistanceM")
        h.slipExcavationDistanceM = xmlFile:getFloat(key .. "#slipExcavationDistanceM")
        h.deformationExposure = xmlFile:getFloat(key .. "#deformationExposure")
        h.passCount = xmlFile:getInt(key .. "#passCount")
        h.maintenanceAgePeriods =
            xmlFile:getInt(key .. "#maintenanceAgePeriods", 0)
        snapshot.cells[#snapshot.cells + 1] = cell
    end)

    xmlFile:delete()

    -- Compare a bounded sample of persisted absolute surface heights with the
    -- terrain that GIANTS actually loaded. If the sidecar survived but the
    -- heightmap did not, restoring RE's rut/shear memory would create an
    -- impossible state ("deep rut internally, flat terrain visually").
    local sampleCount = math.min(
        #snapshot.cells,
        math.max(1, Persistence.GEOMETRY_SAMPLE_LIMIT)
    )
    local checked, mismatches, maxDelta = 0, 0, 0
    if sampleCount > 0 then
        local stride = math.max(1, math.floor(#snapshot.cells / sampleCount))
        local i = 1
        while i <= #snapshot.cells and checked < sampleCount do
            local cell = snapshot.cells[i]
            local expected = tonumber(cell.surfaceHeightM)
            if expected ~= nil then
                local x = cell.ix * snapshot.cellSizeM
                local z = cell.iz * snapshot.cellSizeM
                local actual = sampleTerrainHeight(x, z)
                if actual ~= nil then
                    checked = checked + 1
                    local delta = math.abs(actual - expected)
                    maxDelta = math.max(maxDelta, delta)
                    if delta > Persistence.GEOMETRY_TOLERANCE_M then
                        mismatches = mismatches + 1
                    end
                end
            end
            i = i + stride
        end
    end

    if checked > 0 then
        local ratio = mismatches / checked
        if ratio >= Persistence.GEOMETRY_MISMATCH_RATIO then
            return false, string.format(
                "geometry mismatch checked=%d mismatches=%d ratio=%.3f maxDelta=%.4f",
                checked,
                mismatches,
                ratio,
                maxDelta
            ),geometryExpected
        end
    end

    local ok, reason = history:importSnapshot(snapshot)
    if not ok then return false, reason,geometryExpected end
    return true, #snapshot.cells,geometryExpected
end


-- Separate experimental provenance sidecar. The old v2 mechanical-history
-- XML remains unchanged, so the new grid domain cannot corrupt legacy saves.
Persistence.GEOMETRY_FILE_NAME = "realismExtensionsGeometryJournal.xml"
Persistence.GEOMETRY_ROOT = "realismExtensionsGeometryJournal"

function Persistence.getGeometryPath(missionInfo)
    if missionInfo==nil or type(missionInfo.savegameDirectory)~="string"
        or missionInfo.savegameDirectory=="" then return nil end
    return missionInfo.savegameDirectory.."/"..Persistence.GEOMETRY_FILE_NAME
end

function Persistence.saveGeometryJournal(missionInfo,journal)
    if g_server==nil or missionInfo==nil or missionInfo.isValid~=true
        or journal==nil or type(journal.exportSnapshot)~="function" then
        return false,"not authoritative geometry save context"
    end
    if not pairedWrite then
        local status=Persistence.inspectSavePair(missionInfo)
        if status~="LEGACY" then return false,"RE_SAVE_PAIR_REQUIRES_BOTH_SIDECARS" end
    end
    local snapshot,reason
    if pairedWrite then snapshot=pairedWrite.geometry
    else snapshot,reason=journal:exportSnapshot() end
    if snapshot==nil then return false,reason end
    if type(snapshot.unitM)~="number" or snapshot.unitM<=0
        or snapshot.unitM~=snapshot.unitM then
        return false,"native heightmap unit unavailable; geometry journal not saved"
    end
    local path=Persistence.getGeometryPath(missionInfo)
    if path==nil then return false,"geometry save path unavailable" end
    local xml=XMLFile.create("realismExtensionsGeometryJournal",path,
        Persistence.GEOMETRY_ROOT)
    if xml==nil then return false,"unable to create geometry journal XML" end
    local root=Persistence.GEOMETRY_ROOT
    xml:setInt(root.."#formatVersion",snapshot.version)
    if pairedWrite then xml:setString(root.."#savePairId",pairedWrite.id) end
    xml:setString(root.."#mapId",getMapIdentity() or "")
    xml:setFloat(root.."#unitM",snapshot.unitM)
    -- V5 structural manifest: a partially saved/truncated XML must not
    -- silently shrink the recovered-epoch deny ledger on next reload.
    -- The fingerprints cover sorted MAIN vertex identities, while real
    -- numerical ownership remains independently validated by GIANTS.
    local manifest=snapshot.manifest
    if snapshot.version>=5 then
        if type(manifest)~="table" then
            xml:delete()
            return false,"GEOMETRY_SNAPSHOT_MANIFEST_MISSING"
        end
        xml:setInt(root.."#cellCount",manifest.cellCount)
        xml:setInt(root.."#fenceCount",manifest.fenceCount)
        xml:setString(root.."#cellKeys",manifest.cellKeys)
        xml:setString(root.."#fenceKeys",manifest.fenceKeys)
    end
    for i,c in ipairs(snapshot.cells) do
        local key=string.format("%s.cells.cell(%d)",root,i-1)
        xml:setFloat(key.."#x",c.x)
        xml:setFloat(key.."#z",c.z)
        xml:setFloat(key.."#preREHeightM",c.preREHeightM)
        xml:setFloat(key.."#observedHeightM",c.observedHeightM)
        xml:setBool(key.."#owned",c.owned==true)
    end
    -- V3: even a fully restored rut needs a durable "old wheel demand
    -- invalid" tombstone after native geometry closes to baseline.
    -- Downgraded/foreign-edited fences are persisted as UNTRUSTED rather
    -- than omitted, so a load cannot silently reopen stale damage.
    for i,f in ipairs(snapshot.fences or {}) do
        local key=string.format("%s.recoveryFences.fence(%d)",root,i-1)
        xml:setFloat(key.."#x",f.x)
        xml:setFloat(key.."#z",f.z)
        xml:setFloat(key.."#originalY",f.originalY)
        xml:setFloat(key.."#observedHeightM",f.observedHeightM)
        xml:setBool(key.."#completed",f.completed==true)
        xml:setBool(key.."#trusted",f.trusted==true)
        xml:setBool(key.."#accounted",f.accounted==true)
    end
    local saved,saveResult=pcall(xml.save,xml)
    xml:delete()
    if not saved or saveResult==false then
        return false,"GEOMETRY_XML_SAVE_FAILED"
    end
    return true,#snapshot.cells,snapshot.unknown
end

function Persistence.loadGeometryJournal(missionInfo,journal,geometryExpected)
    if g_server==nil or journal==nil or type(journal.importSnapshot)~="function" then
        return false,"not authoritative geometry load context"
    end
    local status,why=Persistence.inspectSavePair(missionInfo)
    if status=="CONFLICT" then return journal:quarantine(why) end
    local path=Persistence.getGeometryPath(missionInfo)
    if path==nil or fileExists(path)~=true then
        if geometryExpected==true
            and type(journal.quarantine)=="function" then
            return journal:quarantine(
                "GEOMETRY_SIDECAR_MISSING_WITH_HISTORY_WITNESS")
        end
        return false,"no persisted geometry journal"
    end
    local xmlLoaded,xml=pcall(XMLFile.load,
        "realismExtensionsGeometryJournal",path)
    if not xmlLoaded or xml==nil then
        if type(journal.quarantine)=="function" then
            journal:quarantine("GEOMETRY_XML_LOAD_FAILED")
        end
        return false,"unable to load geometry journal XML"
    end
    local root=Persistence.GEOMETRY_ROOT
    local headerOk,ver,mapId,unitM=pcall(function()
        return xml:getInt(root.."#formatVersion",0),
            xml:getString(root.."#mapId",""),
            xml:getFloat(root.."#unitM",-1)
    end)
    if not headerOk then
        pcall(xml.delete,xml)
        if type(journal.quarantine)=="function" then
            journal:quarantine("GEOMETRY_XML_HEADER_INVALID")
        end
        return false,"GEOMETRY_XML_HEADER_INVALID"
    end
    if mapId~=(getMapIdentity() or "") then
        xml:delete()
        if type(journal.quarantine)=="function" then
            journal:quarantine("GEOMETRY_MAP_ID_MISMATCH")
        end
        return false,"geometry journal map identity mismatch"
    end
    local snap={version=ver,unitM=unitM,cells={},fences={}}
    local iterated,iterationError=pcall(function()
    if type(ver)=="number" and ver>=5 then
        snap.manifest={
            cellCount=xml:getInt(root.."#cellCount",-1),
            fenceCount=xml:getInt(root.."#fenceCount",-1),
            cellKeys=xml:getString(root.."#cellKeys",""),
            fenceKeys=xml:getString(root.."#fenceKeys","")
        }
    end
    xml:iterate(root..".cells.cell",function(_,key)
        snap.cells[#snap.cells+1]={
            x=xml:getFloat(key.."#x"),
            z=xml:getFloat(key.."#z"),
            preREHeightM=xml:getFloat(key.."#preREHeightM"),
            observedHeightM=xml:getFloat(key.."#observedHeightM"),
            owned=xml:getBool(key.."#owned",false)
        }
    end)
    if type(ver)=="number" and ver>=3 then
        xml:iterate(root..".recoveryFences.fence",function(_,key)
            snap.fences[#snap.fences+1]={
                x=xml:getFloat(key.."#x"),
                z=xml:getFloat(key.."#z"),
                originalY=xml:getFloat(key.."#originalY"),
                observedHeightM=xml:getFloat(key.."#observedHeightM"),
                completed=xml:getBool(key.."#completed",false),
                trusted=xml:getBool(key.."#trusted",false),
                -- V3 has no such field, and an old physical witness can
                -- never be promoted to a PAID depth reconciliation.
                accounted=ver>=4
                    and xml:getBool(key.."#accounted",false) or false
            }
        end)
    end
    end)
    pcall(xml.delete,xml)
    if not iterated then
        if type(journal.quarantine)=="function" then
            journal:quarantine("GEOMETRY_XML_ITERATION_FAILED")
        end
        return false,"GEOMETRY_XML_ITERATION_FAILED"
    end
    return journal:importSnapshot(snap)
end
