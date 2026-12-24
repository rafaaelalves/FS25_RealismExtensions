-- Sparse, bounded observational FINE archive. Never owns a cell,
-- restores terrain or changes wheel physics. Code 32 is only a reset hypothesis.
-- The isolated witness/replay trial remains a separate authority path.
RealismExtensionsTerrainFineRegionalCapture={}
local R=RealismExtensionsTerrainFineRegionalCapture
R.VERSION=2 -- v1 is still readable. v2 marks absent observations separately.
R.FILE_NAME="realismExtensionsFineRegional.xml"
R.TILE=8
R.MAX_TILES=512
R.MAX_PENDING=128
R.MAX_MARKS=256
R.MARK_BUDGET_PER_TICK=2048
R.WORK_BUDGET_PER_TICK=8192
R.READ_BUDGET=32
R.TILE_BUDGET=8
R.SETTLE_MS=2500
R.MAX_AGE_MS=20000
local ROOT="fineRegional"
local function finite(v)return type(v)=="number" and v==v and math.abs(v)<math.huge end
local function integer(v,lo,hi)return finite(v) and v%1==0 and v>=lo and v<=hi end
local function key(x,z)return x..":"..z end
local function current(s)
    local m=g_currentMission
    return s and m==s.reader.mission and m.missionInfo==s.info and s.info.isValid==true
        and s.info.mapId==s.map and m.terrainRootNode==s.reader.terrain
        and g_terrainNode==s.reader.terrain and m.terrainSize==s.reader.size and g_server~=nil
        and not s.info.isMultiplayer and not (m.missionDynamicInfo and m.missionDynamicInfo.isMultiplayer)
end
local function copyScope(s)
    local A=RealismExtensionsTerrainCareerMainAdmission
    local c=A and A.copySession
    if not c or not c.continuous or c.mission~=s.reader.mission or not c.scope
        or c.scope.manager~=g_farmlandManager or c.scope.mission~=s.reader.mission then return nil end
    return c.scope
end
-- Passive sampling is independent of MAIN authority. No scope from this
-- path is passed to a native writer. Reuse only the parcel identity of
-- the CURRENT controlled vehicle, with exact per-cell owner rechecks
-- before the bounded native read and again at save.
local function passiveScope(s,vehicle)
    local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules
    local A=RealismExtensionsTerrainCareerMainAdmission
    local replay=RealismExtensionsTerrainFineDensityReplay
    if not cfg or cfg.TerrainFineDensityResearch~=true
        or cfg.TerrainFineRegionalPassiveObservation~=true
        or cfg.TerrainPermanentActuator~="SHADOW"
        or not A or type(A.makeLocalScope)~="function" or A.copySession
        or (A.active and A.active()) or (replay and replay.active()) then return nil end
    local now=s.reader.mission.time
    if not finite(now) then return nil end
    if s.passiveTick~=now then
        s.passiveTick=now;s.passiveVehicle=nil;s.passiveScope=nil
        local player=g_localPlayer
        if player and type(player.getCurrentVehicle)=="function" then
            local ok,v=pcall(player.getCurrentVehicle,player)
            if ok and v then
                s.passiveVehicle=v
                local scope=A.makeLocalScope(s.reader.mission,A.COPY_LOCAL_RADIUS_M)
                if scope and scope.manager==g_farmlandManager and scope.mission==s.reader.mission then
                    s.passiveScope=scope
                end
            end
        end
    end
    if vehicle~=nil and vehicle==s.passiveVehicle then return s.passiveScope end
end
local function owned(s,scope,x,z)
    if not scope or scope.manager~=g_farmlandManager or scope.mission~=s.reader.mission then return false end
    local ok,v=pcall(function()
        return scope.mission:getFarmId()==scope.farm and scope.manager:getFarmlandOwner(scope.farmland)==scope.farm
            and scope.manager:getFarmlandIdAtWorldPosition(x,z)==scope.farmland
    end)
    return ok and v==true
end
-- Imported observations are not ownership. Only keep a current raw
-- match on land still owned by the current farm.
local function currentOwner(s,ix,iz,cache)
    local m,manager=s.reader.mission,g_farmlandManager
    if not manager then return false end
    local x=(ix+0.5)*s.reader.step-s.reader.size/2
    local z=(iz+0.5)*s.reader.step-s.reader.size/2
    local ok,v=pcall(function()
        local farm=cache and cache.farm or m:getFarmId()
        local parcel=manager:getFarmlandIdAtWorldPosition(x,z)
        if not finite(farm) or farm<=0 or not finite(parcel) or parcel<=0 then return false end
        if cache then
            cache.farm=farm
            if cache.parcels[parcel]==nil then cache.parcels[parcel]=manager:getFarmlandOwner(parcel)==farm end
            return cache.parcels[parcel]
        end
        return manager:getFarmlandOwner(parcel)==farm
    end)
    return ok and v==true
