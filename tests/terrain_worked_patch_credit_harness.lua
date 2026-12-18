dofile("scripts/terrain/TerrainGeometryJournal.lua")
dofile("scripts/terrain/TerrainPassTracker.lua")
dofile("scripts/terrain/TerrainWorkedPatchShadow.lua")
local J=RealismExtensionsTerrainGeometryJournal
local T=RealismExtensionsTerrainPassTracker
local W=RealismExtensionsTerrainWorkedPatchShadow
local q=1/256
local y=140-q
local j=J.new(999,{unitM=1,sample=function()return y end})
local o={owned=true,x=0,z=0,preREHeightM=140,observedHeightM=y}
j.observations["0:0"]=o
local rootX=0
getWorldTranslation=function()return rootX,0,0 end
local v={rootNode=1}
local op={vehicle=v,rootVehicle=v,operationKind="CULTIVATOR",
    physicallyWorking=true,processedArea=1,changedArea=0,speedKph=5,
    toolProfile={id="CULTIVATOR",surfaceRegrade01=0.70},
    geometry={xs=-0.5,zs=-0.5,ux=1,uz=0,vx=0,vz=1}}
local function work(ms,x)
    op.nowMs=ms;rootX=x;op.physicallyWorking=true
    local id=T.observe(op)
    assert(W.observe(op,id,j))
end
local function finish(ms)
    op.nowMs=ms;op.physicallyWorking=false
    T.observe(op)
end
local function pass(ms)
    work(ms,0)
    work(ms+300,0.5)
    work(ms+600,1)
    finish(ms+650)
end
work(1000,0)
for i=1,50 do work(1000,0) end
assert(W.previewCredit(j,"0:0",q)==nil)
work(1300,0.5);work(1600,1);finish(1650)
local p=assert(W.previewCredit(j,"0:0",q))
assert(p.passes==1 and p.nominalWholeSteps==0)
assert(math.abs(p.creditM-0.7*q)<1e-12)
pass(2000)
p=assert(W.previewCredit(j,"0:0",q))
assert(p.passes==2 and p.nominalWholeSteps==1 and p.creditM==q)
assert(y==140-q and o.owned and j.pendingCount==0 and not p.authorizesMainWrite)
-- Fake pass caused by repeatedly stopping in place cannot credit.
work(3000,0);work(3600,0);finish(3700)
assert(W.previewCredit(j,"0:0",q).passes==2)
-- Clock rewind or teleport is not a legitimate completed pass.
work(4000,0);work(4300,50);work(4600,51);finish(4700)
assert(W.previewCredit(j,"0:0",q).passes==2)
work(5000,0);work(5300,0.5);work(5600,1);work(4900,0);finish(4901)
assert(W.previewCredit(j,"0:0",q).passes==2)
-- Reference drift invalidates old credit. No actual physical write.
y=y-0.001
assert(W.previewCredit(j,"0:0",q)==nil)
work(6000,0);finish(6700)
y=140-q
assert(W.previewCredit(j,"0:0",q)==nil)
-- Float readback slightly below nominal q: a separate diagnostic flag,
-- not a nominal whole step or a setter authorization.
o.observedHeightM=140-(q-0.00000006);y=o.observedHeightM
pass(8000);pass(9000)
p=assert(W.previewCredit(j,"0:0",q))
assert(p.nominalWholeSteps==0 and p.terminalMeasuredCandidate)
assert(p.creditM==p.depthM and not p.authorizesMainWrite)
W.reset();T.reset()
assert(W.previewCredit(j,"0:0",q)==nil)
print("terrain_worked_patch_credit_harness: OK")
