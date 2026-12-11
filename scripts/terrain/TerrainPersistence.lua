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
    if ok and type(value)=="number" and value==value and math.abs(value)~=math.huge then return value end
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
    return string.format("REPAIR2-%d-%d",a,b)
end
-- Exact pair payload uses only fields actually represented on disk.
-- It does not hash transient journal counters or Lua observation keys.
-- Retain V2 mechanical/V5 journal schemas; the paired encoding is new.
local H_FLOAT={"preDeformHeightM","rutDepthM","longitudinalShearDistanceM",
    "lateralShearDistanceM","slipExcavationDistanceM","deformationExposure"}
local H_INT={"passCount","maintenanceAgePeriods"}
local C_NUM={"x","z","preREHeightM","observedHeightM"}
local C_PAID={"paidQuantumM","paidDepthM","paidSteps"}
local F_NUM={"x","z","originalY","observedHeightM"}
local F_PAID={"paidQuantumM","paidRemainingM","paidLastRaiseM"}
local F_BOOL={"completed","trusted","accounted"}
local MAX_ROWS=500000
-- Persisted, fingerprint-bound provenance. Earlier native terrain is
-- not an owned reference; only subsequent measured damage can be owned.
local REBASE_POLICY="UNKNOWN_PREEXISTING_GEOMETRY_V1"
local function finite(n)
    return type(n)=="number" and n==n and math.abs(n)~=math.huge
end
local function numberText(n)
    if not finite(n) then error("NONFINITE_PAIR_NUMBER") end
    local s=string.format("%.17g",n)
    if tonumber(s)~=n then error("PAIR_NUMBER_ENCODING_FAILED") end
    return s
end
local function integer(n)
    if not finite(n) or n~=math.floor(n) or math.abs(n)>2147483647 then
        error("PAIR_INTEGER_INVALID")
    end
    return n
end
local function exactNumber(xml,k,optional)
    local s=xml:getString(k)
    if s==nil and optional then return nil end
    if type(s)~="string" or #s==0 or #s>64 then error("PAIR_NUMBER_MISSING:"..k) end
    local n=tonumber(s)
    if not finite(n) or numberText(n)~=s then error("PAIR_NUMBER_INVALID:"..k) end
    return n
end
local function exactBool(xml,k)
    local s=xml:getString(k)
    if s=="1" then return true elseif s=="0" then return false end
    error("PAIR_BOOLEAN_INVALID:"..k)
end
local function exactInt(xml,k,optional)
    local n=exactNumber(xml,k,optional)
    return n~=nil and integer(n) or nil
end
local function copyNumbers(from,fields,optional)
    local out={}
    for _,k in ipairs(fields) do
        local n=from[k]
        if n~=nil or not optional then numberText(n);out[k]=n end
    end
    return out
end
local function sortRows(rows,geometry)
    local a,b=geometry and "x" or "ix",geometry and "z" or "iz"
    table.sort(rows,function(x,y)
        if x[a]==y[a] then return x[b]<y[b] end
        return x[a]<y[a]
    end)
    for i=2,#rows do
        if rows[i][a]==rows[i-1][a] and rows[i][b]==rows[i-1][b] then
            error("PAIR_DUPLICATE_VERTEX")
        end
    end
