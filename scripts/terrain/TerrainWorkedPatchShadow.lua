-- SHADOW tillage evidence only. No journal mutation, ownership, setter,
-- budget reservation, or retirement of native debt. A processed-area
-- callback does NOT prove every location inside its work parallelogram
-- was actually processed. Grid samples estimate geometric union, not
-- certified coverage or native interpolation support.
-- Each observer has independent pass masks and credit. The default
-- observer remains attached to the live SHADOW journal.
local function newObserver(options,career)
local W={}
local privateContinuation=type(options)=="table" and options.privateContinuation==true
local continuations={}
local closed={}
local multiContinuation=privateContinuation and options.multiContinuation==true
local boundaryMs=nil
local function careerBound(j,b)
    return career and g_server~=nil and RealismExtensionsTerrainRuntime==career.rt
        and career.rt.geometryJournal==j and j==career.j
        and (b==nil or b==career.b) and career.rt.absoluteHeightBudget==nil
end
function W.isCareerBound(j,b)return careerBound(j,b)==true end
local function denied(j,b)
    local rt=RealismExtensionsTerrainRuntime
    if career then return not careerBound(j,b) end
    return rt and (j==rt.geometryJournal or (b~=nil and b==rt.absoluteHeightBudget))
end
W.VERSION=7
W.SAMPLES=8
W.MIN_COVERAGE=0.75 -- research threshold, not native admission
W.MAX_BBOX=120
W.MAX_PER_PASS=512
W.MAX_CREDITS=4096
W.MIN_PASS_MS=250
W.MIN_LOCAL_TRAVEL_UNIT=0.25
local EPS=0.00001
local function finite(v)
    return type(v)=="number" and v==v and math.abs(v)~=math.huge
end
function W.reset()
    W.byVehicle=setmetatable({}, {__mode="k"})
    W.credits={};W.creditCount=0;W.creditJournal=nil
    continuations={};closed={};boundaryMs=nil
    W.stats={creditedPassVertices=0,creditRejected=0,creditInvalidated=0,
        creditCapacity=0,creditOverlap=0,creditAddedM=0,
        events=0,rejected=0,bboxRefused=0,noReference=0,
        untrusted=0,epochBlocked=0,capacity=0,stale=0,
        uniquePassVertices=0,newSamples=0,coverageReady=0,
        estimatedGainSumM=0,peakGainM=0,repeatEvents=0}
end
W.reset()
local function key(x,z) return tostring(x)..":"..tostring(z) end
local function sameReference(row,o,y)
    return type(o)=="table" and finite(y) and finite(o.observedHeightM)
        and o==row.owner and o.owned==true
        and o.preREHeightM==row.originalY
        and math.abs(y-row.beforeY)<=EPS
        and math.abs(o.observedHeightM-row.beforeY)<=EPS
end
local function invalidate(k)
    if W.credits[k] then
        W.credits[k]=nil
        W.creditCount=W.creditCount-1
        W.stats.creditInvalidated=W.stats.creditInvalidated+1
    end
end
local function bindJournal(j)
    if W.creditJournal~=j then
        W.credits={};W.creditCount=0;W.creditJournal=j
        continuations={};closed={};boundaryMs=nil
    end
end
-- A partial recovery fence is never a fresh wheel epoch. Only this
-- explicitly private observer can retain a receipt-bound agricultural
-- continuation. A saved fence or an arbitrary owned rut is insufficient.
function W.partialReference(j,k,b)
    local c=continuations[k]
    local rt=RealismExtensionsTerrainRuntime
    if not privateContinuation or not c or j~=W.creditJournal
        or denied(j,b)
        or j.quarantined or j.pendingByVertex[k] or j.recoveryProofs[k]
        or (b and b~=c.budget) or c.budget.quarantined then return false end
    local f=j.recoveryFences[k]
    local o=j.observations[k]
    local item=c.budget.entries[k]
    local a=item and item.recoveryAnchor
    local y=j:getHeight(c.x,c.z)
    return f==c.fence and f.trusted==true and f.accounted==true
        and f.pendingProof~=true and f.completed==false
        and f.x==c.x and f.z==c.z and f.originalY==c.originalY
        and f.observedHeightM==c.afterY
        and o==c.owner and o.owned==true and o.x==c.x and o.z==c.z
        and o.preREHeightM==c.originalY and o.observedHeightM==c.afterY
        and finite(y) and math.abs(y-c.afterY)<=0.000001
        and item==c.item and item.mode=="TARGET" and not item.pending
        and item.recoveryEpochPending==true and item.epochTicket==nil
        and item.authorizedTargetM==nil and item.debtM==0
        and item.committedM==c.depthM and item.demandTargetM==c.depthM
        and a==c.anchor and a.journal==j and a.key==k
        and a.x==c.x and a.z==c.z and a.originalY==c.originalY
        and a.afterY==c.afterY and a.recoveredDepthM==c.depthM
        and a.completed==false
