-- Pure sub-quantum geometry planning, no GIANTS height setters.
dofile("scripts/terrain/TerrainMainFootprintGate.lua")
dofile("scripts/terrain/TerrainAbsoluteHeightPlanner.lua")
local P=RealismExtensionsTerrainAbsoluteHeightPlanner
assert(P.new({})==nil)
assert(P.new({unitM=0})==nil)
local shadow=assert(P.new({unitM=1,maxSources=3}))
-- Thousands of no-yield or unchanged saved cells must not consume
-- the bounded shadow source pool before one real plastic rut occurs.
for i=1,100 do
    assert(shadow:observe("no-debt-"..i,i,0,0,0).state=="UNCHANGED")
    assert(shadow:observe("saved-"..i,i,0,0.024,0.024).state=="UNCHANGED")
end
assert(shadow.sourceCount==0 and next(shadow.vertices)==nil)
local a=assert(shadow:observe("cell-1",10.25,20.20,0.0017))
assert(a.state=="QUANTUM_UNVERIFIED")
assert(a.vertexKey=="10:20" and a.doesNotWrite==true)
assert(shadow:observe("cell-1",10.25,20.20,0.0017).state=="UNCHANGED")
assert(math.abs(shadow:getVertex(10,20).demandM-0.0017)<1e-8)
local next=assert(shadow:observe("cell-1",10.25,20.20,0.0032))
assert(math.abs(next.addedM-0.0015)<1e-8)
assert(math.abs(shadow:getVertex(10,20).demandM-0.0032)<1e-8)
assert(shadow:observe("cell-1",10.65,20.20,0.005)==nil)
assert(math.abs(shadow:getVertex(10,20).demandM-0.0032)<1e-8)
assert(shadow:observe("cell-2",10.28,20.18,0.0025).vertexKey=="10:20")
assert(math.abs(shadow:getVertex(10,20).demandM-0.0032)<1e-8)
assert(shadow:getVertex(10,20).sourceCount==2)
assert(shadow.stats.accumulatedM>shadow:getVertex(10,20).demandM)
assert(shadow:observe("cell-3",11.20,20,0.001))
assert(shadow:observe("cell-4",12.20,20,0.001)==nil)
assert(shadow.stats.capacityRefusals==1)
assert(shadow:summary():find("mode=NO_WRITE",1,true))
assert(shadow:summary():find("quantum=UNVERIFIED",1,true))

local q=255/65535 -- supplied externally; not inferred by this planner
local confirmed=assert(P.new({unitM=1,verifiedQuantumM=q}))
assert(confirmed:observe("A",250.1,300.1,0.0017).state=="SUB_QUANTUM_SHADOW")
assert(confirmed:observe("A",250.1,300.1,0.0017).state=="UNCHANGED")
assert(confirmed:observe("A",250.1,300.1,0.0034).state=="SUB_QUANTUM_SHADOW")
assert(confirmed:observe("A",250.1,300.1,0.0043).state=="QUANTUM_READY_SHADOW")
assert(confirmed.stats.vertexCrossings==1)
assert(confirmed:observe("A",250.1,300.1,0.0054).state=="QUANTUM_READY_SHADOW")
assert(confirmed.stats.vertexCrossings==1)
assert(confirmed:observe("missing",1,2,0/0)==nil)
assert(confirmed:observe("missing",1,2,math.huge)==nil)
assert(confirmed:observe("missing",1,2,-0.01)==nil)
assert(confirmed.stats.rejected==3)

-- 20cm sample cells on a 1m native vertex are not 25 independently
-- stackable vertical excavations. A passing 2mm rut across 25 cells
-- remains 2mm high-level demand, not a catastrophic 50mm command.
local overlapping=assert(P.new({unitM=1,maxSources=100,
    verifiedQuantumM=q}))
