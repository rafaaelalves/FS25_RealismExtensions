-- Explicit single-cell and reversible patch native FINE replay experiment, never production.
-- Current code/ray must equal the earlier natural baseline; exact saved
-- code is replayed, not an inferred depth. Collision must settle to the
-- observed saved ray independently for physical replay. Separate raw-only
-- round trip restores the original word and makes no physical claim.
-- Failure disarms all RE native edits.
RealismExtensionsTerrainFineDensityReplay={}
local R=RealismExtensionsTerrainFineDensityReplay
R.VERSION=5
local function finite(v)return type(v)=="number" and v==v and math.abs(v)<math.huge end
local function metres(v)return finite(v) and string.format("%.7f",v) or "NA" end
local function log(msg)print("RE FineReplay | "..msg.." COPY_RESEARCH_ONLY")end
function R.active()return R.trial~=nil end
function R.status()
    local t=R.trial
    if t and t.region then return t.state.." "..t.written.."/"..t.total end
    return t and t.state or R.last or "OFF"
end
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
local function notify(t,event,fallback,suffix)
    local m=t.mission
    if m~=g_currentMission or not m.hud or type(m.addIngameNotification)~="function"
        or not FSBaseMission or FSBaseMission.INGAME_NOTIFICATION_INFO==nil then return end
    local key="re_finePatch_"..event
    if g_i18n and type(g_i18n.getText)=="function" then
        local ok,msg=pcall(g_i18n.getText,g_i18n,key)
        if ok and type(msg)=="string" and msg~="" and msg~=key then fallback=msg end
    end
    pcall(m.addIngameNotification,m,FSBaseMission.INGAME_NOTIFICATION_INFO,fallback..(suffix or ""))
end
-- MAIN admission samples the surrounding parcel. Also check the exact
-- fine centers, including unchanged controls between those samples.
local function localPatch(scope,reader,p)
    if #p.cells~=25 then return false end
    for _,c in ipairs(p.cells) do
        local x=(c.ix+0.5)*reader.step-reader.size/2
        local z=(c.iz+0.5)*reader.step-reader.size/2
        if (x-scope.x)^2+(z-scope.z)^2>scope.radius^2
            or scope.manager:getFarmlandIdAtWorldPosition(x,z)~=scope.farmland then return false end
    end
    return true
end
local function sameBatch(batch,current)
    if not current or #batch~=#current or #batch<2 or #batch>25 then return false end
    for i,c in ipairs(batch) do
        if not same(c,current[i]) then return false end
    end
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
    -- A multi-cell operation must still own a live reference before
    -- every step, even when undoing the verified prefix.
    if t.batch and (t.info.isValid~=true or t.info.mapId~=t.witness.map or t.info.isMultiplayer==true
        or t.witness.loadedPair~=t.pair or t.witness.reader~=t.reader
        or not localPatch(t.scope,t.reader,t.patch)) then return false end
    if t.region then
        if not RealismExtensionsTerrainFineRegionalRestore.valid(t) then return false end
    elseif t.batch or not t.attempted then
        local eligible=false
        for _,entry in ipairs(t.witness.loaded) do
            if entry.patch==t.patch and not entry.revisited then eligible=true;break end
        end
        if not eligible then return false end
    end
    local c=F.runtimeContext(rt,t.counts.t.getDiagnostics())
    return c.server and c.shadow and c.writerIdle and c.trialIdle and c.workIdle
        and c.observersIntact() and c.contactClear and c.contactClear(t.x,t.z,t.clearance,m.time)
        and same(t.counts,counters()) and A.scopeAllows(t.scope,t.mx,t.mz,t.j.unitM)