end
-- Rebind only a new private observer to an exact paired partial seal.
-- Nothing from the old session's effort survives, including open masks.
function W.restorePersistedPartial(j,k,b,nowMs)
    local rt=RealismExtensionsTerrainRuntime
    local J=RealismExtensionsTerrainGeometryJournal
    if not privateContinuation or not J or not j or not b or j.quarantined or b.quarantined
        or denied(j,b)
        or W.creditJournal~=nil or W.creditCount~=0 or next(W.byVehicle)~=nil
        or j.paidPairVerified~=true or j.pendingCount~=0 or j.reservedObservationSlots~=0
        or j.recoveryProofs[k] or not finite(nowMs) then return false,"PARTIAL_RESTORE_CONTEXT" end
    local f,o,item=j.recoveryFences[k],j.observations[k],b.entries[k]
    local a=item and item.recoveryAnchor
    if not J.validPaidPartial(f) or not o or not a
        or not item.restoredRecoveryOnly or b.quantumM~=f.paidQuantumM
        or not finite(a.markedMs) or nowMs<a.markedMs or a.baseline~=nil then
        return false,"PARTIAL_RESTORE_REFERENCE"
    end
    bindJournal(j)
    continuations[k]={fence=f,owner=o,budget=b,item=item,anchor=a,x=f.x,z=f.z,
        originalY=f.originalY,afterY=f.observedHeightM,depthM=f.paidRemainingM,lastRaiseM=f.paidLastRaiseM,
        restoredPair=true}
    boundaryMs=nowMs
    if not W.partialReference(j,k,b) or j:getHeight(f.x,f.z)~=f.observedHeightM then
        W.reset();return false,"PARTIAL_RESTORE_REFERENCE"
    end
    return true,"PARTIAL_RESTORED_NO_CREDIT"
end
-- Explicit persisted continuation capability, never inferred from an
-- arbitrary fence or from a caller-provided historical terrain envelope.
function W.persistedPartialReference(j,k,b)
    local c=continuations[k]
    local J=RealismExtensionsTerrainGeometryJournal
    return J~=nil and c~=nil and c.restoredPair==true and j.paidPairVerified==true
        and J.validPaidPartial(c.fence) and c.fence.paidQuantumM==c.budget.quantumM
        and c.fence.paidRemainingM==c.depthM and c.fence.paidLastRaiseM==c.lastRaiseM
        and j:getHeight(c.x,c.z)==c.afterY and W.partialReference(j,k,b)
end
-- Closed vertices may be fixed neighbors in this SAME private regional
-- lifecycle, never new paid/work targets. An immediate UP receipt alone
-- does not grant this capability; require the separate settled sequence.
function W.completedReference(j,k,b)
    local c=closed[k]
    if not multiContinuation or not c or not c.settled or j~=W.creditJournal
        or denied(j,b)
        or j.quarantined or j.pendingByVertex[k] or j.recoveryProofs[k]
        or (b and b~=c.budget) or c.budget.quarantined then return false end
    local f=j.recoveryFences[k]
    local item=c.budget.entries[k]
    local a=item and item.recoveryAnchor
    return f==c.fence and f.trusted==true and f.accounted==true and f.completed==true
        and not f.pendingProof and f.originalY==c.y and f.observedHeightM==c.y
        and f.x==c.x and f.z==c.z and j:getHeight(c.x,c.z)==c.y
        and j.observations[k]==nil and item==c.item and a==c.anchor
        and item.mode=="TARGET" and item.committedM==0 and item.demandTargetM==0
        and item.debtM==0 and item.recoveryEpochPending==true and not item.pending
        and not item.epochTicket and not item.authorizedTargetM
        and a.journal==j and a.key==k and a.completed==true and a.originalY==c.y
        and a.afterY==c.y and a.recoveredDepthM==0 and a.x==c.x and a.z==c.z
end
function W.confirmCompleted(j,k,b,seq)
    local c=closed[k]
    local S=RealismExtensionsTerrainMainSettledSequence
    if not multiContinuation or not c or c.settled or not S or type(seq)~="table"
        or not getmetatable(seq) or getmetatable(seq).__index~=S
        or seq.state~="COMPLETE" or seq.settled~=1 or seq.verified~=1 or seq.attempts~=1
        or seq.q~=b.quantumM or seq.unit~=j.unitM or #seq.steps~=1 or #seq.receipts~=1 then return false end
    local step,v=seq.steps[1],seq.receipts[1]
    local a=v.candidateReceipt
    if step.key~=k or step.direction~="UP" or v.collisionSettled~=true
        or not finite(v.confirmedMs) or v.confirmedMs<100
        or not a or a.verified~=true or a.completed~=true or a.paidPrior~=true
        or a.paidJournal~=j or a.paidBudget~=b or a.paidFence~=c.fence
        or a.paidAnchor~=c.anchor or a.afterY~=c.y or v.afterY~=c.y
        or step.afterY~=c.y then return false end
    c.settled=true
    if not W.completedReference(j,k,b) then c.settled=false;return false end
    return true