for ix=1,5 do
    for iz=1,5 do
        local name=string.format("cell-%d-%d",ix,iz)
        local x=10+(ix-3)*0.12
        local z=20+(iz-3)*0.12
        local out=assert(overlapping:observe(name,x,z,0.002))
        assert(out.vertexKey=="10:20")
        assert(out.state=="SUB_QUANTUM_SHADOW")
    end
end
assert(math.abs(overlapping:getVertex(10,20).demandM-0.002)<1e-8)
assert(overlapping:getVertex(10,20).sourceCount==25)
assert(math.abs(overlapping.stats.accumulatedM-0.05)<1e-8)
assert(overlapping:summary():find("vertexDemandSumM=0.002000",1,true))
assert(overlapping:summary():find("multiSourceVertices=1",1,true))
assert(overlapping:observe("cell-3-3",10,20,0.004).state
    =="QUANTUM_READY_SHADOW")
assert(math.abs(overlapping:getVertex(10,20).demandM-0.004)<1e-8)
assert(overlapping.stats.vertexCrossings==1)
-- Returning to a loaded save must not manufacture native demand equal to
-- the persisted RE rut depth. Only *new* target increase counts.
local restored=assert(P.new({unitM=1,verifiedQuantumM=q}))
local h=assert(restored:observe("old-cell",42.1,90.1,0.024,0.024))
assert(h.state=="UNCHANGED")
assert(restored.stats.accumulatedM==0)
h=assert(restored:observe("old-cell",42.1,90.1,0.027,0.024))
assert(h.state=="SUB_QUANTUM_SHADOW")
assert(math.abs(h.addedM-0.003)<1e-8)
assert(restored:observe("bad",40,40,0.01,0/0)==nil)

-- The shadow's depth bucket and coarse-cell geometry are independent.
-- Even one full verified quantum plus a narrow tyre is FINE ONLY, never
-- permission to cut a complete main-heightmap vertex.
local geom=assert(P.new({unitM=1,verifiedQuantumM=q,maxSources=12}))
local narrow=assert(geom:observe("narrow",10,20,q*2,0,nil,{
    available=true,supportWidthM=0.35,footprintLengthM=1.2,
    dirX=1,dirZ=0,pathContinuity=true
}))
assert(narrow.state=="QUANTUM_READY_SHADOW")
assert(narrow.mainGeometryState=="FINE_ONLY_OR_UNREPRESENTABLE")
assert(narrow.authorizesMainWrite==false)
assert(geom:getVertex(10,20).demandM>=q*2)
local wide=assert(geom:observe("wide",11,20,q*2,0,nil,{
    available=true,supportWidthM=1.1,footprintLengthM=1.1,
    dirX=1,dirZ=0,pathContinuity=true
}))
assert(wide.mainGeometryState=="MAIN_RESEARCH_CANDIDATE")
assert(wide.authorizesMainWrite==false)
local noDir=assert(geom:observe("spin",12,20,q*2,0,nil,{
    available=true,supportWidthM=1.1,footprintLengthM=1.1,
    dirX=0,dirZ=0,pathContinuity=false
}))
assert(noDir.mainGeometryState=="GEOMETRY_UNKNOWN")
assert(geom.stats.mainFineOnly==1)
assert(geom.stats.mainResearchCandidates==1)
assert(geom.stats.mainGeometryUnknown==1)
assert(geom:summary():find("mainFootprintSamples=3",1,true))
assert(geom:summary():find("mainFineOnly=1",1,true))
-- Multiple source cells may share a vertex; one narrow source is not
-- promoted by adding its requested depth to a neighboring narrow source.
local narrow2=assert(geom:observe("narrow2",10.2,20,q*3,0,nil,{
    available=true,supportWidthM=0.35,footprintLengthM=1.2,
    dirX=1,dirZ=0,pathContinuity=true
}))
assert(narrow2.mainGeometryState=="FINE_ONLY_OR_UNREPRESENTABLE")
assert(geom:getVertex(10,20).demandM==q*3)
assert(geom:getVertex(10,20).sourceCount==2)
assert(geom.stats.mainFineOnly==2)
local incomplete=assert(geom:observe("notConnected",13,20,q*2,0,nil,{
    available=true,supportWidthM=1.1,footprintLengthM=1.1,
    dirX=1,dirZ=0,pathContinuity=false
}))
assert(incomplete.mainGeometryState=="GEOMETRY_UNKNOWN")
assert(incomplete.mainGeometryReason=="NO_BOUNDED_MEASURED_PATH")
assert(incomplete.authorizesMainWrite==false)


