-- Explicit one-cell native FINE replay experiment, never production.
-- Current code/ray must equal the earlier natural baseline; exact saved
-- code is replayed, not an inferred depth. Collision must settle to the
-- observed saved ray independently for physical replay. Separate raw-only
-- round trip restores the original word and makes no physical claim.
-- Failure disarms all RE native edits.
RealismExtensionsTerrainFineDensityReplay={}
local R=RealismExtensionsTerrainFineDensityReplay
R.VERSION=3
local function finite(v)return type(v)=="number" and v==v and math.abs(v)<math.huge end
local function metres(v)return finite(v) and string.format("%.7f",v) or "NA" end
local function log(msg)print("RE FineReplay | "..msg.." COPY_RESEARCH_ONLY")end
function R.active()return R.trial~=nil end
function R.status()return R.trial and R.trial.state or R.last or "OFF" end
function R.reset()R.trial=nil;R.last=nil;R.usedMission=nil end
local function counters()
    local q,p,t=RealismExtensionsTerrainNativeQueueProbe,RealismExtensionsTerrainNativeSpatialProbe,RealismExtensionsTerrainPassTracker
    if not q or not p or not t or not q.owner or not p.owner or not q.stats or not p.stats
        or not finite(q.stats.submissions) or not finite(p.stats.directSubmissions)
        or not finite(p.stats.queueSubmissions) or not finite(t.started) then return nil end
    return {q=q,p=p,t=t,qo=q.owner,po=p.owner,qs=q.stats,ps=p.stats,
        sub=q.stats.submissions,direct=p.stats.directSubmissions,queued=p.stats.queueSubmissions,started=t.started}
end
local function same(a,b)
    if not a or not b then return false end
    for k,v in pairs(a) do if b[k]~=v then return false end end
    return true
end
local function guard(t)
    local m=g_currentMission
    local A,F=RealismExtensionsTerrainCareerMainAdmission,RealismExtensionsTerrainRegionalPreflight
    local tr=RealismExtensionsTerrainControlledWriteTrial
    local reg=RealismExtensionsTerrainRegionalSession
    local cal=RealismExtensionsTerrainAbsoluteSetterCalibration
    local rt=RealismExtensionsTerrainRuntime
    local W=RealismExtensionsTerrainFineDensityWitness
    if not m or m~=t.mission or m.missionInfo~=t.info or t.info.savegameDirectory~=t.dir
        or m.terrainRootNode~=t.reader.terrain or g_terrainNode~=t.reader.terrain
        or m.terrainSize~=t.reader.size or not finite(m.time) or m.time<t.last
        or not W or W.active~=t.witness or not A or not F or not tr or not tr.enabled()
        or not tr.isSinglePlayer() or A.active() or A.copyActive() or A.playtestPending()
        or (reg and reg.isSearching()) or not cal or cal.used
        or rt~=t.rt or rt.geometryJournal~=t.j or t.j.quarantined or not t.j.paidPairVerified
        or t.j.pendingCount~=0 or t.j.reservedObservationSlots~=0
        or next(t.j.pendingByVertex) or next(t.j.recoveryProofs) then return false end
    -- A plan can outlive its source during the clear interval. Only check
    -- admission before the first write, never interrupt a verified inverse.
    if not t.attempted then
        local eligible=false
        for _,entry in ipairs(t.witness.loaded) do
            if entry.patch==t.patch and not entry.revisited then eligible=true;break end
        end
        if not eligible then return false end
    end
    local c=F.runtimeContext(rt,t.counts.t.getDiagnostics())
    return c.server and c.shadow and c.writerIdle and c.trialIdle and c.workIdle
        and c.observersIntact() and c.contactClear and c.contactClear(t.x,t.z,math.max(6*t.j.unitM,5*t.reader.step),m.time)
        and same(t.counts,counters()) and A.scopeAllows(t.scope,t.mx,t.mz,t.j.unitM)
end
function R.abort(why)
    local t=R.trial
    R.trial=nil
    R.last="STOP "..tostring(why)
    if t and t.attempted then
        t.rt.nativeDamageQuarantined=true
        log(R.last.." AFTER_NATIVE_ATTEMPT; DISCARD_COPY; NO_RETRY")
    else log(R.last.." BEFORE_NATIVE_ATTEMPT") end
    return false,R.last
