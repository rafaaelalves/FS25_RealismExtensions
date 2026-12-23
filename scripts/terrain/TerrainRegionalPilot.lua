-- Real wheel-demand -> bounded, collision-settled private DOWN pilot.
-- NOT wired to runtime or save. Caller must acquire explicit COPY session
-- permission, bind the map calibration and guard contacts/queue/mission.
-- Never use this private ledger as career ownership or retry a failed write.
RealismExtensionsTerrainRegionalPilot =
    RealismExtensionsTerrainRegionalPilot or {}
local P=RealismExtensionsTerrainRegionalPilot
P.VERSION=19
P.DEEP_MAX_STEPS=5
P.DEEP_MAX_REGION_STEPS=20
P.STRONG_MAX_STEPS=10
P.STRONG_MAX_REGION_STEPS=40
P.STRONG_GRADIENT=0.04
P.REGIONAL_RETRY_MS=5000
P.MAX_REGIONAL_OBSERVERS=4
-- Continuous playtest has a separate sparse parked roster. The only
-- active native transaction is still self.lease. Never evict a live
-- observer (including fractional or open-pass evidence) for fresh DOWN.
P.MAX_CONTINUOUS_OBSERVERS=128
local coordinator
P.CAREER_RECOVERY_WAIT_MS=1800000
local function finite(n)return type(n)=="number" and n==n and math.abs(n)~=math.huge end
local function key(x,z)return tostring(x)..":"..tostring(z) end
local function yes(fn,...)
    if type(fn)~="function" then return false end
    local ok,v=pcall(fn,...);return ok and v==true
end

