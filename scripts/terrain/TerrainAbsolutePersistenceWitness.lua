-- Explicit opt-in persistence witness for ONE GIANTS absolute-height test
-- on a disposable copy of a singleplayer save. NO terrain writes, NO recovery
-- authority, NO fine 0.125m mesh readback. Reads MAIN 3x3 only.
RealismExtensionsTerrainAbsolutePersistenceWitness =
    RealismExtensionsTerrainAbsolutePersistenceWitness or {}
local Witness=RealismExtensionsTerrainAbsolutePersistenceWitness
Witness.VERSION=3
-- Defensive cap for this 1.5mm single-vertex research command.
-- 12mm is NOT a universal map quantum nor a release acceptance criterion.
Witness.MAX_CENTER_LOWER_M=0.012
Witness.FILE_NAME="realismExtensionsAbsolutePersistenceWitness.xml"
Witness.ROOT="realismExtensionsAbsolutePersistenceWitness"
Witness.TOLERANCE_M=0.0005

local function finite(n)
    return type(n)=="number" and n==n
        and n~=math.huge and n~=-math.huge
end
local function mapId(info)
    if type(info)~="table" then return nil end
    local id=tostring(info.mapId or info.mapTitle or "")
    return id~="" and id or nil
end
function Witness.path(info)
    if type(info)~="table" or type(info.savegameDirectory)~="string"
        or info.savegameDirectory=="" then return nil end
    return info.savegameDirectory.."/"..Witness.FILE_NAME
end

-- Store precision-sensitive Lua values as decimal strings, rather
-- than depending on the engine XML float formatter. Require exact
-- binary roundtrip; old v2 files remain read-only evidence.
local function encodeNumber(n)
    if not finite(n) then error("NONFINITE_WITNESS_NUMBER") end
    local s=string.format("%.17g",n)
    if tonumber(s)~=n then error("WITNESS_NUMBER_ENCODING_FAILED") end
    return s
end
local function decodeNumber(s)
    if type(s)~="string" or #s>64 or #s==0 then return nil end
    local n=tonumber(s)
    if not finite(n) or encodeNumber(n)~=s then return nil end
    return n
end
local function exactStage(data)
    return data.version==Witness.VERSION and data.stage~=nil
end
local function heightMatches(data,actual,expected)
    if not finite(actual) or not finite(expected) then return false end
    if exactStage(data) then return actual==expected end
    return math.abs(actual-expected)<=(data.maxReadbackDriftM or Witness.TOLERANCE_M)
