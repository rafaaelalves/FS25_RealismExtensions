-- Experimental no-write planner for permanent MAIN-heightmap rut geometry.
-- Keeps the sub-quantum demand in a separate, volatile ledger; NEVER calls
-- GIANTS setters, changes SpatialHistory, or certifies recovery ownership.
-- Main 1m vertices are NOT the separate fine wheel-displacement surface.
RealismExtensionsTerrainAbsoluteHeightPlanner =
    RealismExtensionsTerrainAbsoluteHeightPlanner or {}
local Planner=RealismExtensionsTerrainAbsoluteHeightPlanner
Planner.VERSION=15
Planner.MAX_COMPLETED_EPOCHS=4096
local function finite(v)
    return type(v)=="number" and v==v
        and v~=math.huge and v~=-math.huge
end
local function snap(value,unit)
    local i=math.floor(value/unit+0.5)
    return i*unit,i
end
function Planner.new(options)
    options=options or {}
    local u=tonumber(options.unitM)
    if not finite(u) or u<=0 then return nil,"MAIN_UNIT_UNAVAILABLE" end
    -- A caller cannot use one 7.78mm event to infer a reliable map quantum.
    local quantum=tonumber(options.verifiedQuantumM)
    if quantum~=nil and (not finite(quantum)
        or quantum<0.00025 or quantum>0.05) then
        return nil,"QUANTUM_NOT_VERIFIED"
    end
    -- Fixed resolution per volatile planner epoch. 10 remains available
    -- for deterministic offline comparison; no persisted tiles migrate.
    local divisions=options.sweepDivisions or 20
    if divisions~=10 and divisions~=20 then return nil,"SWEEP_RESOLUTION_UNSUPPORTED" end
    return setmetatable({
        sweepDivisions=divisions,
        maxSweepTilesPerSource=128*(divisions/10)^2,
        unitM=u,verifiedQuantumM=quantum,
        logicalCellSizeM=math.max(0.05,tonumber(options.logicalCellSizeM) or 0.20),
        maxWorkedVertices=math.max(1,math.floor(tonumber(options.maxWorkedVertices) or 4096)), 
        maxSources=math.max(1,math.floor(options.maxSources or 50000)),
        maxDemandPerSourceM=math.max(0.0001,
            math.min(0.10,tonumber(options.maxDemandPerSourceM) or 0.10)),
        -- Virtual predicted rut target may exceed the independent 10cm
        -- native-excavation budget; NEVER conflate model state with a
        -- safe executable height command.
        maxModelTargetM=math.max(0.10,
            math.min(2.0,tonumber(options.maxModelTargetM) or 1.0)),
        minMainCellCoverage01=math.max(0.5,
            math.min(1,tonumber(options.minMainCellCoverage01) or 0.75)),
        sources={},sourceCount=0,vertices={},
        completedEpochs={},completedEpochCount=0,
        sweepTileCount=0,maxSweepTiles=math.min(500000,math.max(1,math.floor(options.maxSweepTiles or 500000))),
        -- Volatile bounded telemetry queue; never authority or save state.
        regionalQueue={},regionalSeen={},regionalDropped=0,
        stats={observations=0,sourceIncreases=0,duplicates=0,
            accumulatedM=0,vertexCrossings=0,rejected=0,
            capacityRefusals=0,unverifiedQuantumEvents=0,
            recoveries=0,recoveredDemandM=0,recoveryNoSource=0,
            completedEpochsOpened=0,completedEpochSourcesReset=0,completedEpochBaselines=0,
            unverifiedTargetDrops=0,virtualHistoryUpdates=0,
            virtualHistoryReads=0,virtualHistoryRejects=0,
            workedAreas=0,workAreaSourcesCleared=0,
            workAreaDemandClearedM=0,workAreaRejects=0,
            mainFootprintSamples=0,mainFineOnly=0,
            mainResearchCandidates=0,mainGeometryUnknown=0,
            maxMainCellCoverage01=0,sweepSamples=0,sweepTileCapacity=0,sweepInvalidated=0,maxSweptCoverage01=0}
    },{__index=Planner})
end

-- A SHADOW-only model state represents mechanical exposure and predicted
-- rut depth. It is NOT physically confirmed, never committed to
-- SpatialHistory and never serialized into the terrain save.
local MODEL_FIELDS={
    "rutDepthM","deformationExposure","longitudinalShearDistanceM",
    "lateralShearDistanceM","slipExcavationDistanceM","passCount"
}
function Planner:updateModelHistory(source,nextHistory)
    local h={}
    for _,field in ipairs(MODEL_FIELDS) do
        local value=nextHistory[field]
        if value~=nil then
            if not finite(value) or value<0 then
                self.stats.virtualHistoryRejects=
                    self.stats.virtualHistoryRejects+1
                return false,"INVALID_VIRTUAL_MODEL_STATE"
            end
            h[field]=value
        end
    end
    if not finite(h.rutDepthM) then
        return false,"NO_VIRTUAL_RUT_DEPTH"
    end
    source.modelHistory=h
    self.stats.virtualHistoryUpdates=self.stats.virtualHistoryUpdates+1
    return true,nil
end

