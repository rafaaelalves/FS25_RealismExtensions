-- Standalone mock test of a deliberately destructive one-shot diagnostic.
-- Not proof of the real FS25 native setter, map quantization or save sync.
dofile("scripts/terrain/TerrainGeometryJournal.lua")
dofile("scripts/terrain/TerrainAbsolutePersistenceWitness.lua")
-- The witness is written through the ordinary cloned-save callback only
-- after an explicit separate confirmation. Simulate XML in memory.
local witnessFiles={}
local function xmlHandle(path,record)
    return {
        setInt=function(_,k,v)record[k]=v end,
        setFloat=function(_,k,v)record[k]=tonumber(string.format("%.6f",v)) end,
        setString=function(_,k,v)record[k]=v end,
        getInt=function(_,k,d)if record[k]==nil then return d end return record[k] end,
        getFloat=function(_,k,d)if record[k]==nil then return d end return record[k] end,
        getString=function(_,k,d)if record[k]==nil then return d end return record[k] end,
        save=function() witnessFiles[path]=record end,
        delete=function() end
    }
end
XMLFile={
    create=function(_,path) return xmlHandle(path,{}) end,
    load=function(_,path)
        local r=witnessFiles[path]
        if r==nil then return nil end
        return xmlHandle(path,r)
    end
}
fileExists=function(path)return witnessFiles[path]~=nil end
dofile("scripts/terrain/TerrainAbsoluteSetterCalibration.lua")
local J=RealismExtensionsTerrainGeometryJournal
local C=RealismExtensionsTerrainAbsoluteSetterCalibration
local rt
local h={}
local function key(x,z) return tostring(x)..":"..tostring(z) end
local function height(x,z) return h[key(x,z)] or 100 end
local journal=J.new(999,{unitM=1,sample=height})
local writer={nativeCausalPending=false,getQueueSize=function()return 0 end}
rt={geometryJournal=journal,writer=writer,nativeDamageQuarantined=false}
RealismExtensionsTerrainRuntime=rt
RealismExtensionsConfig={modules={TerrainPermanentActuator="SHADOW",
    TerrainControlledWriteTrial=true}}
local trial={armed=false,pending=false,reserved=nil,
    isSinglePlayer=function()return g_server~=nil
        and not (g_currentMission.missionInfo or {}).isMultiplayer end}
RealismExtensionsTerrainControlledWriteTrial=trial
RealismExtensionsTerrainGeometryProbe={
    position={x=10.11,z=20.12},
    previous={x=10.11,z=20.12,label="beforeAbsolute"}
}
local mark=RealismExtensionsTerrainGeometryProbe
RealismExtensionsTerrainNativeQueueProbe={
    owner={},pollIntegrity=function()return true end
}
RealismExtensionsTerrainNativeSpatialProbe={
    owner={},checkIntegrity=function()return true end
}
g_server={}
g_currentMission={time=10000,missionInfo={isMultiplayer=false,
    isValid=true,mapId="SaoCarlos",savegameDirectory="/copy"}}
local blocked=false
RealismExtensionsLoadedContactRegistry={
    overlapsCircle=function(x,z,radius,clock)
        assert(x==10 and z==20 and radius>1.5 and clock==10000)
        return blocked
    end
}
local calls=0
setTerrainHeightAtWorldPos=function(terrain,x,y,z,target)
    calls=calls+1
    assert(terrain==999 and x==10 and y==0 and z==20)
    h[key(x,z)]=target
end
local witnessPath=RealismExtensionsTerrainAbsolutePersistenceWitness.path(
    g_currentMission.missionInfo)
assert(select(1,C.armPersistence("COPY"))==false)
assert(witnessFiles[witnessPath]==nil)
local ok=select(1,C.inspect())
assert(ok and calls==0 and C.used==false and journal.pendingCount==0)
mark.previous.label="beforeCal"
assert(select(1,C.inspect())==false)
assert(select(1,C.run())==false)
assert(calls==0)
mark.previous.label="beforeAbsolute"
blocked=true
assert(select(1,C.run())==false and calls==0)
assert(C.used==false)
blocked=false
g_currentMission.missionInfo.isMultiplayer=true
assert(select(1,C.run())==false and calls==0)
g_currentMission.missionInfo.isMultiplayer=false
journal.observations["10:20"]={
    x=10,z=20,preREHeightM=100,observedHeightM=100,owned=false
}
assert(select(1,C.run())==false and calls==0)
journal.observations["10:20"]=nil
assert(select(1,C.run())==true)
assert(calls==1 and C.used==true and rt.nativeDamageQuarantined==true)
assert(journal.pendingCount==0)
assert(journal.observations["10:20"]==nil)
assert(math.abs(height(10,20)-99.9985)<1e-9)
assert(C.pendingWitness~=nil and C.persistRequested==false)
assert(witnessFiles[witnessPath]==nil)
assert(select(1,C.verifyReload())==false) -- no witness saved
assert(select(1,C.armPersistence("wrong"))==false)
assert(witnessFiles[witnessPath]==nil)
-- The folder name alone does not prove this is the same save-session owner.
local genuineInfo=g_currentMission.missionInfo
g_currentMission.missionInfo={
    isMultiplayer=false,isValid=true,mapId="SaoCarlos",
    savegameDirectory="/copy"
}
assert(select(1,C.armPersistence("COPY"))==false)
g_currentMission.missionInfo=genuineInfo
assert(select(1,C.armPersistence("COPY"))==true)
assert(C.persistRequested==true)
assert(select(1,C.saveWitness(g_currentMission.missionInfo))==true)
assert(C.persistRequested==false and witnessFiles[witnessPath]~=nil)
assert(C.witnessSaveAttempted==true)
assert(select(1,C.armPersistence("COPY"))==false)
assert(select(1,C.saveWitness(g_currentMission.missionInfo))==false)
-- A sidecar that was saved *in this session* must NOT be misreported as
-- a successful reload (the old code accepted it as an immediate match).
local inMemoryMatch,inMemoryStatus=C.verifyReload()
assert(inMemoryMatch==false and inMemoryStatus=="RELOAD_NOT_YET_OBSERVED")
local originalMission=g_currentMission
local originalJournal=rt.geometryJournal
-- Emulate a fresh mission and fresh native journal reading persisted MAIN
-- coordinates. This mock does NOT itself prove GIANTS save persistence.
g_currentMission={time=20000,missionInfo={
    isMultiplayer=false,isValid=true,
    mapId="SaoCarlos",savegameDirectory="/copy"}}
