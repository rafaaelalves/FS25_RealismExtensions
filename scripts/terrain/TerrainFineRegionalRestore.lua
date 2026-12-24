-- Explicit, single-session COPY research. Only the low-six code is
-- restored. The reset hypothesis does not establish depth or collision.
RealismExtensionsTerrainFineRegionalRestore={}
local B=RealismExtensionsTerrainFineRegionalRestore
local STEP=8 -- maximum individual setter calls per frame
local function finite(x)return type(x)=="number" and x==x and math.abs(x)<math.huge end
local function selectTile(t,i)
    local row=t.rows[i]
    t.index=i;t.row=row;t.x=row.x;t.z=row.z;t.mx=row.mx;t.mz=row.mz
    t.grid=nil;t.nextCell=1;t.state="REGIONAL_APPLYING"
end

function B.valid(t)
    local s=t.region
    local C=RealismExtensionsTerrainFineRegionalCapture
    local cfg=RealismExtensionsConfig.modules
    return cfg.TerrainRecovery==true and cfg.TerrainDeformation==true
        and cfg.TerrainFineDensityResearch==true
        and C.active==s and not s.loaded and s.reader==t.reader and s.info==t.info
        and t.info.isValid==true and t.info.mapId==s.map and s.loadedPair==t.pair
        and s.loadedTracker==t.counts.t and s.loadedStarted==t.counts.started
        and (t.verifyRow or s.missing[t.row.key]==t.row.source) and s.pendingCount==0
        and s.stats.marked==0 and s.stats.workUnknown==0 and s.stats.workCellsDropped==0
end

function B.prepare(t,ctx)
    local C,A=RealismExtensionsTerrainFineRegionalCapture,RealismExtensionsTerrainCareerMainAdmission
    local s=C and C.active
    if not s or s.reader~=t.reader or not s.loadedPair then return false,"REGIONAL_SAVE_REQUIRED" end
    if s.loaded then return false,"REGIONAL_LOAD_IN_PROGRESS" end
    if s.loadedTracker~=t.counts.t or s.loadedStarted~=t.counts.started or s.pendingCount~=0
        or s.stats.marked~=0 or s.stats.workUnknown~=0 or s.stats.workCellsDropped~=0 then
        return false,"FRESH_RELOAD_REQUIRED"
    end
    if not C.sourceMatches(s) then return false,"REGIONAL_SOURCE_CHANGED" end
    local r,u,scope=t.reader,t.j.unitM,t.scope
    t.region=s;t.pair=s.loadedPair;t.rows={};t.total=0;t.written=0;t.skipped=0
    t.clearance=math.max(6*u,5*r.step)+math.sqrt(32)*r.step
    for k,src in pairs(s.missing) do
        local x,z=(src.tx*8+4)*r.step-r.size/2,(src.tz*8+4)*r.step-r.size/2
        local mx,mz=math.floor(x/u+.5),math.floor(z/u+.5)
        local d=(scope.x-x)^2+(scope.z-z)^2
        local row={x=x,z=z,mx=mx,mz=mz,key=k,source=src,d=d,cells={}}
        local allowed=src.tx>=1 and src.tz>=1 and (src.tx+1)*8+2<=r.resolution
            and (src.tz+1)*8+2<=r.resolution and math.sqrt(d)+math.sqrt(32)*r.step<=scope.radius
            and A.scopeAllows(scope,mx,mz,u) and ctx.contactClear(x,z,t.clearance,t.mission.time)
        for slot=0,63 do
            local code=src.values[slot]
            if code~=nil then
                local ix,iz=src.tx*8+slot%8,src.tz*8+math.floor(slot/8)
                local wx,wz=(ix+.5)*r.step-r.size/2,(iz+.5)*r.step-r.size/2
                if allowed and code%64~=32 and scope.manager:getFarmlandIdAtWorldPosition(wx,wz)==scope.farmland then
                    row.cells[#row.cells+1]={ix=ix,iz=iz,slot=slot,x=wx,z=wz,
                        before=math.floor(code/64)*64+32,target=code}
                    t.total=t.total+1
                else t.skipped=t.skipped+1 end
            end
        end
        if #row.cells>0 then t.rows[#t.rows+1]=row end
    end
    if #t.rows==0 then return false,"NO_CLEAR_LOCAL_RESET_CELLS" end
    table.sort(t.rows,function(a,b)return a.d<b.d or (a.d==b.d and a.key<b.key) end)
    selectTile(t,1)
    t.state="REGIONAL_CLEAR_INTERVAL"
    return true
end

