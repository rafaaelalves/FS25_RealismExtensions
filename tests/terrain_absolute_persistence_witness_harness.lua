-- Research-only MAIN-height witness, with in-memory fake XMLFile.
-- No native GIANTS setter, no filesystem, no real savegame modification.
dofile("scripts/terrain/TerrainGeometryJournal.lua")
dofile("scripts/terrain/TerrainAbsolutePersistenceWitness.lua")
local J=RealismExtensionsTerrainGeometryJournal
local W=RealismExtensionsTerrainAbsolutePersistenceWitness

local files={}
local function handler(path,record)
    return {
        setInt=function(self,key,value)record[key]=value end,
        -- Emulate lossy engine float XML formatting. V3 must not rely on it.
        setFloat=function(self,key,value)record[key]=tonumber(string.format("%.6f",value)) end,
        setString=function(self,key,value)record[key]=value end,
        getInt=function(self,key,default)
            return record[key]~=nil and record[key] or default
        end,
        getFloat=function(self,key,default)
            return record[key]~=nil and record[key] or default
        end,
        getString=function(self,key,default)
            return record[key]~=nil and record[key] or default
        end,
        save=function(self)files[path]=record end,
        delete=function(self)end
    }
end
XMLFile={
    create=function(_,path,root)
        return handler(path,{})
    end,
    load=function(_,path)
        if files[path]==nil then return nil end
        return handler(path,files[path])
    end
}
fileExists=function(path)return files[path]~=nil end
g_server={}
local info={savegameDirectory="/disposableClone",isValid=true,mapId="SaoCarlos"}
local original={}
local function key(x,z)return tostring(x)..":"..tostring(z)end
local function originalHeight(x,z) return 150+0.05*x-0.02*z end
local function read(x,z)
    if original[key(x,z)]~=nil then return original[key(x,z)] end
    return originalHeight(x,z)