end
local function patchMatch(t,after)
    local W=RealismExtensionsTerrainFineDensityWitness
    local actual,why=W.readPatch(t.reader,t.patch)
    if not actual then return false,why end
    if #actual~=25 or #t.baseline~=25 then return false,"INCOMPLETE_PATCH" end
    for i=1,25 do
        local c,b=actual[i],t.baseline[i]
        if not c or not b or not finite(c.main) or not finite(b.main) then
            return false,"INCOMPLETE_PATCH"
        end
        local expected=after and i==t.cell.index and t.cell.targetRaw or b.raw
        if c.raw~=expected or math.abs(c.main-b.main)>0.00001 then
            if math.abs(c.main-b.main)>0.00001 and t.attempted then t.j:quarantine("FINE_REPLAY_MAIN_CHANGED") end
            return false,"RAW_OR_MAIN_CHANGED:"..i
        end
    end
    if t.rawOnly then
        t.lastRay=actual[t.cell.index].ray
        -- Ray evidence is optional for the raw experiment only. If a ray
        -- was available at baseline, returning to baseline must restore it.
        if not after then
            for i,c in ipairs(actual) do
                local b=t.baseline[i]
                if finite(b.ray) and (not finite(c.ray) or math.abs(c.ray-b.ray)>0.00005) then
                    return true,false
                end
            end
        end
        return true,true
    end
    local target=actual[t.cell.index]
    local ray=after and t.cell.targetRay or t.cell.beforeRay
    return true,finite(target.ray) and math.abs(target.ray-ray)<=0.00005
end
-- Both directions use the same checks. A receipt-free write must also
-- match the whole patch immediately, before the three timed scans begin.
local function writeCell(t,restoring)
    local c=t.cell
    local from,to=c.expectedRaw,c.targetRaw
    if restoring then from,to=to,from end
    local wrote,why,attempted=t.reader:writeLowSix(c.ix,c.iz,from,to,t.rawOnly)
    if wrote and why=="RAW_PATCH_CHECK_REQUIRED" then
        local ok,reason=patchMatch(t,not restoring)
        if not ok then return false,reason,true end
    end
    return wrote,why,attempted
end
function R.arm(confirmation,rawOnly)
    rawOnly=rawOnly==true
    if confirmation~="COPY" or R.trial or R.usedMission==g_currentMission then return false,"COPY_AND_UNUSED_REQUIRED" end
    local W,A=RealismExtensionsTerrainFineDensityWitness,RealismExtensionsTerrainCareerMainAdmission
    local s=W and W.active
    local rt=RealismExtensionsTerrainRuntime
    local j=rt and rt.geometryJournal
    local m=g_currentMission
    if not s or not m or not j or not A or not s.reader.writeLowSix then return false,"FINE_WITNESS_REQUIRED" end
    local scope,why=A.makeLocalScope(m,30)
    if not scope then return false,why end
    local plans,why=W.replayPlan(rawOnly)
    if not plans then return false,why end
    local F=RealismExtensionsTerrainRegionalPreflight
    local counts=counters()
    if not F or not counts then return false,"NATIVE_GUARD" end
    local context=F.runtimeContext(rt,counts.t.getDiagnostics())
    if not context.contactClear then return false,"CONTACT_OBSERVER_REQUIRED" end
    local best
    local nearBlocked=false
    for _,plan in ipairs(plans) do
        local patch
        for _,e in ipairs(s.loaded) do if e.patch.ix==plan.ix and e.patch.iz==plan.iz then patch=e.patch;break end end
        if patch then
            for _,cell in ipairs(plan.cells) do
                local raw,x,z=s.reader:read(cell.ix,cell.iz)
                if raw==cell.expectedRaw and finite(x) and finite(z) then
                    local mx,mz=math.floor(x/j.unitM+0.5),math.floor(z/j.unitM+0.5)
                    local distance=(scope.x-x)^2+(scope.z-z)^2
                    if A.scopeAllows(scope,mx,mz,j.unitM) then
                        if not context.contactClear(x,z,math.max(6*j.unitM,5*s.reader.step),m.time) then
                            nearBlocked=true
                        elseif not best or distance<best.distance then
                            best={cell=cell,patch=patch,x=x,z=z,mx=mx,mz=mz,distance=distance}
                        end
                    end
                end
            end
        end
    end
    if not best then return false,nearBlocked and "LOCAL_CELL_CONTACT_BLOCKED" or "NO_LOCAL_LOST_FINE_CELL" end
    local t=best
    t.rawOnly=rawOnly
    t.mission=m;t.info=m.missionInfo;t.dir=t.info.savegameDirectory;t.reader=s.reader;t.witness=s
    t.rt=rt;t.j=j;t.scope=scope;t.counts=counts;t.last=m.time;t.started=m.time;t.state="CLEAR_INTERVAL"
    if not t.counts or not guard(t) then return false,"NATIVE_GUARD" end
    local actual=W.readPatch(t.reader,t.patch)
    local report=W.comparePatch(t.patch,actual)
    local eligible=false
    for _,c in ipairs(report and (rawOnly and report.rawCandidates or report.candidates) or {}) do if c.index==t.cell.index then eligible=true end end
    if not eligible then return false,"REFERENCE_CHANGED" end
    t.baseline=actual
    R.trial=t
    log(string.format("ARMED mode=%s cell=%d:%d raw=%d->%d world=(%.3f,%.3f)",rawOnly and "RAW_ROUNDTRIP" or "PHYSICAL_REPLAY",t.cell.ix,t.cell.iz,t.cell.expectedRaw,t.cell.targetRaw,t.x,t.z))
    return true,rawOnly and "FINE_RAW_ROUNDTRIP_ARMED" or "FINE_REPLAY_ARMED"
