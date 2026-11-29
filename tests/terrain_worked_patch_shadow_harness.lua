dofile("scripts/terrain/TerrainGeometryJournal.lua")
dofile("scripts/terrain/TillageRecoveryProfiles.lua")
dofile("scripts/terrain/TerrainWorkedPatchShadow.lua")
local J=RealismExtensionsTerrainGeometryJournal
local W=RealismExtensionsTerrainWorkedPatchShadow
local P=RealismExtensionsTillageRecoveryProfiles
local y=100
local j=J.new(999,{unitM=1,sample=function()return y end})
j.observations["0:0"]={owned=true,x=0,z=0,preREHeightM=100.04,observedHeightM=100}
local vehicle={}
local op={vehicle=vehicle,physicallyWorking=true,processedArea=1,
    changedArea=1,speedKph=5,operationKind="CULTIVATOR",
    toolProfile=P.get("CULTIVATOR")}
local function observe(xs,zs,ux,uz,vx,vz,id)
    op.geometry={xs=xs,zs=zs,ux=ux,uz=uz,vx=vx,vz=vz}
    return assert(W.observe(op,id or 1,j))
end
local a=observe(-0.5,-0.5,1,0,0,0.5)
assert(#a==1 and a[1].coverage01==0.5)
assert(not a[1].broadResearchCandidate and not a[1].authorizesMainWrite)
assert(math.abs(a[1].estimatedGainM-0.014)<1e-9)
for i=1,100 do assert(#observe(-0.5,-0.5,1,0,0,0.5)==0) end
op.changedArea=0 -- genuine repeated processed pass still counts new area
a=observe(-0.5,0,1,0,0,0.5)
assert(#a==1 and a[1].coverage01==1 and a[1].broadResearchCandidate)
assert(math.abs(a[1].estimatedGainM-0.028)<1e-9)
assert(W.stats.newSamples==64 and W.stats.coverageReady==1)
assert(math.abs(W.stats.estimatedGainSumM-0.028)<1e-9)
assert(j.observations["0:0"].owned and y==100 and j.pendingCount==0)
-- Rotated and reverse orientation; sample union never exceeds one.
a=observe(0,-0.7,0.7,0.7,-0.7,0.7,2)
assert(#a==1 and a[1].coverage01>0.75 and a[1].coverage01<=1)
assert(#observe(0,0.7,-0.7,-0.7,0.7,-0.7,2)==0)
-- A new tool pass uses the actual surface profile, not working depth.
op.toolProfile=P.get("SUBSOILER")
a=observe(-0.5,-0.5,1,0,0,1,3)
assert(math.abs(a[1].estimatedGainM-0.014)<1e-9)
-- Drift invalidates same pass, including if later height returns.
y=99.99
assert(#observe(-0.5,-0.5,1,0,0,1,3)==0)
y=100
assert(#observe(-0.5,-0.5,1,0,0,1,3)==0)
j.recoveryFences["0:0"]={trusted=true,accounted=true}
assert(#observe(-0.5,-0.5,1,0,0,1,4)==0)
j.recoveryFences={}
j.observations["0:0"].owned=false
assert(#observe(-0.5,-0.5,1,0,0,1,5)==0)
j.observations["0:0"].owned=true
op.geometry={xs=0,zs=0,ux=1000,uz=0,vx=0,vz=1000}
assert(select(2,W.observe(op,6,j))=="WORK_BBOX_LIMIT")
op.physicallyWorking=false
assert(W.observe(op,6,j)==nil)
assert(W.summary():find("NO_WRITE",1,true))
print("terrain_worked_patch_shadow_harness: OK")
