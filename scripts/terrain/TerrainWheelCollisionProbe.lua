-- Read-only GIANTS wheel-physics contact diagnostics for the terrain trial.
-- This module reads a wheel contact and the separate MAIN terrain height API.
-- It does NOT query a 0.125m deformation cell, write geometry, claim physics
-- ownership, or prove that a contact-height residual causes a visual clip.
RealismExtensionsTerrainWheelCollisionProbe =
    RealismExtensionsTerrainWheelCollisionProbe or {}
local Probe=RealismExtensionsTerrainWheelCollisionProbe
Probe.VERSION=7

local function finite(x)
    return type(x)=="number" and x==x
        and x~=math.huge and x~=-math.huge
end
local function position(t,x,y,z)
    if finite(x) and finite(y) and finite(z) then
        return {x=x,y=y,z=z}
    end
    return nil
end
local function distance(a,b)
    if a==nil or b==nil then return math.huge end
    local dx,dy,dz=a.x-b.x,a.y-b.y,a.z-b.z
    return math.sqrt(dx*dx+dy*dy+dz*dz)
end
local function planar(a,x,z)
    if a==nil or not finite(x) or not finite(z) then
        return math.huge
    end
    return math.sqrt((a.x-x)^2+(a.z-z)^2)
end

-- GIANTS documents the 4-component contact-point tuple but does not state
-- in that API description whether its coordinates are local or world.
-- Compute both interpretations and accept one only when proximity to the
-- actual wheel representation ('wheel.repr') discriminates them. Wheel.node
-- is a physics PARENT COMPONENT and may be many meters away from the tire.
-- Ambiguity is not evidence. 'repr' is a spatial approximation, not a
-- certified native contact collider center.
function Probe.resolvePointFrame(node,raw,options)
    options=options or {}
    local maxDist=tonumber(options.maxWheelContactDistanceM) or 3.0
    if not finite(maxDist) or maxDist<0.25 or maxDist>10 then
        return nil,"INVALID_FRAME_DISTANCE"
    end
    if type(node)~="number" or node==0 or type(raw)~="table"
        or not (finite(raw.x) and finite(raw.y) and finite(raw.z))
        or type(getWorldTranslation)~="function"
        or type(localToWorld)~="function" then
        return nil,"FRAME_TRANSFORMS_UNAVAILABLE"
    end
    -- Never substitute component-root coordinates for a missing wheel
    -- reference: on tractors/harvesters with long components a 3m
    -- contact envelope around the root rejects physically valid wheels.
    local repr=options.wheelCenterNode
    if type(repr)~="number" or repr==0 then
        return nil,"WHEEL_REPR_UNAVAILABLE"
    end
    local o,nx,ny,nz=pcall(getWorldTranslation,repr)
    if not o then return nil,"WHEEL_REPR_POSITION_UNAVAILABLE" end
    local origin=position(nil,nx,ny,nz)
    if origin==nil then return nil,"WHEEL_REPR_POSITION_UNAVAILABLE" end
    local ok,lx,ly,lz=pcall(localToWorld,node,raw.x,raw.y,raw.z)
    if not ok then return nil,"LOCAL_TRANSFORM_UNAVAILABLE" end
    local fromLocal=position(nil,lx,ly,lz)
    if fromLocal==nil then return nil,"LOCAL_TRANSFORM_UNAVAILABLE" end
    local rawWorld={x=raw.x,y=raw.y,z=raw.z}
    local dw=distance(rawWorld,origin)
    local dl=distance(fromLocal,origin)
    local worldClose=dw<=maxDist
    local localClose=dl<=maxDist
    if worldClose==localClose then
        return nil,worldClose and "FRAME_AMBIGUOUS" or "CONTACT_OUTSIDE_WHEEL_ENVELOPE"
    end
    return {
        frame=worldClose and "WORLD_INFERRED" or "LOCAL_INFERRED",
        contact=worldClose and rawWorld or fromLocal,
        wheelOrigin=origin,worldDistanceM=dw,localDistanceM=dl,
        -- Spatial proximity is an inference, not official frame metadata.
        frameVerifiedByEngine=false
    },nil
end

function Probe.sampleWheel(vehicle,wheel,terrainId,options)
    if type(vehicle)~="table" or vehicle.isServer~=true
        or vehicle.isAddedToPhysics~=true then
        return nil,"SERVER_PHYSICS_REQUIRED"
    end
    local p=type(wheel)=="table" and wheel.physics or nil
    if type(p)~="table" or type(wheel.node)~="number"
        or wheel.node==0 or type(p.wheelShape)~="number"
        or p.wheelShape==0 or type(terrainId)~="number"
        or terrainId==0 then
        return nil,"WHEEL_OR_TERRAIN_SHAPE_UNAVAILABLE"
    end
    if type(getWheelShapeContactPoint)~="function"
        or type(getWheelShapeContactObject)~="function"
        or type(getTerrainHeightAtWorldPos)~="function" then
        return nil,"NATIVE_CONTACT_API_UNAVAILABLE"
    end
    local hit,x,y,z,skin=pcall(getWheelShapeContactPoint,
        wheel.node,p.wheelShape)
    if not hit then return nil,"NATIVE_CONTACT_QUERY_FAILED" end
    if x==nil then
        return {state="NO_CONTACT",terrainContact=false,
            physicsScale=p.displacementScale},nil
    end
    if not (finite(x) and finite(y) and finite(z)) then
        return nil,"NONFINITE_CONTACT_POINT"
    end
    local ok,obj,sub=pcall(getWheelShapeContactObject,
        wheel.node,p.wheelShape)
    if not ok or obj==nil then
        return nil,"CONTACT_OBJECT_UNAVAILABLE"
    end
    if obj~=terrainId then
        return {state="NON_TERRAIN_CONTACT",terrainContact=false,
            contactObject=obj,contactSubShape=sub,
            physicsScale=p.displacementScale},nil
    end
    local resolved,why=Probe.resolvePointFrame(wheel.node,
        {x=x,y=y,z=z},{
            wheelCenterNode=wheel.repr,
            maxWheelContactDistanceM=options~=nil
                and options.maxWheelContactDistanceM or nil
        })
    if resolved==nil then
        return {state="CONTACT_FRAME_UNVERIFIED",
            reason=why,terrainContact=true,
            rawPoint={x=x,y=y,z=z},
            contactSubShape=sub,skinWidthM=finite(skin) and skin or nil,
            physicsScale=p.displacementScale,
            provesFineSurfaceHeight=false},nil
    end
    local w=resolved.contact
    local h,yMain=pcall(getTerrainHeightAtWorldPos,
        terrainId,w.x,0,w.z)
    if not h or not finite(yMain) then
        return nil,"MAIN_HEIGHT_READBACK_UNAVAILABLE"
    end
    return {
        state="TERRAIN_CONTACT_OBSERVED",
        terrainContact=true,contact=w,
        mainHeightM=yMain,
        -- A contact point may lie within a collision skin width and may
        -- respond to wheel displacement/soil sink, not only the MAIN grid.
        -- DO NOT call this a direct measurement of fine-cell deformation.
        contactMinusMainM=w.y-yMain,
        physicsScale=p.displacementScale,
        subShapeIndex=sub,
        skinWidthM=finite(skin) and skin or nil,
        frame=resolved.frame,
        frameVerifiedByEngine=false,
        provesFineSurfaceHeight=false,
        provesCollisionAgreement=false,
        authorizesTerrainWrite=false
    },nil
