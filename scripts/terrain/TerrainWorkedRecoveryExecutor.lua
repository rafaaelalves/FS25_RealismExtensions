-- Disconnected research integration. The caller supplies an isolated
-- journal AND previously paid ledger, plus a disposable-copy adapter.
-- Never seeds ownership from geometry or an agricultural event.
-- Credits are copied from the SHADOW plan into a private settlement;
-- no persistent agricultural-credit mutation or production authority.
RealismExtensionsTerrainWorkedRecoveryExecutor =
    RealismExtensionsTerrainWorkedRecoveryExecutor or {}
local E=RealismExtensionsTerrainWorkedRecoveryExecutor
E.VERSION=4
E.MAX_CALLS=8
local EPS=0.000001
local function finite(v)
    return type(v)=="number" and v==v and math.abs(v)~=math.huge
end
local function exclusive(fn)
    local ok,v=pcall(fn)
    return ok and v==true
end
local function key(x,z)return tostring(x)..":"..tostring(z) end
local function newExecutor(o,career)
    o=o or {}
    if o.explicitResearchPermission~=true or o.disposableSaveConfirmed~=true
        or (not career and o.privateLedgerConfirmed~=true)
        or type(o.verifyExclusive)~="function" or type(o.writeHeight)~="function" then
        return nil,"WORK_EXECUTOR_PRIVATE_RESEARCH_REQUIRED"
    end
    if not finite(o.maxCalls) or o.maxCalls~=math.floor(o.maxCalls)
        or o.maxCalls<1 or o.maxCalls>E.MAX_CALLS then
        return nil,"WORK_EXECUTOR_CALL_LIMIT"
    end
    if type(o.journal)~="table" or type(o.budget)~="table"
        or o.budget.quantumM~=o.quantumM or o.budget.quarantined
        or type(o.budget.preflightRecovery)~="function"
        or type(o.budget.entries)~="table" then
        return nil,"WORK_EXECUTOR_PAID_LEDGER_REQUIRED"
    end
    local rt=RealismExtensionsTerrainRuntime
    if career then
        if career~=rt or rt.geometryJournal~=o.journal or rt.absoluteHeightBudget~=nil
            or not o.observer or not o.observer.isCareerBound
            or not o.observer.isCareerBound(o.journal,o.budget) or o.maxCalls~=1 then
            return nil,"WORK_EXECUTOR_CAREER_BINDING_REQUIRED"
        end
    elseif rt and (o.journal==rt.geometryJournal or o.budget==rt.absoluteHeightBudget) then
        return nil,"WORK_EXECUTOR_LIVE_LEDGER_FORBIDDEN"
    end
    return setmetatable({j=o.journal,b=o.budget,q=o.quantumM,
        ix=o.ix,iz=o.iz,radius=o.radius,gradient=o.gradient,
        limit=o.maxCalls,observer=o.observer,preDamage=o.preDamage,
        continuationClock=o.continuationClock,
        allowMeasuredTerminal=o.allowMeasuredTerminal==true,verifyExclusive=o.verifyExclusive,
        writeHeight=o.writeHeight,consumed=false,career=career},{__index=E})
end
function E.new(o)return newExecutor(o,nil) end
function E.newCareer(o,rt)
    if not rt then return nil,"WORK_EXECUTOR_CAREER_BINDING_REQUIRED" end
    return newExecutor(o,rt)
