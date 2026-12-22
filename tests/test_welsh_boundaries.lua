-- Run from the Traffic Courtesy root with Lua 5.1 or 5.4. Exercise the real
-- scanner, filters, classification and publication with scene and ADS doubles.
local function noop() end
addModEventListener,addConsoleCommand,removeConsoleCommand=noop,noop,noop
CollisionFlag={STATIC_OBJECT=2,BUILDING=4096,TREE=2048,VEHICLE=65536,TRAFFIC_VEHICLE=524288}
bit32={band=function(a,b) return a==b and a or 0 end}
local nodes,owners,segments={}, {}, {}
local function node(name,parent)
    nodes[#nodes+1]={name=name,parent=parent or 0,z=0}
    return #nodes
end
function entityExists(n) return nodes[n]~=nil end
function getName(n) return nodes[n].name end
function getParent(n) return nodes[n].parent end
function getCollisionFilterGroup() return CollisionFlag.STATIC_OBJECT end
function getWorldTranslation(n) return 0,0,nodes[n].z end
function getWorldRotation() return 0,0,0 end
function getMass() return 4 end
function localToWorld(n,x,y,z) return x,y,z+nodes[n].z end
function worldToLocal(n,x,y,z) return x,y,z-nodes[n].z end
local function boundary(file,mod)
    local f={root=node(file),getSegmentFromNode=function(_,n) return segments[n] end}
    f.parentObject={configFileName="mods/"..(mod or "FS25_WelshFencing").."/"..file,getFence=function()return f end}
    return f
end
local function shape(f,start,finish,template,pole,y)
    local seg=node("fenceSegmentRoot_"..(template or "SEGMENT"),f.root)
    local panel=node("panel",seg)
    local n=node(pole and "post" or "col",pole and node("pole",seg) or panel)
    owners[n]=f
    segments[n]={id=seg,fence=f,getId=function() return template or "SEGMENT" end,
        getDeletablePanelFromNode=function() return panel,0 end,
        getSegmentPartFromNode=function(_,hit) return getParent(hit) end,
        getSegmentPartStartEnd=function() return 0,y or 0,start,0,y or 0,finish end}
    return n
end
local function vehicle(id)
    local n=node(id)
    return {rootNode=n,uniqueId=id,typeName=id,components={{node=n}},size={width=2,height=3,length=5},
        getChildVehicles=function(self)return self.parts or {self} end}
end
local tractor,trailer=vehicle("tractor"),vehicle("trailer")
local active,contacts
g_server={}
g_currentMission={missionDynamicInfo={},getNodeObject=function(_,n) return owners[n] end}
DerwenTrafficCourtesy={getLocalVehicle=function()return active end,
    getTrafficVehiclesRootSet=function() return {} end,getTrafficVehicleEntries=function() return {} end}
function overlapBox(x,y,z,rx,ry,rz,w,h,d,method,listener)
    for _,n in ipairs(contacts[listener.context.part] or {}) do assert(listener[method](listener,n)) end
end
dofile("scripts/TrafficIncidents.lua")
local ti,damage,received=DerwenTrafficIncidents
ti:loadMap()
ti.settingsLoaded,ti.refreshPedestrians=true,noop
function ti:applyADSCollisionDamage() damage=damage+1 end
assert(ti:registerIncidentListener(function() received=received+1 end))
local function scan(speed,hits,otherSpeed,otherHits)
    contacts={[tractor]=hits,[trailer]=otherHits}
    for _,v in ipairs({tractor,trailer}) do
        local part=nodes[v.rootNode]
        part.z=part.z+(v==trailer and otherSpeed or speed)*0.1
    end
    ti:update(100)
    assert(#ti.history==damage and damage==received,"every incident applies and publishes exactly once")
end
local function reset()
    active,ti.history,damage,received=tractor,{},0,0
    tractor.parts={tractor,trailer}
    ti:setMinimumSpeed(5)
    scan(0)
end
-- Exercise both releases, with GIANTS' normal placeable identity and
-- with just the config path available. A pole and its rails share a hit.
for _,layout in ipairs({
    {name="FS25_WelshFencing",dir=""},
    {name="FS25_DM_WelshFencing",dir="objects/fences/"}
}) do
    for _,source in ipairs({"owner","config","xml"}) do
        for file,kind in pairs({["cleanWall.xml"]="WALL",["timber.xml"]="FENCE"}) do
            reset()
            local f=boundary(layout.dir..file,layout.name)
            if source=="owner" then
                f.parentObject.customEnvironment=layout.name
            elseif source=="xml" then
                f.xmlFilename=f.parentObject.configFileName:upper():gsub("/","\\")
                f.parentObject.configFileName=nil
            end
            local span=kind=="WALL" and 3 or 1.8
            local x=shape(f,0,span)
            local y=shape(f,span,2*span)
            local z=shape(f,2*span,3*span,nil,true)
            scan(3,{x,z,y,x},2,{y,z})
            assert(damage==1 and ti.history[1].targetType==kind,layout.name.." "..source.." "..file)
        end
    end
end
for _,case in ipairs({
    {"FS25_DM_WelshFencingExtra","objects/fences/cleanWall.xml"},
    {"FS25_DM_WelshFencing","objects/other/cleanWall.xml"},
    {"FS25_Other","objects/fences/timber.xml"},
    {"FS25_DM_WelshFencing","objects/fences/cleanWall.xml","FS25_Other"},
    {"FS25_Other","cleanWall.xml","FS25_DM_WelshFencingExtra"}
}) do
    reset()
    local f=boundary(case[2],case[1])
    f.parentObject.customEnvironment=case[3]
    f.parentObject.getFence=function() error("unrelated catalogue") end
    scan(3,{shape(f,0,3),shape(f,3,6)})
    assert(damage==2 and ti.history[1].targetType~="WALL")
end
local wall,timber=boundary("cleanWall.xml"),boundary("timber.xml")
local a,b,c=shape(wall,0,3),shape(wall,3,6),shape(wall,6,9)
local rail,post=shape(timber,0,1.8),shape(timber,1.8,3.6,"WEATHERED",true)
reset()
scan(2,{a,c,b,a})
assert(damage==1 and ti.history[1].targetType=="WALL" and ti.history[1].targetCollisionNodeId==a)
reset()
scan(2,{a,c,shape(wall,0,3,nil,false,1),rail})
assert(damage==4,"disconnected or vertically separated panels and separate catalogues")
reset()
scan(2,{post,rail},2,{rail})
assert(damage==1 and ti.history[1].targetCollisionNodeId==rail and ti.history[1].targetType=="FENCE")
reset()
scan(2,{a},9,{b})
assert(damage==1 and ti.history[1].partId=="trailer" and ti.history[1].severityClass=="SERIOUS")
reset()
local other=boundary("cleanWall.xml","FS25_Other")
other.parentObject.getFence=function() error("unrelated fence must not be called") end
scan(2,{shape(other,0,3),shape(other,3,6),shape(wall,6,9,"FIELD_GATE"),shape(wall,9,12,"STEP_STILE")})
assert(damage==4)
for _,e in ipairs(ti.history) do assert(e.targetType~="WALL") end
reset()
scan(0.5,{a,b})
assert(damage==0)
scan(3,{a})
scan(0.5,{a,b})
for i=1,25 do scan(0,{b}) end
active=nil
for i=1,35 do scan(0) end
active=tractor
scan(0,{b})
scan(-3,{b})
assert(damage==1,"a held impact survives a slow slide and time on foot")
for i=1,20 do scan(0) end
scan(3,{b})
assert(damage==2,"a separate impact counts")
scan(3,{shape(wall,6,3,"DIPPED")})
assert(damage==2,"a replacement collider still belongs to the same contact")
local second=vehicle("second")
active=second
for i=1,35 do scan(0) end
active=tractor
scan(0,{b})
scan(-2,{b})
assert(damage==2,"cycling vehicles does not create clearance")
active=second
scan(0)
contacts={[second]={b}}
nodes[second.rootNode].z=0.3
ti:update(100)
assert(damage==3 and received==3 and ti.history[3].vehicleId=="second","two drivers have independent impacts")
reset()
scan(3,{shape(wall,0,3,"BREACHED"),b})
assert(damage==1 and ti.history[1].targetCollisionNodeId==b,"choose a damageable neighbour")
reset()
local p=shape(timber,1.8,3.6,"BROKEN")
local q=shape(timber,3.6,5.4)
scan(3,{p,q})
assert(damage==1 and ti.history[1].targetCollisionNodeId==q)
print("Welsh boundary scanner checks passed")