-- A 12x12 envelope includes a two-cell halo around the 8x8 tile.
-- Keep one baseline per tile and independently check the local 5x5
-- immediately after each edit, including a nil native receipt.
local function scan(t,focus)
    local r,src=t.reader,t.row.source
    local read=r.readRaw
    local initialize=t.grid==nil
    if initialize then t.grid={} end
    local x0,z0=src.tx*8,src.tz*8
    local lx,hx,lz,hz=x0-2,x0+9,z0-2,z0+9
    if focus then lx,hx,lz,hz=focus.ix-2,focus.ix+2,focus.iz-2,focus.iz+2 end
    for iz=lz,hz do for ix=lx,hx do
        local raw,x,z=read(r,ix,iz)
        if not finite(raw) or not finite(x) or not finite(z) then return false,"REGIONAL_UNREADABLE" end
        local y=getTerrainHeightAtWorldPos(r.terrain,x,0,z)
        if not finite(y) then return false,"REGIONAL_MAIN_UNREADABLE" end
        local index=iz*r.resolution+ix
        if initialize then t.grid[index]={raw=raw,y=y}
        else
            local old=t.grid[index]
            if math.abs(old.y-y)>.00001 then
                if t.attempted then t.j:quarantine("FINE_REGIONAL_MAIN_CHANGED") end
                return false,"REGIONAL_MAIN_CHANGED"
            end
            if old.raw~=raw then return false,"REGIONAL_NEIGHBOR_CHANGED" end
        end
    end end
    return true
end

local function sourceIntact(t)
    local scope=t.scope
    for _,c in ipairs(t.row.cells) do
        if t.row.source.values[c.slot]~=c.target
            or scope.manager:getFarmlandIdAtWorldPosition(c.x,c.z)~=scope.farmland then return false end
    end
    return true
end

-- A full strip can take longer than any one tile's settling time.
-- Re-read every written target on a final bounded pass, without retry.
local function finalSweep(t)
    local budget=128
    local r=t.reader
    while budget>0 and t.verifyRow<=#t.rows do
        local row=t.rows[t.verifyRow]
        local c=row.cells[t.verifyCell]
        if t.scope.manager:getFarmlandIdAtWorldPosition(c.x,c.z)~=t.scope.farmland
            or r:readRaw(c.ix,c.iz)~=c.target then return false,"REGIONAL_FINAL_DRIFT" end
        local main=getTerrainHeightAtWorldPos(r.terrain,c.x,0,c.z)
        if not finite(main) or math.abs(main-c.main)>.00001 then
            t.j:quarantine("FINE_REGIONAL_MAIN_CHANGED")
            return false,"REGIONAL_MAIN_CHANGED"
        end
        t.verifyCell=t.verifyCell+1;budget=budget-1
        if t.verifyCell>#row.cells then t.verifyRow=t.verifyRow+1;t.verifyCell=1 end
    end
    if t.verifyRow<=#t.rows then return true end
    if not RealismExtensionsTerrainFineRegionalCapture.sourceMatches(t.region) then
        return false,"REGIONAL_SOURCE_CHANGED"
    end
    return true,"COMPLETE"
end

function B.update(t,now,guard)
    local C=RealismExtensionsTerrainFineRegionalCapture
    local R=RealismExtensionsTerrainFineDensityReplay
    if now-t.started<500 then return true end
    if t.verifyRow then return finalSweep(t) end
    if not sourceIntact(t) then return false,"REGIONAL_ACCESS_CHANGED" end
    if t.state=="REGIONAL_SETTLING" then
        if now-t.writeTime>5000 then return false,"REGIONAL_TIMEOUT" end
        if now-t.lastScan<100 then return true end
        t.lastScan=now
        local ok,why=scan(t)
        if not ok then return false,why end
        t.agreements=t.agreements+1
        if t.agreements<3 then return true end
        if not guard(t) or not sourceIntact(t) then return false,"REGIONAL_FINAL_GUARD" end
        if not C.acceptVerified(t.region,t.row) then return false,"REGIONAL_ARCHIVE_CHANGED" end
        if t.index==#t.rows then
            t.state="REGIONAL_FINAL_CHECK";t.verifyRow=1;t.verifyCell=1
            return true
        end
        selectTile(t,t.index+1)
        return true
    end
    local first=not t.grid
    if first then
        local state,pair=RealismExtensionsTerrainPersistence.inspectSavePair(t.info)
        if state~="MATCHED" or pair~=t.pair or (not t.attempted and not C.sourceMatches(t.region)) then
            return false,"REGIONAL_SOURCE_CHANGED"
        end
    end
    local ok,why=scan(t)
    if not ok then return false,why end
    local cells=t.row.cells
    if first then
        for _,c in ipairs(cells) do
            c.main=t.grid[c.iz*t.reader.resolution+c.ix].y
            if t.grid[c.iz*t.reader.resolution+c.ix].raw~=c.before then return false,"REGIONAL_BASELINE_CHANGED" end
        end
    end
    if not guard(t) then return false,"REGIONAL_PRE_WRITE_GUARD" end
    t.state="REGIONAL_APPLYING"
    for i=t.nextCell,math.min(t.nextCell+STEP-1,#cells) do
        local c=cells[i]
        R.usedMission=t.mission;t.attempted=true
        local wrote,reason,attempted=t.reader:writeLowSix(c.ix,c.iz,c.before,c.target,"REGIONAL_COPY")
        if not wrote then
            if attempted==false and t.written==0 then t.attempted=false end
            return false,reason
        end
        t.grid[c.iz*t.reader.resolution+c.ix].raw=c.target
        local matched,errorCode=scan(t,c)
        if not matched then return false,errorCode end
        t.written=t.written+1;t.nextCell=i+1
    end
    if t.nextCell>#cells then
        t.state="REGIONAL_SETTLING";t.writeTime=now;t.lastScan=now;t.agreements=0
    end
    return true
end
return B
