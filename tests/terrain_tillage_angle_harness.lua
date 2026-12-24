-- Independent 8x8 enumeration, deliberately without the routing prefilter.
dofile("scripts/terrain/TerrainGeometryJournal.lua")
dofile("scripts/terrain/TillageRecoveryProfiles.lua")
local W=dofile("scripts/terrain/TerrainWorkedPatchShadow.lua")
local J=RealismExtensionsTerrainGeometryJournal
local function compare(g,unit)
    local w=W.newObserver()
    local j=J.new(999,{unitM=unit,sample=function()return 100 end})
    local op={vehicle={},physicallyWorking=true,processedArea=1,speedKph=5,
        toolProfile=RealismExtensionsTillageRecoveryProfiles.get("CULTIVATOR"),geometry=g}
    local expected={}
    local det=g.ux*g.vz-g.uz*g.vx
    for ix=-16,16 do for iz=-16,16 do
        local k=ix..":"..iz
        j.observations[k]={owned=true,x=ix*unit,z=iz*unit,preREHeightM=100.04,observedHeightM=100}
        local n=0
        for sx=0,7 do for sz=0,7 do
            local x=(ix-.5+(sx+.5)/8)*unit-g.xs
            local z=(iz-.5+(sz+.5)/8)*unit-g.zs
            local a,b=(x*g.vz-z*g.vx)/det,(z*g.ux-x*g.uz)/det
            if a>=0 and a<=1 and b>=0 and b<=1 then n=n+1 end
        end end
        if n>0 then expected[k]=n/64 end
    end end
    local rows=assert(w.observe(op,1,j))
    assert(#rows>0 and #rows<=120)
    for _,r in ipairs(rows) do
        assert(expected[r.key]==r.coverage01 and not r.authorizesMainWrite,r.key)
        expected[r.key]=nil
    end
    assert(not next(expected) and #assert(w.observe(op,1,j))==0)
end
for _,unit in ipairs({.5,1,2}) do
    for _,sign in ipairs({-1,1}) do
        local g={xs=-5*unit,zs=-6*unit*sign,ux=11*unit,uz=11*unit*sign,vx=-unit,vz=unit*sign}
        compare(g,unit)
        compare({xs=g.xs,zs=g.zs,ux=g.vx,uz=g.vz,vx=g.ux,vz=g.uz},unit)
    end
end
local j=J.new(999,{unitM=1,sample=function()return 100 end})
local function reject(g)
    local w=W.newObserver()
    local rows,why=w.observe({vehicle={},physicallyWorking=true,processedArea=1,speedKph=5,
        toolProfile=RealismExtensionsTillageRecoveryProfiles.get("CULTIVATOR"),geometry=g},1,j)
    assert(not rows and why=="WORK_BBOX_LIMIT" and w.stats.events==0 and w.stats.newSamples==0)
end
-- Rotated envelopes on the exact work budget boundary.
local _,_,_,_,columns=W.workBounds({xs=0,zs=0,ux=13,uz=13,vx=-2.5,vz=2.5},1)
local cells=0
for _,range in pairs(columns) do cells=cells+range[2]-range[1]+1 end
assert(cells==120)
reject({xs=0,zs=0,ux=16,uz=16,vx=-2,vz=2}) -- 121
reject({xs=-6,zs=-6,ux=12,uz=0,vx=0,vz=12})
reject({xs=0,zs=0,ux=80,uz=80,vx=-2,vz=2})
reject({xs=0,zs=0,ux=0,uz=10000,vx=1,vz=0})
-- Check oblique passes at non-integer origins. Width/depth exchange also
-- exercises negative determinant and different dominant projection axes.
for _,angle in ipairs({29,36,53,119,211,309}) do
    local c,s=math.cos(math.rad(angle)),math.sin(math.rad(angle))
    local g={ux=16*c,uz=16*s,vx=-1.6*s,vz=1.6*c}
    g.xs,g.zs=.307-(g.ux+g.vx)/2,-.231-(g.uz+g.vz)/2
    compare(g,1)
    compare({xs=g.xs,zs=g.zs,ux=g.vx,uz=g.vz,vx=g.ux,vz=g.uz},1)
end
print("tillage angle: exact diagonal and reversed coverage, no partial oversized pass: OK")