-- 07-Nov-2026 Fiat 180-90 DT live regression (game v1.25.1,
-- Estancia Sao Carlos, RE 93339e2b, 3 sources/1 MAIN vertex/5
-- growth observations). The actual log reports 19.836 mm across
-- logical sources but ONLY 6.708 mm at the single shared vertex,
-- and a maximum MAIN cell support of 6.6%. Never let 3 wheel
-- sources turn into 19.836 mm of geometrical excavation.
local fiat=assert(P.new({unitM=1,verifiedQuantumM=q,maxSources=8}))
local fiatFootprint={
    available=true,supportWidthM=0.30,footprintLengthM=0.22,
    dirX=1,dirZ=0,pathContinuity=true
}
local fiatOne=assert(fiat:observe("fiat-A",344.02,387.02,
    0.003000,0,nil,fiatFootprint))
assert(fiatOne.mainGeometryState=="FINE_ONLY_OR_UNREPRESENTABLE")
assert(fiatOne.authorizesMainWrite==false)
assert(fiat:observe("fiat-A",344.02,387.02,
    0.006708,0,nil,fiatFootprint).addedM>0)
assert(fiat:observe("fiat-B",344.12,387.02,
    0.006708,0,nil,fiatFootprint).addedM>0)
assert(fiat:observe("fiat-C",344.02,387.12,
    0.003000,0,nil,fiatFootprint).addedM>0)
assert(fiat:observe("fiat-C",344.02,387.12,
    0.006420,0,nil,fiatFootprint).addedM>0)
local v=assert(fiat:getVertex(344,387))
assert(v.sourceCount==3)
assert(math.abs(v.demandM-0.006708)<1e-9)
assert(math.abs(fiat.stats.accumulatedM-0.019836)<1e-9)
assert(fiat.stats.mainFootprintSamples==5)
assert(fiat.stats.mainFineOnly==5 and fiat.stats.mainResearchCandidates==0)
assert(math.abs(fiat.stats.maxMainCellCoverage01-0.066)<1e-9)
assert(fiat:summary():find("vertexDemandSumM=0.006708",1,true))
assert(fiat:summary():find("mainFineOnly=5",1,true))
for _=1,100 do
    local unchanged=assert(fiat:observe("fiat-A",344.02,387.02,
        0.006708,0,nil,fiatFootprint))
    assert(unchanged.state=="UNCHANGED" and unchanged.addedM==0)
end
assert(math.abs(v.demandM-0.006708)<1e-9)
assert(math.abs(fiat.stats.accumulatedM-0.019836)<1e-9)
assert(v.lastMainGeometryScreen.authorizesMainWrite==false)

-- Area projection: 25 unique 20cm cells at 20mm must remain 20mm
-- across a full 1m support, not 500mm. No gate from narrow tracks.
local spatial=assert(P.new({unitM=1,logicalCellSizeM=0.2}))
local broad={available=true,supportWidthM=2,footprintLengthM=2,
    dirX=1,dirZ=0,pathContinuity=true}
local thin={available=true,supportWidthM=0.35,footprintLengthM=1.2,
    dirX=1,dirZ=0,pathContinuity=true}
for i=-2,2 do
    for k=-2,2 do
        assert(spatial:observe(i..":"..k,i*0.2,k*0.2,0.02,0,nil,broad))
    end
