-- RESEARCH ONLY: one verified UPWARD MAIN height quantum at a time.
-- This is the inverse of TerrainAbsoluteVertexCandidate, but it does
-- NOT "restore" native 0.125m wheel sink geometry or replay TireTracks.
-- Intentionally DISCONNECTED from gameplay / automatic recovery.
RealismExtensionsTerrainAbsoluteRecoveryCandidate =
    RealismExtensionsTerrainAbsoluteRecoveryCandidate or {}
local Candidate=RealismExtensionsTerrainAbsoluteRecoveryCandidate
Candidate.VERSION=2

local function finite(v)
    return type(v)=="number" and v==v
        and v~=math.huge and v~=-math.huge
end
local function newCandidate(options,career,observer)
    options=options or {}
    local q=options.quantumM
    local journal=options.journal
    -- beginRecovery currently requires >=3mm residual and the tested
    -- map quantum is 3.89105mm. Do not claim a universal cross-map
    -- calibration for smaller quantums before that API is generalized.
    if not finite(q) or q<0.003 or q>0.05 then
        return nil,"RECOVERY_QUANTUM_UNVERIFIED"
    end
    if type(journal)~="table"
        or not finite(journal.unitM) or journal.unitM<=0
        or type(journal.getRecoverablePoint)~="function"
        or type(journal.beginRecovery)~="function"
        or type(journal.finishRecovery)~="function"
        or type(journal.validateBeforeSubmit)~="function"
        or type(journal.getHeight)~="function" then
        return nil,"RECOVERY_JOURNAL_UNAVAILABLE"
    end
    if options.budget~=nil
        and (type(options.budget)~="table"
            or type(options.budget.syncVerifiedRecovery)~="function"
            or type(options.budget.preflightRecovery)~="function") then
        return nil,"RECOVERY_BUDGET_SYNC_UNAVAILABLE"
    end
    if options.explicitResearchPermission~=true
        or options.disposableSaveConfirmed~=true then
        return nil,"EXPLICIT_DISPOSABLE_RESEARCH_REQUIRED"
    end
    if career and (career~=RealismExtensionsTerrainRuntime or career.geometryJournal~=journal
        or career.absoluteHeightBudget~=nil or not observer or not observer.isCareerBound
        or not observer.isCareerBound(journal,options.budget)) then
        return nil,"RECOVERY_CAREER_BINDING_REQUIRED"
    end
    if options.terminalOriginalY~=nil then
        local rt=RealismExtensionsTerrainRuntime
        if not finite(options.terminalOriginalY) or not options.budget
            or (not career and rt and (journal==rt.geometryJournal or options.budget==rt.absoluteHeightBudget)) then
            return nil,"RECOVERY_TERMINAL_PRIVATE_LEDGER_REQUIRED"
        end
    end
    return setmetatable({
        journal=journal,quantumM=q,
        terminalOriginalY=options.terminalOriginalY,
        budget=options.budget,
        toleranceM=math.min(q*0.02,0.00005,
            (finite(options.toleranceM) and
                options.toleranceM>0) and options.toleranceM
            or 0.00005),
        writeHeight=options.writeHeight,
        verifyExclusive=options.verifyExclusive,
        careerObserver=career and observer or nil,
        consumed=false,quarantined=false,
        stats={attempts=0,verified=0,refused=0,
            unsafe=0,nativeCalls=0}
    },{__index=Candidate})
end

function Candidate.new(options)return newCandidate(options,nil,nil) end
function Candidate.newCareer(options,rt,observer)
    if not rt then return nil,"RECOVERY_CAREER_BINDING_REQUIRED" end
    return newCandidate(options,rt,observer)
end
local function isExclusive(candidate)
    if type(candidate.verifyExclusive)~="function" then return false end
    local ok,value=pcall(candidate.verifyExclusive)
    return ok and value==true
end

local function untrust(journal,token,point)
    -- The native setter may already have moved physical terrain before
    -- returning a failure or an anomalous q-step. Journal owns ALL
    -- provenance bookkeeping, including the strict no-eviction quota.
    -- Never assign journal.observations directly from a research candidate.
    if journal==nil
        or type(journal.invalidateRecoveryCandidate)~="function" then
        return false,"RECOVERY_INVALIDATION_API_UNAVAILABLE"
    end
    return journal:invalidateRecoveryCandidate(token,point)
end