end
local function world(s,ix,iz)
    local r=s.reader
    return (ix+0.5)*r.step-r.size/2,(iz+0.5)*r.step-r.size/2
end
local function tileSlot(ix,iz)
    local tx,tz=math.floor(ix/R.TILE),math.floor(iz/R.TILE)
    return tx,tz,(iz%R.TILE)*R.TILE+ix%R.TILE
end
local function slotCoords(t,slot)
    return t.tx*R.TILE+slot%R.TILE,t.tz*R.TILE+math.floor(slot/R.TILE)
end
-- An observed transition to low-six 32 is a comparison, not proof
-- that the engine reset a wheel rut. Never promote it to a live sample.
local function possibleReset(old,raw)
    return integer(raw,0,127) and old~=raw and raw%64==32 and math.floor(old/64)==math.floor(raw/64)
end
local function remember(s,t,slot,old)
    local k=key(t.tx,t.tz)
    local row=s.missing[k] or {tx=t.tx,tz=t.tz,values={}}
    row.values[slot]=old
    s.missing[k]=row
    s.stats.resetCandidates=s.stats.resetCandidates+1
end
local function stats()
    return {resetCandidates=0,marked=0,read=0,recorded=0,capacity=0,expired=0,workDropped=0,
        workUnknown=0,workCellsDropped=0,workBudgetFallback=0,saveDropped=0,loaded=0,retained=0,changed=0,flagChanged=0,codeChanged=0,passiveMarked=0,copyMarked=0,readFailed=0,carried=0,loadSuperseded=0,earlySaveCarried=0}
end
function R.reset()R.active=nil end
function R.start(reader)
    R.reset()
    local m=g_currentMission
    if not m or not m.missionInfo or not reader or reader.mission~=m
        or not integer(reader.resolution,128,32768) or reader.resolution%R.TILE~=0
        or not finite(reader.step) or reader.step<=0 or not finite(reader.size)
        or type(m.missionInfo.mapId)~="string" or m.missionInfo.mapId=="" then return false end
    local s={reader=reader,info=m.missionInfo,map=m.missionInfo.mapId,tiles={},missing={},count=0,
        pending={},pendingCount=0,queue={},head=1,tail=0,stats=stats(),last=nil}
    if not current(s) then return false end
    R.active=s
    return true
end
local function enqueue(s,p)
    s.tail=s.tail+1;s.queue[s.tail]=p
end
local function removeTile(s,k,work)
    if s.tiles[k] then s.tiles[k]=nil;s.count=s.count-1;if work then s.stats.workDropped=s.stats.workDropped+1 end end
    if s.pending[k] then s.pending[k]=nil;s.pendingCount=s.pendingCount-1 end
end
local function clearArchive(s)
    s.tiles={};s.missing={};s.count=0;s.pending={};s.pendingCount=0;s.queue={};s.head=1;s.tail=0
    s.loaded=nil
