-- Experimental main-heightmap actuator planning only: NEVER writes terrain.
-- FS25 main grid sampled from getTerrainHeightAtWorldPos is NOT the native
-- 0.125m wheel-displacement surface. Its vertical step is map-dependent.
-- No estimate based on one input delta may silently authorize a write.
-- An authorizing step MUST be fully paid for by actual, verified budget.
-- In particular, +1e-6 comparisons can spend a full 3.891mm step on
-- slightly less than 3.891mm of requested damage, so do not round UP
-- request/depth budget when deciding whether native geometry can move.
RealismExtensionsTerrainQuantizedHeightBudget =
    RealismExtensionsTerrainQuantizedHeightBudget or {}
local Model = RealismExtensionsTerrainQuantizedHeightBudget
Model.VERSION = 10

local function finite(v)
    return type(v)=="number" and v==v
        and v~=math.huge and v~=-math.huge
end

local function currentGameTimeMs()
    return g_currentMission~=nil
        and tonumber(g_currentMission.time) or nil
end

function Model.new(options)
    options=options or {}
    local quantum=tonumber(options.quantumM)
    -- The ~3.891mm observed step is NOT automatically assumed for other maps.
    if not finite(quantum) or quantum<0.00025 or quantum>0.05 then
        return nil,"QUANTUM_UNVERIFIED"
    end
    -- The previous default tolerated 0.5mm per single ~3.9mm step,
    -- enough to hide systematic amplification over many successful
    -- operations. Keep readback jitter conservative AND scale with q.
    local requestedTolerance=tonumber(options.toleranceM) or 0.00005
    if not finite(requestedTolerance) or requestedTolerance<=0 then
        return nil,"INVALID_READBACK_TOLERANCE"
    end
    local tolerance=math.min(requestedTolerance,0.00005,quantum*0.02)
    return setmetatable({
        quantumM=quantum,
        toleranceM=tolerance,
        maxDebtM=math.max(quantum,tonumber(options.maxDebtM) or 0.10),
        entries={},
        -- A monotonic server-side clock is mandatory for NEW source epochs.
        -- Tests inject a fake clock; ordinary standalone research calls
        -- without a loaded mission fail closed rather than guess recency.
        clock=type(options.clock)=="function"
            and options.clock or currentGameTimeMs,
        nextId=0,
        nextDamageEpochId=0,
        quarantined=false,
        stats={requestedM=0,accepted=0,pending=0,belowQuantum=0,
            noBudget=0,verified=0,zeroEffect=0,anomalies=0,
            maxErrorM=0,unavailable=0,
            ownedTargetSeeds=0,ownedTargetSeededM=0,
            ownerLedgerDrift=0,
            recoveryProofsApplied=0,
            recoveredDepthM=0,
            freshEpochBaselines=0,freshEpochOpened=0,
            freshEpochRejected=0,freshEpochDrift=0,
            persistedRecoveryBootstraps=0,unsafeRecoveryBootstraps=0}
    },{__index=Model})
end

-- Logical damage is an independent ledger and MUST NOT be misinterpreted
-- as a measured rut, used as a recovery reference or saved as native geometry.
-- An already-in-flight vertex must not accept more requests until settled;
-- the caller must retry later, not lose or double-commit requested deformation.
function Model:request(key,damageM,remainingGeometryBudgetM)
    if self.quarantined then return nil,"QUARANTINED" end
    if key==nil or not finite(damageM) or damageM<0
        or not finite(remainingGeometryBudgetM)
        or remainingGeometryBudgetM<0 then
        return nil,"INVALID_REQUEST"
    end
    local item=self.entries[key] or {debtM=0,pending=nil,mode="INCREMENTAL"}
    if item.mode~=nil and item.mode~="INCREMENTAL" then
        return nil,"MIXED_DEBT_CONTRACT"
    end
    item.mode="INCREMENTAL"
    if item.pending~=nil then return nil,"VERTEX_PENDING" end
    item.debtM=math.min(self.maxDebtM,item.debtM+damageM)
    self.entries[key]=item
    self.stats.requestedM=self.stats.requestedM+damageM
    if item.debtM<self.quantumM then
        self.stats.belowQuantum=self.stats.belowQuantum+1
        return nil,"SUB_QUANTUM_DEBT"
    end
    if remainingGeometryBudgetM<self.quantumM then
        self.stats.noBudget=self.stats.noBudget+1
        return nil,"NO_SAFE_GEOMETRY_STEP"
    end
    -- Never submit more than one measured quantum at a time, irrespective
    -- of accumulated physical demand. The next write must wait for readback.
    self.nextId=self.nextId+1
    local plan={id=self.nextId,key=key,stepM=self.quantumM,active=true}
    item.pending=plan
    self.stats.accepted=self.stats.accepted+1
    self.stats.pending=self.stats.pending+1
    return plan,nil
end

