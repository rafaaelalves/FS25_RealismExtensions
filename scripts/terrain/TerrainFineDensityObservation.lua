-- Up to three bounded read-only natural passage attempts per supported mission.
-- No setters, persistent state, wheel hooks, inferred depth or ownership.
RealismExtensionsTerrainFineDensityObservation={}
local O=RealismExtensionsTerrainFineDensityObservation
O.VERSION=3
local MAX_PATCHES,MAX_ATTEMPTS,MAX_CONTACT_PROBES=3,18,24
local function finite(v)return type(v)=="number" and v==v and math.abs(v)<math.huge end
local function log(s) print("RE FineDensityObservation | "..s.." READ_ONLY NO_WRITE_AUTHORITY") end
function O.reset() O.active=nil end
function O.stop(reason)
    if O.active then log("STOP reason="..reason);O.reset() end
end
local function queue()
    local q,p=RealismExtensionsTerrainNativeQueueProbe,RealismExtensionsTerrainNativeSpatialProbe
    if not q or not p or not q.owner or not p.owner or not q.pollIntegrity() or not p.checkIntegrity() then return nil end
    return {q=q,p=p,qs=q.stats,ps=p.stats,sub=q.stats.submissions,direct=p.stats.directSubmissions,queued=p.stats.queueSubmissions}
end
local function same(a,b)
    return a and b and a.q==b.q and a.p==b.p and a.qs==b.qs and a.ps==b.ps
        and a.sub==b.sub and a.direct==b.direct and a.queued==b.queued
end
local function context(s)
    local m=g_currentMission
    local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules
    local t=RealismExtensionsTerrainControlledWriteTrial
    local career=RealismExtensionsTerrainCareerMainAdmission
    return m==s.reader.mission and m.missionInfo==s.info and m.terrainRootNode==s.reader.terrain
        and m.terrainSize==s.reader.size and g_terrainNode==s.reader.terrain and finite(m.time)
        and m.time>=s.lastTime and cfg and cfg.TerrainControlledWriteTrial==true
        and cfg.TerrainPermanentActuator=="SHADOW" and t and t.isSinglePlayer()
        and not (career and career.copySession and not (career.copySession.continuous==true
            and RealismExtensionsTerrainFineDensityWitness and RealismExtensionsTerrainFineDensityWitness.active))
end
function O.start(reader)
    O.reset()
    local m=g_currentMission
    if not reader or not m or reader.mission~=m or not finite(m.time)
        or not m.missionInfo or m.missionInfo.isValid~=true then return false end
    local s={reader=reader,info=m.missionInfo,lastTime=m.time,attempts=0,patches=0,
        last=setmetatable({},{__mode="k"})}
    if not context(s) then return false end
    O.active=s
    log("ARMED automatic up to three 5x5 native-cell patches; ordinary slow unfrozen soil travel")
    return true
end
local function clear(s)
    local reg=RealismExtensionsLoadedContactRegistry
    return reg and reg.overlapsCircle(s.x,s.z,math.max(1,s.reader.step*4),s.reader.mission.time)==false
end
-- Actual aligned cell centers, not nominal 12.5cm offsets. At most 25
-- cell reads, 25 main reads, 25 optional displacement-only rays per pass.
function O.capture(reader,ix,iz)
    local points={}
    local probe=RealismExtensionsTerrainWheelCollisionProbe
    for dz=-2,2 do for dx=-2,2 do
        local raw,x,z=reader:read(ix+dx,iz+dz)
        if raw==nil then return nil,"CELL_UNAVAILABLE" end
        local ok,main=pcall(getTerrainHeightAtWorldPos,reader.terrain,x,0,z)
        if not ok or not finite(main) then return nil,"MAIN_UNAVAILABLE" end
        local hit=probe and probe.sampleDisplacementRay(reader.terrain,x,z,main)
        points[#points+1]={ix=ix+dx,iz=iz+dz,x=x,z=z,raw=raw,code=raw%64,flag=math.floor(raw/64),
            main=main,ray=hit and hit.y or nil}
    end end
    return points
end
function O.compare(before,after,stable)
    if #before~=25 or #after~=25 or #stable~=25 then return nil,"SIZE" end
    local r={changed=0,flags=0,main=0,rays=0,coincident=0,unstable=0,rayPairs=0,maxRay=0}
    for i,b in ipairs(before) do
        local a,c=after[i],stable[i]
        if b.ix~=a.ix or b.iz~=a.iz or a.ix~=c.ix or a.iz~=c.iz then return nil,"GRID_CHANGED" end
        if a.raw~=c.raw or a.main~=c.main or (a.ray==nil)~=(c.ray==nil)
            or (a.ray and math.abs(a.ray-c.ray)>0.00005) then r.unstable=r.unstable+1 end
        if b.main~=a.main then r.main=r.main+1 end
        if b.flag~=a.flag then r.flags=r.flags+1 end
        if b.code~=a.code then r.changed=r.changed+1 end
        if b.ray and a.ray and c.ray then
            r.rayPairs=r.rayPairs+1
            local d=math.abs(a.ray-b.ray);r.maxRay=math.max(r.maxRay,d)
            if d>=0.0005 then
                r.rays=r.rays+1
                if b.code~=a.code then r.coincident=r.coincident+1 end
            end
        end
    end
    return r