end
-- Geometry from the already accepted wheel path, not a claim of exact
-- native contact or of a physical rut. Record only measured continuous
-- segments, with actual support dimensions and a bounded local mask.
function R.observe(context,footprint,lastX,lastZ,x,z,continuity,vehicle)
    local s=R.active
    if not current(s) or not continuity or continuity.state~="CONTINUOUS"
        or not continuity.pathContinuous or not continuity.completeCoverage
        or not context or context.grounded~=true or context.soilContact~=true then return 0 end
    local scope,passive
    if context.hardFrozen==false and finite(context.physicalGroundWetness)
        and context.physicalGroundWetness>=0.5 then
        scope=copyScope(s)
        passive=scope==nil
        if passive then scope=passiveScope(s,vehicle) end
    end
    -- Even a dry or foreign pass can supersede an earlier reference.
    if not scope and not s.loaded and not next(s.missing) then return 0 end
    local r=s.reader
    local now=r.mission.time
    local width=footprint and footprint.supportWidthM
    local length=footprint and footprint.footprintLengthM
    if not finite(now) or not finite(width) or not finite(length) or width<=0 or width>4
        or length<=0 or length>4 or not finite(lastX) or not finite(lastZ) or not finite(x) or not finite(z) then return 0 end
    local dx,dz=x-lastX,z-lastZ
    local d=math.sqrt(dx*dx+dz*dz)
    if d<=0 or d>5 then return 0 end
    dx,dz=dx/d,dz/d
    local hw,hl=width/2,length/2
    local ex=math.abs(dx)*hl+math.abs(dz)*hw
    local ez=math.abs(dz)*hl+math.abs(dx)*hw
    local function index(v)return math.floor((v+r.size/2)/r.step) end
    local lx,hx=math.max(0,index(math.min(lastX,x)-ex)),math.min(r.resolution-1,index(math.max(lastX,x)+ex))
    local lz,hz=math.max(0,index(math.min(lastZ,z)-ez)),math.min(r.resolution-1,index(math.max(lastZ,z)+ez))
    local n=(hx-lx+1)*(hz-lz+1)
    if hx<lx or hz<lz or n>R.MAX_MARKS then s.stats.capacity=s.stats.capacity+1;return 0 end
    -- Bound enumeration across the entire vehicle stack, not only
    -- per wheel. Native sampling remains in update(), never here.
    if s.markTime~=now then s.markTime=now;s.markBudget=R.MARK_BUDGET_PER_TICK end
    if n>s.markBudget then s.stats.capacity=s.stats.capacity+1;return 0 end
    s.markBudget=s.markBudget-n
    local marked=0
    for iz=lz,hz do for ix=lx,hx do
        local wx,wz=world(s,ix,iz)
        local ax,az=wx-lastX,wz-lastZ
        local along,side=ax*dx+az*dz,-ax*dz+az*dx
        if along>=-hl and along<=d+hl and math.abs(side)<=hw then
            local tx,tz,slot=tileSlot(ix,iz)
            local k=key(tx,tz)
            -- A later wheel passage is not evidence of what was
            -- loaded from disk. Remove unexamined old samples even if
            -- the new capture cannot be queued due to capacity.
            local old=s.loaded and s.loaded.byKey[k]
            if old and old.values[slot]~=nil then
                old.values[slot]=nil;s.stats.loadSuperseded=s.stats.loadSuperseded+1
                if not next(old.values) then s.loaded.byKey[k]=nil end
            end
            local missing=s.missing[k]
            if missing and missing.values[slot]~=nil then
                missing.values[slot]=nil
                if not next(missing.values) then s.missing[k]=nil end
            end
            local p=s.pending[k]
            if scope and not p and s.pendingCount<R.MAX_PENDING and s.tail-s.head+1<R.MAX_PENDING*2
                and (s.tiles[k] or s.count<R.MAX_TILES) then
                p={key=k,tx=tx,tz=tz,slots={},first=now,due=now+R.SETTLE_MS,scope=scope}
                s.pending[k]=p;s.pendingCount=s.pendingCount+1;enqueue(s,p)
            end
            if scope and p and p.scope.farm==scope.farm and p.scope.farmland==scope.farmland then
                p.slots[slot]=true;p.due=now+R.SETTLE_MS;marked=marked+1
            elseif scope then s.stats.capacity=s.stats.capacity+1 end
        end
    end end
    s.stats.marked=s.stats.marked+marked
    if passive then s.stats.passiveMarked=s.stats.passiveMarked+marked
    else s.stats.copyMarked=s.stats.copyMarked+marked end
    return marked