end
local function validate(data)
    if type(data)~="table" or not (data.version==2 or data.version==Witness.VERSION)
        or type(data.mapId)~="string" or data.mapId==""
        or not finite(data.unitM) or data.unitM<=0
        or not finite(data.x) or not finite(data.z)
        or not finite(data.requestedM) or data.requestedM<=0
        or type(data.points)~="table" or #data.points~=9 then
        return false,"INVALID_WITNESS"
    end
    -- Legacy exploratory 1.5mm trial retains its 0.5mm tolerance.
    -- A new one-quantum acceptance witness provides a tighter bound
    -- which must survive serialization and subsequent save/reload.
    local epsilon=data.maxReadbackDriftM or Witness.TOLERANCE_M
    if not finite(epsilon) or epsilon<0.0000001
        or epsilon>Witness.TOLERANCE_M then
        return false,"INVALID_WITNESS_READBACK_LIMIT"
    end
    local stage=data.stage
    if stage~=nil and stage~="RECOVERY_DOWN" and stage~="RECOVERY_UP" then
        return false,"INVALID_WITNESS_STAGE"
    end
    if stage~=nil and (epsilon>0.000001
        or data.requestedM<0.003 or data.requestedM>0.012) then
        return false,"INVALID_STAGED_WITNESS_LIMIT"
    end
    local seen,centerCount={},0
    local u=data.unitM
    for _,p in ipairs(data.points) do
        if type(p)~="table" or not finite(p.x) or not finite(p.z)
            or not finite(p.beforeY) or not finite(p.afterY) then
            return false,"INVALID_WITNESS_VERTEX"
        end
        local ix=math.floor((p.x-data.x)/u+0.5)
        local iz=math.floor((p.z-data.z)/u+0.5)
        if math.abs(p.x-(data.x+ix*u))>0.0001
            or math.abs(p.z-(data.z+iz*u))>0.0001
            or math.abs(ix)>1 or math.abs(iz)>1 then
            return false,"INVALID_WITNESS_GRID"
        end
        local key=tostring(ix)..":"..tostring(iz)
        if seen[key] then return false,"DUPLICATE_WITNESS_VERTEX" end
        seen[key]=true
        local delta=p.afterY-p.beforeY
        if ix==0 and iz==0 then
            centerCount=centerCount+1
            local movement=stage=="RECOVERY_UP" and delta or -delta
            if movement<=epsilon or movement>Witness.MAX_CENTER_LOWER_M then
                return false,"UNTRUSTED_WITNESS_CENTER_AMPLITUDE"
            end
            if stage~=nil and math.abs(movement-data.requestedM)>0.00001 then
                return false,"STAGED_WITNESS_QUANTUM_MISMATCH"
            end
        elseif not heightMatches(data,p.afterY,p.beforeY) then
            return false,"UNTRUSTED_WITNESS_COLLATERAL"
        end
    end
    if centerCount~=1 then return false,"NO_WITNESS_CENTER" end
    return true,nil
end

function Witness.capture(journal,token,x,z,requestedM,info,
    maxReadbackDriftM,stage)
    if type(journal)~="table" or type(journal.getHeight)~="function"
        or not finite(journal.unitM)
        or type(token)~="table" or type(token.points)~="table"
        or #token.points~=9 then
        return nil,"WITNESS_CONTEXT_UNAVAILABLE"
    end
    local identity=mapId(info)
    if identity==nil then return nil,"WITNESS_MAP_ID_UNAVAILABLE" end
    local data={version=Witness.VERSION,mapId=identity,
        unitM=journal.unitM,x=x,z=z,requestedM=requestedM,points={},
        maxReadbackDriftM=maxReadbackDriftM,stage=stage}
    local epsilon=maxReadbackDriftM or Witness.TOLERANCE_M
    if not finite(epsilon) or epsilon<0.0000001
        or epsilon>Witness.TOLERANCE_M then
        return nil,"INVALID_WITNESS_READBACK_LIMIT"
    end
    local changed=0
    for _,p in ipairs(token.points) do
        local after=journal:getHeight(p.x,p.z)
        if not finite(after) or not finite(p.beforeY) then
            return nil,"WITNESS_HEIGHT_UNAVAILABLE"
        end
        local delta=after-p.beforeY
        local isCenter=p.x==x and p.z==z
        if isCenter then
            local movement=stage=="RECOVERY_UP" and delta or -delta
            if movement<=epsilon then
                return nil,stage=="RECOVERY_UP" and "WITNESS_NO_MEASURABLE_CENTER_RAISING"
                    or "WITNESS_NO_MEASURABLE_CENTER_LOWERING"
            end
            if movement>Witness.MAX_CENTER_LOWER_M then
                return nil,stage=="RECOVERY_UP" and "WITNESS_EXCESSIVE_CENTER_RAISING"
                    or "WITNESS_EXCESSIVE_CENTER_LOWERING"
            end
            changed=changed+1
        elseif not heightMatches(data,after,p.beforeY) then
            return nil,"WITNESS_COLLATERAL_VERTEX_MOVEMENT"
        end
        data.points[#data.points+1]={
            x=p.x,z=p.z,beforeY=p.beforeY,afterY=after
        }
    end
    if changed~=1 then return nil,"WITNESS_CENTER_UNAVAILABLE" end
    local valid,reason=validate(data)
    if not valid then return nil,reason end
    return data,nil
end