-- This is the contract for the SHADOW planner's cumulative vertex
-- target. Repeated observation of the SAME logical target MUST NOT turn into
-- repeated native digging. The target is a requested cumulative depth for a
-- single verified geometry epoch; only measured successful writes advance
-- committedM. This is STILL a pure planner and never writes GIANTS terrain.
function Model:requestTarget(key,cumulativeDepthM,remainingGeometryBudgetM,epochTicket)
    if self.quarantined then return nil,"QUARANTINED" end
    if type(key)~="string" or key==""
        or not finite(cumulativeDepthM) or cumulativeDepthM<0
        or cumulativeDepthM>self.maxDebtM
        or not finite(remainingGeometryBudgetM)
        or remainingGeometryBudgetM<0 then
        return nil,"INVALID_CUMULATIVE_TARGET"
    end
    local item=self.entries[key]
    if item==nil then
        item={debtM=0,pending=nil,mode="TARGET",
            demandTargetM=0,committedM=0}
        self.entries[key]=item
    end
    if item.mode~="TARGET" then return nil,"MIXED_DEBT_CONTRACT" end
    if item.restoredRecoveryOnly then return nil,"PERSISTED_PAID_DOWN_RECOVERY_ONLY" end
    if item.pending~=nil then return nil,"VERTEX_PENDING" end
    if item.recoveryEpochPending then
        -- Old wheel/model demand remains invalid, even if it asks for
        -- precisely the same height as a legitimately fresh source.
        return nil,"NEW_DAMAGE_EPOCH_REQUIRED_AFTER_RECOVERY"
    end
    if item.epochTicket~=nil then
        -- A ticket is an in-process capability generated ONLY after a
        -- distinct post-recovery wheel observation. No old three-arg
        -- caller may replay the previous cumulative target.
        if epochTicket~=item.epochTicket then
            return nil,"NEW_DAMAGE_EPOCH_TICKET_REQUIRED"
        end
        if math.abs(cumulativeDepthM-(item.authorizedTargetM or -1))
            >0.000000001 then
            return nil,"NEW_DAMAGE_TARGET_NOT_PROVEN"
        end
    end
    if cumulativeDepthM+0.000001<(item.demandTargetM or 0) then
        -- A decrease needs a separately VERIFIED recovery/epoch transition.
        -- Do not silently rebase onto transient virtual wheel input.
        return nil,"TARGET_DECREASE_REQUIRES_RECOVERY_EPOCH"
    end
    local old=item.demandTargetM or 0
    item.demandTargetM=math.max(old,cumulativeDepthM)
    item.debtM=math.max(0,item.demandTargetM-(item.committedM or 0))
    self.stats.requestedM=self.stats.requestedM
        +math.max(0,item.demandTargetM-old)
    if item.debtM<self.quantumM then
        self.stats.belowQuantum=self.stats.belowQuantum+1
        return nil,"SUB_QUANTUM_DEBT"
    end
    if remainingGeometryBudgetM<self.quantumM then
        self.stats.noBudget=self.stats.noBudget+1
        return nil,"NO_SAFE_GEOMETRY_STEP"
    end
    self.nextId=self.nextId+1
    local plan={id=self.nextId,key=key,stepM=self.quantumM,
        active=true,mode="TARGET"}
    item.pending=plan
    self.stats.pending=self.stats.pending+1
    self.stats.accepted=self.stats.accepted+1
    return plan,nil
end

-- RESTART/RELOAD ownership bootstrap. The geometry journal carries
-- independently measured RE-owned MAIN height debt across a savegame;
-- this short-lived quantizer ledger normally starts EMPTY each session.
-- Without seeding, an already-persisted q-sized rut could be excavated
-- AGAIN when its old cumulative target is first observed after load.
--
-- Only the guarded caller may supply a PHYSICALLY VERIFIED, RE-OWNED
-- baseline measured from the journal's immutable pre-RE height to the
-- CURRENT native MAIN height. A model wheel target/visual tire mark must
-- NEVER be used as the source of committed material here.
--
-- This operation causes ZERO terrain writes. The cumulative contract is
-- always relative to the ORIGINAL pre-RE height, not the session start.
function Model:seedOwnedTarget(key,committedDepthM)
    if self.quarantined then return false,"QUARANTINED" end
    if type(key)~="string" or key==""
        or not finite(committedDepthM) or committedDepthM<0
        or committedDepthM>self.maxDebtM then
        return false,"INVALID_OWNED_GEOMETRY_DEPTH"
    end
    local item=self.entries[key]
    if item~=nil then
        if item.mode~="TARGET" then
            return false,"MIXED_DEBT_CONTRACT"
        end
        if item.pending~=nil then
            return false,"TARGET_LEDGER_NOT_IDLE"
        end
        -- Every subsequent call checks physical ownership continuity,
        -- rather than blindly trusting this process' older in-memory
        -- committed total. If a foreign writer changed MAIN height,
        -- stop all further writes; no automatic recovery or rebase.
        local drift=math.abs((item.committedM or 0)-committedDepthM)
        if drift>0.00001 then
            self.quarantined=true
            self.stats.ownerLedgerDrift=
                (self.stats.ownerLedgerDrift or 0)+1
            return false,"OWNED_GEOMETRY_LEDGER_DRIFT"
        end
        return true,"ALREADY_TRACKED"
    end
    self.entries[key]={
        debtM=0,pending=nil,mode="TARGET",
        demandTargetM=committedDepthM,
        committedM=committedDepthM
    }
    self.stats.ownedTargetSeeds=(self.stats.ownedTargetSeeds or 0)+1
    self.stats.ownedTargetSeededM=
        (self.stats.ownedTargetSeededM or 0)+committedDepthM
    return true,"OWNED_GEOMETRY_SEEDED"
end

-- Seal a continuous chain of actual completed collision-settled DOWN
-- sequences from immutable original height. No actuator authorization.
-- Regional re-entry is separate from the older one-wheel ticket.
-- It funds exactly the first quantum from a freshly reset raster and
-- never removes the old completed fence until collision-settled seal.
function Model:authorizeRegionalReentry(pilot,point)
    local P=RealismExtensionsTerrainRegionalPilot
    local c=P and P.currentCoordinator()
    local j=pilot and pilot.j
    local planner=pilot and pilot.planner
    if self.quarantined or not c or not c:owns(pilot) or pilot.b~=self
        or pilot.reentry~=true or pilot.activeVertex~=point or point.calls~=0
        or self.entries[point.key] or not j or not planner then return nil,"REGIONAL_REENTRY_CONTEXT" end
    local e=planner:completedEpochVertex(j,point.ix,point.iz,self.quantumM)
    if not e or e.fence~=point.fence then return nil,"REGIONAL_REENTRY_EVIDENCE" end
    local patch=planner:planMainPatch(pilot.region.regionIx,pilot.region.regionIz,1,self.quantumM,0.02)
    local supported=false
    for _,v in ipairs(patch and patch.points or {}) do
        if v.key==point.key and v.steps>=2 and v.targetDepthM>=2*self.quantumM then supported=true;break end
    end
    if not supported then return nil,"REGIONAL_REENTRY_PATCH" end
    self.nextDamageEpochId=self.nextDamageEpochId+1
    local ticket={key=point.key,id=self.nextDamageEpochId}
    self.entries[point.key]={mode="TARGET",debtM=0,demandTargetM=0,committedM=0,
        epochTicket=ticket,authorizedTargetM=self.quantumM,
        regionalReentry={epoch=e,fence=e.fence,originalY=e.fence.originalY,
            journal=j,planner=planner,pilot=pilot}}
    return ticket
end

