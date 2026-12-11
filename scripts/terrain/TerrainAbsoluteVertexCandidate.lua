-- Research-only ALTERNATIVE to additive TerrainDeformation brush.
-- NO production wiring and NO automatic write path. The GIANTS engine
-- documents setTerrainHeightAtWorldPos() as an absolute main-height setter,
-- but persistence, collision, fine 0.125m displacement and MP semantics are
-- UNPROVEN for this use. Requires explicitWrite=true and caller-provided
-- writeHeight to make any mutation. Never import for production automatically.
RealismExtensionsTerrainAbsoluteVertexCandidate =
    RealismExtensionsTerrainAbsoluteVertexCandidate or {}
local Candidate=RealismExtensionsTerrainAbsoluteVertexCandidate
Candidate.VERSION=2

local function finite(v)
    return type(v)=="number" and v==v
        and v~=math.huge and v~=-math.huge
end

function Candidate.new(options)
    options=options or {}
    local budget=options.budget
    local journal=options.journal
    if type(budget)~="table" or type(budget.request)~="function"
        or type(journal)~="table"
        or type(journal.begin)~="function"
        or not finite(journal.unitM) or journal.unitM<=0 then
        return nil,"CANDIDATE_DEPENDENCIES_UNAVAILABLE"
    end
    return setmetatable({
        budget=budget,
        journal=journal,
        explicitWrite=options.explicitWrite==true,
        writeHeight=options.writeHeight,
        verifyExclusive=options.verifyExclusive,
        stats={attempts=0,writes=0,verified=0,refused=0,
            noEffect=0,unsafe=0,writeErrors=0}
    },{__index=Candidate})
end

local function untrustTouched(journal,token)
    if type(token)~="table" then return end
    for _,v in ipairs(token.points or {}) do
        local e=journal.observations[v.key]
        if e~=nil then e.owned=false end
    end
end

