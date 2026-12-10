-- Deterministic calibration matrix using actual footprint, surface,
-- bearing/yield and response modules. No native IO or external mod mocks
-- except terrain classification and input wheel state.
dofile("scripts/terrain/FootprintModel.lua")
dofile("scripts/terrain/SurfaceResponse.lua")
dofile("scripts/terrain/TerrainPlasticYield.lua")
dofile("scripts/terrain/TerrainResponseModel.lua")
local F,S,M=RealismExtensionsFootprintModel,RealismExtensionsTerrainSurfaceResponse,RealismExtensionsTerrainResponseModel
local function copy(t)local c={} for k,v in pairs(t) do c[k]=v end return c end
local base={grounded=true,structuralRadiusM=0.75,supportWidthM=0.85,wheelLoadN=45000,
    wheelLoadMeasured=true,tirePressureBar=1.2,physicalGroundWetness=0.95,
    groundMudPotential=0.8,sinkDepthM=0.04,longitudinalSlip=0.35,lateralSlip=0.01,
    soilContact=true,groundProfileName="CULTIVATED",speedKph=6,wheelSurfaceSpeedMps=2.25}
g_currentMission={terrainRootNode=999}
local layer="ASPHALT"
getTerrainNumOfLayers=function()return 1 end
getTerrainLayerName=function()return layer end
getTerrainLayerAtWorldPos=function()return 1 end
local function run(name,over,dist,dt,rate)
    local c=copy(base);for k,v in pairs(over or {}) do c[k]=v end
    S.clear()
    local p=S.resolve(c,0,0)
    local f=assert(F.compute(c))
    assert(f.available)
    if not p.available or p.deformability01<=0 then
        print(string.format("CAL %s blocked surface=%s",name,p.category))
        return {rutDepthM=0,plasticYield01=0,blocked=true},f,p
    end
    local o={surfaceCategory=p.category,plasticYieldEnabled=true,
        surfaceDeformability01=rate or p.deformability01,
        absoluteMaxStaticRutDepthM=p.maxStaticRutDepthM,absoluteMaxSlipRutDepthM=p.maxSlipRutDepthM}
    local remaining=dist or 1
    local h,r
    local speed=c.speedKph/3.6
    c.wheelSurfaceSpeedMps=speed*(1+math.abs(c.longitudinalSlip))
    while remaining>1e-9 do
        local d=math.min(remaining,speed*(dt or 100)/1000)
        r=M.compute(c,f,h,1000*d/speed,o);assert(r.available)
        assert(r.rutDepthM>=0 and r.rutDepthM<=p.maxSlipRutDepthM+1e-9)
        h=r.nextHistory;remaining=remaining-d
    end
    print(string.format("CAL %s surface=%s pressure=%.0f length=%.3f yield=%.4f rut_mm=%.4f",name,p.category,f.groundPressurePa,f.footprintLengthM,r.plasticYield01,r.rutDepthM*1000))
    return r,f,p
end
local dry=run("dry",{physicalGroundWetness=0.25,sinkDepthM=0.0})
local damp=run("damp",{physicalGroundWetness=0.75,sinkDepthM=0.0})
local wet=run("wet",{})
local saturated=run("saturated",{physicalGroundWetness=1})
local frozen=run("frozen",{hardFrozen=true})
assert(dry.rutDepthM==0 and frozen.rutDepthM==0)
assert(wet.rutDepthM>damp.rutDepthM and damp.rutDepthM>=dry.rutDepthM and saturated.rutDepthM>=wet.rutDepthM)
local low,lf=run("pressure_low",{tirePressureBar=0.8})
local high,hf=run("pressure_high",{tirePressureBar=2.0})
assert(hf.groundPressurePa>lf.groundPressurePa and high.rutDepthM>low.rutDepthM)
local _,lightF=run("load_light",{wheelLoadN=25000})
local _,heavyF=run("load_heavy",{wheelLoadN=250000})
assert(heavyF.geometryLimited and heavyF.groundPressurePa>lightF.groundPressurePa)
local roll=run("rolling",{longitudinalSlip=0.02,sinkDepthM=0})
local slip=run("slipping",{longitudinalSlip=0.8,sinkDepthM=0})
assert(slip.rutDepthM>roll.rutDepthM)
local slow=run("slow",{speedKph=2,sinkDepthM=0},2,250)
local fast=run("fast",{speedKph=12,sinkDepthM=0},2,50)
assert(math.abs(slow.rutDepthM-fast.rutDepthM)<1e-8)
local firm=run("firm",{groundProfileName="ROLLED"})
assert(firm.rutDepthM<wet.rutDepthM)
local reduced=run("rate_half",{},1,100,0.5)
assert(reduced.rutDepthM<wet.rutDepthM)
assert(run("asphalt",{soilContact=false}).blocked)
layer="GRAVEL"
assert(run("gravel_dry",{soilContact=false,physicalGroundWetness=0.3}).blocked)
local gravel=run("gravel_wet",{soilContact=false,physicalGroundWetness=1,longitudinalSlip=0.8,tirePressureBar=2.0})
layer="DIRT"
assert(run("dirt_dry",{soilContact=false,physicalGroundWetness=0.3}).blocked)
local dirt=run("dirt_wet",{soilContact=false,physicalGroundWetness=1,longitudinalSlip=0.8,tirePressureBar=2.0})
assert(gravel.rutDepthM<=dirt.rutDepthM and dirt.rutDepthM<wet.rutDepthM)
-- Existing 8cm is preserved despite dry/frozen capacity collapse.
local c=copy(base);c.hardFrozen=true
local f=F.compute(c)
local opt={plasticYieldEnabled=true,surfaceCategory="FIELD_SOFT",surfaceDeformability01=1,
    absoluteMaxStaticRutDepthM=0.08,absoluteMaxSlipRutDepthM=0.18}
local old={rutDepthM=0.08,deformationExposure=3,longitudinalShearDistanceM=0.1}
local a=M.compute(c,f,old,100,opt)
assert(a.rutDepthM==old.rutDepthM and a.rutDepthDeltaM==0)
c.hardFrozen=false;c.speedKph=0;c.wheelSurfaceSpeedMps=0
local noMotion=M.compute(c,f,{rutDepthM=0.001,deformationExposure=3},100,opt)
assert(noMotion.rutDepthM==0.001 and noMotion.rutDepthDeltaM==0)
c.wheelSurfaceSpeedMps=4;c.longitudinalSlip=0.8
assert(M.compute(c,f,nil,100,opt).rutDepthM>0)
-- Width is actual support; model rutWidth is not MAIN raster geometry.
local _,narrow=run("narrow",{supportWidthM=0.35})
local _,wide=run("wide",{supportWidthM=0.95})
assert(narrow.supportWidthM==0.35 and wide.supportWidthM==0.95)
print("terrain calibration matrix: OK")
