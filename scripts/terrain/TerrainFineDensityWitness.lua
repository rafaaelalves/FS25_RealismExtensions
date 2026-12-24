-- Bounded native FINE persistence witness and isolated replay preparation.
-- No implicit native writes, no inferred code-to-metres conversion.
-- The sidecar is an observation, not MAIN ownership or save authority.
RealismExtensionsTerrainFineDensityWitness={}
local W=RealismExtensionsTerrainFineDensityWitness
W.VERSION=1
W.FILE_NAME="realismExtensionsFineWitness.xml"
W.MAX_PATCHES=3
local ROOT="fineWitness"
local function finite(x)return type(x)=="number" and x==x and math.abs(x)<math.huge end
local function int(x,lo,hi)return finite(x) and x%1==0 and x>=lo and x<=hi end
local function log(msg)print("RE FineWitness | "..msg.." NO_NATIVE_WRITE")end
local function path(info)
    if not info or type(info.savegameDirectory)~="string" or info.savegameDirectory=="" then return nil end
    return info.savegameDirectory.."/"..W.FILE_NAME
end
local function current(s)
    local m=g_currentMission
    return s and m==s.reader.mission and m.missionInfo==s.info and g_server~=nil
        and m.terrainRootNode==s.reader.terrain and m.terrainSize==s.reader.size
        and g_terrainNode==s.reader.terrain and s.info.isValid==true and s.info.mapId==s.map
        and not (m.missionDynamicInfo and m.missionDynamicInfo.isMultiplayer==true)
        and s.info.isMultiplayer~=true
end
local function pointKey(ix,iz)return tostring(ix)..":"..tostring(iz)end
local function copyCell(b,a)
    return {ix=b.ix,iz=b.iz,before=b.raw,after=a.raw,
        mainBefore=b.main,mainAfter=a.main,rayBefore=b.ray,rayAfter=a.ray}
end
local function validPatch(p,res)
    if type(p)~="table" or not int(p.ix,2,res-3) or not int(p.iz,2,res-3)
        or type(p.quiet)~="boolean" or type(p.cells)~="table" or #p.cells~=25 then return false end
    local changed=0
    for i,c in ipairs(p.cells) do
        local dx=(i-1)%5-2
        local dz=math.floor((i-1)/5)-2
        if type(c)~="table" or c.ix~=p.ix+dx or c.iz~=p.iz+dz
            or not int(c.before,0,127) or not int(c.after,0,127)
            or not finite(c.mainBefore) or not finite(c.mainAfter)
            or (c.rayBefore~=nil and not finite(c.rayBefore))
            or (c.rayAfter~=nil and not finite(c.rayAfter)) then return false end
        if c.before~=c.after then changed=changed+1 end
    end
    return changed>0