-- Extension of an independently paid remaining depth, including a
-- paired imported partial fence. This does NOT invent old DOWN receipts.
-- The existing paid proof is captured before the setter and exactly one
-- new collision-settled receipt must be appended to it.
function Model:authorizeRegionalContinuation(pilot,point)
    local P,J=RealismExtensionsTerrainRegionalPilot,RealismExtensionsTerrainGeometryJournal
    local c=P and P.currentCoordinator()
    local j=pilot and pilot.j
    local g=pilot and pilot.epochGrowth
    if self.quarantined or not c or not c.indexed or not c:owns(pilot)
        or pilot.b~=self or not g or g.point~=point or pilot.activeVertex~=point
        or not j or not j.paidPairVerified or j.quarantined
        or j.pendingCount~=0 or j.reservedObservationSlots~=0
        or not pilot:epochGrowthFunding(point,g.steps) then return nil,"CONTINUATION_CONTEXT" end
    local k=point.key
    local e,f,item=j.observations[k],j.recoveryFences[k],self.entries[k]
    if e~=point.owner or f~=point.fence or item~=point.item
        or not e or not e.owned or e.preREHeightM~=point.original
        or e.observedHeightM~=point.y or j:getHeight(e.x,e.z)~=point.y
        or j.pendingByVertex[k] or j.recoveryProofs[k]
        or not item or item.mode~="TARGET" or item.pending or item.epochTicket
        or item.debtM~=0 or item.committedM~=point.original-point.y
        or not pilot.work.canBeginGrowth(j,self) then return nil,"CONTINUATION_REFERENCE" end
    local depth=point.original-point.y
    if f then
        if not J.validPaidPartial(f) or f.paidQuantumM~=self.quantumM
            or f.paidRemainingM~=depth or f.originalY~=point.original
            or not pilot.work.partialReference(j,k,self) then return nil,"CONTINUATION_PARTIAL" end
    elseif not J.validPaidDown(e) or e.paidQuantumM~=self.quantumM
        or e.paidSteps~=g.steps then return nil,"CONTINUATION_DOWN" end
    if math.abs(depth-g.steps*point.measured)>1e-12
        or g.steps<1 or g.steps>=(pilot.maxVertexSteps or 5) then return nil,"CONTINUATION_LATTICE" end
    local target=depth+self.quantumM
    -- Only compensate a binary addition ULP; actual raster growth must
    -- independently fund the resulting delta (no upward debt rounding).
    if target-depth<self.quantumM then target=target+1e-15 end
    if target>self.maxDebtM or not pilot:epochGrowthFunding(point,g.steps,target-depth) then
        return nil,"CONTINUATION_FUNDING" end
    self.nextDamageEpochId=self.nextDamageEpochId+1
    local ticket={key=k,id=self.nextDamageEpochId}
    item.regionalContinuation={pilot=pilot,journal=j,owner=e,fence=f,original=point.original,
        before=point.y,depth=depth,steps=g.steps,revision=e.paidRevision or 0,ticket=ticket}
    item.restoredRecoveryOnly=nil
    item.recoveryEpochPending=false
    item.epochTicket=ticket
    item.authorizedTargetM=target
    item.demandTargetM=depth
    return ticket
end

function Model:sealRegionalContinuation(pilot,point,seq)
    local S,J,P=RealismExtensionsTerrainMainSettledSequence,RealismExtensionsTerrainGeometryJournal,
        RealismExtensionsTerrainRegionalPilot
    local c=P and P.currentCoordinator()
    local j=pilot and pilot.j
    local k=point.key
    local item=self.entries[k]
    local a=item and item.regionalContinuation
    local e=j and j.observations[k]
    local f=j and j.recoveryFences[k]
    if not c or not c:owns(pilot) or pilot.b~=self or pilot.activeVertex~=point
        or not a or a.pilot~=pilot or a.journal~=j or a.owner~=e or a.fence~=f
        or not j.paidPairVerified or j.quarantined or self.quarantined
        or j.pendingCount~=0 or j.reservedObservationSlots~=0
        or j.pendingByVertex[k] or j.recoveryProofs[k] or item.pending
        or item.epochTicket~=a.ticket or item.recoveryEpochPending
        or not e or not e.owned or e.preREHeightM~=a.original
        or e.observedHeightM~=point.y or j:getHeight(e.x,e.z)~=point.y
        or e.paidRevision~=a.revision+1
        or not S or not getmetatable(seq) or getmetatable(seq).__index~=S
        or seq.state~="COMPLETE" or seq.q~=self.quantumM or seq.unit~=j.unitM
        or seq.attempts~=1 or seq.verified~=1 or seq.settled~=1
        or #seq.steps~=1 or #seq.receipts~=1 then return false,"CONTINUATION_SEAL_CONTEXT" end
    if f and (not f.trusted or not f.accounted or f.completed or f.pendingProof
        or f.paidQuantumM~=nil or f.originalY~=a.original or f.observedHeightM~=point.y
        or f.x~=e.x or f.z~=e.z) then return false,"CONTINUATION_FENCE_CHANGED" end
    local s,r=seq.steps[1],seq.receipts[1]
    local receipt=r.candidateReceipt
    local lowered=a.before-point.y
    local depth=a.original-point.y
    if s.key~=k or s.x~=e.x or s.z~=e.z or s.direction~="DOWN"
        or s.beforeY~=a.before or s.afterY~=point.y or r.beforeY~=a.before
        or r.afterY~=point.y or r.collisionSettled~=true
        or not finite(r.confirmedMs) or r.confirmedMs<100
        or not receipt or receipt.verified~=true or receipt.paidJournal~=j
        or receipt.paidBudget~=self or receipt.paidOwner~=e or receipt.paidRevision~=a.revision+1
        or receipt.beforeY~=a.before or receipt.afterY~=point.y
        or lowered~=point.measured or math.abs(lowered-self.quantumM)>1e-6
        or lowered>self.quantumM+1e-9 or item.committedM~=depth
        or depth>math.min(0.10,self.maxDebtM) then return false,"CONTINUATION_SEAL_CHAIN" end
    e.paidQuantumM=self.quantumM;e.paidDepthM=depth;e.paidSteps=a.steps+1
    if not J.validPaidDown(e) then
        e.paidQuantumM=nil;e.paidDepthM=nil;e.paidSteps=nil
        return false,"CONTINUATION_PAID_INVALID"
    end
    if f then
        j.recoveryFences[k]=nil;j.recoveryFenceCount=j.recoveryFenceCount-1
    end
    item.epochTicket=nil;item.authorizedTargetM=nil;item.regionalContinuation=nil
    -- The resulting paid prefix remains recovery-only outside another
    -- one-shot continuation. Retain the verified paired-reference path
    -- for terminal UP when no historical halo exists after reload.
    item.restoredRecoveryOnly=true
    item.recoveryAnchor=nil;item.debtM=0;item.demandTargetM=depth
    return true
