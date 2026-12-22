-- Lua 5.3; run from audit dir: alive, field, snow, foliage, fruits/<inner ZIP basename>.
-- All test doubles model source control flow only, not GIANTS runtime.
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local function near(a,b) assert(math.abs(a-b)<1e-7) end
local function noop() end
local function env(t) return setmetatable(t,{__index=_G}) end
local function src(p,e) assert(loadfile(p,"t",e))() end
local function overwrite(orig,fn) return function(self,...) return fn(self,orig,...) end end
local function append(orig,fn) return function(self,...) orig(self,...);fn(self,...) end end
do
 local h,writeMode=100,"noop"
 local e=env({g_terrainNode=1,g_server={},g_currentMission={missionDynamicInfo={isMultiplayer=false}},
 RealisticMudDeformation={clamp=function(v,l,u)return math.max(l,math.min(u,v))end,heightmapCarveMode=3,topographyPooling=true}})
 e.getTerrainHeightmapUnitSize=function()return 2 end
 e.getTerrainHeightAtWorldPos=function(_,x,_,z)if x==0 and z==0 then return h else return 100 end end
 e.setTerrainHeightAtWorldPos=function(_,x,_,z,target) if x==0 and z==0 and writeMode=="write" then h=target end end
 src("alive/scripts/MudTerrainSystem.lua",e)
 local m=e.MudTerrainSystem
 m.isWorldPosFieldSafe=function(_,x,z)return x==0 and z==0 end
 m:carveHeightmapAtWheel(0,0,.3,.14);near(m.carvedVertices[0].delta,0)
 writeMode="write";m:carveHeightmapAtWheel(0,0,.3,.14);assert(h<100)
 h=99.6;m:restoreAllCarvedTerrainAndWear();near(h,99.6);eq(m.carvedVertices[0],nil)
 h=100;near(m:getValleyPooling(0,0),0);h=99;near(m:getValleyPooling(0,0),0)
 print("PASS Alive: prior readback/restore protections retained; stale pooling retained")
end
do
 local e=env({g_currentModName="NF",g_currentModDirectory=".",getUserProfileAppPath=function()return "."end,
 g_fruitTypeManager={getFruitTypeByName=function()return nil end},FSBaseMission={loadMap=function(_,fn)return fn end},
 I3DManager={loadI3DFileAsync=noop},Utils={overwrittenFunction=overwrite},addModEventListener=noop})
 src("foliage/CropLoaderProbe.lua",e)
 local p=e.CropLoaderProbe;p.log=noop
 eq(p.isValidUtf8("São Paulo"),true);eq(p.isValidUtf8(string.char(0xC0,0xAF)),false);eq(p.isValidUtf8(string.char(0xED,0xA0,0x80)),false)
 local registered={}
 p.prepareScene=function(_,requested)return "staged.i3d",requested end
 p.registerOneCrop=function(m,c)
  if c.name=="BUCKWHEAT" then error("injected registration failure") end
  registered[c.name]=true;m._nfInjectedCrops[c.name]=true;return true
 end
 local m={};eq(e.FSBaseMission.loadMap(m,"original.i3d"),"original.i3d");eq(registered.RYE,true);eq(p.cachedScene,nil);assert(m._nfSetupError)
 print("PASS New Foliage: UTF-8 validation accepts accents and rejects invalid encodings; prior partial mutation on failure persists")
end
do
 local applied=0
 local e=env({Sprayer={processSprayerArea=function()return 0,0 end,setSprayerAITerrainDetailProhibitedRange=noop},
 FSDensityMapUtil={updateSprayArea=function()return 2,3 end},AIVehicleUtil={getAIAreaOfVehicle=function()return 1,2 end},
 Utils={overwrittenFunction=overwrite,appendedFunction=append},PlayerHUDUpdater={fieldAddFarmland=noop,fieldAddField=noop},
 FHFieldInfo={},FSBaseMission={saveSavegame=noop,sendInitialClientState=noop},
 FHSimulation={fields={},onSprayed=function()applied=applied+1 end},FHProducts={getCategory=function()return "disease" end},
 FHUtil={protect=function(_,f,...)return f(...) end}})
 src("field/scripts/FHHooks.lua",e)
 local v={isServer=true,spec_sprayer={workAreaParameters={sprayFillLevel=1,sprayFillType=10}},getIsTurnedOn=function()return true end}
 local a,b=e.Sprayer.processSprayerArea(v,{},10);eq(a,0);eq(b,0);eq(applied,1)
 print("PASS Field Health limitation: treatment dispatched after zero native changed/total; operation-success/permission not established by hook")
end
do
 local e=env({})
 src("field/scripts/core/FHThreats.lua",e)
 local T=e.FHThreats
 local rye,buck,flax,hemp=T.forCrop("RYE",nil,true),T.forCrop("BUCKWHEAT",nil,true),T.forCrop("FLAX",nil,true),T.forCrop("HEMP",nil,true)
 eq(#rye,12);eq(#buck,2);eq(#flax,2);eq(#hemp,2);eq(flax[1].name,"grey_mould");eq(hemp[2].name,"aphids")
 print("PASS Field Health crop coverage: rye="..#rye.." buckwheat="..#buck.." flax="..#flax.." hemp="..#hemp)
end
do
 local e=env({EchterSchnee={env={isValid=true,temperature=-15}}})
 src("snow/scripts/EchterSchneeSalt.lua",e)
 local S=e.EchterSchneeSalt;local calls=0
 S:init({saltArea=function()calls=calls+1 end})
 S.queue={{ix=0,iz=0,salt=0}};S.queueIndex=1
 S:update(16,{temperature=-15,timeScale=1})
 eq(calls,1);eq(S.queue,nil)
 print("PASS Real Snow limitation: pending reapply executes even after salt expires and temperature falls below threshold")
end
do
 local paid=0
 local e=env({MoneyType={AI=1},g_currentMission={missionInfo={economicDifficulty=2},addMoney=function(_,amount)paid=paid-amount end}})
 src("fruits/FS25_Workers/GroundCrew.lua",e)
 local M=e.Locutus85GroundCrew;near(M.serviceRate("ground_potato"),204)
 local job={cropId="ground_potato",farm=1}
 M.recordDelivery(job,500);near(paid,102);near(job.serviceLiters,500);near(job.serviceDue,0)
 M.recordDelivery(job,0);near(paid,102)
 print("PASS Fruits Workers: charge scales with actual delivered quantity and economy setting, not global price")
end
do
 local deposits=0
 local e=env({g_server={},g_dedicatedServer={},CollisionFlag={TERRAIN=1},EchterSchnee={roofMask=2},
 g_currentMission={rwpSoil={cell=2,addWater=function(x,z,mm,_)deposits=deposits+mm end}}})
 src("snow/scripts/EchterSchneeWater.lua",e)
 local W=e.EchterSchneeWater;W:init()
 W:placeWater(0,0,0,8,false);near(deposits,2)
 W:placeWater(10,0,0,8,true);near(deposits,2)
 e.g_server=nil;W:placeWater(20,0,0,8,false);near(deposits,2)
 print("PASS Real Snow: RWP soil deposit only on open ground/server, volume divided by cell area")
end
