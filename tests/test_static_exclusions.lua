-- Lua 5.1 / 5.4. Native dialogs, physics nodes and XML storage are doubles.
-- Run from the Traffic Courtesy root. All incident and exclusion logic is real.
local files, saveFailed, saving = {}, false, false
local function clone(source)
    local data={}
    for k,v in pairs(source) do data[k]=v end
    return data
end
function fileExists(path) return files[path] ~= nil end
function createXMLFile(_, path, root) return {path=path, data={[root]=true}} end
function loadXMLFile(_,path)
    if type(files[path])~="table" then return 0 end
    return {path=path,data=clone(files[path])}
end
function saveXMLFile(xml)
    if saveFailed then return false end
    files[xml.path] = clone(xml.data)
    return true
end
function delete(xml) xml.data=nil end
function getXMLString(xml,key) return xml.data[key] end
getXMLFloat,getXMLInt,getXMLBool=getXMLString,getXMLString,getXMLString
function setXMLString(xml,key,value) xml.data[key]=value end
setXMLFloat,setXMLInt,setXMLBool=setXMLString,setXMLString,setXMLString
function hasXMLProperty(xml,key)
    return xml.data[key]~=nil or xml.data[key.."#node"]~=nil
end
function removeXMLProperty(xml,key)
    local index=tonumber(key:match("%((%d+)%)$"))
    local data={}
    for field,value in pairs(xml.data) do
        local child=tonumber(field:match("^trafficCourtesyExclusions%.exclude%((%d+)%)"))
        if child~=index then
            if child and child>index then field=field:gsub("%(%d+%)","("..(child-1)..")",1) end
            data[field]=value
        end
    end
    xml.data=data
end
function copyFile(source,target,overwrite)
    assert(overwrite and source~=target)
    files[target]=clone(files[source])
    return true
end
function addModEventListener() end
function addConsoleCommand() end
function removeConsoleCommand() end
local info={savegameIndex=1,savegameDirectory="slot1",
    getSavegameDirectory=function(_,index) return "slot"..index end}
g_currentMission={missionInfo=info,missionDynamicInfo={},getNodeObject=function() end}
g_server={}
g_savegameController={getIsSaving=function() return saving end}
Utils={appendedFunction=function(original,append)
    return function(...) original(...); append(...) end
end}
FSCareerMissionInfo={saveToXMLFile=function() end}
InGameMenuSettingsFrame={onFrameOpen=function() end}
local menu,selectOption,confirm,message
MultiOptionDialog={ACTION={BACK=1,ACCEPT=2,CANCEL=3,ACTIVATE=4},
    show=function(callback,target,_,_,add,back,remove)
        assert(target==nil and add=="Add exclusion" and back=="Close" and remove=="Remove exclusion")
        menu=callback
    end}