rt.geometryJournal=J.new(999,{unitM=1,sample=height})
local matches,status,details=C.verifyReload()
assert(matches==true and status=="MAIN_HEIGHT_MATCHES_SAVED_WITNESS")
assert(details.matchedVertices==9 and details.provesReloadOccurred==false)
-- One different neighboring height after save must invalidate the witness,
-- but must not trigger a native reset/repair action.
h[key(11,21)]=100.02
assert(select(1,C.verifyReload())==false)
h[key(11,21)]=nil
g_currentMission=originalMission
rt.geometryJournal=originalJournal
assert(select(1,C.run())==false and calls==1)

-- Explicit GIANTS setter errors consume the one shot, release locks and
-- quarantine the session. No auto-retry can follow the exception.
C.used=false
rt.nativeDamageQuarantined=false
setTerrainHeightAtWorldPos=function()
    calls=calls+1
    error("native research setter simulated failure")
end
assert(select(1,C.run())==true)
assert(C.used and rt.nativeDamageQuarantined and calls==2)
assert(C.pendingWitness==nil and C.persistRequested==false)
assert(select(1,C.armPersistence("COPY"))==false)
assert(journal.pendingCount==0)
assert(select(1,C.run())==false and calls==2)
-- Reversible test uses the actual lower and upper candidates, a single
-- local budget and a private journal. No live ownership is acquired.
dofile("scripts/terrain/TerrainQuantizedHeightBudget.lua")
dofile("scripts/terrain/TerrainAbsoluteVertexCandidate.lua")
dofile("scripts/terrain/TerrainAbsoluteRecoveryCandidate.lua")
local q=255/65535
local base=q*36000
local mode="FLOOR"
local function resetRoundtrip()
    C.used=false
    C.pendingWitness=nil
    rt.nativeDamageQuarantined=false
    rt.geometryJournal=J.new(999,{unitM=1,sample=function(x,z)
        return h[key(x,z)] or base end})
    h={}
    calls=0
    blocked=false
    setTerrainHeightAtWorldPos=function(_,x,_,z,target)
        calls=calls+1
        h[key(x,z)]=math.floor(target/q+(mode=="NEAREST" and 0.5 or 0))*q
    end
end
for _,quantizer in ipairs({"FLOOR","NEAREST"}) do
    mode=quantizer
    resetRoundtrip()
    assert(not C.runRoundTrip(q,"NO") and calls==0)
    assert(C.runRoundTrip(q,"COPY") and calls==2)
    assert(math.abs(h["10:20"]-base)<1e-8)
    assert(rt.geometryJournal.observationCount==0)
    assert(rt.geometryJournal.recoveryFenceCount==0)
    assert(rt.nativeDamageQuarantined and C.pendingWitness==nil)
    assert(not C.runRoundTrip(q,"COPY") and calls==2)
end
resetRoundtrip()
setTerrainHeightAtWorldPos=function() calls=calls+1 end
assert(not C.runRoundTrip(q,"COPY") and calls==1)
assert(rt.geometryJournal.quarantined and C.pendingWitness==nil)
resetRoundtrip()
setTerrainHeightAtWorldPos=function(_,x,_,z,target)
    calls=calls+1
    h[key(x,z)]=math.floor(target/q+0.5)*q
    blocked=true -- new loaded contact before the UP phase
end
assert(not C.runRoundTrip(q,"COPY") and calls==1)
assert(rt.geometryJournal.quarantined)
resetRoundtrip()
rt.geometryJournal.observations["10:20"]={owned=true,x=10,z=20,
    observedHeightM=base,preREHeightM=base+q}
assert(not C.runRoundTrip(q,"COPY") and calls==0)
-- Separate saved DOWN and UP states: the final restored height must
-- be distinguished from the previously observed saved depression.
resetRoundtrip()
witnessFiles[witnessPath]=nil
assert(C.runRoundTrip(q,"COPY","RECOVERY_DOWN") and calls==1)
assert(C.pendingWitness.stage=="RECOVERY_DOWN")
assert(C.armPersistence("COPY"))
assert(C.saveWitness(g_currentMission.missionInfo))
assert(not C.verifyReload())
assert(not C.runRoundTrip(q,"COPY","RECOVERY_UP") and calls==1)
-- Fresh session, same persisted native height and strict saved receipt.
local savedHeight=h["10:20"]
g_currentMission={time=10000,missionInfo={isMultiplayer=false,
    isValid=true,mapId="SaoCarlos",savegameDirectory="/copy"}}
resetRoundtrip()
h["10:20"]=savedHeight
assert(C.verifyReload())
assert(C.runRoundTrip(q,"COPY","RECOVERY_UP") and calls==1)
assert(C.pendingWitness.stage=="RECOVERY_UP")
assert(math.abs(h["10:20"]-base)<1e-8)
assert(rt.geometryJournal.observationCount==0)
assert(C.armPersistence("COPY"))
assert(C.saveWitness(g_currentMission.missionInfo))
assert(not C.verifyReload())
g_currentMission={time=10000,missionInfo={isMultiplayer=false,
    isValid=true,mapId="SaoCarlos",savegameDirectory="/copy"}}