end
local function controlled(vehicle)
    if not g_localPlayer or type(g_localPlayer.getCurrentVehicle)~="function" then return false end
    local ok,v=pcall(g_localPlayer.getCurrentVehicle,g_localPlayer)
    return ok and v==vehicle
end
local function retry(s,reason)
    log(string.format("ATTEMPT_END reason=%s patch=%d crossed=%s nearestContextM=%s nearestNativeM=%s probes=%d lastNative=%s nearAgeMs=%d clear=%s",
        reason,s.patches,tostring(s.crossed==true),tostring(s.nearestContext),tostring(s.nearestNative),
        s.contactProbes or 0,tostring(s.lastNative),s.reader.mission.time-s.lastNear,tostring(clear(s))))
    if s.patches>=MAX_PATCHES or s.attempts>=MAX_ATTEMPTS then O.stop("OBSERVATION_BUDGET_EXHAUSTED");return end
    s.revisit=nil;s.target=nil
    s.before=nil;s.after=nil;s.afterTime=nil;s.crossed=nil;s.queue=nil
    s.wheel=nil;s.vehicle=nil;s.lastNear=nil;s.started=nil
    s.last=setmetatable({},{__mode="k"})
    log("RETRY waiting for fresh eligible natural passage")
end
function O.observe(vehicle,wheel,c,speed)
    local s=O.active
    if not s then return end
    if not context(s) then O.stop("CONTEXT_CHANGED");return end
    local now=s.reader.mission.time;s.lastTime=now
    if not c or not finite(c.worldX) or not finite(c.worldZ) then return end
    local x,z=c.worldX,c.worldZ
    if s.before then
        local d=(x-s.x)^2+(z-s.z)^2
        if d<=math.max(1,s.reader.step*4)^2 then s.lastNear=now end
        -- The first wheel hit is often at an unchanged edge. Keep the same
        -- probe/time budget until a previously lost cell is actually hit.
        if wheel==s.wheel and vehicle==s.vehicle and (not s.crossed
            or (s.target and not s.revisit and not s.after)) then
            local distance=math.sqrt(d)
            s.nearestContext=math.min(s.nearestContext or math.huge,distance)
            -- Context center is only a prefilter. The actual native contact
            -- must still lie within the measured 5x5 square.
            if distance<=math.max(1.5,s.reader.step*4) and c.grounded==true
                and s.contactProbes<MAX_CONTACT_PROBES
                and (not s.lastProbeTime or now-s.lastProbeTime>=100) then
                s.lastProbeTime=now;s.contactProbes=s.contactProbes+1
                local p=RealismExtensionsTerrainWheelCollisionProbe
                local hit,why
                if p then hit,why=p.sampleWheel(vehicle,wheel,s.reader.terrain) end
                s.lastNative=hit and (hit.reason or hit.state) or why or "PROBE_UNAVAILABLE"
                if hit and hit.state=="TERRAIN_CONTACT_OBSERVED" and hit.contact
                    and finite(hit.contact.x) and finite(hit.contact.z) then
                    local dx,dz=hit.contact.x-s.x,hit.contact.z-s.z
                    s.nearestNative=math.min(s.nearestNative or math.huge,math.sqrt(dx*dx+dz*dz))
                    if math.abs(dx)<=s.reader.step*2.5 and math.abs(dz)<=s.reader.step*2.5 then
                        if not s.crossed then
                            log(string.format("CONTACT patch=%d x=%.6f z=%.6f contextDistanceM=%.6f probes=%d",
                                s.patches,hit.contact.x,hit.contact.z,distance,s.contactProbes))
                        end
                        s.crossed=true;s.lastNear=now
                        local witness=RealismExtensionsTerrainFineDensityWitness
                        if witness and witness.contact then s.revisit=witness.contact(s.reader,hit,s.target) end
                    else s.lastNative="NATIVE_OUTSIDE_PATCH" end
                end
            end
        end
        return
    end
    if c.grounded~=true or c.soilContact~=true or c.hardFrozen~=false
        or not finite(c.physicalGroundWetness) or c.physicalGroundWetness<0.5
        or not finite(speed) or speed<0.5 or speed>7.2
        or not controlled(vehicle) then return end
    local previous=s.last[wheel]
    s.last[wheel]={x=x,z=z,time=now,vehicle=vehicle}
    if not previous or previous.vehicle~=vehicle then return end
    local dt=now-previous.time
    local dx,dz=x-previous.x,z-previous.z
    local d=math.sqrt(dx*dx+dz*dz)
    if dt<100 or dt>750 or d<0.08 or d>1 or d/(dt/1000)>2 then return end
    if s.attempts>=MAX_ATTEMPTS then O.stop("BASELINE_ATTEMPTS_EXHAUSTED");return end
    s.attempts=s.attempts+1
    local reader=s.reader
    local lead=math.max(2.5,reader.step*5)
    s.ix=math.floor((x+dx/d*lead+reader.size/2)/reader.step)
    s.iz=math.floor((z+dz/d*lead+reader.size/2)/reader.step)
    local witness=RealismExtensionsTerrainFineDensityWitness
    local prior=witness and witness.ahead and witness.ahead(reader,x,z,dx/d,dz/d,lead)
    if prior then s.ix,s.iz=prior.patch.ix,prior.patch.iz end
    s.x=(s.ix+0.5)*reader.step-reader.size/2
    s.z=(s.iz+0.5)*reader.step-reader.size/2
    if not clear(s) then return end
    s.queue=queue()
    local before,why=O.capture(reader,s.ix,s.iz)
    if not before then O.stop(why);return end
    s.target=prior and witness.matchApproach(prior,before) and prior or nil
    s.before=before;s.wheel=wheel;s.vehicle=vehicle;s.started=now;s.lastNear=now
    s.patches=s.patches+1;s.contactProbes=0;s.lastProbeTime=nil
    s.nearestContext=nil;s.nearestNative=nil;s.lastNative=nil
    log(string.format("BASELINE ix=%d iz=%d x=%.6f z=%.6f spacingM=%.6f patch=%d",s.ix,s.iz,s.x,s.z,reader.step,s.patches))