end
-- Broad-phase bounds plus separating axes of the work parallelogram.
-- Test the entire native cell square, not just its centre: touching a
-- worked edge is enough to invalidate a sample. No native reset.
function R.workBounds(reader,op)
    if not op or op.physicallyWorking~=true or not finite(op.processedArea)
        or op.processedArea<=0 then return false end
    local g=op.geometry
    if not g then return nil,"UNKNOWN_WORK" end
    for _,k in ipairs({"xs","zs","ux","uz","vx","vz"}) do
        if not finite(g[k]) or math.abs(g[k])>1e7 then return nil,"UNKNOWN_WORK" end
    end
    if math.abs(g.ux*g.vz-g.uz*g.vx)<1e-6 then return nil,"UNKNOWN_WORK" end
    local xs={g.xs,g.xs+g.ux,g.xs+g.vx,g.xs+g.ux+g.vx}
    local zs={g.zs,g.zs+g.uz,g.zs+g.vz,g.zs+g.uz+g.vz}
    local function idx(v)return math.floor((v+reader.size/2)/reader.step) end
    local b={lx=math.max(0,idx(math.min(xs[1],xs[2],xs[3],xs[4]))-1),
        hx=math.min(reader.resolution-1,idx(math.max(xs[1],xs[2],xs[3],xs[4]))+1),
        lz=math.max(0,idx(math.min(zs[1],zs[2],zs[3],zs[4]))-1),
        hz=math.min(reader.resolution-1,idx(math.max(zs[1],zs[2],zs[3],zs[4]))+1),axes={}}
    -- SAT axes: normals of both shapes, including world X/Z. Normalize
    -- to avoid orientation-dependent epsilon or area-based inflation.
    for _,axis in ipairs({{1,0},{0,1},{-g.uz,g.ux},{-g.vz,g.vx}}) do
        local len=math.sqrt(axis[1]^2+axis[2]^2)
        local ax,az=axis[1]/len,axis[2]/len
        local lo,hi=math.huge,-math.huge
        for i=1,4 do local v=xs[i]*ax+zs[i]*az;lo=math.min(lo,v);hi=math.max(hi,v) end
        local radius=(math.abs(ax)+math.abs(az))*reader.step/2+1e-8
        b.axes[#b.axes+1]={x=ax,z=az,lo=lo-radius,hi=hi+radius}
    end
    return b
end
function R.workTouches(reader,b,ix,iz)
    if not b or not b.axes then return true end
    if ix<b.lx or ix>b.hx or iz<b.lz or iz>b.hz then return false end
    local x=(ix+0.5)*reader.step-reader.size/2
    local z=(iz+0.5)*reader.step-reader.size/2
    for _,a in ipairs(b.axes) do
        local v=x*a.x+z*a.z
        if v<a.lo or v>a.hi then return false end
    end
    return true
end
function R.observeWork(op)
    local s=R.active
    if not current(s) then return end
    local b=R.workBounds(s.reader,op)
    if b==false then return end
    local W=RealismExtensionsTerrainFineDensityWitness
    if W and W.invalidateWork then W.invalidateWork(b) end
    if not b then s.stats.workUnknown=s.stats.workUnknown+1;clearArchive(s);return end
    local lx,hx=math.floor(b.lx/R.TILE),math.floor(b.hx/R.TILE)
    local lz,hz=math.floor(b.lz/R.TILE),math.floor(b.hz/R.TILE)
    if hx<lx or hz<lz then return end
    if (hx-lx+1)*(hz-lz+1)>256 then s.stats.workUnknown=s.stats.workUnknown+1;clearArchive(s);return end
    local now=s.reader.mission.time
    if s.workTime~=now then s.workTime=now;s.workBudget=R.WORK_BUDGET_PER_TICK end
    local function trim(t,values)
        for slot in pairs(values) do
            s.workBudget=s.workBudget-1
            if s.workBudget<0 then return false end
            local ix,iz=slotCoords(t,slot)
            if R.workTouches(s.reader,b,ix,iz) then
                values[slot]=nil;s.stats.workCellsDropped=s.stats.workCellsDropped+1
            end
        end
        return true
    end
    for tz=lz,hz do for tx=lx,hx do
        local k=key(tx,tz)
        local t,p,l=s.tiles[k],s.pending[k],s.loaded and s.loaded.byKey[k]
        local missing=s.missing[k]
        if (missing and not trim(missing,missing.values)) or (t and not trim(t,t.values)) or (p and not trim(p,p.slots))
            or (l and not trim(l,l.values)) then
            -- Never skip an unexamined work edit when the shared
            -- budget is exhausted. Drop the affected archive safely.
            s.stats.workBudgetFallback=s.stats.workBudgetFallback+1
            clearArchive(s)
            if W and W.invalidateWork then W.invalidateWork(nil) end
            return
        end
        if missing and not next(missing.values) then s.missing[k]=nil end
        if t and not next(t.values) then s.tiles[k]=nil;s.count=s.count-1;s.stats.workDropped=s.stats.workDropped+1 end
        if p and not next(p.slots) then s.pending[k]=nil;s.pendingCount=s.pendingCount-1 end
        if l and not next(l.values) then s.loaded.byKey[k]=nil end
    end end
end
local function pop(s)
    if s.head>s.tail then s.queue={};s.head=1;s.tail=0;return nil end
    local p=s.queue[s.head];s.queue[s.head]=nil;s.head=s.head+1
    if s.head>s.tail then s.queue={};s.head=1;s.tail=0 end
    return p
end
local function compact(s)
    if s.head>256 then
        local q={}
        for i=s.head,s.tail do q[#q+1]=s.queue[i] end
        s.queue=q;s.head=1;s.tail=#q
    end
end
local function put(s,t,slot,raw,imported)
    local k=key(t.tx,t.tz)
    local row=s.tiles[k]
    if not row then
        if s.count>=R.MAX_TILES then s.stats.capacity=s.stats.capacity+1;return false end
        row={tx=t.tx,tz=t.tz,values={}}
        s.tiles[k]=row;s.count=s.count+1
    end
    if imported and row.values[slot]~=nil then return false end
    if row.values[slot]==nil then
        if imported then s.stats.carried=s.stats.carried+1 else s.stats.recorded=s.stats.recorded+1 end
    end
    row.values[slot]=raw
    return true
end
local function capture(s,now,budget)
    local reg=RealismExtensionsLoadedContactRegistry
    if not reg or not reg.overlapsCircle then return budget end
    local count=math.min(R.TILE_BUDGET,math.max(0,s.tail-s.head+1))
    for _=1,count do
        if budget<=0 then break end
        local p=pop(s)
        if not p then break end
        if s.pending[p.key]==p then
            if now-p.first>R.MAX_AGE_MS then
                s.pending[p.key]=nil;s.pendingCount=s.pendingCount-1;s.stats.expired=s.stats.expired+1
            else
                local wx,wz=world(s,p.tx*R.TILE,p.tz*R.TILE)
                wx=wx+(R.TILE-1)*s.reader.step/2;wz=wz+(R.TILE-1)*s.reader.step/2
                if now>=p.due and reg.overlapsCircle(wx,wz,R.TILE*s.reader.step,now)==false then
                    for slot=0,R.TILE*R.TILE-1 do
                        if budget<=0 then break end
                        if p.slots[slot] then
                            local ix,iz=slotCoords(p,slot)
                            local x,z=world(s,ix,iz)
                            -- Ownership queries also consume the per-tick
                            -- budget, even when no native read is allowed.
                            budget=budget-1
                            if owned(s,p.scope,x,z) then
                                local raw=s.reader:read(ix,iz)
                                s.stats.read=s.stats.read+1
                                if integer(raw,0,127) then put(s,p,slot,raw)
                                else s.stats.readFailed=s.stats.readFailed+1 end
                            end
                            p.slots[slot]=nil
                        end
                    end
                end
                if next(p.slots)==nil then s.pending[p.key]=nil;s.pendingCount=s.pendingCount-1
                else enqueue(s,p) end
            end
        end
    end
    compact(s)
    return budget
end
local function compareLoaded(s,budget)
    local l=s.loaded
    if not l then return end
    local checkedTiles=0
    while budget>0 and l.index<=#l.tiles and checkedTiles<R.TILE_BUDGET do
        local t=l.tiles[l.index];checkedTiles=checkedTiles+1
        if l.byKey[key(t.tx,t.tz)]~=t then l.index=l.index+1;l.slot=0
        else
            while budget>0 and l.slot<R.TILE*R.TILE do
                local slot=l.slot;l.slot=slot+1
                local old=t.values[slot]
                if old~=nil then
                    local ix,iz=slotCoords(t,slot)
                    local raw=s.reader:read(ix,iz)
                    budget=budget-1
                    if raw==old and t.missing and t.missing[slot] then
                        -- A previously absent value reappeared externally.
                        -- Only a new measurement can put it in the live set.
                        s.stats.loadSuperseded=s.stats.loadSuperseded+1
                    elseif raw==old then
                        s.stats.retained=s.stats.retained+1
                        if currentOwner(s,ix,iz) then put(s,t,slot,old,true) end
                    elseif integer(raw,0,127) then
                        s.stats.changed=s.stats.changed+1
                        if possibleReset(old,raw) and currentOwner(s,ix,iz) then remember(s,t,slot,old) end
                        if raw%64~=old%64 then s.stats.codeChanged=s.stats.codeChanged+1 end
                        -- At most eight exact cells per load, never interpret
                        -- raw values as metres or assume 32 is neutral.
                        if s.stats.changed<=8 then
                            local x,z=world(s,ix,iz)
                            print(string.format("RE FineRegional | CELL_RELOAD ix=%d iz=%d x=%.3f z=%.3f raw=%d->%d low6=%d->%d OBSERVATION_ONLY",
                                ix,iz,x,z,old,raw,old%64,raw%64))
                        end
                        if math.floor(raw/64)~=math.floor(old/64) then s.stats.flagChanged=s.stats.flagChanged+1 end
                    else s.stats.readFailed=s.stats.readFailed+1 end
                    -- Only confirmed retained cells enter the live archive.
                    -- Missing references are isolated from the live set.
                    t.values[slot]=nil
                end
            end
            if l.slot>=R.TILE*R.TILE then l.byKey[key(t.tx,t.tz)]=nil;l.index=l.index+1;l.slot=0 end
        end
    end
    if l.index>#l.tiles then
        print("RE FineRegional | RELOAD "..R.summary().." OBSERVATION_ONLY")
        s.loaded=nil
    end
end
function R.update()
    local s=R.active
    if not current(s) then R.reset();return end
    local now=s.reader.mission.time
    if not finite(now) or (s.last and now<s.last) then R.reset();return end
    if now==s.last then return end
    s.last=now
    local budget=R.READ_BUDGET
    if s.loaded then
        -- Divide rather than double the global native-read budget.
        compareLoaded(s,math.floor(budget/2));budget=math.ceil(budget/2)
    end
    capture(s,now,budget)
end
local function path(info)return info.savegameDirectory.."/"..R.FILE_NAME end
local function pack(values)
    local out={}
    for slot=0,R.TILE*R.TILE-1 do
        out[#out+1]=values[slot]~=nil and string.format("%02x",values[slot]) or "--"
    end
    return table.concat(out)
end
local function unpackValues(packed)
    if type(packed)~="string" or #packed~=R.TILE*R.TILE*2 then return nil end
    local out={}
    for slot=0,R.TILE*R.TILE-1 do
        local token=packed:sub(slot*2+1,slot*2+2)
        if token~="--" then
            if not token:match("^%x%x$") then return nil end
            local v=tonumber(token,16)
            if not integer(v,0,127) then return nil end
            out[slot]=v
        end
    end
    return next(out) and out or nil
end
local function fingerprint(data)
    local h=17
    local function add(v)
        v=tostring(v)
        for i=1,#v do h=(h*131+v:byte(i))%2147483647 end
        h=(h*131+124)%2147483647
    end
    add(data.version);add(data.map);add(data.pair);add(data.res);add(string.format("%.17g",data.size));add(#data.tiles)
    for _,t in ipairs(data.tiles) do
        add(t.tx);add(t.tz);add(pack(t.values))
        if data.version==2 then add(pack(t.missing)) end
    end
    return tostring(h)
end
local function loadData(info,s,pair)
    if not fileExists(path(info)) then return nil,"NO_REGIONAL_ARCHIVE" end
    local xml=XMLFile.load("reFineRegional",path(info))
    if not xml then return nil,"XML_LOAD" end
    local ok,data=pcall(function()
        local d={map=xml:getString(ROOT.."#map"),pair=xml:getString(ROOT.."#pair"),
            res=xml:getInt(ROOT.."#res"),size=tonumber(xml:getString(ROOT.."#size")),tiles={}}
        local n=xml:getInt(ROOT.."#count")
        d.version=xml:getInt(ROOT.."#version")
        if (d.version~=1 and d.version~=R.VERSION) or d.map~=s.map or d.pair~=pair
            or d.res~=s.reader.resolution or d.size~=s.reader.size or not integer(n,0,R.MAX_TILES) then error("LAYOUT_OR_PAIR") end
        local seen={}
        for i=0,n-1 do
            local k=ROOT..".tile("..i..")"
            local t={tx=xml:getInt(k.."#x"),tz=xml:getInt(k.."#z"),values=unpackValues(xml:getString(k.."#raw"))}
            if not integer(t.tx,0,d.res/R.TILE-1) or not integer(t.tz,0,d.res/R.TILE-1)
                or not t.values or seen[key(t.tx,t.tz)] then error("TILE_INVALID") end
            t.missing={}
            if d.version==2 then
                local mask=xml:getString(k.."#missing")
                if mask~=string.rep("--",64) then
                    t.missing=assert(unpackValues(mask),"INVALID_MISSING")
                    for slot,raw in pairs(t.missing) do
                        if raw%64==32 or t.values[slot]~=raw then error("INVALID_MISSING") end
                    end
                end
            end
            seen[key(t.tx,t.tz)]=true;d.tiles[#d.tiles+1]=t
        end
        if fingerprint(d)~=xml:getString(ROOT.."#fingerprint") then error("FINGERPRINT") end
        return d
    end)
    xml:delete()
    if not ok then return nil,tostring(data) end
    return data
end
-- The pair ID can remain unchanged when only the FINE layer changed.
-- Bind the manual session to the actual regional payload as well.
function R.sourceMatches(s)
    if R.active~=s or not current(s) or not s.loadedPair or not s.sourceFingerprint then return false end
    local state,pair=RealismExtensionsTerrainPersistence.inspectSavePair(s.info)
    if state~="MATCHED" or pair~=s.loadedPair then return false end
    local data=loadData(s.info,s,pair)
    return data~=nil and fingerprint(data)==s.sourceFingerprint
end
function R.acceptVerified(s,row)
    if not current(s) or s~=R.active or s.missing[row.key]~=row.source then return false end
    for _,c in ipairs(row.cells) do
        if row.source.values[c.slot]~=c.target or s.reader:readRaw(c.ix,c.iz)~=c.target then return false end
    end
    for _,c in ipairs(row.cells) do
        if not put(s,row.source,c.slot,c.target,true) then return false end
        row.source.values[c.slot]=nil
    end
    if not next(row.source.values) then s.missing[row.key]=nil end
    return true
end
function R.save(info,pair)
    local s=R.active
    if not current(s) or info~=s.info then return false,"CONTEXT" end
    local status,id=RealismExtensionsTerrainPersistence.inspectSavePair(info)
    if status~="MATCHED" or id~=pair then return false,"MAIN_PAIR_UNVERIFIED" end
    local d={version=R.VERSION,map=s.map,pair=pair,res=s.reader.resolution,size=s.reader.size,tiles={}}
    local rows,seen={},{}
    for k,t in pairs(s.tiles) do rows[#rows+1]=t;seen[k]=true end
    for k,t in pairs(s.missing) do
        if #rows>=R.MAX_TILES then break end
        if not seen[k] then
            rows[#rows+1]={tx=t.tx,tz=t.tz,values={}};seen[k]=true
        end
    end
    -- If a save occurs before incremental reload comparison completes,
    -- inspect remaining imported cells within the same bounded archive.
    -- Current capture takes precedence; no read of a missing/changed
    -- value can resurrect it. This is not a reload-time measurement.
    if s.loaded then
        for _,t in ipairs(s.loaded.tiles) do
            local k=key(t.tx,t.tz)
            if #rows>=R.MAX_TILES then break end
            if s.loaded.byKey[k]==t and not seen[k] then
                rows[#rows+1]={tx=t.tx,tz=t.tz,values={}};seen[k]=true
            end
        end
    end
    table.sort(rows,function(a,b)return a.tx==b.tx and a.tz<b.tz or a.tx<b.tx end)
    -- At most 32768 raw rechecks total, no raycasts or map scan.
    local read=s.reader.readRaw or s.reader.read
    local saved,absent=0,0
    local ownership={parcels={}}
    for _,t in ipairs(rows) do
        local out={tx=t.tx,tz=t.tz,values={},missing={}}
        local k=key(t.tx,t.tz)
        local imported=s.loaded and s.loaded.byKey[k]
        local lost=s.missing[k]
        for slot=0,R.TILE*R.TILE-1 do
            local old=t.values[slot]
            local carry=old==nil and imported and imported.values[slot]~=nil
            local wasMissing=false
            if carry then
                old=imported.values[slot]
                wasMissing=imported.missing and imported.missing[slot]~=nil
            elseif old==nil and lost then
                old=lost.values[slot];wasMissing=true
            end
            if old~=nil then
                local ix,iz=slotCoords(t,slot)
                local raw=read(s.reader,ix,iz)
                if not currentOwner(s,ix,iz,ownership) then
                    s.stats.saveDropped=s.stats.saveDropped+1
                elseif (carry or wasMissing) and possibleReset(old,raw) then
                    out.values[slot]=old;out.missing[slot]=old;absent=absent+1
                elseif not wasMissing and raw==old then
                    out.values[slot]=old;saved=saved+1
                    if carry then s.stats.earlySaveCarried=s.stats.earlySaveCarried+1 end
                else s.stats.saveDropped=s.stats.saveDropped+1 end
            end
        end
        if next(out.values) then d.tiles[#d.tiles+1]=out end
    end
    local xml=XMLFile.create("reFineRegional",path(info),ROOT)
    if not xml then return false,"XML_CREATE" end
    local ok,why=pcall(function()
        xml:setInt(ROOT.."#version",R.VERSION);xml:setString(ROOT.."#map",d.map);xml:setString(ROOT.."#pair",d.pair)
        xml:setInt(ROOT.."#res",d.res);xml:setString(ROOT.."#size",string.format("%.17g",d.size))
        xml:setInt(ROOT.."#count",#d.tiles);xml:setString(ROOT.."#fingerprint",fingerprint(d))
        for i,t in ipairs(d.tiles) do
            local k=ROOT..".tile("..(i-1)..")"
            xml:setString(k.."#missing",pack(t.missing))
            xml:setInt(k.."#x",t.tx);xml:setInt(k.."#z",t.tz);xml:setString(k.."#raw",pack(t.values))
        end
        if xml:save()==false then error("XML_SAVE") end
    end)
    xml:delete()
    if not ok then return false,why end
    local check,reason=loadData(info,s,pair)
    if not check or fingerprint(check)~=fingerprint(d) then return false,reason or "READBACK" end
    -- Persist only the revalidated archive, not obsolete rows.
    s.tiles={};s.count=0;s.loaded=nil;s.missing={};s.loadedPair=nil
    for _,t in ipairs(d.tiles) do
        local k=key(t.tx,t.tz)
        if next(t.missing) then
            s.missing[k]={tx=t.tx,tz=t.tz,values=t.missing}
            for slot in pairs(t.missing) do t.values[slot]=nil end
        end
        if next(t.values) then s.tiles[k]={tx=t.tx,tz=t.tz,values=t.values};s.count=s.count+1 end
    end
    print("RE FineRegional | SAVED pair="..pair.." tiles="..#d.tiles.." cells="..saved.." missing="..absent.." OBSERVATION_ONLY")
    return true,saved,absent
end
function R.load(info)
    local s=R.active
    if not current(s) or info~=s.info then return false,"CONTEXT" end
    s.loaded=nil;s.loadedPair=nil;s.missing={}
    local status,pair=RealismExtensionsTerrainPersistence.inspectSavePair(info)
    if status~="MATCHED" then return false,"MAIN_PAIR_UNVERIFIED" end
    local d,why=loadData(info,s,pair)
    if not d then return false,why end
    local sourceFingerprint=fingerprint(d)
    local byKey={}
    for _,t in ipairs(d.tiles) do
        byKey[key(t.tx,t.tz)]=t
        for _ in pairs(t.values) do s.stats.loaded=s.stats.loaded+1 end
    end
    -- Prioritize the local vehicle's vicinity once at load; bounded
    -- comparison still visits remote tiles, without distance scans each
    -- frame. A retained current observation grants no write authority.
    local player=g_localPlayer
    local got,vehicle=false,nil
    if player and type(player.getCurrentVehicle)=="function" then
        got,vehicle=pcall(player.getCurrentVehicle,player)
    end
    if got and vehicle and vehicle.rootNode and type(getWorldTranslation)=="function" then
        local ok,x,_,z=pcall(getWorldTranslation,vehicle.rootNode)
        if ok and finite(x) and finite(z) then
            local function dist(t)
                local wx,wz=world(s,t.tx*R.TILE,t.tz*R.TILE)
                return (wx+(R.TILE-1)*s.reader.step/2-x)^2+(wz+(R.TILE-1)*s.reader.step/2-z)^2
            end
            table.sort(d.tiles,function(a,b)
                local da,db=dist(a),dist(b)
                if da==db then return a.tx==b.tx and a.tz<b.tz or a.tx<b.tx end
                return da<db
            end)
        end
    end
    s.loadedPair=pair;s.sourceFingerprint=sourceFingerprint
    s.loadedTracker=RealismExtensionsTerrainPassTracker
    s.loadedStarted=s.loadedTracker and s.loadedTracker.started
    s.loaded={tiles=d.tiles,byKey=byKey,index=1,slot=0}
    return true,#d.tiles
end
function R.summary()
    local s=R.active
    if not s then return "OFF" end
    local t=s.stats
    return string.format("tiles=%d pending=%d marked=%d reads=%d recorded=%d capacity=%d expired=%d workDropped=%d workCellsDropped=%d workUnknown=%d workBudgetFallback=%d saveDropped=%d loaded=%d retained=%d carried=%d earlySaveCarried=%d loadSuperseded=%d changed=%d flagChanged=%d codeChanged=%d passiveMarked=%d copyMarked=%d readFailed=%d resetCandidates=%d",
        s.count,s.pendingCount,t.marked,t.read,t.recorded,t.capacity,t.expired,t.workDropped,t.workCellsDropped,t.workUnknown,t.workBudgetFallback,t.saveDropped,t.loaded,t.retained,t.carried,t.earlySaveCarried,t.loadSuperseded,t.changed,t.flagChanged,t.codeChanged,t.passiveMarked,t.copyMarked,t.readFailed,t.resetCandidates)
end
return R
