-- SHADOW tillage evidence only. No journal mutation, ownership, setter,
-- budget reservation, or retirement of native debt. A processed-area
-- callback does NOT prove every location inside its work parallelogram
-- was actually processed. Grid samples estimate geometric union, not
-- certified coverage or native interpolation support.
RealismExtensionsTerrainWorkedPatchShadow =
    RealismExtensionsTerrainWorkedPatchShadow or {}
local W=RealismExtensionsTerrainWorkedPatchShadow
W.VERSION=1
W.SAMPLES=8
W.MIN_COVERAGE=0.75 -- research threshold, not native admission
W.MAX_BBOX=120
W.MAX_PER_PASS=512
local EPS=0.00001
local function finite(v)
    return type(v)=="number" and v==v and math.abs(v)~=math.huge
end
function W.reset()
    W.byVehicle=setmetatable({}, {__mode="k"})
    W.stats={events=0,rejected=0,bboxRefused=0,noReference=0,
        untrusted=0,epochBlocked=0,capacity=0,stale=0,
        uniquePassVertices=0,newSamples=0,coverageReady=0,
        estimatedGainSumM=0,peakGainM=0,repeatEvents=0}
end
W.reset()
local function key(x,z) return tostring(x)..":"..tostring(z) end
local function sameReference(row,o,y)
    return o==row.owner and o.owned==true
        and o.preREHeightM==row.originalY
        and math.abs(y-row.beforeY)<=EPS
        and math.abs(o.observedHeightM-row.beforeY)<=EPS
end
function W.observe(operation,passId,journal)
    local st=W.stats
    if type(operation)~="table" or operation.physicallyWorking~=true
        or not finite(operation.processedArea) or operation.processedArea<=0
        or not finite(operation.speedKph) or operation.speedKph<=0.5
        or not finite(passId) or passId<=0
        or type(operation.vehicle)~="table"
        or type(journal)~="table" or journal.quarantined
        or not finite(journal.unitM) or journal.unitM<=0
        or type(journal.getHeight)~="function" then
        st.rejected=st.rejected+1
        return nil,"WORK_EVIDENCE_UNAVAILABLE"
    end
    local g=operation.geometry
    local profile=operation.toolProfile
    if type(g)~="table" or type(profile)~="table"
        or type(profile.id)~="string" or not finite(profile.surfaceRegrade01)
        or profile.surfaceRegrade01<=0 or profile.surfaceRegrade01>1 then
        st.rejected=st.rejected+1
        return nil,"WORK_GEOMETRY_OR_PROFILE_INVALID"
    end
    for _,k in ipairs({"xs","zs","ux","uz","vx","vz"}) do
        if not finite(g[k]) or math.abs(g[k])>1e7 then
            st.rejected=st.rejected+1
            return nil,"WORK_GEOMETRY_INVALID"
        end
    end
    local det=g.ux*g.vz-g.uz*g.vx
    if math.abs(det)<1e-6 then
        st.rejected=st.rejected+1
        return nil,"WORK_GEOMETRY_DEGENERATE"
    end
    local u=journal.unitM
    local x0,x1,x2,x3=g.xs,g.xs+g.ux,g.xs+g.vx,g.xs+g.ux+g.vx
    local z0,z1,z2,z3=g.zs,g.zs+g.uz,g.zs+g.vz,g.zs+g.uz+g.vz
    local loX,hiX=math.ceil(math.min(x0,x1,x2,x3)/u-0.5),
        math.floor(math.max(x0,x1,x2,x3)/u+0.5)
    local loZ,hiZ=math.ceil(math.min(z0,z1,z2,z3)/u-0.5),
        math.floor(math.max(z0,z1,z2,z3)/u+0.5)
    local size=(hiX-loX+1)*(hiZ-loZ+1)
    if not finite(size) or size<=0 or size>W.MAX_BBOX
        or math.max(math.abs(loX),math.abs(hiX),math.abs(loZ),math.abs(hiZ))>1e7 then
        st.bboxRefused=st.bboxRefused+1
        return nil,"WORK_BBOX_LIMIT"
    end
    local kind=operation.operationKind or "CULTIVATOR"
    local bucket=W.byVehicle[operation.vehicle]
    if not bucket then bucket={};W.byVehicle[operation.vehicle]=bucket end
    local pass=bucket[kind]
    if not pass or pass.id~=passId then
        pass={id=passId,journal=journal,unit=u,profileId=profile.id,
            factor=profile.surfaceRegrade01,rows={},count=0}
        bucket[kind]=pass
    end
    if pass.journal~=journal or pass.unit~=u or pass.profileId~=profile.id
        or pass.factor~=profile.surfaceRegrade01 or pass.invalid then
        pass.invalid=true
        st.rejected=st.rejected+1
        return nil,"WORK_PASS_REFERENCE_CHANGED"
    end
    st.events=st.events+1
    if operation.changedArea==0 then st.repeatEvents=st.repeatEvents+1 end
    local n=W.SAMPLES
    local updates={}
    for ix=loX,hiX do for iz=loZ,hiZ do
        local k=key(ix,iz)
        local o=journal.observations[k]
        local row=pass.rows[k]
        if o==nil then
            st.noReference=st.noReference+1
            if row then row.invalid=true end
        elseif o.owned~=true or not finite(o.preREHeightM)
            or not finite(o.observedHeightM) or o.x~=ix*u or o.z~=iz*u then
            st.untrusted=st.untrusted+1
            if row then row.invalid=true end
        elseif journal.recoveryFences[k]~=nil or journal.pendingByVertex[k]~=nil then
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
                if added>0 then
                    if not row and pass.count>=W.MAX_PER_PASS then
                        st.capacity=st.capacity+1
                    else
                        if not row then
                            row={owner=o,originalY=o.preREHeightM,beforeY=y,
                                depthM=depth,mask=mask,samples=0,gainM=0}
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
function W.summary()
    local s=W.stats
    return string.format("TerrainWorkedPatchShadow | NO_WRITE ESTIMATED_COVERAGE events=%d repeat=%d rejected=%d bboxRefused=%d noReference=%d untrusted=%d epochBlocked=%d stale=%d capacity=%d passVertices=%d newSamples=%d coverageReady=%d estimatedGainSumM=%.6f peakGainM=%.6f",
        s.events,s.repeatEvents,s.rejected,s.bboxRefused,s.noReference,
        s.untrusted,s.epochBlocked,s.stale,s.capacity,s.uniquePassVertices,
        s.newSamples,s.coverageReady,s.estimatedGainSumM,s.peakGainM)
end
return W
