-- Reproduce the Dec 24 load counts. Only the eight reported 0->32
-- transitions are known individually. Remaining positions are synthetic.
local files=dofile("tests/terrain_xml_fixture.lua")
local R=dofile("scripts/terrain/TerrainFineRegionalCapture.lua")
local info={isValid=true,mapId="field",savegameDirectory="copy"}
local m={missionInfo=info,terrainRootNode=7,terrainSize=2048,time=0,getFarmId=function()return 1 end}
g_currentMission,g_server,g_terrainNode=m,{},7
local owner=1
g_farmlandManager={getFarmlandOwner=function()return owner end,getFarmlandIdAtWorldPosition=function()return 2 end}
local pair="first"
RealismExtensionsTerrainPersistence={inspectSavePair=function()return "MATCHED",pair end}
local reads=0
local r={mission=m,terrain=7,resolution=16384,size=2048,step=.125}
local raw={}
local function key(x,z)return x+16384*z end
function r:read(x,z) reads=reads+1;return raw[key(x,z)] end
r.readRaw=r.read
function r:writeLowSix() error("load/save must never write terrain") end
local function reload(early)
    assert(R.start(r))
    assert(R.load(info))
    if not early then
        for i=1,500 do
            if not R.active.loaded then break end
            local before=reads
            m.time=m.time+16
            R.update()
            assert(reads-before<=R.READ_BUDGET)
        end
        assert(not R.active.loaded)
    end
    return R.active
end
assert(R.start(r))
local rows={}
for i=1,3441 do
    local tile=math.floor((i-1)/34)
    local tx,tz=1276+tile,1404
    if i==3441 then tx=1378 end
    local k=tx..":"..tz
    local t=R.active.tiles[k] or {tx=tx,tz=tz,values={}}
    R.active.tiles[k]=t
    local slot=(i-1)%34+8
    local x,z=tx*8+slot%8,tz*8+math.floor(slot/8)
    local code=i<=8 and 0 or i%31
    if i==9 then code=65 end
    rows[i]=key(x,z)
    raw[rows[i]]=code
    t.values[slot]=code
end
R.active.count=103
local ok,n=R.save(info,pair)
assert(ok and n==3441)
local path="copy/"..R.FILE_NAME
local original=files[path]
assert(original["fineRegional#count"]==103)
for i=1,3071 do raw[rows[i]]=i==9 and 96 or 32 end
local s=reload()
assert(s.stats.loaded==3441 and s.stats.retained==370 and s.stats.changed==3071)
assert(s.stats.readFailed==0 and s.stats.flagChanged==0)
assert(s.missing and s.missing["1276:1404"].values[8]==0,"the saved 0 vanished on reload")
assert(s.missing["1276:1404"].values[16]==65)
pair="second"
local saved,live,missing=R.save(info,pair)
assert(saved and live==370 and missing==3071)
assert(files[path]["fineRegional#version"]==2)
s=reload()
assert(s.stats.retained==370 and s.stats.changed==3071)
-- Early resave before the incremental readback finishes, including a
-- changed flag, another non-neutral value and one unreadable cell.
s=reload(true)
raw[rows[1]],raw[rows[2]],raw[rows[3]]=96,23,nil
pair="third"
saved,live,missing=R.save(info,pair)
assert(saved and live==370 and missing==3068)
s=reload()
assert(s.stats.changed==3068 and s.stats.retained==370)
local mask="fineRegional.tile(0)#missing"
local value=assert(files[path][mask])
files[path][mask]=string.rep("--",64)
assert(R.start(r) and not R.load(info))
files[path][mask]=value
s=reload()
-- Cultivate the entire first tile only. Other references must survive.
R.observeWork({physicallyWorking=true,processedArea=1,geometry={xs=252.01,zs=380.01,ux=.98,uz=0,vx=0,vz=.98}})
assert(not s.missing["1276:1404"] and next(s.missing))
saved,live,missing=R.save(info,pair)
assert(saved and live==370 and missing==3037)
s=reload()
owner=2
saved,live,missing=R.save(info,pair)
assert(saved and live==0 and missing==0)
-- Recover a legacy archive even on an immediate save after load.
owner=1
files[path]=original
pair="first"
raw[rows[1]],raw[rows[2]],raw[rows[3]]=32,32,32
s=reload(true)
saved,live,missing=R.save(info,pair)
assert(saved and live==370 and missing==3071)
s=reload()
R.observeWork({physicallyWorking=true,processedArea=1})
assert(not next(s.missing))
print("FINE: 3441 archived, 370 current, 3071 separate, staged resave, work and ownership OK")

-- Actual v1 fingerprint and field encoding from the 0.0.1.6 writer.
files[path]={
    ["fineRegional#version"]=1,["fineRegional#count"]=1,["fineRegional#map"]="field",
    ["fineRegional#pair"]="first",["fineRegional#size"]="2048",["fineRegional#res"]=16384,
    ["fineRegional#fingerprint"]="1099447626",
    ["fineRegional.tile(0)#x"]=1276,["fineRegional.tile(0)#z"]=1404,
    ["fineRegional.tile(0)#raw"]=string.rep("--",8).."0000"..string.rep("--",54)
}
local tracker=dofile("scripts/terrain/TerrainPassTracker.lua")
s=reload()
assert(s.stats.resetCandidates==2 and s.missing["1276:1404"].values[8]==0)
local op={vehicle={},nowMs=m.time,physicallyWorking=true,speedKph=.4,processedArea=1,
    geometry={xs=252.01,zs=380.01,ux=.98,uz=0,vx=0,vz=.98}}
tracker.observe(op)
assert(tracker.started==0 and s.stats.workCellsDropped==2 and not next(s.missing),
    "slow cultivation must invalidate the fine layer even without a MAIN pass")
print("FINE legacy input and slow cultivation OK")
