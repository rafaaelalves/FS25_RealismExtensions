dofile("scripts/terrain/TerrainMainFootprintGate.lua")
dofile("scripts/terrain/TerrainAbsoluteHeightPlanner.lua")
dofile("scripts/terrain/TerrainMainHeightLatticeProbe.lua")
dofile("scripts/terrain/TerrainRegionalPreflight.lua")
dofile("scripts/terrain/TerrainGeometryJournal.lua")
dofile("scripts/terrain/TerrainQuantizedHeightBudget.lua")
dofile("scripts/terrain/TerrainAbsoluteVertexCandidate.lua")
dofile("scripts/terrain/TerrainMainSettledSequence.lua")
dofile("scripts/terrain/TerrainRegionalPilot.lua")
local P=RealismExtensionsTerrainRegionalPilot
local J=RealismExtensionsTerrainGeometryJournal
local q=255/65535
local measured=0.0038909912109375
local function fixture()
    local planner=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    local wide={available=true,supportWidthM=2,footprintLengthM=2,dirX=1,dirZ=0,pathContinuity=true}
    for x=-2,2 do for z=-2,2 do
        assert(planner:observe(x..":"..z,x*0.2,z*0.2,0.02,0,nil,wide))
    end end
    local heights,rays={},{}
    local calls=0
    local function k(x,z)return x..":"..z end
    local function original(x,z)return 120+(x+z*3)*q end
    local function y(x,z)return heights[k(x,z)] or original(x,z) end
    local live=J.new(999,{unitM=1,sample=y})
    local ctx={mapId="map-test",terrain=999,nowMs=0,server=true,shadow=true,
        writerIdle=true,trialIdle=true,workIdle=true,observersIntact=function()return true end,
        contactClear=function()return true end}
    local region=planner:regionalReport(live,{})
    local o={planner=planner,liveJournal=live,region=region,
        explicitResearchPermission=true,disposableSaveConfirmed=true,
        calibration={quantumM=q,unitM=1,terrain=999,mapId="map-test",evidenceId="mock-calibration"},
        verifyExclusive=function()return true end,getContext=function()return ctx end,
        writeHeight=function(x,z,target)
            calls=calls+1
            heights[k(x,z)]=original(x,z)+math.floor((target-original(x,z))/measured+0.5)*measured
            return true
        end,
        scanRay=function(x,z,u)
            local r={x=x,z=z,unitM=u,state="OBSERVED",valid=9,points={}}
            for dx=-1,1 do for dz=-1,1 do
                local a,b=x+dx,z+dz
                r.points[#r.points+1]={x=a,z=b,mainY=y(a,b),rayY=rays[k(a,b)] or original(a,b),spanM=0}
            end end
            return r
        end}
    local function sync()for id,v in pairs(heights) do rays[id]=v end end
    return o,ctx,sync,function()return calls end,heights
end
local o,ctx,sync,calls,heights=fixture()
local a,why=P.new(o)
assert(a,why)
local function update(t)ctx.nowMs=t;local ok,reason=a:update(t);assert(ok,reason) end
assert(a.limit==2 and calls()==0)
update(0);assert(calls()==0)
update(16);assert(calls()==1)
update(32);sync()
for _,t in ipairs({48,98,148,164}) do update(t) end
assert(a.settled==1 and calls()==1)
update(180);assert(calls()==1)
update(196);assert(calls()==2);sync()
for _,t in ipairs({212,262,312,328}) do update(t) end
assert(a.state=="READY_FOR_WORK" and a.settled==2 and calls()==2)
assert(a.j.observationCount==1 and o.liveJournal.observationCount==0)
assert(math.abs(a:status().measuredDepthM-2*measured)<1e-10)
assert(a:status().authorizesProductionWrite==false)
o,ctx,sync,calls=fixture();o.disposableSaveConfirmed=false
assert(not P.new(o) and calls()==0)
o,ctx,sync,calls=fixture();o.calibration.mapId="other"
assert(not P.new(o) and calls()==0)
o,ctx,sync,calls=fixture();a=assert(P.new(o))
assert(a:update(0));o.planner:onWorkedArea({xs=-2,zs=-2,ux=4,uz=0,vx=0,vz=4})
ctx.nowMs=16;assert(not a:update(16) and calls()==0 and a.j.quarantined)
o,ctx,sync,calls,heights=fixture();a=assert(P.new(o))
assert(a:update(0));ctx.nowMs=16;assert(a:update(16))
heights["-2:-2"]=119
ctx.nowMs=32;assert(not a:update(32) and calls()==1 and a.j.quarantined)
o,ctx,sync,calls=fixture();a=assert(P.new(o))
assert(a:update(0));ctx.nowMs=16;assert(a:update(16))
ctx.contactClear=function()return false end
ctx.nowMs=32;assert(not a:update(32) and calls()==1)
print("terrain_regional_pilot_harness: OK")

-- Realistic swept wheel contact across three adjacent MAIN supports.
-- Select a connected shape, never drill the first point twice while
-- another funded adjacent vertex has no first step.
local function multiFixture()
    local o,ctx,sync,calls,heights=fixture()
    local planner=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    local wide={available=true,supportWidthM=0.85,footprintLengthM=0.30,
        dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
    for i=-2,12 do
        assert(planner:observe("real:"..i,i*0.2,0,0.03,0,nil,wide))
    end
    o.planner=planner;o.region=planner:regionalReport(o.liveJournal,{})
    o.multiVertex=true
    return o,ctx,sync,calls,heights
end
o,ctx,sync,calls,heights=multiFixture()
a=assert(P.new(o))
assert(#a.selected==3 and a.limit==6)
local n=0
for t=0,5000,16 do
    ctx.nowMs=t
    local ok,why=a:update(t);assert(ok,why)
    sync()
    if calls()>n then
        n=calls()
        if n<=3 then
            for _,p in ipairs(a.selected) do assert(p.calls<=1) end
        end
    end
    if a.state=="READY_FOR_WORK" then break end
end
assert(a.state=="READY_FOR_WORK" and calls()==6 and a.settled==6)
assert(a.j.observationCount==3 and o.liveJournal.observationCount==0)
for _,p in ipairs(a.selected) do
    assert(p.settled==2 and a.j.observations[p.key].paidSteps==2)
    assert(p.original-p.y==2*measured)
end
o,ctx,sync,calls=fixture();o.multiVertex=true
assert(not P.new(o) and calls()==0)
o,ctx,sync,calls=multiFixture();o.requireTwoSteps=true
assert(not P.new(o) and calls()==0)
o,ctx,sync,calls,heights=multiFixture();a=assert(P.new(o))
assert(a:update(0));ctx.nowMs=16;assert(a:update(16))
heights["4:3"]=100
ctx.nowMs=32;assert(not a:update(32) and calls()==1 and a.j.quarantined)
print("connected real-demand multi-vertex settled pilot: OK")