end
-- Atomic bounded multi-vertex restart: validate all selected saved
-- partial/completed references before publishing a fresh observer.
-- No historic work credit or raw historic neighbor snapshot survives.
function W.restorePersistedRegion(j,keys,b,nowMs)
    local rt=RealismExtensionsTerrainRuntime
    local J=RealismExtensionsTerrainGeometryJournal
    if not multiContinuation or not J or not j or not b or j.quarantined or b.quarantined
        or denied(j,b)
        or W.creditJournal~=nil or W.creditCount~=0 or next(W.byVehicle)~=nil
        or j.paidPairVerified~=true or j.pendingCount~=0 or j.reservedObservationSlots~=0
        or type(keys)~="table" or #keys<1 or #keys>49 or not finite(nowMs) then
        return false,"REGION_RESTORE_CONTEXT"
    end
    local pending,done,seen={},{},{}
    for _,k in ipairs(keys) do
        if type(k)~="string" or seen[k] or j.recoveryProofs[k] or j.pendingByVertex[k] then
            return false,"REGION_RESTORE_KEY"
        end
        seen[k]=true
        local f,o,item=j.recoveryFences[k],j.observations[k],b.entries[k]
        local a=item and item.recoveryAnchor
        if not J.validPaidFence(f) or f.paidQuantumM~=b.quantumM
            or not a or not item.restoredRecoveryOnly or not finite(a.markedMs)
            or nowMs<a.markedMs or a.baseline~=nil or j:getHeight(f.x,f.z)~=f.observedHeightM then
            return false,"REGION_RESTORE_REFERENCE:"..k
        end
        if f.completed then
            done[k]={fence=f,item=item,anchor=a,budget=b,x=f.x,z=f.z,y=f.originalY,settled=true}
        else
            pending[k]={fence=f,owner=o,budget=b,item=item,anchor=a,x=f.x,z=f.z,
                originalY=f.originalY,afterY=f.observedHeightM,depthM=f.paidRemainingM,
                lastRaiseM=f.paidLastRaiseM,restoredPair=true,passesAtTransfer=0}
        end
    end
    bindJournal(j);continuations=pending;closed=done;boundaryMs=nowMs
    for k in pairs(pending) do
        if not W.persistedPartialReference(j,k,b) then W.reset();return false,"REGION_PARTIAL_CHANGED:"..k end
    end
    for k in pairs(done) do
        if not W.completedReference(j,k,b) then W.reset();return false,"REGION_COMPLETED_CHANGED:"..k end
    end
    return true,"REGION_RESTORED_NO_CREDIT"
end
local function currentReference(j,k,row)
    if not j or j.quarantined or j.pendingByVertex[k]~=nil
        or (j.recoveryFences[k]~=nil and not W.partialReference(j,k)) then return false end
    local o=j.observations[k]
    return type(o)=="table" and finite(o.x) and finite(o.z)
        and sameReference(row,o,j:getHeight(o.x,o.z))
end
-- Only real root-node position evidence may accumulate local travel.
-- No centroid fallback for this credit: different work-area fragments
-- can have different centers even when the combination has not moved.
local function observeTravel(row,op)
    local root=op.rootVehicle or op.vehicle
    local node=root and root.rootNode
    if node==nil or node==0 or type(getWorldTranslation)~="function"
        or not finite(op.nowMs) then return end
    local ok,x,_,z=pcall(getWorldTranslation,node)
    if not ok or not finite(x) or not finite(z) then return end
    if row.travelMs==nil then
        row.travelMs=op.nowMs
        row.firstX,row.firstZ=x,z
        row.lastX,row.lastZ=x,z
        row.localSpanM=0
    elseif op.nowMs>row.travelMs then
        local step=math.sqrt((x-row.lastX)^2+(z-row.lastZ)^2)
        if step>30 then row.invalid=true;return end
        row.travelMs=op.nowMs
        row.lastX,row.lastZ=x,z
        row.localSpanM=math.max(row.localSpanM,
            math.sqrt((x-row.firstX)^2+(z-row.firstZ)^2))
    elseif op.nowMs<row.travelMs then row.invalid=true end
end
-- GIANTS exposes a plow packer through either tillage callback. Keep
-- the actual specialization bound to its pass, never infer it from 90%.
local function isPlow(profile,kind,vehicle)
    local profiles=RealismExtensionsTillageRecoveryProfiles
    if not profile or profile.surfaceRegrade01~=0.90 or not profiles
        or not profiles.PROFILES or profiles.PROFILES[profile.id]~=profile then return false end
    if profile.id=="PLOW" then return kind=="PLOW" and vehicle.spec_plowPacker==nil end
    return profile.id=="PLOW_PACKER" and (kind=="PLOW" or kind=="CULTIVATOR")
        and type(vehicle.spec_plowPacker)=="table"
end
local function isPowerHarrow(profile)
    local profiles=RealismExtensionsTillageRecoveryProfiles
    return profile and profile.id=="POWER_HARROW" and profile.surfaceFinish01==1
        and profiles and profiles.PROFILES and profiles.PROFILES.POWER_HARROW==profile
