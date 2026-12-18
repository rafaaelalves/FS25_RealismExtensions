dofile("scripts/terrain/TerrainGeometryJournal.lua")
dofile("scripts/terrain/TerrainQuantizedHeightBudget.lua")
dofile("scripts/terrain/TerrainAbsoluteVertexCandidate.lua")
dofile("scripts/terrain/TerrainAbsoluteRecoveryCandidate.lua")
dofile("scripts/terrain/TerrainMainSettledSequence.lua")
dofile("scripts/terrain/TerrainMainSettledPatch.lua")
local A=RealismExtensionsTerrainMainSettledPatch
local J=RealismExtensionsTerrainGeometryJournal
local q=0.0038910505836576
local measured=0.0038909912109375
local original=152.5525360107421875
local function fixture()
    local heights,rays={},{}
    local calls=0
    local allow=true
    local function k(x,z)return tostring(x)..":"..tostring(z) end
    local function y(x,z)return heights[k(x,z)] or original end
    local function sync()for id,v in pairs(heights) do rays[id]=v end end
    local live=J.new(999,{unitM=1,sample=y})
    local o={liveJournal=live,ix=0,iz=0,quantumM=q,explicitResearchPermission=true,
        disposableSaveConfirmed=true,verifyExclusive=function()return allow end,
        writeHeight=function(x,z,target)
            calls=calls+1
            heights[k(x,z)]=original+math.floor((target-original)/measured+0.5)*measured
            return true
        end,
        scanRay=function(x,z,u)
            local r={x=x,z=z,unitM=u,state="OBSERVED",valid=9,points={}}
            for dx=-1,1 do for dz=-1,1 do
                local a,b=x+dx,z+dz
                r.points[#r.points+1]={x=a,z=b,mainY=y(a,b),rayY=rays[k(a,b)] or original,spanM=0}
            end end
            return r
        end}
    return o,live,sync,function()return calls end,function()allow=false end,heights
end
local o,live,sync,calls,deny,heights=fixture()
local a=assert(A.new(o))
assert(a:update(0) and calls()==1)
assert(a:update(16) and calls()==1)
sync()
for _,t in ipairs({32,82,132,148}) do assert(a:update(t)) end
assert(calls()==1 and a:status().settled==1)
assert(a:update(164) and calls()==2)
sync()
for _,t in ipairs({180,230,280,296}) do assert(a:update(t)) end
local upOK,upWhy=a:update(312)
assert(upOK and calls()==3,tostring(upWhy))
sync()
for _,t in ipairs({328,378,428,444}) do assert(a:update(t)) end
assert(a:update(460) and calls()==4)
sync()
for _,t in ipairs({476,526,576,592}) do assert(a:update(t)) end
assert(a:status().state=="COMPLETE" and a:status().settled==4)
assert(heights["0:0"]==original and heights["1:0"]==original)
assert(live.observationCount==0 and next(live.recoveryFences)==nil)
assert(a.b.entries["0:0"].committedM==0 and a.b.entries["1:0"].committedM==0)
assert(not a:update(608) and calls()==4)
o,live,sync,calls,deny,heights=fixture();a=assert(A.new(o))
assert(a:update(0));heights["-2:-2"]=original-measured
assert(not a:update(16) and calls()==1 and a.j.quarantined)
o,live,sync,calls,deny=fixture();a=assert(A.new(o))
assert(a:update(0));deny();assert(not a:update(16) and calls()==1)
o,live,sync,calls=fixture();live.recoveryFences["-2:-2"]={}
assert(not A.new(o) and calls()==0)
o,live,sync,calls=fixture();a=assert(A.new(o))
assert(a:update(0));assert(not a:update(60001) and calls()==1)
-- Private paid state cannot change underneath a pending collision receipt.
o,live,sync,calls=fixture();a=assert(A.new(o))
assert(a:update(0));a.b.entries["0:0"].committedM=0
assert(not a:update(16) and calls()==1 and a:status().reason=="PRIVATE_LEDGER_CHANGED")
o,live,sync,calls=fixture();a=assert(A.new(o))
assert(a:update(0));a.j.observations["0:0"].owned=false
assert(not a:update(16) and calls()==1)
o,live,sync,calls=fixture();a=assert(A.new(o))
assert(a:update(0));a:abort("SAVE_ATTEMPT")
assert(not a:update(500) and calls()==1 and a.j.quarantined)
print("terrain_main_settled_patch_harness: OK")