-- A new post-completion model generation covers every logical source
-- that can contribute to the fenced MAIN destination (including fringe).
-- Only called with a real paired, collision-settled completed fence.
-- This does NOT release the fence or issue native write authority.
function Planner:prepareCompletedEpoch(j,ix,iz)
    local J=RealismExtensionsTerrainGeometryJournal
    if not J or type(j)~="table" or j.unitM~=self.unitM or j.quarantined
        or j.paidPairVerified~=true or j.pendingCount~=0 or j.reservedObservationSlots~=0
        or not finite(ix) or not finite(iz) or ix~=math.floor(ix) or iz~=math.floor(iz)
        or math.abs(ix)>999996 or math.abs(iz)>999996 then return nil,"COMPLETED_EPOCH_CONTEXT" end
    if self.epochJournal and self.epochJournal~=j then return nil,"COMPLETED_EPOCH_JOURNAL_CHANGED" end
    local staged,seen,remove={}, {}, {}
    local inspected,added=0,0
    for x=ix-3,ix+3 do for z=iz-3,iz+3 do
        local k=tostring(x)..":"..tostring(z)
        local f=j.recoveryFences[k]
        if j.observations[k] or j.pendingByVertex[k] or j.recoveryProofs[k] then
            return nil,"COMPLETED_EPOCH_HALO_NOT_CLEAR"
        end
        if f then
            if not J.validPaidCompleted(f) or f.x~=x*self.unitM or f.z~=z*self.unitM
                or j:getHeight(f.x,f.z)~=f.originalY then return nil,"COMPLETED_EPOCH_REFERENCE_CHANGED" end
            local old=self.completedEpochs[k]
            if not old or old.fence~=f then
                staged[#staged+1]={key=k,fence=f,ix=x,iz=z}
                if not old then added=added+1 end
            end
        end
    end end
    if #staged==0 then return 0,"COMPLETED_EPOCH_ALREADY_PREPARED" end
    if self.completedEpochCount+added>Planner.MAX_COMPLETED_EPOCHS then
        return nil,"COMPLETED_EPOCH_CAPACITY"
    end
    for _,e in ipairs(staged) do
        for x=e.ix-2,e.ix+2 do for z=e.iz-2,e.iz+2 do
            local k=tostring(x)..":"..tostring(z)
            if not seen[k] then
                seen[k]=true
                local v=self.vertices[k]
                for sourceKey in pairs(v and v.members or {}) do
                    inspected=inspected+1
                    if inspected>4096 then return nil,"COMPLETED_EPOCH_MEMBER_LIMIT" end
                    remove[#remove+1]=sourceKey
                end
            end
        end end
    end
    -- Stage every validation first. Dropping a wider source's other
    -- supported destinations is conservative, never a grant of debt.
    for _,sourceKey in ipairs(remove) do
        local source=self.sources[sourceKey]
        if source then
            self:clearSweep(source)
            self.sources[sourceKey]=nil;self.sourceCount=self.sourceCount-1
        end
    end
    for k in pairs(seen) do self.vertices[k]=nil end
    self.epochJournal=j
    for _,e in ipairs(staged) do self.completedEpochs[e.key]=e end
    self.completedEpochCount=self.completedEpochCount+added
    self.stats.completedEpochsOpened=self.stats.completedEpochsOpened+#staged
    self.stats.completedEpochSourcesReset=self.stats.completedEpochSourcesReset+#remove
    return #staged,"COMPLETED_EPOCH_BASELINE_REQUIRED"
end

function Planner:hasCompletedEpoch(ix,iz)
    if self.completedEpochCount==0 then return false end
    for x=ix-2,ix+2 do for z=iz-2,iz+2 do
        local k=tostring(x)..":"..tostring(z)
        local e=self.completedEpochs[k]
        if e and self.epochJournal.recoveryFences[k]==e.fence then return true end
    end end
    return false
end

function Planner:getModelHistory(sourceKey,x,z,realHistory)
    if not finite(x) or not finite(z) then return realHistory end
    local source=self.sources[sourceKey]
    local ax,az=snap(x,self.logicalCellSizeM),snap(z,self.logicalCellSizeM)
    local _,aix=snap(ax,self.unitM)
    local _,aiz=snap(az,self.unitM)
    local fresh=self:hasCompletedEpoch(aix,aiz)
    if fresh then
        local result={}
        for k,v in pairs(realHistory or {}) do result[k]=v end
        for _,field in ipairs(MODEL_FIELDS) do result[field]=0 end
        if source and source.freshCompletedEpoch and source.vertexKey==tostring(aix)..":"..tostring(aiz)
            and type(source.modelHistory)=="table" then
            for _,field in ipairs(MODEL_FIELDS) do result[field]=source.modelHistory[field] or 0 end
        end
        -- Separate baseline from persisted logical rut history. The first
        -- model observation is still only a baseline in observe().
        return result,0
    end
    if source==nil then return realHistory end
    if source.canonicalLogical then
        x=snap(x,self.logicalCellSizeM);z=snap(z,self.logicalCellSizeM)
    end
    local _,ix=snap(x,self.unitM)
    local _,iz=snap(z,self.unitM)
    if source.vertexKey~=tostring(ix)..":"..tostring(iz) then
        return realHistory
    end
    local virtual=source.modelHistory
    if type(virtual)~="table" then return realHistory end
    self.stats.virtualHistoryReads=self.stats.virtualHistoryReads+1
    local result={}
    for k,v in pairs(realHistory or {}) do result[k]=v end
    for _,field in ipairs(MODEL_FIELDS) do
        if virtual[field]~=nil then result[field]=virtual[field] end
    end
    return result
end

-- Each tile stores only incremental depth from this source's own fully
-- covered contact. MAX across sources at projection, never sum aliases.
-- A narrow sample funds only its actual tiles; later wide contact cannot
-- retroactively spread its depth. Unknown/stationary samples fund no tiles.
function Planner:creditSweep(source,tiles,delta)
    local n,regions,order=0,{},{}
    local divisions=self.sweepDivisions
    local sx,sz=math.floor(source.x/self.unitM+0.5),math.floor(source.z/self.unitM+0.5)
    local primaryX,primaryZ=math.floor(sx/3)*3+1,math.floor(sz/3)*3+1
    local primaryKey=tostring(primaryX)..":"..tostring(primaryZ)
    -- Sparse numeric depth slots, grouped by exact MAIN destination.
    -- One entry per source/tile, no replicated index or cached MAX.
    source.sweepBuckets=source.sweepBuckets or {}
    source.sweepCount=source.sweepCount or 0
    for _,tile in ipairs(tiles) do
        local ix,iz=math.floor(tile.ix/divisions),math.floor(tile.iz/divisions)
        local cellKey=tostring(ix)..":"..tostring(iz)
        local slot=(tile.ix-ix*divisions)*divisions+(tile.iz-iz*divisions)
        local bucket=source.sweepBuckets[cellKey]
        local old=bucket and bucket.depths[slot]
        local credited=false
        if old~=nil then
            bucket.depths[slot]=math.min(source.unappliedDemandM,old+delta)
            n=n+1;credited=true
        elseif source.sweepCount<self.maxSweepTilesPerSource and self.sweepTileCount<self.maxSweepTiles then
            if not bucket then
                bucket={ix=ix,iz=iz,depths={},count=0}
                source.sweepBuckets[cellKey]=bucket
            end
            bucket.depths[slot]=math.min(source.unappliedDemandM,delta)
            bucket.count=bucket.count+1
            source.sweepCount=source.sweepCount+1
            self.sweepTileCount=self.sweepTileCount+1;n=n+1;credited=true
        else
            self.stats.sweepTileCapacity=self.stats.sweepTileCapacity+1
        end
        if credited then
            local cx,cz=math.floor(ix/3)*3+1,math.floor(iz/3)*3+1
            local k=tostring(cx)..":"..tostring(cz)
            if not regions[k] then
                local region={ix=cx,iz=cz,key=k}
                regions[k]=region;order[#order+1]=region
            end
        end
    end
    -- The source's region wins over peripheral tiles if actually supported.
    -- Finer raster boundary slivers must not reorder the main track behind
    -- adjacent regions. Still notify every genuinely touched region once.
    local primary=regions[primaryKey]
    if primary then self:noteRegion(primary.ix,primary.iz,true) end
    for _,region in ipairs(order) do
        if region~=primary then self:noteRegion(region.ix,region.iz,true) end
    end
    return n
end
function Planner:clearSweep(source)
    self.sweepTileCount=self.sweepTileCount-(source.sweepCount or 0)
    source.sweepBuckets=nil;source.sweepCount=0
end

function Planner:observe(sourceKey,x,z,cumulativeTargetM,existingDepthM,nextHistory,footprintEvidence)
    local st=self.stats
    st.observations=st.observations+1
    if type(sourceKey)~="string" or sourceKey==""
        or not finite(x) or not finite(z)
        or not finite(cumulativeTargetM)
        or cumulativeTargetM<0 or cumulativeTargetM>self.maxModelTargetM
        or (existingDepthM~=nil and (not finite(existingDepthM)
            or existingDepthM<0
            or existingDepthM>self.maxModelTargetM)) then
        st.rejected=st.rejected+1
        return nil,"INVALID_WHEEL_TARGET"
    end
    -- Runtime logical identity uses the logical center, not the raw
    -- sample's side of a coarse seam. The footprint itself remains raw.
    local canonical=type(footprintEvidence)=="table" and footprintEvidence.sweptContacts==true
    local anchorX,anchorZ=x,z
    if canonical then
        anchorX=snap(x,self.logicalCellSizeM);anchorZ=snap(z,self.logicalCellSizeM)
    end
    local sx,ix=snap(anchorX,self.unitM)
    local sz,iz=snap(anchorZ,self.unitM)
    local vertexKey=tostring(ix)..":"..tostring(iz)
    local source=self.sources[sourceKey]
    local fresh=self:hasCompletedEpoch(ix,iz)
    if fresh and (not canonical or footprintEvidence.pathContinuity~=true
        or footprintEvidence.available~=true or footprintEvidence.isCrawler==true) then
        return nil,"COMPLETED_EPOCH_CONTINUOUS_CONTACT_REQUIRED"
    end
    if fresh and source and not source.freshCompletedEpoch then
        return nil,"COMPLETED_EPOCH_SOURCE_NOT_RESET"
    end
    if source==nil then
        local baseline=fresh and cumulativeTargetM or existingDepthM or 0
        if not fresh and cumulativeTargetM<=baseline+0.0000001 then
            -- No NEW deformational demand: do not allocate a source for
            -- thousands of inactive/restored wheel cells. Otherwise a
            -- busy farm can exhaust the 50k source cap without one rut.
            st.duplicates=st.duplicates+1
            return {state="UNCHANGED",vertexKey=vertexKey,
                x=sx,z=sz,addedM=0,targetM=baseline}
        end
        if self.sourceCount>=self.maxSources then
            st.capacityRefusals=st.capacityRefusals+1
            return nil,"SHADOW_SOURCE_CAPACITY"
        end
        -- Seed the per-logical-cell shadow with any history RE loaded from
        -- the existing save. Otherwise first encounter would count an old
        -- persistent rut as *new* demand and duplicate its geometry.
        local sxLogical=math.floor(x/self.logicalCellSizeM+0.5)
            *self.logicalCellSizeM
        local szLogical=math.floor(z/self.logicalCellSizeM+0.5)
            *self.logicalCellSizeM
        source={vertexKey=vertexKey,targetM=baseline,
            x=sxLogical,z=szLogical,
            unappliedDemandM=0,broadDemandM=0,modelHistory=nil,canonicalLogical=canonical}
        self.sources[sourceKey]=source
        self.sourceCount=self.sourceCount+1
        if fresh then
            -- Keep the baseline indexed even at zero debt, so the next
            -- completed epoch / worked-area invalidation can retire it.
            source.freshCompletedEpoch=true
            local vertex=self.vertices[vertexKey]
            if not vertex then
                vertex={x=sx,z=sz,demandM=0,crossed=false,sourceCount=0,members={}}
                self.vertices[vertexKey]=vertex
            end
            vertex.members[sourceKey]=true;vertex.sourceCount=vertex.sourceCount+1
            source.reportedToVertex=true
            if type(nextHistory)=="table" then self:updateModelHistory(source,nextHistory) end
            st.completedEpochBaselines=st.completedEpochBaselines+1
            return {state="POST_COMPLETION_BASELINE",vertexKey=vertexKey,
                x=sx,z=sz,addedM=0,targetM=baseline,doesNotWrite=true,authorizesMainWrite=false}
        end
    elseif source.vertexKey~=vertexKey then
        -- A single logical 0.2m history cell must not move its accumulated
        -- history from one native vertex to another when a wheel shifts.
        st.rejected=st.rejected+1
        return nil,"SOURCE_VERTEX_DRIFT"
    end
    if cumulativeTargetM+0.0000001<source.targetM then
        -- Only a confirmed logical History recovery may lower the shadow
        -- source's baseline. A silent decrease could be stale model input.
        st.unverifiedTargetDrops=st.unverifiedTargetDrops+1
        return {state="TARGET_DECREASE_UNVERIFIED",vertexKey=vertexKey,
            x=sx,z=sz,addedM=0,targetM=source.targetM}
    end
    local delta=math.max(0,cumulativeTargetM-source.targetM)
    if delta<=0.0000001 then
        if type(nextHistory)=="table" and source.modelHistory~=nil then
            -- Exposure/shear may progress while the rut target remains at
            -- its physical cap. Keep this virtual only, never on the save.
            self:updateModelHistory(source,nextHistory)
        end
        st.duplicates=st.duplicates+1
        return {state="UNCHANGED",vertexKey=vertexKey,
            x=sx,z=sz,addedM=0,targetM=source.targetM}
    end
    source.targetM=cumulativeTargetM
    if type(nextHistory)=="table" then
        self:updateModelHistory(source,nextHistory)
    end
    source.unappliedDemandM=math.min(self.maxDemandPerSourceM,
        source.unappliedDemandM+delta)
    local vertex=self.vertices[vertexKey]
    if vertex==nil then
        vertex={x=sx,z=sz,demandM=0,crossed=false,
            sourceCount=0,members={}}
        self.vertices[vertexKey]=vertex
    end
    -- Geometric support is separate from native quantum; read-only screen.
    local geometryScreen
    local gate=RealismExtensionsTerrainMainFootprintGate
    if gate~=nil and type(gate.evaluate)=="function"
        and type(footprintEvidence)=="table" then
        geometryScreen=gate.evaluate({
            unitM=self.unitM,vertexX=sx,vertexZ=sz,
            contactX=x,contactZ=z,
            footprintAvailable=footprintEvidence.available,
            isCrawler=footprintEvidence.isCrawler,
            supportWidthM=footprintEvidence.supportWidthM,
            footprintLengthM=footprintEvidence.footprintLengthM,
            dirX=footprintEvidence.dirX,dirZ=footprintEvidence.dirZ,
            pathContinuity=footprintEvidence.pathContinuity,
            minCellCoverage01=self.minMainCellCoverage01
        })
    else
        geometryScreen={state="GEOMETRY_UNKNOWN",
            reason="FOOTPRINT_EVIDENCE_UNAVAILABLE",
            coverage01=0,doesNotWrite=true,
            authorizesMainWrite=false}
    end
    source.mainGeometryScreen=geometryScreen
    vertex.lastMainGeometryScreen=geometryScreen
    vertex.maxMainCoverage01=math.max(vertex.maxMainCoverage01 or 0,
        tonumber(geometryScreen.coverage01) or 0)
    st.mainFootprintSamples=st.mainFootprintSamples+1
    st.maxMainCellCoverage01=math.max(st.maxMainCellCoverage01,
        tonumber(geometryScreen.coverage01) or 0)
    local swept=false
    if canonical and gate and type(gate.coveredTiles)=="function" then
        local tiles=gate.coveredTiles({unitM=self.unitM,divisions=self.sweepDivisions,x=x,z=z,
            available=footprintEvidence.available,isCrawler=footprintEvidence.isCrawler,
            supportWidthM=footprintEvidence.supportWidthM,footprintLengthM=footprintEvidence.footprintLengthM,
            dirX=footprintEvidence.dirX,dirZ=footprintEvidence.dirZ,
            pathContinuity=footprintEvidence.pathContinuity})
        if tiles and #tiles>0 then
            swept=self:creditSweep(source,tiles,delta)>0
            if swept then st.sweepSamples=st.sweepSamples+1 end
        end
    end
    -- Runtime uses only raster support; the old rectangle screen remains
    -- a diagnostic and legacy research fixture, not a second credit path.
    if geometryScreen.state=="MAIN_RESEARCH_CANDIDATE" and not canonical then
        -- Credit only NEW growth supported by this specific observation.
        -- A later wide wheel cannot retroactively qualify narrow-wheel debt.
        source.broadDemandM=math.min(source.unappliedDemandM,
            (source.broadDemandM or 0)+delta)
        st.mainResearchCandidates=st.mainResearchCandidates+1
    elseif swept then
        st.mainResearchCandidates=st.mainResearchCandidates+1
    elseif geometryScreen.state=="FINE_ONLY_OR_UNREPRESENTABLE" then
        st.mainFineOnly=st.mainFineOnly+1
    else
        st.mainGeometryUnknown=st.mainGeometryUnknown+1
    end
    -- CRITICAL: one native 1m main-height vertex covers many logical 0.2m
    -- history cells. Summing every cell's depth would multiply the same
    -- wheel imprint by up to ~25 (or more with path interpolation).
    -- A geometry vertex represents a HEIGHT, not the integral of source
    -- depths. For now use the largest NEW depth observed per source;
    -- future footprint/area weighting is a separate calibrated model.
    local sourceDemand=source.unappliedDemandM
    vertex.demandM=math.max(vertex.demandM,sourceDemand)
    if delta>0 then
        if source.reportedToVertex~=true then
            source.reportedToVertex=true
            vertex.members[sourceKey]=true
            vertex.sourceCount=vertex.sourceCount+1
        end
    end
    self:noteRegion(ix,iz,swept or (not canonical and geometryScreen.state=="MAIN_RESEARCH_CANDIDATE"))
    st.sourceIncreases=st.sourceIncreases+1
    st.accumulatedM=st.accumulatedM+delta
    local q=self.verifiedQuantumM
    local crossed=q~=nil and vertex.demandM>=q or false
    if crossed and not vertex.crossed then
        st.vertexCrossings=st.vertexCrossings+1
    end
    vertex.crossed=crossed
    if q==nil then st.unverifiedQuantumEvents=st.unverifiedQuantumEvents+1 end
    return {state=q==nil and "QUANTUM_UNVERIFIED"
        or crossed and "QUANTUM_READY_SHADOW" or "SUB_QUANTUM_SHADOW",
        vertexKey=vertexKey,x=sx,z=sz,addedM=delta,
        targetM=cumulativeTargetM,demandM=vertex.demandM,
        quantumM=q,doesNotWrite=true,
        mainGeometryState=geometryScreen.state,
        mainGeometryReason=geometryScreen.reason,
        mainCellCoverage01=geometryScreen.coverage01,
        authorizesMainWrite=false}
end

-- A trusted logical-history recovery is an independent event: it is
-- propagated only AFTER SpatialHistory has applied a positive recovery.
-- Never infer recovery from a falling model target alone. Shadow demand is
-- reduced by the confirmed amount, without inventing native geometry.
function Planner:onHistoryRecovered(sourceKey,remainingRutM,appliedM)
    if type(sourceKey)~="string" or not finite(remainingRutM)
        or not finite(appliedM) or appliedM<=0 or remainingRutM<0 then
        return false,"INVALID_RECOVERY_EVENT"
    end
    local source=self.sources[sourceKey]
    if source==nil then
        self.stats.recoveryNoSource=self.stats.recoveryNoSource+1
        return false,"SOURCE_NOT_TRACKED"
    end
    local previous=source.targetM
    local confirmed=math.min(appliedM,math.max(0,previous-remainingRutM))
    if confirmed<=0 then return false,"NO_CONFIRMED_DECREASE" end
    source.targetM=remainingRutM
    -- A confirmed repair invalidates virtual shear/exposure accumulated
    -- before tillage. Future model steps restart from real, repaired history.
    source.modelHistory=nil
    source.unappliedDemandM=math.max(0,source.unappliedDemandM-confirmed)
    -- The repaired part of the logical cell cannot be allocated to a
    -- particular historical wheel; debit supported demand conservatively.
    source.broadDemandM=math.min(source.unappliedDemandM,
        math.max(0,(source.broadDemandM or 0)-confirmed))
    -- Even partial restoration can settle every unit of NEW shadow
    -- demand. Release the inactive source then: future observations seed
    -- their baseline from the CURRENT real SpatialHistory cell, preserving
    -- legacy rut depth without retaining an unlimited number of idle keys.
    -- Repair cannot be attributed to one prior wheel footprint. Drop
    -- its entire raster evidence rather than retain possibly stale depth.
    self:clearSweep(source)
    local retired=source.unappliedDemandM<=0.000001
    self.stats.recoveries=self.stats.recoveries+1
    self.stats.recoveredDemandM=self.stats.recoveredDemandM+confirmed
    local vertex=self.vertices[source.vertexKey]
    if vertex~=nil then
        if retired and vertex.members[sourceKey] then
            vertex.members[sourceKey]=nil
            vertex.sourceCount=math.max(0,vertex.sourceCount-1)
        end
        local largest=0
        for key in pairs(vertex.members) do
            local member=self.sources[key]
            if member~=nil then
                largest=math.max(largest,member.unappliedDemandM)
            end
        end
        vertex.demandM=largest
        local q=self.verifiedQuantumM
        vertex.crossed=q~=nil and largest>=q or false
        if vertex.sourceCount==0 and largest<=0.000001 then
            -- No active debt or source: avoid keeping every historical 1m
            -- vertex in RAM for the lifetime of a long-running farm.
            self.vertices[source.vertexKey]=nil
        end
    end
    if retired then
        self.sources[sourceKey]=nil
        self.sourceCount=math.max(0,self.sourceCount-1)
    end
    return true,nil
end

-- A real GIANTS tillage work-area callback can reset *virtual* model
-- exposure in the exact worked polygon. This does NOT certify any native
-- geometry restoration or alter saved SpatialHistory.
-- Bounded O(vertex bbox + active sources in bbox), not a global 50k scan.
function Planner:onWorkedArea(geometry)
    local g=geometry
    local st=self.stats
    if type(g)~="table" or not finite(g.xs) or not finite(g.zs)
        or not finite(g.ux) or not finite(g.uz)
        or not finite(g.vx) or not finite(g.vz) then
        st.workAreaRejects=st.workAreaRejects+1
        return nil,"WORK_GEOMETRY_UNVERIFIED"
    end
    local det=g.ux*g.vz-g.uz*g.vx
    local lenU=math.sqrt(g.ux*g.ux+g.uz*g.uz)
    local lenV=math.sqrt(g.vx*g.vx+g.vz*g.vz)
    local margin=self.logicalCellSizeM*0.5
    if math.abs(det)<0.00001 or lenU<=0 or lenV<=0
        or math.abs(det)/lenV<=2*margin
        or math.abs(det)/lenU<=2*margin then
        st.workAreaRejects=st.workAreaRejects+1
        return nil,"WORK_FOOTPRINT_TOO_NARROW"
    end
    local corners={
        {g.xs,g.zs},{g.xs+g.ux,g.zs+g.uz},
        {g.xs+g.vx,g.zs+g.vz},
        {g.xs+g.ux+g.vx,g.zs+g.uz+g.vz}
    }
    local minX,maxX,minZ,maxZ=math.huge,-math.huge,math.huge,-math.huge
    for _,p in ipairs(corners) do
        minX=math.min(minX,p[1]);maxX=math.max(maxX,p[1])
        minZ=math.min(minZ,p[2]);maxZ=math.max(maxZ,p[2])
    end
    local u=self.unitM
    local x0,x1=math.floor(minX/u)-1,math.ceil(maxX/u)+1
    local z0,z1=math.floor(minZ/u)-1,math.ceil(maxZ/u)+1
    if (x1-x0+1)*(z1-z0+1)>self.maxWorkedVertices then
        st.workAreaRejects=st.workAreaRejects+1
        return nil,"WORK_BBOX_TOO_LARGE"
    end
    -- Keep the original logical work admission bound. Two additional
    -- cells of halo cover the maximum 2u rotated contact rectangle.
    x0,x1,z0,z1=x0-2,x1+2,z0-2,z1+2
    local marginU=margin*lenV/math.abs(det)
    local marginV=margin*lenU/math.abs(det)
    local toClear={}
    for ix=x0,x1 do
        for iz=z0,z1 do
            local vertex=self.vertices[tostring(ix)..":"..tostring(iz)]
            if vertex~=nil then
                for key in pairs(vertex.members) do
                    local source=self.sources[key]
                    if source~=nil then
                        -- Invalidate actual supported tiles intersecting
                        -- the work bbox, even when their source center is
                        -- outside the worked polygon. Keep unrelated tiles.
                        -- Bbox is conservative for rotated implements.
                        if source.sweepBuckets and source.x>=minX-2*u and source.x<=maxX+2*u
                            and source.z>=minZ-2*u and source.z<=maxZ+2*u then
                            local d=self.sweepDivisions
                            local size=u/d
                            for k,bucket in pairs(source.sweepBuckets) do
                                local bx,bz=bucket.ix*u-u*0.5,bucket.iz*u-u*0.5
                                -- Include a tiny margin only in the coarse rejection;
                                -- preserve the previous exact per-tile bbox arithmetic.
                                local eps=1e-9*u
                                if bx<=maxX+eps and bx+u>=minX-eps and bz<=maxZ+eps and bz+u>=minZ-eps then
                                    for slot in pairs(bucket.depths) do
                                        local tx=(bucket.ix*d+math.floor(slot/d))*size-u*0.5
                                        local tz=(bucket.iz*d+slot%d)*size-u*0.5
                                        if tx<=maxX and tx+size>=minX and tz<=maxZ and tz+size>=minZ then
                                            bucket.depths[slot]=nil
                                            bucket.count=bucket.count-1
                                            source.sweepCount=source.sweepCount-1
                                            self.sweepTileCount=self.sweepTileCount-1
                                            st.sweepInvalidated=st.sweepInvalidated+1
                                        end
                                    end
                                    if bucket.count==0 then source.sweepBuckets[k]=nil end
                                end
                            end
                            if source.sweepCount==0 then source.sweepBuckets=nil end
                        end
                        local dx,dz=source.x-g.xs,source.z-g.zs
                        local alpha=(dx*g.vz-dz*g.vx)/det
                        local beta=(g.ux*dz-g.uz*dx)/det
                        if alpha>=marginU and alpha<=1-marginU
                            and beta>=marginV and beta<=1-marginV then
                            toClear[key]=true
                        end
                    end
                end
            end
        end
    end
    local cleared,clearedM=0,0
    for key in pairs(toClear) do
        local source=self.sources[key]
        if source~=nil then
            cleared=cleared+1
            clearedM=clearedM+source.unappliedDemandM
            local vertex=self.vertices[source.vertexKey]
            if vertex~=nil then
                vertex.members[key]=nil
                vertex.sourceCount=math.max(0,vertex.sourceCount-1)
                local largest=0
                for other in pairs(vertex.members) do
                    local remaining=self.sources[other]
                    if remaining~=nil then
                        largest=math.max(largest,remaining.unappliedDemandM)
                    end
                end
                if vertex.sourceCount==0 then
                    self.vertices[source.vertexKey]=nil
                else
                    vertex.demandM=largest
                    vertex.crossed=self.verifiedQuantumM~=nil
                        and largest>=self.verifiedQuantumM or false
                end
            end
            self:clearSweep(source)
            self.sources[key]=nil
            self.sourceCount=math.max(0,self.sourceCount-1)
        end
    end
    st.workedAreas=st.workedAreas+1
    st.workAreaSourcesCleared=st.workAreaSourcesCleared+cleared
    st.workAreaDemandClearedM=st.workAreaDemandClearedM+clearedM
    return cleared,nil
end

function Planner:getVertex(ix,iz)
    return self.vertices[tostring(ix)..":"..tostring(iz)]
end
-- Finite-volume-like projection of VIRTUAL logical cell depth onto the
-- MAIN vertex's square support cell. This is a research approximation,
-- not the GIANTS interpolation kernel or proof of covered physical ground.
-- Uncovered area contributes ZERO; duplicate logical coordinates use MAX,
-- never sum. Neighbor membership is consulted so cells crossing a MAIN
-- seam contribute their clipped area on both sides. No per-frame scan.
function Planner:projectMain(ix,iz)
    local u,c=self.unitM,self.logicalCellSizeM
    if not finite(ix) or not finite(iz) or ix~=math.floor(ix)
        or iz~=math.floor(iz) or math.abs(ix)>1e7 or math.abs(iz)>1e7
        or not finite(c) or c<=0 or c>u then
        return nil,"PROJECTION_GRID_UNAVAILABLE"
    end
    local x,z=ix*u,iz*u
    local divisions=self.sweepDivisions
    local tileCount=divisions*divisions
    local cellKey=tostring(ix)..":"..tostring(iz)
    local cells={}
    local tiles={}
    local inspected,tileInspected=0,0
    for nx=ix-2,ix+2 do
        for nz=iz-2,iz+2 do
            local vertex=self:getVertex(nx,nz)
            for key in pairs(vertex and vertex.members or {}) do
                inspected=inspected+1
                if inspected>4096 then return nil,"PROJECTION_MEMBER_LIMIT" end
                local s=self.sources[key]
                if s~=nil and finite(s.x) and finite(s.z)
                    and finite(s.unappliedDemandM) and s.unappliedDemandM>0 then
                    local bucket=s.sweepBuckets and s.sweepBuckets[cellKey]
                    if bucket then
                        for slot,depth in pairs(bucket.depths) do
                            tileInspected=tileInspected+1
                            if tileInspected>32768 then return nil,"PROJECTION_SWEEP_LIMIT" end
                            tiles[slot]=math.max(tiles[slot] or 0,math.min(depth,s.unappliedDemandM))
                        end
                    end
                    local cx,cz=math.floor(s.x/c+0.5),math.floor(s.z/c+0.5)
                    local ck=tostring(cx)..":"..tostring(cz)
                    local item=cells[ck]
                    if item==nil then
                        item={x=cx*c,z=cz*c,depth=0,broad=0}
                        cells[ck]=item
                    end
                    item.depth=math.max(item.depth,s.unappliedDemandM)
                    item.broad=math.max(item.broad,
                        math.min(s.unappliedDemandM,s.broadDemandM or 0))
                end
            end
        end
    end
    local area,weighted,broadArea,broadWeighted,maxDepth,count=0,0,0,0,0,0
    -- Stable summation order for identical geometry observed in a
    -- different wheel order. No global source enumeration.
    local keys={}
    for key in pairs(cells) do keys[#keys+1]=key end
    table.sort(keys)
    for _,key in ipairs(keys) do
        local item=cells[key]
        local wx=math.max(0,math.min(x+u*0.5,item.x+c*0.5)
            -math.max(x-u*0.5,item.x-c*0.5))
        local wz=math.max(0,math.min(z+u*0.5,item.z+c*0.5)
            -math.max(z-u*0.5,item.z-c*0.5))
        local overlap=wx*wz
        if overlap>1e-12 then
            count=count+1
            area=area+overlap
            weighted=weighted+overlap*item.depth
            maxDepth=math.max(maxDepth,item.depth)
            if item.broad>0 then
                broadArea=broadArea+overlap
                broadWeighted=broadWeighted+overlap*item.broad
            end
        end
    end
    local square=u*u
    if area>square+1e-8 then return nil,"PROJECTION_OVERLAP_INVARIANT" end
    local coverage=math.min(1,area/square)
    local broadCoverage=math.min(1,broadArea/square)
    local projected=weighted/square
    local supported=broadWeighted/square
    local sweepArea,sweepDepth=0,0
    for k=0,tileCount-1 do
        if (tiles[k] or 0)>0 then sweepArea=sweepArea+1;sweepDepth=sweepDepth+tiles[k] end
    end
    local sweepCoverage=sweepArea/tileCount
    local sweepProjected=sweepDepth/tileCount
    self.stats.maxSweptCoverage01=math.max(self.stats.maxSweptCoverage01,sweepCoverage)
    -- Never combine the legacy and raster pathways; choose a supported
    -- projection, not the sum of potentially overlapping estimates.
    if sweepCoverage>=self.minMainCellCoverage01
        and (broadCoverage<self.minMainCellCoverage01 or sweepProjected>supported)
        or (broadCoverage<self.minMainCellCoverage01 and sweepCoverage>broadCoverage) then
        broadCoverage=sweepCoverage;supported=sweepProjected
    end
    local eligible=broadCoverage+1e-9>=self.minMainCellCoverage01
    -- MAIN is a coarse square-support approximation, not the fine rut.
    -- A majority of independently covered raster tiles may fund a
    -- shallow two-quantum approximation in the explicit COPY playtest.
    -- Never extrapolate width, fill uncovered tiles or use legacy
    -- rectangular demand for this path. Full-depth mode keeps 75%.
    local scope=self.regionalScope
    local q=scope and scope.parcelWide and scope.majorityQuantumM
    local majority=not eligible and finite(q) and q>=0.003 and q<=0.006
        and scope.mission==g_currentMission
        and sweepCoverage>0.5 and sweepProjected>=2*q
    if majority then
        broadCoverage=sweepCoverage;supported=sweepProjected
    end
    if sweepArea>0 and count==0 then count=1 end
    return {x=x,z=z,cellCount=count,inspectedMembers=inspected,inspectedSweepTiles=tileInspected,
        modeledCoverage01=coverage,broadModeledCoverage01=broadCoverage,
        sweptCoverage01=sweepCoverage,sweptProjectedDepthM=sweepProjected,sweptTiles=sweepArea,sweepDivisions=divisions,
        projectedNewDepthM=projected,maxSourceDepthM=maxDepth,
        broadProjectedDepthM=supported,
        -- A ceiling for comparison ONLY; neither area nor the 10cm
        -- safety cap establishes a safe physical command.
        researchTargetM=eligible and math.min(0.10,supported) or majority and 2*q or nil,
        majorityShallow=majority==true,
        state=count==0 and "NO_MODEL_DEMAND"
            or eligible and "BROAD_MODEL_RESEARCH_ONLY"
            or majority and "MAJORITY_SHALLOW_COPY_RESEARCH_ONLY"
            or "INSUFFICIENT_BROAD_MODEL_SUPPORT",
        doesNotWrite=true,authorizesMainWrite=false}
end

-- Bounded integer-lattice envelope of NEW modeled depth, NOT absolute
-- terrain elevations or existing paid native debt. All outside vertices
-- of this research patch are fixed at zero NEW depth. Only reduce targets;
-- never spread excavation into an unsupported vertex to smooth a ridge.
-- q and gradient are caller-provided research assumptions, not map proof.
-- No native calls, reservations, budget mutation, or executable schedule.
function Planner:planMainPatch(ix,iz,radius,quantumM,maxGradient)
    local u=self.unitM
    if not finite(ix) or not finite(iz) or ix~=math.floor(ix)
        or iz~=math.floor(iz) or math.abs(ix)>1e7-4 or math.abs(iz)>1e7-4
        or not finite(radius) or radius~=math.floor(radius)
        or radius<1 or radius>3 or not finite(u) or u<=0 then
        return nil,"PATCH_GRID_UNAVAILABLE"
    end
    if not finite(quantumM) or quantumM<0.00025 or quantumM>0.05
        or not finite(maxGradient) or maxGradient<=0 or maxGradient>0.20 then
        return nil,"PATCH_RESEARCH_PARAMETERS_INVALID"
    end
    local q=quantumM
    -- No epsilon upward rounding: every whole step must be funded.
    local function whole(amount)
        local n=math.floor(amount/q)
        if n*q>amount then n=n-1 end
        return math.max(0,n)
    end
    local axial=whole(maxGradient*u)
    local diagonal=whole(maxGradient*u*math.sqrt(2))
    local grid,points={},{}
    local function key(x,z) return tostring(x)..":"..tostring(z) end
    local inspected,sweepInspected=0,0
    local rawSum,quantizedSum=0,0
    for x=ix-radius,ix+radius do
        for z=iz-radius,iz+radius do
            local p,why=self:projectMain(x,z)
            if p==nil then return nil,why end
            inspected=inspected+(p.inspectedMembers or 0)
            if inspected>32768 then return nil,"PATCH_MEMBER_LIMIT" end
            sweepInspected=sweepInspected+(p.inspectedSweepTiles or 0)
            if sweepInspected>262144 then return nil,"PATCH_SWEEP_LIMIT" end
            local cap=p.researchTargetM or 0
            -- The preflight's measured q, not a rounded console decimal,
            -- fixes the ceiling. Recheck the actual raster volume here.
            if p.majorityShallow then
                cap=p.sweptProjectedDepthM>=2*q and 2*q or 0
            end
            if not finite(cap) or cap<0 or cap>0.10 then
                return nil,"PATCH_INVALID_PROJECTED_CAP"
            end
            local n=whole(cap)
            local item={ix=x,iz=z,key=key(x,z),x=x*u,z=z*u,
                rawTargetM=cap,rawSteps=n,steps=n,
                broadCoverage01=p.broadModeledCoverage01,majorityShallow=p.majorityShallow==true}
            grid[item.key]=item
            points[#points+1]=item
            rawSum=rawSum+cap
            quantizedSum=quantizedSum+n*q
        end
    end
    -- Shortest-path-style monotone relaxation. The maximal depth envelope
    -- beneath all input caps is constrained by each 8-neighbor edge.
    -- A decrease can propagate across the patch; N+1 full sweeps bound
    -- convergence even for a zero-quantum edge. Zero outside is a fixed
    -- conservative boundary, not a claim about actual surrounding soil.
    local converged=false
    local sweeps=0
    for pass=1,#points+1 do
        sweeps=pass
        local changed=false
        for _,p in ipairs(points) do
            local ceiling=p.steps
            for dx=-1,1 do
                for dz=-1,1 do
                    if dx~=0 or dz~=0 then
                        local other=grid[key(p.ix+dx,p.iz+dz)]
                        local limit=(dx~=0 and dz~=0) and diagonal or axial
                        ceiling=math.min(ceiling,(other and other.steps or 0)+limit)
                    end
                end
            end
            if ceiling<p.steps then
                p.steps=ceiling
                changed=true
            end
        end
        if not changed then converged=true;break end
    end
    if not converged then return nil,"PATCH_ENVELOPE_NOT_CONVERGED" end
    local total,count,peak,maxEdge=0,0,0,0
    local stepCount=0
    for _,p in ipairs(points) do
        p.targetDepthM=p.steps*q
        p.withheldM=p.rawTargetM-p.targetDepthM
        if p.targetDepthM>p.rawTargetM or p.steps<0 then
            return nil,"PATCH_DEPTH_INVARIANT"
        end
        total=total+p.targetDepthM
        stepCount=stepCount+p.steps
        if p.steps>0 then count=count+1 end
        peak=math.max(peak,p.targetDepthM)
        for dx=-1,1 do
            for dz=-1,1 do
                if dx~=0 or dz~=0 then
                    local other=grid[key(p.ix+dx,p.iz+dz)]
                    local dist=u*math.sqrt(dx*dx+dz*dz)
                    local diff=math.abs(p.steps-(other and other.steps or 0))
                    local limit=(dx~=0 and dz~=0) and diagonal or axial
                    if diff>limit then return nil,"PATCH_EDGE_INVARIANT" end
                    maxEdge=math.max(maxEdge,diff*q/dist)
                end
            end
        end
    end
    return {points=points,center=grid[key(ix,iz)],radius=radius,
        quantumM=q,gradientLimit=maxGradient,axialSteps=axial,
        diagonalSteps=diagonal,sweeps=sweeps,inspectedMembers=inspected,inspectedSweepTiles=sweepInspected,
        candidateVertices=count,wholeSteps=stepCount,peakDepthM=peak,
        -- These sums are comparison metrics, not physical soil volumes.
        rawDepthSumM=rawSum,quantizedDepthSumM=quantizedSum,
        plannedDepthSumM=total,quantizationWithheldM=rawSum-quantizedSum,
        slopeWithheldM=quantizedSum-total,maxAddedGradient=maxEdge,
        state=count>0 and "PATCH_RESEARCH_ONLY" or "NO_WHOLE_SUPPORTED_PATCH",
        doesNotWrite=true,authorizesMainWrite=false}
end

-- Bounded recent-region sampling of actual wheel-demand growth. Regions
-- are nonoverlapping 3x3 MAIN vertices. A queued observation is not a
-- reservation; all projections are recomputed from current virtual demand
-- at report time (work/recovery may already have removed it).
function Planner:noteRegion(ix,iz,broad)
    local cx,cz=math.floor(ix/3)*3+1,math.floor(iz/3)*3+1
    local scope=self.regionalScope
    if scope and not scope.parcelWide then
        local dx=math.abs(cx*self.unitM-scope.x)+4.5*self.unitM
        local dz=math.abs(cz*self.unitM-scope.z)+4.5*self.unitM
        if dx*dx+dz*dz>scope.radius*scope.radius then return end
    end
    local key=tostring(cx)..":"..tostring(cz)
    local old=self.regionalSeen[key]
    if old then
        old.broad=old.broad or broad
        return
    end
    local queue=self.regionalQueue
    if #queue>=12 then
        -- Preserve scarce broad samples ahead of fine-only samples.
        local victim=nil
        for i,r in ipairs(queue) do
            if not r.broad then victim=i;break end
        end
        if not victim and not broad then
            self.regionalDropped=self.regionalDropped+1
            return
        end
        victim=victim or 1
        local removed=table.remove(queue,victim)
        self.regionalSeen[removed.key]=nil
        self.regionalDropped=self.regionalDropped+1
    end
    local entry={ix=cx,iz=cz,key=key,broad=broad==true}
    queue[#queue+1]=entry
    self.regionalSeen[key]=entry
end

-- No native height or collision calls, no budget/ownership mutation and
-- no authorization. One sampled region per health interval, at most 9
-- projections (each already bounded at 4096 inspected members). Only
-- the telemetry queue is consumed. Missing quantum must remain explicit.
function Planner:takeRegion()
    local queue=self.regionalQueue
    local index=nil
    for i,r in ipairs(queue) do if r.broad then index=i;break end end
    index=index or (#queue>0 and 1 or nil)
    if not index then return nil end
    local r=table.remove(queue,index)
    self.regionalSeen[r.key]=nil
    return r
end

-- Direct bounded refresh of a coordinate hint; does not drain the queue.
-- No snapshot or projected depth survives a scheduler turn as authority.
function Planner:inspectRegionalRegion(ix,iz,journal,passes)
    local queue=self.regionalQueue
    local out={state="NO_NEW_REGION_SAMPLE",region="-",queued=#queue,
        dropped=self.regionalDropped,checked=0,empty=0,fineOnly=0,
        insufficientBroad=0,broad=0,majorityShallow=0,quantumUnknown=0,subQuantum=0,
        quantumReady=0,projectionErrors=0,firstError="-",peakBroadM=0,peakLocalCoverage=0,peakLocalProjectedM=0,
        haloObserved=0,haloPending=0,haloFenced=0,haloProofs=0,
        journalState="UNAVAILABLE",passStarted=0,passCompleted=0,
        passActive=0,passCloseErrors=0,workedAreas=self.stats.workedAreas,
        doesNotWrite=true,authorizesMainWrite=false}
    if type(passes)=="table" then
        out.passStarted=passes.passStarted or 0
        out.passCompleted=passes.passCompleted or 0
        out.passActive=passes.passActive or 0
        out.passCloseErrors=passes.shadowCloseErrors or 0
    end
    local journalReady=type(journal)=="table" and journal.unitM==self.unitM
        and type(journal.observations)=="table"
        and type(journal.pendingByVertex)=="table"
        and type(journal.recoveryFences)=="table"
        and type(journal.recoveryProofs)=="table"
    if journalReady then
        out.journalState=journal.quarantined and "QUARANTINED"
            or (journal.pendingCount or 0)>0 and "PENDING"
            or "AVAILABLE_NOT_VERIFIED"
    end
    if ix==nil and iz==nil then return out end
    if not finite(ix) or not finite(iz) or ix~=math.floor(ix) or iz~=math.floor(iz)
        or math.abs(ix)>1e7-4 or math.abs(iz)>1e7-4 then
        out.state="INVALID_REGION_HINT";return out
    end
    local r={ix=ix,iz=iz,key=tostring(ix)..":"..tostring(iz)}
    out.region=r.key
    out.regionIx,out.regionIz=r.ix,r.iz
    out.state="SAMPLED_NOT_AUTHORIZED"
    local q=self.verifiedQuantumM
    for ix=r.ix-1,r.ix+1 do
        for iz=r.iz-1,r.iz+1 do
            out.checked=out.checked+1
            local p,why=self:projectMain(ix,iz)
            if p then
                out.peakLocalCoverage=math.max(out.peakLocalCoverage,p.broadModeledCoverage01 or 0)
                out.peakLocalProjectedM=math.max(out.peakLocalProjectedM,p.broadProjectedDepthM or 0)
            end
            if not p then
                out.projectionErrors=out.projectionErrors+1
                if out.firstError=="-" then out.firstError=why or "UNKNOWN" end
            elseif p.cellCount==0 then out.empty=out.empty+1
            elseif p.broadModeledCoverage01<=0 then out.fineOnly=out.fineOnly+1
            elseif not p.researchTargetM then
                out.insufficientBroad=out.insufficientBroad+1
            else
                out.broad=out.broad+1
                if p.majorityShallow then out.majorityShallow=out.majorityShallow+1 end
                out.peakBroadM=math.max(out.peakBroadM,p.researchTargetM)
                if not q then out.quantumUnknown=out.quantumUnknown+1
                elseif p.researchTargetM<q then out.subQuantum=out.subQuantum+1
                else out.quantumReady=out.quantumReady+1 end
            end
        end
    end
    -- A one-vertex halo is inspected for existing ledger records ONLY.
    -- Absence is not a fresh/native-height/contact proof.
    if journalReady then
        for ix=r.ix-2,r.ix+2 do
            for iz=r.iz-2,r.iz+2 do
                local k=tostring(ix)..":"..tostring(iz)
                if journal.observations[k] then out.haloObserved=out.haloObserved+1 end
                if journal.pendingByVertex[k] then out.haloPending=out.haloPending+1 end
                if journal.recoveryFences[k] then out.haloFenced=out.haloFenced+1 end
                if journal.recoveryProofs[k] then out.haloProofs=out.haloProofs+1 end
            end
        end
    end
    return out
end

-- Only current exact completed references + fresh raster evidence.
-- No epoch ticket, no permission to retire the persistent fence.
function Planner:completedEpochReport(j,ix,iz,q)
    local J=RealismExtensionsTerrainGeometryJournal
    if j~=self.epochJournal or not J or not finite(q) or q<0.003 or q>0.006
        or j.quarantined or j.paidPairVerified~=true or j.pendingCount~=0 or j.reservedObservationSlots~=0
        or not finite(ix) or not finite(iz) or ix~=math.floor(ix) or iz~=math.floor(iz)
        or math.abs(ix)>999996 or math.abs(iz)>999996 then return nil,"COMPLETED_EPOCH_REPORT_CONTEXT" end
    local out={state="COMPLETED_EPOCH_WAIT_NEW_DEMAND",references=0,haloReferences=0,ready=0,peakM=0,
        doesNotWrite=true,authorizesMainWrite=false}
    for x=ix-3,ix+3 do for z=iz-3,iz+3 do
        local k=tostring(x)..":"..tostring(z)
        local f=j.recoveryFences[k]
        if j.observations[k] or j.pendingByVertex[k] or j.recoveryProofs[k] then
            return nil,"COMPLETED_EPOCH_REPORT_HALO_CHANGED"
        end
        if f then
            local e=self.completedEpochs[k]
            if not e or e.fence~=f or not J.validPaidCompleted(f) or f.paidQuantumM~=q
                or f.x~=x*self.unitM or f.z~=z*self.unitM or j:getHeight(f.x,f.z)~=f.originalY then
                return nil,"COMPLETED_EPOCH_REPORT_REFERENCE_CHANGED"
            end
            out.haloReferences=out.haloReferences+1
            if math.abs(x-ix)<=1 and math.abs(z-iz)<=1 then
                out.references=out.references+1
                local p,why=self:projectMain(x,z)
                if not p then return nil,why end
                if p.researchTargetM then
                    out.peakM=math.max(out.peakM,p.researchTargetM)
                    if p.researchTargetM>=2*q then out.ready=out.ready+1 end
                end
            end
        end
    end end
    if out.ready>0 then out.state="COMPLETED_EPOCH_FRESH_SUPPORT_ONLY" end
    return out
end

-- One target's exact fence and newly funded raster support. Other
-- already settled targets of the SAME lease may have new ownership.
function Planner:completedEpochVertex(j,ix,iz,q)
    local J=RealismExtensionsTerrainGeometryJournal
    if not J or j~=self.epochJournal or j.quarantined or j.paidPairVerified~=true
        or j.pendingCount~=0 or j.reservedObservationSlots~=0
        or not finite(ix) or not finite(iz) or ix~=math.floor(ix) or iz~=math.floor(iz)
        or not finite(q) or q<0.003 or q>0.006 then return nil end
    local k=tostring(ix)..":"..tostring(iz)
    local f=j.recoveryFences[k]
    local e=self.completedEpochs[k]
    if not e or e.fence~=f or not J.validPaidCompleted(f) or f.paidQuantumM~=q
        or f.x~=ix*self.unitM or f.z~=iz*self.unitM
        or j.observations[k] or j.pendingByVertex[k] or j.recoveryProofs[k]
        or j:getHeight(f.x,f.z)~=f.originalY then return nil end
    local p=self:projectMain(ix,iz)
    if not p or not p.researchTargetM or p.researchTargetM<2*q then return nil end
    return e
end
function Planner:retireCompletedEpoch(j,k,e)
    if self.epochJournal~=j or self.completedEpochs[k]~=e
        or j.recoveryFences[k]~=nil then return false end
    self.completedEpochs[k]=nil;self.completedEpochCount=self.completedEpochCount-1
    return true
end
function Planner:regionalReport(journal,passes)
    local r=self:takeRegion()
    return self:inspectRegionalRegion(r and r.ix,r and r.iz,journal,passes)
end

function Planner:regionalSummary(journal,passes,report)
    local r=report or self:regionalReport(journal,passes)
    return string.format(
        "TerrainRegionalAdmission | NO_WRITE state=%s region=%s queued=%d dropped=%d checked=%d empty=%d noBroad=%d insufficientBroad=%d broad=%d quantumUnknown=%d subQuantum=%d quantumReadyResearch=%d projectionErrors=%d firstError=%s peakBroadM=%.6f journal=%s haloObserved=%d haloPending=%d haloFenced=%d haloProofs=%d passStarted=%d passCompleted=%d passActive=%d passCloseErrors=%d workedAreas=%d contact=NOT_CHECKED shape=NOT_CHECKED authority=false",
        r.state,r.region,r.queued,r.dropped,r.checked,r.empty,r.fineOnly,
        r.insufficientBroad,r.broad,r.quantumUnknown,r.subQuantum,
        r.quantumReady,r.projectionErrors,r.firstError,r.peakBroadM,
        r.journalState,r.haloObserved,r.haloPending,r.haloFenced,r.haloProofs,
        r.passStarted,r.passCompleted,r.passActive,r.passCloseErrors,r.workedAreas)
end

function Planner:summary()
    local vertices=0
    for _ in pairs(self.vertices) do vertices=vertices+1 end
    local vertexDemandSumM=0
    local supportedVertices=0
    for _,v in pairs(self.vertices) do
        vertexDemandSumM=vertexDemandSumM+v.demandM
        if v.sourceCount>=2 then supportedVertices=supportedVertices+1 end
    end
    return string.format(
        "TerrainAbsoluteShadow | mode=NO_WRITE mapUnit=%.3fm quantum=%s sources=%d vertices=%d samples=%d targetIncreases=%d duplicates=%d sourceGrowthSumM=%.6f vertexDemandSumM=%.6f multiSourceVertices=%d quantumReadyVertices=%d recovered=%d recoveredDemandM=%.6f targetDropRefusals=%d virtualReads=%d virtualUpdates=%d virtualRejects=%d workedAreas=%d workedSourcesCleared=%d workedShadowClearedM=%.6f workedRejects=%d rejected=%d capacityRefusals=%d mainFootprintSamples=%d mainFineOnly=%d mainResearchCandidates=%d mainGeometryUnknown=%d maxMainCoverage=%.3f sweepSamples=%d sweepTiles=%d sweepCapacity=%d sweepInvalidated=%d maxSweptCoverage=%.3f sweepDivisions=%d",
        self.unitM,self.verifiedQuantumM~=nil
            and string.format("%.6fm",self.verifiedQuantumM) or "UNVERIFIED",
        self.sourceCount,vertices,self.stats.observations,
        self.stats.sourceIncreases,self.stats.duplicates,
        self.stats.accumulatedM,vertexDemandSumM,supportedVertices,
        self.stats.vertexCrossings,self.stats.recoveries,
        self.stats.recoveredDemandM,self.stats.unverifiedTargetDrops,
        self.stats.virtualHistoryReads,self.stats.virtualHistoryUpdates,
        self.stats.virtualHistoryRejects,self.stats.workedAreas,
        self.stats.workAreaSourcesCleared,
        self.stats.workAreaDemandClearedM,self.stats.workAreaRejects,
        self.stats.rejected,self.stats.capacityRefusals,
        self.stats.mainFootprintSamples,self.stats.mainFineOnly,
        self.stats.mainResearchCandidates,self.stats.mainGeometryUnknown,
        self.stats.maxMainCellCoverage01,self.stats.sweepSamples,self.sweepTileCount,
        self.stats.sweepTileCapacity,self.stats.sweepInvalidated,self.stats.maxSweptCoverage01,self.sweepDivisions)
end
return Planner
