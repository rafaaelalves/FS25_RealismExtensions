-- Real wheel-demand -> bounded, collision-settled private DOWN pilot.
-- NOT wired to runtime or save. Caller must acquire explicit COPY session
-- permission, bind the map calibration and guard contacts/queue/mission.
-- Never use this private ledger as career ownership or retry a failed write.
RealismExtensionsTerrainRegionalPilot =
    RealismExtensionsTerrainRegionalPilot or {}
local P=RealismExtensionsTerrainRegionalPilot
P.VERSION=2
local function finite(n)return type(n)=="number" and n==n and math.abs(n)~=math.huge end
local function key(x,z)return tostring(x)..":"..tostring(z) end
local function yes(fn,...)
    if type(fn)~="function" then return false end
    local ok,v=pcall(fn,...);return ok and v==true
end

function P.new(o)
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
    -- Re-run preflight now, not a previously logged snapshot.
    local f=F.inspect(planner,region,live,ctx)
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
    local self=setmetatable({state="READY",calls=0,settled=0,points={},grid={},
        q=q,unit=u,live=live,planner=planner,region=region,settledDownSequences={},
        terrain=live.terrain,mapId=cal.mapId,started=ctx.nowMs,
        maxDurationMs=60000,authorizesProductionWrite=false,discardCopy=true},
        {__index=P})
    for _,p in ipairs(f.snapshot.points) do
        local v={key=p.key,x=p.x,z=p.z,original=p.y,y=p.y}
        self.points[#self.points+1]=v;self.grid[v.key]=v
    end
    -- Choose one genuinely funded vertex. Max two quanta, only when both
    -- were supported by the actual model envelope. No artificial target,
    -- no summing fine-wheel samples, no expanding to unfunded neighbors.
    local best=nil
    for _,p in ipairs(f.snapshot.patch.points) do
        if p.steps>0 and (not best or p.steps>best.steps
            or (p.steps==best.steps and p.key<best.key)) then best=p end
    end
    if not best then return nil,"PILOT_NO_FUNDED_VERTEX" end
    local v=self.grid[best.key]
    if not v then return nil,"PILOT_VERTEX_OUTSIDE_HALO" end
    self.vertex=v
    -- The agricultural executor uses a 7x7 halo CENTERED ON THE
    -- selected vertex, not on the original 3x3 region. Capture the
    -- union before any setter; never infer missing original heights
    -- after DOWN. A selected corner adds at most 15 vertices (64 total).
    for ix=best.ix-3,best.ix+3 do for iz=best.iz-3,best.iz+3 do
        local k=key(ix,iz)
        if not self.grid[k] then
            if live.observations[k]~=nil or live.recoveryFences[k]~=nil
                or live.pendingByVertex[k]~=nil or live.recoveryProofs[k]~=nil then
                return nil,"PILOT_SELECTED_HALO_NOT_FRESH:"..k
            end
            local x,z=ix*u,iz*u
            local y=live:getHeight(x,z)
            if not finite(y) then return nil,"PILOT_SELECTED_HALO_HEIGHT_UNAVAILABLE:"..k end
            local point={key=k,x=x,z=z,original=y,y=y}
            self.points[#self.points+1]=point;self.grid[k]=point
        end
    end end
    if #self.points>64 then return nil,"PILOT_UNION_HALO_LIMIT" end
    self.limit=math.min(2,best.steps)
    if o.requireTwoSteps==true and self.limit~=2 then return nil,"PILOT_TWO_FUNDED_STEPS_REQUIRED" end
    -- Keep the original 2% added gradient and 12cm concavity gate,
    -- including measured (rather than nominal) depth after each write.
    local function shape(y)
        local dep=v.original-y
        if not finite(dep) or dep<0 or dep>0.10 then return false end
        local ix,iz=best.ix,best.iz
        local function at(dx,dz)return self.grid[key(ix+dx,iz+dz)] end
        for dx=-1,1 do for dz=-1,1 do
            if dx~=0 or dz~=0 then
                local n=at(dx,dz)
                if not n or math.abs(dep-(n.original-n.y))>0.02*u*math.sqrt(dx*dx+dz*dz)
                    then return false end
            end
        end end
        return math.max((at(-1,0).y+at(1,0).y)*0.5-y,
            (at(0,-1).y+at(0,1).y)*0.5-y)<=0.12
    end
    if not shape(v.original-self.limit*q) then return nil,"PILOT_SHAPE_UNSUPPORTED" end
    self.j=J.new(self.terrain,{unitM=u,maxObservations=49,maxRecoveryFences=1,
        sample=function(x,z)return live:getHeight(x,z) end})
    self.b=assert(B.new({quantumM=q,toleranceM=0.00005}))
    local function context()
        local c=o.getContext()
        if type(c)~="table" or c.mapId~=self.mapId or c.terrain~=self.terrain
            or not finite(c.nowMs) or c.nowMs<self.started or c.nowMs-self.started>self.maxDurationMs
            or c.shadow~=true or c.server~=true or c.writerIdle~=true
            or c.trialIdle~=true or c.workIdle~=true
            or not yes(c.observersIntact) or not yes(c.contactClear,
                region.regionIx*u,region.regionIz*u,4.5*u,c.nowMs)
            or not yes(c.contactClear,v.x,v.z,4.5*u,c.nowMs)
            or not yes(o.verifyExclusive)
            or live.quarantined~=false or live.pendingCount~=0
            or live.reservedObservationSlots~=0 or live.unitM~=u
            or live.terrain~=self.terrain or self.j.quarantined or self.b.quarantined then return false end
        for _,p in ipairs(self.points) do
            if live.observations[p.key]~=nil or live.recoveryFences[p.key]~=nil
                or live.pendingByVertex[p.key]~=nil or live.recoveryProofs[p.key]~=nil
                or live:getHeight(p.x,p.z)~=p.y then return false end
        end
        return true
    end
    local function idle()
        if not context() or self.j.pendingCount~=0 or self.j.reservedObservationSlots~=0
            or self.j.observationCount~=(self.calls==0 and 0 or 1)
            or next(self.j.recoveryFences)~=nil or next(self.j.recoveryProofs)~=nil
            or next(self.j.pendingByVertex)~=nil then return false end
        for k in pairs(self.j.observations) do if k~=v.key then return false end end
        for k in pairs(self.b.entries) do if k~=v.key then return false end end
        local owner,item=self.j.observations[v.key],self.b.entries[v.key]
        if self.calls==0 then return owner==nil and item==nil end
        local paid=self.paid
        return owner==self.owner and item==self.item and owner and item and paid
            and owner.owned==true and owner.x==v.x and owner.z==v.z
            and owner.preREHeightM==v.original and owner.observedHeightM==v.y
            and item.mode=="TARGET" and not item.pending and not item.recoveryEpochPending
            and not item.epochTicket and item.committedM==v.original-v.y
            and item.demandTargetM==paid.target and item.debtM==paid.debt
            and item.authorizedTargetM==paid.authorized
    end
    local function funded(i)
        -- Recompute current broad projection before each native attempt.
        -- Tillage or other model removal may have invalidated demand.
        local patch=planner:planMainPatch(region.regionIx,region.regionIz,1,q,0.02)
        if not patch then return false end
        for _,p in ipairs(patch.points) do
            if p.key==v.key then return p.steps>=i and p.targetDepthM>=i*q end
        end
        return false
    end
    function self:arm()
        local i=self.calls+1
        if i>self.limit or not idle() or not funded(i) then return false,"PILOT_DEMAND_OR_REFERENCE_CHANGED" end
        local before=v.y
        local after=before-(self.measured or q)
        if not shape(after) then return false,"PILOT_STEP_SHAPE" end
        local seq,why=S.new({unitM=u,quantumM=q,
            steps={{x=v.x,z=v.z,beforeY=before,afterY=after,direction="DOWN"}},
            measuredSingleDown=i==1,explicitResearchPermission=true,
            disposableSaveConfirmed=true,privateLedgerConfirmed=true,
            verifyExclusive=idle,readHeight=function(x,z)return live:getHeight(x,z) end,
            scanRay=o.scanRay,applyVerifiedStep=function(step)
                if not idle() or not funded(i) or step.beforeY~=before then
                    return nil,"PILOT_DEMAND_OR_REFERENCE_CHANGED" end
                local candidate,err=D.new({journal=self.j,budget=self.b,explicitWrite=true,
                    verifyExclusive=context,writeHeight=function(x,z,target)
                        if self.calls~=i-1 or x~=v.x or z~=v.z
                            or target~=before-0.75*q or not context() or not funded(i) then return false end
                        self.calls=self.calls+1
                        return o.writeHeight(x,z,target)
                    end})
                if not candidate then return nil,err end
                local receipt,reason=candidate:applyOne(v.x,v.z,i*q,"CUMULATIVE")
                if not receipt or not receipt.verified or self.calls~=i
                    or receipt.beforeY~=before or not finite(receipt.afterY) then
                    return nil,reason or "PILOT_RECEIPT_UNVERIFIED" end
                local measured=before-receipt.afterY
                if measured<0.003 or measured>q+0.000000001 or math.abs(measured-q)>0.000001
                    or (i>1 and (measured~=self.measured or receipt.afterY~=after))
                    or not shape(receipt.afterY) then return nil,"PILOT_MEASURED_STEP_UNSUPPORTED" end
                self.measured=self.measured or measured
                v.y=receipt.afterY;self.owner=self.j.observations[v.key];self.item=self.b.entries[v.key]
                if not self.item then return nil,"PILOT_PAID_MISSING" end
                self.paid={target=self.item.demandTargetM,debt=self.item.debtM,
                    authorized=self.item.authorizedTargetM}
                if not idle() then return nil,"PILOT_POST_REFERENCE_CHANGED" end
                return receipt
            end})
        if not seq then return false,why end
        self.sequence=seq
        return true
    end
    self.idle=idle
    self.shape=shape
    if not idle() then return nil,"PILOT_FRESH_REFERENCE_CHANGED" end
    return self
end

function P:abort(why)
    if self.state=="BLOCKED" then return false,self.state end
    self.state="BLOCKED";self.reason=why
    if self.sequence then self.sequence:stop(why) end
    self.j:quarantine(why);self.b.quarantined=true
    return false,why
end
function P:update(now)
    if self.state=="BLOCKED" or self.state=="READY_FOR_WORK" then return false,self.state end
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
            self.settledDownSequences[#self.settledDownSequences+1]=self.sequence
            local sealed,err=self.b:sealSettledDown(self.j,self.vertex.key,self.settledDownSequences)
            if not sealed then return false,err end
            self.settled=self.settled+1
            self.sequence=nil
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
    return {state=self.state,reason=self.reason,key=self.vertex.key,
        nativeCalls=self.calls,settled=self.settled,plannedCalls=self.limit,
        measuredDepthM=self.vertex.original-self.vertex.y,
        authorizesProductionWrite=false,discardCopy=true}
end
return P