end

function Model:sealSettledDown(journal,key,sequences)
    local S=RealismExtensionsTerrainMainSettledSequence
    local J=RealismExtensionsTerrainGeometryJournal
    if self.quarantined or not S or not J or type(journal)~="table"
        or journal.quarantined or journal.pendingCount~=0 or journal.reservedObservationSlots~=0
        or type(key)~="string" or type(sequences)~="table" or #sequences<1 or #sequences>34
        or journal.recoveryProofs[key] then
        return false,"PAID_SEAL_CONTEXT_INVALID"
    end
    local e,item=journal.observations[key],self.entries[key]
    local reentry=item and item.regionalReentry
    local fence=journal.recoveryFences[key]
    if reentry then
        local P=RealismExtensionsTerrainRegionalPilot
        local c=P and P.currentCoordinator()
        if not c or not c:owns(reentry.pilot) or reentry.pilot.b~=self
            or reentry.journal~=journal or not item.epochTicket
            or item.authorizedTargetM~=self.quantumM or #sequences~=1
            or fence~=reentry.fence or not fence or fence.trusted~=true or fence.accounted~=true
            or fence.completed~=false or fence.pendingProof or fence.paidQuantumM~=nil
            or not e or e.preREHeightM~=reentry.originalY or fence.originalY~=e.preREHeightM
            or fence.x~=e.x or fence.z~=e.z or fence.observedHeightM~=e.observedHeightM
            or reentry.planner.completedEpochs[key]~=reentry.epoch then
            return false,"PAID_REENTRY_SEAL_CONTEXT_INVALID"
        end
    elseif fence then return false,"PAID_SEAL_CONTEXT_INVALID" end
    if not e or e.owned~=true or not item or item.mode~="TARGET"
        or item.pending or item.recoveryEpochPending or (item.epochTicket and not reentry)
        or item.restoredRecoveryOnly or journal:getHeight(e.x,e.z)~=e.observedHeightM then
        return false,"PAID_SEAL_REFERENCE_UNVERIFIED"
    end
    local y=e.preREHeightM
    local count=0
    for _,seq in ipairs(sequences) do
        if getmetatable(seq)==nil or getmetatable(seq).__index~=S or seq.state~="COMPLETE"
            or seq.q~=self.quantumM or seq.unit~=journal.unitM or #seq.steps~=#seq.receipts
            or seq.settled~=#seq.steps or seq.verified~=#seq.steps or seq.attempts~=#seq.steps then
            return false,"PAID_SEAL_SETTLEMENT_REQUIRED"
        end
        for i,step in ipairs(seq.steps) do
            local receipt=seq.receipts[i]
            if step.direction~="DOWN" or step.key~=key or step.x~=e.x or step.z~=e.z
                or not receipt or receipt.collisionSettled~=true or receipt.beforeY~=y
                or receipt.afterY~=step.afterY or receipt.beforeY~=step.beforeY
                or not finite(receipt.confirmedMs) or receipt.confirmedMs<100
                or not finite(receipt.afterY) or receipt.afterY>=y
                or math.abs(y-receipt.afterY-self.quantumM)>0.000001
                or y-receipt.afterY>self.quantumM+0.000000001 then
                return false,"PAID_SEAL_CHAIN_MISMATCH"
            end
            local candidate=receipt.candidateReceipt
            if type(candidate)~="table" or candidate.verified~=true
                or candidate.paidJournal~=journal or candidate.paidBudget~=self
                or candidate.paidOwner~=e or candidate.paidRevision~=count+1
                or candidate.beforeY~=receipt.beforeY or candidate.afterY~=receipt.afterY then
                return false,"PAID_SEAL_CANDIDATE_IDENTITY_MISMATCH"
            end
            y=receipt.afterY;count=count+1
        end
    end
    local depth=e.preREHeightM-y
    if y~=e.observedHeightM or item.committedM~=depth or count>34 or e.paidRevision~=count
        or not finite(depth) or depth<=0 or depth>math.min(0.10,self.maxDebtM) then
        return false,"PAID_SEAL_LEDGER_MISMATCH"
    end
    e.paidQuantumM=self.quantumM;e.paidDepthM=depth;e.paidSteps=count
    if not J.validPaidDown(e) then
        e.paidQuantumM=nil;e.paidDepthM=nil;e.paidSteps=nil
        return false,"PAID_SEAL_INVALID"
    end
    if reentry then
        -- New settled ownership supersedes the completed tombstone.
        -- No earlier receipt, cancellation or bare model target removes it.
        journal.recoveryFences[key]=nil
        journal.recoveryFenceCount=journal.recoveryFenceCount-1
        if not reentry.planner:retireCompletedEpoch(journal,key,reentry.epoch) then
            journal:quarantine("REGIONAL_REENTRY_EPOCH_RETIRE_FAILED")
            return false,"REGIONAL_REENTRY_EPOCH_RETIRE_FAILED"
        end
        item.epochTicket=nil;item.authorizedTargetM=nil;item.regionalReentry=nil
        return true,"PAID_REGIONAL_REENTRY_SEALED"
    end
    return true,"PAID_DOWN_SEALED"
end

-- Restore only measured depth from exact paired import. No old debt,
-- tickets, or pass credit. This budget is explicitly recovery-only.
function Model:seedSettledPersisted(journal,key)
    local J=RealismExtensionsTerrainGeometryJournal
    if self.quarantined or not J or type(journal)~="table"
        or journal.quarantined or journal.paidPairVerified~=true
        or journal.pendingCount~=0 or journal.reservedObservationSlots~=0
        or type(key)~="string" or self.entries[key] or journal.recoveryFences[key]
        or journal.recoveryProofs[key] then return false,"PERSISTED_PAID_CONTEXT_UNVERIFIED" end
    local e=journal.observations[key]
    if not J.validPaidDown(e) or e.paidQuantumM~=self.quantumM
        or journal:getHeight(e.x,e.z)~=e.observedHeightM
        or e.paidDepthM>self.maxDebtM then return false,"PERSISTED_PAID_REFERENCE_UNVERIFIED" end
    local ok,why=self:seedOwnedTarget(key,e.paidDepthM)
    if not ok then return false,why end
    self.entries[key].restoredRecoveryOnly=true
    return true,"PERSISTED_PAID_DOWN_RESTORED"
