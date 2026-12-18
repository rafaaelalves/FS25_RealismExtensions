-- Research-only update-driven sequencing. No native setter, global hook,
-- runtime scheduling or automatic ownership. An adapter supplies the
-- existing verified candidate transaction plus a separate live guard.
-- A geometrically verified receipt is NOT a collision-settled receipt.
RealismExtensionsTerrainMainSettledSequence =
    RealismExtensionsTerrainMainSettledSequence or {}
local S=RealismExtensionsTerrainMainSettledSequence
S.VERSION=3
local EPS=0.0001
local MAX_STEPS=8
local MAX_POINTS=81
local DEADLINE=60000
local MAX_SCANS=32
local function finite(n)
    return type(n)=="number" and n==n and math.abs(n)~=math.huge
end
local function key(ix,iz)return tostring(ix)..":"..tostring(iz) end
local function call(fn,...)
    local ok,a,b=pcall(fn,...)
    if not ok then return nil,"CALLBACK_EXCEPTION:"..tostring(a) end
    return a,b
end
local function gridIndex(n,u)
    if not finite(n) then return nil end
    local i=math.floor(n/u+0.5)
    if math.abs(i)>1000000 or n~=i*u then return nil end
    return i
end
local function newSequence(o,career)
    if type(o)~="table" or o.explicitResearchPermission~=true
        or o.disposableSaveConfirmed~=true or (not career and o.privateLedgerConfirmed~=true)
        or not finite(o.unitM) or o.unitM<=0 or o.unitM>10
        or not finite(o.quantumM) or o.quantumM<0.003 or o.quantumM>0.012
        or type(o.steps)~="table" or #o.steps<1 or #o.steps>MAX_STEPS
        or type(o.readHeight)~="function" or type(o.scanRay)~="function"
        or type(o.applyVerifiedStep)~="function" or type(o.verifyExclusive)~="function" then
        return nil,"SETTLED_SEQUENCE_RESEARCH_CONTEXT_REQUIRED"
    end
    local self=setmetatable({unit=o.unitM,q=o.quantumM,steps={},envelope={},
        points={},readHeight=o.readHeight,scanRay=o.scanRay,apply=o.applyVerifiedStep,
        verify=o.verifyExclusive,state="READY",attempts=0,verified=0,settled=0,
        receipts={},index=1,authorizesProductionWrite=false},{__index=S})
    local simulated={}
    for _,p in ipairs(o.steps) do
        if type(p)~="table" then return nil,"INVALID_STEP" end
        local ix,iz=gridIndex(p.x,self.unit),gridIndex(p.z,self.unit)
        if not ix or not iz or not finite(p.beforeY) or not finite(p.afterY)
            or math.abs(math.abs(p.afterY-p.beforeY)-self.q)>0.000001
            or (p.direction~="DOWN" and p.direction~="UP")
            or (p.direction=="DOWN" and p.afterY>=p.beforeY)
            or (p.direction=="UP" and p.afterY<=p.beforeY) then
            return nil,"INVALID_STEP"
        end
        local k=key(ix,iz)
        for dx=-1,1 do for dz=-1,1 do
            local id=key(ix+dx,iz+dz)
            if not self.envelope[id] then
                local x,z=(ix+dx)*self.unit,(iz+dz)*self.unit
                local y=call(self.readHeight,x,z)
                if not finite(y) or #self.points>=MAX_POINTS then return nil,"ENVELOPE_UNAVAILABLE" end
                local point={key=id,x=x,z=z,y=y}
                self.envelope[id]=point
                self.points[#self.points+1]=point
                simulated[id]=y
            end
        end end
        if simulated[k]~=p.beforeY then return nil,"STEP_CHAIN_REFERENCE_MISMATCH" end
        simulated[k]=p.afterY
        self.steps[#self.steps+1]={x=p.x,z=p.z,key=k,beforeY=p.beforeY,afterY=p.afterY,direction=p.direction}
    end
    -- Opt-in only for a distinct-vertex DOWN prefix followed by its
    -- exact reverse UP. Allow a measured DOWN to refine its paired UP
    -- reference, never allow arbitrary future targets to be rebased.
    if o.measuredSingleDown==true then
        if o.measuredReverse==true or #self.steps~=1 or self.steps[1].direction~="DOWN" then
            return nil,"MEASURED_SINGLE_DOWN_REQUIRED"
        end
        self.steps[1].measuredSingleDown=true
    end
    if o.measuredReverse==true then
        local n=#self.steps
        if n%2~=0 then return nil,"MEASURED_REVERSE_REQUIRES_PAIRS" end
        local seen={}
        for i=1,n/2 do
            local a,b=self.steps[i],self.steps[n+1-i]
            if a.direction~="DOWN" or b.direction~="UP" or a.key~=b.key
                or a.beforeY~=b.afterY or a.afterY~=b.beforeY or seen[a.key] then
                return nil,"MEASURED_REVERSE_CHAIN_INVALID"
            end
            seen[a.key]=true;a.reverseIndex=n+1-i
        end
    end
    if call(self.verify)~=true then return nil,"EXCLUSIVITY_UNVERIFIED" end
    return self
end
function S.new(o)return newSequence(o,false) end
-- Explicit authoritative copied-career path. It shares the same
-- collision proof, but cannot pretend the official journal is private.
function S.newCareer(o,rt,j)
    if not rt or rt~=RealismExtensionsTerrainRuntime or rt.geometryJournal~=j
        or not j or j.quarantined or g_server==nil then
        return nil,"SETTLED_CAREER_CONTEXT_REQUIRED"
    end
    return newSequence(o,true)
end
function S:stop(reason)
    self.state="BLOCKED";self.reason=reason
    return false,reason
end
function S:guard()
    if call(self.verify)~=true then return false,"EXCLUSIVITY_CHANGED" end
    for _,p in ipairs(self.points) do
        if call(self.readHeight,p.x,p.z)~=p.y then return false,"ENVELOPE_CHANGED" end
    end
    return true
end
-- Validate the exact 3x3 coordinates and all nine MAIN heights; do not
-- trust an aggregate 'valid' count or a report from a different patch.
function S:scan(step,baseline)
    local r,why=call(self.scanRay,step.x,step.z,self.unit)
    if type(r)~="table" or r.x~=step.x or r.z~=step.z or r.unitM~=self.unit
        or type(r.points)~="table" or #r.points~=9 then return nil,why or "RAY_REPORT_INVALID" end
    local ix,iz=gridIndex(step.x,self.unit),gridIndex(step.z,self.unit)
    local seen={}
    local aligned=r.valid==9 and r.state=="OBSERVED"
    for _,v in ipairs(r.points) do
        if type(v)~="table" then return nil,"RAY_POINT_INVALID" end
        local x,z=gridIndex(v.x,self.unit),gridIndex(v.z,self.unit)
        if not x or not z or math.abs(x-ix)>1 or math.abs(z-iz)>1 then return nil,"RAY_POINT_INVALID" end
        local k=key(x,z)
        local p=self.envelope[k]
        if seen[k] or not p or v.mainY~=p.y then return nil,"RAY_MAIN_REFERENCE_CHANGED" end
        seen[k]=true
        if not finite(v.rayY) or not finite(v.spanM) or v.spanM<0 or v.spanM>0.00005
            or math.abs(v.rayY-p.y)>EPS then aligned=false end
        if baseline and finite(v.rayY) then
            local b=baseline[k]
            if not b or math.abs((v.rayY-b.rayY)-(p.y-b.mainY))>EPS then aligned=false end
        end
        seen[k]={mainY=v.mainY,rayY=v.rayY}
    end
    return aligned,seen
end
function S:status()
    return {state=self.state,reason=self.reason,index=self.index,
        attempts=self.attempts,verified=self.verified,settled=self.settled,
        authorizesProductionWrite=false,provesWheelCollision=false,provesFineSurfaceHeight=false}
end
-- A caller invokes update once per advancing mission tick. No wait loops,
-- no catch-up, no automatic retry/rollback even after an ambiguous write.
function S:update(now)
    if self.state=="BLOCKED" or self.state=="COMPLETE" then return false,self.state end
    if not finite(now) or (self.lastClock and now<self.lastClock) then return self:stop("CLOCK_INVALID") end
    if now==self.lastClock then return true,"SAME_UPDATE" end
    self.lastClock=now
    local safe,why=self:guard()
    if not safe then return self:stop(why) end
    local step=self.steps[self.index]
    if self.state=="WAIT_COLLISION" then
        if now-self.started>DEADLINE then return self:stop("COLLISION_TIMEOUT") end
        -- At most one scan/update, spaced after the early observations.
        local interval=self.scans<8 and 0 or (self.streak>0 and 50 or 250)
        if now-self.lastScan<interval then return true,self.state end
        local aligned,detail=self:scan(step,self.baseline)
        self.scans=self.scans+1;self.lastScan=now
        if aligned==nil then return self:stop(detail) end
        if aligned then
            self.firstAgree=self.firstAgree or now
            self.streak=self.streak+1
        else self.firstAgree=nil;self.streak=0 end
        if self.streak>=3 and now-self.firstAgree>=100 then
            self.state="RECHECK_SETTLED"
        elseif self.scans>=MAX_SCANS or now-self.started>=DEADLINE then
            return self:stop("COLLISION_TIMEOUT")
        end
        return true,self.state
    end
    if self.state=="RECHECK_SETTLED" then
        if now-self.started>DEADLINE then return self:stop("COLLISION_TIMEOUT") end
        local aligned,detail=self:scan(step,self.baseline)
        if aligned~=true then return self:stop(aligned==nil and detail or "COLLISION_AGREEMENT_LOST") end
        safe,why=self:guard()
        if not safe then return self:stop(why) end
        self.settled=self.settled+1
        self.receipts[self.index].collisionSettled=true
        self.receipts[self.index].confirmedMs=now-self.started
        self.index=self.index+1
        self.state=self.index>#self.steps and "COMPLETE" or "READY"
        return true,self.state -- no subsequent setter in this update
    end
    if self.state~="READY" or not step then return self:stop("INVALID_SEQUENCE_STATE") end
    -- Recheck the *previous* region before any subsequent attempt, even
    -- when the next step is in a different patch.
    if self.index>1 then
        local previous=self.steps[self.index-1]
        local aligned,detail=self:scan(previous,self.baseline)
        if aligned~=true then return self:stop(aligned==nil and detail or "PREVIOUS_COLLISION_CHANGED") end
    end
    local aligned,baseline=self:scan(step)
    if aligned~=true then return self:stop(aligned==nil and baseline or "BASELINE_COLLISION_UNALIGNED") end
    safe,why=self:guard()
    if not safe then return self:stop(why) end
    local requested={x=step.x,z=step.z,beforeY=step.beforeY,afterY=step.afterY,direction=step.direction}
    self.attempts=self.attempts+1
    local receipt,reason=call(self.apply,requested)
    if type(receipt)~="table" or receipt.verified~=true
        or receipt.beforeY~=step.beforeY or not finite(receipt.afterY) then
        return self:stop(reason or "VERIFIED_RECEIPT_MISMATCH")
    end
    if step.reverseIndex or step.measuredSingleDown then
        local measured=step.beforeY-receipt.afterY
        if measured<0.003 or math.abs(measured-self.q)>0.000001
            or measured>self.q+0.000000001 then
            return self:stop("MEASURED_DOWN_OUTSIDE_RECOVERABLE_QUANTUM")
        end
        step.afterY=receipt.afterY
        if step.reverseIndex then self.steps[step.reverseIndex].beforeY=receipt.afterY end
    elseif receipt.afterY~=step.afterY then
        return self:stop("VERIFIED_RECEIPT_MISMATCH")
    end
    self.envelope[step.key].y=step.afterY
    safe,why=self:guard()
    if not safe then return self:stop(why) end
    self.verified=self.verified+1
    self.receipts[self.index]={beforeY=receipt.beforeY,afterY=receipt.afterY,
        x=step.x,z=step.z,collisionSettled=false,candidateReceipt=receipt}
    self.baseline=baseline
    self.started=now;self.lastScan=now;self.scans=0;self.streak=0;self.firstAgree=nil
    self.state="WAIT_COLLISION"
    return true,self.state
end
return S
