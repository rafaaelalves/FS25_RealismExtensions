-- Exercise typed sequencing without real native writes or file IO.
dofile("scripts/terrain/TerrainControlledWriteTrial.lua")
local T=RealismExtensionsTerrainControlledWriteTrial
T.reset()
T.isSinglePlayer=function()return true end
RealismExtensionsConfig={modules={TerrainControlledWriteTrial=true,TerrainPermanentActuator="SHADOW"}}
g_currentMission={missionInfo={isValid=true,savegameDirectory="/copy"}}
local j={unitM=1}
RealismExtensionsTerrainRuntime={geometryJournal=j}
local events={}
local function add(s)events[#events+1]=s end
local function order(s)assert(table.concat(events,",")==s,table.concat(events,","));events={} end
local present=false
fileExists=function()return present end
RealismExtensionsTerrainAbsolutePersistenceWitness={VERSION=3,path=function()return "/copy/witness.xml" end}
local state="NO_PREVIOUS_STATE"
RealismExtensionsTerrainPersistence={assessSaveState=function()
    return {state=state,reason=state}
end}
local gp={}
RealismExtensionsTerrainGeometryProbe=gp
local markFails=false
function gp:consoleMark(x,z)
    add("mark")
    if not markFails then self.position={x=x or 10,z=z or 20} end
end
local snapFails=false
function gp.capture(label)
    add(label)
    if snapFails and label~="beforeAbsolute" then return nil end
    return {}
end
local rayFails=false
RealismExtensionsTerrainWheelCollisionProbe={consoleMainRay=function(label)
    add(label)
    return not rayFails
end}
local cal={used=false}
RealismExtensionsTerrainAbsoluteSetterCalibration=cal
local phase="RECOVERY_DOWN"
local verifyFails=false
local preflightFails=false
local physicalFails=false
function cal.verifyReload()
    add("verify")
    if verifyFails then return false,"NO_WITNESS_SAVED_IN_THIS_COPY" end
    return true,"OK",{stage=phase,exactStage=true,witnessVersion=3,maxDriftM=0,
        matchedVertices=9,unitM=1,x=10,z=20,requestedM=0.0038910505836576}
end
function cal.inspect()add("inspect");return not preflightFails,"PREFLIGHT" end
function cal.runRoundTrip(q,copy,stage)
    assert(q==0.0038910505836576 and copy=="COPY")
    add(stage);cal.used=true
    return not physicalFails,"PHYSICAL"
end
function cal.armPersistence(copy)assert(copy=="COPY");add("arm");return true end
-- Existing probe/status commands are invoked internally.
T.consoleCommand=function(self,action)add(action)end
local function start()return T.persistenceSequence("DOWN",0.0038910505836576,"COPY")end
assert(not T.persistenceSequence("DOWN",0.0038910505836576,"NO"));order("")
assert(start())
order("mark,probe,status,beforeAbsolute,inspect,beforeDown,RECOVERY_DOWN,afterDown,afterStageDown,arm")
assert(not start());order("")
cal.used=false;state="PAIRED";present=true;verifyFails=true
assert(not T.persistenceSequence("UP",nil,"COPY"));order("verify")
verifyFails=false
assert(not T.persistenceSequence("CHECK"));order("verify")
rayFails=true
assert(T.persistenceSequence("UP",nil,"COPY"))
order("verify,mark,probe,status,beforeAbsolute,inspect,reloadedDown,RECOVERY_UP,afterUp,afterStageUp,arm")
cal.used=false;phase="RECOVERY_UP"
assert(T.persistenceSequence("CHECK"));order("verify,mark,reloadedUp")
assert(not T.persistenceSequence("UP",nil,"COPY"));order("verify")
phase="RECOVERY_DOWN";markFails=true
assert(not T.persistenceSequence("UP",nil,"COPY"));order("verify,mark")
markFails=false;preflightFails=true
assert(not T.persistenceSequence("UP",nil,"COPY"));order("verify,mark,probe,status,beforeAbsolute,inspect")
preflightFails=false;physicalFails=true
assert(not T.persistenceSequence("UP",nil,"COPY"));order("verify,mark,probe,status,beforeAbsolute,inspect,reloadedDown,RECOVERY_UP")
cal.used=false;physicalFails=false;snapFails=true
assert(not T.persistenceSequence("UP",nil,"COPY"));order("verify,mark,probe,status,beforeAbsolute,inspect,reloadedDown,RECOVERY_UP,afterUp,afterStageUp")
-- New lag-only command requires a valid baseline before physical
-- attempt and consumes the receipt without granting save permission.
cal.used=false;state="NO_PREVIOUS_STATE";present=false;snapFails=false;rayFails=false
local ray=RealismExtensionsTerrainWheelCollisionProbe
ray.consoleMainRay=function(label)add(label);return true,"OK",{label=label} end
ray.canStartLag=function()return false end
assert(not T.persistenceSequence("DOWN",0.0038910505836576,"COPY",true))
order("mark,probe,status,beforeAbsolute,inspect,beforeDown")
ray.canStartLag=function()return true end
local originalRoundTrip=cal.runRoundTrip
cal.runRoundTrip=function(...)
    local ok,why=originalRoundTrip(...)
    cal.pendingWitness={stage="RECOVERY_DOWN"}
    return ok,why
end
ray.startLag=function(w,b,i)
    assert(w.stage=="RECOVERY_DOWN" and b.label=="beforeDown" and i.label=="afterDown")
    add("lag");return true
end
assert(T.persistenceSequence("DOWN",0.0038910505836576,"COPY",true))
order("mark,probe,status,beforeAbsolute,inspect,beforeDown,RECOVERY_DOWN,afterDown,lag,afterStageDown")
assert(cal.pendingWitness==nil and cal.used)
print("terrain_persistence_sequence_harness: OK")