-- One physical raising operation, at exactly one MAIN grid vertex.
-- A caller must independently prove that q is the vertical quantum of
-- THIS map and supply both an exclusive disposable-copy context and an
-- injected native setter. This function cannot be run by simply loading
-- the source module in a normal career.
function Candidate:applyOnce(x,z)
    self.stats.attempts=self.stats.attempts+1
    if self.consumed or self.quarantined then
        self.stats.refused=self.stats.refused+1
        return nil,"RECOVERY_RESEARCH_ALREADY_CONSUMED"
    end
    if type(self.writeHeight)~="function" or not isExclusive(self) then
        self.stats.refused=self.stats.refused+1
        return nil,"RECOVERY_EXCLUSIVITY_UNVERIFIED"
    end
    local journal,q=self.journal,self.quantumM
    local unit=journal.unitM
    if not finite(x) or not finite(z)
        or math.abs(x/unit-math.floor(x/unit+0.5))>0.00001
        or math.abs(z/unit-math.floor(z/unit+0.5))>0.00001 then
        self.stats.refused=self.stats.refused+1
        return nil,"RECOVERY_VERTEX_NOT_MAIN_ALIGNED"
    end
    local ix,iz=math.floor(x/unit+0.5),math.floor(z/unit+0.5)
    local point=journal:getRecoverablePoint(ix,iz,0.003)
    if point==nil or point.deficitM<q-self.toleranceM then
        self.stats.refused=self.stats.refused+1
        return nil,"RECOVERY_FULL_QUANTUM_NOT_AVAILABLE"
    end
    if self.terminalOriginalY~=nil then
        local item=self.budget.entries and self.budget.entries[point.key]
        local anchor=item and item.recoveryAnchor
        local f=journal.recoveryFences[point.key]
        local direct=self.careerObserver and self.careerObserver.paidDownTerminal
            and self.careerObserver.paidDownTerminal(journal,point.key,q,self.budget)
        if point.originalY~=self.terminalOriginalY
            or point.deficitM>=q or q-point.deficitM>0.000001 then
            return nil,"RECOVERY_TERMINAL_REFERENCE_UNVERIFIED"
        end
        if direct then
            if direct.beforeY~=point.beforeY or direct.originalY~=point.originalY
                or direct.raiseM~=point.deficitM then return nil,"RECOVERY_TERMINAL_DIRECT_MISMATCH" end
        elseif not f or f.trusted~=true or f.accounted~=true or f.completed~=false
            or f.pendingProof or f.originalY~=point.originalY
            or f.observedHeightM~=point.beforeY
            or not item or item.recoveryEpochPending~=true
            or item.committedM~=point.deficitM or item.epochTicket~=nil
            or not anchor or anchor.journal~=journal or anchor.key~=point.key
            or anchor.afterY~=point.beforeY or anchor.originalY~=point.originalY
            or anchor.completed~=false or anchor.recoveredDepthM~=point.deficitM then
            return nil,"RECOVERY_TERMINAL_REFERENCE_UNVERIFIED"
        end
    end
    -- Validate paid depth BEFORE any native mutation, not only when
    -- settling the receipt after a possibly irreversible setter.
    if self.budget~=nil then
        local paid,paidWhy=self.budget:preflightRecovery(point.key,point.deficitM,q)
        if not paid then
            self.stats.refused=self.stats.refused+1
            return nil,paidWhy
        end
    end
    local token,why=journal:beginRecovery(
        point,unit*0.70,self.budget~=nil)
    if token==nil then
        self.stats.refused=self.stats.refused+1
        return nil,why
    end
    local function abort(reason)
        journal:finishRecovery(token,false)
        self.stats.refused=self.stats.refused+1
        return nil,reason
    end
    -- No release candidate may pass if the 3x3 footprint is truncated
    -- by a map boundary, concurrent lock or an invalid native unit.
    if #token.points~=9 then
        return abort("RECOVERY_3X3_NOT_VERIFIED")
    end
    local valid,preWhy=journal:validateBeforeSubmit(token,0.00001)
    if not valid then
        if preWhy=="QUEUED_GEOMETRY_DRIFT" then
            self.quarantined=true
        end
        return abort(preWhy)
    end
    if not isExclusive(self) then
        return abort("RECOVERY_EXCLUSIVITY_CHANGED")
    end
    -- The exclusivity callback must not silently rebase the footprint.
    for _,p in ipairs(token.points) do
        local y=journal:getHeight(p.x,p.z)
        if not finite(y) or math.abs(y-p.beforeY)>0.00001 then
            self.quarantined=true
            journal:validateBeforeSubmit(token,0.00001)
            return abort("QUEUED_GEOMETRY_DRIFT")
        end
    end
    local before=journal:getHeight(x,z)
    if not finite(before)
        or math.abs(before-point.beforeY)>0.00001 then
        return abort("RECOVERY_PRE_HEIGHT_CHANGED")
    end

    -- Under FLOOR quantization a +0.75q proposal can do NOTHING;
    -- +1.25q lies INSIDE the next higher cell for FLOOR and NEAREST
    -- when native before is on a trusted q-lattice. The strict readback
    -- must still confirm precisely ONE q and no neighboring movement.
    if self.budget~=nil then
        local paid,paidWhy=self.budget:preflightRecovery(
            point.key,point.originalY-before,q)
        if not paid then return abort(paidWhy) end
    end
    if self.terminalOriginalY~=nil and before~=point.beforeY then
        return abort("RECOVERY_TERMINAL_HEIGHT_CHANGED")
    end
    -- Capture certified prior physical depth before the native call
    -- invalidates its seal. Generic old ownership never qualifies.
    local J=RealismExtensionsTerrainGeometryJournal
    local owner=journal.observations[point.key]
    local priorFence=journal.recoveryFences[point.key]
    local item=self.budget and self.budget.entries[point.key]
    local priorPaid=false
    if J and item and item.committedM==point.originalY-before
        and owner and owner.preREHeightM==point.originalY and owner.observedHeightM==before then
        priorPaid=(not priorFence and J.validPaidDown(owner) and owner.paidQuantumM==q)
            or (priorFence and J.validPaidPartial(priorFence)
                and priorFence.paidQuantumM==q and priorFence.observedHeightM==before
                and priorFence.originalY==point.originalY and item.recoveryEpochPending==true)
    end
    local target=before+q*1.25
    self.consumed=true -- never repeat a possibly destructive setter
    self.stats.nativeCalls=self.stats.nativeCalls+1
    local ok,writeResult=pcall(self.writeHeight,x,z,target)
    if ok and writeResult==false then ok=false end
    -- Always read the actual post-state even after an adapter exception;
    -- a native call might have changed geometry before returning false.
    local result,finishWhy=journal:finishRecovery(token,true,0.000001)
    local after=journal:getHeight(x,z)
    local raised=finite(after) and after-before or nil
    local tinyRoundoff=0.000000001
    local safe=ok and result~=nil and result.success==true
        and result.safe==true and result.collateral==0
        and raised~=nil
        and raised>0
        and math.abs(raised-q)<=self.toleranceM
        and raised<=q+tinyRoundoff
        and after<=point.originalY+tinyRoundoff
        and math.abs(result.afterY-after)<=tinyRoundoff
        and (self.terminalOriginalY==nil or
            (after==self.terminalOriginalY and result.completed==true
                and raised==point.deficitM))
    if not safe then
        self.quarantined=true
        self.stats.unsafe=self.stats.unsafe+1
        untrust(journal,token,point)
        return {verified=false,beforeY=before,afterY=after,
            actualRaiseM=raised,footprint=result},
            (not ok and "RECOVERY_NATIVE_SETTER_FAILED")
            or finishWhy or "UNTRUSTED_RECOVERY_QUANTUM_OR_COLLATERAL"
    end
    -- The recovered physical depth must also be reconciled with the
    -- cumulative writer's PAID depth before another wheel target is
    -- evaluated. A replay of the old pre-tillage target must not
    -- re-excavate the recovered vertex on the next frame.
    if self.budget~=nil then
        local synced,syncWhy=self.budget:syncVerifiedRecovery(
            journal,result.recoveryProof)
        if not synced then
            self.quarantined=true
            self.stats.unsafe=self.stats.unsafe+1
            self.budget.quarantined=true
            untrust(journal,token,point)
            return {verified=false,beforeY=before,afterY=after,
                actualRaiseM=raised,footprint=result},
                syncWhy or "RECOVERY_LEDGER_SYNCHRONIZATION_FAILED"
        end
    end
    self.stats.verified=self.stats.verified+1
    return {verified=true,beforeY=before,afterY=after,
        actualRaiseM=raised,footprint=result,
        completed=result.completed==true,
        paidPrior=priorPaid==true,paidJournal=journal,paidBudget=self.budget,
        paidOwner=owner,paidFence=journal.recoveryFences[point.key],
        paidAnchor=item and item.recoveryAnchor},nil
end
return Candidate