local function newPilot(o,careerRuntime)
    if type(o)~="table" or o.explicitResearchPermission~=true
        or o.disposableSaveConfirmed~=true or type(o.verifyExclusive)~="function"
        or type(o.writeHeight)~="function" or type(o.scanRay)~="function"
        or type(o.getContext)~="function" or type(o.planner)~="table"
        or type(o.liveJournal)~="table" or type(o.region)~="table"
        or type(o.calibration)~="table" then return nil,"PILOT_COPY_CONTEXT_REQUIRED" end
    local F,J,B,D,S=RealismExtensionsTerrainRegionalPreflight,
        RealismExtensionsTerrainGeometryJournal,RealismExtensionsTerrainQuantizedHeightBudget,
        RealismExtensionsTerrainAbsoluteVertexCandidate,RealismExtensionsTerrainMainSettledSequence
    if not F or not J or not B or not D or not S then return nil,"PILOT_MODULES_UNAVAILABLE" end
    local live,planner,region=o.liveJournal,o.planner,o.region
    local authoritative=careerRuntime~=nil
    if authoritative and (careerRuntime~=RealismExtensionsTerrainRuntime
        or careerRuntime.geometryJournal~=live or careerRuntime.absoluteShadow~=planner
        or careerRuntime.absoluteHeightBudget~=nil or g_server==nil
        or o.multiVertex~=true) then return nil,"PILOT_AUTHORITATIVE_CONTEXT_REQUIRED" end
    local u=live.unitM
    local cal=o.calibration
    local q=cal.quantumM
    -- Explicit research calibration is caller-provided evidence, not a
    -- universal constant or a lattice inference. A runtime adapter must
    -- bind its actual source and mission identity; matching q alone is insufficient.
    if not finite(q) or q<0.003 or q>0.006 or cal.unitM~=u
        or cal.terrain~=live.terrain or type(cal.mapId)~="string"
        or cal.mapId=="" or type(cal.evidenceId)~="string" or cal.evidenceId==""
        or not yes(o.verifyExclusive) then return nil,"PILOT_CALIBRATION_REQUIRED" end
    local ctx=o.getContext()
    if type(ctx)~="table" or ctx.mapId~=cal.mapId or ctx.terrain~=cal.terrain then
        return nil,"PILOT_MAP_CALIBRATION_MISMATCH" end
    local resume=authoritative and o.resumePersisted==true
    local fixture=o.recoveryFixture==true
    if fixture then
        local a=RealismExtensionsTerrainCareerMainAdmission
        local session=a and a.copySession
        if not authoritative or resume or not session or session.fixture~=true
            or not session.scope or session.candidate~=region or session.rt~=careerRuntime
            or not a.scopeAllows(session.scope,region.regionIx,region.regionIz,u) then
            return nil,"PILOT_EXPLICIT_LOCAL_FIXTURE_REQUIRED"
        end
    end
    local reentry=o.reentry==true
    if reentry then
        local a=RealismExtensionsTerrainCareerMainAdmission
        local session=a and a.copySession
        if not authoritative or resume or fixture or not coordinator or not session
            or not session.multi or session.coordinator~=coordinator or session.rt~=careerRuntime then
            return nil,"PILOT_REENTRY_COPY_REQUIRED"
        end
    end
    local multi=o.multiVertex==true
    local admission=RealismExtensionsTerrainCareerMainAdmission
    local session=admission and admission.copySession
    local deep=authoritative and multi and not fixture and coordinator~=nil
        and session and session.multi==true and session.deep==true
        and session.coordinator==coordinator and session.rt==careerRuntime
    -- Stronger profile is a separate explicit copied-save opt-in.
    -- No global slope relaxation for ordinary pilot, fixture or manual COPY.
    local strong=deep and coordinator.indexed and session.strong==true
    local gradient=strong and P.STRONG_GRADIENT or 0.02
    local function extraFunding(ix,iz,i)
        if i<=P.DEEP_MAX_STEPS then return true end
        if not strong then return false end
        local r=planner:projectMain(ix,iz)
        return r and not r.majorityShallow and finite(r.sweptCoverage01)
            and r.sweptCoverage01>=planner.minMainCellCoverage01
            and finite(r.sweptProjectedDepthM) and r.sweptProjectedDepthM>=i*q
    end
    local f
    if not resume then
    -- Re-run preflight now, not a previously logged snapshot.
    f=F.inspect(planner,region,live,ctx,fixture,reentry,deep==true,gradient)
    if f.state~="RESEARCH_PLAN_ONLY" then
        return nil,"PILOT_PREFLIGHT_"..tostring(f.reason)
    end
    -- Decimal console input may differ from 255/65535 by floating-point
    -- serialization only. Do not widen the physical measurement contract.
    if not finite(f.hypothesisQuantumM) or math.abs(f.hypothesisQuantumM-q)>1e-12 then
        return nil,"PILOT_LOCAL_CALIBRATION_MISMATCH"
    end
    -- The planner and executor must use the same exact canonical q.
    q=f.hypothesisQuantumM
    end
    -- Recovery of already sealed deeper debt must remain possible under
    -- any explicit career COPY, even if the new DOWN profile is shallow.
    local maxVertexSteps=strong and P.STRONG_MAX_STEPS or deep and P.DEEP_MAX_STEPS or 2
    -- Restore and recover every supported paid chain even after switching
    -- back to standard COPY. This is not permission to add new depth.
    local maxRegionSteps=(resume or strong) and P.STRONG_MAX_REGION_STEPS
        or deep and P.DEEP_MAX_REGION_STEPS or 8
    -- The existing single-rut agricultural handoff must not receive a
    -- multi-vertex ledger until its own admission contract is extended.
    if multi and o.requireTwoSteps then return nil,"PILOT_MULTI_HANDOFF_NOT_AVAILABLE" end
    local self=setmetatable({state="READY",calls=0,settled=0,points={},grid={},
        q=q,unit=u,live=live,planner=planner,region=region,selected={},multi=multi,
        terrain=live.terrain,mapId=cal.mapId,started=ctx.nowMs,
        maxDurationMs=60000,authorizesProductionWrite=false,discardCopy=true,
        authoritative=authoritative,careerRuntime=careerRuntime,initialObservationCount=live.observationCount,
        recoveryFixture=fixture,reentry=reentry,deep=deep==true,strong=strong==true,gradient=gradient,maxVertexSteps=maxVertexSteps},
        {__index=P})
    local included,workKeys,restoreFences={},{},{}
    local v
    if resume then
        -- Read the authoritative paired state directly, not a cached
        -- report, old contact masks or an experimental ledger.
        local ix,iz=region.regionIx,region.regionIz
        if not live.paidPairVerified or not finite(ix) or not finite(iz)
            or ix~=math.floor(ix) or iz~=math.floor(iz)
            or math.abs(ix)>999996 or math.abs(iz)>999996
            or live.pendingCount~=0 or live.reservedObservationSlots~=0 then
            return nil,"PILOT_RESUME_PAIR_REQUIRED"
        end
        self.limit=0
        local count=0
        local savedQ
        for x=ix-3,ix+3 do for z=iz-3,iz+3 do
            local k=key(x,z)
            local y=live:getHeight(x*u,z*u)
            local owner,fence=live.observations[k],live.recoveryFences[k]
            if not finite(y) or live.pendingByVertex[k] or live.recoveryProofs[k] then
                return nil,"PILOT_RESUME_HALO_UNAVAILABLE:"..k
            end
            local point={key=k,x=x*u,z=z*u,ix=x,iz=z,y=y,original=y,
                owner=owner,fence=fence,calls=0,settled=0,cap=0}
            if owner or fence then
                local kind,row,steps,measured
                if fence then
                    if J.validPaidCompleted(fence) and not owner then
                        kind="completed";steps=0
                    elseif J.validPaidPartial(fence) and owner and owner.owned
                        and owner.preREHeightM==fence.originalY and owner.observedHeightM==y
                        and owner.x==point.x and owner.z==point.z then
                        -- Exact constant measured lattice increment only.
                        -- No rounding a residual up to fund another step.
                        local n=math.floor(fence.paidRemainingM/fence.paidLastRaiseM+0.5)
                        if n>=1 and n<=P.STRONG_MAX_STEPS
                            and math.abs(fence.paidRemainingM-n*fence.paidLastRaiseM)<=1e-12 then
                            kind="partial";steps=n;measured=fence.paidLastRaiseM
                        end
                    end
                    row=fence
                elseif J.validPaidDown(owner) and owner.paidSteps<=P.STRONG_MAX_STEPS then
                    kind="down";steps=owner.paidSteps;measured=owner.paidDepthM/steps;row=owner
                end
                if not kind or row.x~=point.x or row.z~=point.z
                    or row.observedHeightM~=y or math.abs(row.paidQuantumM-q)>1e-12
                    or (savedQ and savedQ~=row.paidQuantumM)
                    or (measured and (measured<0.003 or measured>row.paidQuantumM+1e-9
                        or math.abs(measured-row.paidQuantumM)>1e-6)) then
                    return nil,"PILOT_RESUME_UNCERTIFIED:"..k
                end
                savedQ=row.paidQuantumM
                point.original=fence and fence.originalY or owner.preREHeightM
                point.kind=kind;point.measured=measured;point.cap=steps
                included[k]=true
                if owner then count=count+1 end
                if fence then restoreFences[#restoreFences+1]=k end
                if steps>0 and math.abs(x-ix)<=1 and math.abs(z-iz)<=1 then
                    workKeys[k]=true
                    self.selected[#self.selected+1]=point
                    self.limit=self.limit+steps
                end
            end
            self.points[#self.points+1]=point;self.grid[k]=point
        end end
        if #self.selected<1 or #self.selected>4 or self.limit>maxRegionSteps then
            return nil,"PILOT_RESUME_TARGET_LIMIT"
        end
        q=savedQ;self.q=q
        self.initialObservationCount=live.observationCount-count
        self.vertex=self.selected[1];v=self.vertex
        self.resumed=true
    else
    for _,p in ipairs(f.snapshot.points) do
        local v={key=p.key,x=p.x,z=p.z,original=p.y,y=p.y,
            fence=reentry and live.recoveryFences[p.key] or nil}
        self.points[#self.points+1]=v;self.grid[v.key]=v
    end
    -- Choose one genuinely funded vertex. Max two quanta, only when both
    -- were supported by the actual model envelope. No artificial target,
    -- no summing fine-wheel samples, no expanding to unfunded neighbors.
    local best,single=nil,nil
    local funded=0
    for _,p in ipairs(f.snapshot.patch.points) do
        if p.steps>=(multi and 2 or 1) then
            funded=funded+1
            if not single or p.steps>single.steps or (p.steps==single.steps and p.key<single.key) then single=p end
            -- An isolated high target must not mask a lower funded
            -- connected pair elsewhere in the same 3x3 patch.
            local connected=not multi
            if multi then
                for _,n in ipairs(f.snapshot.patch.points) do
                    if n.steps>=2 and math.abs(n.ix-p.ix)+math.abs(n.iz-p.iz)==1 then
                        connected=true;break
                    end
                end
            end
            if connected and (not best or p.steps>best.steps
                or (p.steps==best.steps and p.key<best.key)) then best=p end
        end
    end
    -- Explicit deep COPY only: a truly supported lone MAIN cell
    -- can straddle the artificial canonical 3x3 partition. Do not
    -- synthesize a neighbor. Keep isolated lowering at two quanta.
    if not best and deep and single then best=single;self.singleFallback=true end
    if not best then
        return nil,funded>0 and "PILOT_CONNECTED_SUPPORT_REQUIRED" or "PILOT_NO_FUNDED_VERTEX"
    end
    v=self.grid[best.key]
    if not v then return nil,"PILOT_VERTEX_OUTSIDE_HALO" end
    self.vertex=v
    -- Grow only an edge-connected set of genuinely funded targets.
    -- No interpolation into gaps, no arbitrary extra wheel width.
    -- Limit this explicit experiment to 4 vertices / 8 native steps.
    local targets={best}
    included[best.key]=true
    if multi then
        while #targets<4 do
            local nextTarget
            for _,p in ipairs(f.snapshot.patch.points) do
                if p.steps>=2 and not included[p.key] then
                    local touches=false
                    for _,a in ipairs(targets) do
                        if math.abs(a.ix-p.ix)+math.abs(a.iz-p.iz)==1 then touches=true;break end
                    end
                    if touches and (not nextTarget or p.steps>nextTarget.steps
                        or (p.steps==nextTarget.steps and p.key<nextTarget.key)) then nextTarget=p end
                end
            end
            if not nextTarget then break end
            targets[#targets+1]=nextTarget;included[nextTarget.key]=true
        end
        if #targets<2 and not self.singleFallback then return nil,"PILOT_CONNECTED_SUPPORT_REQUIRED" end
    end
    if reentry then
        -- First supported repeat lifecycle requires all completed fences
        -- in the guard halo to be actual funded targets. Never delete
        -- a fixed neighbor just to simplify recovery.
        for _,point in ipairs(self.points) do
            if point.fence and not included[point.key] then
                if not deep or not J.validPaidCompleted(point.fence)
                    or point.fence.paidQuantumM~=q or point.fence.originalY~=point.y then
                    return nil,"PILOT_REENTRY_FIXED_FENCE_UNSUPPORTED"
                end
                point.fixedCompleted=true
                included[point.key]=true
                restoreFences[#restoreFences+1]=point.key
            end
        end
    end
    self.limit=0
    for _,target in ipairs(targets) do
        local point=self.grid[target.key]
        if not point then return nil,"PILOT_VERTEX_OUTSIDE_HALO" end
        point.ix,point.iz=target.ix,target.iz
        -- The selected subset cannot rely on an unselected adjacent
        -- target to meet the gradient limit. Bound EVERY vertex by its
        -- worst-case zero-depth axial neighbor, then preserve all
        -- existing measured shape / collision checks per prefix.
        local axial=math.floor(gradient*u/q)
        if axial*q>gradient*u then axial=axial-1 end
        point.cap=math.min(self.singleFallback and 2 or maxVertexSteps,target.steps,deep and axial or maxVertexSteps)
        -- Never fund stronger increments from a legacy rectangle,
        -- majority-shallow projection or unrelated nearby volume.
        while point.cap>P.DEEP_MAX_STEPS and not extraFunding(point.ix,point.iz,point.cap) do
            point.cap=point.cap-1
        end
        if point.cap<(multi and 2 or 1) then return nil,"PILOT_SELECTED_DEPTH_UNSUPPORTED" end
        point.calls=0;point.settled=0;point.sequences={}
        self.limit=self.limit+point.cap
        self.selected[#self.selected+1]=point
        workKeys[point.key]=true
        -- Capture entire union of agricultural 7x7 halos BEFORE writing.
        for ix=target.ix-3,target.ix+3 do for iz=target.iz-3,target.iz+3 do
            local k=key(ix,iz)
            if not self.grid[k] then
                if live.observations[k] or live.recoveryFences[k]
                    or live.pendingByVertex[k] or live.recoveryProofs[k] then
                    return nil,"PILOT_SELECTED_HALO_NOT_FRESH:"..k
                end
                local x,z=ix*u,iz*u
                local y=live:getHeight(x,z)
                if not finite(y) then return nil,"PILOT_SELECTED_HALO_HEIGHT_UNAVAILABLE:"..k end
                local p={key=k,x=x,z=z,original=y,y=y}
                self.points[#self.points+1]=p;self.grid[k]=p
            end
        end end
    end
    if #self.points>(multi and 81 or 64) or self.limit>maxRegionSteps then return nil,"PILOT_UNION_HALO_LIMIT" end
    if o.requireTwoSteps==true and self.limit~=2 then return nil,"PILOT_TWO_FUNDED_STEPS_REQUIRED" end
    end
    local function at(p,dx,dz)
        return self.grid[key(math.floor(p.x/u+0.5)+dx,math.floor(p.z/u+0.5)+dz)]
    end
    local function shape(p,y)
        local dep=p.original-y
        if not finite(dep) or dep<0 or dep>0.10 then return false end
        for dx=-1,1 do for dz=-1,1 do
            if dx~=0 or dz~=0 then
                local n=at(p,dx,dz)
                if not n or math.abs(dep-(n.original-n.y))>gradient*u*math.sqrt(dx*dx+dz*dz) then return false end
            end
        end end
        local function relief(center,field)
            local a,b,c,d=at(center,-1,0),at(center,1,0),at(center,0,-1),at(center,0,1)
            if not a or not b or not c or not d then return nil,nil end
            local cy=center[field]
            local ax=(a[field]+b[field])*0.5
            local az=(c[field]+d[field])*0.5
            return math.max(0,ax-cy,az-cy),math.max(0,cy-ax,cy-az)
        end
        local old=p.y;p.y=y
        local concavity=relief(p,"y")
        local ok=concavity~=nil and concavity<=0.12
        if multi and ok then
            -- Lowering the middle can create a relative ridge next door.
            -- Check the affected axial relief at ALL five vertices,
            -- preserving the natural baseline rather than flattening it.
            for _,n in ipairs({p,at(p,-1,0),at(p,1,0),at(p,0,-1),at(p,0,1)}) do
                local hole,peak=relief(n,"y")
                local oldHole,oldPeak=relief(n,"original")
                if not hole or not oldHole or hole>math.max(0.12,oldHole)
                    or peak>math.max(gradient*u,oldPeak) then ok=false;break end
            end
        end
        p.y=old
        return ok
    end
    if not multi and not shape(v,v.original-self.limit*q) then return nil,"PILOT_SHAPE_UNSUPPORTED" end
    -- Do not publish a private ledger into a career after the fact.
    -- In the explicit career path ALL native candidates use the official
    -- journal from the first attempt; the temporary budget is session-local.
    self.j=authoritative and live or J.new(self.terrain,{unitM=u,maxObservations=81,maxRecoveryFences=multi and 4 or 1,
        sample=function(x,z)return live:getHeight(x,z) end})
    self.b=assert(B.new({quantumM=q,toleranceM=0.00005,
        clock=resume and function()
            local current=o.getContext()
            return current.nowMs
        end or nil}))
    if resume then
        for _,point in ipairs(self.points) do
            if included[point.key] then
                local ok,why
                if point.kind=="down" then ok,why=self.b:seedSettledPersisted(live,point.key)
                elseif point.kind=="partial" then ok,why=self.b:seedSettledPartial(live,point.key)
                else ok,why=self.b:seedSettledCompleted(live,point.key) end
                if not ok then return nil,why end
                point.item=self.b.entries[point.key]
            end
        end
    end
    local function context(allowed,after)
        local c=o.getContext()
        if type(c)~="table" or c.mapId~=self.mapId or c.terrain~=self.terrain
            or not finite(c.nowMs) or c.nowMs<self.started or c.nowMs-self.started>self.maxDurationMs
            or c.shadow~=true or c.server~=true or c.writerIdle~=true
            or c.trialIdle~=true or c.workIdle~=true
            or not yes(c.observersIntact) or not yes(c.contactClear,
                region.regionIx*u,region.regionIz*u,4.5*u,c.nowMs)
            or not yes(o.verifyExclusive)
            or live.quarantined~=false
            or (not authoritative and (live.pendingCount~=0 or live.reservedObservationSlots~=0))
            or (authoritative and (careerRuntime~=RealismExtensionsTerrainRuntime
                or careerRuntime.geometryJournal~=live or careerRuntime.absoluteShadow~=planner
                or careerRuntime.absoluteHeightBudget~=nil))
            or live.unitM~=u
            or live.terrain~=self.terrain or self.j.quarantined or self.b.quarantined then return false end
        for _,p in ipairs(self.selected) do
            if not yes(c.contactClear,p.x,p.z,4.5*u,c.nowMs) then return false end
        end
        local lock
        if authoritative and live.pendingCount~=0 then
            local v=self.activeVertex
            lock=v and live.pendingByLogicalKey[(self.work and not self.epochGrowth and "RECOVER:" or "ABS:")..v.key]
            if live.pendingCount~=1 or not lock or lock.journal~=live or lock.active~=true then return false end
        elseif authoritative and live.reservedObservationSlots~=0 then return false end
        for _,p in ipairs(self.points) do
            local changed=authoritative and p==allowed and live:getHeight(p.x,p.z)==after
            if (authoritative and not changed and live.observations[p.key]~=p.owner)
                or (not authoritative and live.observations[p.key]~=nil)
                or (authoritative and not changed and live.recoveryFences[p.key]~=p.fence)
                or (not authoritative and live.recoveryFences[p.key]~=nil)
                or live.recoveryProofs[p.key]~=nil
                or (live.pendingByVertex[p.key]~=nil and live.pendingByVertex[p.key]~=lock)
                or (live:getHeight(p.x,p.z)~=p.y
                    and (p~=allowed or live:getHeight(p.x,p.z)~=after)) then return false end
        end
        return true
    end
    local function idle()
        if not context() or self.j.pendingCount~=0 or self.j.reservedObservationSlots~=0
            or (not authoritative and (next(self.j.recoveryFences)~=nil or next(self.j.recoveryProofs)~=nil))
            or next(self.j.pendingByVertex)~=nil then return false end
        local count,total=0,0
        for _,p in ipairs(self.points) do
            local owner,item=self.j.observations[p.key],self.b.entries[p.key]
            total=total+(p.calls or 0)
            if (p.calls or 0)==0 then
                if owner or item then return false end
            else
                count=count+1
                local paid=p.paid
                if not owner or not item or not paid or owner~=p.owner or item~=p.item
                    or owner.owned~=true or owner.x~=p.x or owner.z~=p.z
                    or owner.preREHeightM~=p.original or owner.observedHeightM~=p.y
                    or item.mode~="TARGET" or item.pending or item.recoveryEpochPending
                    or (item.epochTicket and not (reentry and p.calls==1 and p.settled==0
                        and item.regionalReentry and item.regionalReentry.fence==p.fence))
                    or item.committedM~=p.original-p.y
                    or item.demandTargetM~=paid.target or item.debtM~=paid.debt
                    or item.authorizedTargetM~=paid.authorized then return false end
            end
        end
        if count+(authoritative and self.initialObservationCount or 0)~=self.j.observationCount
            or total~=self.calls then return false end
        if not authoritative then
            for k in pairs(self.j.observations) do if not included[k] then return false end end
        end
        for k in pairs(self.b.entries) do if not included[k] then return false end end
        return true
    end
    -- Growth is a cumulative projection, not another independent rut
    -- depth. Require new supported raster volume since the last paid
    -- settlement AND sufficient total projected depth for the next q.
    -- Only the full-support path can deepen the majority-shallow cap.
    local function freshGrowth(p,i)
        if not finite(p.growthBaseline) or not finite(i)
            or i>maxVertexSteps or i*q>gradient*u or i*q>0.10 then return false end
        local projected=planner:projectMain(p.ix,p.iz)
        return projected and not projected.majorityShallow
            and projected.sweptCoverage01>=planner.minMainCellCoverage01
            and finite(projected.sweptProjectedDepthM)
            and projected.sweptProjectedDepthM-p.growthBaseline>=q
            and projected.sweptProjectedDepthM>=i*q
    end
    local function funded(p,i)
        if not extraFunding(p.ix,p.iz,i) then return false end
        if self.growing and (self.growing~=p or not freshGrowth(p,i)) then return false end
        local patch
        if fixture then
            local a=RealismExtensionsTerrainCareerMainAdmission
            local session=a and a.copySession
            if not session or not session.fixture or not session.scope or session.rt~=careerRuntime then return false end
            patch=F.fixturePatch(region.regionIx,region.regionIz,u,q)
        else patch=planner:planMainPatch(region.regionIx,region.regionIz,1,q,gradient) end
        if not patch then return false end
        for _,a in ipairs(patch.points) do
            if a.key==p.key then return a.steps>=i and a.targetDepthM>=i*q end
        end
        return false
    end
    -- Fair, layer-by-layer admission. All selected neighbors receive
    -- their first funded increment before any receives a second.
    -- Re-check shape against measured heights for every prefix.
    local function selectNext()
        local best
        for _,p in ipairs(self.selected) do
            if p.calls<p.cap and (not best or p.calls<best.calls) then best=p end
        end
        return best
    end
    function self:arm()
        local p=selectNext()
        if not p or self.calls>=self.limit or not idle() or not funded(p,p.calls+1) then
            return false,"PILOT_DEMAND_OR_REFERENCE_CHANGED"
        end
        local i,total=p.calls+1,self.calls+1
        local before=p.y
        local after=before-(p.measured or q)
        if not shape(p,after) then return false,"PILOT_STEP_SHAPE" end
        local makeSequence=authoritative and function(opts)return S.newCareer(opts,careerRuntime,live) end or S.new
        local seq,why=makeSequence({unitM=u,quantumM=q,
            steps={{x=p.x,z=p.z,beforeY=before,afterY=after,direction="DOWN"}},
            measuredSingleDown=i==1,explicitResearchPermission=true,
            disposableSaveConfirmed=true,privateLedgerConfirmed=not authoritative,
            verifyExclusive=idle,readHeight=function(x,z)return live:getHeight(x,z) end,
            scanRay=o.scanRay,applyVerifiedStep=function(step)
                if not idle() or not funded(p,i) or step.beforeY~=before then
                    return nil,"PILOT_DEMAND_OR_REFERENCE_CHANGED" end
                local candidate,err=D.new({journal=self.j,budget=self.b,explicitWrite=true,
                    verifyExclusive=context,writeHeight=function(x,z,target)
                        if self.calls~=total-1 or p.calls~=i-1 or x~=p.x or z~=p.z
                            or target~=before-0.75*q or not context() or not funded(p,i) then return false end
                        if authoritative then
                            -- Capture exact footprint before native call,
                            -- including cells that may not move on readback.
                            local footprint={}
                            for dx=-1,1 do for dz=-1,1 do
                                local n=at(p,dx,dz)
                                if not n then return false end
                                footprint[#footprint+1]={key=n.key,x=n.x,z=n.z,beforeY=n.y}
                            end end
                            self.unsettledFootprint=footprint
                        end
                        self.calls=self.calls+1
                        return o.writeHeight(x,z,target)
                    end})
                if not candidate then return nil,err end
                local ticket
                if reentry and i==1 and p.fence then
                    local why
                    ticket,why=self.b:authorizeRegionalReentry(self,p)
                    if not ticket then return nil,why end
                end
                local receipt,reason=candidate:applyOne(p.x,p.z,i*q,"CUMULATIVE",ticket)
                if not receipt or not receipt.verified or self.calls~=total
                    or receipt.beforeY~=before or not finite(receipt.afterY) then
                    return nil,reason or "PILOT_RECEIPT_UNVERIFIED" end
                local measured=before-receipt.afterY
                if measured<0.003 or measured>q+0.000000001 or math.abs(measured-q)>0.000001
                    or (i>1 and (measured~=p.measured or receipt.afterY~=after))
                    or not shape(p,receipt.afterY) then return nil,"PILOT_MEASURED_STEP_UNSUPPORTED" end
                p.calls=i;p.measured=p.measured or measured
                p.y=receipt.afterY;p.owner=self.j.observations[p.key];p.item=self.b.entries[p.key]
                if not p.item then return nil,"PILOT_PAID_MISSING" end
                p.paid={target=p.item.demandTargetM,debt=p.item.debtM,
                    authorized=p.item.authorizedTargetM}
                if p==v then
                    self.measured=p.measured;self.owner=p.owner;self.item=p.item;self.paid=p.paid
                end
                if not idle() then return nil,"PILOT_POST_REFERENCE_CHANGED" end
                return receipt
            end})
        if not seq then return false,why end
        self.sequence=seq;self.activeVertex=p
        return true
    end
    self.idle=idle
    self.shape=function(y)return shape(v,y) end

    -- The already sealed, in-memory DOWN chain may be extended. Do not
    -- resurrect a recovery-only imported budget, a partial/completed
    -- recovery epoch or a singleton with a deliberately shallow cap.
    -- Any local work evidence (even subquantum) conservatively closes
    -- this first extension path. No agricultural credit is discarded.
    function self:canDeepen()
        return authoritative and self.coordinator and self.coordinator.indexed
            and deep and not resume and not reentry and not fixture
            and not self.epochExtended and #restoreFences==0
            and not self.singleFallback and #self.selected>=2
            and self.state=="WAIT_WORK" and not self.sequence
            and (self.workEvents or 0)==0 and self.recoveryCalls==0
            and self.recoverySettled==0 and self.limit<maxRegionSteps
    end
    function self:canEpochDeepen()
        return authoritative and self.coordinator and self.coordinator.indexed
            and deep and not fixture and not reentry
            and (resume or (self.recoverySettled or 0)>0 or self.epochExtended)
            and self.state=="WAIT_WORK" and not self.sequence
            and self.limit<maxRegionSteps
            and self.work and self.work.canBeginGrowth(self.j,self.b)
    end
    function self:epochGrowthFunding(p,steps,delta)
        if not finite(p.epochBaseline) or not finite(steps) or steps<1 or steps>=maxVertexSteps
            or not finite(p.measured) or (steps+1)*p.measured>gradient*u
            or (steps+1)*p.measured>0.10 or not extraFunding(p.ix,p.iz,steps+1) then return false end
        local r=planner:projectMain(p.ix,p.iz)
        return r and not r.majorityShallow
            and r.sweptCoverage01>=planner.minMainCellCoverage01
            and finite(r.sweptProjectedDepthM)
            and r.sweptProjectedDepthM-p.epochBaseline>=math.max(q,delta or q)
            and r.sweptProjectedDepthM>=(steps+1)*q
    end
    local function resetEpochBaselines()
        for _,p in ipairs(self.selected) do
            local r=planner:projectMain(p.ix,p.iz)
            p.epochBaseline=r and r.sweptProjectedDepthM or nil
        end
    end
    function self:epochDeepeningTarget()
        if not self:canEpochDeepen() then return nil end
        local best,steps
        for _,p in ipairs(self.selected) do
            if p.y<p.original and p.owner and p.measured then
                local n=math.floor((p.original-p.y)/p.measured+0.5)
                if math.abs(p.original-p.y-n*p.measured)<=1e-12
                    and (p.fence and J.validPaidPartial(p.fence) or not p.fence and J.validPaidDown(p.owner))
                    and self:epochGrowthFunding(p,n) and shape(p,p.y-p.measured)
                    and (not best or n<steps or (n==steps and p.key<best.key)) then best=p;steps=n end
            end
        end
        return best,steps
    end
    function self:deepeningTarget()
        if not self:canDeepen() then return self:epochDeepeningTarget() end
        local best
        for _,p in ipairs(self.selected) do
            if p.calls==p.cap and p.settled==p.cap and not p.fence
                and J.validPaidDown(p.owner) and p.owner.paidSteps==p.cap
                and freshGrowth(p,p.cap+1) and shape(p,p.y-p.measured)
                and funded(p,p.cap+1)
                and (not best or p.cap<best.cap or (p.cap==best.cap and p.key<best.key)) then best=p end
        end
        return best
    end
    function self:beginDeepening()
        if not self:canDeepen() then return false end
        local p=self:deepeningTarget()
        if not p or not idle() then return false end
        -- This is still the SAME pilot, original heights, budget and
        -- collision-settled receipts. Recheck fresh funding at arm and
        -- immediately before the setter, not just at admission.
        self.growing=p
        self.work=nil
        p.cap=p.cap+1
        self.limit=self.limit+1
        self.state="READY"
        return true
    end

    -- Same private ledger, no transfer to the authoritative runtime.
    -- Work may occur while contacts overlap. Only arming/applying/
    -- settling native UP requires idle work and clear contacts.
    function self:beginMultiRecovery(now)
        local W,Plan,Exec=RealismExtensionsTerrainWorkedPatchShadow,
            RealismExtensionsTerrainWorkedRecoveryPlanner,RealismExtensionsTerrainWorkedRecoveryExecutor
        if not multi or self.state~="READY_FOR_WORK" or not W or not Plan or not Exec
            or not finite(now) or now~=self.lastClock or not idle() then
            return false,"MULTI_RECOVERY_CONTEXT"
        end
        for _,p in ipairs(self.selected) do
            if p.settled~=p.cap or p.settled<2 or not J.validPaidDown(p.owner)
                or p.owner.paidSteps~=p.cap then return false,"MULTI_RECOVERY_PAID_REFERENCE" end
        end
        if authoritative then
            -- Completed neighbors are immutable references during DOWN,
            -- then seeded as zero-debt recovery-only references. Never
            -- grant a work target or credit to those fixed neighbors.
            for _,k in ipairs(restoreFences) do
                local ok,why=self.b:seedSettledCompleted(self.j,k)
                if not ok then return false,why end
                self.grid[k].item=self.b.entries[k]
            end
            self.work=W.newCareerObserver(careerRuntime,self.j,self.b,workKeys)
            if not self.work then return false,"MULTI_RECOVERY_OBSERVER_UNBOUND" end
            if #restoreFences>0 then
                local ok,why=self.work.restorePersistedRegion(self.j,restoreFences,self.b,now)
                if not ok then return false,why end
            end
        else self.work=W.newObserver({privateContinuation=true,multiContinuation=true}) end
        if authoritative and self.coordinator and self.coordinator.indexed
            and deep and not resume and not reentry and not fixture then
            for _,p in ipairs(self.selected) do
                if p.growthBaseline==nil or p==self.growing then
                    local report=planner:projectMain(p.ix,p.iz)
                    p.growthBaseline=report and report.sweptProjectedDepthM or nil
                end
            end
        end
        self.growing=nil
        self.workBoundary=now;self.recoveryCalls=0;self.recoverySettled=0
        self.preDamage={}
        for _,p in ipairs(self.points) do self.preDamage[p.key]=p.original end
        self.maxDurationMs=authoritative and P.CAREER_RECOVERY_WAIT_MS or 600000
        if authoritative then self.started=now end
        self.state="WAIT_WORK"
        return true,self.state
    end
    function self:observeMultiWork(op,passId)
        if self.state~="WAIT_WORK" or not finite(op and op.nowMs)
            or op.nowMs<=self.workBoundary then return nil,"MULTI_WORK_BOUNDARY" end
        local updates,why=self.work.observe(op,passId,self.j)
        self.workEvents=(self.workEvents or 0)+1
        if not updates then
            self.workRefusals=(self.workRefusals or 0)+1
            self.lastWorkRefusal=why
        else
            local hit=false
            for _,v in ipairs(updates) do
                local point=self.grid[v.key]
                if workKeys[v.key] and point and finite(v.coverage01) then
                    point.peakWorkCoverage=math.max(point.peakWorkCoverage or 0,v.coverage01)
                    hit=true
                end
            end
            if hit then self.workHitEvents=(self.workHitEvents or 0)+1 end
        end
        return updates,why
    end
    function self:closeMultiWork(vehicle,kind,summary)
        if self.state~="WAIT_WORK" or not finite(summary and summary.startedMs)
            or summary.startedMs<=self.workBoundary then return 0 end
        local count=self.work.closePass(vehicle,kind,summary)
        self.workClosedPasses=(self.workClosedPasses or 0)+1
        self.workCreditedVertices=(self.workCreditedVertices or 0)+count
        return count
    end
    local function recoveryLedger(rebaseCount)
        if self.j.quarantined or self.b.quarantined or self.j.pendingCount~=0
            or self.j.reservedObservationSlots~=0
            or (not authoritative and next(self.j.recoveryProofs)~=nil)
            or next(self.j.pendingByVertex)~=nil then return false end
        local n=0
        for _,p in ipairs(self.points) do
            local owner,item,fence=self.j.observations[p.key],self.b.entries[p.key],self.j.recoveryFences[p.key]
            if not included[p.key] then
                if owner or item or fence then return false end
            else
                if item~=p.item or item.pending or item.epochTicket
                    or item.committedM~=p.original-p.y
                    or owner~=p.owner or fence~=p.fence then return false end
                if p.y==p.original then
                    if owner or not fence or not fence.completed or not fence.trusted or not fence.accounted
                        or fence.observedHeightM~=p.y or fence.originalY~=p.original then return false end
                    if p~=self.activeVertex and not self.work.completedReference(self.j,p.key,self.b) then return false end
                else
                    n=n+1
                    if not owner or not owner.owned or owner.preREHeightM~=p.original
                        or owner.observedHeightM~=p.y then return false end
                    if fence then
                        if not self.work.partialReference(self.j,p.key,self.b)
                            or (p~=self.activeVertex and not J.validPaidPartial(fence)) then return false end
                    elseif not J.validPaidDown(owner) then return false end
                end
            end
        end
        if not rebaseCount and n+(authoritative and self.initialObservationCount or 0)~=self.j.observationCount then return false end
        if not authoritative then
            for k in pairs(self.j.observations) do if not included[k] then return false end end
            for k in pairs(self.j.recoveryFences) do if not included[k] then return false end end
        end
        for k in pairs(self.b.entries) do if not included[k] then return false end end
        return true
    end
    -- A parked observer retains local references and work credit, not a
    -- native write lease. Validate exact local halo independently of
    -- global activity; the existing global ledger checks resume on lease.
    local function localHalo()
        for _,p in ipairs(self.points) do
            if live:getHeight(p.x,p.z)~=p.y or live.observations[p.key]~=p.owner
                or live.recoveryFences[p.key]~=p.fence or live.pendingByVertex[p.key]
                or live.recoveryProofs[p.key] then return false end
        end
        return true
    end
    function self:parkRegional(c)
        if not authoritative or self.coordinator~=c or c~=coordinator
            or not c:owns(self) or self.state~="WAIT_WORK" or self.sequence
            or self.unsettledFootprint or not recoveryLedger() or not localHalo() then
            return false,"REGIONAL_PARK_REFUSED"
        end
        self.parkedCount=live.observationCount
        return true
    end
    function self:reacquireRegional(c,now)
        if not authoritative or self.coordinator~=c or c~=coordinator
            or not c:owns(self) or self.state~="WAIT_WORK" or self.sequence
            or self.unsettledFootprint or not finite(self.parkedCount)
            or not finite(now) or now<self.lastClock or now-self.started>self.maxDurationMs
            or (o.sessionValid and not yes(o.sessionValid)) or not recoveryLedger(true)
            or not localHalo() then return false,"REGIONAL_REACQUIRE_REFUSED" end
        -- Only the coordinator may account for count deltas from other
        -- *settled* leases. It checks its global expected count before grant.
        self.initialObservationCount=self.initialObservationCount+live.observationCount-self.parkedCount
        self.parkedCount=nil
        if not recoveryLedger() then return false,"REGIONAL_REBASE_REFUSED" end
        return true
    end
    -- One new DOWN on a paid remaining-depth epoch, retaining all
    -- other observer continuations. Never reopen the historical budget
    -- by ordinary requestTarget; authorize a one-shot sealed append.
    function self:armEpochGrowth(now)
        local p,steps=self:epochDeepeningTarget()
        if not p or not recoveryLedger() or not context() then return true,"WAIT_WORK" end
        local before=p.y;local after=before-p.measured
        self.epochGrowth={point=p,steps=steps,before=before}
        self.activeVertex=p
        local function guard()
            return context() and localHalo() and self.j.observationCount==self.coordinator.expectedCount
                and self.coordinator:idleJournal() and self.work.canBeginGrowth(self.j,self.b)
        end
        local seq,why=S.newCareer({unitM=u,quantumM=q,
            steps={{x=p.x,z=p.z,beforeY=before,afterY=after,direction="DOWN"}},
            explicitResearchPermission=true,disposableSaveConfirmed=true,
            verifyExclusive=guard,readHeight=function(x,z)return live:getHeight(x,z) end,
            scanRay=o.scanRay,applyVerifiedStep=function()
                if not guard() or not recoveryLedger() or not self:epochGrowthFunding(p,steps)
                    or not shape(p,after) then return nil,"CONTINUATION_GUARD" end
                local d,err=D.new({journal=self.j,budget=self.b,explicitWrite=true,
                    verifyExclusive=context,writeHeight=function(x,z,target)
                        if x~=p.x or z~=p.z or target~=before-0.75*q
                            or not context() or not self:epochGrowthFunding(p,steps) then return false end
                        local footprint={}
                        for dx=-1,1 do for dz=-1,1 do
                            local n=at(p,dx,dz)
                            if not n then return false end
                            footprint[#footprint+1]={key=n.key,x=n.x,z=n.z,beforeY=n.y}
                        end end
                        self.unsettledFootprint=footprint
                        self.calls=self.calls+1;p.calls=p.calls+1
                        return o.writeHeight(x,z,target)
                    end})
                if not d then return nil,err end
                local ticket,reason=self.b:authorizeRegionalContinuation(self,p)
                if not ticket then return nil,reason end
                local r,why=d:applyOne(p.x,p.z,p.item.authorizedTargetM,"CUMULATIVE",ticket)
                if not r or not r.verified or r.beforeY~=before or r.afterY~=after then
                    return nil,why or "CONTINUATION_RECEIPT" end
                p.y=after;p.owner=self.j.observations[p.key]
                return r
            end},careerRuntime,live)
        if not seq then self.epochGrowth=nil;self.activeVertex=nil;return true,"WAIT_WORK" end
        self.sequence=seq;self.state="GROWING"
        return true,self.state
    end
    function self:advanceEpochGrowth(now)
        local g=self.epochGrowth
        if not g or not self.sequence or not self.coordinator:owns(self)
            or not finite(now) or now<self.lastClock or now-self.started>self.maxDurationMs then
            return self:abort("CONTINUATION_CLOCK_CONTEXT") end
        if now==self.lastClock then return true,"SAME_UPDATE" end
        self.lastClock=now
        local ok,why=self.sequence:update(now)
        if not ok then return self:abort(why) end
        if self.sequence.state~="COMPLETE" then return true,self.state end
        local p=g.point
        local sealed,err=self.b:sealRegionalContinuation(self,p,self.sequence)
        if not sealed then return self:abort(err) end
        p.fence=nil;p.cap=p.cap+1;p.settled=p.settled+1
        self.limit=self.limit+1;self.settled=self.settled+1
        if not self.work.finishGrowth(self,p,now) then return self:abort("CONTINUATION_WORK_REBIND") end
        self.epochExtended=true
        resetEpochBaselines()
        self.epochGrowth=nil;self.unsettledFootprint=nil;self.sequence=nil;self.activeVertex=nil
        self.workBoundary=now;self.state="WAIT_WORK"
        if not recoveryLedger() then return self:abort("CONTINUATION_POST_LEDGER") end
        local st=self.j.stats
        st.mainSettledDownSteps=(st.mainSettledDownSteps or 0)+1
        st.mainProgressiveDownSteps=(st.mainProgressiveDownSteps or 0)+1
        st.mainContinuationDownSteps=(st.mainContinuationDownSteps or 0)+1
        self.coordinator.stats.progressiveDown=self.coordinator.stats.progressiveDown+1
        self.coordinator.stats.continuationDown=self.coordinator.stats.continuationDown+1
        self.recoveryGate="EPOCH_GROWTH_SETTLED"
        return true,"EPOCH_GROWTH_SETTLED"
    end
    function self:advanceMultiRecovery(now)
        if self.coordinator and not self.coordinator:owns(self) then return false,"REGIONAL_LEASE_REQUIRED" end
        if not finite(now) or now<self.lastClock or now-self.started>self.maxDurationMs then
            return self:abort("MULTI_RECOVERY_CLOCK")
        end
        if now==self.lastClock then return true,"SAME_UPDATE" end
        self.lastClock=now
        if not recoveryLedger() then return self:abort("MULTI_RECOVERY_LEDGER_CHANGED") end
        if authoritative and o.sessionValid and not yes(o.sessionValid) then
            return self:abort("CAREER_RECOVERY_SESSION_CHANGED")
        end
        if authoritative and not self.sequence and o.prepareRecovery then
            local ran,ready,why=pcall(o.prepareRecovery)
            if not ran or ready~=true then
                self.recoveryWaitDetail=ran and (why or "CLEAR_INTERVAL") or "PREPARE_EXCEPTION"
                return true,"WAIT_CLEAR_WORK_INTERVAL"
            end
        end
        self.recoveryWaitDetail=nil
        -- Work/contact activity is a waiting condition before arming.
        -- During settlement it is an actual exclusivity violation.
        if not context() then
            if self.sequence then return self:abort("MULTI_RECOVERY_CONTEXT_CHANGED") end
            for _,p in ipairs(self.points) do
                if live:getHeight(p.x,p.z)~=p.y
                    or live.observations[p.key]~=(authoritative and p.owner or nil)
                    or live.recoveryFences[p.key]~=(authoritative and p.fence or nil) or live.pendingByVertex[p.key]
                    or live.recoveryProofs[p.key] then return self:abort("MULTI_RECOVERY_HALO_CHANGED") end
            end
            return true,"WAIT_WORK_IDLE"
        end
        if self.sequence then
            local ok,why=self.sequence:update(now)
            if not ok then return self:abort(why) end
            if self.sequence.state=="COMPLETE" then
                local p=self.activeVertex
                local verified
                if p.y==p.original then
                    verified=self.b:sealSettledCompleted(self.j,p.key,self.sequence)
                        and self.work.confirmCompleted(self.j,p.key,self.b,self.sequence)
                else
                    verified=self.b:sealSettledPartial(self.j,p.key,self.sequence)
                end
                if not verified then return self:abort("MULTI_RECOVERY_SEAL_FAILED") end
                self.recoverySettled=self.recoverySettled+1
                -- Mission-local telemetry after authoritative seal only.
                if self.authoritative then
                    local st=self.j.stats
                    st.mainSettledUpSteps=(st.mainSettledUpSteps or 0)+1
                    if self.recoveryFixture then st.mainFixtureUpSteps=(st.mainFixtureUpSteps or 0)+1 end
                end
                self.unsettledFootprint=nil
                self.sequence=nil;self.activeVertex=nil
                self.workBoundary=now
                self.state="WAIT_WORK"
                if authoritative and self.coordinator and self.coordinator.indexed then resetEpochBaselines() end
                local remaining=false
                for _,target in ipairs(self.selected) do
                    if target.y~=target.original then remaining=true;break end
                end
                if not remaining then
                    self.state="COMPLETE"
                    if authoritative and not fixture and planner.prepareCompletedEpoch then
                        local opened,reason=planner:prepareCompletedEpoch(self.j,region.regionIx,region.regionIz)
                        self.completedEpochOpened=opened or 0
                        self.completedEpochReason=reason
                    end
                end
            end
            return true,self.state
        end
        if self.growthRequested then
            if self:beginDeepening() then return true,"GROWTH_ARMED" end
            if self:canEpochDeepen() then return self:armEpochGrowth(now) end
            return true,"WAIT_WORK"
        end
        local Plan,Exec=RealismExtensionsTerrainWorkedRecoveryPlanner,RealismExtensionsTerrainWorkedRecoveryExecutor
        local ix,iz=region.regionIx,region.regionIz
        -- Recovery must match the physically present, paid envelope,
        -- not the currently selected DOWN profile. Otherwise a narrow
        -- worked strip cannot finish next to a deeper unworked strip.
        -- Only a certified existing residual above the standard limit
        -- raises the recovery bound. Recompute after every settled UP.
        local recoveryGradient=0.02
        for _,v in ipairs(self.points) do
            if v.original-v.y>0.02*u and (J.validPaidDown(v.owner) or J.validPaidPartial(v.fence)) then
                recoveryGradient=P.STRONG_GRADIENT
                break
            end
        end
        local plan,why=Plan.plan(self.j,ix,iz,1,q,recoveryGradient,1,self.work,self.preDamage,true)
        if not plan then return self:abort(why) end
        if #plan.steps==0 then
            local blocker=plan.blockers and plan.blockers[1]
            self.recoveryWaitDetail=plan.state..(blocker and (":"..blocker.key..":"..blocker.reason) or "")
            return true,"WAIT_FUNDED_PASS"
        end
        local step=plan.steps[1]
        local p=self.grid[step.key]
        if not p or not workKeys[p.key] or self.recoveryCalls>=self.limit or not p.measured then
            return self:abort("MULTI_RECOVERY_TARGET_UNVERIFIED")
        end
        local before=p.y
        if step.plowRaiseM and step.plowRaiseM~=p.measured then
            return self:abort("MULTI_PLOW_STEP_CHANGED")
        end
        local after=step.measuredTerminal and p.original or before+p.measured
        local function guard()return context() and recoveryLedger() end
        local makeSequence=authoritative and function(opts)return S.newCareer(opts,careerRuntime,live) end or S.new
        local seq,err=makeSequence({unitM=u,quantumM=q,
            steps={{x=p.x,z=p.z,beforeY=before,afterY=after,direction="UP"}},
            explicitResearchPermission=true,disposableSaveConfirmed=true,privateLedgerConfirmed=not authoritative,
            verifyExclusive=guard,readHeight=function(x,z)return live:getHeight(x,z) end,
            scanRay=o.scanRay,applyVerifiedStep=function()
                if not guard() then return nil,"MULTI_RECOVERY_GUARD" end
                local makeExec=authoritative and function(opts)return Exec.newCareer(opts,careerRuntime) end or Exec.new
                local exec,why=makeExec({journal=self.j,budget=self.b,quantumM=q,ix=ix,iz=iz,radius=1,
                    gradient=recoveryGradient,maxCalls=1,observer=self.work,preDamage=self.preDamage,
                    allowMeasuredTerminal=true,continuationClock=function()return self.lastClock end,
                    explicitResearchPermission=true,disposableSaveConfirmed=true,privateLedgerConfirmed=not authoritative,
                    verifyExclusive=function()return context(p,after) end,
                    writeHeight=function(x,z,target)
                        if x~=p.x or z~=p.z or live:getHeight(x,z)~=before
                            or not context() then return false end
                        if authoritative then
                            local footprint={}
                            for dx=-1,1 do for dz=-1,1 do
                                local n=at(p,dx,dz)
                                if not n then return false end
                                footprint[#footprint+1]={key=n.key,x=n.x,z=n.z,beforeY=n.y}
                            end end
                            self.unsettledFootprint=footprint
                        end
                        self.recoveryCalls=self.recoveryCalls+1
                        return o.writeHeight(x,z,target)
                    end})
                if not exec then return nil,why end
                local out=exec:run()
                local receipt=out and out.receipts[1]
                if not out or out.state~="VERIFIED_PREFIX" or out.calls~=1 or not receipt
                    or receipt.key~=p.key or receipt.beforeY~=before or receipt.afterY~=after then
                    return nil,"MULTI_RECOVERY_RECEIPT_UNVERIFIED"
                end
                p.y=after;p.owner=self.j.observations[p.key];p.fence=self.j.recoveryFences[p.key]
                if not guard() then return nil,"MULTI_RECOVERY_POST_GUARD" end
                return receipt.candidateReceipt
            end})
        if not seq then return self:abort(err) end
        self.sequence=seq;self.activeVertex=p;self.state="RECOVERING"
        return true,self.state
    end
    if resume then
        local W=RealismExtensionsTerrainWorkedPatchShadow
        if not W then return nil,"PILOT_RESUME_WORK_UNAVAILABLE" end
        self.work=W.newCareerObserver(careerRuntime,live,self.b,workKeys)
        if not self.work then return nil,"PILOT_RESUME_OBSERVER_UNAVAILABLE" end
        if #restoreFences>0 then
            local ok,why=self.work.restorePersistedRegion(live,restoreFences,self.b,ctx.nowMs)
            if not ok then return nil,why end
        end
        self.workBoundary=ctx.nowMs;self.lastClock=ctx.nowMs
        self.recoveryCalls=0;self.recoverySettled=0
        self.maxDurationMs=P.CAREER_RECOVERY_WAIT_MS
        self.state="WAIT_WORK"
        resetEpochBaselines()
        -- No historical halo snapshot is synthesized on reload.
        if not recoveryLedger() or not context() then return nil,"PILOT_RESUME_REFERENCE_CHANGED" end
    elseif not idle() then return nil,"PILOT_FRESH_REFERENCE_CHANGED" end
    return self
end
function P.new(o)return newPilot(o,nil) end
function P.newCareer(o,rt)
    if coordinator then return nil,"REGIONAL_COORDINATOR_ACTIVE" end
    if type(o)=="table" and o.resumePersisted then return nil,"PILOT_RESUME_ENTRYPOINT_REQUIRED" end
    if not rt then return nil,"PILOT_AUTHORITATIVE_CONTEXT_REQUIRED" end
    return newPilot(o,rt)
end

function P.resumeCareer(o,rt)
    if coordinator then return nil,"REGIONAL_COORDINATOR_ACTIVE" end
    if not rt or type(o)~="table" then return nil,"PILOT_RESUME_PAIR_REQUIRED" end
    local opts={}
    for k,v in pairs(o) do opts[k]=v end
    opts.resumePersisted=true
    return newPilot(opts,rt)
end
function P:abort(why)
    if self.state=="BLOCKED" then return false,self.state end
    self.state="BLOCKED";self.reason=why
    if self.sequence then self.sequence:stop(why) end
    if self.authoritative then
        if self.unsettledFootprint then
            local ran,ok=pcall(self.j.denyUnsettledAbsolute,self.j,self.unsettledFootprint,why)
            if not ran or not ok then self.j:quarantine("CAREER_UNSETTLED_PROVENANCE_LOST") end
            self.unsettledFootprint=nil
        end
        -- This transaction cannot run again. Other settled regions remain
        -- valid; no global quarantine solely for a clean cancellation.
    else self.j:quarantine(why) end
    self.b.quarantined=true
    return false,why
end
function P:update(now)
    if self.coordinator and not self.coordinator:owns(self) then return false,"REGIONAL_LEASE_REQUIRED" end
    if self.state=="BLOCKED" or self.state=="READY_FOR_WORK" or self.state=="COMPLETE" then return false,self.state end
    if self.state=="GROWING" then
        local ok,accepted,why=pcall(self.advanceEpochGrowth,self,now)
        if not ok then return self:abort(tostring(accepted)) end
        return accepted,why
    end
    if self.state=="WAIT_WORK" or self.state=="RECOVERING" then
        local ok,accepted,why=pcall(self.advanceMultiRecovery,self,now)
        if not ok then return self:abort(tostring(accepted)) end
        self.recoveryGate=why
        return accepted,why
    end
    local function advance()
        if not finite(now) or (self.lastClock and now<self.lastClock)
            or now<self.started or now-self.started>self.maxDurationMs then return false,"PILOT_CLOCK_INVALID" end
        if self.lastClock==now then return true,"SAME_UPDATE" end
        self.lastClock=now
        if not self.idle() then return false,"PILOT_PRIVATE_REFERENCE_CHANGED" end
        if not self.sequence then
            local ok,why=self:arm()
            if not ok then return false,why end
            self.state="SETTLING"
            return true,self.state -- arm, never setter in same tick
        end
        local ok,why=self.sequence:update(now)
        if not ok then return false,why end
        if self.sequence.state=="COMPLETE" then
            local p=self.activeVertex
            p.sequences[#p.sequences+1]=self.sequence
            local sealed,err=self.b:sealSettledDown(self.j,p.key,p.sequences)
            if not sealed then return false,err end
            if self.reentry and p.fence then
                if self.j.recoveryFences[p.key]~=nil or p.item.epochTicket~=nil then
                    return false,"PILOT_REENTRY_SEAL_NOT_RETIRED"
                end
                p.fence=nil;p.paid.authorized=nil
                self.j.stats.mainReentryDownSteps=(self.j.stats.mainReentryDownSteps or 0)+1
            end
            p.settled=p.settled+1
            self.settled=self.settled+1
            if self.authoritative then
                local st=self.j.stats
                st.mainSettledDownSteps=(st.mainSettledDownSteps or 0)+1
                if self.growing then
                    st.mainProgressiveDownSteps=(st.mainProgressiveDownSteps or 0)+1
                    self.coordinator.stats.progressiveDown=self.coordinator.stats.progressiveDown+1
                end
                if self.recoveryFixture then st.mainFixtureDownSteps=(st.mainFixtureDownSteps or 0)+1 end
            end
            self.unsettledFootprint=nil
            self.sequence=nil;self.activeVertex=nil
            if self.calls==self.limit then self.state="READY_FOR_WORK"
            else self.state="READY" end
        end
        return true,self.state
    end
    local ok,accepted,why=pcall(advance)
    if not ok or not accepted then return self:abort(ok and why or tostring(accepted)) end
    return true,why
end
function P:status()
    local vertices={}
    for _,p in ipairs(self.selected) do
        local credit
        if self.work and p.y~=p.original then credit=self.work.previewCredit(self.j,p.key,self.q) end
        vertices[#vertices+1]={key=p.key,x=p.x,z=p.z,calls=p.calls,settled=p.settled,
            plannedCalls=p.cap,depthM=p.original-p.y,
            peakWorkCoverage=p.peakWorkCoverage or 0,creditM=credit and credit.creditM or 0,
            creditPasses=credit and credit.passes or 0}
    end
    return {state=self.state,reason=self.reason,key=self.vertex.key,recoveryFixture=self.recoveryFixture,
        selectedVertices=#vertices,vertices=vertices,
        recoveryCalls=self.recoveryCalls or 0,recoverySettled=self.recoverySettled or 0,
        nativeCalls=self.calls,settled=self.settled,plannedCalls=self.limit,
        measuredDepthM=self.vertex.original-self.vertex.y,
        recoveryGate=self.recoveryGate,recoveryWaitDetail=self.recoveryWaitDetail,workEvents=self.workEvents or 0,
        workHitEvents=self.workHitEvents or 0,workRefusals=self.workRefusals or 0,
        lastWorkRefusal=self.lastWorkRefusal,workClosedPasses=self.workClosedPasses or 0,
        workCreditedVertices=self.workCreditedVertices or 0,
        workRejectedCredits=self.work and self.work.stats.creditRejected or 0,
        remainingMs=math.max(0,self.maxDurationMs-((self.lastClock or self.started)-self.started)),
        authorizesProductionWrite=false,discardCopy=true}
end
-- Explicit copied-career research coordinator. Not automatically armed
-- by Core or console. Every pilot is constructed from fresh input under
-- the same sole lease; parked observers cannot invoke native setters.
local C={}
function P.currentCoordinator()return coordinator end
function P.newCoordinator(rt,confirmation,guard,continuous)
    local A=RealismExtensionsTerrainCareerMainAdmission
    local j=rt and rt.geometryJournal
    if coordinator or confirmation~="COPY" or not yes(guard) or g_server==nil
        or not rt or rt~=RealismExtensionsTerrainRuntime or rt.absoluteHeightBudget~=nil
        or not j or j.quarantined or j.paidPairVerified~=true
        or j.pendingCount~=0 or j.reservedObservationSlots~=0
        or (A and (A.transaction or A.copySession))
        or not g_currentMission or not g_currentMission.missionInfo
        or g_currentMission.missionInfo.isValid~=true
        or type(g_currentMission.missionInfo.mapId)~="string"
        or type(g_currentMission.missionInfo.savegameDirectory)~="string"
        or j.terrain~=g_currentMission.terrainRootNode
        or g_currentMission.missionInfo.isMultiplayer==true
        or (g_currentMission.missionDynamicInfo and g_currentMission.missionDynamicInfo.isMultiplayer==true) then
        return nil,"REGIONAL_COPY_COORDINATOR_CONTEXT"
    end
    local c=setmetatable({rt=rt,j=j,mission=g_currentMission,info=g_currentMission.missionInfo,
        observations=j.observations,fences=j.recoveryFences,guard=guard,
        map=g_currentMission.missionInfo.mapId,directory=g_currentMission.missionInfo.savegameDirectory,
        terrain=j.terrain,planner=rt.absoluteShadow,writer=rt.writer,
        entries={},count=0,serial=0,expectedCount=j.observationCount,
        indexed=continuous==true,workIndex={},
        observerLimit=continuous==true and P.MAX_CONTINUOUS_OBSERVERS or P.MAX_REGIONAL_OBSERVERS,
        stats={started=0,parked=0,reacquired=0,completed=0,overlaps=0,refused=0,
            deferred=0,expired=0,workDispatches=0,workEvents=0,peakObservers=0,progressiveDown=0,continuationDown=0}}, {__index=C})
    coordinator=c
    return c
end
function C:valid(forSave)
    local persistence=RealismExtensionsTerrainPersistence
    local directoryOK=self.info.savegameDirectory==self.directory
        or (forSave==true and persistence and persistence.isStagingForSource
            and persistence.isStagingForSource(self.info,self.directory))
    return coordinator==self and not self.closed and g_server~=nil
        and g_currentMission==self.mission and self.mission.missionInfo==self.info
        and self.info.isValid==true and self.info.mapId==self.map
        and directoryOK and self.mission.terrainRootNode==self.terrain
        and self.info.isMultiplayer~=true
        and not (self.mission.missionDynamicInfo and self.mission.missionDynamicInfo.isMultiplayer==true)
        and RealismExtensionsTerrainRuntime==self.rt and self.rt.geometryJournal==self.j
        and self.rt.absoluteHeightBudget==nil and self.rt.absoluteShadow==self.planner
        and self.rt.writer==self.writer and not self.rt.nativeDamageQuarantined
        and self.j.terrain==self.terrain and self.j.paidPairVerified==true
        and self.j.observations==self.observations
        and self.j.recoveryFences==self.fences and not self.j.quarantined and yes(self.guard,forSave==true)
end
function C:owns(p)return self.lease~=nil and self.lease.pilot==p and self:valid() end
function C:idleJournal()
    return self.j.pendingCount==0 and self.j.reservedObservationSlots==0
        and next(self.j.pendingByVertex)==nil and next(self.j.recoveryProofs)==nil
end
function C:close(why)
    if self.closed then return not self.j.quarantined end
    self.closed=true;self.reason=why
    for _,e in pairs(self.entries) do
        if e.pilot.state~="COMPLETE" then
            local ran=pcall(e.pilot.abort,e.pilot,why or "REGIONAL_COPY_CANCELLED")
            if not ran then self.j:quarantine("REGIONAL_ABORT_EXCEPTION") end
        end
    end
    self.entries={};self.workIndex={};self.count=0;self.lease=nil
    if coordinator==self then coordinator=nil end
    return not self.j.quarantined
end
function C:start(o,resume)
    if not self:valid() or self.lease or not self:idleJournal()
        or self.j.observationCount~=self.expectedCount or self.count>=self.observerLimit
        or type(o)~="table" or o.recoveryFixture or o.liveJournal~=self.j
        or o.planner~=self.rt.absoluteShadow or type(o.verifyExclusive)~="function"
        or type(o.sessionValid)~="function" or type(o.prepareRecovery)~="function" then
        return nil,"REGIONAL_START_REFUSED"
    end
    local e={};self.lease=e
    local opts={}
    for k,v in pairs(o) do opts[k]=v end
    opts.resumePersisted=resume==true
    opts.verifyExclusive=function()return self.lease==e and self:valid() and yes(o.verifyExclusive) end
    opts.sessionValid=function()return self:valid() and yes(o.sessionValid) end
    -- A previous clear interval is not transferable across leases.
    -- In addition to the caller's native counter/contact guard, require
    -- a fresh interval in this lease, even if it is immediately ready.
    opts.prepareRecovery=function()
        if self.lease~=e or not self:valid() then
            e.clearSince=nil;return false,"LEASE_CONTEXT"
        end
        local ran,ready,why=pcall(o.prepareRecovery)
        if not ran or ready~=true then
            e.clearSince=nil;return false,ran and why or "PREPARE_EXCEPTION"
        end
        local now=self.mission.time
        if not finite(now) then e.clearSince=nil;return false end
        e.clearSince=e.clearSince or now
        if now-e.clearSince<500 then return false,"LEASE_CLEAR_INTERVAL" end
        return true
    end
    local ran,p,why=pcall(newPilot,opts,self.rt)
    if not ran or not p then
        self.lease=nil;self.stats.refused=self.stats.refused+1
        return nil,ran and why or tostring(p)
    end
    for _,other in pairs(self.entries) do
        for _,point in ipairs(p.points) do
            if other.pilot.grid[point.key] then
                self.lease=nil;self.stats.overlaps=self.stats.overlaps+1
                return nil,"REGIONAL_HALO_OVERLAP"
            end
        end
    end
    self.serial=self.serial+1;e.serial=self.serial;e.pilot=p;e.turn=0
    p.coordinator=self;self.entries[e.serial]=e;self.count=self.count+1
    self.stats.started=self.stats.started+1
    self.stats.peakObservers=math.max(self.stats.peakObservers,self.count)
    if self.indexed then
        -- Selected target keys are unique: the complete halo overlap
        -- check above is unchanged. No geometry authority in this index.
        for _,v in ipairs(p.selected) do self.workIndex[v.key]=e end
    end
    return p
end
function C:remove(e)
    if self.entries[e.serial]~=e then return end
    for _,v in ipairs(e.pilot.selected) do
        if self.workIndex[v.key]==e then self.workIndex[v.key]=nil end
    end
    self.entries[e.serial]=nil;self.count=self.count-1
end
function C:park(e)
    local ok,why=e.pilot:parkRegional(self)
    if not ok then return false,why end
    self.expectedCount=self.j.observationCount;self.lease=nil
    -- A funded-but-blocked observer must not seize the slot every
    -- update. Give new admissions and other observers a bounded turn.
    if e.acquired and e.pilot.recoverySettled==e.startSettled then
        e.retryAfter=self.mission.time+P.REGIONAL_RETRY_MS
        self.stats.deferred=self.stats.deferred+1
    else e.retryAfter=nil end
    e.clearSince=nil;e.acquired=nil;e.startSettled=nil
    e.pilot.growthRequested=nil
    self.stats.parked=self.stats.parked+1
    -- Do not clear readiness here: a paid prefix may leave credit.
    -- The next due acquisition rechecks it against the current ledger.
    return true
end
-- One shared funding predicate for lease acquisition and scope drain.
-- A mere sub-quantum diagnostic is not a spendable recovery step.
local function funded(p)
    for _,v in ipairs(p.selected) do
        local credit=p.work.previewCredit(p.j,v.key,p.q)
        local terminal=credit and credit.terminalMeasuredCandidate
            and p.work.measuredTerminal(p.j,v.key,p.q,p.b)
        if credit and (credit.nominalWholeSteps>0 or terminal
            or (p.work.plowContinuation and p.work.plowContinuation(p.j,v.key,p.q,p.b))) then return true end
    end
    return false
end
function C:hasFundedRecovery()
    if not self:valid() then return false end
    for _,e in pairs(self.entries) do
        if e.pilot.state=="WAIT_WORK" and (not self.indexed or e.creditHint) and funded(e.pilot) then return true end
    end
    return false
end
function C:noteGrowth(ix,iz)
    if not self.indexed then return end
    for _,e in pairs(self.entries) do
        local r=e.pilot.region
        if r.regionIx==ix and r.regionIz==iz and (e.pilot:canDeepen() or e.pilot:canEpochDeepen()) then
            e.growthHint=true
            return
        end
    end
end
function C:step(now)
    if not self:valid() or not finite(now) or (self.lastClock and now<self.lastClock) then
        self:close("REGIONAL_CONTEXT_CHANGED");return false,self.reason
    end
    if self.lastClock==now then return true,"SAME_UPDATE" end
    self.lastClock=now
    if not self.lease then
        if not self:idleJournal() or self.j.observationCount~=self.expectedCount then
            self:close("REGIONAL_FOREIGN_LEDGER_CHANGE");return false,self.reason
        end
        local best
        for _,e in pairs(self.entries) do
            local p=e.pilot
            if now-p.started>p.maxDurationMs then
                p:abort("REGIONAL_WAIT_EXPIRED")
                self:remove(e)
                self.stats.expired=self.stats.expired+1
            elseif (not self.indexed or e.creditHint) and (not e.retryAfter or now>=e.retryAfter) then
                if funded(p) then
                    if not best or e.turn<best.turn or (e.turn==best.turn and e.serial<best.serial) then best=e end
                elseif self.indexed then
                    -- Sub-quantum evidence remains in the observer.
                    -- Only a newly closed pass can fund it again.
                    e.creditHint=false
                end
            end
        end
        -- Recovery has priority. A single bounded growth projection
        -- per second, only for a region with an actual model-growth hint.
        -- Blocked growth yields the same lease as blocked recovery.
        local growth=false
        if not best and self.indexed and now>=(self.nextGrowthCheck or 0) then
            local A=RealismExtensionsTerrainCareerMainAdmission
            local session=A and A.copySession
            if session and session.coordinator==self and not session.handoffRequested then
                local candidate
                for _,e in pairs(self.entries) do
                    if e.growthHint and (not e.retryAfter or now>=e.retryAfter)
                        and (not candidate or e.turn<candidate.turn
                            or (e.turn==candidate.turn and e.serial<candidate.serial)) then candidate=e end
                end
                if candidate then
                    self.nextGrowthCheck=now+1000
                    if candidate.pilot:deepeningTarget() then
                        best=candidate;growth=true
                    else candidate.growthHint=false end
                end
            end
        end
        if not best then return true,"WAIT_REGIONAL_WORK" end
        best.pilot.growthRequested=growth or nil
        self.lease=best;best.turn=now;best.acquired=now;best.clearSince=nil
        best.startSettled=best.pilot.recoverySettled;best.retryAfter=nil
        local ok,why=best.pilot:reacquireRegional(self,now)
        if not ok then self:close(why);return false,why end
        self.stats.reacquired=self.stats.reacquired+1
    end
    local e=self.lease
    local p=e.pilot
    local ran,ok,why=pcall(p.update,p,now)
    if not ran or not ok then
        self:close(ran and (p.reason or why) or tostring(ok));return false,self.reason
    end
    if p.state=="READY_FOR_WORK" then
        local grew=p.growing~=nil
        local began,reason=p:beginMultiRecovery(now)
        if not began then self:close(reason);return false,reason end
        local parked,reason=self:park(e)
        if not parked then self:close(reason);return false,reason end
        if grew then
            e.growthHint=true -- other selected vertices may have fresh growth
            e.retryAfter=nil
        end
    elseif p.state=="COMPLETE" then
        self.expectedCount=self.j.observationCount
        self:remove(e);self.lease=nil
        self.stats.completed=self.stats.completed+1
    elseif p.state=="WAIT_WORK" and not p.sequence then
        -- Release between settled UP increments. A clear interval may
        -- require several ticks; never hold the slot for an entire pass.
        if not e.acquired or why=="WAIT_FUNDED_PASS" or why=="WAIT_WORK" or why=="EPOCH_GROWTH_SETTLED" or now-e.acquired>=2500 then
            local parked,reason=self:park(e)
            if not parked then self:close(reason);return false,reason end
        end
    end
    return true,why
end
-- Same inclusive square-support bounding box as WorkedPatchShadow.
-- Spatial routing is only a prefilter: the observer still validates
-- actual geometry, coverage, pass identity, profile, travel and credit.
function C:workCandidates(op)
    if not self.indexed then return self.entries end
    local g=op and op.geometry
    if type(g)~="table" then return {} end
    for _,k in ipairs({"xs","zs","ux","uz","vx","vz"}) do
        if not finite(g[k]) or math.abs(g[k])>1e7 then return {} end
    end
    local u=self.j.unitM
    local x0,x1,x2,x3=g.xs,g.xs+g.ux,g.xs+g.vx,g.xs+g.ux+g.vx
    local z0,z1,z2,z3=g.zs,g.zs+g.uz,g.zs+g.vz,g.zs+g.uz+g.vz
    local lx,hx=math.ceil(math.min(x0,x1,x2,x3)/u-0.5),math.floor(math.max(x0,x1,x2,x3)/u+0.5)
    local lz,hz=math.ceil(math.min(z0,z1,z2,z3)/u-0.5),math.floor(math.max(z0,z1,z2,z3)/u+0.5)
    local n=(hx-lx+1)*(hz-lz+1)
    local W=RealismExtensionsTerrainWorkedPatchShadow
    if not finite(n) or n<=0 or not W or n>W.MAX_BBOX
        or math.max(math.abs(lx),math.abs(hx),math.abs(lz),math.abs(hz))>1e7 then return {} end
    local candidates={}
    for x=lx,hx do for z=lz,hz do
        local e=self.workIndex[key(x,z)]
        if e then candidates[e.serial]=e end
    end end
    return candidates
end
function C:observeWork(op,id)
    if not self:valid() then self:close("REGIONAL_CONTEXT_CHANGED");return nil,self.reason end
    local all={}
    self.stats.workEvents=self.stats.workEvents+1
    for _,e in pairs(self:workCandidates(op)) do
        if e.pilot.state=="WAIT_WORK" then
            self.stats.workDispatches=self.stats.workDispatches+1
            local ok,rows=pcall(e.pilot.observeMultiWork,e.pilot,op,id)
            if not ok then self:close(tostring(rows));return nil,self.reason end
            for _,row in ipairs(rows or {}) do all[#all+1]=row end
        end
    end
    return all
end
function C:closeWork(vehicle,kind,summary)
    if not self:valid() then self:close("REGIONAL_CONTEXT_CHANGED");return 0 end
    local count=0
    for _,e in pairs(self.entries) do
        if e.pilot.state=="WAIT_WORK" then
            local ok,n=pcall(e.pilot.closeMultiWork,e.pilot,vehicle,kind,summary)
            if not ok then self:close(tostring(n));return 0 end
            if n>0 then e.creditHint=true end
            count=count+n
        end
    end
    return count
end
return P
