dofile("scripts/terrain/TerrainGeometryJournal.lua")
dofile("scripts/terrain/TerrainQuantizedHeightBudget.lua")
dofile("scripts/terrain/TerrainAbsoluteRecoveryCandidate.lua")
dofile("scripts/terrain/TerrainWorkedPatchShadow.lua")
dofile("scripts/terrain/TerrainWorkedRecoveryPlanner.lua")
dofile("scripts/terrain/TerrainWorkedRecoveryExecutor.lua")
local J=RealismExtensionsTerrainGeometryJournal
local B=RealismExtensionsTerrainQuantizedHeightBudget
local W=RealismExtensionsTerrainWorkedPatchShadow
local E=RealismExtensionsTerrainWorkedRecoveryExecutor
local q=1/256
local heights,calls,j,b,options,allow,behavior
local function key(x,z)return tostring(x)..":"..tostring(z) end
local function height(x,z)return heights[key(x,z)] or 140 end
local function fixture(limit)
    heights={};calls=0;allow=true;behavior=nil
    W.reset()
    j=J.new(999,{unitM=1,sample=height})
    b=assert(B.new({quantumM=q}))
    W.creditJournal=j
    for x=0,1 do
        local k=key(x,0)
        local depth=(2-x)*q
        heights[k]=140-depth
        local owner={owned=true,x=x,z=0,preREHeightM=140,observedHeightM=heights[k]}
        j.observations[k]=owner;j.observationCount=j.observationCount+1
        assert(b:seedOwnedTarget(k,depth))
        W.credits[k]={owner=owner,originalY=140,beforeY=heights[k],
            depthM=depth,creditM=depth,passes=2}
    end
    options={journal=j,budget=b,quantumM=q,ix=0,iz=0,radius=1,
        gradient=0.02,maxCalls=limit,explicitResearchPermission=true,
        disposableSaveConfirmed=true,privateLedgerConfirmed=true,
        verifyExclusive=function()return allow end,
        writeHeight=function(x,z,target)
            calls=calls+1
            if behavior=="throw" then error("simulated native exception") end
            if behavior=="none" then return end
            heights[key(x,z)]=math.floor(target/q+0.5)*q
            if behavior=="far" then heights["-3:-3"]=140+q end
            if behavior=="stop" then allow=false end
        end}
    return assert(E.new(options))
end
local e=fixture(3)
local out=assert(e:run())
assert(out.state=="VERIFIED_PREFIX",tostring(out.reason))
assert(out.calls==3 and out.verified==3 and out.actualRaiseSumM==3*q)
assert(out.receipts[1].key=="0:0" and out.receipts[2].key=="0:0")
assert(out.receipts[3].key=="1:0")
assert(out.credits["0:0"].remainingM==0 and out.credits["1:0"].remainingM==0)
assert(height(0,0)==140 and height(1,0)==140)
assert(j.observationCount==0 and j.pendingCount==0)
assert(j.recoveryFences["0:0"].accounted and b.entries["0:0"].recoveryEpochPending)
assert(W.credits["0:0"].creditM==2*q) -- original observer never mutated
assert(W.previewCredit(j,"0:0",q)==nil) -- old credit cannot be reused
assert(e:run()==nil and calls==3)
e=fixture(1)
out=assert(e:run())
assert(out.state=="VERIFIED_PREFIX" and out.verified==1 and out.calls==1)
assert(out.credits["0:0"].remainingM==q and b.entries["0:0"].committedM==q)
assert(j.recoveryFences["0:0"].accounted and not j.recoveryFences["0:0"].completed)
assert(assert(E.new(options)):run().state=="REFUSED" and calls==1)
e=fixture(3)
b.entries["1:0"].committedM=0
assert(e:run().state=="REFUSED" and calls==0)
e=fixture(3)
allow=false
assert(e:run().state=="REFUSED" and calls==0)
for _,mode in ipairs({"throw","none","far","stop"}) do
    e=fixture(3);behavior=mode
    out=assert(e:run())
    assert(out.state=="FAILED" and out.calls==1 and out.verified==0,mode..":"..tostring(out.reason))
    assert(b.quarantined and j.quarantined and e:run()==nil)
end
e=fixture(3)
RealismExtensionsTerrainRuntime={geometryJournal=j}
assert(E.new(options)==nil)
RealismExtensionsTerrainRuntime=nil
options.privateLedgerConfirmed=false
assert(E.new(options)==nil)
print("terrain_worked_recovery_executor_harness: OK")