end

-- Seal only after the actual UP candidate and MAIN ray settle, and
-- only when the candidate consumed a previously sealed paid reference.
function Model:sealSettledPartial(journal,key,seq)
    local S,J=RealismExtensionsTerrainMainSettledSequence,RealismExtensionsTerrainGeometryJournal
    if self.quarantined or not S or not J or not journal or journal.quarantined
        or journal.pendingCount~=0 or journal.reservedObservationSlots~=0
        or journal.recoveryProofs[key] or type(seq)~="table" or not getmetatable(seq)
        or getmetatable(seq).__index~=S or seq.state~="COMPLETE" or seq.q~=self.quantumM
        or seq.unit~=journal.unitM or #seq.steps~=1 or #seq.receipts~=1
        or seq.settled~=1 or seq.verified~=1 or seq.attempts~=1 then
        return false,"PAID_PARTIAL_SETTLEMENT_REQUIRED"
    end
    local s,r=seq.steps[1],seq.receipts[1]
    local c=r.candidateReceipt
    local f,o,item=journal.recoveryFences[key],journal.observations[key],self.entries[key]
    local a=item and item.recoveryAnchor
    if s.key~=key or s.direction~="UP" or not r.collisionSettled
        or not finite(r.confirmedMs) or r.confirmedMs<100
        or not c or c.verified~=true or c.paidPrior~=true or c.completed
        or c.paidJournal~=journal or c.paidBudget~=self or c.paidFence~=f or c.paidOwner~=o
        or c.paidAnchor~=a or not f or not o or o.owned~=true or not item or not a
        or f.trusted~=true or f.accounted~=true or f.completed or f.pendingProof
        or o.preREHeightM~=f.originalY or o.observedHeightM~=f.observedHeightM
        or o.x~=f.x or o.z~=f.z or journal:getHeight(f.x,f.z)~=f.observedHeightM
        or r.beforeY~=s.beforeY or r.afterY~=s.afterY
        or c.beforeY~=r.beforeY or c.afterY~=r.afterY or r.afterY~=f.observedHeightM
        or c.actualRaiseM~=r.afterY-r.beforeY
        or item.mode~="TARGET" or item.pending or item.epochTicket or not item.recoveryEpochPending
        or item.debtM~=0 or item.authorizedTargetM~=nil
        or item.committedM~=f.originalY-f.observedHeightM or item.demandTargetM~=item.committedM
        or a.journal~=journal or a.key~=key or a.afterY~=f.observedHeightM
        or a.originalY~=f.originalY or a.recoveredDepthM~=item.committedM or a.completed then
        return false,"PAID_PARTIAL_REFERENCE_UNVERIFIED"
    end
    f.paidQuantumM=self.quantumM;f.paidRemainingM=item.committedM;f.paidLastRaiseM=c.actualRaiseM
    if not J.validPaidPartial(f) then
        f.paidQuantumM=nil;f.paidRemainingM=nil;f.paidLastRaiseM=nil
        return false,"PAID_PARTIAL_INVALID"
    end
    return true,"PAID_PARTIAL_SEALED"
end

-- The terminal receipt must close the original height exactly, after
-- collision settlement, and originate from a previously paid reference.
function Model:sealSettledCompleted(journal,key,seq)
    local S,J=RealismExtensionsTerrainMainSettledSequence,RealismExtensionsTerrainGeometryJournal
    if self.quarantined or not S or not J or not journal or journal.quarantined
        or journal.pendingCount~=0 or journal.reservedObservationSlots~=0
        or journal.recoveryProofs[key] or type(seq)~="table" or not getmetatable(seq)
        or getmetatable(seq).__index~=S or seq.state~="COMPLETE"
        or seq.q~=self.quantumM or seq.unit~=journal.unitM
        or #seq.steps~=1 or #seq.receipts~=1 or seq.settled~=1 or seq.verified~=1 or seq.attempts~=1 then
        return false,"PAID_COMPLETED_SETTLEMENT_REQUIRED"
    end
    local s,r=seq.steps[1],seq.receipts[1]
    local c=r.candidateReceipt
    local f,item=journal.recoveryFences[key],self.entries[key]
    local a=item and item.recoveryAnchor
    if s.key~=key or s.direction~="UP" or r.collisionSettled~=true
        or not finite(r.confirmedMs) or r.confirmedMs<100
        or not c or c.verified~=true or c.paidPrior~=true or c.completed~=true
        or c.paidJournal~=journal or c.paidBudget~=self or c.paidFence~=f or c.paidAnchor~=a
        or journal.observations[key]~=nil or not f or not item or not a
        or f.trusted~=true or f.accounted~=true or f.completed~=true or f.pendingProof
        or f.originalY~=f.observedHeightM or journal:getHeight(f.x,f.z)~=f.originalY
        or s.x~=f.x or s.z~=f.z or r.beforeY~=s.beforeY or r.afterY~=s.afterY
        or c.beforeY~=r.beforeY or c.afterY~=r.afterY or r.afterY~=f.originalY
        or c.actualRaiseM~=r.afterY-r.beforeY
        or item.mode~="TARGET" or item.pending or item.epochTicket or not item.recoveryEpochPending
        or item.debtM~=0 or item.authorizedTargetM~=nil or item.committedM~=0 or item.demandTargetM~=0
        or a.journal~=journal or a.key~=key or a.afterY~=f.originalY or a.originalY~=f.originalY
        or a.recoveredDepthM~=0 or a.completed~=true or a.x~=f.x or a.z~=f.z then
        return false,"PAID_COMPLETED_REFERENCE_UNVERIFIED"
    end
    f.paidQuantumM=self.quantumM;f.paidRemainingM=0;f.paidLastRaiseM=c.actualRaiseM
    if not J.validPaidCompleted(f) then
        f.paidQuantumM=nil;f.paidRemainingM=nil;f.paidLastRaiseM=nil
        return false,"PAID_COMPLETED_INVALID"
    end
    return true,"PAID_COMPLETED_SEALED"
end

