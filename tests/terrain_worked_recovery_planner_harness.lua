dofile("scripts/terrain/TerrainGeometryJournal.lua")
dofile("scripts/terrain/TerrainWorkedPatchShadow.lua")
dofile("scripts/terrain/TerrainWorkedRecoveryPlanner.lua")
local J=RealismExtensionsTerrainGeometryJournal
local W=RealismExtensionsTerrainWorkedPatchShadow
local P=RealismExtensionsTerrainWorkedRecoveryPlanner
local q=1/256
local h,j
local function key(x,z)return tostring(x)..":"..tostring(z) end
local function base(x,z)return 140+x*0.125 end -- steep natural slope
local function reset()
    h={};W.reset()
    j=J.new(999,{unitM=1,sample=function(x,z)return h[key(x,z)] or base(x,z) end})
    W.creditJournal=j
end
local function owned(x,z,depth,credit)
    local k=key(x,z)
    h[k]=base(x,z)-depth
    local o={owned=true,x=x,z=z,preREHeightM=base(x,z),observedHeightM=h[k]}
    j.observations[k]=o
    if credit then W.credits[k]={owner=o,originalY=o.preREHeightM,beforeY=h[k],
        depthM=depth,creditM=credit,passes=2} end
end
local function plan(g,limit)
    return assert(P.plan(j,0,0,1,q,g or 0.02,limit or 16))
end
reset()
owned(0,0,2*q,2*q)
owned(1,0,q,q)
local p=plan()
-- Natural slope is allowed; some restorations can be blocked by the
-- fixed, unworked neighbor on the uphill side, so use a flat baseline
-- in the deterministic exact order fixture below.
assert(not p.authorizesMainWrite and #p.points==49)
assert(h["0:0"]==140-2*q and W.credits["0:0"].creditM==2*q)
for _,s in ipairs(p.steps) do assert(s.nominalAfterY<=s.originalY) end
base=function()return 140 end
reset()
owned(0,0,2*q,2*q)
owned(1,0,q,q)
p=plan()
assert(p.state=="NOMINAL_PLAN_COMPLETE" and p.plannedSteps==3)
assert(p.steps[1].key=="0:0")
assert(p.steps[2].key=="0:0" and p.steps[3].key=="1:0")
assert(p.points[25].key=="0:0" and p.points[25].nominalRemainingDepthM==0)
assert(plan(0.02,1).state=="STEP_LIMIT_REACHED")
assert(j.pendingCount==0 and h["0:0"]==140-2*q)
-- A central rise would create an artificial peak between unworked
-- neighbors. No credit for those neighbors; do not raise them.
reset()
for x=-2,2 do for z=-2,2 do owned(x,z,2*q) end end
owned(0,0,2*q,2*q)
p=plan(q/2)
assert(p.state=="GEOMETRY_WITHHELD" and p.plannedSteps==0 and p.locallyWithheldSteps==2)
-- A broad credit across a flat depression permits a first layer only
-- if the added edge envelope can accommodate a quantum.
p=plan(q)
assert(p.plannedSteps==1 and p.remainingSteps==1)
reset()
owned(0,0,q,q/2)
p=plan()
assert(p.state=="NO_WHOLE_CREDIT")
reset()
owned(0,0,q-0.00000006,q-0.00000006)
-- Match the measured representational depth in the credit fixture.
local c=W.credits["0:0"];c.depthM=c.originalY-c.beforeY;c.creditM=c.depthM
p=plan()
assert(p.state=="TERMINAL_RESEARCH_ONLY" and p.plannedSteps==0)
reset()
owned(0,0,q,q)
j.recoveryFences["3:3"]={trusted=true}
assert(P.plan(j,0,0,1,q,0.02,16)==nil)
j.recoveryFences={}
j.observations["0:0"].owned=false
assert(P.plan(j,0,0,1,q,0.02,16)==nil)
j.observations["0:0"].owned=true
h["0:0"]=h["0:0"]-0.001
assert(P.plan(j,0,0,1,q,0.02,16)==nil)
assert(P.plan(j,0,0,3,q,0.02,16)==nil)
-- A legitimate natural slope was steeper than the 2% test envelope.
-- Lowering the center reduces its downhill edge; restoration increases
-- that edge toward its ORIGINAL value. Without a pre-damage reference
-- the old conservative planner correctly withholds, not guesses.
base=function(x,z)return 140+x*0.03125 end
reset()
owned(0,0,2*q,2*q)
local anchor={}
for x=-3,3 do for z=-3,3 do anchor[key(x,z)]=base(x,z) end end
p=plan(0.02)
assert(p.state=="GEOMETRY_WITHHELD" and #p.blockers==1)
assert(p.blockers[1].reason:find("ABSOLUTE_EDGE",1,true))
p=assert(P.plan(j,0,0,1,q,0.02,16,W,anchor))
assert(p.state=="NOMINAL_PLAN_COMPLETE" and p.plannedSteps==2)
assert(p.hasPreDamageSnapshot)
anchor["-3:-3"]=nil
assert(P.plan(j,0,0,1,q,0.02,16,W,anchor)==nil)
anchor["-3:-3"]=base(-3,-3)+q
assert(P.plan(j,0,0,1,q,0.02,16,W,anchor)==nil)
print("terrain_worked_recovery_planner_harness: OK")
