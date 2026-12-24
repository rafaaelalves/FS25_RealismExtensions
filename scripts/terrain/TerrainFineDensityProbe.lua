-- Read-only capability discovery of a named terrain data plane.
-- A matching density representation is NOT proof of displacement in
-- metres, collision, authorship, persistence, or authority to write.
RealismExtensionsTerrainFineDensityProbe={}
local P=RealismExtensionsTerrainFineDensityProbe
P.VERSION=6
local function finite(n)return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function integer(n,lo,hi)return finite(n) and n>=lo and n<=hi and n%1==0 end
local function report(state,reason,extra)
    return "TerrainFineDensity | state="..state.." reason="..reason
        ..(extra and " "..extra or "").." readOnly=true"
end
function P.inspect(mission,terrain)
    if type(mission)~="table" or not integer(terrain,1,2147483647)
        or (mission.terrainRootNode~=nil and mission.terrainRootNode~=terrain)
        or not finite(mission.terrainSize) or mission.terrainSize<=0 then
        return report("UNSUPPORTED","TERRAIN_IDENTITY_OR_SIZE")
    end
    if type(getTerrainDataPlaneByName)~="function"
        or type(getDensityMapSize)~="function"
        or type(getTerrainDetailNumChannels)~="function"
        or type(getDensityAtWorldPos)~="function"
        or DensityMapModifier==nil or type(DensityMapModifier.new)~="function"
        or DensityCoordType==nil or DensityCoordType.POINT_POINT_POINT==nil then
        return report("UNSUPPORTED","API_MISSING")
    end
    local ok,id,kind=pcall(getTerrainDataPlaneByName,terrain,"terrainDisplacement")
    if not ok or not integer(id,1,2147483647) then return report("UNSUPPORTED","PLANE_UNAVAILABLE") end
    local rs,res=pcall(getDensityMapSize,id)
    local cs,channels=pcall(getTerrainDetailNumChannels,id)
    if not rs or not cs or not integer(res,128,32768) or channels~=6 then
        return report("UNSUPPORTED","LAYOUT_MISMATCH","resolution="..tostring(res).." channels="..tostring(channels))
    end
    local pow=math.log(res)/math.log(2)
    local step=mission.terrainSize/res
    if math.abs(pow-math.floor(pow+0.5))>1e-7 or step<0.03125 or step>1 then
        return report("UNSUPPORTED","GRID_MISMATCH")
    end
    local made,modifier=pcall(DensityMapModifier.new,id,0,6,terrain)
    if not made or not modifier or type(modifier.setParallelogramWorldCoords)~="function"
        or type(modifier.executeGet)~="function" then return report("UNSUPPORTED","MODIFIER_UNAVAILABLE") end
    local reader={mission=mission,terrain=terrain,plane=id,resolution=res,step=step,size=mission.terrainSize}
    function reader:readRaw(ix,iz)
        if not integer(ix,0,res-1) or not integer(iz,0,res-1)
            or self.mission~=g_currentMission or g_terrainNode~=self.terrain
            or self.mission.terrainSize~=self.size or self.mission.terrainRootNode~=self.terrain then return nil end
        local x=(ix+0.5)*step-self.size/2
        local z=(iz+0.5)*step-self.size/2
        local ok,raw=pcall(getDensityAtWorldPos,id,x,0,z)
        if not ok or not integer(raw,0,127) then return nil end
        return raw,x,z
    end
    function reader:read(ix,iz,diag)
        if not integer(ix,0,res-1) or not integer(iz,0,res-1)
            or self.mission.terrainSize~=self.size
            or (self.mission.terrainRootNode~=nil and self.mission.terrainRootNode~=self.terrain) then return nil end
        local x=(ix+0.5)*step-self.size/2
        local z=(iz+0.5)*step-self.size/2
        local ok,raw=pcall(getDensityAtWorldPos,id,x,0,z)
        if diag then diag.rawOK=ok;diag.raw=raw end
        if not ok or not integer(raw,0,127) then return nil end
        -- Independently verify local addressing, not just map centre.
        local inset=step*0.1
        local areaOK=pcall(modifier.setParallelogramWorldCoords,modifier,
            x-step/2+inset,z-step/2+inset,x+step/2-inset,z-step/2+inset,
            x-step/2+inset,z+step/2-inset,DensityCoordType.POINT_POINT_POINT)
        if diag then diag.areaOK=areaOK end
        if not areaOK then return nil end
        local got,sum,area,total=pcall(modifier.executeGet,modifier)
        if diag then diag.getOK=got;diag.getSum=sum;diag.getArea=area;diag.getTotal=total end
        if not got or sum~=raw%64 or area~=1 or (total~=nil and total~=1) then return nil end
        return raw,x,z
    end
    -- Never called by inspect/read. Explicit replay trial selects a
    -- single cell, writes only its low six bits and independently
    -- verifies the whole raw word. No retry or automatic rollback.
    function reader:writeLowSix(ix,iz,expected,target,rawRoundTrip)
        if not integer(expected,0,127) or not integer(target,0,127)
            or expected==target or math.floor(expected/64)~=math.floor(target/64)
            or self.mission~=g_currentMission or self.terrain~=g_terrainNode
            or type(modifier.executeSet)~="function" then return false,"WRITE_CONTEXT",false end
        local regional=rawRoundTrip=="REGIONAL_COPY"
        if regional then
            local replay=RealismExtensionsTerrainFineDensityReplay
            local t=replay and replay.trial
            local c=t and t.region and t.row.cells[t.nextCell]
            if not c or t.reader~=self or t.state~="REGIONAL_APPLYING" or expected%64~=32
                or c.ix~=ix or c.iz~=iz or c.before~=expected or c.target~=target then
                return false,"REGIONAL_COPY_REQUIRED",false
            end
        end
        local strictReadback=rawRoundTrip==true or regional
        local before=strictReadback and {} or nil
        local raw=self:read(ix,iz,before)
        if raw~=expected then return false,"PRE_RAW_CHANGED",false end
        if before and before.getTotal~=1 then return false,"PRE_PIXEL_COUNT_UNVERIFIED",false end
        -- read() just established the exact same one-cell modifier area.
        local ok,sum,area,total=pcall(modifier.executeSet,modifier,target%64)
        local diag={}
        local after=self:read(ix,iz,diag)
        -- FS25 1.26 (#2162) gave three nil fields despite exact independent
        -- readback. Explicit COPY lanes require independent area and neighborhood checks.
        local receipt=ok and (sum==nil and area==nil and total==nil and "ABSENT"
            or sum==expected%64 and "PREVIOUS"
            or sum==target%64 and "TARGET" or "UNKNOWN") or "EXCEPTION"
        local function value(v)
            return tostring(v):gsub("[%c]"," "):sub(1,160)
        end
        if not regional then print(string.format("RE FineSetter | cell=%d:%d before=%d target=%d setOK=%s setSum=%s setArea=%s setTotal=%s receipt=%s rawOK=%s raw=%s selectOK=%s getOK=%s getSum=%s getArea=%s getTotal=%s verifiedRaw=%s COPY_RESEARCH_ONLY",
            ix,iz,expected,target,value(ok),value(sum),value(area),value(total),receipt,
            value(diag.rawOK),value(diag.raw),value(diag.areaOK),value(diag.getOK),
            value(diag.getSum),value(diag.getArea),value(diag.getTotal),value(after))) end
        if not ok then return false,"SET_EXCEPTION",true end
        if receipt=="ABSENT" then
            if not strictReadback then return false,"SET_RECEIPT_REQUIRED",true end
        elseif area~=1 or ((strictReadback or total~=nil) and total~=1) then
            return false,"SET_PIXEL_COUNT_UNVERIFIED",true
        end
        -- read() validates the full word, low six bits and one-cell area.
        -- The COPY lanes also require explicit totals on both reads.
        if after~=target or (strictReadback and diag.getTotal~=1) then
            return false,"RAW_READBACK_UNVERIFIED",true
        end
        if receipt=="ABSENT" then return true,"RAW_PATCH_CHECK_REQUIRED",true end
        if receipt=="UNKNOWN" then return false,"SET_RETURN_UNRECOGNIZED",true end
        return true,"CELL_WRITTEN",true
    end
    local mid=math.floor(res/2)
    local half=mission.terrainSize/2
    local values={}
    -- Three distinct map-centre cells. No assumptions about neutral or
    -- raw-to-metre scaling, no wheel setters, no displacement reset.
    for _,offset in ipairs({{0,0},{1,0},{0,1}}) do
        local x=(mid+offset[1])*step-half
        local z=(mid+offset[2])*step-half
        local read,raw=pcall(getDensityAtWorldPos,id,x+step/2,0,z+step/2)
        if not read or not integer(raw,0,127) then return report("UNSUPPORTED","RAW_RANGE") end
        local inset=step*0.1
        local areaOK=pcall(modifier.setParallelogramWorldCoords,modifier,
            x+inset,z+inset,x+step-inset,z+inset,x+inset,z+step-inset,DensityCoordType.POINT_POINT_POINT)
        if not areaOK then return report("UNSUPPORTED","AREA_SELECTION") end
        local got,sum,area,total=pcall(modifier.executeGet,modifier)
        if not got or area~=1 or (total~=nil and total~=1) or sum~=raw%64 then
            return report("UNSUPPORTED","SINGLE_CELL_READ_MISMATCH")
        end
        values[#values+1]=tostring(raw)
    end
    return report("READ_MATCH","THREE_CELL_CHECK",string.format(
        "resolution=%d spacingM=%.6f channels=%d planeType=%s raw=%s collision=UNVERIFIED persistence=UNVERIFIED",
        res,step,channels,tostring(kind),table.concat(values,","))),reader
end