end
local function number(x)return x==nil and "-" or string.format("%.17g",x)end
local function fingerprint(s)
    local h=17
    local function add(x)
        local v=tostring(x)
        for i=1,#v do h=(h*131+v:byte(i))%2147483647 end
        h=(h*131+124)%2147483647
    end
    add(W.VERSION);add(s.map);add(s.pair);add(s.resolution);add(number(s.size));add(#s.patches)
    for _,p in ipairs(s.patches) do
        add(p.ix);add(p.iz);add(tostring(p.quiet))
        for _,c in ipairs(p.cells) do
            add(c.ix);add(c.iz);add(c.before);add(c.after)
            add(number(c.mainBefore));add(number(c.mainAfter));add(number(c.rayBefore));add(number(c.rayAfter))
        end
    end
    return tostring(h)
end
function W.reset()W.active=nil end
function W.start(reader)
    W.reset()
    local m=g_currentMission
    if not reader or not m or reader.mission~=m or not m.missionInfo
        or type(m.missionInfo.mapId)~="string" or m.missionInfo.mapId=="" then return false end
    local s={reader=reader,info=m.missionInfo,map=m.missionInfo.mapId,patches={},seen={},loaded={}}
    if not current(s) then return false end
    W.active=s
    return true
end
-- Record only a stable natural native contact observation. Mixed MAIN
-- and queue activity is useful evidence, NEVER restoration authority.
function W.observe(reader,ix,iz,before,after,stable,quiet)
    local s=W.active
    if not current(s) or reader~=s.reader then return false end
    local O=RealismExtensionsTerrainFineDensityObservation
    local r=O and O.compare(before,after,stable)
    if not r or r.unstable~=0 or r.changed==0 then return false end
    local k=pointKey(ix,iz)
    if not s.seen[k] and #s.patches>=W.MAX_PATCHES then return false end
    local p={ix=ix,iz=iz,quiet=quiet==true,cells={}}
    for i,b in ipairs(before) do p.cells[i]=copyCell(b,after[i]) end
    if not validPatch(p,reader.resolution) then return false end
    local slot=#s.patches+1
    if s.seen[k] then
        -- A second settled crossing may supersede the same 5x5 window.
        -- Keep one complete new transition, never stitch different passes.
        if not p.quiet or r.main~=0 or r.flags~=0 then return false end
        for i,old in ipairs(s.patches) do
            if old.ix==ix and old.iz==iz then
                if not old.quiet then return false end
                for n,c in ipairs(old.cells) do
                    local nextCell=p.cells[n]
                    if c.after~=nextCell.before or c.mainAfter~=nextCell.mainBefore
                        or (c.rayAfter==nil)~=(nextCell.rayBefore==nil)
                        or (c.rayAfter and math.abs(c.rayAfter-nextCell.rayBefore)>0.00005) then
                        return false
                    end
                end
                slot=i;break
            end
        end
        if slot>#s.patches then return false end
    end
    s.patches[slot]=p;s.seen[k]=true
    log(string.format("CAPTURED ix=%d iz=%d changed=%d quiet=%s main=%d flags=%d",ix,iz,r.changed,tostring(p.quiet),r.main,r.flags))
    return true
end
function W.readPatch(reader,p)
    local out={}
    for i,c in ipairs(p.cells) do
        local raw,x,z=reader:read(c.ix,c.iz)
        if raw==nil or not finite(x) or not finite(z) then return nil,"CELL_UNAVAILABLE" end
        local ok,y=pcall(getTerrainHeightAtWorldPos,reader.terrain,x,0,z)
        if not ok or not finite(y) then return nil,"MAIN_UNAVAILABLE" end
        local ray=RealismExtensionsTerrainWheelCollisionProbe
        local hit=ray and ray.sampleDisplacementRay(reader.terrain,x,z,y)
        out[i]={raw=raw,main=y,ray=hit and hit.y or nil}
    end
    return out
end
-- Exact saved raw words or exact earlier words only. A different code,
-- high flag, or MAIN edit is NOT a missing rut, even if code==32.
function W.comparePatch(p,actual)
    if not actual or #actual~=25 then return nil,"PATCH_UNAVAILABLE" end
    local r={retained=0,lost=0,conflict=0,mainChanged=0,flagChanged=0,rayRetained=0,
        rayLost=0,candidates={},rawCandidates={},quiet=p.quiet}
    local pure=p.quiet
    for i,c in ipairs(p.cells) do
        local a=actual[i]
        if not a or not int(a.raw,0,127) or not finite(a.main) then return nil,"CELL_INVALID" end
        local main=math.abs(a.main-c.mainAfter)<=0.00001
        if not main then r.mainChanged=r.mainChanged+1 end
        if math.floor(a.raw/64)~=math.floor(c.after/64) then r.flagChanged=r.flagChanged+1 end
        if c.mainBefore~=c.mainAfter or math.floor(c.before/64)~=math.floor(c.after/64) then pure=false end
        if c.before~=c.after then
            if a.raw==c.after then r.retained=r.retained+1
            elseif a.raw==c.before then
                r.lost=r.lost+1
                -- Separate copied-save raw round trip, not a physical replay.
                r.rawCandidates[#r.rawCandidates+1]={index=i,ix=c.ix,iz=c.iz,
                    expectedRaw=c.before,targetRaw=c.after,main=c.mainAfter}
                -- Candidate must have a real, independently observed
                -- downward ray change. Never infer direction from code.
                if c.rayBefore and c.rayAfter and c.rayBefore-c.rayAfter>=0.0005
                    and finite(a.ray) and math.abs(a.ray-c.rayBefore)<=0.00005 then
                    r.candidates[#r.candidates+1]={index=i,ix=c.ix,iz=c.iz,
                        expectedRaw=c.before,targetRaw=c.after,main=c.mainAfter,
                        beforeRay=c.rayBefore,targetRay=c.rayAfter}
                end
            else r.conflict=r.conflict+1 end
            if finite(a.ray) and c.rayAfter and math.abs(a.ray-c.rayAfter)<=0.00005 then r.rayRetained=r.rayRetained+1 end
            if finite(a.ray) and c.rayBefore and c.rayAfter and c.rayBefore-c.rayAfter>=0.0005
                and math.abs(a.ray-c.rayBefore)<=0.00005 then r.rayLost=r.rayLost+1 end
        elseif a.raw~=c.after then r.conflict=r.conflict+1 end
    end
    if not pure or r.conflict~=0 or r.mainChanged~=0 or r.flagChanged~=0 then r.candidates={};r.rawCandidates={} end
    return r
end
-- A save-time re-read prevents an earlier observation of a subsequently
-- cultivated patch from being serialized as an untouched rut.
-- Work geometry invalidates overlapping captured and imported witness
-- patches even if the native code happens to return to its old value.
function W.invalidateWork(b)
    local s=W.active
    if not current(s) then return end
    local function hit(p)
        return not b or (p.ix+2>=b.lx and p.ix-2<=b.hx and p.iz+2>=b.lz and p.iz-2<=b.hz)
    end
    local keep={}
    for _,p in ipairs(s.patches) do
        if not hit(p) then keep[#keep+1]=p else s.seen[pointKey(p.ix,p.iz)]=nil end
    end
    s.patches=keep
    keep={}
    for _,e in ipairs(s.loaded) do if not hit(e.patch) then keep[#keep+1]=e end end
    s.loaded=keep
    -- An in-flight baseline must not span an unobserved tillage edit.
    local O=RealismExtensionsTerrainFineDensityObservation
    local o=O and O.active
    if o and o.before and hit(o) then O.stop("WORK_OVERLAPPED_FINE_BASELINE") end
end
function W.snapshot(s,pair)
    if not current(s) or type(pair)~="string" or pair=="" then return nil end
    local data={map=s.info.mapId,pair=pair,resolution=s.reader.resolution,size=s.reader.size,patches={}}
    local rows,seen={},{}
    for _,p in ipairs(s.patches) do
        rows[#rows+1]=p;seen[pointKey(p.ix,p.iz)]=true
    end
    -- Retain intact imported high-certainty samples on a second save;
    -- a lost sample is still only an experiment candidate, not a rut
    -- to serialize as if it actually exists in native geometry.
    for _,e in ipairs(s.loaded) do
        local p=e.patch;local k=pointKey(p.ix,p.iz)
        local r=e.result
        if not seen[k] and not e.revisited and r and r.lost==0 and r.conflict==0
            and r.mainChanged==0 and r.flagChanged==0 then
            rows[#rows+1]=p;seen[k]=true
        end
    end
    for _,p in ipairs(rows) do
        if #data.patches>=W.MAX_PATCHES then break end
        local actual=W.readPatch(s.reader,p)
        local same=actual~=nil
        for i,c in ipairs(p.cells) do
            if not same then break end
            if actual[i].raw~=c.after or math.abs(actual[i].main-c.mainAfter)>0.00001
                or (c.rayAfter~=nil and (not finite(actual[i].ray)
                    or math.abs(actual[i].ray-c.rayAfter)>0.00005)) then same=false end
        end
        if same then data.patches[#data.patches+1]=p else log("SAVE_DROP_CHANGED_PATCH "..pointKey(p.ix,p.iz)) end
    end
    return data
end
local function saveXML(info,data)
    local xml=XMLFile.create("reFineWitness",path(info),ROOT)
    if not xml then return false,"XML_CREATE" end
    local ok,why=pcall(function()
        xml:setInt(ROOT.."#version",W.VERSION)
        xml:setString(ROOT.."#map",data.map);xml:setString(ROOT.."#pair",data.pair)
        xml:setInt(ROOT.."#resolution",data.resolution);xml:setString(ROOT.."#size",number(data.size))
        xml:setInt(ROOT.."#count",#data.patches);xml:setString(ROOT.."#fingerprint",fingerprint(data))
        for i,p in ipairs(data.patches) do
            local k=ROOT..".patch("..(i-1)..")"
            xml:setInt(k.."#ix",p.ix);xml:setInt(k.."#iz",p.iz);xml:setBool(k.."#quiet",p.quiet)
            for j,c in ipairs(p.cells) do
                local z=k..".cell("..(j-1)..")"
                xml:setInt(z.."#ix",c.ix);xml:setInt(z.."#iz",c.iz)
                xml:setInt(z.."#before",c.before);xml:setInt(z.."#after",c.after)
                for _,f in ipairs({"mainBefore","mainAfter","rayBefore","rayAfter"}) do
                    xml:setString(z.."#"..f,number(c[f]))
                end
            end
        end
        if xml:save()==false then error("XML_SAVE") end
    end)
    xml:delete()
    return ok,why
end
local function loadXML(info,reader,pair)
    if not path(info) or not fileExists(path(info)) then return nil,"NO_FINE_WITNESS" end
    local xml=XMLFile.load("reFineWitness",path(info))
    if not xml then return nil,"XML_LOAD" end
    local ok,data=pcall(function()
        if xml:getInt(ROOT.."#version")~=W.VERSION then error("VERSION") end
        local s={map=xml:getString(ROOT.."#map"),pair=xml:getString(ROOT.."#pair"),
            resolution=xml:getInt(ROOT.."#resolution"),size=tonumber(xml:getString(ROOT.."#size")),patches={}}
        local count=xml:getInt(ROOT.."#count")
        if s.map~=info.mapId or s.pair~=pair or s.resolution~=reader.resolution
            or s.size~=reader.size or not int(count,0,W.MAX_PATCHES) then error("PAIR_OR_LAYOUT_MISMATCH") end
        local seen={}
        for i=0,count-1 do
            local k=ROOT..".patch("..i..")"
            local p={ix=xml:getInt(k.."#ix"),iz=xml:getInt(k.."#iz"),
                quiet=xml:getBool(k.."#quiet"),cells={}}
            for j=0,24 do
                local z=k..".cell("..j..")"
                local c={ix=xml:getInt(z.."#ix"),iz=xml:getInt(z.."#iz"),
                    before=xml:getInt(z.."#before"),after=xml:getInt(z.."#after")}
                for _,f in ipairs({"mainBefore","mainAfter","rayBefore","rayAfter"}) do
                    local raw=xml:getString(z.."#"..f)
                    if raw~="-" then
                        c[f]=tonumber(raw)
                        if not finite(c[f]) then error("INVALID_NUMBER") end
                    end
                end
                p.cells[#p.cells+1]=c
            end
            if not validPatch(p,s.resolution) then error("INVALID_PATCH") end
            local key=pointKey(p.ix,p.iz)
            if seen[key] then error("DUPLICATE_PATCH") end
            seen[key]=true;s.patches[#s.patches+1]=p
        end
        if fingerprint(s)~=xml:getString(ROOT.."#fingerprint") then error("FINGERPRINT") end
        return s
    end)
    xml:delete()
    if not ok then return nil,tostring(data) end
    return data
end
function W.save(info,pair)
    local s=W.active
    if not current(s) or info~=s.info or not path(info) then return false,"CONTEXT" end
    local P=RealismExtensionsTerrainPersistence
    local status,id=P.inspectSavePair(info)
    if status~="MATCHED" or id~=pair then return false,"MAIN_PAIR_UNVERIFIED" end
    local data=W.snapshot(s,pair)
    if not data then return false,"SNAPSHOT" end
    local ok,why=saveXML(info,data)
    if not ok then return false,why end
    local read,reason=loadXML(info,s.reader,pair)
    if not read or fingerprint(read)~=fingerprint(data) then return false,reason or "READBACK" end
    s.patches=data.patches;s.seen={}
    for _,p in ipairs(s.patches) do s.seen[pointKey(p.ix,p.iz)]=true end
    s.loaded={};s.loadedPair=nil;s.rayStart=nil -- a later save is not the loaded witness
    log("SAVED pair="..pair.." patches="..#data.patches)
    return true,#data.patches
end
-- Extra probes are log-only. Never update the recorded cells, the stored
-- reload comparison or the replay candidates from these measurements.
local diagnosticCells={1,5,13,21,25}
local function sampleRays(s,phase,elapsed)
    local probe=RealismExtensionsTerrainWheelCollisionProbe
    local reader=s.reader
    for _,entry in ipairs(s.loaded) do
        for _,index in ipairs(diagnosticCells) do
            local cell=entry.patch.cells[index]
            local raw,x,z=reader:read(cell.ix,cell.iz)
            local prefix=string.format("RAY_PAIR phase=%s elapsedMs=%.0f cell=%d:%d ",
                phase,elapsed,cell.ix,cell.iz)
            if not finite(raw) or not finite(x) or not finite(z) then
                log(prefix.."reason=CELL_UNAVAILABLE")
            else
                local ok,main=pcall(getTerrainHeightAtWorldPos,reader.terrain,x,0,z)
                if not ok or not finite(main) then
                    log(prefix.."reason=MAIN_HEIGHT_UNAVAILABLE")
                else
                    local report=probe.diagnoseRayPair(reader.terrain,x,z,main)
                    log(prefix..string.format("raw=%d mainM=%.7f ",raw,main)..report)
                end
            end
        end
    end
end
local function beginRayDiagnostics(s)
    local probe=RealismExtensionsTerrainWheelCollisionProbe
    if s.raysStarted or #s.loaded==0 or not probe or not probe.diagnoseRayPair then return end
    s.raysStarted=true
    local now=s.reader.mission.time
    if not pcall(sampleRays,s,"LOAD",0) then
        log("RAY_STOP reason=DIAGNOSTIC_EXCEPTION")
    elseif finite(now) then
        s.rayStart=now
    else log("RAY_STOP reason=CLOCK_UNAVAILABLE") end
end
function W.updateRayDiagnostics()
    local s=W.active
    if not s or not s.rayStart then return end
    local now=s.reader.mission.time
    if not current(s) or not finite(now) or now<s.rayStart then
        s.rayStart=nil
        log("RAY_STOP reason=CONTEXT_CHANGED")
        return
    end
    local elapsed=now-s.rayStart
    if elapsed<5000 then return end
    s.rayStart=nil
    local state,pair=RealismExtensionsTerrainPersistence.inspectSavePair(s.info)
    if state~="MATCHED" or pair~=s.loadedPair then
        log("RAY_STOP reason=PAIR_CHANGED")
        return
    end
    sampleRays(s,"DELAYED",elapsed)
end
function W.load(info)
    local s=W.active
    if not current(s) or info~=s.info then return false,"CONTEXT" end
    s.loaded={};s.loadedPair=nil;s.rayStart=nil
    local P=RealismExtensionsTerrainPersistence
    local status,pair=P.inspectSavePair(info)
    if status~="MATCHED" then return false,"MAIN_PAIR_UNVERIFIED" end
    local data,why=loadXML(info,s.reader,pair)
    if not data then log("LOAD_SKIPPED "..tostring(why));return false,why end
    s.loadedPair=pair
    s.loadedTracker=RealismExtensionsTerrainPassTracker
    s.loadedStarted=s.loadedTracker and s.loadedTracker.started
    for _,p in ipairs(data.patches) do
        local actual=W.readPatch(s.reader,p)
        local r=W.comparePatch(p,actual)
        if r then
            s.loaded[#s.loaded+1]={patch=p,result=r,actual=actual}
            log(string.format("RELOAD ix=%d iz=%d retained=%d lost=%d conflict=%d mainChanged=%d flagChanged=%d rayRetained=%d rayLost=%d replayCandidates=%d rawRoundTripCandidates=%d",
                p.ix,p.iz,r.retained,r.lost,r.conflict,r.mainChanged,r.flagChanged,r.rayRetained,r.rayLost,#r.candidates,#r.rawCandidates))
        else log("RELOAD_UNAVAILABLE "..pointKey(p.ix,p.iz)) end
    end
    beginRayDiagnostics(s)
    return true,#s.loaded
end
-- Prefer a previous observation directly in the path of the selected
-- wheel, within one patch beyond the normal look-ahead. No native reads.
function W.ahead(reader,x,z,ux,uz,lead)
    local s=W.active
    if not current(s) or reader~=s.reader or not s.loadedPair then return end
    local best,distance
    for _,entry in ipairs(s.loaded) do
        local p,r=entry.patch,entry.result
        if not entry.revisited and #r.rawCandidates>0 then
            local dx=(p.ix+.5)*reader.step-reader.size/2-x
            local dz=(p.iz+.5)*reader.step-reader.size/2-z
            local along=dx*ux+dz*uz
            if along>=lead and along<=lead+5*reader.step
                and math.abs(dx*uz-dz*ux)<=2*reader.step
                and (not distance or along<distance) then
                best,distance=entry,along
            end
        end
    end
    return best
end
-- An edit between load and approach is a different observation. Never
-- associate it with the old loss, even if the code later returns.
local function sameEnvelope(entry,before)
    for i,c in ipairs(entry.actual) do
        local b=before[i]
        if not b or c.raw~=b.raw or math.abs(c.main-b.main)>0.00001
            or (finite(c.ray)~=finite(b.ray))
            or (finite(c.ray) and math.abs(c.ray-b.ray)>0.00005) then
            return false
        end
    end
    return true
end
function W.matchApproach(entry,before)
    if not sameEnvelope(entry,before) then entry.revisited=true;return false end
    return true
end
-- The point is the native wheel contact, not the wheel representation.
-- Crossing a saved window retires its old replay eligibility regardless
-- of the code observed now. This sample is not a depth measurement.
function W.contact(reader,hit,target)
    local s=W.active
    if not current(s) or s.reader~=reader or not s.loadedPair
        or hit.state~="TERRAIN_CONTACT_OBSERVED" or not hit.terrainContact then return end
    local ix=math.floor((hit.contact.x+reader.size/2)/reader.step)
    local iz=math.floor((hit.contact.z+reader.size/2)/reader.step)
    local result
    for _,entry in ipairs(s.loaded) do
        local p=entry.patch
        local dx,dz=ix-p.ix,iz-p.iz
        if math.abs(dx)<=2 and math.abs(dz)<=2 then
            entry.revisited=true
            if entry==target then
                local index=13+dx+5*dz
                for _,lost in ipairs(entry.result.rawCandidates) do
                    if lost.index==index then
                        result={ix=ix,iz=iz,saved=p.cells[index].after,loaded=entry.actual[index].raw,
                            delta=hit.contactMinusMainM,pair=s.loadedPair}
                        break
                    end
                end
            end
        end
    end
    if result then
        local raw=reader:read(ix,iz)
        if int(raw,0,127) then result.raw=raw end
        return result
    end
end
-- Read-only fresh replay plan. All native edits remain unarmed until
-- an isolated low-six-bit setter and displacement collision proof exist.
function W.replayPlan(rawOnly)
    local candidateKey=rawOnly==true and "rawCandidates" or "candidates"
    local s=W.active
    if not current(s) then return nil,"CONTEXT" end
    local P=RealismExtensionsTerrainPersistence
    local state,pair=P.inspectSavePair(s.info)
    if state~="MATCHED" or pair~=s.loadedPair then return {},"PAIR_CHANGED" end
    -- Do not mistake later tillage for a loss at reload. This first
    -- isolated experiment conservatively requires no new work pass
    -- since load, and exactly the same observed local reload envelope.
    local tracker=RealismExtensionsTerrainPassTracker
    if tracker~=s.loadedTracker or (tracker and tracker.started~=s.loadedStarted) then
        return {},"WORK_SINCE_RELOAD"
    end
    local plans={}
    for _,entry in ipairs(s.loaded) do
        local actual=not entry.revisited and W.readPatch(s.reader,entry.patch) or nil
        local unchanged=actual and sameEnvelope(entry,actual)
        local r=unchanged and W.comparePatch(entry.patch,actual)
        if r and #r[candidateKey]>0 then
            local initial={}
            for _,c in ipairs(entry.result[candidateKey]) do initial[c.index]=true end
            local cells={}
            for _,c in ipairs(r[candidateKey]) do if initial[c.index] then cells[#cells+1]=c end end
            if #cells>0 then plans[#plans+1]={ix=entry.patch.ix,iz=entry.patch.iz,cells=cells,
                authorizesNativeWrite=false,rawOnly=rawOnly==true} end
        end
    end
    return plans
end
return W