end
-- Routing and observation share a conservative, all-or-nothing bound.
-- Small rectangles keep the original fast path. On diagonals the empty
-- corners of the enclosing box can exceed the budget by themselves.
function W.workBounds(g,u)
    if type(g)~="table" or not finite(u) or u<=0 then return nil,"WORK_GEOMETRY_INVALID" end
    for _,k in ipairs({"xs","zs","ux","uz","vx","vz"}) do
        if not finite(g[k]) or math.abs(g[k])>1e7 then
            return nil,"WORK_GEOMETRY_INVALID"
        end
    end
    local det=g.ux*g.vz-g.uz*g.vx
    if math.abs(det)<1e-6 then
        return nil,"WORK_GEOMETRY_DEGENERATE"
    end
    local x0,x1,x2,x3=g.xs,g.xs+g.ux,g.xs+g.vx,g.xs+g.ux+g.vx
    local z0,z1,z2,z3=g.zs,g.zs+g.uz,g.zs+g.vz,g.zs+g.uz+g.vz
    local loX,hiX=math.ceil(math.min(x0,x1,x2,x3)/u-0.5),
        math.floor(math.max(x0,x1,x2,x3)/u+0.5)
    local loZ,hiZ=math.ceil(math.min(z0,z1,z2,z3)/u-0.5),
        math.floor(math.max(z0,z1,z2,z3)/u+0.5)
    local nx,nz=hiX-loX+1,hiZ-loZ+1
    if nx<1 or nz<1 or nx>W.MAX_BBOX or nz>W.MAX_BBOX
        or math.max(math.abs(loX),math.abs(hiX),math.abs(loZ),math.abs(hiZ))>1e7 then
        return nil,"WORK_BBOX_LIMIT"
    end
    if nx*nz<=W.MAX_BBOX then return loX,hiX,loZ,hiZ,nil,det end
    -- Project along the edge with the larger X span. At fixed X the
    -- other edge contributes between zero and its signed Z offset.
    -- Expand for half a cell on each axis. Only the 8x8 mask grants work.
    local dx,dz,otherX,otherZ=g.ux,g.uz,g.vx,g.vz
    if math.abs(dx)<math.abs(otherX) then dx,dz,otherX,otherZ=otherX,otherZ,dx,dz end
    local slope=dz/dx
    local offset=otherZ-slope*otherX
    local pad=(1+math.abs(slope))*.5
    local columns,count={},0
    for x=loX,hiX do
        local z=(g.zs+(x*u-g.xs)*slope)/u
        local first=math.max(loZ,math.ceil(z+math.min(0,offset)/u-pad))
        local last=math.min(hiZ,math.floor(z+math.max(0,offset)/u+pad))
        count=count+math.max(0,last-first+1)
        if count>W.MAX_BBOX then return nil,"WORK_BBOX_LIMIT" end
        columns[x]={first,last}
    end
    return loX,hiX,loZ,hiZ,columns,det
end
function W.observe(operation,passId,journal)
    local st=W.stats
    if type(operation)~="table" or operation.physicallyWorking~=true
        or not finite(operation.processedArea) or operation.processedArea<=0
        or not finite(operation.speedKph) or operation.speedKph<=0.5
        or not finite(passId) or passId<=0
        or type(operation.vehicle)~="table"
        or type(journal)~="table" or journal.quarantined
        or (career and not careerBound(journal))
        or not finite(journal.unitM) or journal.unitM<=0
        or type(journal.getHeight)~="function" then
        st.rejected=st.rejected+1
        return nil,"WORK_EVIDENCE_UNAVAILABLE"
    end
    bindJournal(journal)
    if boundaryMs and (not finite(operation.nowMs) or operation.nowMs<=boundaryMs) then
        st.rejected=st.rejected+1
        return nil,"WORK_BEFORE_RECOVERY_BOUNDARY"
    end
    local g=operation.geometry
    local profile=operation.toolProfile
    if type(g)~="table" or type(profile)~="table"
        or type(profile.id)~="string" or not finite(profile.surfaceRegrade01)
        or profile.surfaceRegrade01<=0 or profile.surfaceRegrade01>1 then
        st.rejected=st.rejected+1
        return nil,"WORK_GEOMETRY_OR_PROFILE_INVALID"
    end
    local u=journal.unitM
    local loX,hiX,loZ,hiZ,columns,det=W.workBounds(g,u)
    if not loX then
        if hiX=="WORK_BBOX_LIMIT" then st.bboxRefused=st.bboxRefused+1
        else st.rejected=st.rejected+1 end
        return nil,hiX
    end
    local kind=operation.operationKind or "CULTIVATOR"
    local bucket=W.byVehicle[operation.vehicle]
    if not bucket then bucket={};W.byVehicle[operation.vehicle]=bucket end
    local pass=bucket[kind]
    if not pass or pass.id~=passId then
        pass={id=passId,journal=journal,unit=u,profileId=profile.id,
            factor=profile.surfaceRegrade01,rows={},count=0}
        if career and operation.operationKind=="CULTIVATOR" and isPowerHarrow(profile) then
            pass.harrow=profile
        elseif career and isPlow(profile,operation.operationKind,operation.vehicle) then
            pass.plow=profile
            pass.packer=operation.vehicle.spec_plowPacker
        end
        bucket[kind]=pass
    end
    if pass.journal~=journal or pass.unit~=u or pass.profileId~=profile.id
        or pass.factor~=profile.surfaceRegrade01 or pass.invalid then
        pass.invalid=true
        st.rejected=st.rejected+1
        return nil,"WORK_PASS_REFERENCE_CHANGED"
    end
    -- A mixed or changed profile keeps only the usual regrading estimate.
    if pass.harrow and (pass.harrow~=profile or operation.operationKind~="CULTIVATOR"
        or not isPowerHarrow(profile)) then pass.harrow=nil end
    if pass.plow and (pass.plow~=profile or pass.packer~=operation.vehicle.spec_plowPacker
        or not isPlow(profile,operation.operationKind,operation.vehicle)) then pass.plow=nil end
    st.events=st.events+1
    if operation.changedArea==0 then st.repeatEvents=st.repeatEvents+1 end
    local n=W.SAMPLES
    local updates={}
    for ix=loX,hiX do for iz=columns and columns[ix][1] or loZ,columns and columns[ix][2] or hiZ do
        local k=key(ix,iz)
        local o=journal.observations[k]
        local row=pass.rows[k]
        local credit=W.credits[k]
        if credit and not currentReference(journal,k,credit) then invalidate(k) end
        if career and (not career.keys[k] or (not journal.recoveryFences[k]
                and not RealismExtensionsTerrainGeometryJournal.validPaidDown(o))) then
            if row then row.invalid=true end
        elseif o==nil then
            st.noReference=st.noReference+1
            if row then row.invalid=true end
        elseif o.owned~=true or not finite(o.preREHeightM)
            or not finite(o.observedHeightM) or o.x~=ix*u or o.z~=iz*u then
            st.untrusted=st.untrusted+1
            if row then row.invalid=true end
        elseif (journal.recoveryFences[k]~=nil and not W.partialReference(journal,k))
            or journal.pendingByVertex[k]~=nil then
            st.epochBlocked=st.epochBlocked+1
            if row then row.invalid=true end
        else
            local y=journal:getHeight(ix*u,iz*u)
            local depth=finite(y) and o.preREHeightM-y or -1
            if not finite(y) or math.abs(y-o.observedHeightM)>EPS
                or depth<0.003 or depth>0.10
                or (row and (row.invalid or not sameReference(row,o,y))) then
                st.stale=st.stale+1
                if row then row.invalid=true end
            else
                local mask=row and row.mask or {}
                local added=0
                for sx=0,n-1 do for sz=0,n-1 do
                    local index=sx*n+sz+1
                    if not mask[index] then
                        local dx=(ix+(sx+0.5)/n-0.5)*u-g.xs
                        local dz=(iz+(sz+0.5)/n-0.5)*u-g.zs
                        local a=(dx*g.vz-dz*g.vx)/det
                        local b=(g.ux*dz-g.uz*dx)/det
                        if a>=0 and a<=1 and b>=0 and b<=1 then
                            mask[index]=true
                            added=added+1
                        end
                    end
                end end
                -- Repeated identical coverage does not add gain; it may
                -- supply independent evidence of real movement at this cell.
                -- Only observe travel if this work area contains at least
                -- one sample center (including an already covered center).
                local intersects=added>0
                if row and not intersects then
                    for sx=0,n-1 do for sz=0,n-1 do
                        local dx=(ix+(sx+0.5)/n-0.5)*u-g.xs
                        local dz=(iz+(sz+0.5)/n-0.5)*u-g.zs
                        local a=(dx*g.vz-dz*g.vx)/det
                        local b=(g.ux*dz-g.uz*dx)/det
                        if a>=0 and a<=1 and b>=0 and b<=1 then intersects=true end
                    end end
                end
                if row and intersects then observeTravel(row,operation) end
                if added>0 then
                    if not row and pass.count>=W.MAX_PER_PASS then
                        st.capacity=st.capacity+1
                    else
                        if not row then
                            row={owner=o,originalY=o.preREHeightM,beforeY=y,
                                depthM=depth,mask=mask,samples=0,gainM=0}
                            observeTravel(row,operation)
                            pass.rows[k]=row;pass.count=pass.count+1
                            st.uniquePassVertices=st.uniquePassVertices+1
                        end
                        local oldGain=row.gainM
                        row.samples=row.samples+added
                        row.coverage01=row.samples/(n*n)
                        row.gainM=row.depthM*pass.factor*row.coverage01
                        st.newSamples=st.newSamples+added
                        -- Cumulative diagnostic increments across passes,
                        -- NOT paid depth or physical volume.
                        st.estimatedGainSumM=st.estimatedGainSumM+row.gainM-oldGain
                        st.peakGainM=math.max(st.peakGainM,row.gainM)
                        if not row.ready and row.coverage01>=W.MIN_COVERAGE then
                            row.ready=true;st.coverageReady=st.coverageReady+1
                        end
                        updates[#updates+1]={key=k,coverage01=row.coverage01,
                            originalY=row.originalY,beforeY=row.beforeY,
                            estimatedGainM=row.gainM,
                            estimatedTargetY=math.min(row.originalY,row.beforeY+row.gainM),
                            broadResearchCandidate=row.ready==true,
                            authorizesMainWrite=false}
                    end
                end
            end
        end
    end end
    return updates,nil