resetRoundtrip()
assert(C.verifyReload())
h["10:20"]=savedHeight -- stale DOWN disk height MUST fail UP verification
assert(not C.verifyReload())
assert(not C.runRoundTrip(q,"COPY","RECOVERY_UP") and calls==0)
-- FS25 save callback mutates the live mission-info directory to the
-- sibling tempsavegame before promotion. Preserve the same mission,
-- same live owner, same map; reject other slots, parents and mismatches.
local finalDir="C:/profile/savegame2"
local stageDir="C:/profile/tempsavegame"
local W=RealismExtensionsTerrainAbsolutePersistenceWitness
local function stagedFixture()
    -- Each independent scenario starts from a fresh disposable backup.
    -- Do not carry the promoted DOWN witness from the prior scenario.
    witnessFiles[W.path({savegameDirectory=finalDir})]=nil
    witnessFiles[W.path({savegameDirectory=stageDir})]=nil
    witnessFiles[W.path({savegameDirectory=stageDir.."/"})]=nil
    g_currentMission={time=10000,missionInfo={isMultiplayer=false,
        isValid=true,mapId="SaoCarlos",savegameDirectory=finalDir}}
    resetRoundtrip()
    assert(C.runRoundTrip(q,"COPY","RECOVERY_DOWN") and calls==1)
    assert(C.armPersistence("COPY"))
end
stagedFixture()
local originalInfo=g_currentMission.missionInfo
originalInfo.savegameDirectory=stageDir.."/"
local stageInfo={isValid=true,mapId="SaoCarlos",savegameDirectory=stageDir.."/"}
local rays=0
RealismExtensionsTerrainWheelCollisionProbe={consoleMainRay=function(label,x,z)
    assert(label=="beforeSaveDown" and x==10 and z==20)
    rays=rays+1
    return true
end}
assert(C.saveWitness(stageInfo) and rays==1)
assert(witnessFiles[W.path(stageInfo)])
assert(not witnessFiles[W.path({savegameDirectory=finalDir})])
assert(not C.saveWitness(stageInfo) and rays==1)
-- Emulate engine promotion, then load the exact saved stage.
local promoted=witnessFiles[W.path(stageInfo)]
witnessFiles[W.path({savegameDirectory=finalDir})]=promoted
local stageY=h["10:20"]
g_currentMission={time=10000,missionInfo={isMultiplayer=false,
    isValid=true,mapId="SaoCarlos",savegameDirectory=finalDir}}
resetRoundtrip()
h["10:20"]=stageY
assert(C.verifyReload())
assert(C.runRoundTrip(q,"COPY","RECOVERY_UP") and calls==1)
assert(C.armPersistence("COPY"))
RealismExtensionsTerrainWheelCollisionProbe.consoleMainRay=function(label,x,z)
    assert(label=="beforeSaveUp" and x==10 and z==20)
    rays=rays+1
    return false -- optional evidence must not block valid witness
end
g_currentMission.missionInfo.savegameDirectory=stageDir.."/"
assert(C.saveWitness(stageInfo) and rays==2)
RealismExtensionsTerrainWheelCollisionProbe=nil
for _,bad in ipairs({"C:/profile/savegame3","D:/foreign/tempsavegame",
    "C:/profile/savegameBackup/tempsavegame","C:/profile/../profile/tempsavegame"}) do
    stagedFixture()
    g_currentMission.missionInfo.savegameDirectory=bad
    assert(not C.saveWitness({isValid=true,mapId="SaoCarlos",savegameDirectory=bad}))
    assert(C.witnessSaveAttempted and not C.persistRequested)
end
stagedFixture()
-- A callback cannot name a staging destination while the live owner
-- still names the original slot.
assert(not C.saveWitness(stageInfo))
stagedFixture()
g_currentMission.missionInfo={isValid=true,mapId="SaoCarlos",savegameDirectory=stageDir}
assert(not C.saveWitness(g_currentMission.missionInfo))
g_currentMission={time=10000,missionInfo={isMultiplayer=false,
    isValid=true,mapId="SaoCarlos",savegameDirectory="/copy"}}
resetRoundtrip()
-- Full adapter guard + same executor, binary lattice isolates ordering.
dofile("scripts/terrain/TerrainAbsoluteHeightPlanner.lua")
dofile("scripts/terrain/TerrainMainPatchReconciliation.lua")
dofile("scripts/terrain/TerrainMainPatchExecutor.lua")
local pq=1/256
local function resetPatch()
    resetRoundtrip()
    rt.geometryJournal=J.new(999,{unitM=1,sample=function(x,z)
        return h[key(x,z)] or 140 end})
    setTerrainHeightAtWorldPos=function(_,x,_,z,target)
        calls=calls+1
        h[key(x,z)]=math.floor(target/pq+0.5)*pq
    end
end
resetPatch()
assert(not C.runPatchRoundTrip(pq,"NO") and calls==0)
assert(C.runPatchRoundTrip(pq,"COPY") and calls==4)
assert(h["10:20"]==140 and h["11:20"]==140)
assert(C.used and rt.nativeDamageQuarantined and C.pendingWitness==nil)
assert(rt.geometryJournal.observationCount==0)
assert(not C.runPatchRoundTrip(pq,"COPY") and calls==4)
assert(not C.armPersistence("COPY"))
resetPatch()
local oldContact=RealismExtensionsLoadedContactRegistry.overlapsCircle
RealismExtensionsLoadedContactRegistry.overlapsCircle=function(x,z,radius,clock)
    return radius>3