end
function O.update()
    local s=O.active
    if not s then return end
    if not context(s) then O.stop("CONTEXT_CHANGED");return end
    local now=s.reader.mission.time;s.lastTime=now
    if not s.before then return end
    if now-s.started>45000 then
        retry(s,not s.crossed and "NATIVE_CONTACT_TIMEOUT" or "CLEAR_OR_STABILITY_TIMEOUT");return
    end
    if not s.crossed or now-s.lastNear<2500 or not clear(s) then
        if s.after then retry(s,"CONTACT_RETURNED_AFTER_CAPTURE") end
        return
    end
    if s.after and now-s.afterTime<500 then return end
    local sample,why=O.capture(s.reader,s.ix,s.iz)
    if not sample then O.stop(why);return end
    if not s.after then s.after=sample;s.afterTime=now;return end
    local r,reason=O.compare(s.before,s.after,sample)
    if not r then O.stop(reason);return end
    local quiet=same(s.queue,queue())==true
    local state="INCONCLUSIVE"
    if r.unstable>0 then state="UNSTABLE_AFTER"
    elseif r.main>0 or r.flags>0 or not quiet then state="MIXED_OR_UNVERIFIED"
    elseif r.changed>0 then state=r.coincident>0 and "CODE_AND_DISPLACEMENT_RAY_CHANGE_CANDIDATE" or "CODE_CHANGE_ONLY"
    else state="NO_CODE_CHANGE" end
    for i,b in ipairs(s.before) do
        local a=s.after[i]
        if b.raw~=a.raw or (b.ray and a.ray and math.abs(a.ray-b.ray)>=0.0005) then
            log(string.format("CELL ix=%d iz=%d raw=%d->%d main=%.9f->%.9f ray=%s->%s",
                b.ix,b.iz,b.raw,a.raw,b.main,a.main,tostring(b.ray),tostring(a.ray)))
        end
    end
    log(string.format("RESULT state=%s changed=%d flags=%d main=%d rayPairs=%d rays=%d coincident=%d unstable=%d maxRayDeltaM=%.9f queueQuiet=%s selectedNativeContact=true cells=25",
        state,r.changed,r.flags,r.main,r.rayPairs,r.rays,r.coincident,r.unstable,r.maxRay,tostring(quiet)))
    local witness=RealismExtensionsTerrainFineDensityWitness
    if witness and witness.active then
        local t=s.revisit
        if t and t.pair==witness.active.loadedPair and r.unstable==0 then
            local index=13+(t.ix-s.ix)+5*(t.iz-s.iz)
            local b=s.before[index]
            if b and b.ix==t.ix and b.iz==t.iz then
                log(string.format("REVISIT cell=%d:%d saved=%d loaded=%d before=%d contact=%s settled=%d contactMinusMainM=%s quiet=%s",
                    t.ix,t.iz,t.saved,t.loaded,b.raw,tostring(t.raw or "NA"),sample[index].raw,
                    finite(t.delta) and string.format("%.6f",t.delta) or "NA",tostring(quiet)))
            end
        end
        witness.observe(s.reader,s.ix,s.iz,s.before,s.after,sample,quiet)
        if #witness.active.patches<witness.MAX_PATCHES and s.patches<MAX_PATCHES and s.attempts<MAX_ATTEMPTS then
            retry(s,"WITNESS_CAPTURE_COMPLETE")
            return
        end
    end
    O.reset()
end
