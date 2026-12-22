-- Run with Lua 5.3 (or texlua) from the directory containing the three
-- unmodified extracted ZIPs, named mc-new, alive-new, gercek-new.
-- These are control-flow fixtures, NOT GIANTS engine simulations.
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local function near(a,b) assert(math.abs(a-b)<1e-7,tostring(a).." ~= "..tostring(b)) end
local function noop() end
local function env(t) return setmetatable(t,{__index=_G}) end
local function src(p,e) assert(loadfile(p,"t",e))() end
do
 local h,writeMode=100,"noop"
 local e=env({g_terrainNode=1,g_server={},g_currentMission={missionDynamicInfo={isMultiplayer=false}},
 RealisticMudDeformation={clamp=function(v,l,u)return math.max(l,math.min(u,v))end,heightmapCarveMode=3,topographyPooling=true}})
 e.getTerrainHeightmapUnitSize=function()return 2 end
 e.getTerrainHeightAtWorldPos=function(_,x,_,z)if x==0 and z==0 then return h else return 100 end end
 e.setTerrainHeightAtWorldPos=function(_,x,_,z,target) if x==0 and z==0 and writeMode=="write" then h=target end end
 src("alive-new/scripts/MudTerrainSystem.lua",e)
 local m=e.MudTerrainSystem
 m.isWorldPosFieldSafe=function(_,x,z)return x==0 and z==0 end
 m:carveHeightmapAtWheel(0,0,.3,.14)
 near(h,100);near(m.carvedVertices[0].delta,0)
 print("PASS Alive: silent setter no longer accumulates imaginary depth")
 writeMode="write"
 m:carveHeightmapAtWheel(0,0,.3,.14)
 assert(h<100);near(m.carvedVertices[0].lastH,h)
 h=99.6
 m:restoreAllCarvedTerrainAndWear()
 near(h,99.6);eq(m.carvedVertices[0],nil);eq(m.editedVertices[0],true)
 print("PASS Alive: later height edit preserved during restore")
 h=100;near(m:getValleyPooling(0,0),0);h=99;near(m:getValleyPooling(0,0),0)
 print("PASS Alive limitation reproduced: cached pooling stale")
end
do
 local e=env({Logging={info=noop},ManualCoupling={settings={enabled=true},tr=function(x)return x end},
 Class=function(t)return {__index=t}end,Event={new=function(mt)return setmetatable({},mt)end},InitEventClass=noop})
 src("mc-new/scripts/MCConnectionState.lua",e)
 local m=e.MCConnectionState;local impl,hose={},{}
 local state={hydRequired=true,hydHoses={hose}}
 m.getOrCreateState=function()return state end;m.findFreeTargetsForHose=function()return {}end;m.propagateElectricLights=noop
 local ok,target=m.connectSingleHose({},impl,hose,nil)
 eq(ok,true);eq(target,nil);eq(state.hydConnected,true);eq(hose.connectedObject,nil)
 print("PASS MC limitation reproduced: no free port still reports connected")
 src("mc-new/scripts/MCMultiplayer.lua",e)
 local t1,t2,hose2={},{},{}
 local tractor={spec_connectionHoses={targetNodes={t1,t2}}}
 state.attacherVehicle=tractor;state.hydHoses={hose,hose2};state.hydConnected=false;state.hoseTargets={[hose]=t1}
 m.states[impl]=state
 local mp=e.MCMultiplayer
 local snap=mp.getSnapshot(impl,state,"hydraulic")
 eq(#snap.flags,2);eq(snap.flags[1],true);eq(snap.flags[2],false);eq(snap.targets[1],1)
 m.isVehicleValid=function()return true end;m.getAttachedImplementDesc=function()return {}end
 local found=false
 for _,entry in ipairs(e.MCSyncAllStatesEvent.new().entries) do
   if entry.impl==impl then found=true;eq(entry.snapshots[2].flags[1],true);eq(entry.snapshots[2].flags[2],false) end
 end
 assert(found)
 print("PASS MC: partial per-hose and target indices represented in join snapshot")
 m.isVehicleValid=function()return true end;m.getAttachedImplementDesc=function()return {}end
 local calls=0
 e.MCHoseAnimator={finishForImplement=noop,startConnectSingleHose=function()calls=calls+1 end,startDisconnectSingleHose=function()calls=calls+1 end}
 mp.applySnapshot(tractor,impl,"hydraulic",{connected=false,flags={true,false},targets={2,0}})
 eq(calls,0);eq(state.hoseTargets[hose],t1)
 print("PASS MC limitation reproduced: already-on hose not moved to requested socket")
 local applied=0;m.isLoadingMission=false;mp.applySnapshot=function()applied=applied+1 end
 e.MCSyncAllStatesEvent.run({entries={{veh=tractor,impl=impl,snapshots={}}}},{getIsServer=function()return false end})
 eq(applied,6)
 print("PASS MC limitation reproduced: join event accepts client-originated invocation")
end
do
 local e=env({})
 src("gercek-new/scripts/WeightTirePressure.lua",e)
 local p={radius=1,radiusOriginal=1}
 local v={isServer=true,spec_wheels={wheels={{physics=p}}}}
 local w=e.WeightTirePressure
 w.updateVehicle(v,550,5,10,0,5,1)
 assert(p.radius<.95)
 w.updateVehicle(v,16,5,5,0,0,0)
 local residual=p.radius
 assert(residual<.99)
 for _=1,120 do w.updateVehicle(v,16,5,5,0,0,0)end
 near(p.radius,residual)
 print("PASS Real Strain defect reproduced: unload restores only one step then stops")
end
do
 local e=env({addModEventListener=noop,g_currentMission={getEffectiveTimeScale=function()return 1 end}})
 src("gercek-new/scripts/MoistureManager.lua",e)
 local m=e.MoistureManager
 m.getWetness=function()return .8,0 end
 m.fields[1]={m=.2,h=1,bias=0}
 m.updateInner(7200000)
 near(m.fields[1].m,.8+(.2-.8)*math.exp(-1))
 local one=m.fields[1].m;m.fields[1].m=.2
 for _=1,10 do m.updateInner(720000)end
 near(m.fields[1].m,one)
 print("PASS Real Strain: exponential moisture approach independent of step for fixed inputs")
end
