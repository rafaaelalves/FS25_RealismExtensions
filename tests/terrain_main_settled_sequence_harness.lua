-- Use the actual private journal, budget and DOWN/UP candidates. Only
-- native height lattice and ray timing are mocked; no live engine test.
dofile("scripts/terrain/TerrainGeometryJournal.lua")
dofile("scripts/terrain/TerrainQuantizedHeightBudget.lua")
dofile("scripts/terrain/TerrainAbsoluteVertexCandidate.lua")
dofile("scripts/terrain/TerrainAbsoluteRecoveryCandidate.lua")
dofile("scripts/terrain/TerrainMainSettledSequence.lua")
local S=RealismExtensionsTerrainMainSettledSequence
local J=RealismExtensionsTerrainGeometryJournal
local B=RealismExtensionsTerrainQuantizedHeightBudget
local D=RealismExtensionsTerrainAbsoluteVertexCandidate
local U=RealismExtensionsTerrainAbsoluteRecoveryCandidate
local q=1/256
local function fixture()
    local heights,rays={},{}
    local calls=0
    local allow=true
    local function key(x,z)return tostring(x)..":"..tostring(z) end
    local function y(x,z)return heights[key(x,z)] or 140 end
    local function ry(x,z)return rays[key(x,z)] or 140 end
    local function setter(x,z,target)
        calls=calls+1
        heights[key(x,z)]=math.floor(target/q+0.5)*q
        return true
    end
    local j=J.new(999,{unitM=1,sample=y})
    local b=assert(B.new({quantumM=q,toleranceM=0.00005}))
    local function guard()return allow and not j.quarantined and not b.quarantined end
    local down=assert(D.new({journal=j,budget=b,explicitWrite=true,verifyExclusive=guard,writeHeight=setter}))
    local opts={unitM=1,quantumM=q,explicitResearchPermission=true,
        disposableSaveConfirmed=true,privateLedgerConfirmed=true,
        steps={{x=0,z=0,beforeY=140,afterY=140-q,direction="DOWN"},
            {x=0,z=0,beforeY=140-q,afterY=140,direction="UP"}},
        verifyExclusive=guard,readHeight=y,
        scanRay=function(x,z,u)
            local r={x=x,z=z,unitM=u,valid=9,state="OBSERVED",points={}}
            for dx=-1,1 do for dz=-1,1 do
                local a,c=x+dx,z+dz
                r.points[#r.points+1]={x=a,z=c,mainY=y(a,c),rayY=ry(a,c),spanM=0}
            end end
            return r
        end,
        applyVerifiedStep=function(step)
            if step.direction=="DOWN" then
                return down:applyOne(step.x,step.z,q,"CUMULATIVE")
            end
            local up=assert(U.new({journal=j,budget=b,quantumM=q,
                explicitResearchPermission=true,disposableSaveConfirmed=true,
                verifyExclusive=guard,writeHeight=setter}))
            return up:applyOnce(step.x,step.z)
        end}
    return opts,j,b,function()return calls end,function()rays["0:0"]=y(0,0) end,
        function(x,z,v)heights[key(x,z)]=v end,
        function()allow=false end,function(v)rays["0:0"]=v end
end
local o,j,b,calls,sync,mutate,deny,setRay=fixture()
local s=assert(S.new(o))
assert(s:update(0) and calls()==1 and s:status().state=="WAIT_COLLISION")
assert(s:update(0) and calls()==1)
assert(s:update(16) and calls()==1)
sync()
for _,t in ipairs({32,82,132}) do assert(s:update(t) and calls()==1) end
assert(s:status().state=="RECHECK_SETTLED" and s.settled==0)
assert(s:update(148) and s.settled==1 and calls()==1)
assert(s:update(164) and calls()==2 and s.state=="WAIT_COLLISION")
sync()
for _,t in ipairs({180,230,280,296}) do assert(s:update(t)) end
assert(s.state=="COMPLETE" and s.settled==2 and s.verified==2 and calls()==2)
assert(j.observationCount==0 and b.entries["0:0"].committedM==0)
assert(not s:update(312) and calls()==2)
-- Timeouts, lost agreement, unexpected geometry and authority changes
-- never call the next setter (nor retry/rollback the previous one).
for _,mode in ipairs({"timeout","drift","lost","guard","rewind","between"}) do
    o,j,b,calls,sync,mutate,deny,setRay=fixture();s=assert(S.new(o))
    assert(s:update(100) and calls()==1)
    if mode=="timeout" then assert(not s:update(60101))
    elseif mode=="drift" then mutate(1,1,139);assert(not s:update(116))
    elseif mode=="guard" then deny();assert(not s:update(116))
    elseif mode=="rewind" then assert(not s:update(99))
    else
        sync()
        for _,t in ipairs({116,166,216}) do assert(s:update(t)) end
        if mode=="lost" then setRay(140);assert(not s:update(232))
        else assert(s:update(232));setRay(140);assert(not s:update(248)) end
    end
    assert(s.state=="BLOCKED" and calls()==1 and not s:update(70000))
end
o,j,b,calls,sync,mutate,deny,setRay=fixture();setRay(139.99)
s=assert(S.new(o));assert(not s:update(0) and calls()==0)
o,j,b,calls=fixture();o.applyVerifiedStep=function()error("ambiguous native failure") end
s=assert(S.new(o));assert(not s:update(0) and s.attempts==1 and s.verified==0)
assert(not s:update(100) and s.attempts==1)
o=fixture();o.steps[2].beforeY=140;assert(not S.new(o))
o=fixture();o.privateLedgerConfirmed=false;assert(not S.new(o))
print("terrain_main_settled_sequence_harness: OK")