end
function R.abort(why)
    local t=R.trial
    R.trial=nil
    R.last="STOP "..tostring(why)
    if t and t.attempted then
        t.rt.nativeDamageQuarantined=true
        if t.batch or t.region then notify(t,"stop","RE TESTE • Interrompido. Descarte a cópia sem salvar.") end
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
        local expected=t.batch and t.expected[i] or (after and i==t.cell.index and t.cell.targetRaw or b.raw)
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
function R.armRegion(confirmation)
    local m=g_currentMission
    if confirmation~="COPY" or R.trial or R.usedMission==m then return false,"COPY_AND_UNUSED_REQUIRED" end
    local A,F=RealismExtensionsTerrainCareerMainAdmission,RealismExtensionsTerrainRegionalPreflight
    local W,B=RealismExtensionsTerrainFineDensityWitness,RealismExtensionsTerrainFineRegionalRestore
    local w,rt=W and W.active,RealismExtensionsTerrainRuntime
    local counts=counters()
    if not B or not w or not rt or not rt.geometryJournal or not counts or not m
        or not w.reader.readRaw or not w.reader.writeLowSix or not A or not F then return false,"REGIONAL_NOT_READY" end
    local scope,why=A.makeLocalScope(m,30)
    if not scope then return false,why end
    local ctx=F.runtimeContext(rt,counts.t.getDiagnostics())
    if not ctx.contactClear then return false,"CONTACT_OBSERVER_REQUIRED" end
    local t={mission=m,info=m.missionInfo,dir=m.missionInfo.savegameDirectory,reader=w.reader,witness=w,
        rt=rt,j=rt.geometryJournal,scope=scope,counts=counts,last=m.time,started=m.time}
    local ready,reason=B.prepare(t,ctx)
    if not ready then return false,reason end
    if not guard(t) then return false,"NATIVE_GUARD" end
    R.trial=t
    local msg="FINE_RESTORE_ARMED cells="..t.total.." tiles="..#t.rows.." skipped="..t.skipped
    log(msg.." NO_AUTO_REVERSE")
    notify(t,"restoreStart","RE TESTE • Repondo a faixa. Aguarde parado e sem salvar.")
    return true,msg.." DO_NOT_MOVE_OR_SAVE"