end
assert(not C.runPatchRoundTrip(pq,"COPY") and calls==0)
RealismExtensionsLoadedContactRegistry.overlapsCircle=oldContact
resetPatch()
setTerrainHeightAtWorldPos=function(_,x,_,z,target)
    calls=calls+1
    h[key(x,z)]=math.floor(target/pq+0.5)*pq
    h["8:18"]=140-pq
end
assert(not C.runPatchRoundTrip(pq,"COPY") and calls==1)
assert(rt.geometryJournal.quarantined and rt.nativeDamageQuarantined)
-- Asynchronous adapter uses the same real candidate chain. A save,
-- changed queue or new contact cannot authorize a second write.
dofile("scripts/terrain/TerrainMainSettledSequence.lua")
dofile("scripts/terrain/TerrainMainSettledPatch.lua")
local rayHeights={}
local function setupSettled()
    C.resetSettledPatch()
    resetPatch()
    g_currentMission.time=10000;g_currentMission.terrainRootNode=999
    RealismExtensionsTerrainNativeQueueProbe.stats={submissions=0}
    RealismExtensionsTerrainNativeSpatialProbe.stats={directSubmissions=0,queueSubmissions=0}
    RealismExtensionsLoadedContactRegistry.overlapsCircle=function()return blocked end
    rayHeights={}
    RealismExtensionsTerrainWheelCollisionProbe={scanMainRay=function(m,x,z,u)
        assert(m==g_currentMission and u==1)
        local r={x=x,z=z,unitM=u,valid=9,state="OBSERVED",points={}}
        for dx=-1,1 do for dz=-1,1 do
            local a,b=x+dx,z+dz
            r.points[#r.points+1]={x=a,z=b,mainY=h[key(a,b)] or 140,
                rayY=rayHeights[key(a,b)] or 140,spanM=0}
        end end
        return r
    end}
end
local function settledTick(ms)
    g_currentMission.time=10000+ms;C.updateSettledPatch()
end
setupSettled()
assert(not C.startSettledPatch(pq,"NO") and calls==0)
assert(C.startSettledPatch(pq,"COPY") and calls==0 and C.used and rt.nativeDamageQuarantined)
assert(not C.armPersistence("COPY"))
settledTick(0);assert(calls==1)
settledTick(16);assert(calls==1)
for step=1,4 do
    for id,y in pairs(h) do rayHeights[id]=y end
    local start=(step-1)*150
    for _,dt in ipairs({32,82,132,140}) do settledTick(start+dt) end
    assert(calls==step)
    if step<4 then settledTick(start+150);assert(calls==step+1) end
end
local _,status=C.settledPatchStatus()
assert(status:find("state=COMPLETE",1,true) and calls==4)
assert(h["10:20"]==140 and h["11:20"]==140 and C.pendingWitness==nil)
assert(not C.startSettledPatch(pq,"COPY") and calls==4)
for _,mode in ipairs({"queue","contact","save","cancel"}) do
    setupSettled()
    assert(C.startSettledPatch(pq,"COPY"))
    settledTick(0);assert(calls==1)
    if mode=="queue" then RealismExtensionsTerrainNativeQueueProbe.stats.submissions=1
    elseif mode=="contact" then blocked=true
    else C.abortSettledPatch(mode) end
    settledTick(32);settledTick(500)
    local _,st=C.settledPatchStatus()
    assert(st:find("state=BLOCKED",1,true) and calls==1 and rt.geometryJournal.quarantined)
end
C.resetSettledPatch()
RealismExtensionsTerrainWheelCollisionProbe=nil
RealismExtensionsLoadedContactRegistry.overlapsCircle=oldContact
g_currentMission.time=10000
-- Integrated private observer, real pass tracker, two DOWN and one UP.
dofile("scripts/terrain/TerrainWorkedPatchShadow.lua")
dofile("scripts/terrain/TerrainWorkedRecoveryPlanner.lua")
dofile("scripts/terrain/TerrainWorkedRecoveryExecutor.lua")
dofile("scripts/terrain/TerrainPassTracker.lua")
local T=RealismExtensionsTerrainPassTracker
local W=RealismExtensionsTerrainWorkedPatchShadow
local function resetWorked()
    resetPatch();C.resetWorkedTrial();T.reset();W.reset()
    g_currentMission.time=10000
    RealismExtensionsConfig.modules.TerrainDeformation=true
    RealismExtensionsConfig.modules.TerrainRecovery=true
    RealismExtensionsConfig.modules.TerrainCausalRecovery=true
    RealismExtensionsTerrainNativeQueueProbe.stats={submissions=0}
    RealismExtensionsTerrainNativeSpatialProbe.stats={directSubmissions=0,queueSubmissions=0}
    RealismExtensionsLoadedContactRegistry.overlapsCircle=function()return blocked end
end
local vehicle={rootNode=1}
local pos=0
getWorldTranslation=function()return pos,0,0 end
local op={vehicle=vehicle,rootVehicle=vehicle,operationKind="CULTIVATOR",
    physicallyWorking=true,speedKph=5,processedArea=1,changedArea=1,
    toolProfile={id="CULTIVATOR",surfaceRegrade01=0.7},
    geometry={xs=9.5,zs=19.5,ux=1,uz=0,vx=0,vz=1}}
local function workPass(start)
    start=start or 10000
    op.physicallyWorking=true
    for i=1,3 do
        g_currentMission.time=start+i*300;op.nowMs=g_currentMission.time;pos=i*0.5
        local id=T.observe(op)
        C.observeWorkedTrial(op,id)
    end
    g_currentMission.time=start+1000;op.nowMs=start+1000;op.physicallyWorking=false
    T.observe(op)