function Model:seedSettledCompleted(journal,key)
    local J=RealismExtensionsTerrainGeometryJournal
    if self.quarantined or not J or not journal or journal.quarantined
        or journal.paidPairVerified~=true or journal.pendingCount~=0
        or journal.reservedObservationSlots~=0 or journal.recoveryProofs[key]
        or self.entries[key] or journal.observations[key] then return false,"PAID_COMPLETED_PAIR_REQUIRED" end
    local f=journal.recoveryFences[key]
    if not J.validPaidCompleted(f) or f.paidQuantumM~=self.quantumM
        or journal:getHeight(f.x,f.z)~=f.originalY then return false,"PAID_COMPLETED_REFERENCE_UNVERIFIED" end
    local ok,why=self:seedPersistedRecovery(journal,key)
    if not ok then return false,why end
    self.entries[key].restoredRecoveryOnly=true
    return true,"PAID_COMPLETED_RESTORED"
end

function Model:seedSettledPartial(journal,key)
    local J=RealismExtensionsTerrainGeometryJournal
    if self.quarantined or not J or not journal or journal.quarantined
        or journal.paidPairVerified~=true or journal.pendingCount~=0
        or journal.reservedObservationSlots~=0 or journal.recoveryProofs[key]
        or self.entries[key] then return false,"PAID_PARTIAL_PAIR_REQUIRED" end
    local f,o=journal.recoveryFences[key],journal.observations[key]
    if not J.validPaidPartial(f) or f.paidQuantumM~=self.quantumM
        or not o or not o.owned or o.preREHeightM~=f.originalY
        or o.observedHeightM~=f.observedHeightM or o.x~=f.x or o.z~=f.z
        or journal:getHeight(f.x,f.z)~=f.observedHeightM
        or f.paidRemainingM>self.maxDebtM then return false,"PAID_PARTIAL_REFERENCE_UNVERIFIED" end
    local ok,why=self:seedPersistedRecovery(journal,key)
    if not ok then return false,why end
    self.entries[key].restoredRecoveryOnly=true
    return true,"PAID_PARTIAL_RESTORED"
end

-- Apply only a ONE-SHOT receipt issued by the geometry journal from
-- an independently verified native recovery callback with no collateral.
-- An ordinary 'worked area' event or Lua boolean is not physical proof.
-- Pure admission check for an isolated physical recovery. Settlement
-- still independently checks the actual journal-issued receipt.
function Model:preflightRecovery(key,depthM,quantumM)
    if self.quarantined then return false,"QUARANTINED" end
    if not finite(depthM) or not finite(quantumM)
        or not finite(self.quantumM)
        or math.abs(self.quantumM-quantumM)>0.000000001
        or depthM<quantumM-0.00001 then
        return false,"RECOVERY_QUANTUM_OR_DEPTH_MISMATCH"
    end
    local item=self.entries[key]
    if item==nil or item.mode~="TARGET" then
        return false,"NO_CUMULATIVE_TARGET"
    end
    if item.pending~=nil then return false,"VERTEX_PENDING" end
    if not finite(item.committedM)
        or math.abs(item.committedM-depthM)>0.00001 then
        return false,"RECOVERY_LEDGER_OR_DEPTH_MISMATCH"
    end
    return true,nil
end

function Model:syncVerifiedRecovery(journal,proof)
    if self.quarantined then return false,"QUARANTINED" end
    if type(journal)~="table"
        or type(journal.verifyRecoveryProof)~="function"
        or type(journal.consumeRecoveryProof)~="function"
        or type(proof)~="table"
        or type(proof.key)~="string" then
        return false,"RECOVERY_PROOF_REQUIRED"
    end
    local item=self.entries[proof.key]
    if item==nil or item.mode~="TARGET" then
        return false,"NO_CUMULATIVE_TARGET"
    end
    if item.pending~=nil then return false,"VERTEX_PENDING" end
    -- Preview MUST be pure. Otherwise an excessive or mismatched budget
    -- could spend a physical receipt and persist a trusted fence before
    -- discovering that the old owned depth was never actually paid for.
    local verified,why=journal:verifyRecoveryProof(proof)
    if verified==nil then
        self.quarantined=true
        return false,why
    end
    if math.abs((item.committedM or 0)-verified.beforeDepthM)>0.00001
        or verified.afterDepthM>=verified.beforeDepthM-0.00001 then
        self.quarantined=true
        return false,"RECOVERY_LEDGER_OR_DEPTH_MISMATCH"
    end
    local measured,commitWhy=journal:consumeRecoveryProof(proof)
    if measured==nil then
        self.quarantined=true
        return false,commitWhy
    end
    -- Reset paid depth to actual remaining physical depression, never
    -- to an unverified target. Crucially, freeze replay of the older
    -- source epoch so 'still wants 2q' cannot re-excavate the recovered
    -- 1q in the very next frame.
    item.committedM=measured.afterDepthM
    item.demandTargetM=measured.afterDepthM
    item.debtM=0
    item.recoveryEpochPending=true
    item.epochTicket=nil
    item.authorizedTargetM=nil
    -- Only this journal produced the consumed recovery proof. The native
    -- height is an anchor, not an inference from SpatialHistory or graphics.
    -- After a new process starts this RAM-only epoch authority is LOST;
    -- a production actuator needs an independently persisted epoch fence.
    local markedMs=self.clock()
    item.recoveryAnchor={
        journal=journal,key=measured.key,
        x=measured.x,z=measured.z,
        originalY=measured.originalY,afterY=measured.afterY,
        recoveredDepthM=measured.afterDepthM,
        completed=measured.completed,
        markedMs=finite(markedMs) and markedMs or nil,
        baseline=nil
    }
    self.stats.recoveryProofsApplied=
        self.stats.recoveryProofsApplied+1
    self.stats.recoveredDepthM=self.stats.recoveredDepthM
        +(measured.beforeDepthM-measured.afterDepthM)
    return true,measured.completed
end