end
-- Finish only one previously measured UP step. This changes effort at
-- pass close, never the planner's proof, write permission or settlement.
local function canFinish(j,k,row)
    local c=continuations[k]
    local f=j.recoveryFences[k]
    return row.coverage01==1 and career.keys[k] and j.paidPairVerified==true
        and W.partialReference(j,k,career.b)
        and RealismExtensionsTerrainGeometryJournal.validPaidPartial(f)
        and f.paidQuantumM==career.b.quantumM and f.paidRemainingM==row.depthM
        and f.paidLastRaiseM==row.depthM and c.lastRaiseM==row.depthM
        and c.depthM==row.depthM and row.depthM<=f.paidQuantumM
        and j:getHeight(c.x,c.z)==c.afterY
end
-- Close exactly once, via the pass tracker's existing lifecycle.
-- Credits are bounded session-local estimated effort, not actual paid
-- recovery. Use a linear sum against the UNCHANGED measured depression
-- (cap at actual deficit); repeated geometric decay would strand the
-- final quantum forever. No credit for overlapping pass time windows.
function W.closePass(vehicle,kind,summary)
    local bucket=W.byVehicle[vehicle]
    local pass=bucket and bucket[kind]
    if not pass or type(summary)~="table" or summary.passId~=pass.id then return 0 end
    bucket[kind]=nil
    if next(bucket)==nil then W.byVehicle[vehicle]=nil end
    local j=pass.journal
    if pass.invalid or W.creditJournal~=j or j.quarantined
        or summary.discontinuous==true
        or (summary.reason~="INACTIVE" and summary.reason~="IDLE" and summary.reason~="GAP")
        or not finite(summary.startedMs) or not finite(summary.lastActiveMs)
        or (boundaryMs and summary.startedMs<=boundaryMs)
        or not finite(summary.distanceM) or summary.distanceM<pass.unit
        or summary.lastActiveMs-summary.startedMs<W.MIN_PASS_MS then
        W.stats.creditRejected=W.stats.creditRejected+1
        return 0
    end
    local plowed=career and isPlow(pass.plow,kind,vehicle)
        and pass.packer==vehicle.spec_plowPacker and pass.plow.id==pass.profileId
        and summary.toolProfileId==pass.profileId
        and (not pass.packer or summary.operationKind==kind)
    local finish=career and isPowerHarrow(pass.harrow)
        and pass.harrow.surfaceRegrade01==pass.factor
        and summary.toolProfileId=="POWER_HARROW"
    local count=0
    for k,row in pairs(pass.rows) do
        local existing=W.credits[k]
        if existing and not currentReference(j,k,existing) then
            invalidate(k);existing=nil
        end
        if row.invalid or not currentReference(j,k,row) then
            W.stats.creditRejected=W.stats.creditRejected+1
        elseif not row.ready or (row.localSpanM or 0)<pass.unit*W.MIN_LOCAL_TRAVEL_UNIT then
            W.stats.creditRejected=W.stats.creditRejected+1
        elseif existing and summary.startedMs<=existing.lastEndMs then
            W.stats.creditOverlap=W.stats.creditOverlap+1
        elseif not existing and W.creditCount>=W.MAX_CREDITS then
            W.stats.creditCapacity=W.stats.creditCapacity+1
        else
            local c=existing
            if not c then
                c={owner=row.owner,originalY=row.originalY,beforeY=row.beforeY,
                    depthM=row.depthM,creditM=0,passes=0}
                W.credits[k]=c;W.creditCount=W.creditCount+1
            end
            -- Session-only provenance. Never infer a full pass from accumulated credit.
            c.plowDepthM=nil
            if not existing and row.coverage01==1 and plowed
                and RealismExtensionsTerrainGeometryJournal.validPaidDown(row.owner) then
                c.plowDepthM=row.depthM
            end
            local gain=finish and canFinish(j,k,row) and row.depthM or row.gainM
            local added=math.min(c.depthM-c.creditM,gain)
            c.creditM=math.min(c.depthM,c.creditM+math.max(0,added))
            c.passes=c.passes+1
            c.lastEndMs=summary.lastActiveMs
            W.stats.creditAddedM=W.stats.creditAddedM+math.max(0,added)
            W.stats.creditedPassVertices=W.stats.creditedPassVertices+1
            count=count+1
        end
    end
    return count