end
local p=assert(spatial:projectMain(0,0))
assert(p.cellCount==25 and math.abs(p.modeledCoverage01-1)<1e-8)
assert(math.abs(p.projectedNewDepthM-0.02)<1e-8)
assert(math.abs(p.researchTargetM-0.02)<1e-8 and not p.authorizesMainWrite)
-- Aliases of a logical cell must not add area or amplify depth.
assert(spatial:observe("alias",0.02,0.02,0.01,0,nil,broad))
p=assert(spatial:projectMain(0,0))
assert(p.cellCount==25 and math.abs(p.projectedNewDepthM-0.02)<1e-8)
-- A single thin track is not a broad MAIN candidate regardless of depth.
local strip=assert(P.new({unitM=1,logicalCellSizeM=0.2}))
for i=-2,2 do assert(strip:observe("strip"..i,i*0.2,0,0.08,0,nil,thin)) end
p=assert(strip:projectMain(0,0))
assert(math.abs(p.modeledCoverage01-0.2)<1e-8)
assert(math.abs(p.projectedNewDepthM-0.016)<1e-8)
assert(p.researchTargetM==nil and p.broadModeledCoverage01==0)
-- Wide new observation qualifies only incremental growth.
assert(strip:observe("strip0",0,0,0.09,0,nil,broad))
p=assert(strip:projectMain(0,0))
assert(math.abs(p.broadProjectedDepthM-0.0004)<1e-8)
assert(strip:onHistoryRecovered("strip0",0.08,0.01))
assert(strip:projectMain(0,0).broadProjectedDepthM<1e-8)
-- Nonaligned 0.2m cells can straddle MAIN boundaries. A centered cell
-- at x=.5 uses half its area on either side, without depth creation.
local seam=assert(P.new({unitM=1,logicalCellSizeM=0.2}))
-- Logical center .6 spans [.5,.7]; choose 0.25m grid for exact seam.
seam=assert(P.new({unitM=1,logicalCellSizeM=0.25}))
assert(seam:observe("seam",0.5,0,0.04,0,nil,broad))
local left,right=seam:projectMain(0,0),seam:projectMain(1,0)
assert(math.abs(left.projectedNewDepthM-0.00125)<1e-8)
assert(math.abs(right.projectedNewDepthM-0.00125)<1e-8)
-- Actual worked polygon clears virtual cell and projected support too.
assert(seam:onWorkedArea({xs=-1,zs=-1,ux=3,uz=0,vx=0,vz=2})==1)
assert(seam:projectMain(0,0).cellCount==0 and seam:projectMain(1,0).cellCount==0)
assert(seam:projectMain(0/0,0)==nil)
print("terrain_absolute_height_planner_harness: OK")