end
resetWorked()
assert(not C.startWorkedTrial(pq,"NO") and calls==0)
assert(C.startWorkedTrial(pq,"COPY") and calls==2)
assert(h["10:20"]==140-2*pq and rt.nativeDamageQuarantined)
assert(not C.applyWorkedTrial("COPY") and calls==2)
assert(not C.armPersistence("COPY"))
workPass()
assert(C.workedStatus())
assert(W.creditCount==0 and rt.geometryJournal.observationCount==0)
blocked=true
assert(not C.applyWorkedTrial("COPY") and calls==2)
blocked=false
assert(C.applyWorkedTrial("COPY") and calls==3)
assert(h["10:20"]==140-pq and rt.geometryJournal.observationCount==0)
assert(not C.applyWorkedTrial("COPY") and calls==3)
assert(not C.armPersistence("COPY"))
resetWorked()
assert(C.startWorkedTrial(pq,"COPY"))
h["7:17"]=140-pq
assert(not C.workedStatus() and calls==2)
assert(not C.applyWorkedTrial("COPY"))
resetWorked()
assert(C.startWorkedTrial(pq,"COPY"))
RealismExtensionsTerrainNativeQueueProbe.stats.submissions=1
assert(not C.workedStatus() and calls==2)
C.resetWorkedTrial()
assert(not C.workedStatus())
-- End-to-end sloped field regression: native slope exceeds 2%, but
-- returning toward a verified pre-damage profile remains admissible.
resetWorked()
rt.geometryJournal=J.new(999,{unitM=1,sample=function(x,z)
    return h[key(x,z)] or 140+(x-10)*0.03125 end})
assert(C.startWorkedTrial(pq,"COPY"))
workPass()
assert(C.workedStatus())
assert(C.applyWorkedTrial("COPY") and calls==3)
assert(h["10:20"]==140-pq)
-- Full adapter: measured quantum is 60nm below nominal; first
-- cultivation restores one quantum, two later passes complete credit.
local fq=pq+0.00000006
resetWorked()
op.toolProfile={id="DISC",surfaceRegrade01=0.65}
assert(C.startWorkedTrial(fq,"COPY",true) and calls==2)
assert(not C.workedStatus() and not C.applyWorkedTrial("COPY"))
workPass()
assert(C.workedStatus())
assert(C.applyWorkedTrial("COPY") and calls==3)
assert(h["10:20"]==140-pq and not C.workedStatus())
assert(not C.applyWorkedTrial("COPY") and calls==3)
assert(not C.armPersistence("COPY"))
workPass(12000)
assert(not C.workedStatus() and not C.applyWorkedTrial("COPY") and calls==3)
workPass(14000)
assert(C.workedStatus())
blocked=true
assert(not C.applyWorkedTrial("COPY") and calls==3)
blocked=false
assert(C.applyWorkedTrial("COPY") and calls==4)
assert(h["10:20"]==140 and W.creditCount==0)
assert(rt.geometryJournal.observationCount==0 and rt.nativeDamageQuarantined)
assert(not C.applyWorkedTrial("COPY") and calls==4)
assert(not C.armPersistence("COPY"))
-- Same nominal and measured quantum must also restore exactly.
resetWorked()
assert(C.startWorkedTrial(pq,"COPY",true))
workPass()
assert(C.applyWorkedTrial("COPY") and calls==3)
workPass(12000);workPass(14000)
assert(C.workedStatus() and C.applyWorkedTrial("COPY") and calls==4)
assert(h["10:20"]==140)
-- Native observer drift during partial continuation blocks terminal call.
resetWorked()
assert(C.startWorkedTrial(fq,"COPY",true))
workPass()
assert(C.applyWorkedTrial("COPY") and calls==3)
RealismExtensionsTerrainNativeSpatialProbe.stats.directSubmissions=1
assert(not C.workedStatus() and not C.applyWorkedTrial("COPY") and calls==3)
-- Whole experiment deadline applies even after a verified partial UP.
resetWorked()
assert(C.startWorkedTrial(fq,"COPY",true))
workPass()
assert(C.applyWorkedTrial("COPY") and calls==3)
g_currentMission.time=610001
assert(not C.workedStatus() and not C.applyWorkedTrial("COPY") and calls==3)
-- Opt-in asynchronous agricultural UP. Same real pass tracker, real
-- paid ledger and credit transfer; simulated stale collider.
local function setupWorkedSettled()
    setupSettled();C.resetWorkedTrial();T.reset();W.reset()
    op.toolProfile={id="DISC",surfaceRegrade01=0.65}
    assert(C.startWorkedTrial(fq,"COPY",true) and calls==2)
    for id,y in pairs(h) do rayHeights[id]=y end
    workPass()
    assert(C.workedStatus())
end
local function workTick(ms)
    g_currentMission.time=ms;C.updateWorkedSettled()
end
local function syncWorkedRay()for id,y in pairs(h) do rayHeights[id]=y end end
setupWorkedSettled()
assert(C.applyWorkedTrial("COPY",true) and calls==2)
assert(not C.applyWorkedTrial("COPY") and calls==2)
workTick(11016);assert(calls==3 and h["10:20"]==140-pq)
workTick(11032);assert(calls==3 and not C.workedStatus())
-- Pass while collider is stale: it must not count toward the next UP.
workPass(12000)
assert(not C.workedStatus() and not C.applyWorkedTrial("COPY") and calls==3)
syncWorkedRay()
for _,ms in ipairs({13016,13066,13116,13132}) do workTick(ms) end
assert(not C.workedStatus() and calls==3)
workPass(14000);assert(not C.workedStatus())
workPass(16000);assert(C.workedStatus())
-- Even the legacy command retains settled mode once selected.
assert(C.applyWorkedTrial("COPY") and calls==3)
workTick(17016);assert(calls==4 and h["10:20"]==140)
syncWorkedRay()
for _,ms in ipairs({17032,17082,17132,17148}) do workTick(ms) end
assert(not C.workedStatus() and calls==4 and not rt.geometryJournal.quarantined)
assert(not C.applyWorkedTrial("COPY") and not C.armPersistence("COPY"))
for _,mode in ipairs({"queue","contact","timeout","save","halo"}) do
    setupWorkedSettled()
    assert(C.applyWorkedTrial("COPY",true))
    workTick(11016);assert(calls==3)
    if mode=="queue" then RealismExtensionsTerrainNativeQueueProbe.stats.submissions=1
    elseif mode=="contact" then blocked=true
    elseif mode=="save" then C.abortWorkedSettled("SAVE")
    elseif mode=="halo" then h["7:17"]=140-pq
    else workTick(71017) end
    workTick(mode=="timeout" and 71033 or 11032)
    assert(rt.geometryJournal.quarantined and calls==3 and not C.applyWorkedTrial("COPY"))