end
function E:run()
    if self.consumed then return nil,"WORK_EXECUTOR_CONSUMED" end
    self.consumed=true
    local j,b,q=self.j,self.b,self.q
    local P=RealismExtensionsTerrainWorkedRecoveryPlanner
    local U=RealismExtensionsTerrainAbsoluteRecoveryCandidate
    local W=self.observer or RealismExtensionsTerrainWorkedPatchShadow
    local out={calls=0,verified=0,actualRaiseSumM=0,receipts={},
        credits={},discardCopy=true,authorizesProductionWrite=false}
    local function stop(state,why)
        out.state,out.reason=state,why
        if state=="FAILED" and out.calls>0 then
            b.quarantined=true
            if not self.career then j:quarantine("WORK_RECOVERY_RESEARCH_FAILED") end
        end
        return out
    end
    local function run()
        if not P or not U or not W or not exclusive(self.verifyExclusive)
            or b.quarantined or j.quarantined then
            return stop("REFUSED","WORK_EXECUTOR_NOT_READY")
        end
        if self.continuationClock~=nil and (type(self.continuationClock)~="function"
            or type(W.transferVerifiedPrefix)~="function"
            or type(W.canTransferPrefix)~="function" or not self.observer
            or W==RealismExtensionsTerrainWorkedPatchShadow) then
            return stop("REFUSED","WORK_EXECUTOR_PRIVATE_CONTINUATION_REQUIRED")
        end
        if self.allowMeasuredTerminal and (not self.continuationClock
            or type(W.measuredTerminal)~="function"
            or (not self.career and type(self.preDamage)~="table" and (type(W.persistedPartialReference)~="function"
                or not W.persistedPartialReference(j,key(self.ix,self.iz),b)))) then
            return stop("REFUSED","WORK_EXECUTOR_TERMINAL_PRIVATE_BASELINE_REQUIRED")
        end
        local plan,why=P.plan(j,self.ix,self.iz,self.radius,q,self.gradient,self.limit,W,self.preDamage,self.allowMeasuredTerminal)
        if not plan then return stop("REFUSED",why) end
        out.planState=plan.state
        out.plannedSteps=plan.plannedSteps
        out.requestedSteps=plan.requestedSteps
        out.terminalCandidates=plan.terminalCandidates
        out.measuredTerminalRequested=plan.measuredTerminalRequested
        out.blockers=plan.blockers
        out.hasPreDamageSnapshot=plan.hasPreDamageSnapshot
        if #plan.steps==0 then return stop("REFUSED","WORK_EXECUTOR_NO_NOMINAL_STEP") end
        local transferStarted
        if self.continuationClock then
            transferStarted=self.continuationClock()
            if not W.canTransferPrefix(j,b,plan.steps,transferStarted) then
                return stop("REFUSED","WORK_EXECUTOR_CREDIT_TRANSFER_PREFLIGHT")
            end
        end
        local grid={}
        local terrain,unit=j.terrain,j.unitM
        local selected={}
        for _,s in ipairs(plan.steps) do selected[s.key]=true end
        for _,p in ipairs(plan.points) do
            local o=j.observations[p.key]
            local v={p=p,y=p.beforeY,owner=o,fence=j.recoveryFences[p.key],paid=nil,applied=0}
            if p.completedReference and (not W.completedReference
                or not W.completedReference(j,p.key,b)) then
                return stop("REFUSED","WORK_EXECUTOR_COMPLETED_NEIGHBOR_UNBOUND")
            end
            if p.partialRecovery and (not self.continuationClock
                or not W.partialReference(j,p.key,b)) then
                return stop("REFUSED","WORK_EXECUTOR_PARTIAL_EPOCH_UNBOUND")
            end
            grid[p.key]=v
            if p.creditM then
                out.credits[p.key]={initialM=p.creditM,remainingM=p.creditM,
                    appliedM=0,passes=p.creditPasses}
            end
            if selected[p.key] then
                local item=b.entries[p.key]
                local ok,reason=b:preflightRecovery(p.key,p.depthM,q)
                if not ok or not item or (item.recoveryEpochPending==true)~=p.partialRecovery
                    or item.epochTicket~=nil or not finite(item.committedM)
                    or math.abs(item.committedM-p.depthM)>EPS then
                    return stop("REFUSED",reason or "WORK_EXECUTOR_INITIAL_PAID_MISMATCH")
                end
                v.paid=item
            end
        end
        -- All geometry + provenance across the two-vertex halo. Candidate
        -- owns its temporary 3x3 lock; only the OUTER pre/post guard demands
        -- an idle journal. The injected setter checks the same halo again.
        local function guard(idle)
            if not exclusive(self.verifyExclusive) or j.quarantined or b.quarantined
                or j.terrain~=terrain or j.unitM~=unit or b.quantumM~=q
                or (idle and (j.pendingCount~=0 or j.reservedObservationSlots~=0)) then
                return false
            end
            for _,p in ipairs(plan.points) do
                local v=grid[p.key]
                local y=j:getHeight(p.x,p.z)
                if not finite(y) or math.abs(y-v.y)>EPS
                    or j.observations[p.key]~=v.owner
                    or j.recoveryFences[p.key]~=v.fence
                    or (idle and j.pendingByVertex[p.key]~=nil)
                    or j.recoveryProofs[p.key]~=nil then return false end
                if v.owner and (v.owner.owned~=true or v.owner.x~=p.x
                    or v.owner.z~=p.z or v.owner.preREHeightM~=p.originalY
                    or not finite(v.owner.observedHeightM)
                    or math.abs(v.owner.observedHeightM-y)>EPS) then return false end
                if v.fence and (v.fence.trusted~=true or v.fence.accounted~=true
                    or v.fence.pendingProof or v.fence.originalY~=p.originalY
                    or v.fence.x~=p.x or v.fence.z~=p.z
                    or not finite(v.fence.observedHeightM)
                    or math.abs(v.fence.observedHeightM-y)>EPS
                    or v.fence.completed~=(v.owner==nil)) then return false end
                if v.paid and (b.entries[p.key]~=v.paid or v.paid.mode~="TARGET"
                    or v.paid.pending~=nil or not finite(v.paid.committedM)
                    or math.abs(v.paid.committedM-(p.originalY-y))>EPS
                    or v.paid.epochTicket~=nil
                    or ((v.applied>0 or p.partialRecovery) and v.paid.recoveryEpochPending~=true)) then return false end
                -- Once a vertex has been recovered, its old SHADOW credit
                -- cannot be read against the new fence. Use ONLY the local
                -- receipt-settled balance for this one consumed transaction.
                if p.creditM and v.applied==0 then
                    local c=W.previewCredit(j,p.key,q)
                    if not c and not idle and j.pendingByVertex[p.key]~=nil then
                        -- During candidate preflight the selected point is
                        -- locked; original credit was verified immediately
                        -- before the lock, and the full halo is unchanged.
                    elseif not c or c.creditM~=p.creditM
                        or c.passes~=p.creditPasses then return false end
                end
            end
            return true
        end
        local function at(p,dx,dz)return grid[key(p.ix+dx,p.iz+dz)] end
        local function peak(v,initial)
            local p=v.p
            local a,c,d,e=at(p,-1,0),at(p,1,0),at(p,0,-1),at(p,0,1)
            local function y(w)
                if initial=="baseline" then return w.p.baselineY end
                return initial and w.p.beforeY or w.y
            end
            return math.max(0,y(v)-(y(a)+y(c))*0.5,y(v)-(y(d)+y(e))*0.5)
        end
        -- Same constraints as nominal planner, applied to ACTUAL geometry
        -- with the original frozen envelope. Do not silently rebase.
        local function shape(v,nextY)
            local p=v.p
            if nextY>p.originalY or nextY<=v.y then return false end
            for dx=-1,1 do for dz=-1,1 do
                if dx~=0 or dz~=0 then
                    local n=at(p,dx,dz)
                    local bound=self.gradient*unit*math.sqrt(dx*dx+dz*dz)
                    local limit=math.max(bound,math.abs(p.beforeY-n.p.beforeY))
                    if p.baselineY and n.p.baselineY then
                        limit=math.max(limit,math.abs(p.baselineY-n.p.baselineY))
                    end
                    if math.abs(nextY-n.y)>limit+EPS then return false end
                    if n.p.originalY and math.abs((p.originalY-nextY)-(n.p.originalY-n.y))
                        >math.max(bound,math.abs(p.depthM-n.p.depthM))+EPS then return false end
                end
            end end
            local old=v.y;v.y=nextY
            local ok=true
            for _,n in ipairs({v,at(p,-1,0),at(p,1,0),at(p,0,-1),at(p,0,1)}) do
                local limit=math.max(peak(n,true),self.gradient*unit)
                if plan.hasPreDamageSnapshot then limit=math.max(limit,peak(n,"baseline")) end
                if peak(n,false)>limit+EPS then ok=false end
            end
            v.y=old
            return ok
        end
        if not guard(true) then return stop("REFUSED","WORK_EXECUTOR_INITIAL_REFERENCE_CHANGED") end
        for _,s in ipairs(plan.steps) do
            local v=grid[s.key]
            local credit=out.credits[s.key]
            if not guard(true) then return stop(out.calls>0 and "FAILED" or "REFUSED","WORK_EXECUTOR_HALO_CHANGED") end
            local expectedY=v.y+q
            local required=q
            if s.plowRaiseM then
                if not self.career or not self.allowMeasuredTerminal or self.limit~=1
                    or W.plowContinuation(j,s.key,q,b)~=s.plowRaiseM then
                    return stop("REFUSED","WORK_EXECUTOR_PLOW_REFERENCE_CHANGED")
                end
                required=s.plowRaiseM
                expectedY=v.y+required
            elseif s.measuredTerminal then
                if not self.preDamage and not W.persistedPartialReference(j,s.key,b)
                    and not (self.career and W.paidDownTerminal and W.paidDownTerminal(j,s.key,q,b)) then
                    return stop(out.calls>0 and "FAILED" or "REFUSED","WORK_EXECUTOR_PERSISTED_TERMINAL_CHANGED")
                end
                local terminal=W.measuredTerminal(j,s.key,q,b)
                if not terminal or terminal.beforeY~=v.y or terminal.originalY~=s.originalY
                    or terminal.raiseM~=s.requiredCreditM then
                    return stop(out.calls>0 and "FAILED" or "REFUSED","WORK_EXECUTOR_TERMINAL_REFERENCE_CHANGED")
                end
                expectedY=terminal.originalY;required=terminal.raiseM
            end
            if not credit or credit.remainingM<required
                or math.abs(v.y-s.beforeY)>EPS
                or not shape(v,expectedY) then
                return stop("PARTIAL","WORK_EXECUTOR_NEXT_NOMINAL_STEP_WITHHELD")
            end
            local before=v.y
            local beforeCalls=out.calls
            local makeUp=self.career and function(opts)return U.newCareer(opts,self.career,W) end or U.new
            local up=assert(makeUp({journal=j,budget=b,quantumM=q,
                terminalOriginalY=s.measuredTerminal and s.originalY or nil,
                explicitResearchPermission=true,disposableSaveConfirmed=true,
                verifyExclusive=function()return guard(false) end,
                writeHeight=function(x,z,target)
                    if x~=s.x or z~=s.z or out.calls>=self.limit
                        or not guard(false)
                        or math.abs(target-(before+1.25*q))>EPS then return false end
                    out.calls=out.calls+1
                    return self.writeHeight(x,z,target)
                end}))
            local receipt,reason=up:applyOnce(s.x,s.z)
            if not receipt or receipt.verified~=true or out.calls~=beforeCalls+1
                or not finite(receipt.beforeY) or not finite(receipt.afterY)
                or not finite(receipt.actualRaiseM)
                or math.abs(receipt.beforeY-before)>EPS
                or math.abs(receipt.afterY-s.nominalAfterY)>EPS
                or receipt.actualRaiseM~=receipt.afterY-receipt.beforeY
                or receipt.actualRaiseM<=0 or receipt.actualRaiseM>credit.remainingM
                or (s.plowRaiseM and (receipt.actualRaiseM~=required or receipt.completed))
                or (s.measuredTerminal and (receipt.afterY~=s.originalY
                    or receipt.actualRaiseM~=required or not receipt.completed))
                or not shape(v,receipt.afterY) then
                return stop("FAILED",reason or "WORK_EXECUTOR_RECEIPT_MISMATCH")
            end
            local fence=j.recoveryFences[s.key]
            local owner=j.observations[s.key]
            if not fence or fence.trusted~=true or fence.accounted~=true
                or fence.pendingProof or fence.completed~=receipt.completed
                or fence.completed~=(owner==nil)
                or (owner and owner~=v.owner)
                or (receipt.completed and math.abs(receipt.afterY-s.originalY)>EPS)
                or not v.paid or v.paid.recoveryEpochPending~=true
                or math.abs(v.paid.committedM-(s.originalY-receipt.afterY))>EPS then
                return stop("FAILED","WORK_EXECUTOR_SETTLEMENT_UNCLOSED")
            end
            v.y,v.owner,v.fence=receipt.afterY,owner,fence
            v.applied=v.applied+1
            if not guard(true) then return stop("FAILED","WORK_EXECUTOR_POST_HALO_CHANGED") end
            credit.appliedM=credit.appliedM+receipt.actualRaiseM
            credit.remainingM=credit.remainingM-receipt.actualRaiseM
            out.actualRaiseSumM=out.actualRaiseSumM+receipt.actualRaiseM
            out.verified=out.verified+1
            out.receipts[#out.receipts+1]={key=s.key,beforeY=receipt.beforeY,
                afterY=receipt.afterY,actualRaiseM=receipt.actualRaiseM,
                remainingCreditM=credit.remainingM,completed=receipt.completed,
                measuredTerminal=s.measuredTerminal==true,candidateReceipt=receipt}
        end
        if self.continuationClock then
            local now=self.continuationClock()
            if not finite(now) or now<transferStarted then
                return stop("FAILED","WORK_EXECUTOR_CONTINUATION_CLOCK_CHANGED")
            end
            local ok,why=W.transferVerifiedPrefix(j,b,out.receipts,now)
            if not ok then return stop("FAILED",why or "WORK_EXECUTOR_CREDIT_TRANSFER_FAILED") end
            out.creditTransferred=true
        end
        return stop("VERIFIED_PREFIX","WORK_EXECUTOR_IMMEDIATE_PRIVATE_ONLY")
    end
    local ok,result=pcall(run)
    if not ok then return stop("FAILED",tostring(result)) end
    return result,nil
end
return E
