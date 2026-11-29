-- Full two-pass continuation in private RAM. No live adapter or setter.
dofile("scripts/terrain/TerrainGeometryJournal.lua")
dofile("scripts/terrain/TerrainQuantizedHeightBudget.lua")
dofile("scripts/terrain/TerrainAbsoluteRecoveryCandidate.lua")
dofile("scripts/terrain/TerrainWorkedPatchShadow.lua")
dofile("scripts/terrain/TerrainWorkedRecoveryPlanner.lua")
dofile("scripts/terrain/TerrainWorkedRecoveryExecutor.lua")
local J=RealismExtensionsTerrainGeometryJournal
local B=RealismExtensionsTerrainQuantizedHeightBudget
local W=RealismExtensionsTerrainWorkedPatchShadow
local P=RealismExtensionsTerrainWorkedRecoveryPlanner
local E=RealismExtensionsTerrainWorkedRecoveryExecutor
local q=1/256
local y,j,b,w,now,calls
local vehicle={rootNode=1}
local pos=0
getWorldTranslation=function()return pos,0,0 end
local op={vehicle=vehicle,rootVehicle=vehicle,operationKind="CULTIVATOR",
    physicallyWorking=true,speedKph=5,processedArea=1,changedArea=0,
    toolProfile={id="DISC",surfaceRegrade01=0.65},
    geometry={xs=-0.5,zs=-0.5,ux=1,uz=0,vx=0,vz=1}}
local function fixture()
    y=140-2*q;now=0;calls=0
    j=J.new(999,{unitM=1,sample=function(x,z)
        return x==0 and z==0 and y or 140 end})
    b=assert(B.new({quantumM=q}))
    w=W.newObserver({privateContinuation=true})
    j.observations["0:0"]={owned=true,x=0,z=0,preREHeightM=140,observedHeightM=y}
    j.observationCount=1
    assert(b:seedOwnedTarget("0:0",2*q))
end
local function pass(id,start,finish,summaryStart)
    for i=0,2 do
        op.nowMs=start+i*300;pos=i*0.5
        assert(w.observe(op,id,j))
    end
    return w.closePass(vehicle,"CULTIVATOR",{passId=id,reason="INACTIVE",
        startedMs=summaryStart or start,lastActiveMs=finish,distanceM=1})
end
local function executor()
    return assert(E.new({journal=j,budget=b,observer=w,quantumM=q,
        ix=0,iz=0,radius=1,gradient=0.02,maxCalls=1,
        explicitResearchPermission=true,disposableSaveConfirmed=true,
        privateLedgerConfirmed=true,verifyExclusive=function()return true end,
        continuationClock=function()return now end,
        writeHeight=function(x,z,target)
            assert(x==0 and z==0);calls=calls+1
            y=math.floor(target/q+0.5)*q
        end}))
end
fixture()
assert(pass(1,1000,1600)==1)
local c=assert(w.previewCredit(j,"0:0",q))
assert(math.abs(c.creditM-1.3*q)<1e-12)
now=2000
local out=assert(executor():run())
assert(out.state=="VERIFIED_PREFIX",out.reason)
assert(out.creditTransferred and out.verified==1 and calls==1 and y==140-q)
assert(w.partialReference(j,"0:0",b))
c=assert(w.previewCredit(j,"0:0",q))
assert(math.abs(c.creditM-0.3*q)<1e-12 and c.depthM==q)
assert(b.entries["0:0"].recoveryEpochPending)
assert(b:requestTarget("0:0",2*q,0.1)==nil)
assert(W.previewCredit(j,"0:0",q)==nil)
assert(w.transferVerifiedPrefix(j,b,out.receipts,now)==false)
-- Old pass whose callback resumes after the boundary cannot earn credit.
assert(pass(2,2100,2700,1900)==0)
assert(pass(3,3000,3600)==1)
c=assert(w.previewCredit(j,"0:0",q))
assert(math.abs(c.creditM-0.95*q)<1e-12 and c.nominalWholeSteps==0)
assert(pass(4,4000,4600)==1)
c=assert(w.previewCredit(j,"0:0",q))
assert(c.creditM==q and c.nominalWholeSteps==1)
now=5000
out=assert(executor():run())
assert(out.state=="VERIFIED_PREFIX",out.reason)
assert(out.creditTransferred and calls==2 and y==140)
assert(w.previewCredit(j,"0:0",q)==nil and w.creditCount==0)
assert(j.recoveryFences["0:0"].completed and j.recoveryFences["0:0"].accounted)
assert(b.entries["0:0"].recoveryEpochPending)
assert(b:requestTarget("0:0",2*q,0.1)==nil)
fixture()
assert(pass(1,1000,1600)==1);now=2000
assert(executor():run().state=="VERIFIED_PREFIX")
j.recoveryFences["0:0"].trusted=false
assert(w.previewCredit(j,"0:0",q)==nil)
assert(not w.partialReference(j,"0:0",b))
assert(executor():run().state=="REFUSED" and calls==1)
fixture()
assert(pass(1,1000,1600)==1);now=2000
assert(executor():run().state=="VERIFIED_PREFIX")
b.entries["0:0"].recoveryEpochPending=false
assert(w.previewCredit(j,"0:0",q)==nil)
assert(executor():run().state=="REFUSED" and calls==1)
-- Refuse invalid boundary clock and non-opted observer BEFORE writes.
fixture()
assert(pass(1,1000,1600)==1);now=1500
assert(executor():run().state=="REFUSED" and calls==0)
now=2000
w=W.newObserver()
assert(pass(1,1000,1600)==1)
assert(executor():run().state=="REFUSED" and calls==0)
print("terrain_worked_recovery_continuation_harness: OK")