end
C.resetWorkedTrial()
-- Full synchronized cycle: first measured DOWN refines the second
-- DOWN, both settle before tillage is admitted, all UPs remain settled.
local function setupPrepared()
    C.resetWorkedTrial();setupSettled();T.reset();W.reset()
    op.toolProfile={id="DISC",surfaceRegrade01=0.65}
    assert(C.startWorkedTrial(fq,"COPY",true,true) and calls==0)
end
setupPrepared()
workTick(10016);assert(calls==1)
workTick(10032);assert(calls==1)
syncWorkedRay()
for _,ms in ipairs({10048,10098,10148,10164}) do workTick(ms) end
assert(calls==1 and not C.workedStatus())
workTick(10164);assert(calls==1)
workTick(10180);assert(calls==2 and h["10:20"]==140-2*pq)
workTick(10196);assert(not C.workedStatus() and calls==2)
syncWorkedRay()
for _,ms in ipairs({10212,10262,10312,10328}) do workTick(ms) end
assert(not C.workedStatus() and not C.applyWorkedTrial("COPY"))
workPass(11000);assert(C.workedStatus())
assert(C.applyWorkedTrial("COPY") and calls==2)
workTick(12016);assert(calls==3)
syncWorkedRay()
for _,ms in ipairs({12032,12082,12132,12148}) do workTick(ms) end
workPass(13000);assert(not C.workedStatus())
workPass(15000);assert(C.workedStatus())
assert(C.applyWorkedTrial("COPY") and calls==3)
workTick(16016);assert(calls==4)
syncWorkedRay()
for _,ms in ipairs({16032,16082,16132,16148}) do workTick(ms) end
assert(h["10:20"]==140 and not rt.geometryJournal.quarantined
    and calls==4 and not C.applyWorkedTrial("COPY"))
for _,mode in ipairs({"queue","contact","save","halo","timeout"}) do
    setupPrepared()
    workTick(10016);assert(calls==1)
    if mode=="queue" then RealismExtensionsTerrainNativeQueueProbe.stats.submissions=1
    elseif mode=="contact" then blocked=true
    elseif mode=="save" then C.abortWorkedSettled("SAVE")
    elseif mode=="halo" then h["7:17"]=140-pq
    else workTick(70017) end
    workTick(mode=="timeout" and 70033 or 10032)
    assert(calls==1 and rt.geometryJournal.quarantined and not C.workedStatus())