end
function R.arm(confirmation,rawOnly,preview)
    preview=preview==true
    if preview and rawOnly~=true then return false,"RAW_ONLY_REQUIRED" end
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
    -- The selected cell may be a corner. Cover the entire diagonal.
    local clearance=math.max(6*j.unitM,5*s.reader.step)+(preview and math.sqrt(32)*s.reader.step or 0)
    for _,plan in ipairs(plans) do
        local patch
        for _,e in ipairs(s.loaded) do if e.patch.ix==plan.ix and e.patch.iz==plan.iz then patch=e.patch;break end end
        if patch and (not preview or (#plan.cells>=2 and localPatch(scope,s.reader,patch))) then
            for _,cell in ipairs(plan.cells) do
                local raw,x,z=s.reader:read(cell.ix,cell.iz)
                if raw==cell.expectedRaw and finite(x) and finite(z) then
                    local mx,mz=math.floor(x/j.unitM+0.5),math.floor(z/j.unitM+0.5)
                    local distance=(scope.x-x)^2+(scope.z-z)^2
                    if A.scopeAllows(scope,mx,mz,j.unitM) then
                        if not context.contactClear(x,z,clearance,m.time) then
                            nearBlocked=true
                        elseif not best or distance<best.distance then
                            best={cell=cell,patch=patch,x=x,z=z,mx=mx,mz=mz,distance=distance,clearance=clearance,
                                batch=preview and plan.cells or nil,pair=s.loadedPair}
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
    if preview then
        if not t.pair or not sameBatch(t.batch,report.rawCandidates) then return false,"PATCH_CHANGED" end
        t.applied=0;t.expected={}
        for i,c in ipairs(actual) do t.expected[i]=c.raw end
        t.location=string.format(" X %.2f / Z %.2f",(t.patch.ix+0.5)*s.reader.step-s.reader.size/2,
            (t.patch.iz+0.5)*s.reader.step-s.reader.size/2)
    end
    t.baseline=actual
    R.trial=t
    if preview then
        log("ARMED mode=PATCH_PREVIEW cells="..#t.batch..t.location)
        return true,"FINE_PATCH_PREVIEW_ARMED cells="..#t.batch..t.location.." DO_NOT_MOVE_OR_SAVE"
    end
    log(string.format("ARMED mode=%s cell=%d:%d raw=%d->%d world=(%.3f,%.3f)",rawOnly and "RAW_ROUNDTRIP" or "PHYSICAL_REPLAY",t.cell.ix,t.cell.iz,t.cell.expectedRaw,t.cell.targetRaw,t.x,t.z))
    return true,rawOnly and "FINE_RAW_ROUNDTRIP_ARMED" or "FINE_REPLAY_ARMED"
end
-- Always advance a verified prefix of the saved patch. Only that prefix
-- may be undone, in reverse order, while all 25 words remain as expected.
function R.cancel()
    local t=R.trial
    if not t or not t.batch or not t.attempted then return R.abort("USER_CANCELLED") end
    t.cancelled=true
    return true,"PATCH_RESTORE_REQUESTED; WAIT_FOR_RESULT; DO_NOT_SAVE"
end

local function patchStep(t,now)
    -- Inspect both saved payloads only at mutation boundaries, never
    -- while waiting for stability or idling during the preview.
    local state,pair=RealismExtensionsTerrainPersistence.inspectSavePair(t.info)
    if state~="MATCHED" or pair~=t.pair then return R.abort("PAIR_CHANGED") end
    local reverse=t.reversing
    local cell=t.batch[reverse and t.applied or t.applied+1]
    local from,to=cell.expectedRaw,cell.targetRaw
    if reverse then from,to=to,from end
    if not guard(t) then return R.abort("PATCH_PRE_WRITE_GUARD") end
    R.usedMission=t.mission
    t.attempted=true
    local wrote,why,attempted=t.reader:writeLowSix(cell.ix,cell.iz,from,to,true)
    if not wrote then
        if attempted==false and t.applied==0 then t.attempted=false end
        return R.abort(why)
    end
    t.expected[cell.index]=to
    t.applied=t.applied+(reverse and -1 or 1)
    local ok,reason=patchMatch(t,t.applied>0)
    if not ok then return R.abort(reason) end
    t.state=reverse and "PATCH_RESTORING" or "PATCH_APPLYING"
    t.writeTime=now;t.lastScan=now;t.agreements=0
end

local function updatePatch(t,now)
    if t.state=="CLEAR_INTERVAL" then
        if now-t.started<500 then return end
        local ok,aligned=patchMatch(t,false)
        if not ok or not aligned then return R.abort("BASELINE_CHANGED") end
        return patchStep(t,now)
    end
    if t.state=="PATCH_VISIBLE" then
        local finish=t.cancelled or now>=t.untilMs
        if not finish and now-t.lastScan<250 then return end
        t.lastScan=now
        local ok,why=patchMatch(t,true)
        if not ok then return R.abort(why) end
        if not finish then return end
        t.reversing=true
        return patchStep(t,now)
    end
    if now-t.writeTime>5000 then return R.abort("PATCH_SETTLE_TIMEOUT") end
    if now-t.lastScan<100 then return end
    t.lastScan=now
    local ok,aligned=patchMatch(t,t.applied>0)
    if not ok then return R.abort(aligned) end
    t.agreements=aligned and t.agreements+1 or 0
    if t.agreements<3 then return end
    if t.applied==0 then
        if not guard(t) then return R.abort("PATCH_FINAL_GUARD") end
        R.trial=nil
        R.last="PASS_PATCH_RESTORED_PHYSICAL_UNVERIFIED"
        log(R.last.." cells="..t.restoredCount.." cancelled="..tostring(t.cancelled==true))
        notify(t,"restored","RE TESTE • Valores iniciais conferidos. Saia sem salvar.")
        return true,R.last
    end
    if not t.reversing then
        t.restoredCount=t.applied
        if t.cancelled then t.reversing=true
        elseif t.applied==#t.batch then
            t.state="PATCH_VISIBLE";t.untilMs=now+15000
            log("PATCH_VISIBLE cells="..t.applied.." holdMs=15000 PHYSICAL_UNVERIFIED")
            notify(t,"preview","RE TESTE • Observe a faixa por 15 s. Não se mova nem salve.",t.location)
            return
        end
    end
    return patchStep(t,now)
end

function R.update()
    local t=R.trial
    if not t then return end
    local now=g_currentMission and g_currentMission.time
    if not guard(t) then return R.abort("GUARD_CHANGED") end
    if now==t.last then return end
    t.last=now
    if t.region then
        local ok,why=RealismExtensionsTerrainFineRegionalRestore.update(t,now,guard)
        if not ok then return R.abort(why) end
        if why=="COMPLETE" then
            R.trial=nil;R.last="PASS_REGIONAL_CODES_PHYSICAL_UNVERIFIED"
            log(R.last.." written="..t.written.." skipped="..t.skipped.." SESSION_ONLY")
            notify(t,"restoreDone","RE TESTE • Confira a faixa e saia sem salvar."," ("..t.written..")")
            return true,R.last
        end
        return
    end
    if t.batch then return updatePatch(t,now) end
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
