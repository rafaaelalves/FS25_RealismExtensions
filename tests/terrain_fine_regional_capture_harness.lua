dofile("scripts/terrain/TerrainFineRegionalCapture.lua")
local R=RealismExtensionsTerrainFineRegionalCapture
local info={isValid=true,mapId="map",savegameDirectory="copy"}
local m={missionInfo=info,terrainRootNode=7,terrainSize=32,time=0,getFarmId=function()return 1 end}
g_currentMission=m;g_server={};g_terrainNode=7
g_farmlandManager={getFarmlandOwner=function()return 1 end,getFarmlandIdAtWorldPosition=function()return 2 end}
local scope={mission=m,manager=g_farmlandManager,farm=1,farmland=2}
local A={copySession={continuous=true,mission=m,scope=scope}}
RealismExtensionsTerrainCareerMainAdmission=A
local busy=false
RealismExtensionsLoadedContactRegistry={overlapsCircle=function()return busy end}
local reads,rawReads=0,0
local rawByKey={}
local reader={mission=m,terrain=7,resolution=256,size=32,step=.125}
function reader:read(ix,iz)reads=reads+1;return rawByKey[ix..":"..iz] or 84 end
function reader:readRaw(ix,iz)rawReads=rawReads+1;return rawByKey[ix..":"..iz] or 84 end
local files={}
local function make(p)
    local d=files[p] or {};local x={}
    for _,kind in ipairs({"Int","String"}) do
        x["set"..kind]=function(_,k,v)d[k]=v end;x["get"..kind]=function(_,k)return d[k] end
    end
    function x:save()files[p]=d;return true end
    function x:delete()end
    return x
end
XMLFile={create=function(_,p)files[p]=nil;return make(p)end,load=function(_,p)return make(p)end}
fileExists=function(p)return files[p]~=nil end
local pair="pair"
RealismExtensionsTerrainPersistence={inspectSavePair=function()return "MATCHED",pair end}
assert(R.start(reader))
local c={grounded=true,soilContact=true,hardFrozen=false,physicalGroundWetness=.8}
local f={supportWidthM=.5,footprintLengthM=.3}
local p={state="CONTINUOUS",pathContinuous=true,completeCoverage=true}
local function mark(x,z)return R.observe(c,f,x,z,x+.5,z,p)end
A.copySession=nil;assert(mark(0,0)==0);A.copySession={continuous=true,mission=m,scope=scope}
p.state="RESET_ANCHOR";assert(mark(0,0)==0);p.state="CONTINUOUS"
for x=-8,8,2 do assert(mark(x,0)>0) end
assert(R.active.pendingCount>3 and reads==0)
-- Many simultaneous wheels cannot exceed the shared mark budget.
for i=1,100 do mark(0,0) end
assert(R.active.markBudget>=0 and R.active.stats.capacity>0)
m.time=2400;R.update();assert(reads==0)
m.time=2500;busy=true;R.update();assert(reads==0)
busy=false
for i=1,60 do
    m.time=m.time+16;local before=reads;R.update();assert(reads-before<=R.READ_BUDGET)
end
assert(R.active.pendingCount==0 and R.active.count>3 and R.active.stats.recorded>75)
local n=R.active.count
-- Actual tillage removes affected tiles, not remote ones; pending
-- wheel samples in the same footprint are cancelled before capture.
assert(mark(0,0)>0)
R.observeWork({physicallyWorking=true,processedArea=1,geometry={xs=-.6,zs=-.6,ux=2,uz=0,vx=0,vz=1.2}})
assert(R.active.count<=n and R.active.count>0 and R.active.stats.workCellsDropped>0)
local savedBefore=R.active.stats.recorded
local tx,t
for k,v in pairs(R.active.tiles) do tx=k;t=v;break end
local slot=next(t.values)
local ix,iz=t.tx*8+slot%8,t.tz*8+math.floor(slot/8)
rawByKey[ix..":"..iz]=96
local ok,saved=R.save(info,pair)
assert(ok and saved>0 and saved<savedBefore and rawReads>0 and R.active.stats.saveDropped==1)
local d=files["copy/"..R.FILE_NAME];assert(d["fineRegional#count"]>0)
assert(R.start(reader));assert(R.load(info))
local s=R.active
assert(s.stats.loaded==saved and s.count==0)
-- An early second save retains only current exact matches, even
-- before incremental comparison has run. New pair identity is used.
pair="pair-next"
local ok2,n2=R.save(info,pair);assert(ok2 and n2==saved and s.stats.earlySaveCarried==saved)
assert(R.start(reader));assert(R.load(info));s=R.active
for i=1,200 do
    m.time=m.time+16;local before=reads;R.update();assert(reads-before<=R.READ_BUDGET)
    if not s.loaded then break end
end
assert(not s.loaded and s.stats.retained==saved and s.stats.carried==saved and s.count>0)
assert(R.save(info,pair))
assert(R.start(reader));assert(R.load(info));s=R.active
d=files["copy/"..R.FILE_NAME]
-- All archived cells differ in the native layer after reload.
function reader:read(ix,iz)reads=reads+1;return 32 end
for i=1,200 do
    m.time=m.time+16;local before=reads;R.update();assert(reads-before<=R.READ_BUDGET)
    if not s.loaded then break end
