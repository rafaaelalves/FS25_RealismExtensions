-- Read-only bounded nominal UP schedule for completed-pass SHADOW credit.
-- No ownership inference for untouched neighbors, no writer or paid ledger.
-- Current absolute slope and known owned residual-depth slope are separate
-- constraints. An existing steep natural slope is NOT a flattening target.
RealismExtensionsTerrainWorkedRecoveryPlanner =
    RealismExtensionsTerrainWorkedRecoveryPlanner or {}
local P=RealismExtensionsTerrainWorkedRecoveryPlanner
P.VERSION=4
P.MAX_STEPS=16
local EPS=0.000001
local function finite(v)
    return type(v)=="number" and v==v and math.abs(v)~=math.huge
end
local function key(x,z) return tostring(x)..":"..tostring(z) end
local function integer(v)
    return finite(v) and v==math.floor(v) and math.abs(v)<=9999990
end
function P.plan(j,ix,iz,radius,q,gradient,maxSteps,observer,preDamage,allowMeasuredTerminal)
    local W=observer or RealismExtensionsTerrainWorkedPatchShadow
    if not W or type(j)~="table" or j.quarantined
        or j.pendingCount~=0 or j.reservedObservationSlots~=0
        or type(j.getHeight)~="function" or not finite(j.unitM)
        or j.unitM<=0 or type(j.observations)~="table"
        or type(j.recoveryFences)~="table" or type(j.pendingByVertex)~="table" then
        return nil,"WORK_RECOVERY_JOURNAL_NOT_IDLE"
    end
    if not integer(ix) or not integer(iz) or not integer(radius)
        or radius<1 or radius>2 or not finite(q) or q<0.003 or q>0.012
        or not finite(gradient) or gradient<=0 or gradient>0.20
        or not integer(maxSteps) or maxSteps<1 or maxSteps>P.MAX_STEPS then
        return nil,"WORK_RECOVERY_PLAN_INPUT_INVALID"
    end
    -- Optional complete pre-damage snapshot is research-only. The
    -- disposable adapter must have captured it before its own verified
    -- writes and guarded all unchanged heights throughout the trial.
    -- Do not infer this snapshot from a historical rut or current slope.
    if preDamage~=nil and type(preDamage)~="table" then
        return nil,"WORK_RECOVERY_BASELINE_INVALID"
    end
    local u=j.unitM
    local points,grid,steps={}, {}, {}
    local requested,terminal,creditVertices,measuredRequested=0,0,0,0
    -- A two-vertex halo allows peak checks at the neighbors of every
    -- potentially raised vertex. All halo points are fixed current heights.
    for x=ix-radius-2,ix+radius+2 do
        for z=iz-radius-2,iz+radius+2 do
            local k=key(x,z)
            local y=j:getHeight(x*u,z*u)
            if not finite(y) then return nil,"WORK_RECOVERY_HEIGHT_UNAVAILABLE:"..k end
            local fence=j.recoveryFences[k]
            local partial=fence and W.partialReference and W.partialReference(j,k)
            local completed=fence and W.completedReference and W.completedReference(j,k)
            if j.pendingByVertex[k] or (fence and not partial and not completed) then
                return nil,"WORK_RECOVERY_PENDING_OR_FENCED:"..k
            end
            local o=j.observations[k]
            local p={key=k,ix=x,iz=z,x=x*u,z=z*u,beforeY=y,y=y,
                owner=o,fence=fence,partialRecovery=partial==true,
                completedReference=completed==true,steps=0,capSteps=0,
                halo=math.abs(x-ix)>radius or math.abs(z-iz)>radius}
            if o then
                if o.owned~=true or o.x~=p.x or o.z~=p.z
                    or not finite(o.preREHeightM) or not finite(o.observedHeightM)
                    or math.abs(o.observedHeightM-y)>EPS
                    or o.preREHeightM<y or o.preREHeightM-y>0.10 then
                    return nil,"WORK_RECOVERY_UNTRUSTED_REFERENCE:"..k
                end
                p.originalY=o.preREHeightM
                p.depthM=o.preREHeightM-y
            end
            if completed then p.originalY=y;p.depthM=0 end
            if preDamage then
                local original=preDamage[k]
                if not finite(original) or math.abs(original-(p.originalY or y))>EPS then
                    return nil,"WORK_RECOVERY_BASELINE_MISMATCH:"..k
                end
                p.baselineY=original
            end
            if not p.halo and not completed then
                local credit,why=W.previewCredit(j,k,q)
                if credit then
                    if not o or credit.originalY~=p.originalY
                        or math.abs(credit.beforeY-y)>EPS
                        or not finite(credit.creditM) or credit.creditM<0
                        or not integer(credit.nominalWholeSteps)
                        or credit.nominalWholeSteps<0
                        or credit.creditM>p.depthM+EPS then
                        return nil,"WORK_RECOVERY_CREDIT_MISMATCH:"..k
                    end
                    p.creditM=credit.creditM
                    p.creditPasses=credit.passes
                    local cap=math.min(p.depthM,p.creditM)
                    p.capSteps=math.min(credit.nominalWholeSteps,math.floor(cap/q))
                    if p.capSteps*q>cap then p.capSteps=p.capSteps-1 end
                    p.terminalMeasuredCandidate=credit.terminalMeasuredCandidate
                    if p.terminalMeasuredCandidate then terminal=terminal+1 end
                    -- After reload, a certified partial seal may fund
                    -- exact terminal closure using ONLY the current
                    -- envelope. Do not fabricate an old neighbor snapshot.
                    local restored=not preDamage and W.persistedPartialReference
                        and W.persistedPartialReference(j,k)
                    local direct=W.paidDownTerminal and W.paidDownTerminal(j,k,q)
                    if allowMeasuredTerminal==true and (((preDamage or restored) and partial) or direct)
                        and p.capSteps==0 and p.terminalMeasuredCandidate
                        and W.measuredTerminal then
                        local t=W.measuredTerminal(j,k,q)
                        if t and t.beforeY==y and t.originalY==p.originalY
                            and t.raiseM==p.depthM and t.raiseM==p.creditM then
                            p.measuredTerminal=true;p.capSteps=1
                            measuredRequested=measuredRequested+1
                        end
                    end
                    if allowMeasuredTerminal==true and maxSteps==1 and p.capSteps==0
                        and partial and (preDamage or restored) and W.plowContinuation then
                        local d=W.plowContinuation(j,k,q)
                        if d and d==p.creditM and 2*d==p.depthM then
                            p.plowRaiseM=d;p.capSteps=1
                        end
                    end
                    requested=requested+p.capSteps
                    creditVertices=creditVertices+1
                elseif why~="NO_COMPLETED_PASS_CREDIT" and why~="CREDIT_JOURNAL_CHANGED" then
                    return nil,"WORK_RECOVERY_"..tostring(why)..":"..k
                end
            end
            points[#points+1]=p;grid[k]=p
        end
    end
    local function at(p,dx,dz) return grid[key(p.ix+dx,p.iz+dz)] end
    local function peak(p,field)
        local a,b,c,d=at(p,-1,0),at(p,1,0),at(p,0,-1),at(p,0,1)
        if not (a and b and c and d) then return nil end
        return math.max(0,p[field]-(a[field]+b[field])*0.5,
            p[field]-(c[field]+d[field])*0.5)
    end
    local function eligible(p)
        if p.steps>=p.capSteps then return false end
        local nextY=p.measuredTerminal and p.originalY or p.beforeY+(p.steps+1)*(p.plowRaiseM or q)
        local cost=p.measuredTerminal and p.depthM or (p.steps+1)*(p.plowRaiseM or q)
        if nextY>p.originalY or cost>p.creditM then return false,"CREDIT_OR_ORIGINAL_LIMIT" end
        for dx=-1,1 do for dz=-1,1 do
            if dx~=0 or dz~=0 then
                local n=at(p,dx,dz)
                local bound=gradient*u*math.sqrt(dx*dx+dz*dz)
                -- Existing slope can be steep, but do not worsen an edge
                -- beyond its ORIGINAL observed magnitude or the test cap.
                local edgeLimit=math.max(bound,math.abs(p.beforeY-n.beforeY))
                if p.baselineY and n.baselineY then
                    edgeLimit=math.max(edgeLimit,math.abs(p.baselineY-n.baselineY))
                end
                if math.abs(nextY-n.y)>edgeLimit+EPS then
                    return false,"ABSOLUTE_EDGE:"..n.key
                end
                if n.originalY then
                    local residual=p.originalY-nextY
                    local other=n.originalY-n.y
                    if math.abs(residual-other)>math.max(bound,
                        math.abs(p.depthM-n.depthM))+EPS then return false,"RESIDUAL_EDGE:"..n.key end
                end
            end
        end end
        -- Check newly introduced axial positive relief at the candidate
        -- and its four neighbors. Never make an existing peak worse than
        -- the starting peak, except within the explicit research envelope.
        local oldY=p.y
        p.y=nextY
        local allowed,why=true,nil
        for _,v in ipairs({p,at(p,-1,0),at(p,1,0),at(p,0,-1),at(p,0,1)}) do
            local limit=math.max(peak(v,"beforeY"),gradient*u)
            if preDamage then limit=math.max(limit,peak(v,"baselineY")) end
            if peak(v,"y")>limit+EPS then allowed=false;why="AXIAL_PEAK:"..v.key;break end
        end
        p.y=oldY
        return allowed,why
    end
    while #steps<maxSteps do
        local best
        for _,p in ipairs(points) do
            if not p.halo and eligible(p) then
                -- Deepest remaining owned depression first; stable grid
                -- order breaks ties. Re-evaluate every edge after each step.
                if not best or p.originalY-p.y>best.originalY-best.y then best=p end
            end
        end
        if not best then break end
        local before=best.y
        best.steps=best.steps+1
        best.y=best.measuredTerminal and best.originalY or best.beforeY+best.steps*(best.plowRaiseM or q)
        steps[#steps+1]={key=best.key,x=best.x,z=best.z,
            beforeY=before,nominalAfterY=best.y,
            nominalRaiseM=q,originalY=best.originalY,
            measuredTerminal=best.measuredTerminal==true,
            plowRaiseM=best.plowRaiseM,
            requiredCreditM=best.measuredTerminal and best.depthM or best.plowRaiseM or q}
    end
    -- Re-read original physical state, not the simulated state. No plan
    -- from a moving reference or from a replaced observation is returned.
    if j.quarantined or j.pendingCount~=0 or j.reservedObservationSlots~=0
        or j.unitM~=u then return nil,"WORK_RECOVERY_SNAPSHOT_CHANGED" end
    local withheld=0
    local blockers={}
    for _,p in ipairs(points) do
        local y=j:getHeight(p.x,p.z)
        if not finite(y) or math.abs(y-p.beforeY)>EPS
            or j.observations[p.key]~=p.owner or j.pendingByVertex[p.key]
            or j.recoveryFences[p.key]~=p.fence
            or (p.fence and not W.partialReference(j,p.key)
                and not (p.completedReference and W.completedReference(j,p.key)))
            or (p.owner and (p.owner.owned~=true or p.owner.preREHeightM~=p.originalY
                or p.owner.x~=p.x or p.owner.z~=p.z
                or not finite(p.owner.observedHeightM)
                or math.abs(p.owner.observedHeightM-y)>EPS)) then
            return nil,"WORK_RECOVERY_SNAPSHOT_CHANGED:"..p.key
        end
        if p.creditM then
            local c=W.previewCredit(j,p.key,q)
            if not c or c.creditM~=p.creditM or c.passes~=p.creditPasses then
                return nil,"WORK_RECOVERY_CREDIT_CHANGED:"..p.key
            end
            if p.plowRaiseM and W.plowContinuation(j,p.key,q)~=p.plowRaiseM then
                return nil,"WORK_RECOVERY_PLOW_CHANGED:"..p.key
            end
            if p.measuredTerminal then
                local t=W.measuredTerminal(j,p.key,q)
                if not t or t.beforeY~=p.beforeY or t.originalY~=p.originalY
                    or t.raiseM~=p.depthM then
                    return nil,"WORK_RECOVERY_TERMINAL_CHANGED:"..p.key
                end
            end
        end
        if p.steps<p.capSteps then
            local allowed,why=eligible(p)
            if not allowed then
                withheld=withheld+p.capSteps-p.steps
                blockers[#blockers+1]={key=p.key,reason=why or "STEP_UNAVAILABLE"}
            end
        end
        p.nominalTargetY=p.y
        p.nominalRemainingDepthM=p.originalY and p.originalY-p.y or nil
        p.owner=nil;p.fence=nil -- no mutable journal entries escape the diagnostic
    end
    local remaining=requested-#steps
    local state=requested==0 and (terminal>0 and "TERMINAL_RESEARCH_ONLY" or "NO_WHOLE_CREDIT")
        or remaining==0 and (measuredRequested>0 and "MEASURED_TERMINAL_PLAN_COMPLETE" or "NOMINAL_PLAN_COMPLETE")
        or #steps==maxSteps and "STEP_LIMIT_REACHED"
        or "GEOMETRY_WITHHELD"
    return {state=state,points=points,steps=steps,requestedSteps=requested,
        plannedSteps=#steps,remainingSteps=remaining,
        locallyWithheldSteps=withheld,terminalCandidates=terminal,
        measuredTerminalRequested=measuredRequested,
        creditVertices=creditVertices,quantumM=q,gradient=gradient,
        blockers=blockers,hasPreDamageSnapshot=preDamage~=nil,
        doesNotWrite=true,authorizesMainWrite=false},nil
end
return P