end
-- Called only after a verified executor prefix, never from an ordinary
-- work event. Validate the entire measured receipt chain before changing
-- any credit. The journal's accounted fence and paid recovery anchor are
-- indispensable; this does not consume or remove the wheel replay fence.
-- Pure preflight BEFORE any physical call. In particular, an observer
-- without private opt-in or an invalid clock cannot fail for the first
-- time after a native write has already changed the terrain.
function W.canTransferPrefix(j,b,steps,nowMs)
    local rt=RealismExtensionsTerrainRuntime
    if not privateContinuation or j~=W.creditJournal or denied(j,b)
        or not finite(nowMs) or (boundaryMs and nowMs<=boundaryMs)
        or j.quarantined or b.quarantined or j.pendingCount~=0
        or j.reservedObservationSlots~=0 or type(steps)~="table"
        or #steps<1 or #steps>8 then return false end
    for _,s in ipairs(steps) do
        local c=W.credits[s.key]
        if not c or not finite(c.lastEndMs) or nowMs<=c.lastEndMs
            or not currentReference(j,s.key,c) then return false end
        if j.recoveryFences[s.key] and not W.partialReference(j,s.key,b) then
            return false
        end
    end
    return true
end
function W.transferVerifiedPrefix(j,b,receipts,nowMs)
    local rt=RealismExtensionsTerrainRuntime
    if not privateContinuation or j~=W.creditJournal or denied(j,b)
        or not finite(nowMs) or (boundaryMs and nowMs<=boundaryMs)
        or j.quarantined or b.quarantined or j.pendingCount~=0
        or j.reservedObservationSlots~=0 or type(receipts)~="table"
        or #receipts<1 or #receipts>8 then return false,"TRANSFER_CONTEXT_INVALID" end
    local staged={}
    for _,r in ipairs(receipts) do
        local k=r.key
        local c=W.credits[k]
        if not c or not finite(c.lastEndMs) or nowMs<=c.lastEndMs
            or not finite(r.beforeY) or not finite(r.afterY)
            or not finite(r.actualRaiseM) or r.actualRaiseM<=0
            or r.actualRaiseM~=r.afterY-r.beforeY
            or r.afterY>c.originalY then return false,"TRANSFER_RECEIPT_INVALID" end
        local s=staged[k]
        if not s then
            s={old=c,y=c.beforeY,balance=c.creditM}
            staged[k]=s
        end
        if s.completed or math.abs(s.y-r.beforeY)>0.000001
            or r.actualRaiseM>s.balance then return false,"TRANSFER_CHAIN_INVALID" end
        s.y=r.afterY;s.balance=s.balance-r.actualRaiseM;s.completed=r.completed
        s.lastRaiseM=r.actualRaiseM
        if math.abs(s.balance-r.remainingCreditM)>0.000000001 then
            return false,"TRANSFER_BALANCE_MISMATCH"
        end
    end
    for k,s in pairs(staged) do
        local c=s.old
        local f=j.recoveryFences[k]
        local item=b.entries[k]
        local a=item and item.recoveryAnchor
        local o=j.observations[k]
        local depth=c.originalY-s.y
        if not f or f.trusted~=true or f.accounted~=true or f.pendingProof
            or j.recoveryProofs[k] or j.pendingByVertex[k]
            or f.originalY~=c.originalY or f.observedHeightM~=s.y
            or f.completed~=s.completed or not item or item.mode~="TARGET"
            or item.pending or not item.recoveryEpochPending or item.epochTicket
            or item.authorizedTargetM or item.debtM~=0
            or item.committedM~=depth or item.demandTargetM~=depth
            or not a or a.journal~=j or a.key~=k or a.originalY~=c.originalY
            or a.afterY~=s.y or a.recoveredDepthM~=depth
            or a.completed~=s.completed or a.x~=f.x or a.z~=f.z
            or not finite(f.x) or not finite(f.z)
            or j:getHeight(f.x,f.z)~=s.y
            or (s.completed and (o~=nil or depth~=0))
            or (not s.completed and (o~=c.owner or not o.owned
                or o.preREHeightM~=c.originalY or o.observedHeightM~=s.y
                or o.x~=f.x or o.z~=f.z or depth<0.003))
            or s.balance<0 or s.balance>depth+0.000000001 then
            return false,"TRANSFER_SETTLEMENT_MISMATCH:"..k
        end
        s.fence=f;s.item=item;s.anchor=a;s.depth=depth
    end
    -- Invalidate all in-flight work masks across the geometry boundary;
    -- later credit requires a completely new pass start timestamp.
    W.byVehicle=setmetatable({}, {__mode="k"})
    boundaryMs=nowMs
    for k,s in pairs(staged) do
        local c=s.old
        if s.completed then
            continuations[k]=nil
            if multiContinuation then
                closed[k]={fence=s.fence,item=s.item,anchor=s.anchor,budget=b,
                    x=s.fence.x,z=s.fence.z,y=s.y,settled=false}
            end
            W.credits[k]=nil;W.creditCount=W.creditCount-1
        else
            local f=s.fence
            continuations[k]={fence=f,owner=c.owner,budget=b,item=s.item,
                anchor=s.anchor,x=f.x,z=f.z,originalY=c.originalY,
                afterY=s.y,depthM=s.depth,lastRaiseM=s.lastRaiseM,passesAtTransfer=c.passes,
                -- A resumed DOWN may now become partial in this session.
                -- No historical halo snapshot: use the new settled seal
                -- together with the original matched-pair budget binding.
                restoredPair=careerBound(j,b) and j.paidPairVerified==true
                    and s.item.restoredRecoveryOnly==true}
            c.beforeY=s.y;c.depthM=s.depth;c.creditM=math.min(s.balance,s.depth)
            c.lastEndMs=nowMs
        end
    end
    return true
