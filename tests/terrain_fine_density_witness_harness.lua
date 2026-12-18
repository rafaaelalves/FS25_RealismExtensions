dofile("scripts/terrain/TerrainFineDensityObservation.lua")
dofile("scripts/terrain/TerrainFineDensityWitness.lua")
local W=RealismExtensionsTerrainFineDensityWitness
local info={isValid=true,mapId="test",savegameDirectory="save"}
local m={missionInfo=info,terrainRootNode=7,terrainSize=16,time=0}
g_currentMission=m;g_server={};g_terrainNode=7
local values={}
local reader={mission=m,terrain=7,resolution=128,size=16,step=.125}
local function key(ix,iz)return ix..":"..iz end
function reader:read(ix,iz)
    local v=values[key(ix,iz)]
    return v and v.raw, (ix+.5)*.125-8,(iz+.5)*.125-8
end
local function lookup(x,z)return values[key(math.floor((x+8)/.125),math.floor((z+8)/.125))]end
getTerrainHeightAtWorldPos=function(_,x,_,z)return lookup(x,z).main end
RealismExtensionsTerrainWheelCollisionProbe={sampleDisplacementRay=function(_,x,z)return {y=lookup(x,z).ray} end}
local files={}
local function make(name)
    local data=files[name] or {}
    local x={}
    for _,kind in ipairs({"Int","Bool","String"}) do
        x["set"..kind]=function(_,k,v)data[k]=v end
        x["get"..kind]=function(_,k)return data[k] end
    end
    function x:save()files[name]=data;return true end
    function x:delete()end
    return x
end
XMLFile={create=function(_,p)files[p]=nil;return make(p)end,load=function(_,p)return make(p)end}
fileExists=function(p)return files[p]~=nil end
local pair="pair1"
RealismExtensionsTerrainPersistence={inspectSavePair=function()return "MATCHED",pair end}
local function patch(ix,iz)
    local b,a={},{}
    for dz=-2,2 do for dx=-2,2 do
        local row={ix=ix+dx,iz=iz+dz,raw=96,main=50,ray=50,code=32,flag=1}
        b[#b+1]=row
        local r={}
        for k,v in pairs(row) do r[k]=v end
        if dx==0 and dz==0 then r.raw=84;r.code=20;r.ray=49.975 end
        a[#a+1]=r;values[key(r.ix,r.iz)]={raw=r.raw,main=r.main,ray=r.ray}
    end end
    return b,a
end
assert(W.start(reader))
local b,a=patch(32,32)
assert(W.observe(reader,32,32,b,a,a,true))
assert(not W.observe(reader,32,32,b,a,a,true))
local b2,a2=patch(40,40)
assert(W.observe(reader,40,40,b2,a2,a2,true))
-- Cultivator changes a previously observed patch BEFORE save.
values["40:40"]={raw=96,main=50,ray=50}
local ok,n=W.save(info,pair);assert(ok and n==1)
local data=files["save/"..W.FILE_NAME]
assert(data["fineWitness#count"]==1)
-- Paired reload: lost code and ray on the unchanged MAIN geometry.
RealismExtensionsTerrainPassTracker={started=0}
values["32:32"]={raw=96,main=50,ray=50}
assert(W.start(reader));assert(W.load(info))
local r=W.active.loaded[1].result
assert(r.lost==1 and r.rayLost==1 and #r.candidates==1 and #r.rawCandidates==1)
local p=assert(W.replayPlan());assert(#p==1 and p[1].cells[1].targetRaw==84 and not p[1].authorizesNativeWrite)
-- Current different code, high-bit edit, or MAIN change must win.
values["32:32"]={raw=90,main=50,ray=49.99};assert(#W.replayPlan()==0)
values["32:32"]={raw=32,main=50,ray=50};assert(#W.replayPlan()==0)
values["32:32"]={raw=96,main=50.01,ray=50};assert(#W.replayPlan()==0)
values["32:32"]={raw=84,main=50,ray=49.975};assert(#W.replayPlan()==0)
-- A cell retained at reload and later reset must NOT become a candidate.
assert(W.load(info))
values["32:32"]={raw=96,main=50,ray=50};assert(#W.replayPlan()==0)
assert(W.load(info));assert(#W.replayPlan()==1)
RealismExtensionsTerrainPassTracker.started=1;assert(#W.replayPlan()==0)
-- Mixed observation remains diagnostic only.
local mixed={ix=32,iz=32,quiet=false,cells=W.active.loaded[1].patch.cells}
local actual={}
for i,c in ipairs(mixed.cells) do actual[i]={raw=c.before,main=c.mainBefore,ray=c.rayBefore} end
assert(#W.comparePatch(mixed,actual).candidates==0 and #W.comparePatch(mixed,actual).rawCandidates==0)
local clean={ix=32,iz=32,quiet=true,cells=mixed.cells}
for _,c in ipairs(actual) do c.ray=nil end
local rawReport=W.comparePatch(clean,actual)
assert(#rawReport.candidates==0 and #rawReport.rawCandidates==1)
actual[1].raw=90
assert(#W.comparePatch(clean,actual).rawCandidates==0)
actual[1].raw=96;actual[1].main=50.01
assert(#W.comparePatch(clean,actual).rawCandidates==0)
actual[1].main=50
-- Raw candidates survive only an exact unchanged reload envelope.
RealismExtensionsTerrainPassTracker.started=0
local oldRay=RealismExtensionsTerrainWheelCollisionProbe.sampleDisplacementRay
RealismExtensionsTerrainWheelCollisionProbe.sampleDisplacementRay=function()return nil end
assert(W.load(info));assert(#W.replayPlan()==0 and #W.replayPlan(true)==1)
values["32:32"]={raw=90,main=50};assert(#W.replayPlan(true)==0)
values["32:32"]={raw=96,main=50,ray=50}
RealismExtensionsTerrainWheelCollisionProbe.sampleDisplacementRay=oldRay
-- No reuse across a mismatched MAIN pair, corrupted data, or wrong map.
pair="pair2";assert(not W.load(info));pair="pair1"
local field="fineWitness.patch(0).cell(12)#after";local old=data[field];data[field]=83
assert(not W.load(info));data[field]=old
assert(W.load(info))
-- An intact loaded patch is preserved across subsequent saves,
-- while an un-restored lost sample is not promoted to a new pair.
values["32:32"]={raw=84,main=50,ray=49.975}
assert(W.load(info))
pair="pair3";local again,n3=W.save(info,pair);assert(again and n3==1)
assert(W.start(reader));assert(W.load(info))
values["32:32"]={raw=96,main=50,ray=50}
assert(W.load(info));pair="pair4";local absent,n4=W.save(info,pair);assert(absent and n4==0)
W.reset();assert(not W.replayPlan())
print("FINE paired witness: save-time recheck, reload comparison, strict replay preparation and corruption guard: OK")
