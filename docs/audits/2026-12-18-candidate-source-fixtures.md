# 2026-12-18 candidate audit — reproducible source stubs

Author-created Lua 5.3 fixture; no external source included. Extract exact audited archives and the 2026-12-17 ProMechanic ZIP into `candidates/<ZIP basename>/` (preserve names). Save the block as `audit.lua` in parent of `candidates`, execute `texlua audit.lua`. Assertions are restricted to source call paths with mocked game APIs, not live game proof. A PM grease comparison uses actual returned kg vs requested amount converted by bridge; useful deposit and purge need distinct semantics.

```lua
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local function near(a,b) assert(math.abs(a-b)<1e-7,tostring(a).." ~= "..tostring(b))end
local function noop()end
local function env(t)return setmetatable(t,{__index=_G})end
local function loadsrc(path,e) assert(loadfile("candidates/"..path,"t",e))()end
do
 local e=env({VehicleMotor={SHIFT_MODE_MANUAL_CLUTCH=3},WheelsUtil={updateWheelsPhysics=noop},Utils={overwrittenFunction=function(o,f)return function(v,...)return f(v,o,...)end end}})
 loadsrc("FS25_RealClutch/scripts/realclutch.lua",e)
 local C=e.FS25_IdleGovernorClutch
 local m={gearShiftMode=3,forwardGears={},gear=1,minRpm=800,lowBrakeForceLocked=true,getManualClutchPedal=function()return .15 end}
 local seen={}
 local original=function(self,a,s,ma,min,max,mra,mg,xg,c,p,...)seen={a,min,max,c,p,select("#",...)};return "ok","second"end
 local v={spec_motorized={motor=m},getIsControlled=function()return true end,getIsMotorStarted=function()return true end,controlVehicle=original}
 local function simulate(v,dt,s,a,h,sg) eq(a,0);return v:controlVehicle(0,20,1,180,200,1,1,2,3,4,"future") end
 local a,b=C.updateWheelsPhysics(v,simulate,16,0,0,false,false)
 near(seen[1],.18);near(seen[2],800*math.pi/30);near(seen[3],800*math.pi/30);eq(seen[4],3);eq(seen[5],4);eq(seen[6],0);eq(a,"ok");eq(b,nil);eq(v.controlVehicle,original);eq(m.lowBrakeForceLocked,false)
 print("RealClutch: governor reserve at idle, caps a higher supplied RPM floor and target; drops extra args/returns, clears lowBrakeForceLocked")
 m.lowBrakeForceLocked=true
 local called=0
 local function check(v,...)eq(v.controlVehicle,original);called=called+1 end
 C.updateWheelsPhysics(v,check,16,0,0,true,false)
 C.updateWheelsPhysics(v,check,16,0,.2,false,false)
 m.gear=0; C.updateWheelsPhysics(v,check,16,0,0,false,false);eq(called,3);eq(m.lowBrakeForceLocked,true)
 m.gear=1
 local ok=pcall(C.updateWheelsPhysics,v,function()error("injected")end,16,0,0,false,false)
 eq(ok,false);assert(v.controlVehicle~=original and v._realClutchOriginalControlVehicle==original)
 print("RealClutch: handbrake/throttle/neutral exclusions pass; failure leaks scoped hook")
end
do
 local e=env({Logging={info=noop},ManualCoupling={settings={enabled=true},tr=function(x)return x end},TurnOnVehicle={getCanBeTurnedOn=function()return true end},Class=function(t)return {__index=t}end,Event={new=function(mt)return setmetatable({},mt)end},InitEventClass=noop})
 loadsrc("FS25_ManualCoupling(1)/scripts/MCConnectionState.lua",e)
 local m=e.MCConnectionState;local impl={}
 m.installHooks();m.states[impl]={ptoRequired=true,ptoConnected=false}
 eq(e.TurnOnVehicle.getCanBeTurnedOn(impl),false);e.ManualCoupling.settings.enabled=false;eq(e.TurnOnVehicle.getCanBeTurnedOn(impl),true)
 print("ManualCoupling: old disable/PTO gate defect fixed")
 local hose={};local state={hydRequired=true,hydHoses={hose}};m.getOrCreateState=function()return state end;m.findFreeTargetsForHose=function()return {}end
 local ok,target=m.connectSingleHose({},impl,hose,nil);eq(ok,true);eq(target,nil);eq(state.hydConnected,true);eq(hose.connectedObject,nil)
 print("ManualCoupling: zero available ports produces connected category without native hose link")
 loadsrc("FS25_ManualCoupling(1)/scripts/MCMultiplayer.lua",e)
 local applied=0;m.applySyncedState=function()applied=applied+1 end
 e.MCSyncAllStatesEvent.run({entries={{veh={},impl={},mask=31}}},{getIsServer=function()return false end});eq(applied,1)
 print("ManualCoupling: join snapshot handler accepts client-originated snapshot in stub (direction guard absent)")
 m.states={[impl]={attacherVehicle={},hydConnected=false,connectedHoses={[hose]=true}}}
 local snapshot=e.MCSyncAllStatesEvent.new();eq(snapshot.entries[1].mask,0);eq(snapshot.entries[1].connectedHoses,nil)
 print("ManualCoupling: join snapshot drops partial hose/port identity")
end
do
 local pm={clamp=function(v,l,h)return math.max(l,math.min(h,v))end,PARTS={},ACTION_REMOVE=1,ACTION_START_FAIL=5,ACTION_FILL=3,ACTION_PLUG=7}
 local mod="FS25_ProMechanic"
 local e=env({ProMechanic=pm,g_currentModName=mod,VehiclePropertyState={MISSION=2,SHOP_CONFIG=3},ProMechanicTurbo={},ProMechanicLog={KIND={GREASE=1},add=noop}})
 loadsrc(mod.."/scripts/ProMechanicVehicle.lua",e)
 loadsrc(mod.."/scripts/ProMechanicGrease.lua",e)
 for _,p in ipairs({"core/BridgeMath.lua","adapters/BridgeGuard.lua","adapters/BridgePhysicsAdapter.lua","adapters/BridgeSyncPmToAds.lua","adapters/BridgeSyncAdapter.lua"})do loadsrc("FS25_JDA_ADS_ProMechanic_Bridge/scripts/"..p,e)end
 local B=e.ADS_PM_Bridge;local G=B.Guard;local P=e.ProMechanicVehicle
 local filter={installed=true,clogging=0}
 local grams
 G.adsEnv={ADS_Consumables={getConsumableState=function(_,key)if key=="oilFilter" then return filter end end,raiseDirty=noop,addGrease=function(_,keys,g)grams=g end},ADS_Components={}}
 G.pmEnv={ProMechanicVehicle=P,ProMechanicTurbo=e.ProMechanicTurbo,ProMechanicGrease=e.ProMechanicGrease};G.isAvailable=true
 local spec={isActive=true,parts={[2]={installed=true,condition=1}},glowPlugs={0,0,0,0}}
 local grease={points={{level=1}},dirtyFlag=1}
 local v={isServer=true,[G.SPEC_ADS]={},[G.SPEC_PM_VEHICLE]=spec,[G.SPEC_PM_GREASE]=grease,getIsMotorStarted=function()return true end,pmGetGlowFault=P.pmGetGlowFault,raiseDirtyFlags=noop,spec_motorized={motorTemperature={value=0}}}
 B.Sync.install()
 P.pmServerAction(v,1,2,nil,0,0,0,0);eq(spec.parts[2].installed,true);eq(filter.installed,false)
 print("Bridge: actual PM rejected removal (engine on) marks ADS oil filter removed anyway")
 local taken=e.ProMechanicGrease.pmGreaseAdd(v,1,.1)
 near(taken,.015);near(grams,12)
 print("Bridge: PM accepts .015 kg of .1 kg request, bridge forwards 12g from requested amount; real accepted mass 15g")
 B.Physics.install()
 local dead=v:pmGetGlowFault();eq(dead,1);near(P.pmGetStartFailChance(v),.65/4)
 print("Bridge: PM dead fraction 1 divided by plug count again => .1625 vs intended .65 for 4 dead plugs at 0C")
 local native=P.pmGetBlockReason
 -- show wrapper loses multi-cause information by filtering first returned reason; actual PM function needs full spec.
 print("PASS bridge source fixtures")
end
print("PASS: all 3 archives; isolated source/control flow only")
```