end
assert(not s.loaded and s.stats.changed==saved and s.stats.flagChanged==saved and s.stats.codeChanged==saved and s.count==0)
pair="other";assert(not R.load(info));pair="pair-next"
local field="fineRegional.tile(0)#raw";local old=d[field];d[field]=string.rep("ff",64)
assert(not R.load(info));d[field]=old
assert(R.load(info))
R.observeWork({physicallyWorking=true,processedArea=1})
assert(not R.active.loaded and R.active.count==0 and R.active.stats.workUnknown==1)
-- A diagonal stripe: exact square/parallelogram overlap, not the
-- entire axis-aligned bounding box. Both samples share a single tile.
assert(R.start(reader))
s=R.active
local tile={tx=16,tz=16,values={[0]=84,[7]=84,[63]=84}}
s.tiles["16:16"]=tile;s.count=1
s.pending["16:16"]={tx=16,tz=16,slots={[0]=true,[7]=true,[63]=true},scope=scope};s.pendingCount=1
local archived={tx=16,tz=16,values={[0]=84,[7]=84,[63]=84}}
s.loaded={tiles={archived},byKey={["16:16"]=archived},index=1,slot=0}
local op={physicallyWorking=true,processedArea=1,geometry={xs=0,zs=0,ux=1,uz=1,vx=-.05,vz=.05}}
local bounds=assert(R.workBounds(reader,op))
assert(R.workTouches(reader,bounds,128,128) and not R.workTouches(reader,bounds,135,128))
R.observeWork(op)
assert(tile.values[0]==nil and tile.values[63]==nil and tile.values[7]==84)
assert(s.pending["16:16"].slots[7] and not s.pending["16:16"].slots[0])
assert(archived.values[7]==84 and archived.values[0]==nil)
assert(s.count==1)
-- A new wheel pass supersedes unexamined reload data at its footprint.
m.time=m.time+16
assert(mark(.55,.0625)>0)
assert(archived.values[7]==nil and s.stats.loadSuperseded>0)
-- Shared budget fails closed rather than keeping an unexamined edit.
R.WORK_BUDGET_PER_TICK=0;m.time=m.time+16
R.observeWork({physicallyWorking=true,processedArea=1,geometry={xs=0,zs=0,ux=1,uz=0,vx=0,vz=1}})
assert(s.count==0 and s.pendingCount==0 and not s.loaded and s.stats.workBudgetFallback==1)
R.reset()
-- Natural gameplay can preserve diagnostic raw observations even if
-- the operator failed to authorize MAIN. Only the controlled vehicle
-- on its owned parcel can mark passive observations.
A.copySession=nil
A.active=function()return false end
A.COPY_LOCAL_RADIUS_M=30
local controlled,foreign={},{}
g_localPlayer={getCurrentVehicle=function()return controlled end}
local scopeCalls=0
local parcelOK=true
A.makeLocalScope=function(mission,radius)
    scopeCalls=scopeCalls+1
    assert(mission==m and radius==30)
    if parcelOK then return scope end
end
RealismExtensionsConfig={modules={TerrainFineDensityResearch=true,
    TerrainFineRegionalPassiveObservation=true,TerrainPermanentActuator="SHADOW"}}
R.WORK_BUDGET_PER_TICK=8192
reader.writeLowSix=function()error("passive observation must never write")end
function reader:read(ix,iz)reads=reads+1;return rawByKey[ix..":"..iz] or 52 end
function reader:readRaw(ix,iz)return rawByKey[ix..":"..iz] or 52 end
rawByKey={}
assert(R.start(reader))
local function passive(vehicle)return R.observe(c,f,0,0,.5,0,p,vehicle)end
assert(passive(foreign)==0)
assert(passive(controlled)>0 and scopeCalls==1)
assert(R.active.stats.passiveMarked>0 and R.active.stats.copyMarked==0)
m.time=m.time+16;parcelOK=false
assert(passive(controlled)==0)
m.time=m.time+16;parcelOK=true
RealismExtensionsConfig.modules.TerrainFineRegionalPassiveObservation=false
assert(passive(controlled)==0)
RealismExtensionsConfig.modules.TerrainFineRegionalPassiveObservation=true
RealismExtensionsConfig.modules.TerrainPermanentActuator="NATIVE"
assert(passive(controlled)==0)
RealismExtensionsConfig.modules.TerrainPermanentActuator="SHADOW"
A.copySession={continuous=false,mission=m,scope=scope}
assert(passive(controlled)==0)
A.copySession=nil
A.active=function()return true end
assert(passive(controlled)==0)
A.active=function()return false end
-- Ownership changes after marking: no native reads from another farm.
g_farmlandManager.getFarmlandOwner=function()return 2 end
m.time=m.time+3000
local before=reads;R.update();assert(reads==before)
g_farmlandManager.getFarmlandOwner=function()return 1 end
m.time=m.time+16;assert(passive(controlled)>0)
for i=1,60 do m.time=m.time+100;R.update() end
assert(R.active.stats.recorded>0)
pair="passive"
local ok3,n3=R.save(info,pair)
assert(ok3 and n3>0)
assert(R.start(reader));assert(R.load(info))
function reader:read(ix,iz)reads=reads+1;return 32 end
for i=1,200 do m.time=m.time+16;R.update();if not R.active.loaded then break end end
assert(not R.active.loaded and R.active.stats.changed==n3 and R.active.stats.codeChanged==n3
    and R.active.stats.flagChanged==0 and R.active.count==0)
assert(not A.copySession)
R.reset()
print("FINE passive capture without MAIN authorization, ownership recheck, same-flag low-six reload changes: OK")
print("FINE sparse regional capture: measured path, bounded reads, local work invalidation, paired compact archive and reload comparison: OK")