end
local j=J.new(999,{unitM=1,sample=read})
local token=assert(j:begin("ABS:10:20",10,20,0.70))
assert(#token.points==9)
-- No movement is not valid proof of native setter effect.
assert(W.capture(j,token,10,20,0.0015,info)==nil)
original[key(10,20)]=read(10,20)-0.003891
local record,why=W.capture(j,token,10,20,0.0015,info)
assert(record~=nil and why==nil and #record.points==9)
assert(record.mapId=="SaoCarlos" and record.unitM==1)
-- The visual 1.5mm request must not permit archiving a 100mm crater as
-- a "verified persistence experiment"; the actual map step is unverified.
local violentToken=assert(j:begin("ABS:30:30",30,30,0.70))
original[key(30,30)]=read(30,30)-0.10
local bad,whyBad=W.capture(j,violentToken,30,30,0.0015,info)
assert(bad==nil and whyBad=="WITNESS_EXCESSIVE_CENTER_LOWERING")
assert(select(1,j:complete(violentToken,false)).success==false)
original[key(30,30)]=nil
assert(record.version==W.VERSION)
assert(select(1,j:complete(token,false)).success==false)
-- Opt-in cal code controls WHETHER save is called; this function itself
-- refuses absent authoritative save context.
g_server=nil
local x,blocked=W.save(info,record,j)
assert(x==false and blocked=="WITNESS_SAVE_CONTEXT_UNAVAILABLE")
g_server={}
local saved,path=W.save(info,record,j)
assert(saved==true and path==W.path(info))
assert(files[path]~=nil)
local verified,status,details=W.verifyReload(info,j)
assert(verified==true and status=="MAIN_HEIGHT_MATCHES_SAVED_WITNESS")
assert(details.matchedVertices==9)
assert(math.abs(details.centerDeltaM+0.003891)<0.000001)
assert(details.provesCollision==false)
assert(details.provesNativeFinePersistence==false)
assert(details.provesReloadOccurred==false)
-- Changed geometry after the saved witness must not be mistaken for
-- persistence of the exact original native edit.
original[key(10,20)]=read(10,20)-0.003891
verified,status,details=W.verifyReload(info,j)
assert(verified==false and status=="RELOAD_HEIGHT_MISMATCH")
assert(details.centerChanged==1)
original[key(10,20)]=record.points[5].afterY -- relies on center iteration order? verify below
local centerValue
for _,p in ipairs(record.points) do
    if p.x==10 and p.z==20 then centerValue=p.afterY end
end
original[key(10,20)]=centerValue
original[key(11,21)]=read(11,21)+0.01
verified,status,details=W.verifyReload(info,j)
assert(verified==false and status=="RELOAD_HEIGHT_MISMATCH")
assert(details.neighborsChanged==1)
local notSaved,saveReason=W.save(info,record,j)
assert(notSaved==false and saveReason=="WITNESS_CHANGED_BEFORE_SAVE")
original[key(11,21)]=nil
local wrongMap={savegameDirectory="/disposableClone",isValid=true,mapId="AnotherMap"}
assert(select(1,W.verifyReload(wrongMap,j))==false)
local otherUnit=J.new(999,{unitM=0.5,sample=read})
assert(select(1,W.verifyReload(info,otherUnit))==false)
local notHere={savegameDirectory="/otherClone",isValid=true,mapId="SaoCarlos"}
assert(select(1,W.verifyReload(notHere,j))==false)
-- A copied witness with malformed count or missing point cannot silently
-- validate an unrelated patch after save/reload.
local root=W.ROOT
files[path][root.."#vertexCount"]=8
assert(select(1,W.verifyReload(info,j))==false)
-- V3 staged evidence retains exact original float readbacks and the
-- nominal quantum independently, even with a lossy float XML mock.
local q=255/65535
local binary=0.0038909912109375
local y0=152.5525360107421875
local nativeY=y0-binary
local precise=J.new(999,{unitM=1,sample=function(x,z)
    if x==10 and z==20 then return nativeY end
    return y0
end})
local points={}
for x=9,11 do for z=19,21 do points[#points+1]={x=x,z=z,beforeY=y0} end end
local staged=assert(W.capture(precise,{points=points},10,20,q,info,0.000001,"RECOVERY_DOWN"))
assert(W.save(info,staged,precise))
local savedExact=files[path]
assert(type(savedExact[root.."#requestedM"])=="string")
local recovered=assert(W.readRecoveryBase(info,precise))
assert(recovered.requestedM==q and recovered.points[5].beforeY==y0
    and recovered.points[5].afterY==nativeY)
local yes,_,details=W.verifyReload(info,precise)
assert(yes and details.exactStage and details.maxDriftM==0)
nativeY=nativeY+0.00000006
assert(not W.verifyReload(info,precise))
assert(not W.save(info,staged,precise))
nativeY=y0-binary
-- A damaged decimal must not be read as a rounded or missing optional field.
local field=root..".points.point(4)#afterY"
local old=savedExact[field]
savedExact[field]="nan";assert(not W.verifyReload(info,precise))
savedExact[field]=old
-- v2 readable diagnostic, but cannot bootstrap the staged write.
local legacy={}
for key,value in pairs(savedExact) do
    legacy[key]=type(value)=="string" and tonumber(value) or value
end
legacy[root.."#version"]=2
files[path]=legacy
assert(W.verifyReload(info,precise))
local oldBase,oldWhy=W.readRecoveryBase(info,precise)
assert(not oldBase and oldWhy=="LEGACY_WITNESS_READ_ONLY")
files[path]=savedExact
-- Failed writes and truncated readback are reported, not PASS.
local create=XMLFile.create
XMLFile.create=function(...)local xml=create(...);xml.save=function()return false end;return xml end
assert(not W.save(info,staged,precise))
XMLFile.create=function(...)local xml=create(...);local save=xml.save
    xml.save=function(self)save(self);files[path][field]=nil end
    return xml end
assert(not W.save(info,staged,precise))
XMLFile.create=create
assert(W.save(info,staged,precise))
print("terrain_absolute_persistence_witness_harness: OK")