end
-- Caller supplies research q; never guess a universal map quantum.
-- A measured terminal deficit can differ from nominal q by float
-- readback precision. Report this separately, NEVER round up steps.
-- Exact terminal closure only after a prior measured UP in this
-- private observer and full credit of the remaining actual deficit.
-- No generic rounding, no saved ownership bootstrap, no inference
-- of a quantum from an arbitrary old depression.
-- A settled one-step DOWN may survive a save before the second DOWN.
-- Only a restored, bound career budget + full fresh credit can recover
-- that exact measured sub-quantum remainder without a prior UP fence.
function W.paidDownTerminal(j,k,q,b)
    if not career or not careerBound(j,b) or not career.keys[k]
        or j.paidPairVerified~=true or j.recoveryFences[k] or j.recoveryProofs[k]
        or j.pendingByVertex[k] then return nil end
    local J=RealismExtensionsTerrainGeometryJournal
    local o,item,c=j.observations[k],career.b.entries[k],W.credits[k]
    if not J.validPaidDown(o) or o.paidSteps~=1 or o.paidQuantumM~=q
        or not item or not item.restoredRecoveryOnly or item.recoveryEpochPending
        or item.pending or item.epochTicket or item.debtM~=0 or item.committedM~=o.paidDepthM
        or not c or not currentReference(j,k,c) or c.passes<1
        or c.depthM~=o.paidDepthM or c.creditM~=o.paidDepthM
        or o.paidDepthM>=q or q-o.paidDepthM>0.000001
        or j:getHeight(o.x,o.z)~=o.observedHeightM then return nil end
    return {beforeY=o.observedHeightM,originalY=o.preREHeightM,raiseM=o.paidDepthM,
        authorizesMainWrite=false}
end
-- One fully covered plow pass pays nine of ten measured levels. After
-- eight settled lifts, spend exactly the remaining measured lift, without
-- rounding the balance up to q. The final level still needs fresh work.
function W.plowContinuation(j,k,q,b)
    if not careerBound(j,b) or not career.keys[k] or j.paidPairVerified~=true
        or not finite(q) or q~=career.b.quantumM or not W.partialReference(j,k,career.b) then return nil end
    local c,credit=continuations[k],W.credits[k]
    local f,d=c.fence,c.lastRaiseM
    if not RealismExtensionsTerrainGeometryJournal.validPaidPartial(f)
        or f.paidQuantumM~=q or f.paidLastRaiseM~=d or d>=q
        or f.paidRemainingM~=2*d or c.depthM~=2*d or c.originalY-c.afterY~=2*d
        or not credit or credit.passes~=1 or c.passesAtTransfer~=1
        or credit.plowDepthM~=10*d or credit.depthM~=2*d or credit.creditM~=d
        or not currentReference(j,k,credit) or j:getHeight(c.x,c.z)~=c.afterY then return nil end
    return d