end

-- Explicit diagnostic only, scanning a bounded number of loaded vehicle
-- wheels near a previously marked region. No automatic per-frame work.
function Probe.scanMark(mission,markX,markZ,options)
    options=options or {}
    if g_server==nil or type(mission)~="table"
        or not finite(markX) or not finite(markZ) then
        return nil,"SERVER_MARK_UNAVAILABLE"
    end
    local terrainId=mission.terrainRootNode
    if type(terrainId)~="number" or terrainId==0 then
        return nil,"TERRAIN_NODE_UNAVAILABLE"
    end
    -- GIANTS FS25 keeps loaded vehicles in VehicleSystem.vehicles, not
    -- mission.vehicles. The old lookup was dead on the live Sao Carlos
    -- session (2026-11-03: MISSION_VEHICLE_LIST_UNAVAILABLE).
    -- Prefer the native FS25 owner; legacy fallback is for compatible
    -- tests/hosts and may not exist in production.
    local system=mission.vehicleSystem
    local vehicles=type(system)=="table" and system.vehicles or nil
    local source="VEHICLE_SYSTEM"
    if type(vehicles)~="table" then
        vehicles=mission.vehicles
        source="LEGACY_MISSION"
    end
    if type(vehicles)~="table" then
        return nil,"VEHICLE_SYSTEM_LIST_UNAVAILABLE"
    end
    local radius=tonumber(options.radiusM) or 3
    if not finite(radius) or radius<0.2 or radius>10 then
        return nil,"INVALID_CONTACT_SCAN_RADIUS"
    end
    local results={}
    local examined=0
    local visited=0
    local rejected=0
    local states={NO_CONTACT=0,NON_TERRAIN_CONTACT=0,
        TERRAIN_CONTACT_OBSERVED=0,CONTACT_FRAME_UNVERIFIED=0,
        TERRAIN_CONTACT_OUTSIDE_MARK=0,ERROR=0}
    local errors={}
    local closestReprM=nil
    local closestContactM=nil
    local maxWheels=math.floor(tonumber(options.maxWheels) or 512)
    maxWheels=math.max(1,math.min(2048,maxWheels))
    local maxVehicles=math.floor(tonumber(options.maxVehicles) or 256)
    maxVehicles=math.max(1,math.min(1024,maxVehicles))
    for _,vehicle in pairs(vehicles) do
        visited=visited+1
        if visited>maxVehicles then break end
        if type(vehicle)=="table" and vehicle.isServer==true
            and vehicle.isAddedToPhysics==true then
            local list=vehicle.spec_wheels and vehicle.spec_wheels.wheels
            if type(list)=="table" then
                for i,wheel in ipairs(list) do
                    if examined>=maxWheels then break end
                    examined=examined+1
                    -- wheel.repr is closer to the physical tire than
                    -- wheel.node, which is the vehicle COMPONENT root.
                    if type(wheel.repr)=="number" and wheel.repr~=0
                        and type(getWorldTranslation)=="function" then
                        local ok,wx,wy,wz=pcall(getWorldTranslation,wheel.repr)
                        if ok and finite(wx) and finite(wy) and finite(wz) then
                            local d=math.sqrt((wx-markX)^2+(wz-markZ)^2)
                            closestReprM=closestReprM==nil and d
                                or math.min(closestReprM,d)
                        end
                    end
                    local p,reason=Probe.sampleWheel(vehicle,wheel,terrainId,options)
                    if p~=nil then
                        local state=p.state
                        if states[state]~=nil then
                            states[state]=states[state]+1
                        else
                            states.ERROR=states.ERROR+1
                            errors[tostring(state)]=(errors[tostring(state)] or 0)+1
                        end
                        if p.contact~=nil then
                            local d=planar(p.contact,markX,markZ)
                            closestContactM=closestContactM==nil and d
                                or math.min(closestContactM,d)
                            if d<=radius then
                                p.distanceToMarkM=d
                                p.wheelIndex=i
                                results[#results+1]=p
                            else
                                states.TERRAIN_CONTACT_OUTSIDE_MARK=
                                    states.TERRAIN_CONTACT_OUTSIDE_MARK+1
                            end
                        elseif state=="CONTACT_FRAME_UNVERIFIED" then
                            rejected=rejected+1
                            local why=tostring(p.reason or "UNKNOWN_FRAME")
                            errors[why]=(errors[why] or 0)+1
                        end
                    else
                        rejected=rejected+1
                        states.ERROR=states.ERROR+1
                        local why=tostring(reason or "UNKNOWN_SAMPLE_FAILURE")
                        errors[why]=(errors[why] or 0)+1
                    end
                end
            end
        end
        if examined>=maxWheels then break end
    end
    table.sort(results,function(a,b)
        return a.distanceToMarkM<b.distanceToMarkM
    end)
    return {
        state="READ_ONLY",vehicleSource=source,results=results,
        scannedWheels=examined,scannedVehicles=visited,
        unclassified=rejected,states=states,errorReasons=errors,
        nearestWheelReprM=closestReprM,
        nearestTerrainContactM=closestContactM,
        radiusM=radius,
        truncated=examined>=maxWheels or visited>maxVehicles,
        provesFineSurfaceHeight=false,
        authorizesTerrainWrite=false
    },nil
end

function Probe.consoleAtMarkedArea()
    local gp=RealismExtensionsTerrainGeometryProbe
    local p=gp~=nil and gp.position or nil
    if p==nil then return false,"MARK_AREA_FIRST" end
    local report,why=Probe.scanMark(g_currentMission,p.x,p.z)
    if report==nil then return false,why end
    local counts=report.states or {}
    local lines={string.format(
        "RE CollisionProbe | READ ONLY | source=%s nearMark=%d scannedWheels=%d noContact=%d nonTerrain=%d terrainTotal=%d terrainOutsideMark=%d frameUnknown=%d errors=%d unclassified=%d nearestWheelReprM=%s nearestTerrainContactM=%s radiusM=%.1f truncated=%s. Contact point coordinate frame inferred (NOT engine-certified); MAIN height != fine 0.125m restitution.",
        tostring(report.vehicleSource),#report.results,report.scannedWheels,
        counts.NO_CONTACT or 0,counts.NON_TERRAIN_CONTACT or 0,
        counts.TERRAIN_CONTACT_OBSERVED or 0,
        counts.TERRAIN_CONTACT_OUTSIDE_MARK or 0,
        counts.CONTACT_FRAME_UNVERIFIED or 0,counts.ERROR or 0,
        report.unclassified,
        report.nearestWheelReprM~=nil
            and string.format("%.2f",report.nearestWheelReprM) or "UNAVAILABLE",
        report.nearestTerrainContactM~=nil
            and string.format("%.2f",report.nearestTerrainContactM) or "UNAVAILABLE",
        report.radiusM,tostring(report.truncated))}
    local hints={}
    for reason,count in pairs(report.errorReasons or {}) do
        hints[#hints+1]=reason.."="..tostring(count)
    end
    table.sort(hints)
    if #hints>0 then
        lines[#lines+1]="RE CollisionProbe | skippedReasons=["
            ..table.concat(hints,",").."] (NO terrain write)"
    end
    if #report.results==0 then
        lines[#lines+1]="RE CollisionProbe | No classified terrain-wheel contact near mark. Check nearestWheelReprM and terrainOutsideMark before interpreting clipping; no negative collision conclusion."
    end
    for i=1,math.min(4,#report.results) do
        local s=report.results[i]
        lines[#lines+1]=string.format(
            "RE CollisionProbe | wheel#%d distance=%.3fm world=(%.3f,%.4f,%.3f) frame=%s contactMinusMAIN=%+.5fm mainY=%.4fm skin=%s nativeScale=%s subShape=%s. Difference is NOT proof of clipping or fine-mesh height.",
            s.wheelIndex,s.distanceToMarkM,
            s.contact.x,s.contact.y,s.contact.z,
            tostring(s.frame),s.contactMinusMainM,
            s.mainHeightM,tostring(s.skinWidthM),
            tostring(s.physicsScale),tostring(s.subShapeIndex))
    end
    for _,line in ipairs(lines) do
        if type(print)=="function" then print(line) end
    end
    return true,table.concat(lines,"\n")
end

-- Independent query path: terrain-filtered synchronous physics raycast.
-- GIANTS FS25 engine LuaDoc raycastClosest (function 516):
-- callback(nodeId,x,y,z,distance,nx,ny,nz,subShapeIndex,shapeId,isLast).
-- The returned collider need not expose the wheel's fine displacement;
-- report only what the physics ray sees, never grant writer authority.
local function rayAt(terrain,x,z,main,mask,trace)
    local y=math.floor(main)+3
    local target={hits=0}
    function target:onHit(node,hx,hy,hz,dist,nx,ny,nz,sub,shape)
        self.hits=self.hits+1
        if self.hits==1 then
            self.hit={node=node,x=hx,y=hy,z=hz,distance=dist,
                nx=nx,ny=ny,nz=nz,sub=sub,shape=shape}
        end
        return true
    end
    local ok,count=pcall(raycastClosest,x,y,z,0,-1,0,6,
        "onHit",target,mask or CollisionFlag.TERRAIN)
    if trace then trace.count=ok and count or nil;trace.hits=target.hits end
    if not ok then return nil,"RAY_QUERY_FAILED" end
    if count~=1 or target.hits~=1 then return nil,"RAY_NOT_SINGLE_HIT" end
    local hit=target.hit
    if not hit or hit.node~=terrain then return nil,"RAY_NOT_TERRAIN_ROOT" end
    if not finite(hit.x) or not finite(hit.y) or not finite(hit.z)
        or not finite(hit.distance) or not finite(hit.ny)
        or math.abs(hit.x-x)>0.0001 or math.abs(hit.z-z)>0.0001
        or hit.distance<0 or hit.distance>6 or hit.ny<=0
        or math.abs((y-hit.y)-hit.distance)>0.0001 then
        return nil,"RAY_GEOMETRY_INVALID"
    end
    return hit
end
-- Lua 5.4 tests and the game runtime expose different bitwise helpers.
-- A shared collision bit would let a MAIN hit pass as a FINE hit.
local function masksOverlap(a,b)
    while a>0 and b>0 do
        if a%2==1 and b%2==1 then return true end
        a,b=math.floor(a/2),math.floor(b/2)
    end
    return false
end
-- The witness and the diagnostic must apply the same mask isolation.
local function fineMaskError(ground,mask)
    if mask==nil then return "MASK_MISSING" end
    if not finite(mask) or mask<=0 or mask%1~=0 then return "MASK_INVALID" end
    if not finite(ground) or ground<=0 or ground%1~=0 then return "MAIN_MASK_UNVERIFIED" end
    if mask==ground then return "MASK_EQUALS_MAIN" end
    if masksOverlap(mask,ground) then return "MASK_OVERLAPS_MAIN" end
end
function Probe.sampleDisplacementRay(terrain,x,z,main)
    if not CollisionFlag or fineMaskError(CollisionFlag.TERRAIN,CollisionFlag.TERRAIN_DISPLACEMENT)
        or not finite(main) or type(raycastClosest)~="function" then return nil,"DISPLACEMENT_RAY_UNAVAILABLE" end
    return rayAt(terrain,x,z,main,CollisionFlag.TERRAIN_DISPLACEMENT)
end
-- Additional read-only probes on the same world coordinate. Their results
-- are text only and must never replace a missing displacement observation.
function Probe.diagnoseRayPair(terrain,x,z,main)
    local flags=CollisionFlag
    local ground=flags and flags.TERRAIN
    local fine=flags and flags.TERRAIN_DISPLACEMENT
    local function value(n)return finite(n) and tostring(n) or "NA" end
    local function report(name,mask)
        local trace={}
        local hit,reason
        if mask==nil then reason="MASK_MISSING"
        elseif not finite(mask) or mask<=0 or mask%1~=0 then reason="MASK_INVALID"
        elseif name=="fine" then reason=fineMaskError(ground,mask) end
        if not reason and type(raycastClosest)~="function" then reason="API_MISSING" end
        if not reason then
            hit,reason=rayAt(terrain,x,z,main,mask,trace)
            if reason=="RAY_NOT_SINGLE_HIT" then
                if trace.count==nil then
                    reason=trace.hits==0 and "NO_RETURN" or "NO_COUNT_WITH_HIT"
                elseif trace.count==0 and trace.hits==0 then reason="NO_HIT" end
            end
        end
        return name.."Mask="..value(mask).." "..name.."Ray="..(reason or "OK")
            .." "..name.."Y="..(hit and string.format("%.7f",hit.y) or "NA")
            .." "..name.."Count="..value(trace.count).." "..name.."Hits="..value(trace.hits)
    end
    local control=report("main",ground)
    return control.." "..report("fine",fine)
end
function Probe.scanMainRay(mission,x,z,unit)
    if g_server==nil or mission~=g_currentMission
        or type(mission)~="table" or not finite(x) or not finite(z)
        or not finite(unit) or unit<=0 or unit>10 then
        return nil,"RAY_CONTEXT_UNAVAILABLE"
    end
    local terrain=mission.terrainRootNode
    if not finite(terrain) or terrain<=0
        or type(raycastClosest)~="function"
        or type(getTerrainHeightAtWorldPos)~="function"
        or type(CollisionFlag)~="table" or not finite(CollisionFlag.TERRAIN)
        or CollisionFlag.TERRAIN<=0 then return nil,"RAY_API_UNAVAILABLE" end
    local ix,iz=math.floor(x/unit+0.5),math.floor(z/unit+0.5)
    local report={x=ix*unit,z=iz*unit,unitM=unit,points={},valid=0,
        maxSpanM=0,authorizesTerrainWrite=false,provesFineSurfaceHeight=false,
        provesWheelCollision=false}
    for dx=-1,1 do for dz=-1,1 do
        local px,pz=(ix+dx)*unit,(iz+dz)*unit
        local p={dx=dx,dz=dz,x=px,z=pz}
        report.points[#report.points+1]=p
        local ok,main=pcall(getTerrainHeightAtWorldPos,terrain,px,0,pz)
        if not ok or not finite(main) then
            p.reason="MAIN_HEIGHT_UNAVAILABLE"
        else
            p.mainY=main
            local low,high,first
            for i=1,3 do
                local hit,why=rayAt(terrain,px,pz,main)
                if not hit then p.reason=why;break end
                if first and (first.sub~=hit.sub or first.shape~=hit.shape) then
                    p.reason="RAY_SHAPE_CHANGED";break
                end
                first=first or hit
                low=low and math.min(low,hit.y) or hit.y
                high=high and math.max(high,hit.y) or hit.y
            end
            local read,after=pcall(getTerrainHeightAtWorldPos,terrain,px,0,pz)
            if not read or after~=main then p.reason="MAIN_CHANGED_DURING_RAYS" end
            if not p.reason then
                p.spanM=high-low
                report.maxSpanM=math.max(report.maxSpanM,p.spanM)
                if p.spanM>0.00005 then p.reason="RAY_REPEAT_UNSTABLE"
                else
                    p.rayY=first.y;p.residualM=first.y-main
                    p.sub=first.sub;p.shape=first.shape
                    report.valid=report.valid+1
                end
            end
        end
    end end
    report.state=report.valid==9 and "OBSERVED" or "INCOMPLETE"
    return report
end
function Probe.consoleMainRay(label,x,z)
    local gp=RealismExtensionsTerrainGeometryProbe
    local rt=RealismExtensionsTerrainRuntime
    local j=rt and rt.geometryJournal
    local mark
    if x~=nil or z~=nil then
        if not finite(x) or not finite(z) then return false,"RAY_EXPLICIT_COORDINATE_INVALID" end
        mark={x=x,z=z}
    else mark=gp and gp.position end
    if not mark or not j or not g_currentMission
        or j.terrain~=g_currentMission.terrainRootNode then
        return false,"RAY_MARK_OR_JOURNAL_UNAVAILABLE"
    end
    local r,why=Probe.scanMainRay(g_currentMission,mark.x,mark.z,j.unitM)
    if not r then return false,why end
    label=tostring(label or "unlabeled"):sub(1,40):gsub("[^%w_%-]","_")
    local lines={string.format(
        "RE MainRay | label=%s state=%s center=(%.12f,%.12f) unit=%.12f valid=%d/9 maxRepeatSpanM=%.12f READ_ONLY NOT_WHEEL_OR_FINE_PROOF",
        label,r.state,r.x,r.z,r.unitM,r.valid,r.maxSpanM)}
    for _,p in ipairs(r.points) do
        if p.reason then
            lines[#lines+1]=string.format("RE MainRay | label=%s offset=%d:%d reason=%s",
                label,p.dx,p.dz,p.reason)
        else
            lines[#lines+1]=string.format(
                "RE MainRay | label=%s offset=%d:%d x=%.12f z=%.12f mainY=%.12f rayY=%.12f rayMinusMainM=%+.12f repeatSpanM=%.12f sub=%s shape=%s",
                label,p.dx,p.dz,p.x,p.z,p.mainY,p.rayY,p.residualM,p.spanM,
                tostring(p.sub),tostring(p.shape))
        end
    end
    for _,line in ipairs(lines) do if type(print)=="function" then print(line) end end
    return r.state=="OBSERVED",table.concat(lines,"\n"),r
end

-- Bounded, read-only temporal experiment. One active fixed 3x3 patch;
-- no timers, background writes, wheel authority or runtime admission.
-- Timestamps are mission update milliseconds since immediate readback,
-- not a measurement of native physics ticks or wall-clock latency.
local LAG_TOL=0.0001
local LAG_LIMIT_MS=60000
local LAG_MAX_SAMPLES=32
local LAG_SCHEDULE={250,500,1000,2000,4000,8000,15000,30000,45000,60000}
local lag
local function lagLog(s)
    local msg="RE MainRayLag | "..s.." READ_ONLY NOT_WHEEL_OR_FINE_PROOF"
    if type(print)=="function" then print(msg) end
    return msg
end
local function finishLag(s,state,reason)
    s.state=state;s.reason=reason
    lagLog(string.format("RESULT state=%s reason=%s stage=%s x=%.12f z=%.12f samples=%d lastMismatchMs=%s firstAgreeMs=%s confirmedMs=%s clock=MISSION_UPDATE authorizesWrite=false",
        state,tostring(reason),s.stage,s.x,s.z,s.samples,tostring(s.lastMismatchMs),
        tostring(s.firstAgreeMs),tostring(s.confirmedMs)))
    return state=="RAY_CONVERGED",state
end
function Probe.resetLag()
    lag=nil
end
function Probe.lagStatus()
    if not lag then return {state="IDLE",authorizesTerrainWrite=false} end
    return {state=lag.state,reason=lag.reason,stage=lag.stage,samples=lag.samples,
        x=lag.x,z=lag.z,lastMismatchMs=lag.lastMismatchMs,firstAgreeMs=lag.firstAgreeMs,
        confirmedMs=lag.confirmedMs,authorizesTerrainWrite=false,
        provesWheelCollision=false,provesFineSurfaceHeight=false}
end
local function lagSample(s,r,elapsed)
    s.samples=s.samples+1
    if not r or r.x~=s.x or r.z~=s.z or r.unitM~=s.unit or #r.points~=9 then
        return finishLag(s,"INCONCLUSIVE","RAY_SAMPLE_UNAVAILABLE")
    end
    local maxResidual,maxMotionError=0,0
    for i,v in ipairs(s.points) do
        local a=r.points[i]
        if not a or a.x~=v.x or a.z~=v.z or not finite(a.mainY) then
            return finishLag(s,"INCONCLUSIVE","MAIN_SAMPLE_UNAVAILABLE")
        end
        if a.mainY~=v.expectedY then return finishLag(s,"INVALIDATED","MAIN_CHANGED") end
        if finite(a.rayY) then
            maxResidual=math.max(maxResidual,math.abs(a.rayY-a.mainY))
            maxMotionError=math.max(maxMotionError,
                math.abs((a.rayY-v.rayBefore)-(v.expectedY-v.beforeY)))
        end
    end
    local valid=r.valid==9 and r.state=="OBSERVED"
    local agrees=valid and maxResidual<=LAG_TOL and maxMotionError<=LAG_TOL
    if agrees then
        if not s.firstAgreeMs then s.firstAgreeMs=elapsed end
        s.streak=s.streak+1
    else
        s.firstAgreeMs=nil;s.streak=0
        if valid then s.lastMismatchMs=elapsed end
    end
    lagLog(string.format("SAMPLE stage=%s n=%d elapsedMs=%.3f valid=%d/9 agrees=%s streak=%d maxResidualM=%s maxMotionErrorM=%s centerMainY=%.12f centerRayY=%s",
        s.stage,s.samples,elapsed,r.valid,tostring(agrees),s.streak,
        valid and string.format("%.12f",maxResidual) or "UNAVAILABLE",
        valid and string.format("%.12f",maxMotionError) or "UNAVAILABLE",
        r.points[5].mainY,tostring(r.points[5].rayY)))
    if agrees and s.streak>=3 and elapsed-s.firstAgreeMs>=100 then
        s.confirmedMs=elapsed
        return finishLag(s,"RAY_CONVERGED","THREE_DISTINCT_UPDATE_SAMPLES")
    end
    if elapsed>=LAG_LIMIT_MS or s.samples>=LAG_MAX_SAMPLES then
        return finishLag(s,"TIMEOUT","NO_STABLE_AGREEMENT_OBSERVED")
    end
    return true,"OBSERVING"
end
function Probe.canStartLag(baseline)
    if not baseline or baseline.state~="OBSERVED" or baseline.valid~=9
        or type(baseline.points)~="table" or #baseline.points~=9 then
        return false,"BASELINE_RAY_INCOMPLETE"
    end
    for _,v in ipairs(baseline.points) do
        if not finite(v.mainY) or not finite(v.rayY)
            or math.abs(v.rayY-v.mainY)>LAG_TOL then
            return false,"BASELINE_RAY_NOT_ALIGNED"
        end
    end
    return true
end
function Probe.startLag(witness,baseline,immediate)
    if lag and lag.state=="OBSERVING" then return false,"LAG_ALREADY_ACTIVE" end
    local m=g_currentMission
    local rt=RealismExtensionsTerrainRuntime
    local j=rt and rt.geometryJournal
    local info=m and m.missionInfo
    if g_server==nil or not m or not j or j.terrain~=m.terrainRootNode
        or not info or info.isValid~=true or not finite(m.time)
        or type(info.savegameDirectory)~="string" or info.savegameDirectory==""
        or type(witness)~="table" or type(witness.points)~="table" or #witness.points~=9
        or witness.unitM~=j.unitM
        or (witness.stage~="RECOVERY_DOWN" and witness.stage~="RECOVERY_UP") then
        return false,"LAG_CONTEXT_UNAVAILABLE"
    end
    local good,why=Probe.canStartLag(baseline)
    if not good then return false,why end
    if baseline.x~=witness.x or baseline.z~=witness.z or baseline.unitM~=j.unitM then
        return false,"LAG_BASELINE_COORDINATES_CHANGED"
    end
    local s={state="OBSERVING",mission=m,info=info,directory=info.savegameDirectory,
        map=info.mapId or info.mapTitle,rt=rt,journal=j,terrain=j.terrain,unit=j.unitM,
        x=witness.x,z=witness.z,stage=witness.stage,started=m.time,lastClock=m.time,
        lastSampleMs=0,samples=0,streak=0,early=0,schedule=1,points={}}
    local changed=0
    for i,b in ipairs(baseline.points) do
        local w
        for _,v in ipairs(witness.points) do
            if v.x==b.x and v.z==b.z then w=v;break end
        end
        if not w or not finite(w.afterY) or b.mainY~=w.beforeY then
            return false,"LAG_WITNESS_BASELINE_MISMATCH"
        end
        if w.afterY~=w.beforeY then
            local delta=w.afterY-w.beforeY
            if w.x~=s.x or w.z~=s.z or math.abs(delta)<0.003 or math.abs(delta)>0.012
                or (s.stage=="RECOVERY_DOWN" and delta>=0)
                or (s.stage=="RECOVERY_UP" and delta<=0) then
                return false,"LAG_UNEXPECTED_WITNESS_CHANGE"
            end
            changed=changed+1
        end
        s.points[i]={x=b.x,z=b.z,beforeY=w.beforeY,expectedY=w.afterY,rayBefore=b.rayY}
    end
    if changed~=1 then return false,"LAG_EXPECTS_ONE_CHANGED_VERTEX" end
    lag=s
    lagLog(string.format("START stage=%s x=%.12f z=%.12f maxMs=%d maxSamples=%d toleranceM=%.6f clock=MISSION_UPDATE noSaveRequired=true",
        s.stage,s.x,s.z,LAG_LIMIT_MS,LAG_MAX_SAMPLES,LAG_TOL))
    return lagSample(s,immediate,0)
end
function Probe.updateLag()
    local s=lag
    if not s or s.state~="OBSERVING" then return end
    local m=g_currentMission
    local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules
    if g_server==nil or m~=s.mission or m.missionInfo~=s.info
        or m.terrainRootNode~=s.terrain or s.info.isValid~=true
        or s.info.savegameDirectory~=s.directory or (s.info.mapId or s.info.mapTitle)~=s.map
        or RealismExtensionsTerrainRuntime~=s.rt or s.rt.geometryJournal~=s.journal
        or s.journal.terrain~=s.terrain or s.journal.unitM~=s.unit
        or not cfg or cfg.TerrainControlledWriteTrial~=true
        or cfg.TerrainPermanentActuator~="SHADOW" then
        return finishLag(s,"INVALIDATED","CONTEXT_CHANGED")
    end
    local now=m.time
    if not finite(now) or now<s.lastClock then return finishLag(s,"INVALIDATED","CLOCK_REWIND") end
    if now==s.lastClock then return end
    s.lastClock=now
    local elapsed=now-s.started
    if elapsed>LAG_LIMIT_MS then return finishLag(s,"TIMEOUT","DEADLINE_BEFORE_NEXT_SAMPLE") end
    -- Never catch up by running several scans in a single frame.
    local due=s.early<8 or elapsed>=LAG_SCHEDULE[s.schedule]
        or (s.streak>0 and elapsed-s.lastSampleMs>=50)
    if not due then return end
    s.early=s.early+1
    while s.schedule<#LAG_SCHEDULE and elapsed>=LAG_SCHEDULE[s.schedule] do
        s.schedule=s.schedule+1
    end
    s.lastSampleMs=elapsed
    local ran,r=pcall(Probe.scanMainRay,m,s.x,s.z,s.unit)
    return lagSample(s,ran and r or nil,elapsed)
end

-- Fine-scale observation, NOT a fine-cell API. Pitch is not a
-- proven native grid origin or a claim of physical cell identity.
local fine,acquisition
local PITCH,THRESHOLD=0.125,0.0005
local function fineLog(s)
    local msg="RE FineRay | "..s.." READ_ONLY NO_FINE_CELL_AUTHORITY"
    if type(print)=="function" then print(msg) end
    return msg
end
local function fineContext()
    local m=g_currentMission
    local rt=RealismExtensionsTerrainRuntime
    local j=rt and rt.geometryJournal
    local cfg=RealismExtensionsConfig and RealismExtensionsConfig.modules
    if g_server==nil or not m or not j or j.terrain~=m.terrainRootNode
        or not finite(m.time) or not m.missionInfo or m.missionInfo.isValid~=true
        or not cfg or cfg.TerrainPermanentActuator~="SHADOW"
        or cfg.TerrainControlledWriteTrial~=true then return nil end
    return m,rt,j
end
function Probe.scanFineGrid(m,x,z,unit)
    local control,why=Probe.scanMainRay(m,x,z,unit)
    if not control or control.valid~=9 then return nil,why or "MAIN_CONTROL_INCOMPLETE" end
    local terrain=m.terrainRootNode
    local rows={}
    for iz=-4,4 do for ix=-4,4 do
        local px,pz=x+ix*PITCH,z+iz*PITCH
        local ok,main=pcall(getTerrainHeightAtWorldPos,terrain,px,0,pz)
        if not ok or not finite(main) then return nil,"FINE_MAIN_UNAVAILABLE" end
        local first,lo,hi
        for n=1,3 do
            local hit,reason=rayAt(terrain,px,pz,main)
            if not hit then return nil,reason end
            if first and (first.sub~=hit.sub or first.shape~=hit.shape) then
                return nil,"FINE_RAY_SHAPE_CHANGED"
            end
            first=first or hit
            lo=lo and math.min(lo,hit.y) or hit.y
            hi=hi and math.max(hi,hit.y) or hit.y
        end
        if hi-lo>0.00005 then return nil,"FINE_RAY_UNSTABLE" end
        rows[#rows+1]={x=px,z=pz,ix=ix,iz=iz,mainY=main,rayY=first.y}
    end end
    for _,list in ipairs({rows,control.points}) do
        for _,v in ipairs(list) do
            local ok,y=pcall(getTerrainHeightAtWorldPos,terrain,v.x,0,v.z)
            if not ok or y~=v.mainY then return nil,"MAIN_CHANGED_DURING_FINE_SCAN" end
        end
    end
    return {x=x,z=z,unitM=unit,points=rows,control=control.points,
        authorizesTerrainWrite=false,provesFineSurfaceHeight=false}
end
local function queueEvidence()
    local q=RealismExtensionsTerrainNativeQueueProbe
    local p=RealismExtensionsTerrainNativeSpatialProbe
    if not q or not p or not q.owner or not p.owner
        or not q.pollIntegrity() or not p.checkIntegrity() then return nil end
    return {q=q,p=p,qs=q.stats,ps=p.stats,
        submissions=q.stats.submissions,direct=p.stats.directSubmissions,
        queued=p.stats.queueSubmissions}
end
local function sameQueue(a,b)
    return a and b and a.q==b.q and a.p==b.p and a.qs==b.qs and a.ps==b.ps
        and a.submissions==b.submissions and a.direct==b.direct and a.queued==b.queued
end
local function fineGuard(s)
    local m,rt,j=fineContext()
    if m~=s.mission or rt~=s.rt or j~=s.journal
        or m.missionInfo~=s.info or m.missionInfo.savegameDirectory~=s.directory
        or j.unitM~=s.unit or m.time<s.lastTime or m.time-s.started>180000 then return false end
    s.lastTime=m.time
    return true
end
local function clearFine(s)
    local reg=RealismExtensionsLoadedContactRegistry
    return reg and type(reg.overlapsCircle)=="function"
        and reg.overlapsCircle(s.x,s.z,2.0,s.mission.time)==false
end
function Probe.resetFine() fine=nil;acquisition=nil end
local function count(s,key)
    s.counts[key]=(s.counts[key] or 0)+1
end
local function countText(s)
    local keys={}
    for k,v in pairs(s.counts) do keys[#keys+1]=k.."="..tostring(v) end
    table.sort(keys)
    return table.concat(keys,",")
end
local function nearest(old,d)
    return old and math.min(old,d) or d
end
function Probe.armFineAuto(x,z)
    if fine or acquisition then return false,"FINE_ALREADY_ACTIVE" end
    local m,rt,j=fineContext()
    if not m or not finite(x) or not finite(z) or Probe.lagStatus().state=="OBSERVING" then
        return false,"FINE_CONTEXT_UNAVAILABLE"
    end
    acquisition={mission=m,rt=rt,journal=j,info=m.missionInfo,
        directory=m.missionInfo.savegameDirectory,unit=j.unitM,
        x=x,z=z,started=m.time,lastTime=m.time,attempts=0,
        counts={},last=setmetatable({},{__mode="k"})}
    return true,fineLog("AUTO_ARMED near mark (12m); drive slowly straight past the area; no manual tire alignment or end command")
end
function Probe.beginFine(x,z)
    if fine then return false,"FINE_ALREADY_ACTIVE" end
    local m,rt,j=fineContext()
    if not m or not finite(x) or not finite(z) or not finite(j.unitM)
        or j.unitM<=0 or j.unitM>10 or Probe.lagStatus().state=="OBSERVING" then
        return false,"FINE_CONTEXT_UNAVAILABLE"
    end
    local s={mission=m,rt=rt,journal=j,info=m.missionInfo,
        directory=m.missionInfo.savegameDirectory,unit=j.unitM,
        x=x,z=z,started=m.time,lastTime=m.time,contacts=0,
        counts={},contextHits=0,
        lastByWheel=setmetatable({},{__mode="k"})}
    if not clearFine(s) then return false,"FINE_CLEAR_WHEELS_FIRST" end
    s.queue=queueEvidence()
    local snap,why=Probe.scanFineGrid(m,x,z,s.unit)
    if not snap then return false,why end
    s.before=snap;fine=s
    return true,fineLog(string.format("BEGIN x=%.6f z=%.6f samples=81 pitchM=0.125 control=9 queueObserved=%s; drive wheel over mark then clear area",
        x,z,tostring(s.queue~=nil)))
end
-- Acquire from two distinct real RE wheel-context samples. Predict
-- only where to measure BEFORE the wheel arrives; never manufacture
-- evidence that it actually arrived. A turn or missed patch is not PASS.
local function acquire(vehicle,wheel,x,z)
    local a=acquisition
    if not a then return end
    if not fineGuard(a) then acquisition=nil;fineLog("AUTO_ABORT CONTEXT_OR_TIME_CHANGED");return end
    if not finite(x) or not finite(z) or type(wheel)~="table"
        or type(vehicle)~="table" or vehicle.isServer~=true
        or vehicle.isAddedToPhysics~=true then return end
    if (x-a.x)^2+(z-a.z)^2>144 then return end
    local now=a.mission.time
    local prior=a.last[wheel]
    a.last[wheel]={x=x,z=z,time=now,vehicle=vehicle}
    if not prior or prior.vehicle~=vehicle then return end
    local dt=now-prior.time
    local dx,dz=x-prior.x,z-prior.z
    local distance=math.sqrt(dx*dx+dz*dz)
    if dt<100 or dt>750 or distance<0.08 or distance>1.0
        or distance/(dt/1000)>2 then return end
    if a.attempts>=8 then acquisition=nil;fineLog("AUTO_ABORT BASELINE_ATTEMPTS_EXHAUSTED");return end
    -- A 2.5m lead provides time to take the before snapshot at slow
    -- speed. Only one baseline per selected patch; require clear area.
    local px,pz=x+dx/distance*2.5,z+dz/distance*2.5
    a.attempts=a.attempts+1
    local ok,why=Probe.beginFine(px,pz)
    if not ok then
        fineLog("AUTO_BASELINE_REFUSED "..tostring(why))
        return
    end
    local s=fine
    s.auto=true;s.selectedWheel=wheel;s.selectedVehicle=vehicle
    s.lastNear=now;s.selectedPassed=false
    acquisition=nil
    fineLog(string.format("AUTO_BASELINE x=%.6f z=%.6f leadM=2.5 from measured movement; continue straight until RESULT",px,pz))
end
-- Called from the existing RE accepted-context sampling path, no new
-- native hook. Context position is separate from native contact frame.
function Probe.observeFineWheel(vehicle,wheel,contextX,contextZ)
    if acquisition then acquire(vehicle,wheel,contextX,contextZ) end
    local s=fine
    if not s then return end
    if not fineGuard(s) then fine=nil;fineLog("ABORT CONTEXT_OR_TIME_CHANGED");return end
    count(s,"contextSamples")
    local now=s.mission.time
    local hasContext=finite(contextX) and finite(contextZ)
    if hasContext then
        local dx,dz=contextX-s.x,contextZ-s.z
        local dist=math.sqrt(dx*dx+dz*dz)
        s.nearestContext=nearest(s.nearestContext,dist)
        if dist<=2 then s.lastNear=now end
        if math.abs(dx)<=0.5 and math.abs(dz)<=0.5 then
            s.contextHits=s.contextHits+1
            if not s.auto or (wheel==s.selectedWheel and vehicle==s.selectedVehicle) then
                s.selectedPassed=true
            end
        end
    end
    if s.contacts>=32 then return end
    if type(wheel)~="table" or not finite(wheel.repr)
        or type(getWorldTranslation)~="function" then count(s,"reprUnavailable");return end
    local ok,x,y,z=pcall(getWorldTranslation,wheel.repr)
    if not ok or not finite(x) or not finite(z) then count(s,"reprUnavailable");return end
    local dist=math.sqrt((x-s.x)^2+(z-s.z)^2)
    s.nearestRepr=nearest(s.nearestRepr,dist)
    if dist>3 and (not hasContext or (contextX-s.x)^2+(contextZ-s.z)^2>9) then
        count(s,"outsidePrefilter");return
    end
    local prior=s.lastByWheel[wheel]
    if prior and now-prior<150 then return end
    s.lastByWheel[wheel]=now
    local v,reason=Probe.sampleWheel(vehicle,wheel,s.journal.terrain)
    if not v then count(s,reason or "NATIVE_SAMPLE_FAILED");return end
    if v.state~="TERRAIN_CONTACT_OBSERVED" then count(s,v.reason or v.state);return end
    local a=v.contact
    s.nearestNative=nearest(s.nearestNative,planar(a,s.x,s.z))
    if math.abs(a.x-s.x)>0.5 or math.abs(a.z-s.z)>0.5 then
        count(s,"NATIVE_OUTSIDE_GRID");return
    end
    if s.auto and (wheel~=s.selectedWheel or vehicle~=s.selectedVehicle) then
        count(s,"NATIVE_OTHER_WHEEL");return
    end
    local ray=rayAt(s.journal.terrain,a.x,a.z,v.mainHeightM)
    s.contacts=s.contacts+1
    fineLog(string.format("CONTACT n=%d elapsedMs=%.3f x=%.8f z=%.8f contactY=%.8f mainY=%.8f rayY=%s contactMinusRayM=%s skinM=%s scale=%s frame=%s",
        s.contacts,now-s.started,a.x,a.z,a.y,v.mainHeightM,
        ray and string.format("%.8f",ray.y) or "UNAVAILABLE",
        ray and string.format("%.8f",a.y-ray.y) or "UNAVAILABLE",
        tostring(v.skinWidthM),tostring(v.physicsScale),v.frame))
end
function Probe.finishFine()
    local s=fine
    if not s then return false,"FINE_NOT_ACTIVE" end
    if not fineGuard(s) then fine=nil;return false,"FINE_CONTEXT_OR_TIME_CHANGED" end
    if not clearFine(s) then return false,"FINE_CLEAR_WHEELS_FIRST" end
    local after,why=Probe.scanFineGrid(s.mission,s.x,s.z,s.unit)
    if not after then fine=nil;return false,why end
    fine=nil
    local unchanged,controlsStable=true,true
    local changed,lowered,raised=0,0,0
    local maxResidual,maxMain,maxRay=0,0,0
    for i,v in ipairs(after.control) do
        local b=s.before.control[i]
        if v.x~=b.x or v.z~=b.z or v.mainY~=b.mainY then unchanged=false end
        if math.abs(v.rayY-b.rayY)>THRESHOLD then controlsStable=false end
    end
    for i,v in ipairs(after.points) do
        local b=s.before.points[i]
        local dm=v.mainY-b.mainY
        local dr=v.rayY-b.rayY
        local residual=dr-dm
        if dm~=0 then unchanged=false end
        maxMain=math.max(maxMain,math.abs(dm));maxRay=math.max(maxRay,math.abs(dr))
        maxResidual=math.max(maxResidual,math.abs(residual))
        if math.abs(residual)>=THRESHOLD then
            changed=changed+1
            if residual<0 then lowered=lowered+1 else raised=raised+1 end
        end
        fineLog(string.format("POINT ix=%d iz=%d x=%.6f z=%.6f beforeMain=%.12f afterMain=%.12f beforeRay=%.12f afterRay=%.12f deltaResidualM=%+.12f",
            v.ix,v.iz,v.x,v.z,b.mainY,v.mainY,b.rayY,v.rayY,residual))
    end
    local quiet=sameQueue(s.queue,queueEvidence())==true
    fineLog(string.format("COVERAGE contextHits=%d nearestContextM=%s nearestReprM=%s nearestNativeM=%s auto=%s selectedPassed=%s counts=[%s]",
        s.contextHits,tostring(s.nearestContext),tostring(s.nearestRepr),tostring(s.nearestNative),
        tostring(s.auto==true),tostring(s.selectedPassed==true),countText(s)))
    local state="INCONCLUSIVE"
    if unchanged and controlsStable and quiet and s.contacts>0
        and (not s.auto or s.selectedPassed==true) then
        state=changed>0 and "SUB_MAIN_RAY_CHANGE_CANDIDATE" or "NO_SUB_MAIN_RAY_CHANGE_DETECTED"
    elseif not unchanged then state="MAIN_CHANGED_MIXED_SURFACE" end
    return true,fineLog(string.format("RESULT state=%s contacts=%d samples=81 changed=%d lowered=%d raised=%d maxMainDeltaM=%.12f maxRayDeltaM=%.12f maxResidualDeltaM=%.12f controlsStable=%s queueQuiet=%s elapsedMs=%.3f thresholdM=%.6f",
        state,s.contacts,changed,lowered,raised,maxMain,maxRay,maxResidual,
        tostring(controlsStable),tostring(quiet),s.mission.time-s.started,THRESHOLD))
end
function Probe.updateFine()
    if acquisition and (not fineGuard(acquisition)
        or acquisition.mission.time-acquisition.started>60000) then
        acquisition=nil;fineLog("AUTO_ABORT NO_SUITABLE_MOVING_WHEEL_WITHIN_60S")
    end
    if fine and not fineGuard(fine) then
        fineLog("ABORT CONTEXT_OR_TIME_CHANGED counts=["..countText(fine).."]")
        fine=nil
    end
    local s=fine
    if s and s.auto and s.selectedPassed and s.mission.time-s.lastNear>=1000
        and clearFine(s) then
        local ok,why=Probe.finishFine()
        if not ok then fineLog("AUTO_FINISH_REFUSED "..tostring(why)) end
    end
end

return Probe