-- Saves are triggered solely by explicit Cal.armPersistence("COPY") and the
-- normal GIANTS save callback. We never store a "witness" for a failed or
-- collateral-moving experimental setter. Recheck every point at save time.
local read
local function sameRecord(a,b)
    if not a or not b then return false end
    for _,k in ipairs({"version","mapId","unitM","x","z","requestedM","maxReadbackDriftM","stage"}) do
        if a[k]~=b[k] then return false end
    end
    if #a.points~=#b.points then return false end
    for i,p in ipairs(a.points) do
        local q=b.points[i]
        if not q or p.x~=q.x or p.z~=q.z or p.beforeY~=q.beforeY
            or p.afterY~=q.afterY then return false end
    end
    return true
end
function Witness.save(info,data,journal)
    if g_server==nil or info==nil or info.isValid~=true
        or type(XMLFile)~="table" or type(XMLFile.create)~="function" then
        return false,"WITNESS_SAVE_CONTEXT_UNAVAILABLE"
    end
    local valid,reason=validate(data)
    if not valid then return false,reason end
    if data.version~=Witness.VERSION then return false,"LEGACY_WITNESS_READ_ONLY" end
    if mapId(info)~=data.mapId then return false,"WITNESS_MAP_CHANGED" end
    local path=Witness.path(info)
    if path==nil then return false,"WITNESS_SAVE_PATH_UNAVAILABLE" end
    if type(journal)~="table" or journal.unitM~=data.unitM
        or type(journal.getHeight)~="function" then
        return false,"WITNESS_GRID_CHANGED"
    end
    for _,p in ipairs(data.points) do
        if not heightMatches(data,journal:getHeight(p.x,p.z),p.afterY) then
            return false,"WITNESS_CHANGED_BEFORE_SAVE"
        end
    end
    local created,xml=pcall(XMLFile.create,Witness.ROOT,path,Witness.ROOT)
    if not created or xml==nil then return false,"WITNESS_XML_UNAVAILABLE" end
    local root=Witness.ROOT
    local ran,result=pcall(function()
        local function number(k,v)xml:setString(k,encodeNumber(v)) end
        xml:setInt(root.."#version",data.version)
        xml:setString(root.."#mapId",data.mapId)
        number(root.."#unitM",data.unitM)
        number(root.."#x",data.x)
        number(root.."#z",data.z)
        number(root.."#requestedM",data.requestedM)
        if data.maxReadbackDriftM~=nil then number(root.."#maxReadbackDriftM",data.maxReadbackDriftM) end
        if data.stage~=nil then xml:setString(root.."#stage",data.stage) end
        xml:setInt(root.."#vertexCount",9)
        for i,p in ipairs(data.points) do
            local key=string.format("%s.points.point(%d)",root,i-1)
            number(key.."#x",p.x)
            number(key.."#z",p.z)
            number(key.."#beforeY",p.beforeY)
            number(key.."#afterY",p.afterY)
        end
        return xml:save()
    end)
    pcall(xml.delete,xml)
    if not ran or result==false then return false,"WITNESS_XML_SAVE_FAILED" end
    local persisted,why=read(info)
    if not sameRecord(data,persisted) then
        return false,"WITNESS_XML_READBACK_MISMATCH:"..tostring(why)
    end
    -- This is an XML roundtrip, NOT proof of native terrain persistence.
    return true,path
end