end
function R.update()
    local t=R.trial
    if not t then return end
    local now=g_currentMission and g_currentMission.time
    if not guard(t) then return R.abort("GUARD_CHANGED") end
    if now==t.last then return end
    t.last=now
    if t.state=="CLEAR_INTERVAL" then
        if now-t.started<500 then return end
        local ok,aligned=patchMatch(t,false)
        if not ok or not aligned then return R.abort("BASELINE_CHANGED") end
        if not guard(t) then return R.abort("PRE_SET_GUARD") end
        R.usedMission=t.mission -- never another native attempt this mission
        t.attempted=true
        local wrote,why,attempted=writeCell(t,false)
        if attempted==false then t.attempted=false end
        if not wrote then return R.abort(why) end
        t.state="SETTLING";t.writeTime=now;t.lastScan=now;t.agreements=0
        return
    end
    if now-t.writeTime>5000 then return R.abort(t.rawOnly and "RAW_ROUNDTRIP_TIMEOUT" or "DISPLACEMENT_RAY_TIMEOUT") end
    if now-t.lastScan<100 then return end
    t.lastScan=now
    local ok,aligned=patchMatch(t,t.state~="RESTORE_SETTLING")
    if not ok then return R.abort(aligned) end
    if aligned then t.agreements=t.agreements+1 else t.agreements=0 end
    if t.agreements>=3 then
        if not guard(t) then return R.abort("FINAL_GUARD") end
        if t.rawOnly then
            if t.state=="SETTLING" then
                t.setRay=t.lastRay
                log("RAW_SET_VERIFIED; restoring baseline")
                local wrote,why=writeCell(t,true)
                if not wrote then return R.abort("RAW_RESTORE_"..tostring(why)) end
                t.state="RESTORE_SETTLING";t.writeTime=now;t.lastScan=now;t.agreements=0
                return
            end
            local base=t.baseline[t.cell.index]
            log("RAW_SAMPLES mainM="..metres(base.main).." rayBeforeM="..metres(base.ray)
                .." raySetM="..metres(t.setRay).." rayRestoredM="..metres(t.lastRay))
            R.trial=nil;R.last="PASS_RAW_ROUNDTRIP_PHYSICAL_UNVERIFIED"
            log(R.last.." original 25-cell raw/MAIN envelope restored; no persistence or collision claim")
            return true,R.last
        end
        R.trial=nil;R.last="PASS_RAW_AND_DISPLACEMENT_RAY"
        log(R.last.." one cell; wheel collision and visual appearance still unverified")
        return true,R.last
    end
end
return R
