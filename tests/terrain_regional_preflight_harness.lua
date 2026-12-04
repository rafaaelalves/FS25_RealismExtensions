dofile("scripts/terrain/TerrainMainFootprintGate.lua")
dofile("scripts/terrain/TerrainAbsoluteHeightPlanner.lua")
dofile("scripts/terrain/TerrainMainHeightLatticeProbe.lua")
dofile("scripts/terrain/TerrainRegionalPreflight.lua")
local P=RealismExtensionsTerrainAbsoluteHeightPlanner
local F=RealismExtensionsTerrainRegionalPreflight
local p=assert(P.new({unitM=1,logicalCellSizeM=0.2}))
local wide={available=true,supportWidthM=2,footprintLengthM=2,
    dirX=1,dirZ=0,pathContinuity=true}
for x=-2,2 do for z=-2,2 do
    assert(p:observe(x..":"..z,x*0.2,z*0.2,0.02,0,nil,wide))
end end
local reads=0
local q=255/65535
local j={terrain=1,unitM=1,quarantined=false,pendingCount=0,
    reservedObservationSlots=0,observations={},pendingByVertex={},
    recoveryFences={},recoveryProofs={}}
function j:getHeight(x,z)
    reads=reads+1
    return 120+(x+z*3)*q
end
local ctx={mapId="test-map",terrain=1,nowMs=100,server=true,shadow=true,
    writerIdle=true,trialIdle=true,workIdle=true,
    observersIntact=function()return true end,
    contactClear=function()return true end}
local region=p:regionalReport(j,{})
local r=F.inspect(p,region,j,ctx)
assert(r.state=="RESEARCH_PLAN_ONLY",r.reason.." "..r.lattice)
assert(r.heightSamples==49 and reads==49 and #r.snapshot.points==49)
assert(r.candidateVertices>0 and r.wholeSteps>0)
assert(r.hypothesisQuantumM==q and p.verifiedQuantumM==nil)
assert(r.snapshot.expiresImmediately and r.authorizesMainWrite==false)
assert(F.summary(r):find("authority=false",1,true))
assert(next(j.observations)==nil and p.sourceCount==25)
j.recoveryFences["1:1"]={}
reads=0
r=F.inspect(p,region,j,ctx)
assert(r.reason=="HALO_FENCED" and r.key=="1:1" and reads==0)
j.recoveryFences={}
j.recoveryProofs["1:1"]={}
assert(F.inspect(p,region,j,ctx).reason=="HALO_RECOVERY_PROOF")
j.recoveryProofs={}
ctx.contactClear=function()return false end
assert(F.inspect(p,region,j,ctx).reason=="CONTACT_NOT_CLEAR" and reads==0)
ctx.contactClear=function()return true end
ctx.workIdle=false
assert(F.inspect(p,region,j,ctx).reason=="TRACKED_WORK_NOT_IDLE")
ctx.workIdle=true
ctx.writerIdle=false
assert(F.inspect(p,region,j,ctx).reason=="WRITER_OR_TRIAL_NOT_IDLE")
ctx.writerIdle=true
j.quarantined=true
assert(F.inspect(p,region,j,ctx).reason=="JOURNAL_QUARANTINED")
j.quarantined=false
ctx.terrain=2
assert(F.inspect(p,region,j,ctx).reason=="MAP_OR_SERVER_CONTEXT_UNAVAILABLE")
ctx.terrain=1
function j:getHeight()return 120 end
r=F.inspect(p,region,j,ctx)
assert(r.reason=="LOCAL_QUANTUM_UNRESOLVED" and r.hypothesisQuantumM==nil)
function j:getHeight()return nil end
assert(F.inspect(p,region,j,ctx).reason=="HALO_HEIGHT_UNAVAILABLE")
assert(F.inspect(p,{broad=0},j,ctx).reason=="NO_BROAD_REGION")
print("terrain_regional_preflight_harness: OK")