-- Restore the safety fence, NOT an old source's excavation demand.
-- Journal v3 obtained this marker only after a successful physical native
-- recovery and reverified the same saved MAIN height after reload. A fully
-- restored vertex has no owned rut entry, so this tombstone is indispensable.
-- It never writes geometry or invents a prior wheel event.
function Model:seedPersistedRecovery(journal,key)
    if self.quarantined then return false,"QUARANTINED" end
    if type(key)~="string" or type(journal)~="table"
        or type(journal.getRecoveryFence)~="function"
        or type(journal.getHeight)~="function" then
        return false,"RECOVERY_FENCE_UNAVAILABLE"
    end
    if self.entries[key]~=nil then
        return false,"RECOVERY_TARGET_ALREADY_TRACKED"
    end
    local fence=journal:getRecoveryFence(key)
    if fence==nil then return false,"NO_PERSISTED_RECOVERY_FENCE" end
    if fence.trusted~=true then
        self.quarantined=true
        self.stats.unsafeRecoveryBootstraps=
            self.stats.unsafeRecoveryBootstraps+1
        return false,"PERSISTED_RECOVERY_FENCE_UNTRUSTED"
    end
    if fence.accounted~=true then
        self.quarantined=true
        self.stats.unsafeRecoveryBootstraps=
            self.stats.unsafeRecoveryBootstraps+1
        return false,"PERSISTED_RECOVERY_NOT_ACCOUNTED"
    end
    local current=journal:getHeight(fence.x,fence.z)
    if not finite(current) or not finite(fence.originalY)
        or math.abs(current-fence.observedHeightM)>0.00001 then
        self.quarantined=true
        return false,"PERSISTED_RECOVERY_HEIGHT_CHANGED"
    end
    local depth=math.max(0,fence.originalY-current)
    if not finite(depth) or depth>self.maxDebtM
        or not finite(fence.x) or not finite(fence.z) then
        self.quarantined=true
        return false,"PERSISTED_RECOVERY_DEPTH_UNSAFE"
    end
    local now=self.clock()
    if not finite(now) then return false,"SERVER_EPOCH_CLOCK_UNAVAILABLE" end
    self.entries[key]={
        mode="TARGET",debtM=0,pending=nil,
        demandTargetM=depth,committedM=depth,
        recoveryEpochPending=true,epochTicket=nil,
        authorizedTargetM=nil,
        recoveryAnchor={
            journal=journal,key=key,
            x=fence.x,z=fence.z,
            originalY=fence.originalY,afterY=current,
            recoveredDepthM=depth,completed=fence.completed,
            markedMs=now,baseline=nil
        }
    }
    self.stats.persistedRecoveryBootstraps=
        self.stats.persistedRecoveryBootstraps+1
    return true,"PERSISTED_RECOVERY_FENCE_RESTORED"
end

-- A second, independent post-repair wheel-source generation is needed
-- before fresh damage can be paid for. Caller-provided model data NEVER
-- counts as native terrain evidence, and this method performs NO write.
-- The first NEW sample after recovery establishes a NEW wheel exposure
-- baseline; it cannot itself authorize a q-step. A later continuous
-- traveled contact from the same wheel may demonstrate additional plastic
-- demand, still subject to all MAIN footprint and geometry writer gates.
--
-- The future wheel adapter MUST supply a dedicated post-repair cumulative
-- plastic-damage counter. Replaying SpatialHistory.rutDepthM or an older
-- SHADOW target is not this contract. This function is intentionally NOT
-- wired to a gameplay setter or an arbitrary console command.
function Model:observeFreshDamage(key,journal,sample)
    if self.quarantined then return nil,"QUARANTINED" end
    local item=self.entries[key]
    local anchor=item~=nil and item.recoveryAnchor or nil
    if item and item.restoredRecoveryOnly then return nil,"PERSISTED_PAID_RECOVERY_ONLY" end
    if item==nil or item.mode~="TARGET" or anchor==nil
        or (not item.recoveryEpochPending and item.epochTicket==nil) then
        return nil,"NO_VERIFIED_RECOVERY_EPOCH"
    end
    if item.pending~=nil then return nil,"VERTEX_PENDING" end
    if journal~=anchor.journal or type(journal.getHeight)~="function"
        or not finite(anchor.x) or not finite(anchor.z)
        or not finite(anchor.afterY) then
        return nil,"RECOVERY_JOURNAL_MISMATCH"
    end
    local nativeY=journal:getHeight(anchor.x,anchor.z)
    if not finite(nativeY) or math.abs(nativeY-anchor.afterY)>0.00001 then
        self.quarantined=true
        self.stats.freshEpochDrift=self.stats.freshEpochDrift+1
        local owned=journal.observations~=nil
            and journal.observations[key] or nil
        if owned~=nil then owned.owned=false end
        return nil,"RECOVERY_EPOCH_HEIGHT_DRIFT"
    end
    local owned=journal.observations~=nil
        and journal.observations[key] or nil
    if (anchor.completed and owned~=nil)
        or (not anchor.completed and
            (owned==nil or owned.owned~=true
                or math.abs((owned.preREHeightM or 0)-anchor.originalY)>0.00001
                or math.abs((owned.observedHeightM or 0)-anchor.afterY)>0.00001)) then
        self.quarantined=true
        return nil,"RECOVERY_EPOCH_OWNERSHIP_CHANGED"
    end
    local timestamp=self.clock()
    if type(sample)~="table" or not finite(timestamp)
        or not finite(anchor.markedMs) or timestamp<=anchor.markedMs
        or type(sample.wheelKey)~="string" or sample.wheelKey==""
        or not finite(sample.sequence) or sample.sequence<1
        or sample.sequence~=math.floor(sample.sequence)
        or not finite(sample.contactX) or not finite(sample.contactZ)
        or not finite(sample.freshCumulativeDamageM)
        or sample.freshCumulativeDamageM<0
        or sample.freshCumulativeDamageM>self.maxDebtM
        or sample.grounded~=true or sample.pathContinuity~=true
        or sample.mainGeometryState~="MAIN_RESEARCH_CANDIDATE" then
        self.stats.freshEpochRejected=self.stats.freshEpochRejected+1
        return nil,"FRESH_DAMAGE_SOURCE_NOT_VERIFIED"
    end
    -- One MAIN vertex is NOT every narrow wheel contact. Even an observed
    -- continuous travel segment must remain locally within its cell.
    local unit=tonumber(journal.unitM) or 0
    local dx=sample.contactX-anchor.x
    local dz=sample.contactZ-anchor.z
    if unit<=0 or dx*dx+dz*dz>(0.70*unit)^2 then
        return nil,"FRESH_DAMAGE_OUTSIDE_MAIN_VERTEX"
    end
    local first=anchor.baseline
    if first==nil then
        anchor.baseline={
            wheelKey=sample.wheelKey,sequence=sample.sequence,
            timeMs=timestamp,x=sample.contactX,z=sample.contactZ,
            damageM=sample.freshCumulativeDamageM
        }
        self.stats.freshEpochBaselines=self.stats.freshEpochBaselines+1
        return nil,"POST_RECOVERY_SOURCE_BASELINE"
    end
    if sample.wheelKey~=first.wheelKey
        or sample.sequence<=first.sequence or timestamp<=first.timeMs then
        return nil,"STALE_OR_DIFFERENT_WHEEL_SOURCE"
    end
    local movement=math.sqrt((sample.contactX-first.x)^2
        +(sample.contactZ-first.z)^2)
    if movement<math.max(0.20,unit*0.20) then
        return nil,"POST_RECOVERY_TRAVEL_NOT_PROVEN"
    end
    local fresh=sample.freshCumulativeDamageM-first.damageM
    if fresh<=0.00000001 or not finite(fresh) then
        return nil,"NO_POST_RECOVERY_DAMAGE_GROWTH"
    end
    -- Once a ticket is open, every additional funding event must advance
    -- BOTH the source sequence and genuinely NEW model demand. Repeating
    -- a prior frame/sequence can never enlarge the authorization.
    if item.epochTicket~=nil then
        if sample.sequence<=(anchor.lastAcceptedSequence or first.sequence) then
            return nil,"FRESH_EPOCH_SEQUENCE_REPLAY"
        end
        if fresh<=(anchor.lastAcceptedFreshM or 0)+0.00000001 then
            return nil,"FRESH_EPOCH_NO_ADDITIONAL_DAMAGE"
        end
    end
    -- This authorization is bounded to the physical remaining depth plus
    -- ONLY modeled incremental NEW damage; it is not an old model target.
    local target=anchor.recoveredDepthM+fresh
    if target>self.maxDebtM or target<item.committedM then
        return nil,"FRESH_DAMAGE_OVER_BUDGET"
    end
    if item.epochTicket==nil then
        self.nextDamageEpochId=self.nextDamageEpochId+1
        item.epochTicket={key=key,id=self.nextDamageEpochId}
        item.recoveryEpochPending=false
        self.stats.freshEpochOpened=self.stats.freshEpochOpened+1
    end
    item.authorizedTargetM=target
    anchor.lastAcceptedSequence=sample.sequence
    anchor.lastAcceptedFreshM=fresh
    return item.epochTicket,nil