OptionDialog={show=function(callback,_,_,items) assert(#items>0);selectOption=callback end}
YesNoDialog={show=function(callback,target) assert(target==nil);confirm=callback end}
InfoDialog={show=function(text) message=text end}
DerwenTrafficCourtesy={getTrafficVehiclesRootSet=function() return {} end}
local nodeName='post & <panel> "north"'
function getName(n) return ({nodeName,"fence1",nodeName,"fence2"})[n] end
function getParent(n) return ({2,0,4,0})[n] end
function entityExists(n) return n>0 and n<=4 end
function getCollisionFilterGroup() return 4 end
bit32={band=function(group,flag) return group==flag and flag or 0 end}
CollisionFlag={TREE=1,BUILDING=2,STATIC_OBJECT=4}
dofile("scripts/TrafficIncidents.lua")
dofile("scripts/TrafficIncidentSettings.lua")
local ti=DerwenTrafficIncidents
ti:loadMap()
ti:loadSettings()
local hit=ti:resolveTarget(1)
local details=ti:describeCollisionTarget(hit)
assert(hit.targetType=="FENCE" and details.hierarchy==nodeName.." <- fence1")
local incident={targetType=hit.targetType,targetName="north post",incidentId="incident1",day=1,dayTimeMs=3600000,
    targetCollisionNodeName=details.nodeName,targetCollisionHierarchy=details.hierarchy}
ti.history={incident}
local path=ti:getExclusionsPath()
local rule=ti:getIncidentExclusion(incident)
assert(rule and not ti:isStaticIncidentExcluded(incident))
for _,targetType in ipairs({"VEHICLE","AI_VEHICLE","PEDESTRIAN"}) do
    local other=clone(incident)
    other.targetType=targetType
    assert(not ti:getIncidentExclusion(other))
end
local function request(action)
    menu,selectOption,confirm=nil,nil,nil
    ti:showExclusionsManager()
    menu(action)
    selectOption(1)
end
ti:showExclusionsManager()
menu(MultiOptionDialog.ACTION.BACK)
assert(not selectOption)
menu(MultiOptionDialog.ACTION.ACCEPT)
selectOption(0)
assert(not confirm)
request(MultiOptionDialog.ACTION.ACCEPT)
confirm(false)
assert(not files[path])
request(MultiOptionDialog.ACTION.ACCEPT)
local mission=g_currentMission
g_currentMission={}
confirm(true)
g_currentMission=mission
assert(not files[path],"stale dialog wrote to a changed mission")
request(MultiOptionDialog.ACTION.ACCEPT)
confirm(true)
assert(message=="Object excluded." and ti:isStaticIncidentExcluded(incident))
assert(not ti:changeStaticExclusion(rule,true) and #ti.staticExclusionEntries==1)
assert(ti:resolveTarget(1)==nil and ti:resolveTarget(3).targetType=="FENCE")
ti.context={node=55,root={}}
assert(ti:onOverlap(1) and next(ti.contacts)==nil and #ti.history==1,"excluded hits never enter contact tracking")
ti.targetNodes[1]={targetType="VEHICLE"}
assert(ti:resolveTarget(1).targetType=="VEHICLE","static rule must not suppress a vehicle")
ti.targetNodes[1]=nil
local line
local oldPrint=print
print=function(text) if text:find("EXCLUDE ") then line=text end end
ti:consoleCollisionObjects()
print=oldPrint
assert(line and line:find("post &amp; &lt;panel&gt; &quot;north&quot;",1,true))
saving=true
assert(not ti:changeStaticExclusion(rule,false))
info.savegameDirectory="staging"
FSCareerMissionInfo.saveToXMLFile(info)
saving=false
assert(files["staging/trafficCourtesyExclusions.xml"]["trafficCourtesyExclusions.exclude(0)#node"]==nodeName)
assert(files["staging/trafficCourtesy.xml"]["trafficCourtesy.incidents#count"]==1)
ti:deleteMap()
ti:loadMap()
assert(ti:isStaticIncidentExcluded(incident) and #ti:getIncidentHistory()==1)
saveFailed=true
request(MultiOptionDialog.ACTION.ACTIVATE)
confirm(true)
assert(ti:isStaticIncidentExcluded(incident),"unsaved change must not alter matching")
saveFailed=false
request(MultiOptionDialog.ACTION.ACTIVATE)
confirm(true)
assert(message=="Exclusion removed." and not ti:isStaticIncidentExcluded(incident) and ti:resolveTarget(1))
ti:deleteMap()
ti:loadMap()
assert(not ti:isStaticIncidentExcluded(incident) and #ti.history==1)
info.savegameDirectory="slot1"
ti:deleteMap()
ti:loadMap()
assert(ti:isStaticIncidentExcluded(incident),"switching saves leaked rule changes")
g_currentMission.missionDynamicInfo.isMultiplayer=true
assert(not ti:canManageExclusions() and not ti:isStaticIncidentExcluded(incident))
assert(not ti:changeStaticExclusion(rule,false))
info.savegameDirectory="hostStage"
FSCareerMissionInfo.saveToXMLFile(info)
assert(files["hostStage/trafficCourtesyExclusions.xml"]["trafficCourtesyExclusions.exclude(0)#node"]==nodeName,
    "an existing slot file must survive server staging without enabling edits")
g_server=nil
info.savegameDirectory="client"
FSCareerMissionInfo.saveToXMLFile(info)
assert(not ti:canManageExclusions() and not files["client/trafficCourtesyExclusions.xml"])
g_currentMission.missionDynamicInfo.isMultiplayer=false
info.savegameDirectory="slot1"
g_server={}
files[path]=false
assert(not ti:changeStaticExclusion(rule,false) and files[path]==false)
local prefix="trafficCourtesyExclusions.exclude"
files[path]={trafficCourtesyExclusions=true,[prefix.."(0)#node"]=nodeName,[prefix.."(1)#node"]=nodeName,
    [prefix.."(2)#node"]="other",["trafficCourtesyExclusions#custom"]="kept"}
ti:deleteMap()
ti:loadMap()
ti:loadSettings()
assert(#ti.staticExclusionEntries==2 and not ti:resolveTarget(1) and not ti:resolveTarget(3))
assert(not ti:changeStaticExclusion(rule,true),"manual node-only rule already covers this object")
assert(ti:changeStaticExclusion(ti.staticExclusionEntries[1],false))
assert(#ti.staticExclusionEntries==1 and ti.staticExclusionEntries[1].node=="other")
assert(files[path]["trafficCourtesyExclusions#custom"]=="kept" and ti:resolveTarget(1))
print("Traffic Courtesy exclusion manager, static detection and save staging passed")