end
C.resetWorkedTrial()
-- Full automatic admission: no commands between valid passes.
local notices
local function setupAuto(hud)
    C.resetWorkedTrial();setupSettled();T.reset();W.reset()
    notices={}
    if hud then
        FSBaseMission={INGAME_NOTIFICATION_INFO=1}
        g_i18n={getText=function(_,k)return k end}
        g_currentMission.hud={}
        g_currentMission.addIngameNotification=function(_,kind,msg)
            assert(kind==1)
            notices[#notices+1]=msg
        end
    end
    op.toolProfile={id="DISC",surfaceRegrade01=0.65}
    assert(C.startWorkedTrial(fq,"COPY",true,true,true) and calls==0)
    workTick(10016);assert(calls==1)
    syncWorkedRay()
    for _,ms in ipairs({10032,10082,10132,10148}) do workTick(ms) end
    workTick(10164);assert(calls==2)
    syncWorkedRay()
    for _,ms in ipairs({10180,10230,10280,10296}) do workTick(ms) end
    workTick(10400);assert(calls==2)
end
setupAuto(true)
assert(#notices==1 and notices[1]:find("ready",1,true))
workTick(11000);assert(calls==2)
workPass(11000);assert(C.workedStatus())
assert(not C.applyWorkedTrial("COPY"))
blocked=true
workTick(12016);workTick(12616);assert(calls==2)
blocked=false
workTick(12716);workTick(13116);assert(calls==2)
-- Renewed contact resets the clear timer.
blocked=true;workTick(13216)
blocked=false;workTick(13316);workTick(13815);assert(calls==2)
workTick(13916);assert(calls==2) -- arm, not execute
workTick(13916);assert(calls==2)
workTick(13932);assert(calls==3 and h["10:20"]==140-pq)
syncWorkedRay()
for _,ms in ipairs({13948,13998,14048,14064}) do workTick(ms) end
workTick(14600);assert(calls==3)
workPass(15000);workTick(16016);workTick(16616);assert(calls==3)
workPass(17000)
workTick(18016);workTick(18516);assert(calls==3)
workTick(18532);assert(calls==4)
syncWorkedRay()
for _,ms in ipairs({18548,18598,18648,18664}) do workTick(ms) end
assert(h["10:20"]==140 and calls==4 and not rt.geometryJournal.quarantined)
workTick(20000);assert(calls==4)
assert(#notices==5 and notices[2]:find("enough work",1,true)
    and notices[3]:find("partial recovery",1,true)
    and notices[4]:find("enough work",1,true)
    and notices[5]:find("Exit without saving",1,true))
-- A brief renewed contact inside the old 100ms poll interval must
-- restart clearance rather than allow an early third native call.
setupAuto()
workPass(11000)
workTick(12016)
blocked=true;workTick(12032)
blocked=false;workTick(12132)
workTick(12532);assert(calls==2)
workTick(12548);assert(calls==2)
workTick(12632);assert(calls==2)
workTick(12648);assert(calls==3)
C.abortWorkedSettled("TEST_END")
-- Even a small foreign change inside the old 1um guard tolerance is
-- not silently incorporated while waiting for real work.
setupAuto()
h["7:17"]=140+0.00000006
workTick(11000)
assert(calls==2 and rt.geometryJournal.quarantined)
-- An entire tracked pass may open and close between Core updates.
-- Preparation must still notice the changed start counter.
C.resetWorkedTrial();setupSettled();T.reset();W.reset()
assert(C.startWorkedTrial(fq,"COPY",true,true,true))
workTick(10016);assert(calls==1)
workPass(10100)
workTick(11116)
assert(calls==1 and rt.geometryJournal.quarantined)
-- Interrupt while waiting as well as after admission; no hidden retry.
for _,mode in ipairs({"save","queue","clock","active","tracker"}) do
    setupAuto()
    workPass(11000)
    if mode=="save" then C.abortWorkedSettled("SAVE")
    elseif mode=="queue" then RealismExtensionsTerrainNativeQueueProbe.stats.submissions=1
    elseif mode=="clock" then workTick(10300)
    elseif mode=="tracker" then T.reset()
    else
        workTick(12016);workTick(12516)
        op.physicallyWorking=true;op.nowMs=12520
        g_currentMission.time=12520;T.observe(op)
    end
    workTick(12600);workTick(14000)
    assert(calls==2 and rt.geometryJournal.quarantined and not C.workedStatus())
end
C.resetWorkedTrial()
print("terrain_absolute_setter_calibration_harness: OK")

-- Regional physical demand -> same private automatic agricultural lifecycle.
dofile("scripts/terrain/TerrainMainFootprintGate.lua")
dofile("scripts/terrain/TerrainMainHeightLatticeProbe.lua")
dofile("scripts/terrain/TerrainRegionalPreflight.lua")
dofile("scripts/terrain/TerrainRegionalPilot.lua")
local rq=255/65535
local measured=0.0038909912109375
local function regionalSetup()
    C.resetWorkedTrial();setupSettled();T.reset();W.reset()
    op.toolProfile={id="DISC",surfaceRegrade01=0.65}
    local function original(x,z)return 140+((x-10)+(z-20)*3)*rq end
    local function terrainHeight(x,z)return h[key(x,z)] or original(x,z) end
    rt.geometryJournal=J.new(999,{unitM=1,sample=terrainHeight})
    rt.absoluteShadow=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    local wide={available=true,supportWidthM=2,footprintLengthM=2,dirX=1,dirZ=0,pathContinuity=true}
    for x=-2,2 do for z=-2,2 do
        assert(rt.absoluteShadow:observe(x..":"..z,10+x*0.2,20+z*0.2,0.02,0,nil,wide))
    end end
    setTerrainHeightAtWorldPos=function(_,x,_,z,target)
        calls=calls+1
        h[key(x,z)]=original(x,z)+math.floor((target-original(x,z))/measured+0.5)*measured
        return true
    end
    RealismExtensionsTerrainWheelCollisionProbe.scanMainRay=function(m,x,z,u)
        assert(m==g_currentMission)
        local r={x=x,z=z,unitM=u,valid=9,state="OBSERVED",points={}}
        for dx=-1,1 do for dz=-1,1 do
            local a,b=x+dx,z+dz
            r.points[#r.points+1]={x=a,z=b,mainY=terrainHeight(a,b),
                rayY=rayHeights[key(a,b)] or original(a,b),spanM=0}
        end end
        return r
    end
    local region=rt.absoluteShadow:regionalReport(rt.geometryJournal,{})
    local calibration={mapId="SaoCarlos",terrain=999,unitM=1,quantumM=rq,evidenceId="mock-regional"}
    return region,calibration
end
local region,calibration=regionalSetup()
assert(not C.startRegionalWorkedTrial(region,calibration,"NO") and calls==0)
local ok,reason=C.startRegionalWorkedTrial(region,calibration,"COPY")
assert(ok,reason)
assert(C.used and rt.nativeDamageQuarantined and calls==0)
workTick(10016);assert(calls==0)
workTick(10032);assert(calls==1);syncWorkedRay()
for _,ms in ipairs({10048,10098,10148,10164}) do workTick(ms) end
workTick(10180);assert(calls==1)
workTick(10196);assert(calls==2);syncWorkedRay()
for _,ms in ipairs({10212,10262,10312,10328}) do workTick(ms) end
assert(calls==2 and h["10:20"]==140-2*measured)
workPass(11000);assert(C.workedStatus())
workTick(12016);workTick(12516);assert(calls==2)
workTick(12532);assert(calls==3);syncWorkedRay()
for _,ms in ipairs({12548,12598,12648,12664}) do workTick(ms) end
workPass(13000);workTick(14016);assert(calls==3)
workPass(15000);workTick(16016);workTick(16516);assert(calls==3)
workTick(16532);assert(calls==4);syncWorkedRay()
for _,ms in ipairs({16548,16598,16648,16664}) do workTick(ms) end
assert(h["10:20"]==140 and not rt.geometryJournal.quarantined and calls==4)
assert(not C.armPersistence("COPY") and not C.startRegionalWorkedTrial(region,calibration,"COPY"))
region,calibration=regionalSetup()
assert(C.startRegionalWorkedTrial(region,calibration,"COPY"))
workTick(10016);workTick(10032);assert(calls==1)
C.abortWorkedSettled("SAVE")
workTick(10500);assert(calls==1 and rt.geometryJournal.quarantined)
C.resetWorkedTrial()
region,calibration=regionalSetup()
assert(C.startRegionalWorkedTrial(region,calibration,"COPY"))
workTick(10016);workPass(10020);workTick(11032)
assert(calls==0 and rt.geometryJournal.quarantined)
C.resetWorkedTrial()
print("regional agricultural handoff: OK")

-- Explicit session selects only newly notified wheel growth, waits for
-- uninterrupted clearance, then hands off to the real integrated pilot.
dofile("scripts/terrain/TerrainRegionalSession.lua")
local RS=RealismExtensionsTerrainRegionalSession
local function searchSetup()
    RS.reset()
    local region,calibration=regionalSetup()
    return region,calibration
end
local function growth()
    local wide={available=true,supportWidthM=2,footprintLengthM=2,dirX=1,dirZ=0,pathContinuity=true}
    for x=-2,2 do for z=-2,2 do
        assert(rt.absoluteShadow:observe(x..":"..z,10+x*0.2,20+z*0.2,0.03,0,nil,wide))
    end end
end
local function searchTick(ms)
    g_currentMission.time=ms;RS.update();C.updateWorkedSettled()
end
searchSetup()
rt.geometryJournal:quarantine("RE_PREVIOUS_STAGED_SAVE_REFUSED")
local refused,detail=RS.arm(rq,"COPY")
assert(not refused and detail:find("SEARCH_HISTORY_QUARANTINED",1,true))
assert(not C.used and calls==0)
searchSetup()
assert(not RS.arm(rq,"NO"))
assert(RS.arm("0.0038910505836576","COPY"))
assert(RS.isSearching() and not C.used and calls==0)
assert(not C.inspect())
searchTick(10016);assert(calls==0 and RS.current.checked==0)
growth();blocked=true
searchTick(11016);searchTick(11516);assert(calls==0 and RS.current.gate=="WAIT_CLEAR_CONTACTS")
blocked=false;searchTick(11616);searchTick(11916)
blocked=true;searchTick(11932)
blocked=false;searchTick(12016);searchTick(12499)
assert(calls==0 and not C.used)
searchTick(12516);assert(RS.current.state=="SELECTED" and C.used and calls==0)
searchTick(12532);assert(calls==0)
searchTick(12548);assert(calls==1)
C.abortWorkedSettled("TEST_END")
searchSetup();assert(RS.arm(rq,"COPY"));growth()
C.abortWorkedSettled("SAVE")
searchTick(12000);assert(not RS.isSearching() and calls==0 and not C.used and not rt.geometryJournal.quarantined)
searchSetup();assert(RS.arm(rq,"COPY"));growth()
searchTick(10016);searchTick(10116)
RealismExtensionsTerrainNativeQueueProbe.stats.submissions=1
searchTick(10300);searchTick(10799);assert(not C.used and calls==0)
searchTick(10800);assert(C.used and calls==0)
C.abortWorkedSettled("TEST_END")
searchSetup();assert(RS.arm(rq,"COPY"))
g_currentMission.missionInfo.mapId="other"
searchTick(10016);assert(not RS.isSearching() and calls==0 and not C.used)
g_currentMission.missionInfo.mapId="SaoCarlos"
searchSetup();assert(RS.arm(rq,"COPY"))
searchTick(610001);assert(not RS.isSearching() and calls==0 and not C.used)
RS.reset();C.resetWorkedTrial()
print("regional session selector: OK")

-- Full integrated lifecycle with only the runtime swept-contact pathway.
-- No 2m synthetic footprint or previous legacy broad demand can fund it.
searchSetup()
rt.absoluteShadow=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
assert(RS.arm(rq,"COPY"))
local shortWide={available=true,supportWidthM=0.85,footprintLengthM=0.30,
    dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
for i=-2,2 do
    assert(rt.absoluteShadow:observe("runtime:"..i,10+i*0.2,20,0.03,0,nil,shortWide))
end
local raster=assert(rt.absoluteShadow:projectMain(10,20))
assert(raster.sweptCoverage01>=0.75 and raster.researchTargetM>=2*rq)
assert(rt.absoluteShadow.stats.maxMainCellCoverage01<0.30)
assert(rt.absoluteShadow.stats.sweepSamples==5)
searchTick(10016);searchTick(10516)
assert(RS.current.state=="SELECTED" and C.used and calls==0)
searchTick(10532);searchTick(10548);assert(calls==1);syncWorkedRay()
for _,ms in ipairs({10564,10614,10664,10680}) do searchTick(ms) end
searchTick(10696);assert(calls==1)
searchTick(10712);assert(calls==2);syncWorkedRay()
for _,ms in ipairs({10728,10778,10828,10844}) do searchTick(ms) end
assert(h["10:20"]==140-2*measured)
workPass(11000);assert(C.workedStatus())
searchTick(12016);searchTick(12516);assert(calls==2)
searchTick(12532);assert(calls==3);syncWorkedRay()
for _,ms in ipairs({12548,12598,12648,12664}) do searchTick(ms) end
workPass(13000);searchTick(14016);assert(calls==3)
workPass(15000);searchTick(16016);searchTick(16516);assert(calls==3)
searchTick(16532);assert(calls==4);syncWorkedRay()
for _,ms in ipairs({16548,16598,16648,16664}) do searchTick(ms) end
assert(h["10:20"]==140 and calls==4 and not rt.geometryJournal.quarantined)
RS.reset();C.resetWorkedTrial()
print("runtime swept demand -> settled DOWN -> real work -> exact UP: OK")