end

-- The name is retained for old callers, but a boolean 'true' can NO
-- LONGER erase a paid physical depth or reopen a stale wheel target.
-- This records the verified completed recovery while retaining a
-- blocked new-demand-epoch tombstone for this process.
function Model:retireTarget(key,journal,proof)
    if type(proof)~="table" or proof.key~=key
        or proof.completed~=true then
        return false,"RECOVERY_PROOF_REQUIRED"
    end
    return self:syncVerifiedRecovery(journal,proof)
end

-- No-op plans retain their stored demand, so quantization never invents
-- material removal. A >one-step response quarantines future proposals.
function Model:settle(plan,beforeY,afterY)
    local item=type(plan)=="table" and self.entries[plan.key] or nil
    if item==nil or item.pending~=plan or plan.active~=true then
        return nil,"STALE_PLAN"
    end
    plan.active=false
    item.pending=nil
    self.stats.pending=math.max(0,self.stats.pending-1)
    if not finite(beforeY) or not finite(afterY) then
        self.stats.unavailable=self.stats.unavailable+1
        self.quarantined=true
        return nil,"HEIGHT_UNAVAILABLE"
    end
    local lowered=beforeY-afterY
    local errorM=math.abs(lowered-plan.stepM)
    self.stats.maxErrorM=math.max(self.stats.maxErrorM,errorM)
    if math.abs(lowered)<=self.toleranceM then
        self.stats.zeroEffect=self.stats.zeroEffect+1
        return {verified=false,loweringM=lowered,
            debtM=item.debtM}, "NO_MEASURABLE_EFFECT"
    end
    if errorM>self.toleranceM then
        -- A different native writer between request and readback may have
        -- contributed; this is an anomaly, NOT proof the actuator caused it.
        self.stats.anomalies=self.stats.anomalies+1
        self.quarantined=true
        return {verified=false,loweringM=lowered,
            debtM=item.debtM},"UNBOUNDED_OBSERVED_DELTA"
    end
    -- Native ownership is a measured height, not the nominal request.
    -- Debit the ACTUAL measured lowering so rounding/readback error cannot
    -- silently accumulate through a series of apparently successful steps.
    -- A writer can still change terrain without our attribution: this
    -- remains a bounded observation, not proof of native causality.
    -- A readback tolerance answers "did one q-sized step happen?", NOT
    -- "may we excavate a little more than the player requested?" These
    -- are separate contracts. The former 50-micrometer allowance here
    -- permitted q+0.02mm of measured lowering against a demand of q.
    -- Allow only a tiny floating-point comparison allowance (<=1nm
    -- for normal map quantums), never the 50um quantizer readback band.
    -- Any observed excess quarantines the research writer. This does not
    -- undo an already executed native edit; actual engine proof is still
    -- required before enabling automatic terrain writes.
    local accountingRoundoffM=math.max(0.000000001,
        math.abs(item.debtM)*0.0000001)
    if lowered>item.debtM+accountingRoundoffM then
        self.stats.anomalies=self.stats.anomalies+1
        self.quarantined=true
        return {verified=false,loweringM=lowered,
            debtM=item.debtM},"OBSERVED_LOWERING_EXCEEDS_DEBT"
    end
    item.debtM=math.max(0,item.debtM-lowered)
    if item.mode=="TARGET" then
        item.committedM=(item.committedM or 0)+lowered
        item.debtM=math.max(0,(item.demandTargetM or 0)-item.committedM)
        if item.recoveryAnchor~=nil and item.epochTicket~=nil then
            -- Each verified single-quantum write advances the physical
            -- anchor. A foreign subsequent move still trips the drift guard.
            item.recoveryAnchor.afterY=afterY
        end
    end
    self.stats.verified=self.stats.verified+1
    return {verified=true,loweringM=lowered,debtM=item.debtM},nil
end

function Model:cancel(plan)
    local item=type(plan)=="table" and self.entries[plan.key] or nil
    if item==nil or item.pending~=plan or plan.active~=true then
        return false,"STALE_PLAN"
    end
    plan.active=false
    item.pending=nil
    self.stats.pending=math.max(0,self.stats.pending-1)
    return true,nil
end

function Model:getDebt(key)
    local item=self.entries[key]
    return item~=nil and item.debtM or 0
end

return Model
