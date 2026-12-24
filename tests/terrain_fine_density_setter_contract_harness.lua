-- Standalone mock of the native setter boundary. No game files touched.
dofile("scripts/terrain/TerrainFineDensityProbe.lua")
local P=RealismExtensionsTerrainFineDensityProbe
local m={terrainRootNode=7,terrainSize=2048}
g_currentMission=m;g_terrainNode=7
getTerrainDataPlaneByName=function()return 9,1 end
getDensityMapSize=function()return 16384 end
getTerrainDetailNumChannels=function()return 6 end
DensityCoordType={POINT_POINT_POINT=1}
local raw,mode,writes,post,emptyReceipt
getDensityAtWorldPos=function()return raw end
DensityMapModifier={new=function()
    return {setParallelogramWorldCoords=function()end,
        executeGet=function()
            if mode=="noReadTotal" or (post and mode=="noPostTotal") then return raw%64,1 end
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
            if emptyReceipt then return end
            if mode=="sumOnly" then return old%64 end
            if mode=="totalOnly" then return nil,nil,1 end
            if mode=="areaOnly" then return nil,1 end
            if mode=="wrongArea" then return old%64,2,2 end
            if mode=="wrongTotal" then return old%64,1,2 end
            if mode=="unknownSum" then return 17,1,1 end
            if mode=="nilSum" then return nil,1,1 end
            if mode=="previous" then return old%64,1,1 end
            if mode=="previousNoTotal" then return old%64,1 end
            return v,1,1
        end}
end}
local function fixture(kind,start,target,rawOnly,empty)
    emptyReceipt=empty
    mode=kind;raw=start;writes=0;post=false
    local _,reader=P.inspect(m,7)
    assert(reader and writes==0)
    local ok,why,attempted=reader:writeLowSix(10290,11210,start,target,rawOnly)
    if kind=="noReadTotal" then
        assert(not ok and writes==0 and attempted==false and why=="PRE_PIXEL_COUNT_UNVERIFIED")
        return ok,why
    end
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

-- FS25 1.26, build #2162: successful call without any setter receipt.
-- The strict/default path (including physical replay) still refuses it.
assert(not fixture("void",32,0,false,true))
assert(not fixture("void",32,0,nil,true))
assert(fixture("void",32,0,true,true), "raw COPY must accept exact no-receipt readback")
assert(fixture("void",0,32,true,true))
assert(fixture("void",96,64,true,true))
for _,kind in ipairs({"noChange","flagChanged","badReadCount","badReadSum","noReadTotal","noPostTotal","exception"}) do
    assert(not fixture(kind,96,84,true,true),kind)
end
for _,kind in ipairs({"previousNoTotal","noPostTotal","sumOnly","areaOnly","totalOnly","nilSum","unknownSum","wrongArea","wrongTotal"}) do
    assert(not fixture(kind,96,84,true,false),kind)
end
print("FINE no-receipt readback: raw trial only, exact counts and flags required: OK")
