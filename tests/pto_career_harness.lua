-- Exercise the actual manifest in order, with only the PTO engine interfaces.
-- Also runs against the unpacked career ZIP. No FS terrain, persistence or
-- calibration functions are available in this environment.
local f=assert(io.open("modDesc.xml","r"))
local xml=f:read("*a")
f:close()
local scripts={}
for name in xml:gmatch('<sourceFile%s+filename="([^"]+)"') do
    assert(not name:find("terrain",1,true),name)
    scripts[#scripts+1]=name
end
assert(#scripts>0)
local save=function() end
FSCareerMissionInfo={saveToXMLFile=save}
local listeners,commands,logs={},{},{}
function addModEventListener(obj) listeners[#listeners+1]=obj end
function addConsoleCommand(key) assert(not commands[key]);commands[key]=true end
function removeConsoleCommand(key) commands[key]=nil end
function Class(t) return {__index=t} end
function InitEventClass() end
Event={}
Logging={info=function(fmt,...) logs[#logs+1]=string.format(fmt,...) end}
g_currentModDirectory="./"
g_currentModName="FS25_RealismExtensions"
g_modIsLoaded={MoreRealistic=true}
local implementation
g_specializationManager={
    getSpecializationByName=function()return nil end,
    addSpecialization=function(_,key,_,file)
        assert(key=="realismExtensionsPTO" and not implementation)
        implementation=file
    end
}
TypeManager={validateTypes=function()end}
Utils={appendedFunction=function(first,last)
    return function(...) first(...);last(...) end
end}
for _,path in ipairs(scripts) do dofile(path) end
assert(implementation=="./scripts/pto/PTOControl.lua")
dofile(implementation)
local added=0
local types={typeName="vehicle",getTypes=function()return {
    tractor={specializationsByName={motorized={},drivable={},attacherJoints={}}}
}end,addSpecialization=function(_,name,id)
    assert(name=="tractor" and id==g_currentModName..".realismExtensionsPTO")
    added=added+1
end}
TypeManager.validateTypes(types)
assert(added==1 and RealismExtensionsPTO.getRuntimeStatus())
assert(RealismExtensionsConfig.version==xml:match('<version>(.-)</version>'))
assert(RealismExtensionsConfig.modules.TerrainDeformation==false)
assert(xml:find('<multiplayer supported="false"',1,true))
for i=1,2 do
    g_currentMission={missionInfo={savegameDirectory="savegame"..i}}
    for _,obj in ipairs(listeners) do if obj.loadMap then obj:loadMap() end end
    assert(commands.rePTOInspect)
    for key in pairs(commands) do assert(not key:lower():find("terrain")) end
    assert(FSCareerMissionInfo.saveToXMLFile==save)
    assert(RealismExtensionsTerrainRuntime==nil and RealismExtensionsTerrainPersistence==nil)
    for _,obj in ipairs(listeners) do if obj.deleteMap then obj:deleteMap() end end
    assert(not next(commands))
end
assert(table.concat(logs,' '):find("PTO_ONLY",1,true))
print("PASS career package: PTO active, two map lifecycles, no terrain hooks")
