-- Standalone mock of the native setter boundary. No game files touched.
dofile("scripts/terrain/TerrainFineDensityProbe.lua")
local P=RealismExtensionsTerrainFineDensityProbe
local m={terrainRootNode=7,terrainSize=2048}
g_currentMission=m;g_terrainNode=7
getTerrainDataPlaneByName=function()return 9,1 end
getDensityMapSize=function()return 16384 end
getTerrainDetailNumChannels=function()return 6 end
DensityCoordType={POINT_POINT_POINT=1}
local raw,mode,writes,post
getDensityAtWorldPos=function()return raw end
DensityMapModifier={new=function()
    return {setParallelogramWorldCoords=function()end,
        executeGet=function()
            if post and mode=="badReadCount" then return raw%64,2,2 end
            if post and mode=="badReadSum" then return (raw+1)%64,1,1 end
            return raw%64,1,1
        end,
        executeSet=function(_,v)
            local old=raw
            writes=writes+1;post=true
            if mode=="exception" then error("mock setter error") end
            if mode~="noChange" then raw=old-old%64+v end
            if mode=="flagChanged" then raw=(raw+64)%128 end
            if mode=="wrongArea" then return old%64,2,2 end
            if mode=="wrongTotal" then return old%64,1,2 end
            if mode=="unknownSum" then return 17,1,1 end
            if mode=="nilSum" then return nil,1,1 end
            if mode=="previous" then return old%64,1,1 end
            if mode=="previousNoTotal" then return old%64,1 end
            return v,1,1
        end}
end}
local function fixture(kind,start,target)
    mode=kind;raw=start;writes=0;post=false
    local _,reader=P.inspect(m,7)
    assert(reader and writes==0)
    local ok,why,attempted=reader:writeLowSix(10290,11210,start,target)
    assert(writes==1 and attempted==true)
    return ok,why
end
-- Mirrors the live no-flag code 32->0; previous sum is 32, not 0.
assert(fixture("previous",32,0))
assert(fixture("previous",0,32))
assert(fixture("target",96,84))
assert(fixture("previousNoTotal",96,84))
-- Receipt is never a substitute for independent raw + modifier reads.
for _,kind in ipairs({"noChange","flagChanged","badReadCount","badReadSum","exception","wrongArea","wrongTotal","unknownSum","nilSum"}) do
    assert(not fixture(kind,96,84),kind)
end
print("FINE setter boundary: previous/target receipts, independent readback, pixel count and fail-closed: OK")
