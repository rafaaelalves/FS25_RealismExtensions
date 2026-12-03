-- Private, synthetic two-vertex roundtrip adapter. No gameplay wiring,
-- save authority or native API acquisition. Caller must supply a live
-- mission/queue/contact guard and setter; real candidates own accounting.
RealismExtensionsTerrainMainSettledPatch=RealismExtensionsTerrainMainSettledPatch or {}
local A=RealismExtensionsTerrainMainSettledPatch
A.VERSION=1
local function finite(n)return type(n)=="number" and n==n and math.abs(n)~=math.huge end
local function key(x,z)return tostring(x)..":"..tostring(z) end
local function yes(fn)local ok,v=pcall(fn);return ok and v==true end
function A.new(o)
    if type(o)~="table" or o.explicitResearchPermission~=true
        or o.disposableSaveConfirmed~=true or type(o.verifyExclusive)~="function"
        or type(o.writeHeight)~="function" or type(o.scanRay)~="function"
        or type(o.liveJournal)~="table" or type(o.liveJournal.getHeight)~="function"
        or not finite(o.ix) or not finite(o.iz) or o.ix~=math.floor(o.ix)
        or o.iz~=math.floor(o.iz) or math.abs(o.ix)>999997 or math.abs(o.iz)>999997
        or not finite(o.quantumM) or o.quantumM<0.003 or o.quantumM>0.012 then
        return nil,"SETTLED_PATCH_RESEARCH_CONTEXT_REQUIRED"
    end
    local live=o.liveJournal
    local u,q,terrain=live.unitM,o.quantumM,live.terrain
    if not finite(u) or u<=0 or u>10 or not finite(terrain) or terrain<=0 then return nil,"GRID_INVALID" end
    local J,B,D,U,S=RealismExtensionsTerrainGeometryJournal,RealismExtensionsTerrainQuantizedHeightBudget,
        RealismExtensionsTerrainAbsoluteVertexCandidate,RealismExtensionsTerrainAbsoluteRecoveryCandidate,
        RealismExtensionsTerrainMainSettledSequence
    if not J or not B or not D or not U or not S then return nil,"MODULES_UNAVAILABLE" end
    local self=setmetatable({calls=0,points={},grid={},state="READY",authorizesProductionWrite=false},{__index=A})
    local function guard()
        if not yes(o.verifyExclusive) or live.quarantined or live.pendingCount~=0
            or live.reservedObservationSlots~=0 or live.unitM~=u or live.terrain~=terrain then return false end
        for _,p in ipairs(self.points) do
            if live.observations[p.key]~=nil or live.recoveryFences[p.key]~=nil
                or live.pendingByVertex[p.key]~=nil or live:getHeight(p.x,p.z)~=p.y then return false end
        end
        return not self.j or (not self.j.quarantined and not self.b.quarantined)
    end
    if not yes(guard) then return nil,"LIVE_JOURNAL_NOT_IDLE" end
    for x=o.ix-2,o.ix+2 do for z=o.iz-2,o.iz+2 do
        local y=live:getHeight(x*u,z*u)
        if not finite(y) then return nil,"HALO_HEIGHT_UNAVAILABLE" end
        local p={ix=x,iz=z,key=key(x,z),x=x*u,z=z*u,original=y,y=y}
        self.points[#self.points+1]=p;self.grid[p.key]=p
    end end
    if not yes(guard) then return nil,"FRESH_HALO_REQUIRED" end
    self.j=J.new(terrain,{unitM=u,maxObservations=25,maxRecoveryFences=2,
        sample=function(x,z)return live:getHeight(x,z) end})
    self.b=assert(B.new({quantumM=q,toleranceM=0.00005}))
    local a,b=self.grid[key(o.ix,o.iz)],self.grid[key(o.ix+1,o.iz)]
    local function shape(p,y)
        local depth=p.original-y
        if depth<0 or depth>0.10 then return false end
        for dx=-1,1 do for dz=-1,1 do
            if dx~=0 or dz~=0 then
                local n=self.grid[key(p.ix+dx,p.iz+dz)]
                if not n or math.abs(depth-(n.original-n.y))>0.02*u*math.sqrt(dx*dx+dz*dz) then return false end
            end
        end end
        local function at(dx,dz)return self.grid[key(p.ix+dx,p.iz+dz)].y end
        return math.max((at(-1,0)+at(1,0))*0.5-y,(at(0,-1)+at(0,1))*0.5-y)<=0.12
    end
    local function apply(step)
        local p=self.grid[key(math.floor(step.x/u+0.5),math.floor(step.z/u+0.5))]
        if (p~=a and p~=b) or not guard() or p.y~=step.beforeY or self.calls>=4
            or not shape(p,step.afterY) then return nil,"PATCH_STEP_GUARD" end
        local oldCalls=self.calls
        local function write(x,z,target)
            local expected=p.y+(step.direction=="DOWN" and -0.75*q or 1.25*q)
            if x~=p.x or z~=p.z or self.calls~=oldCalls or target~=expected or not guard() then return false end
            self.calls=self.calls+1
            return o.writeHeight(x,z,target)
        end
        local candidate,why
        local receipt
        if step.direction=="DOWN" then
            candidate,why=D.new({journal=self.j,budget=self.b,explicitWrite=true,verifyExclusive=guard,writeHeight=write})
            if candidate then receipt,why=candidate:applyOne(p.x,p.z,q,"CUMULATIVE") end
        else
            candidate,why=U.new({journal=self.j,budget=self.b,quantumM=q,
                terminalOriginalY=p.original,explicitResearchPermission=true,disposableSaveConfirmed=true,
                verifyExclusive=guard,writeHeight=write})
            if candidate then receipt,why=candidate:applyOnce(p.x,p.z) end
        end
        if not receipt or receipt.verified~=true or self.calls~=oldCalls+1
            or receipt.beforeY~=p.y or not finite(receipt.afterY) or not shape(p,receipt.afterY) then
            return nil,why or "PATCH_RECEIPT_UNVERIFIED"
        end
        local entry=self.b.entries[p.key]
        local owner=self.j.observations[p.key]
        local fence=self.j.recoveryFences[p.key]
        local depth=p.original-receipt.afterY
        if not entry or entry.mode~="TARGET" or entry.pending~=nil
            or not finite(entry.committedM) or math.abs(entry.committedM-depth)>0.000001 then
            return nil,"PATCH_PAID_REFERENCE_MISMATCH"
        end
        if step.direction=="DOWN" then
            if not owner or owner.owned~=true or owner.preREHeightM~=p.original
                or owner.observedHeightM~=receipt.afterY or fence~=nil or entry.recoveryEpochPending then
                return nil,"PATCH_DOWN_OWNERSHIP_MISMATCH"
            end
        elseif receipt.afterY~=p.original or receipt.completed~=true or owner~=nil
            or not fence or fence.trusted~=true or fence.accounted~=true or fence.completed~=true
            or fence.pendingProof or entry.recoveryEpochPending~=true
            or entry.committedM~=0 then return nil,"PATCH_UP_FENCE_NOT_CLOSED" end
        p.y=receipt.afterY
        if not guard() then return nil,"PATCH_FULL_HALO_CHANGED" end
        return receipt
    end
    local steps={}
    for _,p in ipairs({a,b}) do steps[#steps+1]={x=p.x,z=p.z,beforeY=p.original,afterY=p.original-q,direction="DOWN"} end
    for _,p in ipairs({b,a}) do steps[#steps+1]={x=p.x,z=p.z,beforeY=p.original-q,afterY=p.original,direction="UP"} end
    self.sequence=assert(S.new({unitM=u,quantumM=q,steps=steps,measuredReverse=true,
        explicitResearchPermission=true,disposableSaveConfirmed=true,privateLedgerConfirmed=true,
        verifyExclusive=guard,readHeight=function(x,z)return live:getHeight(x,z) end,
        scanRay=o.scanRay,applyVerifiedStep=apply}))
    self.guard=guard
    return self
end
function A:update(now)
    if self.state=="COMPLETE" or self.state=="BLOCKED" then return false,self.state end
    local ran,ok,why=pcall(self.sequence.update,self.sequence,now)
    if not ran or not ok then
        self.state="BLOCKED";self.reason=ran and why or ok
        self.b.quarantined=true;self.j:quarantine("SETTLED_PATCH_BLOCKED")
        return false,self.reason
    end
    self.state=self.sequence.state
    if self.state=="COMPLETE" then
        if self.calls~=4 or self.sequence.settled~=4 or self.j.observationCount~=0
            or not yes(self.guard) then
            self.state="BLOCKED";self.reason="FINAL_CLOSURE_FAILED"
            self.b.quarantined=true;self.j:quarantine(self.reason)
            return false,self.reason
        end
        for _,p in ipairs(self.points) do
            if p.y~=p.original then
                self.state="BLOCKED";self.reason="ORIGINAL_HALO_NOT_RESTORED"
                self.b.quarantined=true;self.j:quarantine(self.reason)
                return false,self.reason
            end
        end
    end
    return true,self.state
end
function A:status()
    local s=self.sequence:status()
    s.state=self.state;s.reason=self.reason;s.nativeCalls=self.calls
    s.discardCopy=true
    return s
end
return A