end
local function payloads(h,g)
    if #h.cells>MAX_ROWS or #g.cells>MAX_ROWS or #g.fences>MAX_ROWS
        or not finite(h.cellSizeM) or h.cellSizeM<=0
        or not finite(g.unitM) or g.unitM<=0 or g.version~=5
        or type(g.manifest)~="table" then error("PAIR_SNAPSHOT_INVALID") end
    local hs={version=integer(h.version),cellSizeM=h.cellSizeM,cells={}}
    local gs={version=g.version,unitM=g.unitM,cells={},fences={},
        manifest={cellCount=g.manifest.cellCount,fenceCount=g.manifest.fenceCount,
            cellKeys=g.manifest.cellKeys,fenceKeys=g.manifest.fenceKeys}}
    for _,c in ipairs(h.cells) do
        local a={ix=integer(c.ix),iz=integer(c.iz),
            history=copyNumbers(c.history,H_FLOAT,true)}
        for _,k in ipairs(H_INT) do
            local v=c.history[k]
            if v~=nil then
                a.history[k]=integer(k=="maintenanceAgePeriods" and math.max(0,math.floor(v)) or v)
            end
        end
        -- Normalize the legacy default so an absent age and explicit 0
        -- do not create a false mismatch on re-reading the snapshot.
        a.history.maintenanceAgePeriods=a.history.maintenanceAgePeriods or 0
        a.surfaceHeightM=sampleTerrainHeight(a.ix*hs.cellSizeM,a.iz*hs.cellSizeM)
        if a.surfaceHeightM==nil then error("PAIR_HISTORY_HEIGHT_UNAVAILABLE") end
        hs.cells[#hs.cells+1]=a
    end
    for _,c in ipairs(g.cells) do
        local a=copyNumbers(c,C_NUM)
        a.owned=c.owned==true
        for _,field in ipairs(C_PAID) do
            if c[field]~=nil then numberText(c[field]);a[field]=c[field] end
        end
        if a.paidQuantumM~=nil or a.paidDepthM~=nil or a.paidSteps~=nil then
            if not RealismExtensionsTerrainGeometryJournal.validPaidDown(a) then error("PAIR_PAID_DOWN_INVALID") end
        end
        gs.cells[#gs.cells+1]=a
    end
    for _,f in ipairs(g.fences) do
        local a=copyNumbers(f,F_NUM)
        for _,k in ipairs(F_BOOL) do a[k]=f[k]==true end
        for _,field in ipairs(F_PAID) do if f[field]~=nil then numberText(f[field]);a[field]=f[field] end end
        if a.paidQuantumM~=nil or a.paidRemainingM~=nil or a.paidLastRaiseM~=nil then
            if not RealismExtensionsTerrainGeometryJournal.validPaidFence(a) then error("PAIR_PAID_PARTIAL_INVALID") end
        end
        gs.fences[#gs.fences+1]=a
    end
    sortRows(hs.cells,false);sortRows(gs.cells,true);sortRows(gs.fences,true)
    if gs.manifest.cellCount~=#gs.cells or gs.manifest.fenceCount~=#gs.fences
        or type(gs.manifest.cellKeys)~="string" or type(gs.manifest.fenceKeys)~="string" then
        error("PAIR_MANIFEST_INVALID")
    end
    return hs,gs
end

local function writeExactMember(path,root,id,map,snapshot,geometry)
    local ok,xml=pcall(XMLFile.create,root,path,root)
    if not ok or not xml then return false,"PAIR_XML_CREATE_FAILED" end
    local ran,result=pcall(function()
        local function n(k,v)xml:setString(k,numberText(v)) end
        local function b(k,v)xml:setString(k,v and "1" or "0") end
        xml:setString(root.."#savePairId",id)
        xml:setString(root.."#numberEncoding","decimal17")
        xml:setString(root.."#mapId",map)
        if snapshot.originPolicy~=nil then
            if snapshot.originPolicy~=REBASE_POLICY then error("PAIR_ORIGIN_POLICY_INVALID") end
            xml:setString(root.."#originPolicy",snapshot.originPolicy)
        end
        xml:setInt(root.."#formatVersion",geometry and snapshot.version or Persistence.FORMAT_VERSION)
        n(root.."#cellCount",#snapshot.cells)
        if geometry then
            n(root.."#unitM",snapshot.unitM)
            n(root.."#fenceCount",#snapshot.fences)
            xml:setString(root.."#cellKeys",snapshot.manifest.cellKeys)
            xml:setString(root.."#fenceKeys",snapshot.manifest.fenceKeys)
            for i,c in ipairs(snapshot.cells) do
                local k=string.format("%s.cells.cell(%d)",root,i-1)
                for _,field in ipairs(C_NUM) do n(k.."#"..field,c[field]) end
                for _,field in ipairs(C_PAID) do if c[field]~=nil then n(k.."#"..field,c[field]) end end
                b(k.."#owned",c.owned)
            end
            for i,f in ipairs(snapshot.fences) do
                local k=string.format("%s.recoveryFences.fence(%d)",root,i-1)
                for _,field in ipairs(F_NUM) do n(k.."#"..field,f[field]) end
                for _,field in ipairs(F_PAID) do if f[field]~=nil then n(k.."#"..field,f[field]) end end
                for _,field in ipairs(F_BOOL) do b(k.."#"..field,f[field]) end
            end
        else
            n(root.."#cellSizeM",snapshot.cellSizeM)
            n(root.."#historyVersion",snapshot.version)
            b(root.."#geometryJournalExpected",true)
            for i,c in ipairs(snapshot.cells) do
                local k=string.format("%s.cells.cell(%d)",root,i-1)
                n(k.."#ix",c.ix);n(k.."#iz",c.iz)
                n(k.."#surfaceHeightM",c.surfaceHeightM)
                for _,fields in ipairs({H_FLOAT,H_INT}) do
                    for _,field in ipairs(fields) do
                        if c.history[field]~=nil then n(k.."#"..field,c.history[field]) end
                    end
                end
            end
        end
        return xml:save()
    end)
    pcall(xml.delete,xml)
    if not ran or result==false then return false,"PAIR_XML_WRITE_FAILED" end
    return true
end
local function readExactMember(path,root,id,geometry)
    local opened,xml=pcall(XMLFile.load,root,path)
    if not opened or not xml then return nil,"PAIR_XML_LOAD_FAILED" end
    local ok,s,map=pcall(function()
        if xml:getString(root.."#savePairId")~=id
            or xml:getString(root.."#numberEncoding")~="decimal17" then
            error("PAIR_HEADER_CHANGED")
        end
        local m=xml:getString(root.."#mapId")
        if type(m)~="string" or m=="" then error("PAIR_MAP_INVALID") end
        local v=xml:getInt(root.."#formatVersion",0)
        if v~=(geometry and 5 or Persistence.FORMAT_VERSION) then error("PAIR_VERSION_INVALID") end
        local count=exactInt(xml,root.."#cellCount")
        if count<0 or count>MAX_ROWS then error("PAIR_COUNT_INVALID") end
        local snap={cells={}}
        local policy=xml:getString(root.."#originPolicy")
        if policy~=nil and policy~=REBASE_POLICY then error("PAIR_ORIGIN_POLICY_INVALID") end
        snap.originPolicy=policy
        if geometry then
            snap.version=v;snap.unitM=exactNumber(xml,root.."#unitM");snap.fences={}
            local fc=exactInt(xml,root.."#fenceCount")
            if fc<0 or fc>MAX_ROWS or snap.unitM<=0 then error("PAIR_GRID_INVALID") end
            snap.manifest={cellCount=count,fenceCount=fc,
                cellKeys=xml:getString(root.."#cellKeys"),fenceKeys=xml:getString(root.."#fenceKeys")}
            if type(snap.manifest.cellKeys)~="string" or type(snap.manifest.fenceKeys)~="string" then
                error("PAIR_MANIFEST_MISSING")
            end
            xml:iterate(root..".cells.cell",function(_,k)
                if #snap.cells>=count then error("PAIR_CELL_COUNT_MISMATCH") end
                local a={}
                for _,field in ipairs(C_NUM) do a[field]=exactNumber(xml,k.."#"..field) end
                a.owned=exactBool(xml,k.."#owned")
                for _,field in ipairs(C_PAID) do a[field]=exactNumber(xml,k.."#"..field,true) end
                if a.paidQuantumM~=nil or a.paidDepthM~=nil or a.paidSteps~=nil then
                    if not RealismExtensionsTerrainGeometryJournal.validPaidDown(a) then error("PAIR_PAID_DOWN_INVALID") end
                end
                snap.cells[#snap.cells+1]=a
            end)
            xml:iterate(root..".recoveryFences.fence",function(_,k)
                if #snap.fences>=fc then error("PAIR_FENCE_COUNT_MISMATCH") end
                local a={}
                for _,field in ipairs(F_NUM) do a[field]=exactNumber(xml,k.."#"..field) end
                for _,field in ipairs(F_BOOL) do a[field]=exactBool(xml,k.."#"..field) end
                for _,field in ipairs(F_PAID) do a[field]=exactNumber(xml,k.."#"..field,true) end
                if a.paidQuantumM~=nil or a.paidRemainingM~=nil or a.paidLastRaiseM~=nil then
                    if not RealismExtensionsTerrainGeometryJournal.validPaidFence(a) then error("PAIR_PAID_PARTIAL_INVALID") end
                end
                snap.fences[#snap.fences+1]=a
            end)
            if #snap.fences~=fc then error("PAIR_FENCE_COUNT_MISMATCH") end
            sortRows(snap.fences,true)
        else
            snap.version=exactInt(xml,root.."#historyVersion")
            snap.cellSizeM=exactNumber(xml,root.."#cellSizeM")
            if snap.cellSizeM<=0 or not exactBool(xml,root.."#geometryJournalExpected") then
                error("PAIR_HISTORY_HEADER_INVALID")
            end
            xml:iterate(root..".cells.cell",function(_,k)
                if #snap.cells>=count then error("PAIR_CELL_COUNT_MISMATCH") end
                local a={ix=exactInt(xml,k.."#ix"),iz=exactInt(xml,k.."#iz"),
                    surfaceHeightM=exactNumber(xml,k.."#surfaceHeightM"),history={}}
                for _,field in ipairs(H_FLOAT) do a.history[field]=exactNumber(xml,k.."#"..field,true) end
                for _,field in ipairs(H_INT) do
                    a.history[field]=exactInt(xml,k.."#"..field,field~="maintenanceAgePeriods")
                end
                snap.cells[#snap.cells+1]=a
            end)
        end
        if #snap.cells~=count then error("PAIR_CELL_COUNT_MISMATCH") end
        sortRows(snap.cells,geometry)
        return snap,m
    end)
    pcall(xml.delete,xml)
    if not ok then return nil,tostring(s) end
    return s,map
end

local function pairHeader(path,root)
    if not path or not fileExists(path) then return "",false end
    local ok,xml=pcall(XMLFile.load,root,path)
    if not ok or not xml then return nil,true end
    local read,id,encoding=pcall(function()
        return xml:getString(root.."#savePairId",""),xml:getString(root.."#numberEncoding","")
    end)
    pcall(xml.delete,xml)
    if not read or type(id)~="string" then return nil,true end
    if id:match("^REPAIR2%-%d+%-%d+$") then
        if encoding~="decimal17" then return nil,true end
    elseif encoding~="" or (id~="" and not id:match("^REPAIR1%-%d+%-%d+$")) then
        return nil,true
    end
    return id,true
end
-- GIANTS can promote tempsavegame even when the RE save was refused.
-- Marker presence is a conflict, including a malformed marker.
Persistence.REFUSAL_FILE_NAME="realismExtensionsTerrainSaveRefused.xml"
local REFUSAL_ROOT="realismExtensionsTerrainSaveRefused"
function Persistence.refusalPath(info)
    if not info or type(info.savegameDirectory)~="string"
        or info.savegameDirectory=="" then return nil end
    return info.savegameDirectory.."/"..Persistence.REFUSAL_FILE_NAME
end
function Persistence.inspectSavePair(info)
    local hp,gp=Persistence.getPath(info),Persistence.getGeometryPath(info)
    if not hp or not gp then return "CONFLICT","RE_SAVE_PATH_UNAVAILABLE" end
    if fileExists(Persistence.refusalPath(info)) then
        return "CONFLICT","RE_PREVIOUS_STAGED_SAVE_REFUSED",
            {history=fileExists(hp),geometry=fileExists(gp)}
    end
    local h,he=pairHeader(hp,Persistence.ROOT_KEY)
    local g,ge=pairHeader(gp,Persistence.GEOMETRY_ROOT)
    local presence={history=he,geometry=ge}
    if h==nil or g==nil then return "CONFLICT","RE_SAVE_PAIR_HEADER_UNREADABLE",presence end
    if h=="" and g=="" then return "LEGACY",he and ge and "UNBOUND_PAIR" or "UNBOUND_OR_NEW",presence end
    if not he or not ge or h=="" or g=="" or h~=g then
        return "CONFLICT","RE_SAVE_PAIR_MISMATCH",presence
    end
    if h:match("^REPAIR2%-") then
        local hs,hm=readExactMember(hp,Persistence.ROOT_KEY,h,false)
        local gs,gm=readExactMember(gp,Persistence.GEOMETRY_ROOT,g,true)
        if not hs or not gs or hm~=gm or hs.originPolicy~=gs.originPolicy then
            return "CONFLICT","RE_SAVE_PAIR_PAYLOAD_INVALID",presence
        end
        local ok,id=pcall(cohort,hm,hs,gs)
        if not ok or id~=h then return "CONFLICT","RE_SAVE_PAIR_CONTENT_MISMATCH",presence end
        return "MATCHED",h,presence,{history=hs,geometry=gs,mapId=hm}
    end
    return "MATCHED",h,presence
end

-- Distinguish missing state from a proven mismatch. Missing files are
-- not evidence that the save is new. Never read a different slot or
-- resurrect files from modSettings or a newer backup.
function Persistence.assessSaveState(info)
    local status,reason,present,pair=Persistence.inspectSavePair(info)
    local a={pairStatus=status,reason=reason,originPolicy=pair and pair.history.originPolicy or nil,
        historyPresent=present and present.history==true or false,
        geometryPresent=present and present.geometry==true or false}
    if status=="CONFLICT" then
        a.state="CONFLICT"
        a.message="RE terrain sidecars inconsistent or unreadable; keep both files from the same backup. No trusted MAIN restore."
        if reason=="RE_PREVIOUS_STAGED_SAVE_REFUSED" and not a.historyPresent and not a.geometryPresent then
            a.message="RE history missing after refused save. Preserve a whole-slot backup; explicit reTerrainTrial rebaseline BACKUP may establish a new unknown-origin history without altering terrain."
        end
        a.noticeKey="re_terrainSaveConflict"
        a.restrictAutomatic=true
    elseif status=="MATCHED" then
        a.state="PAIRED"
        a.message=reason:match("^REPAIR2%-")
            and "RE terrain sidecar IDs and payloads match; native height and provenance checks still required."
            or "Legacy RE terrain sidecar IDs match; exact payload integrity not established."
        if a.originPolicy==REBASE_POLICY then
            a.message=a.message.." Rebased: preexisting terrain has unknown origin; no retroactive restoration authority."
        end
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
-- Pre-export both, canonicalize every persisted field and sample
-- native surface before opening either file. Readback recomputes pair
-- identity from the actual saved payloads, not merely their headers.
function Persistence.savePair(info,history,journal,originPolicy)
    if g_server==nil or not info or info.isValid~=true or not history or not journal then
        return false,"RE_SAVE_PAIR_CONTEXT_UNAVAILABLE"
    end
    local status,why,_,previous=Persistence.inspectSavePair(info)
    if status=="CONFLICT" then return false,why end
    originPolicy=originPolicy or (previous and previous.history.originPolicy)
    if originPolicy~=nil and originPolicy~=REBASE_POLICY then return false,"RE_ORIGIN_POLICY_INVALID" end
    local hs=history:exportSnapshot()
    local gs,reason=journal:exportSnapshot()
    if not gs then return false,reason end
    local map=getMapIdentity()
    if not map or map=="" then return false,"RE_SAVE_PAIR_MAP_UNAVAILABLE" end
    local valid,h,g=pcall(payloads,hs,gs)
    if not valid then return false,"RE_SAVE_PAIR_PAYLOAD_FAILED:"..tostring(h) end
    h.originPolicy=originPolicy;g.originPolicy=originPolicy
    local ok,id=pcall(cohort,map,h,g)
    if not ok then return false,"RE_SAVE_PAIR_FINGERPRINT_FAILED" end
    local good,err=writeExactMember(Persistence.getPath(info),Persistence.ROOT_KEY,id,map,h,false)
    if not good then return false,err end
    good,err=writeExactMember(Persistence.getGeometryPath(info),Persistence.GEOMETRY_ROOT,id,map,g,true)
    if not good then return false,err end
    local verified,actual=Persistence.inspectSavePair(info)
    if verified~="MATCHED" or actual~=id then
        return false,"RE_SAVE_PAIR_READBACK_MISMATCH"
    end
    return true,#h.cells,#g.cells,gs.unknown,id
end
-- Bind to the actual loaded slot, not the transient callback path.
-- This is an admission check, NOT an engine save transaction or a
-- backup archive. It never copies another slot or modifies GIANTS XML.
local session
local function normalizedDirectory(path)
    if type(path)~="string" or path=="" then return nil end
    local s=path:gsub("\\","/"):gsub("/+$","")
    if s=="" or s:find("/../",1,true) or s:find("/./",1,true)
        or s:sub(-3)=="/.." or s:sub(-2)=="/." then return nil end
    return s
end
local function identity(info)
    return info and tostring(info.mapId or info.mapTitle or "") or ""
end
local function sameAssessment(a,b)
    return a and b and a.pairStatus==b.pairStatus and a.reason==b.reason
        and a.historyPresent==b.historyPresent and a.geometryPresent==b.geometryPresent
        and a.originPolicy==b.originPolicy
end
function Persistence.resetSaveSession() session=nil end
function Persistence.beginSaveSession(info,assessment)
    session=nil
    local m=g_currentMission
    local origin=info and normalizedDirectory(info.savegameDirectory)
    if g_server==nil or not m or m.missionInfo~=info or not origin
        or origin:match("/tempsavegame$") or identity(info)=="" then
        return false,"RE_SAVE_SOURCE_UNAVAILABLE"
    end
    local a=assessment or Persistence.assessSaveState(info)
    session={mission=m,info=info,origin=origin,sourcePath=info.savegameDirectory,
        map=identity(info),expected=a,originPolicy=a.originPolicy,
        blocked=a.pairStatus=="CONFLICT" and a.reason or nil}
    return true
end
function Persistence.noteLoadFailure(reason)
    if session then session.blocked=session.blocked or tostring(reason) end
end
local function destination(s,info)
    local m=g_currentMission
    if not s or g_server==nil or m~=s.mission or m.missionInfo~=s.info
        or not info or info.isValid~=true or s.info.isValid~=true
        or identity(info)~=s.map or identity(s.info)~=s.map then
        return nil,"RE_SAVE_SESSION_CONTEXT_CHANGED"
    end
    local dest=normalizedDirectory(info.savegameDirectory)
    if not dest or normalizedDirectory(s.info.savegameDirectory)~=dest then
        return nil,"RE_SAVE_DESTINATION_CHANGED"
    end
    if dest==s.origin then return "DIRECT" end
    local parent=s.origin:match("^(.*)/savegame%d+$")
    if parent and parent~="" and dest==parent.."/tempsavegame" then return "GIANTS_STAGING" end
    return nil,"RE_SAVE_DESTINATION_CHANGED"
end
-- Read-only recognition of the actual callback destination. This is
-- never an authorization to write geometry in the staging directory.
function Persistence.isStagingForSource(info,sourcePath)
    return session~=nil and session.sourcePath==sourcePath
        and destination(session,info)=="GIANTS_STAGING"
end
local function writeRefusal(info,reason)
    local path=Persistence.refusalPath(info)
    if not path then return false end
    if fileExists(path) then return true end
    local ok,xml=pcall(XMLFile.create,REFUSAL_ROOT,path,REFUSAL_ROOT)
    if not ok or not xml then return false end
    local ran,result=pcall(function()
        xml:setInt(REFUSAL_ROOT.."#version",1)
        xml:setString(REFUSAL_ROOT.."#reason",tostring(reason):sub(1,300))
        xml:setString(REFUSAL_ROOT.."#mapId",identity(info))
        return xml:save()
    end)
    pcall(xml.delete,xml)
    if not ran or result==false then return false end
    local loaded,read=pcall(XMLFile.load,REFUSAL_ROOT,path)
    if not loaded or not read then return false end
    local verified,v=pcall(read.getInt,read,REFUSAL_ROOT.."#version",0)
    pcall(read.delete,read)
    return verified and v==1
end
-- Recovery V1: deliberately scoped to the observed marker-only loss.
-- No deletion, no overwrite of surviving data, no geometry setter, no
-- unquarantine in this mission. The original slot is left untouched by
-- RE; only an empty GIANTS staging destination can receive a new pair.
-- BACKUP is an explicit operator assertion, not proof of backup bytes.
local function markerOnly(info)
    local a=Persistence.assessSaveState(info)
    if a.reason~="RE_PREVIOUS_STAGED_SAVE_REFUSED" or a.historyPresent or a.geometryPresent then
        return nil,"REBASELINE_REQUIRES_MARKER_ONLY_LOSS"
    end
    local ok,xml=pcall(XMLFile.load,REFUSAL_ROOT,Persistence.refusalPath(info))
    if not ok or not xml then return nil,"REBASELINE_MARKER_UNREADABLE" end
    local read,v,map,reason=pcall(function()
        return xml:getInt(REFUSAL_ROOT.."#version",0),xml:getString(REFUSAL_ROOT.."#mapId"),
            xml:getString(REFUSAL_ROOT.."#reason")
    end)
    pcall(xml.delete,xml)
    if not read or v~=1 or map~=identity(info) or type(reason)~="string" or reason=="" then
        return nil,"REBASELINE_MARKER_IDENTITY_UNVERIFIED"
    end
    return reason
end
local function emptyRuntime(history,journal)
    return history and history.count==0 and type(history.cells)=="table" and next(history.cells)==nil
        and finite(history.cellSizeM) and history.cellSizeM>0 and journal
        and journal.quarantined==true and journal.quarantineReason=="RE_PREVIOUS_STAGED_SAVE_REFUSED"
        and journal.pendingCount==0 and journal.reservedObservationSlots==0
        and journal.observationCount==0 and journal.recoveryFenceCount==0
        and next(journal.observations)==nil and next(journal.recoveryFences)==nil
        and next(journal.recoveryProofs)==nil and next(journal.pendingByVertex)==nil
        and next(journal.pendingByLogicalKey)==nil and finite(journal.unitM) and journal.unitM>0
        and finite(journal.terrain) and journal.terrain>0
end
function Persistence.armRebaseline(info,history,journal,confirmation)
    local s=session
    if confirmation~="BACKUP" then return false,"REBASELINE_CONFIRM_WHOLE_SLOT_BACKUP" end
    if not s or s.rebaseline or destination(s,info)~="DIRECT"
        or s.blocked~="RE_PREVIOUS_STAGED_SAVE_REFUSED"
        or not emptyRuntime(history,journal) then return false,"REBASELINE_CONTEXT_UNAVAILABLE" end
    local why,err=markerOnly(info)
    if not why then return false,err end
    if not sameAssessment(Persistence.assessSaveState(info),s.expected) then
        return false,"REBASELINE_SOURCE_CHANGED"
    end
    s.rebaseline={history=history,journal=journal,terrain=journal.terrain,unit=journal.unitM,
        markerReason=why,state="ARMED"}
    return true,"REBASELINE_ARMED; save normally ONCE, verify REBASELINE_STAGED and Game saved successfully, restart same slot; old terrain unchanged"
end
local function stageRebaseline(s,info,history,journal,mode,source)
    local r=s.rebaseline
    if r.state=="FAILED" then return false,"REBASELINE_ALREADY_FAILED" end
    if mode~="GIANTS_STAGING" or history~=r.history or journal~=r.journal
        or not emptyRuntime(history,journal) or journal.terrain~=r.terrain or journal.unitM~=r.unit then
        return false,"REBASELINE_REQUIRES_EMPTY_QUARANTINED_RUNTIME_AND_STAGING"
    end
    if r.state=="ARMED" then
        if markerOnly(source)~=r.markerReason or not sameAssessment(Persistence.assessSaveState(source),s.expected) then
            return false,"REBASELINE_SOURCE_CHANGED"
        end
    elseif r.state=="STAGED" then
        -- Additional save before restart: only restage an actually
        -- promoted, identical empty pair; never assume promotion.
        if not sameAssessment(Persistence.assessSaveState(source),r.saved) then
            return false,"REBASELINE_PROMOTION_UNVERIFIED"
        end
    else return false,"REBASELINE_STATE_INVALID" end
    if Persistence.assessSaveState(info).state~="NO_PREVIOUS_STATE" then
        return false,"REBASELINE_STAGING_NOT_EMPTY"
    end
    local J=RealismExtensionsTerrainGeometryJournal
    if not J or type(J.new)~="function" then return false,"REBASELINE_JOURNAL_UNAVAILABLE" end
    local fresh=J.new(r.terrain,{unitM=r.unit})
    if fresh.unitM~=r.unit or fresh.quarantined then return false,"REBASELINE_GRID_CHANGED" end
    -- Persist an empty new epoch only. Old reference geometry stays in
    -- GIANTS' native terrain, not in an invented ownership ledger.
    local ok,hc,gc,unknown,id=Persistence.savePair(info,history,fresh,REBASE_POLICY)
    if not ok then return false,hc end
    local saved=Persistence.assessSaveState(info)
    if saved.state~="PAIRED" or saved.originPolicy~=REBASE_POLICY or saved.reason~=id
        or hc~=0 or gc~=0 then return false,"REBASELINE_READBACK_FAILED" end
    r.state="STAGED";r.saved=saved
    if type(print)=="function" then print("RE Terrain Persistence | REBASELINE_STAGED id="..id.." UNKNOWN_PREEXISTING_GEOMETRY; restart after successful GIANTS save; no native writes") end
    return true,hc,gc,unknown,id,"GIANTS_STAGING_REBASELINE"
end
function Persistence.saveSession(info,history,journal,requiresGeometry)
    local s=session
    local mode,why=destination(s,info)
    -- Unrecognized destination: do not write even a refusal marker.
    if not mode then return false,why end
    local function refuse(reason)
        s.blocked=s.blocked or tostring(reason)
        if mode=="GIANTS_STAGING" then
            local ok=writeRefusal(info,s.blocked)
            return false,s.blocked..(ok and "; STAGED_REFUSAL_MARKER_WRITTEN"
                or "; STAGED_REFUSAL_MARKER_FAILED")
        end
        return false,s.blocked
    end
    local source={savegameDirectory=s.sourcePath,isValid=true,mapId=s.map}
    if s.rebaseline then
        if not requiresGeometry then return refuse("REBASELINE_REQUIRES_PAIR") end
        local ran,ok,detail,geoCount,unknown,id,pathMode=pcall(stageRebaseline,s,info,history,journal,mode,source)
        if not ran or not ok then
            s.rebaseline.state="FAILED"
            -- Do not lose the specific recovery failure under the older
            -- boot conflict; marker still prevents any ambiguous restore.
            s.blocked="REBASELINE_FAILED:"..tostring(ran and detail or ok)
            return refuse(s.blocked)
        end
        return true,detail,geoCount,unknown,id,pathMode
    end
    if s.blocked then return refuse(s.blocked) end
    local actual=Persistence.assessSaveState(source)
    if actual.pairStatus=="CONFLICT" then return refuse(actual.reason) end
    if not sameAssessment(actual,s.expected) then
        return refuse("RE_SAVE_SOURCE_CHANGED_SINCE_LOAD_OR_PREVIOUS_SAVE")
    end
    if mode=="GIANTS_STAGING" then
        local dest=Persistence.assessSaveState(info)
        -- Exact paired source may have been copied by the engine.
        -- Unbound legacy copies cannot be proven equivalent.
        if dest.state~="NO_PREVIOUS_STATE"
            and not (actual.pairStatus=="MATCHED" and sameAssessment(actual,dest)) then
            return refuse("RE_STAGING_DESTINATION_NOT_EMPTY_OR_MATCHING")
        end
    end
    local ran,ok,detail,geoCount,unknown,id=pcall(function()
        if requiresGeometry then return Persistence.savePair(info,history,journal,s.originPolicy) end
        -- Never silently replace a loaded paired source by a standalone
        -- mechanical-history file just because staging is empty.
        if actual.pairStatus=="MATCHED" then
            return false,"RE_SAVE_PAIR_REQUIRES_BOTH_SIDECARS"
        end
        return Persistence.save(info,history)
    end)
    if not ran or not ok then return refuse(ran and detail or ok) end
    local saved=Persistence.assessSaveState(info)
    if saved.pairStatus=="CONFLICT" or (requiresGeometry and saved.reason~=id) then
        return refuse("RE_SAVE_SESSION_READBACK_FAILED")
    end
    -- Promotion is NOT assumed. The next callback checks the original
    -- slot against the state actually read back from this callback.
    s.expected=saved
    return true,detail,geoCount,unknown,id,mode
end

function Persistence.save(missionInfo, history, options)
    if g_server == nil or history == nil or missionInfo == nil
        or missionInfo.isValid ~= true then
        return false, "not authoritative save context"
    end

    local path = Persistence.getPath(missionInfo)
    if path == nil then return false, "savegame directory unavailable" end

    local status=Persistence.inspectSavePair(missionInfo)
    if status~="LEGACY" then return false,"RE_SAVE_PAIR_REQUIRES_BOTH_SIDECARS" end
    local snapshot = history:exportSnapshot()
    local xmlFile = XMLFile.create(
        "realismExtensionsTerrain",
        path,
        Persistence.ROOT_KEY
    )
    if xmlFile == nil then return false, "unable to create terrain history XML" end

    local root = Persistence.ROOT_KEY
    xmlFile:setInt(root .. "#formatVersion", Persistence.FORMAT_VERSION)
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

    local status,why,_,pair=Persistence.inspectSavePair(missionInfo)
    if status=="CONFLICT" then return false,why,true end
    local snapshot,geometryExpected
    if pair then
        if pair.mapId~=(getMapIdentity() or "") then return false,"map identity mismatch",true end
        snapshot=pair.history;geometryExpected=true
    else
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
    geometryExpected=xmlFile:getBool(
        root .. "#geometryJournalExpected",false)==true

    if formatVersion ~= Persistence.FORMAT_VERSION then
        xmlFile:delete()
        return false, "format version mismatch",geometryExpected
    end
    if mapId ~= (getMapIdentity() or "") then
        xmlFile:delete()
        return false, "map identity mismatch",geometryExpected
    end

    snapshot = {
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
    end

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
    local status=Persistence.inspectSavePair(missionInfo)
    if status~="LEGACY" then return false,"RE_SAVE_PAIR_REQUIRES_BOTH_SIDECARS" end
    local snapshot,reason=journal:exportSnapshot()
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
    local status,why,_,pair=Persistence.inspectSavePair(missionInfo)
    if status=="CONFLICT" then return journal:quarantine(why) end
    if pair then
        if pair.mapId~=(getMapIdentity() or "") then
            journal:quarantine("GEOMETRY_MAP_ID_MISMATCH")
            return false,"geometry journal map identity mismatch"
        end
        local ok,n,rejected=journal:importSnapshot(pair.geometry)
        journal.paidPairVerified=ok==true and not journal.quarantined
        return ok,n,rejected
    end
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