read=function(info)
    local path=Witness.path(info)
    if path==nil or type(fileExists)~="function"
        or fileExists(path)~=true then
        return nil,"NO_WITNESS_SAVED_IN_THIS_COPY"
    end
    if type(XMLFile)~="table" or type(XMLFile.load)~="function" then
        return nil,"WITNESS_XML_LOADER_UNAVAILABLE"
    end
    local opened,xml=pcall(XMLFile.load,Witness.ROOT,path)
    if not opened or xml==nil then return nil,"WITNESS_XML_UNAVAILABLE" end
    local root=Witness.ROOT
    local ran,d=pcall(function()
        local version=xml:getInt(root.."#version",-1)
        local function number(k,optional)
            if version==2 then return xml:getFloat(k) end
            local raw=xml:getString(k)
            if raw==nil and optional then return nil end
            local value=decodeNumber(raw)
            if value==nil then error("INVALID_EXACT_WITNESS_NUMBER:"..k) end
            return value
        end
        local data={version=version,mapId=xml:getString(root.."#mapId",""),
            unitM=number(root.."#unitM"),x=number(root.."#x"),z=number(root.."#z"),
            requestedM=number(root.."#requestedM"),
            maxReadbackDriftM=number(root.."#maxReadbackDriftM",true),
            stage=xml:getString(root.."#stage"),points={}}
        local count=xml:getInt(root.."#vertexCount",-1)
        if count==9 then
            for i=0,8 do
                local key=string.format("%s.points.point(%d)",root,i)
                data.points[#data.points+1]={
                    x=number(key.."#x"),z=number(key.."#z"),
                    beforeY=number(key.."#beforeY"),afterY=number(key.."#afterY")}
            end
        end
        return data
    end)
    pcall(xml.delete,xml)
    if not ran then return nil,"WITNESS_XML_READ_FAILED:"..tostring(d) end
    local valid,reason=validate(d)
    if not valid then return nil,reason end
    return d,nil
end

function Witness.verifyReload(info,journal)
    local data,why=read(info)
    if data==nil then return false,why end
    if mapId(info)~=data.mapId then return false,"WITNESS_MAP_MISMATCH" end
    if type(journal)~="table" or journal.unitM~=data.unitM
        or type(journal.getHeight)~="function" then
        return false,"WITNESS_MAIN_GRID_MISMATCH"
    end
    local centerMoved,neighborsMoved,maxDrift=0,0,0
    local centerDelta=nil
    for _,p in ipairs(data.points) do
        local y=journal:getHeight(p.x,p.z)
        if not finite(y) then return false,"RELOAD_MAIN_HEIGHT_UNAVAILABLE" end
        local drift=y-p.afterY
        maxDrift=math.max(maxDrift,math.abs(drift))
        if p.x==data.x and p.z==data.z then
            centerDelta=y-p.beforeY
            if not heightMatches(data,y,p.afterY) then centerMoved=1 end
        elseif not heightMatches(data,y,p.afterY) then
            neighborsMoved=neighborsMoved+1
        end
    end
    if centerMoved>0 or neighborsMoved>0 then
        return false,"RELOAD_HEIGHT_MISMATCH",{
            centerChanged=centerMoved,neighborsChanged=neighborsMoved,
            maxDriftM=maxDrift,centerDeltaM=centerDelta
        }
    end
    return true,"MAIN_HEIGHT_MATCHES_SAVED_WITNESS",{
        matchedVertices=9,centerDeltaM=centerDelta,maxDriftM=maxDrift,
        stage=data.stage,exactStage=exactStage(data),witnessVersion=data.version,
        x=data.x,z=data.z,unitM=data.unitM,requestedM=data.requestedM,
        -- We do not know from Lua whether this is a fresh game session;
        -- the user must actually reload the copied save before claiming it.
        provesNativeFinePersistence=false,provesCollision=false,
        provesAgronomicRecovery=false,provesReloadOccurred=false
    }
end
-- Re-open a persisted, strict DOWN stage only after matching all nine
-- real heights. Never treat legacy witness files as recovery authority.
function Witness.readRecoveryBase(info,journal)
    local d,why=read(info)
    if d==nil then return nil,why end
    if d.stage~="RECOVERY_DOWN" then return nil,"RECOVERY_DOWN_STAGE_REQUIRED" end
    if d.version~=Witness.VERSION then return nil,"LEGACY_WITNESS_READ_ONLY" end
    local ok,status=Witness.verifyReload(info,journal)
    if not ok then return nil,status end
    return d,nil
end
return Witness