end
function W.measuredTerminal(j,k,q,b)
    if not finite(q) or q<0.003 or q>0.012 then return nil end
    if not W.partialReference(j,k,b) then return W.paidDownTerminal(j,k,q,b) end
    local c=continuations[k]
    local credit=W.credits[k]
    if not credit or not currentReference(j,k,credit)
        or c.budget.quantumM~=q
        or (multiContinuation and credit.passes<=(c.passesAtTransfer or 0))
        or c.depthM<0.003 or c.depthM>=q
        or q-c.depthM>0.000001
        or c.lastRaiseM~=c.depthM
        or credit.depthM~=c.depthM or credit.creditM~=c.depthM
        or j:getHeight(c.x,c.z)~=c.afterY then return nil end
    return {beforeY=c.afterY,originalY=c.originalY,raiseM=c.depthM,
        authorizesMainWrite=false}
end
-- A new wheel epoch must never discard an open work mask or even
-- fractional unspent agricultural credit, including another target.
function W.canBeginGrowth(j,b)
    if not careerBound(j,b) or j.quarantined or b.quarantined
        or (W.creditJournal~=nil and W.creditJournal~=j) or next(W.byVehicle)~=nil then return false end
    for _,credit in pairs(W.credits) do
        if not finite(credit.creditM) or credit.creditM>0 then return false end
    end
    return true
end
function W.finishGrowth(pilot,point,now)
    local P,J=RealismExtensionsTerrainRegionalPilot,RealismExtensionsTerrainGeometryJournal
    local c=P and P.currentCoordinator()
    local j,b=pilot.j,pilot.b
    if not c or not c:owns(pilot) or pilot.work~=W
        or not pilot.epochGrowth or pilot.epochGrowth.point~=point
        or not W.canBeginGrowth(j,b) or not finite(now)
        or j.recoveryFences[point.key] or not J.validPaidDown(j.observations[point.key])
        or j:getHeight(point.x,point.z)~=point.y then return false end
    bindJournal(j)
    invalidate(point.key)
    continuations[point.key]=nil
    closed[point.key]=nil
    boundaryMs=now
    return true
end
function W.previewCredit(j,k,q)
    if not finite(q) or q<0.003 or q>0.012 then return nil,"CREDIT_QUANTUM_INVALID" end
    if j~=W.creditJournal then return nil,"CREDIT_JOURNAL_CHANGED" end
    local c=W.credits[k]
    if not c then return nil,"NO_COMPLETED_PASS_CREDIT" end
    if not currentReference(j,k,c) then return nil,"CREDIT_REFERENCE_CHANGED" end
    local steps=math.floor(c.creditM/q)
    if steps*q>c.creditM then steps=steps-1 end
    local terminal=c.creditM>=c.depthM
        and math.abs(c.depthM-q)<=EPS and steps==0
    return {key=k,passes=c.passes,depthM=c.depthM,creditM=c.creditM,
        originalY=c.originalY,beforeY=c.beforeY,
        nominalWholeSteps=steps,subQuantumM=c.creditM-steps*q,
        terminalMeasuredCandidate=terminal,
        doesNotWrite=true,authorizesMainWrite=false}
end
function W.summary()
    local s=W.stats
    return string.format("TerrainWorkedPatchShadow | NO_WRITE ESTIMATED_COVERAGE events=%d repeat=%d rejected=%d bboxRefused=%d noReference=%d untrusted=%d epochBlocked=%d stale=%d capacity=%d passVertices=%d newSamples=%d coverageReady=%d estimatedGainSumM=%.6f peakGainM=%.6f creditedPassVertices=%d creditEntries=%d creditAddedM=%.6f creditRejected=%d creditInvalidated=%d creditCapacity=%d creditOverlap=%d",
        s.events,s.repeatEvents,s.rejected,s.bboxRefused,s.noReference,
        s.untrusted,s.epochBlocked,s.stale,s.capacity,s.uniquePassVertices,
        s.newSamples,s.coverageReady,s.estimatedGainSumM,s.peakGainM,
        s.creditedPassVertices,W.creditCount,s.creditAddedM,s.creditRejected,
        s.creditInvalidated,s.creditCapacity,s.creditOverlap)
end
return W
end
RealismExtensionsTerrainWorkedPatchShadow =
    RealismExtensionsTerrainWorkedPatchShadow or newObserver()
RealismExtensionsTerrainWorkedPatchShadow.newObserver=function(options)return newObserver(options,nil) end
function RealismExtensionsTerrainWorkedPatchShadow.newCareerObserver(rt,j,b,keys)
    if not rt or rt~=RealismExtensionsTerrainRuntime or rt.geometryJournal~=j
        or rt.absoluteHeightBudget~=nil or not b or type(keys)~="table" or g_server==nil then
        return nil,"WORK_CAREER_CONTEXT_REQUIRED"
    end
    local allowed,n={},0
    for k,v in pairs(keys) do
        if v~=true or type(k)~="string" or n>=49 then return nil,"WORK_CAREER_KEYS" end
        allowed[k]=true;n=n+1
    end
    if n==0 then return nil,"WORK_CAREER_KEYS" end
    return newObserver({privateContinuation=true,multiContinuation=true},{rt=rt,j=j,b=b,keys=allowed})
end
return RealismExtensionsTerrainWorkedPatchShadow