-- Regional sampling consumes only its bounded volatile report queue,
-- not the wheel demand or journal. Broad eligibility is reprojected,
-- not inferred from a single wide sample or stale queue entry.
do
    local p=assert(P.new({unitM=1,logicalCellSizeM=0.2}))
    local wide={available=true,supportWidthM=2,footprintLengthM=2,
        dirX=1,dirZ=0,pathContinuity=true}
    for ix=-2,2 do for iz=-2,2 do
        assert(p:observe("r"..ix..":"..iz,ix*0.2,iz*0.2,0.02,0,nil,wide))
    end end
    local journal={unitM=1,observations={["0:0"]={owned=true}},
        pendingByVertex={},recoveryFences={["1:1"]={}},
        recoveryProofs={},pendingCount=0,quarantined=true}
    local before=p.sourceCount
    local r=p:regionalReport(journal,{passStarted=2,passCompleted=1,passActive=1})
    assert(r.checked==9 and r.broad==1 and r.quantumUnknown==1)
    assert(r.quantumReady==0 and r.authorizesMainWrite==false)
    assert(r.haloObserved==1 and r.haloFenced==1 and r.journalState=="QUARANTINED")
    assert(r.passCompleted==1 and r.passActive==1 and p.sourceCount==before)
    assert(p:regionalReport(journal).state=="NO_NEW_REGION_SAMPLE")
    assert(p:projectMain(0,0).researchTargetM>0.019)
    -- A queued region may be cleared by real work before the report.
    assert(p:observe("extra",0,0,0.025,0,nil,wide))
    assert(p:onWorkedArea({xs=-2,zs=-2,ux=4,uz=0,vx=0,vz=4})==26)
    r=p:regionalReport(journal)
    assert(r.empty==9 and r.broad==0 and r.workedAreas==1)
    -- Capacity is explicit, and fine-only growth cannot evict all broad.
    local b=assert(P.new({unitM=1}))
    for i=1,12 do b:noteRegion(i*3,0,true) end
    b:noteRegion(100,0,false)
    assert(#b.regionalQueue==12 and b.regionalDropped==1)
    assert(b:regionalReport(nil).region=="4:1")
    assert(b:regionalSummary(nil):find("authority=false",1,true))
end

-- Runtime continuous footprint: a short 0.30m contact of a 0.85m
-- wide tire sweeps the 1m cell. Full subtiles only, MAX across sources.
do
    local p=assert(P.new({unitM=1,logicalCellSizeM=0.2}))
    local wide={available=true,supportWidthM=0.85,footprintLengthM=0.30,
        dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
    local narrow={available=true,supportWidthM=0.35,footprintLengthM=0.30,
        dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
    for i=-2,2 do
        local x=i*0.2
        assert(p:observe("s"..i,x,0,0.02,0,nil,wide))
    end
    local a=assert(p:projectMain(0,0))
    assert(a.sweptCoverage01>=0.75 and a.sweptCoverage01<=0.85)
    assert(a.researchTargetM>=0.015 and a.researchTargetM<=0.02)
    assert(a.authorizesMainWrite==false and p.stats.maxMainCellCoverage01<0.3)
    local n=p.sweepTileCount
    assert(p:observe("s0",0,0,0.02,0,nil,wide).addedM==0 and p.sweepTileCount==n)
    assert(p:observe("alias",0,0,0.02,0,nil,wide))
    assert(math.abs(p:projectMain(0,0).researchTargetM-a.researchTargetM)<1e-9)
    local thin=assert(P.new({unitM=1}))
    for i=-2,2 do
        assert(thin:observe("n"..i,i*0.2,0,0.08,0,nil,narrow))
    end
    local before=assert(thin:projectMain(0,0))
    assert(before.sweptCoverage01>0 and before.sweptCoverage01<=0.35 and not before.researchTargetM)
    -- Repeated stationary or same-line damage cannot widen actual coverage.
    for i=-2,2 do
        assert(thin:observe("alias-n"..i,i*0.2,0,0.08,0,nil,narrow))
    end
    assert(thin:projectMain(0,0).sweptCoverage01==before.sweptCoverage01)
    for i=-2,2 do
        assert(thin:observe("n"..i,i*0.2,0,0.081,0,nil,wide))
    end
    local after=assert(thin:projectMain(0,0))
    assert(after.researchTargetM and after.sweptCoverage01>=0.75)
    assert(after.sweptProjectedDepthM<=before.sweptProjectedDepthM+0.001+1e-9)
    -- Adjacent genuine narrow passes, not aliases or extra depth, can
    -- collectively cover MAIN support without inflating any tire width.
    local adjacent=assert(P.new({unitM=1}))
    for row,z in ipairs({-0.35,0,0.35}) do
        for i=-2,2 do
            assert(adjacent:observe("adj:"..row..":"..i,i*0.2,z,0.02,0,nil,narrow))
        end
    end
    local union=assert(adjacent:projectMain(0,0))
    assert(union.sweptCoverage01>=0.75 and union.sweptCoverage01<=1)
    assert(union.researchTargetM>=0.015 and union.researchTargetM<=0.02)
    local stationary=assert(P.new({unitM=1}))
    local still={available=true,supportWidthM=0.35,footprintLengthM=0.30,
        dirX=1,dirZ=0,pathContinuity=false,sweptContacts=true}
    assert(stationary:observe("spin",0,0,0.08,0,nil,still))
    assert(stationary.sweepTileCount==0 and not stationary:projectMain(0,0).researchTargetM)
    local unknown=assert(P.new({unitM=1}))
    wide.pathContinuity=false
    assert(unknown:observe("jump",0,0,0.08,0,nil,wide))
    assert(unknown.sweepTileCount==0 and not unknown:projectMain(0,0).researchTargetM)
    wide.pathContinuity=true
    assert(p:onWorkedArea({xs=-1,zs=-1,ux=2,uz=0,vx=0,vz=2})==6)
    assert(p.sweepTileCount==0 and not p:projectMain(0,0).researchTargetM)
    -- At 0.25m the logical center .5 straddles the native seam.
    -- At .20m, .49 and .51 belong to DIFFERENT logical history cells.
    local seam=assert(P.new({unitM=1,logicalCellSizeM=0.25}))
    assert(seam:observe("same",0.49,0,0.01,0,nil,wide))
    assert(seam:observe("same",0.51,0,0.02,0,nil,wide))
    assert(seam:onHistoryRecovered("same",0.01,0.01))
    assert(seam.sweepTileCount==0)
    local cap=assert(P.new({unitM=1,maxSweepTiles=2}))
    assert(cap:observe("cap",0,0,0.02,0,nil,wide))
    assert(cap.sweepTileCount==2 and cap.stats.sweepTileCapacity>0)
    assert(not cap:projectMain(0,0).researchTargetM)
end
print("runtime swept contact coverage: OK")

-- Refined raster must recover actual lost boundary area, not widen tires.
do
    local function project(divisions,x0,z0,width)
        local p=assert(P.new({unitM=1,sweepDivisions=divisions}))
        local e={available=true,supportWidthM=width,footprintLengthM=0.30,
            dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
        for i=-2,2 do assert(p:observe("r"..i,x0+i*0.2,z0+0.025,0.02,0,nil,e)) end
        return p,assert(p:projectMain(x0,z0))
    end
    for _,origin in ipairs({0,-12,25}) do
        local coarse,c=project(10,origin,origin,0.79)
        local refined,a=project(20,origin,origin,0.79)
        assert(math.abs(c.sweptCoverage01-0.70)<1e-9 and not c.researchTargetM)
        assert(math.abs(a.sweptCoverage01-0.75)<1e-9 and a.researchTargetM)
        assert(a.sweptCoverage01<=0.79 and a.sweptProjectedDepthM<=0.79*0.02+1e-9)
        local _,thin=project(20,origin,origin,0.35)
        assert(thin.sweptCoverage01<=0.35+1e-9 and not thin.researchTargetM)
        refined:onWorkedArea({xs=origin-1,zs=origin-1,ux=2,uz=0,vx=0,vz=2})
        assert(refined.sweepTileCount==0 and not refined:projectMain(origin,origin).researchTargetM)
    end
    assert(not P.new({unitM=1,sweepDivisions=40}))
end
print("refined conservative raster: boundary area without widening: OK")

-- Refinement finds a 5cm fringe in the neighboring region, but the
-- actual source region stays first, with the fringe still represented.
do
    local p=assert(P.new({unitM=1,sweepDivisions=20}))
    local e={available=true,supportWidthM=0.85,footprintLengthM=0.30,
        dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
    assert(p:observe("edge",-0.4,0,0.03,0,nil,e))
    assert(p.regionalQueue[1].key=="1:1")
    assert(p.regionalSeen["-2:1"])
    assert(p:projectMain(-1,0).sweptCoverage01>0)
end
print("source region precedes newly resolved fringe: OK")

-- Independent flat reference for indexed raster. No dependence on bucket
-- internals for expected MAX/coverage. Includes opposite directions,
-- negative coordinates, different growth, aliases, partial work and clear.
do
    local G=RealismExtensionsTerrainMainFootprintGate
    for _,d in ipairs({10,20}) do
        local p=assert(P.new({unitM=1,sweepDivisions=d}))
        local flat={}
        local total=0
        local function add(id,x,z,w,l,dx,dz,target)
            local e={available=true,supportWidthM=w,footprintLengthM=l,
                dirX=dx,dirZ=dz,pathContinuity=true,sweptContacts=true}
            local before=flat[id] and flat[id].target or 0
            local row=flat[id] or {tiles={},target=0}
            flat[id]=row;row.target=target
            assert(p:observe(id,x,z,target,0,nil,e))
            if target>before+1e-7 then
                for _,tile in ipairs(assert(G.coveredTiles({unitM=1,divisions=d,x=x,z=z,
                    available=true,supportWidthM=w,footprintLengthM=l,
                    dirX=dx,dirZ=dz,pathContinuity=true}))) do
                    if not row.tiles[tile.key] then total=total+1 end
                    local old=row.tiles[tile.key]
                    row.tiles[tile.key]={ix=tile.ix,iz=tile.iz,depth=(old and old.depth or 0)+target-before}
                end
            end
        end
        local function check()
            assert(p.sweepTileCount==total)
            local naiveInspected,indexedInspected=0,0
            for ix=-2,2 do for iz=-2,2 do
                local slots={}
                for _,row in pairs(flat) do
                    for _,tile in pairs(row.tiles) do
                        naiveInspected=naiveInspected+1
                        if math.floor(tile.ix/d)==ix and math.floor(tile.iz/d)==iz then
                            local k=(tile.ix-ix*d)*d+(tile.iz-iz*d)
                            slots[k]=math.max(slots[k] or 0,tile.depth)
                        end
                    end
                end
                local count,sum=0,0
                for k=0,d*d-1 do if slots[k] then count=count+1;sum=sum+slots[k] end end
                local a=assert(p:projectMain(ix,iz))
                indexedInspected=indexedInspected+a.inspectedSweepTiles
                assert(a.sweptTiles==count and math.abs(a.sweptProjectedDepthM-sum/(d*d))<1e-10)
            end end
            assert(indexedInspected<naiveInspected/4)
            print(string.format("raster index d=%d naive=%d actual=%d",d,naiveInspected,indexedInspected))
        end
        add("a",-0.4,-0.4,0.79,0.6,1,1,0.02)
        add("a",-0.4,-0.4,0.85,0.6,-1,-1,0.025)
        add("alias",-0.4,-0.4,0.79,0.6,1,1,0.03)
        add("b",0.4,0.4,0.8,0.6,1,0,0.015)
        add("c",1.4,0.4,0.8,0.6,1,0,0.02)
        check()
        -- Actual work invalidates the same tile bbox even if source center
        -- is not in the worked polygon. No source centers are inside here.
        local minX,maxX,minZ,maxZ=-0.9,-0.6,-0.9,0.3
        assert(p:onWorkedArea({xs=minX,zs=minZ,ux=maxX-minX,uz=0,vx=0,vz=maxZ-minZ})==0)
        for _,row in pairs(flat) do for k,tile in pairs(row.tiles) do
            local size=1/d
            local x,z=tile.ix*size-0.5,tile.iz*size-0.5
            if x<=maxX and x+size>=minX and z<=maxZ and z+size>=minZ then
                row.tiles[k]=nil;total=total-1
            end
        end end
        check()
        assert(p:onHistoryRecovered("alias",0.01,0.02))
        for _ in pairs(flat.alias.tiles) do total=total-1 end
        flat.alias.tiles={}
        check()
        assert(p:onWorkedArea({xs=-3,zs=-3,ux=6,uz=0,vx=0,vz=6})==4)
        assert(p.sweepTileCount==0 and p.sourceCount==0)
        assert(not p:projectMain(0,0).researchTargetM)
    end
end
print("indexed raster equivalence, partial invalidation and bounded projection: OK")

-- Completed fence epochs: invalidate source history AND neighboring
-- fringe contributions, retain journal fences, require fresh baseline.
dofile("scripts/terrain/TerrainGeometryJournal.lua")
do
    local J=RealismExtensionsTerrainGeometryJournal
    local p=assert(RealismExtensionsTerrainAbsoluteHeightPlanner.new({unitM=1}))
    local j=J.new(42,{unitM=1,sample=function()return 100 end})
    j.paidPairVerified=true
    local q=255/65535
    local e={available=true,supportWidthM=0.85,footprintLengthM=0.30,
        dirX=1,dirZ=0,pathContinuity=true,sweptContacts=true}
    local fence={x=0,z=0,originalY=100,observedHeightM=100,completed=true,
        trusted=true,accounted=true,paidQuantumM=q,paidRemainingM=0,paidLastRaiseM=q}
    j.recoveryFences["0:0"]=fence;j.recoveryFenceCount=1
    for i=-3,3 do assert(p:observe("old"..i,i*0.2,0,0.03,0,nil,e)) end
    assert(p:observe("remote",50,50,0.03,0,nil,e))
    assert(p:projectMain(0,0).researchTargetM>2*q)
    assert(p:prepareCompletedEpoch(j,1,1)==1)
    assert(p:projectMain(0,0).researchTargetM==nil and p.sources.remote and p.sourceCount==1)
    assert(j.recoveryFences["0:0"]==fence and J.validPaidCompleted(fence))
    local h,baseline=p:getModelHistory("old0",0,0,{rutDepthM=0.09,deformationExposure=55,passCount=99})
    assert(h.rutDepthM==0 and h.deformationExposure==0 and h.passCount==0 and baseline==0)
    for i=-3,3 do
        local x=i*0.2
        local a=assert(p:observe("old"..i,x,0,0.02,0.09,{rutDepthM=0.02,deformationExposure=1},e))
        assert(a.state=="POST_COMPLETION_BASELINE" and a.addedM==0)
        assert(p:observe("old"..i,x,0,0.02,0,nil,e).addedM==0)
    end
    assert(p:projectMain(0,0).researchTargetM==nil)
    assert(p:prepareCompletedEpoch(j,1,1)==0) -- idempotent discovery
    for i=-3,3 do assert(p:observe("old"..i,i*0.2,0,0.04,0,nil,e)) end
    local r=assert(p:completedEpochReport(j,1,1,q))
    assert(r.references==1 and r.ready==1 and r.peakM>=2*q and not r.authorizesMainWrite)
    assert(j.recoveryFences["0:0"]==fence and j.observationCount==0)
    assert(p:observe("stationary",0,0,0.09,0,nil,{available=true,sweptContacts=true,pathContinuity=false})==nil)
    -- Foreign change invalidates readiness, without deleting the fence.
    fence.trusted=false
    assert(not p:completedEpochReport(j,1,1,q))
    fence.trusted=true
    -- A new fence identity (next physical recovery) resets all old credit.
    local nextFence={}
    for k,v in pairs(fence) do nextFence[k]=v end
    j.recoveryFences["0:0"]=nextFence
    assert(p:prepareCompletedEpoch(j,1,1)==1)
    assert(p:projectMain(0,0).researchTargetM==nil and p.completedEpochCount==1)
    assert(p.sources.remote and j.recoveryFences["0:0"]==nextFence)
end
print("completed MAIN epoch reset, fresh raster-only growth and preserved fences: OK")
