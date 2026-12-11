dofile("scripts/terrain/TerrainFineDensityProbe.lua")
local P=RealismExtensionsTerrainFineDensityProbe
local mission={terrainRootNode=7,terrainSize=2048}
local reads,areas,gets,writes=0,0,0,0
local raw=96
local function reset()reads=0;areas=0;gets=0;writes=0 end
getTerrainDataPlaneByName=function(terrain,name)assert(terrain==7 and name=="terrainDisplacement");return 9,1 end
getDensityMapSize=function(id)assert(id==9);return 16384 end
getTerrainDetailNumChannels=function(id)assert(id==9);return 6 end
getDensityAtWorldPos=function(id,x,y,z)assert(id==9 and y==0);reads=reads+1;return raw end
DensityCoordType={POINT_POINT_POINT=1}
local mismatch=false
DensityMapModifier={new=function(id,first,channels,terrain)
    assert(id==9 and first==0 and channels==6 and terrain==7)
    return {setParallelogramWorldCoords=function(_,x,z,xw,zw,xh,zh,mode)
        assert(mode==1 and xw>x and zh>z and zw==z and xh==x)
        areas=areas+1
    end,executeGet=function()gets=gets+1;return raw%64,mismatch and 2 or 1,1 end,
    executeSet=function()writes=writes+1;error("read-only probe attempted write")end}
end}
local s=P.inspect(mission,7)
assert(s:find("state=READ_MATCH",1,true) and s:find("spacingM=0.125000",1,true) and s:find("raw=96,96,96",1,true),s)
assert(reads==3 and areas==3 and gets==3 and writes==0)
reset();mismatch=true;s=P.inspect(mission,7);assert(s:find("SINGLE_CELL_READ_MISMATCH",1,true) and reads==1 and writes==0,s)
reset();mismatch=false;raw=128;s=P.inspect(mission,7);assert(s:find("RAW_RANGE",1,true) and gets==0 and writes==0,s)
reset();getTerrainDetailNumChannels=function()return 7 end;s=P.inspect(mission,7);assert(s:find("LAYOUT_MISMATCH",1,true) and reads==0 and writes==0,s)
reset();s=P.inspect(mission,8);assert(s:find("TERRAIN_IDENTITY_OR_SIZE",1,true) and reads==0,s)
getTerrainDataPlaneByName=nil;s=P.inspect(mission,7);assert(s:find("API_MISSING",1,true),s)
print("terrain fine density read-only capability probe: OK")