-- A single grid-aligned native 1m vertex, not an arbitrarily centered
-- 0.2m wheel history cell. No neighborhood blending or fine-geometry claims.
-- The RE journal owns the just-in-time provenance and nearby side-effect scan.
function Candidate:applyOne(x,z,damageM,contract,epochTicket)
    self.stats.attempts=self.stats.attempts+1
    if self.explicitWrite~=true or type(self.writeHeight)~="function" then
        self.stats.refused=self.stats.refused+1
        return nil,"RESEARCH_WRITER_DISABLED"
    end
    if type(self.verifyExclusive)~="function" then
        self.stats.refused=self.stats.refused+1
        return nil,"EXCLUSIVITY_UNAVAILABLE"
    end
    local isOk,exclusive=pcall(self.verifyExclusive)
    if not isOk or exclusive~=true then
        self.stats.refused=self.stats.refused+1
        return nil,"EXCLUSIVITY_UNVERIFIED"
    end
    local journal,budget=self.journal,self.budget
    local unit=journal.unitM
    if not finite(x) or not finite(z)
        or math.abs(x/unit-math.floor(x/unit+0.5))>0.00001
        or math.abs(z/unit-math.floor(z/unit+0.5))>0.00001 then
        self.stats.refused=self.stats.refused+1
        return nil,"VERTEX_GRID_ALIGNMENT_UNVERIFIED"
    end
    local ix,iz=math.floor(x/unit+0.5),math.floor(z/unit+0.5)
    local key=tostring(ix)..":"..tostring(iz)
    -- Cover the complete 3x3 1m vertex neighborhood, including the
    -- DIAGONALS. Journal adds 0.75*unit to radius: 0.70+0.75=1.45,
    -- beyond sqrt(2) and thus all eight immediate neighbors. The former
    -- 0.30+0.75=1.05 envelope missed diagonal collateral entirely.
    -- A setter that silently alters a diagonal must NEVER be certified.
    local radius=unit*0.70
    local remaining,reason=journal:getLoweringBudget(
        x,z,radius,0.10,0.12)
    if not finite(remaining) or remaining<=0 then
        -- An untrusted/external height edit is not a budget that may
        -- silently accumulate more native rut debt for a later retry.
        -- Refuse BEFORE modifying the quantized write ledger.
        self.stats.refused=self.stats.refused+1
        return nil,reason or "NO_TRUSTED_NATIVE_HEIGHT_BUDGET"
    end
    -- A new empty quantizer must not bypass a certified recovery fence.
    -- The regional first-step authorization or the older verified fresh
    -- damage ticket is mandatory even when the caller supplies a valid q.
    local J=RealismExtensionsTerrainGeometryJournal
    local fence=journal.recoveryFences and journal.recoveryFences[key]
    if J and J.validPaidFence(fence) then
        local item=budget.entries and budget.entries[key]
        local regional=item and item.regionalReentry
        local anchor=item and item.recoveryAnchor
        if contract~="CUMULATIVE" or not epochTicket or not item
            or item.epochTicket~=epochTicket
            or not ((regional and regional.journal==journal and regional.fence==fence)
                or (anchor and anchor.journal==journal and anchor.key==key
                    and anchor.afterY==fence.observedHeightM and anchor.originalY==fence.originalY)) then
            self.stats.refused=self.stats.refused+1
            return nil,"PAID_RECOVERY_FENCE_REQUIRES_FRESH_TICKET"
        end
    end
    -- A saved MAIN height may already be RE-owned and physically lowered,
    -- while this in-memory quantizer ledger was re-created at map load.
    -- Reconcile from the journal's VERIFIED original-vs-current MAIN
    -- geometry BEFORE interpreting any cumulative target as fresh work.
    -- This also guards against an unobserved geometry epoch switch inside
    -- a running session. Never seed from visual wheel depth or model debt.
    if contract=="CUMULATIVE" then
        local owner=journal.observations[key]
        if owner~=nil then
            if owner.owned~=true
                or type(budget.seedOwnedTarget)~="function" then
                self.stats.refused=self.stats.refused+1
                return nil,"UNTRUSTED_OWNED_GEOMETRY_BOOTSTRAP"
            end
            local y=journal:getHeight(x,z)
            if not finite(y) or not finite(owner.preREHeightM) then
                self.stats.refused=self.stats.refused+1
                return nil,"OWNED_MAIN_HEIGHT_UNAVAILABLE"
            end
            local observedDepthM=owner.preREHeightM-y
            local seeded,seedWhy=budget:seedOwnedTarget(
                key,observedDepthM)
            if not seeded then
                self.stats.refused=self.stats.refused+1
                return nil,seedWhy
            end
        end
    end
    -- The cumulative contract is absolute depth measured from the
    -- original RE-owned baseline, across process restarts. New model
    -- wheel demand must therefore be translated into that SAME epoch
    -- by its caller, never passed as an arbitrary session-local delta.
    local plan,why
    if contract=="CUMULATIVE" then
        if type(budget.requestTarget)~="function" then
            return nil,"CUMULATIVE_BUDGET_UNAVAILABLE"
        end
        plan,why=budget:requestTarget(key,damageM,remaining,epochTicket)
    elseif contract==nil or contract=="INCREMENTAL" then
        plan,why=budget:request(key,damageM,remaining)
    else
        self.stats.refused=self.stats.refused+1
        return nil,"UNSUPPORTED_DAMAGE_CONTRACT"
    end
    if plan==nil then
        self.stats.refused=self.stats.refused+1
        return nil,why
    end
    local token,lockReason=journal:begin("ABS:"..key,x,z,radius)
    if token==nil then
        budget:cancel(plan)
        self.stats.refused=self.stats.refused+1
        return nil,lockReason
    end
    local function abort(reason)
        budget:cancel(plan)
        journal:complete(token,false)
        self.stats.refused=self.stats.refused+1
        return nil,reason
    end
    if #token.points~=9 then
        return abort("ABSOLUTE_3X3_NOT_VERIFIED")
    end
    -- Read/validate the entire 3x3 neighborhood again just before the
    -- physical setter. A broad 2mm queue-drift allowance is too large
    -- when we are proving a single ~3.9mm quantized vertex step.
    -- A foreign 0.1mm edit must NOT be silently folded into the next
    -- "exact" height update or certified as RE-owned geometry.
    local strictDriftM=math.min(budget.toleranceM,0.00001)
    local preflight,preReason=journal:validateBeforeSubmit(
        token,strictDriftM)
    if not preflight then
        -- A foreign MAIN height edit after the journal lock makes the
        -- experimental geometry epoch ambiguous. Even though OUR native
        -- setter was not called, retrying a stale cumulative target in
        -- the same session could attribute that foreign edit to RE.
        -- Permanently stop this research budget until a NEW isolated
        -- calibration/session; preserve debt only for diagnosis.
        if preReason=="QUEUED_GEOMETRY_DRIFT" then
            budget.quarantined=true
        end
        return abort(preReason)
    end
    -- Bracket the second exclusivity check with geometry validation.
    -- Native sampling can reveal a changed session; the exclusivity
    -- adapter can in turn change geometry. Neither check replaces the other.
    local stillOk,stillExclusive=pcall(self.verifyExclusive)
    if not stillOk or stillExclusive~=true then
        return abort("EXCLUSIVITY_CHANGED")
    end
    -- Compare with the already validated footprint without rebasing it.
    for _,p in ipairs(token.points) do
        local y=journal:getHeight(p.x,p.z)
        if not finite(y) or math.abs(y-p.beforeY)>strictDriftM then
            budget.quarantined=true
            journal:validateBeforeSubmit(token,strictDriftM)
            return abort("QUEUED_GEOMETRY_DRIFT")
        end
    end
    local before=journal:getHeight(x,z)
    if not finite(before) then return abort("PRE_HEIGHT_UNAVAILABLE") end
    -- Request the INTERIOR of the next lower quantization cell, not
    -- its top/bottom boundary. On a 16-bit MAIN map, before-q can fall
    -- a few floating-point ULPs *below* a cell boundary and accidentally
    -- request TWO steps if the native setter truncates downwards. A
    -- 0.75q proposal reaches one lower cell under either floor or
    -- nearest-cell quantization when the observed height is already on
    -- the native lattice. The FULL q must be funded in advance and
    -- readback must confirm exactly one q afterwards.
    --
    -- This deliberately does not authorize any map with an unverified
    -- vertical step or promise the engine follows either quantizer.
    -- If the real setter accepts 0.75q continuously or performs a
    -- different rounding rule, the post-write check FAILS CLOSED.
    local interiorFraction=0.75
    local target=before-plan.stepM*interiorFraction
    local ok,writeResult=pcall(self.writeHeight,x,z,target)
    -- A native setter adapter can signal refusal via boolean false without
    -- raising. Treat it as failure, never as a successful geometry write.
    if ok and writeResult==false then ok=false end
    local err=writeResult
    if not ok then
        budget.quarantined=true
        self.stats.writeErrors=self.stats.writeErrors+1
    else
        self.stats.writes=self.stats.writes+1
    end
    -- Readback occurs immediately; no GIANTS queue-job callback interval.
    -- Even then, this is NOT verified to synchronize/affect fine physical ruts.
    local after=journal:getHeight(x,z)
    local measured,measurementReason=budget:settle(plan,before,after)
    -- A coarse generic 50um movement threshold can miss collateral
    -- changes smaller than readback quantizer tolerance. Require ~1um
    -- precision for ALL vertices in the isolated 3x3 absolute trial;
    -- uncertain/noisy engines fail closed rather than certify ownership.
    local collateralThresholdM=math.min(budget.toleranceM,0.000001)
    local footprint,footprintReason=journal:complete(
        token,true,collateralThresholdM)
    local tolerance=budget.toleranceM
    local safe=ok and measured~=nil and measured.verified==true
        and footprint~=nil and footprint.movedVertices==1
        and footprint.loweredVertices==1
        and footprint.raisedVertices==0
        and math.abs(footprint.maxLowerM-plan.stepM)<=tolerance
    if not safe then
        budget.quarantined=true
        untrustTouched(journal,token)
        self.stats.unsafe=self.stats.unsafe+1
        if measured~=nil and measurementReason=="NO_MEASURABLE_EFFECT" then
            self.stats.noEffect=self.stats.noEffect+1
        end
        return {
            verified=false,plannedStepM=plan.stepM,beforeY=before,
            afterY=after,footprint=footprint
        },(not ok and tostring(err))
            or measurementReason or footprintReason or "UNTRUSTED_NATIVE_SIDE_EFFECT"
    end
    self.stats.verified=self.stats.verified+1
    local owner=journal.observations[key]
    return {
        verified=true,plannedStepM=plan.stepM,beforeY=before,
        afterY=after,footprint=footprint,
        -- RAM-only linkage; never serialize Lua identities.
        paidJournal=journal,paidBudget=budget,paidOwner=owner,
        paidRevision=owner and owner.paidRevision or nil
    },nil
end

return Candidate
