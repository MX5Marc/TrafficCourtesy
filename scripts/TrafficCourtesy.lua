DerwenTrafficCourtesy = {}

local TC = DerwenTrafficCourtesy
TC.MOD_NAME = g_currentModName or "FS25_DM_TrafficCourtesy"
TC.VERSION = "0.1.7.23"
TC.DEFAULT_OFFSET = 1.25
TC.DEFAULT_LOOK_AHEAD = 100.0
TC.DEFAULT_TRIGGER_DISTANCE = 35.0
TC.DEFAULT_TARGET_SPEED_KPH = 5.0
TC.DEFAULT_RELEASE_DISTANCE = 20.0
TC.DEFAULT_PASS_CLOSE_DISTANCE = 10.0
TC.PULL_IN_MS = 1400
TC.PULL_OUT_MS = 1200
TC.SAFETY_RECHECK_MS = 45000
TC.PACE_BLOCKER_UPDATE_MS = 200
TC.PACE_BLOCKER_LEAD_DISTANCE = 15.0
TC.SCAN_INTERVAL_MS = 450
TC.TRAFFIC_ROOT_REFRESH_MS = 2000
TC.TRAFFIC_NODE_REFRESH_MS = 750
TC.MIN_WORLD_SPEED_MPS = 0.8
TC.MIN_CLOSING_SPEED_MPS = 0.35
TC.MIN_SPLINE_ALIGNMENT_DOT = 0.65
TC.MAX_ONCOMING_HEADING_DOT = -0.35
TC.TRACK_FORGET_MS = 3000
TC.EMERGENCY_RADIUS = 22.0
TC.MAX_ADAPTIVE_EXTRA_RADIUS = 5.0
TC.SPLINE_RESOLVE_DISTANCE = 5.0
TC.SPLINE_MAX_SAMPLES = 12
TC.ROUTE_RELEASE_CHECK_MS = 450
TC.DISTANCE_CHECK_MS = 150
TC.SPLINE_SAMPLE_SPACING = 8.0
TC.SAME_SPLINE_TOLERANCE = 1.35
TC.COLLISION_VERIFY_MS = 400
TC.COLLISION_LOCAL_TOLERANCE = 0.025
TC.REARM_DISTANCE = 45.0
TC.CONVOY_FOLLOW_DISTANCE = 20.0
TC.CONVOY_HEADING_DOT = 0.80
TC.CONVOY_MAX_FOLLOWERS = 8
TC.HORN_DOUBLE_TAP_WINDOW_MS = 650
TC.HORN_LONG_PRESS_MS = 1500
TC.HORN_COURTESY_DISTANCE = 25.0
TC.HORN_REQUEST_COOLDOWN_MS = 1500
TC.hornHookInstalled = TC.hornHookInstalled or false
TC.HORN_DEBUG = false
TC.DEBUG = false

local function tcLog(fmt, ...)
    local msg = select("#", ...) > 0 and string.format(fmt, ...) or tostring(fmt)
    print("[DerwenTrafficCourtesy] " .. msg)
end

local function tcDebug(fmt, ...)
    if TC.DEBUG then tcLog(fmt, ...) end
end

local function tcHornLog(fmt,...)
    if TC.HORN_DEBUG then
        local msg=select("#",...) > 0 and string.format(fmt,...) or tostring(fmt)
        print("[DerwenTrafficCourtesy Horn] "..msg)
    end
end

local function tcWarn(fmt, ...)
    local msg = select("#", ...) > 0 and string.format(fmt, ...) or tostring(fmt)
    if Logging ~= nil and type(Logging.warning) == "function" then
        Logging.warning("[DerwenTrafficCourtesy] %s", msg)
    else
        print("Warning: [DerwenTrafficCourtesy] " .. msg)
    end
end

local function isValidNode(node)
    if type(node) ~= "number" or node == 0 then return false end
    if type(entityExists) == "function" then
        local ok, exists = pcall(entityExists, node)
        return ok and exists == true
    end
    return true
end

local function safeNodeName(node)
    if not isValidNode(node) or type(getName) ~= "function" then return "<invalid>" end
    local ok, name = pcall(getName, node)
    if ok and name ~= nil and name ~= "" then return tostring(name) end
    return "<unnamed>"
end

local function safeWorldPos(node)
    if not isValidNode(node) or type(getWorldTranslation) ~= "function" then return nil, nil, nil end
    local ok, x, y, z = pcall(getWorldTranslation, node)
    if ok then return x, y, z end
    return nil, nil, nil
end

local function safeLocalPos(node)
    if not isValidNode(node) or type(getTranslation) ~= "function" then return nil, nil, nil end
    local ok, x, y, z = pcall(getTranslation, node)
    if ok then return x, y, z end
    return nil, nil, nil
end

local function safeChildCount(node)
    if not isValidNode(node) or type(getNumOfChildren) ~= "function" then return 0 end
    local ok, count = pcall(getNumOfChildren, node)
    return ok and (tonumber(count) or 0) or 0
end

local function safeChildAt(node, index)
    if not isValidNode(node) or type(getChildAt) ~= "function" then return 0 end
    local ok, child = pcall(getChildAt, node, index)
    return ok and (child or 0) or 0
end

local function safeRigidBodyType(node)
    if not isValidNode(node) or type(getRigidBodyType) ~= "function" then return nil end
    local ok, value = pcall(getRigidBodyType, node)
    return ok and value or nil
end

local function safeCollisionFilterGroup(node)
    if not isValidNode(node) or type(getCollisionFilterGroup) ~= "function" then return nil end
    local ok, value = pcall(getCollisionFilterGroup, node)
    return ok and tonumber(value) or nil
end

local function safeCollisionFilterMask(node)
    if not isValidNode(node) or type(getCollisionFilterMask) ~= "function" then return nil end
    local ok, value = pcall(getCollisionFilterMask, node)
    return ok and tonumber(value) or nil
end

local function safeParent(node)
    if not isValidNode(node) or type(getParent) ~= "function" then return 0 end
    local ok, parent = pcall(getParent, node)
    return ok and (parent or 0) or 0
end

local function vectorDistance(x1, y1, z1, x2, y2, z2)
    local dx = (x1 or 0) - (x2 or 0)
    local dy = (y1 or 0) - (y2 or 0)
    local dz = (z1 or 0) - (z2 or 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function TC:isTrafficCandidate(entry)
    return entry ~= nil and isValidNode(entry.node) and entry.isTrafficSystemVehicle == true
end

function TC:armCourtesy(offset, lookAhead, triggerDistance, targetSpeedKph, releaseDistance)
    offset = math.max(-1.50, math.min(tonumber(offset) or self.DEFAULT_OFFSET, 1.50))
    lookAhead = math.max(50.0, math.min(tonumber(lookAhead) or self.DEFAULT_LOOK_AHEAD, 200.0))
    triggerDistance = math.max(15.0, math.min(tonumber(triggerDistance) or self.DEFAULT_TRIGGER_DISTANCE, 60.0))
    triggerDistance = math.min(triggerDistance, lookAhead - 5.0)
    targetSpeedKph = math.max(1.0, math.min(tonumber(targetSpeedKph) or self.DEFAULT_TARGET_SPEED_KPH, 15.0))
    releaseDistance = math.max(12.0, math.min(tonumber(releaseDistance) or self.DEFAULT_RELEASE_DISTANCE, 40.0))

    if self.visualShift ~= nil then self:restoreVisualShift(true) end
    if self.paceBlocker ~= nil then self:stopPaceBlocker(true) end

    self.enabled = true
    self.autoVisual = {
        offset=offset,
        scanRadius=lookAhead,
        triggerRadius=triggerDistance,
        targetSpeedKph=targetSpeedKph,
        releaseDistance=releaseDistance,
        nextScan=0,
        tracks={},
        scanCount=0
    }
end

function TC:loadMap(mapName)
    self.mapName = mapName
    self.enabled = true
    self.autoVisual = nil
    self.visualShift = nil
    self.paceBlocker = nil
    self.trafficVehiclesRootCache = nil
    self.trafficVehiclesRootsCache = {}
    self.trafficVehiclesRootSetCache = {}
    self.trafficVehicleNodesCache = {}
    self.nextTrafficRootRefresh = 0
    self.nextTrafficNodeRefresh = 0
    self.trafficVehicleNameCache = {}
    self.splineMetaCache = {}
    self.playerSplineCache = nil
    self.rearmGuards = {}
    self.hornState = {pressed=false,pressStarted=0,previousTapReleased=nil,longTriggered=false}
    self.lastHornPolledVehicle = nil
    self.lastHornPolledState = nil
    self.lastHornRequestTime = -math.huge
    self.nextHornHookRetry = 0

    addConsoleCommand("drTCStatus", "Traffic Courtesy: show current status", "consoleCommandStatus", self)
    addConsoleCommand("drTCEnable", "Traffic Courtesy: enable [offset lookAhead trigger speed release]", "consoleCommandEnable", self)
    addConsoleCommand("drTCDisable", "Traffic Courtesy: disable and restore active traffic", "consoleCommandDisable", self)
    addConsoleCommand("drTCDebug", "Traffic Courtesy: toggle diagnostic logging", "consoleCommandDebug", self)
    addConsoleCommand("drTCHornDebug", "Traffic Courtesy: toggle horn diagnostic logging", "consoleCommandHornDebug", self)
    addConsoleCommand("drTCHornScan", "Traffic Courtesy: report nearby horn targets", "consoleCommandHornScan", self)

    self:installHornHook()
    self:armCourtesy(self.DEFAULT_OFFSET, self.DEFAULT_LOOK_AHEAD, self.DEFAULT_TRIGGER_DISTANCE, self.DEFAULT_TARGET_SPEED_KPH, self.DEFAULT_RELEASE_DISTANCE)
    tcLog("Loaded v%s. Current-spline courtesy active: %.2fm left, %.0fm look-ahead, %.0fm trigger, %.1fkm/h, %.0fm release.", self.VERSION, self.DEFAULT_OFFSET, self.DEFAULT_LOOK_AHEAD, self.DEFAULT_TRIGGER_DISTANCE, self.DEFAULT_TARGET_SPEED_KPH, self.DEFAULT_RELEASE_DISTANCE)
end

function TC:deleteMap()
    removeConsoleCommand("drTCStatus")
    removeConsoleCommand("drTCEnable")
    removeConsoleCommand("drTCDisable")
    removeConsoleCommand("drTCDebug")
    removeConsoleCommand("drTCHornDebug")
    removeConsoleCommand("drTCHornScan")
    if self.visualShift ~= nil then
        self:restoreVisualShift(true)
    elseif self.paceBlocker ~= nil then
        self:stopPaceBlocker(true)
    end
    self.autoVisual = nil
    self.rearmGuards = {}
    self.hornState = nil
    self.lastHornPolledVehicle = nil
    self.lastHornPolledState = nil
end

function TC:consoleCommandStatus()
    local auto = self.autoVisual
    local guards = 0
    for node in pairs(self.rearmGuards or {}) do
        if isValidNode(node) then guards = guards + 1 end
    end
    if self.visualShift ~= nil then
        local s = self.visualShift
        tcLog("Active encounter: %s state=%s offset=%.2fm collisionNodes=%d collisionResets=%d speed=%.1fkm/h", s.name, tostring(s.state), s.currentOffset or 0, #(s.collisionNodes or {}), s.collisionNativeResets or 0, s.measuredSpeedKph or 0)
    elseif auto ~= nil then
        tcLog("Armed: lookAhead=%.0fm trigger=%.0fm offset=%.2fm speed=%.1fkm/h release=%.0fm rearmGuards=%d", auto.scanRadius, auto.triggerRadius, auto.offset, auto.targetSpeedKph, auto.releaseDistance, guards)
    else
        tcLog("Disabled")
    end
    return self.enabled and "Traffic Courtesy: enabled" or "Traffic Courtesy: disabled"
end

function TC:consoleCommandEnable(offset, lookAhead, triggerDistance, targetSpeedKph, releaseDistance)
    self:armCourtesy(offset, lookAhead, triggerDistance, targetSpeedKph, releaseDistance)
    local a = self.autoVisual
    return string.format("Traffic Courtesy: enabled %.2fm / %.0fm / %.0fm / %.1fkm/h / %.0fm", a.offset, a.scanRadius, a.triggerRadius, a.targetSpeedKph, a.releaseDistance)
end

function TC:consoleCommandDisable()
    self.enabled = false
    self.autoVisual = nil
    if self.visualShift ~= nil then
        self:restoreVisualShift(true)
    elseif self.paceBlocker ~= nil then
        self:stopPaceBlocker(true)
    end
    return "Traffic Courtesy: disabled"
end

function TC:consoleCommandDebug()
    self.DEBUG = not self.DEBUG
    return "Traffic Courtesy: debug " .. (self.DEBUG and "ON" or "OFF")
end

function TC:consoleCommandHornDebug()
    self.HORN_DEBUG=not self.HORN_DEBUG
    tcLog("Horn diagnostics %s; hookInstalled=%s",self.HORN_DEBUG and "ON" or "OFF",tostring(self.hornHookInstalled))
    if self.HORN_DEBUG then self:consoleCommandHornScan() end
    return "Traffic Courtesy horn diagnostics "..(self.HORN_DEBUG and "ON" or "OFF")
end

function TC:consoleCommandHornScan()
    local vehicle=self:getLocalVehicle()
    local spec=vehicle ~= nil and vehicle.spec_honk or nil
    local state=self.hornState or {}
    tcLog("HORN STATUS hookInstalled=%s vehicle=%s specHonk=%s isPlaying=%s inputPressed=%s pressed=%s longTriggered=%s previousTap=%s activeEncounter=%s",
        tostring(self.hornHookInstalled),tostring(vehicle),tostring(spec ~= nil),
        tostring(spec ~= nil and spec.isPlaying),tostring(spec ~= nil and spec.inputPressed),
        tostring(state.pressed),tostring(state.longTriggered),tostring(state.previousTapReleased),
        tostring(self.visualShift ~= nil and self.visualShift.name or "NONE"))
    local corridor=self:getPlayerTrafficCorridor()
    if corridor == nil then
        tcLog("HORN SCAN rejected: player traffic corridor unavailable")
        return "Traffic Courtesy horn scan written to log.txt"
    end
    local playerContext=self:getPlayerContextForSpline(corridor,corridor.currentSpline)
    if playerContext == nil then
        tcLog("HORN SCAN rejected: player spline context unavailable spline=%s",tostring(corridor.currentSpline))
        return "Traffic Courtesy horn scan written to log.txt"
    end
    local entries=self:getTrafficVehicleEntries(corridor.referenceNode)
    local reported=0
    for _,target in ipairs(entries) do
        if target.distance <= 60 then
            reported=reported+1
            local splineTime=self:getStrictSplineTimeForPosition(corridor.currentSpline,target.x,target.y,target.z)
            local trafficPositive,alignment=nil,nil
            local roadDistance=nil
            local reason="eligible"
            if type(splineTime)~="number" then
                reason="no strict projection onto player spline"
            else
                trafficPositive,alignment=self:getDirectionOnSpline(target.node,corridor.currentSpline,splineTime)
                if alignment == nil then reason="traffic direction unavailable"
                elseif math.abs(alignment) < self.MIN_SPLINE_ALIGNMENT_DOT then reason="alignment below threshold"
                elseif trafficPositive == playerContext.positiveDirection then reason="same spline travel direction"
                else
                    roadDistance=self:getSplineRoadDistance(corridor.currentSpline,playerContext.time,splineTime,
                        playerContext.positiveDirection,self.HORN_COURTESY_DISTANCE)
                    if roadDistance == nil then reason="not ahead on player route"
                    elseif roadDistance > self.HORN_COURTESY_DISTANCE then reason="road distance exceeds horn range"
                    elseif target.distance > self.HORN_COURTESY_DISTANCE+2 then reason="world distance exceeds horn range"
                    end
                end
            end
            tcLog("HORN CANDIDATE node=%s name='%s' world=%.1fm road=%s splineTime=%s alignment=%s trafficPositive=%s playerPositive=%s result=%s",
                tostring(target.node),tostring(target.name),target.distance or -1,
                roadDistance ~= nil and string.format("%.1fm",roadDistance) or "NONE",
                splineTime ~= nil and string.format("%.5f",splineTime) or "NONE",
                alignment ~= nil and string.format("%.3f",alignment) or "NONE",
                tostring(trafficPositive),tostring(playerContext.positiveDirection),reason)
        end
    end
    if reported==0 then
        local roots=self:getTrafficVehiclesRoots()
        local counts={}
        for i,root in ipairs(roots) do counts[#counts+1]=string.format("%d:%d",i,safeChildCount(root)) end
        tcLog("HORN SCAN found no traffic vehicles within 60m; roots=%d children=[%s] entries=%d",
            #roots,table.concat(counts,","),#entries)
    end
    return string.format("Traffic Courtesy horn scan: %d nearby traffic candidate(s) written to log.txt",reported)
end

function TC:addRearmGuard(shift)
    if shift == nil or not isValidNode(shift.root) then return end
    self.rearmGuards = self.rearmGuards or {}
    self.rearmGuards[shift.root] = {
        spline=shift.encounterSpline,
        name=shift.name,
        since=g_time or 0
    }
end

function TC:isRearmBlocked(target, corridor)
    local guard = self.rearmGuards and self.rearmGuards[target.node]
    if guard == nil then return false end
    if not isValidNode(target.node) then
        self.rearmGuards[target.node] = nil
        return false
    end
    if guard.spline ~= corridor.currentSpline then
        self.rearmGuards[target.node] = nil
        return false
    end
    local splineTime = self:getStrictSplineTimeForPosition(corridor.currentSpline, target.x, target.y, target.z)
    if type(splineTime) ~= "number" then
        self.rearmGuards[target.node] = nil
        return false
    end
    if (target.distance or math.huge) >= self.REARM_DISTANCE then
        self.rearmGuards[target.node] = nil
        return false
    end
    return true
end


function TC:getLocalVehicle()
    if g_localPlayer ~= nil and type(g_localPlayer.getCurrentVehicle) == "function" then
        local ok, vehicle = pcall(g_localPlayer.getCurrentVehicle, g_localPlayer)
        if ok then
            return vehicle
        end
    end
    if g_currentMission ~= nil and g_currentMission.player ~= nil
        and type(g_currentMission.player.getCurrentVehicle)=="function" then
        local ok,vehicle=pcall(g_currentMission.player.getCurrentVehicle,g_currentMission.player)
        if ok and vehicle ~= nil then return vehicle end
    end
    if g_currentMission ~= nil and g_currentMission.controlledVehicle ~= nil then
        return g_currentMission.controlledVehicle
    end
    return nil
end

function TC:installHornHook()
    if self.hornHookInstalled then return true end
    if Honk == nil or type(Honk.playHonk) ~= "function" then
        tcHornLog("Hook unavailable: Honk=%s playHonk=%s",tostring(Honk),tostring(Honk ~= nil and Honk.playHonk))
        return false
    end
    Honk.playHonk=Utils.appendedFunction(Honk.playHonk,function(vehicle,isPlaying,noEventSend)
        if DerwenTrafficCourtesy ~= nil then
            DerwenTrafficCourtesy:onHonkStateChanged(vehicle,isPlaying,"hook")
        end
    end)
    self.hornHookInstalled=true
    tcHornLog("Hook installed on Honk.playHonk")
    return true
end

function TC:isLocalHonkVehicle(vehicle)
    if vehicle == nil or vehicle.spec_honk == nil then return false end
    local controlled=self:getLocalVehicle()
    if vehicle == controlled then return true end
    if vehicle.getIsActiveForInputIgnoreSelection ~= nil and vehicle:getIsActiveForInputIgnoreSelection() then return true end
    return vehicle.getIsActiveForInput ~= nil and vehicle:getIsActiveForInput() == true
end

function TC:onHonkStateChanged(vehicle,isPlaying,source)
    tcHornLog("Transition source=%s vehicle=%s isPlaying=%s local=%s",tostring(source),tostring(vehicle),tostring(isPlaying),tostring(self:isLocalHonkVehicle(vehicle)))
    if type(isPlaying) ~= "boolean" or not self:isLocalHonkVehicle(vehicle) then return end
    local state=self.hornState
    if state == nil then return end
    local now=g_time or 0
    if isPlaying and not state.pressed then
        state.pressed=true
        state.pressStarted=now
        state.longTriggered=false
        tcHornLog("PRESS started at %d",now)
    elseif not isPlaying and state.pressed then
        local duration=now-(state.pressStarted or now)
        state.pressed=false
        tcHornLog("PRESS released duration=%dms longTriggered=%s previousTap=%s",duration,tostring(state.longTriggered),tostring(state.previousTapReleased))
        if not state.longTriggered and duration < self.HORN_LONG_PRESS_MS then
            if state.previousTapReleased ~= nil
                and now-state.previousTapReleased <= self.HORN_DOUBLE_TAP_WINDOW_MS then
                state.previousTapReleased=nil
                tcHornLog("DOUBLE HORN detected")
                self:requestHornCourtesy("double horn")
            else
                state.previousTapReleased=now
            end
        else
            state.previousTapReleased=nil
        end
    end
end

function TC:pollLocalHorn(now)
    local vehicle=self:getLocalVehicle()
    if vehicle ~= self.lastHornPolledVehicle then
        tcHornLog("Polled vehicle changed old=%s new=%s",tostring(self.lastHornPolledVehicle),tostring(vehicle))
        self.lastHornPolledVehicle=vehicle
        self.lastHornPolledState=nil
    end
    if vehicle ~= nil and vehicle.spec_honk ~= nil then
        local playing=vehicle.spec_honk.isPlaying == true
        if self.lastHornPolledState == nil or playing ~= self.lastHornPolledState then
            self.lastHornPolledState=playing
            self:onHonkStateChanged(vehicle,playing,"poll")
        end
    end
    local state=self.hornState
    if state ~= nil and state.pressed and not state.longTriggered
        and now-(state.pressStarted or now) >= self.HORN_LONG_PRESS_MS then
        state.longTriggered=true
        state.previousTapReleased=nil
        tcHornLog("LONG HORN detected duration=%dms",now-(state.pressStarted or now))
        self:requestHornCourtesy("long horn")
    end
    if state ~= nil and state.previousTapReleased ~= nil
        and now-state.previousTapReleased > self.HORN_DOUBLE_TAP_WINDOW_MS then
        state.previousTapReleased=nil
    end
end

function TC:findHornCourtesyTarget()
    local corridor=self:getPlayerTrafficCorridor()
    if corridor == nil then return nil,{} end
    local playerContext=self:getPlayerContextForSpline(corridor,corridor.currentSpline)
    if playerContext == nil then return nil,{} end
    local eligible={}
    for _,target in ipairs(self:getTrafficVehicleEntries(corridor.referenceNode)) do
        if target.distance <= self.HORN_COURTESY_DISTANCE+2 then
            local splineTime=self:getStrictSplineTimeForPosition(corridor.currentSpline,target.x,target.y,target.z)
            if type(splineTime)=="number" then
                local trafficPositive,alignment=self:getDirectionOnSpline(target.node,corridor.currentSpline,splineTime)
                if alignment ~= nil and math.abs(alignment) >= self.MIN_SPLINE_ALIGNMENT_DOT
                    and trafficPositive ~= playerContext.positiveDirection then
                    local roadDistance=self:getSplineRoadDistance(corridor.currentSpline,playerContext.time,splineTime,
                        playerContext.positiveDirection,self.HORN_COURTESY_DISTANCE)
                    if roadDistance ~= nil and roadDistance <= self.HORN_COURTESY_DISTANCE then
                        target.spline=corridor.currentSpline
                        target.splineTime=splineTime
                        target.roadDistance=roadDistance
                        target.distance=roadDistance
                        target.playerPositiveDirection=playerContext.positiveDirection
                        target.trafficPositiveDirection=trafficPositive
                        eligible[#eligible+1]=target
                    end
                end
            end
        end
    end
    table.sort(eligible,function(a,b) return a.roadDistance < b.roadDistance end)
    return eligible[1],eligible
end

function TC:requestHornCourtesy(gesture)
    local now=g_time or 0
    if not self.enabled or self.autoVisual == nil then
        tcHornLog("REQUEST '%s' rejected: courtesy disabled",gesture)
        return false
    end
    if now-(self.lastHornRequestTime or -math.huge) < self.HORN_REQUEST_COOLDOWN_MS then
        tcHornLog("REQUEST '%s' rejected: cooldown",gesture)
        return false
    end
    self.lastHornRequestTime=now
    if self.visualShift ~= nil then
        local distance=self:getPlayerDistanceToNode(self.visualShift.root)
        if distance ~= nil and distance <= self.HORN_COURTESY_DISTANCE then
            tcDebug("Horn courtesy '%s' reaffirmed active encounter '%s' at %.1fm",gesture,self.visualShift.name,distance)
            return true
        end
        tcHornLog("REQUEST '%s' rejected: another encounter active beyond range",gesture)
        return false
    end
    local target,eligible=self:findHornCourtesyTarget()
    if target == nil then
        tcHornLog("REQUEST '%s' rejected: no eligible target; run drTCHornScan",gesture)
        if self.HORN_DEBUG then self:consoleCommandHornScan() end
        return false
    end
    local auto=self.autoVisual
    local ok,result=self:beginVisualShift(target,auto.offset,auto.targetSpeedKph,auto.releaseDistance)
    if not ok then
        tcHornLog("REQUEST '%s' target '%s' failed to start: %s",gesture,tostring(target.name),tostring(result))
        return false
    end
    local followers=self:beginConvoyFollowers(target,eligible)
    tcDebug("Horn courtesy '%s' forced '%s' at %.1fm (%s); convoyFollowers=%d",gesture,target.name,target.roadDistance or -1,tostring(result),followers)
    if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
        g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_INFO,
            string.format("Traffic Courtesy: oncoming vehicle responding to %s.",gesture))
    end
    return true
end

function TC:getReferenceNode()
    local vehicle = self:getLocalVehicle()
    if vehicle ~= nil then
        local node = vehicle.rootNode or (vehicle.components and vehicle.components[1] and vehicle.components[1].node)
        if isValidNode(node) then
            return node, vehicle
        end
    end

    if g_localPlayer ~= nil and isValidNode(g_localPlayer.rootNode) then
        return g_localPlayer.rootNode, nil
    end

    return nil, nil
end

function TC:isVisualChildCandidate(node)
    if not isValidNode(node) then return false, "invalid" end
    local name = string.lower(safeNodeName(node))
    if string.find(name, "collision", 1, true) ~= nil
        or string.find(name, "trigger", 1, true) ~= nil
        or name == "col"
        or string.sub(name, -3) == "col" then
        return false, "collision-name"
    end
    local rigid = safeRigidBodyType(node)
    if rigid ~= nil and tonumber(rigid) ~= nil and tonumber(rigid) ~= 0 then
        return false, "rigid-body-" .. tostring(rigid)
    end
    return true, "visual"
end

function TC:isCollisionOffsetCandidate(node)
    if not isValidNode(node) then return false end
    local name = string.lower(safeNodeName(node))
    if string.find(name, "collision", 1, true) ~= nil
        or string.find(name, "trafficcol", 1, true) ~= nil
        or name == "col"
        or string.sub(name, -3) == "col" then
        return true, "named"
    end
    local rigid = tonumber(safeRigidBodyType(node)) or 0
    local group = safeCollisionFilterGroup(node)
    local trafficFlag = CollisionFlag ~= nil and tonumber(CollisionFlag.TRAFFIC_VEHICLE) or nil
    if rigid ~= 0 and group ~= nil and trafficFlag ~= nil
        and bit32 ~= nil and bit32.band(group, trafficFlag) ~= 0 then
        return true, "trafficRigidBody"
    end
    return false, nil
end

function TC:collectCollisionOffsetNodes(root)
    local entries = {}
    if not isValidNode(root) then return entries end

    local includeRoot, rootKind = self:isCollisionOffsetCandidate(root)
    if includeRoot then
        local x, y, z = safeLocalPos(root)
        entries[#entries + 1] = {
            node = root,
            name = safeNodeName(root),
            x = x or 0,
            y = y or 0,
            z = z or 0,
            rigid = safeRigidBodyType(root),
            collisionFilterGroup = safeCollisionFilterGroup(root),
            collisionFilterMask = safeCollisionFilterMask(root),
            kind = rootKind,
            childCount = safeChildCount(root),
            index = -1,
            isTrafficRoot = true
        }
    end

    local count = safeChildCount(root)
    for i = 0, count - 1 do
        local child = safeChildAt(root, i)
        local include, kind = self:isCollisionOffsetCandidate(child)
        if include then
            local x, y, z = safeLocalPos(child)
            if x ~= nil then
                entries[#entries + 1] = {
                    node = child,
                    name = safeNodeName(child),
                    x = x,
                    y = y,
                    z = z,
                    rigid = safeRigidBodyType(child),
                    collisionFilterGroup = safeCollisionFilterGroup(child),
                    collisionFilterMask = safeCollisionFilterMask(child),
                    kind = kind,
                    childCount = safeChildCount(child),
                    index = i
                }
            end
        end
    end
    return entries
end

function TC:setCourtesyCollisionSuppressed(shift, suppressed)
    shift = shift or self.visualShift
    if shift == nil or not shift.collisionSuppressionMode then return false end
    local entry = shift.suppressedCollisionEntry
    if entry == nil or not isValidNode(entry.node) or type(setCollisionFilterMask) ~= "function" then return false end
    local targetMask = suppressed and 0 or entry.collisionFilterMask
    if targetMask == nil then return false end
    local ok = pcall(setCollisionFilterMask, entry.node, targetMask)
    local appliedMask = ok and safeCollisionFilterMask(entry.node) or nil
    local applied = ok == true and appliedMask == targetMask
    if applied then shift.collisionSuppressed = suppressed == true end
    return applied
end

function TC:setFollowerCollisionSuppressed(follower, suppressed)
    local entry = follower ~= nil and follower.suppressedCollisionEntry or nil
    if entry == nil or not isValidNode(entry.node) or type(setCollisionFilterMask) ~= "function" then return false end
    local targetMask = suppressed and 0 or entry.collisionFilterMask
    if targetMask == nil then return false end
    local ok = pcall(setCollisionFilterMask, entry.node, targetMask)
    local appliedMask = ok and safeCollisionFilterMask(entry.node) or nil
    local applied = ok == true and appliedMask == targetMask
    if applied then follower.collisionSuppressed = suppressed == true end
    return applied
end

function TC:createConvoyFollower(target)
    if target == nil or not isValidNode(target.node) then return nil end
    local root = target.node
    local children = {}
    for i=0,safeChildCount(root)-1 do
        local child=safeChildAt(root,i)
        local include=self:isVisualChildCandidate(child)
        local x,y,z=safeLocalPos(child)
        if include and x ~= nil then
            children[#children+1]={node=child,x=x,y=y,z=z,name=safeNodeName(child)}
        end
    end
    if #children == 0 then return nil end

    local collisionNodes=self:collectCollisionOffsetNodes(root)
    local suppressedEntry=nil
    for _,entry in ipairs(collisionNodes) do
        if entry.isTrafficRoot and entry.kind == "trafficRigidBody" and entry.collisionFilterMask ~= nil then
            suppressedEntry=entry
            break
        end
    end
    local follower={root=root,name=target.name,encounterSpline=target.spline,children=children,collisionNodes=collisionNodes,
        suppressedCollisionEntry=suppressedEntry,collisionSuppressed=false}
    if suppressedEntry ~= nil and not self:setFollowerCollisionSuppressed(follower,true) then
        return nil
    end
    return follower
end

function TC:applyConvoyFollower(follower,offset)
    if follower == nil or not isValidNode(follower.root) then return false end
    for _,entry in ipairs(follower.children or {}) do
        if isValidNode(entry.node) then pcall(setTranslation,entry.node,entry.x+offset,entry.y,entry.z) end
    end
    if follower.suppressedCollisionEntry ~= nil then
        self:setFollowerCollisionSuppressed(follower,true)
    else
        for _,entry in ipairs(follower.collisionNodes or {}) do
            if not entry.isTrafficRoot and isValidNode(entry.node) then
                pcall(setTranslation,entry.node,entry.x+offset,entry.y,entry.z)
            end
        end
    end
    return true
end

function TC:restoreConvoyFollowers(shift,silent)
    local restored=0
    for _,follower in ipairs(shift ~= nil and shift.convoyFollowers or {}) do
        for _,entry in ipairs(follower.children or {}) do
            if isValidNode(entry.node) and pcall(setTranslation,entry.node,entry.x,entry.y,entry.z) then restored=restored+1 end
        end
        for _,entry in ipairs(follower.collisionNodes or {}) do
            if not entry.isTrafficRoot and isValidNode(entry.node) then
                pcall(setTranslation,entry.node,entry.x,entry.y,entry.z)
            end
        end
        if follower.suppressedCollisionEntry ~= nil then self:setFollowerCollisionSuppressed(follower,false) end
        if not silent and self.enabled and isValidNode(follower.root) then self:addRearmGuard(follower) end
    end
    if shift ~= nil then shift.convoyFollowers={} end
    return restored
end

function TC:beginConvoyFollowers(lead,candidates)
    local shift=self.visualShift
    if shift == nil or lead == nil then return 0 end
    local ordered={}
    for _,candidate in ipairs(candidates or {}) do
        if candidate.node ~= lead.node and type(candidate.roadDistance)=="number"
            and candidate.roadDistance > (lead.roadDistance or -math.huge) then
            ordered[#ordered+1]=candidate
        end
    end
    table.sort(ordered,function(a,b) return a.roadDistance < b.roadDistance end)
    local previous=lead
    shift.convoyFollowers={}
    for _,candidate in ipairs(ordered) do
        if #shift.convoyFollowers >= self.CONVOY_MAX_FOLLOWERS then break end
        local gap=candidate.roadDistance-(previous.roadDistance or lead.roadDistance)
        if gap > self.CONVOY_FOLLOW_DISTANCE then break end
        local headingDot=self:getVehicleHeadingDot(previous.node,candidate.node)
        if headingDot ~= nil and headingDot >= self.CONVOY_HEADING_DOT then
            local follower=self:createConvoyFollower(candidate)
            if follower ~= nil then
                shift.convoyFollowers[#shift.convoyFollowers+1]=follower
                self:applyConvoyFollower(follower,shift.currentOffset or 0)
                if candidate.track ~= nil then candidate.track.triggered=true end
                previous=candidate
            end
        end
    end
    return #shift.convoyFollowers
end

function TC:isCourtesyCollisionSuppressed(trafficRoot)
    local shift=self.visualShift
    if shift == nil or not isValidNode(trafficRoot) then return false end
    if shift.root == trafficRoot and shift.collisionSuppressionMode and shift.collisionSuppressed then return true end
    for _,follower in ipairs(shift.convoyFollowers or {}) do
        if follower.root == trafficRoot and follower.collisionSuppressed then return true end
    end
    return false
end

function TC:applyRootShift()
    local shift = self.visualShift
    if shift == nil or not shift.rootShiftMode or not isValidNode(shift.root)
        or type(setWorldTranslation) ~= "function" or type(localDirectionToWorld) ~= "function" then
        return false
    end

    local x, y, z = safeWorldPos(shift.root)
    if x == nil then return false end

    -- If our previous offset is still present, remove it before applying this frame's
    -- value. If the native traffic system has already restored the spline position,
    -- use that position directly instead of subtracting the old offset twice.
    local oldDx, oldDz = shift.rootAppliedDx or 0, shift.rootAppliedDz or 0
    local oldLength = math.sqrt(oldDx * oldDx + oldDz * oldDz)
    local nativeReset = false
    if oldLength > 0.001 and shift.rootShiftedX ~= nil then
        local deltaX, deltaZ = x - shift.rootShiftedX, z - shift.rootShiftedZ
        local lateralDelta = (deltaX * oldDx + deltaZ * oldDz) / oldLength
        nativeReset = lateralDelta < -oldLength * 0.50
    end
    local baseX, baseZ = x, z
    if not nativeReset then
        baseX, baseZ = x - oldDx, z - oldDz
    else
        shift.rootNativeResets = (shift.rootNativeResets or 0) + 1
    end

    local okDirection, lx, _, lz = pcall(localDirectionToWorld, shift.root, 1, 0, 0)
    if not okDirection or lx == nil then return false end
    local lateralLength = math.sqrt(lx * lx + lz * lz)
    if lateralLength < 0.001 then return false end
    local offset = shift.currentOffset or 0
    local dx, dz = lx / lateralLength * offset, lz / lateralLength * offset
    local ok = pcall(setWorldTranslation, shift.root, baseX + dx, y, baseZ + dz)
    if ok then
        shift.rootAppliedDx, shift.rootAppliedDz = dx, dz
        shift.rootShiftedX, shift.rootShiftedZ = baseX + dx, baseZ + dz
        shift.rootShiftApplies = (shift.rootShiftApplies or 0) + 1
    end
    return ok == true
end

function TC:applyCollisionShift()
    local shift = self.visualShift
    if shift == nil then return false end
    if shift.rootShiftMode then return true end
    local offset = shift.currentOffset or 0
    local applied = 0
    for _, entry in ipairs(shift.collisionNodes or {}) do
        if not entry.isTrafficRoot and isValidNode(entry.node) and type(setTranslation) == "function" then
            local ok = pcall(setTranslation, entry.node, entry.x + offset, entry.y, entry.z)
            if ok then applied = applied + 1 end
        end
    end
    if applied > 0 then
        shift.collisionLastAppliedOffset = offset
        shift.collisionReapplies = (shift.collisionReapplies or 0) + 1
    end
    return applied > 0
end

function TC:verifyCollisionShift(now)
    local shift = self.visualShift
    if shift == nil or #(shift.collisionNodes or {}) == 0 then return end
    if shift.rootShiftMode then return end
    if now < (shift.nextCollisionVerify or 0) then return end
    shift.nextCollisionVerify = now + self.COLLISION_VERIFY_MS

    local expectedOffset = shift.currentOffset or 0
    local resetDetected = false
    for _, entry in ipairs(shift.collisionNodes) do
        if isValidNode(entry.node) then
            local x = safeLocalPos(entry.node)
            if x ~= nil and math.abs(x - (entry.x + expectedOffset)) > self.COLLISION_LOCAL_TOLERANCE then
                resetDetected = true
                break
            end
        end
    end
    if resetDetected then
        shift.collisionNativeResets = (shift.collisionNativeResets or 0) + 1
        self:applyCollisionShift()
    end
end

function TC:restoreCollisionShift(shift)
    shift = shift or self.visualShift
    if shift == nil then return 0 end
    if shift.rootShiftMode then return 0 end
    local restored = 0
    for _, entry in ipairs(shift.collisionNodes or {}) do
        if not entry.isTrafficRoot and isValidNode(entry.node) and type(setTranslation) == "function" then
            local ok = pcall(setTranslation, entry.node, entry.x, entry.y, entry.z)
            if ok then restored = restored + 1 end
        end
    end
    return restored
end

function TC:getPlayerDistanceToNode(node)
    local referenceNode = self:getReferenceNode()
    if not isValidNode(referenceNode) or not isValidNode(node) then return nil end
    local px, py, pz = safeWorldPos(referenceNode)
    local tx, ty, tz = safeWorldPos(node)
    if px == nil or tx == nil then return nil end
    return vectorDistance(px, py, pz, tx, ty, tz)
end

function TC:advanceSplineTimeByDistance(spline, splineTime, distance, positiveDirection)
    if not isValidNode(spline) or type(splineTime) ~= "number" then return nil end
    distance = math.max(0, tonumber(distance) or 0)
    if distance <= 0 then return splineTime end

    if type(getSplinePositionWithDistance) == "function" then
        local ok, _, _, _, newTime = pcall(getSplinePositionWithDistance, spline, splineTime, distance, positiveDirection == true, 0.01)
        if ok and type(newTime) == "number" then
            return newTime
        end
    end

    if type(getSplineLength) == "function" then
        local ok, length = pcall(getSplineLength, spline)
        if ok and type(length) == "number" and length > 0.01 then
            local delta = distance / length
            local t = splineTime + (positiveDirection and delta or -delta)
            local isClosed = false
            if type(getIsSplineClosed) == "function" then
                local okClosed, closed = pcall(getIsSplineClosed, spline)
                isClosed = okClosed and closed == true
            end
            if isClosed then
                t = t % 1
                if t < 0 then t = t + 1 end
            else
                t = math.max(0, math.min(1, t))
            end
            return t
        end
    end
    return nil
end

function TC:stopPaceBlocker(silent)
    local pace = self.paceBlocker
    if pace == nil then return false end
    local cleared = false
    local ts = g_currentMission and g_currentMission.trafficSystem
    if type(ts) == "table" and ts.trafficSystemId ~= nil and isValidNode(pace.spline) and type(setTrafficSystemBlockingPositionState) == "function" and type(pace.time) == "number" then
        local ok = pcall(setTrafficSystemBlockingPositionState, ts.trafficSystemId, pace.spline, pace.time, false)
        cleared = ok == true
    end
    if not silent then
        tcDebug("PACE blocker cleared=%s spline=%s time=%s targetSpeed=%.1fkm/h updates=%d", tostring(cleared), tostring(pace.spline), tostring(pace.time), pace.targetSpeedKph or 0, pace.updates or 0)
    end
    self.paceBlocker = nil
    return cleared
end

function TC:beginPaceBlocker(target, targetSpeedKph)
    if target == nil or not isValidNode(target.node) or not self:isTrafficCandidate(target) then
        return false, "invalid traffic target"
    end
    if type(setTrafficSystemBlockingPositionState) ~= "function" then
        return false, "blocking-position API unavailable"
    end
    local ts = g_currentMission and g_currentMission.trafficSystem
    if type(ts) ~= "table" or ts.trafficSystemId == nil then
        return false, "traffic system unavailable"
    end

    local spline, splineTime, resolver = self:findTrafficSplineForNode(target.node)
    if not isValidNode(spline) or type(splineTime) ~= "number" then
        return false, "could not resolve traffic spline"
    end

    local positiveDirection = true
    if type(localDirectionToWorld) == "function" and type(getSplineDirection) == "function" then
        local okF, fx, _, fz = pcall(localDirectionToWorld, target.node, 0, 0, 1)
        local okS, sx, _, sz = pcall(getSplineDirection, spline, splineTime)
        if okF and okS and fx ~= nil and sx ~= nil then
            positiveDirection = ((fx * sx) + (fz * sz)) >= 0
        end
    end

    local blockerTime = self:advanceSplineTimeByDistance(spline, splineTime, self.PACE_BLOCKER_LEAD_DISTANCE, positiveDirection)
    if type(blockerTime) ~= "number" then
        return false, "could not place lead blocker"
    end

    local okSet, err = pcall(setTrafficSystemBlockingPositionState, ts.trafficSystemId, spline, blockerTime, true)
    if not okSet then
        return false, tostring(err)
    end

    local now = g_time or 0
    self.paceBlocker = {
        spline = spline,
        time = blockerTime,
        positiveDirection = positiveDirection,
        targetSpeedKph = targetSpeedKph,
        speedMps = targetSpeedKph / 3.6,
        lastMoveTime = now,
        nextMoveTime = now + self.PACE_BLOCKER_UPDATE_MS,
        updates = 0,
        resolver = resolver
    }
    tcDebug("PACE blocker started spline=%s '%s' time=%.6f dir=%s lead=%.1fm targetSpeed=%.1fkm/h resolver=%s", tostring(spline), safeNodeName(spline), blockerTime, positiveDirection and "+" or "-", self.PACE_BLOCKER_LEAD_DISTANCE, targetSpeedKph, tostring(resolver))
    return true, "native moving blocker started"
end

function TC:updatePaceBlocker(now)
    local pace = self.paceBlocker
    if pace == nil then return end
    if now < (pace.nextMoveTime or 0) then return end

    local ts = g_currentMission and g_currentMission.trafficSystem
    if type(ts) ~= "table" or ts.trafficSystemId == nil or not isValidNode(pace.spline) or type(setTrafficSystemBlockingPositionState) ~= "function" then
        tcWarn("PACE blocker lost traffic system/API; disabling")
        self.paceBlocker = nil
        return
    end

    local elapsedMs = math.max(1, now - (pace.lastMoveTime or now))
    local moveDistance = (pace.speedMps or 0) * elapsedMs / 1000
    local newTime = self:advanceSplineTimeByDistance(pace.spline, pace.time, moveDistance, pace.positiveDirection)
    if type(newTime) ~= "number" then
        tcWarn("PACE could not advance blocker along spline; clearing")
        self:stopPaceBlocker(false)
        return
    end

    pcall(setTrafficSystemBlockingPositionState, ts.trafficSystemId, pace.spline, pace.time, false)
    local okSet, err = pcall(setTrafficSystemBlockingPositionState, ts.trafficSystemId, pace.spline, newTime, true)
    if not okSet then
        tcWarn("PACE failed moving blocker: %s", tostring(err))
        self.paceBlocker = nil
        return
    end

    pace.time = newTime
    pace.lastMoveTime = now
    pace.nextMoveTime = now + self.PACE_BLOCKER_UPDATE_MS
    pace.updates = (pace.updates or 0) + 1
end

function TC:getTrafficVehiclesRoots(forceRefresh)
    local now=g_time or 0
    if not forceRefresh and now < (self.nextTrafficRootRefresh or 0) then
        local roots=self.trafficVehiclesRootsCache or {}
        local validCache=#roots > 0
        for _,root in ipairs(roots) do
            if not isValidNode(root) then validCache=false break end
        end
        if validCache then return roots end
    end
    if type(getRootNode) ~= "function" then return {} end
    local okRoot, sceneRoot = pcall(getRootNode)
    if not okRoot or not isValidNode(sceneRoot) then return {} end
    local roots={}
    for i=0,safeChildCount(sceneRoot)-1 do
        local child=safeChildAt(sceneRoot,i)
        if isValidNode(child) and safeNodeName(child)=="TrafficSystemVehicles" then
            roots[#roots+1]=child
        end
    end
    self.trafficVehiclesRootCache=roots[1]
    self.trafficVehiclesRootsCache=roots
    self.trafficVehiclesRootSetCache={}
    for _,root in ipairs(roots) do self.trafficVehiclesRootSetCache[root]=true end
    self.nextTrafficRootRefresh=now+self.TRAFFIC_ROOT_REFRESH_MS
    self.nextTrafficNodeRefresh=0
    return roots
end

function TC:getTrafficVehiclesRoot()
    return self:getTrafficVehiclesRoots()[1]
end

function TC:getTrafficVehiclesRootSet()
    self:getTrafficVehiclesRoots()
    return self.trafficVehiclesRootSetCache or {}
end

function TC:getTrafficVehicleNodes(forceRefresh)
    local now=g_time or 0
    local cached=self.trafficVehicleNodesCache or {}
    if not forceRefresh and now < (self.nextTrafficNodeRefresh or 0) then return cached end
    local nodes,seen={},{}
    for _,trafficRoot in ipairs(self:getTrafficVehiclesRoots()) do
        for i=0,safeChildCount(trafficRoot)-1 do
            local node=safeChildAt(trafficRoot,i)
            if isValidNode(node) and not seen[node] then
                seen[node]=true
                nodes[#nodes+1]=node
            end
        end
    end
    self.trafficVehicleNodesCache=nodes
    self.nextTrafficNodeRefresh=now+self.TRAFFIC_NODE_REFRESH_MS
    return nodes
end

function TC:getTrafficVehicleEntries(referenceNode)
    local px, py, pz = safeWorldPos(referenceNode)
    local entries = {}
    for _,node in ipairs(self:getTrafficVehicleNodes()) do
        if isValidNode(node) then
            local x,y,z=safeWorldPos(node)
            if x ~= nil then
                local distance=(px ~= nil) and vectorDistance(px,py,pz,x,y,z) or math.huge
                local name=self.trafficVehicleNameCache[node]
                if name == nil then
                    name=safeNodeName(node)
                    self.trafficVehicleNameCache[node]=name
                end
                entries[#entries+1]={
                    node=node,name=name,x=x,y=y,z=z,distance=distance,
                    isTrafficSystemVehicle=true,trafficContainerDepth=0
                }
            end
        end
    end
    return entries
end

function TC:resolveNativeTrafficSpline(node, directionMultiplier, maxDistance)
    if not isValidNode(node) or type(findTrafficSystemBlockingPositionInformation) ~= "function" then return nil, nil end
    local ts = g_currentMission and g_currentMission.trafficSystem
    if type(ts) ~= "table" or ts.trafficSystemId == nil then return nil, nil end
    local x, y, z = safeWorldPos(node)
    if x == nil or type(localDirectionToWorld) ~= "function" then return nil, nil end
    local okDir, dx, dy, dz = pcall(localDirectionToWorld, node, 0, 0, directionMultiplier or 1)
    if not okDir or dx == nil then return nil, nil end
    local okFind, spline, splineTime = pcall(findTrafficSystemBlockingPositionInformation, ts.trafficSystemId, x, y, z, dx, dy, dz, maxDistance or self.SPLINE_RESOLVE_DISTANCE)
    if okFind and isValidNode(spline) and type(splineTime) == "number" then
        return spline, splineTime
    end
    return nil, nil
end

function TC:getDirectionOnSpline(node, spline, splineTime)
    if not isValidNode(node) or not isValidNode(spline) or type(splineTime) ~= "number" then return nil, nil end
    if type(localDirectionToWorld) ~= "function" or type(getSplineDirection) ~= "function" then return nil, nil end
    local okF, fx, _, fz = pcall(localDirectionToWorld, node, 0, 0, 1)
    local okS, sx, _, sz = pcall(getSplineDirection, spline, splineTime)
    if not okF or not okS or fx == nil or sx == nil then return nil, nil end
    local fl = math.sqrt(fx*fx + fz*fz)
    local sl = math.sqrt(sx*sx + sz*sz)
    if fl < 0.0001 or sl < 0.0001 then return nil, nil end
    local dot = (fx/fl)*(sx/sl) + (fz/fl)*(sz/sl)
    return dot >= 0, dot
end

function TC:getVehicleHeadingDot(firstNode, secondNode)
    if not isValidNode(firstNode) or not isValidNode(secondNode)
        or type(localDirectionToWorld) ~= "function" then return nil end
    local okA,ax,_,az=pcall(localDirectionToWorld,firstNode,0,0,1)
    local okB,bx,_,bz=pcall(localDirectionToWorld,secondNode,0,0,1)
    if not okA or not okB or ax == nil or bx == nil then return nil end
    local aLength=math.sqrt(ax*ax+az*az)
    local bLength=math.sqrt(bx*bx+bz*bz)
    if aLength < 0.0001 or bLength < 0.0001 then return nil end
    return (ax*bx+az*bz)/(aLength*bLength)
end

function TC:getPlayerTrafficCorridor()
    local referenceNode = self:getReferenceNode()
    if not isValidNode(referenceNode) then return nil end

    local cached = self.playerSplineCache
    if cached ~= nil and isValidNode(cached.spline) and type(getClosestSplinePosition) == "function" then
        local x, y, z = safeWorldPos(referenceNode)
        if x ~= nil then
            local ok, sx, sy, sz, st = pcall(getClosestSplinePosition, cached.spline, x, y, z, 0.05)
            if ok and type(st) == "number" and sx ~= nil then
                local dx, dz = x - sx, z - sz
                local lateral = math.sqrt(dx*dx + dz*dz)
                if lateral <= self.SAME_SPLINE_TOLERANCE + 0.75 then
                    local _, headingDot = self:getDirectionOnSpline(referenceNode, cached.spline, st)
                    if headingDot == nil or math.abs(headingDot) >= 0.45 then
                        cached.time = st
                        return {
                            referenceNode=referenceNode,
                            currentSpline=cached.spline,
                            currentTime=st,
                            resolverDirection=cached.resolverDirection or "cached",
                            forwardSpline=cached.resolverDirection == "forward" and cached.spline or nil,
                            reverseSpline=cached.resolverDirection == "reverseFallback" and cached.spline or nil
                        }
                    end
                end
            end
        end
        self.playerSplineCache = nil
    end

    local currentSpline, currentTime, resolverDirection = self:resolveNativeTrafficSpline(referenceNode, 1, self.SPLINE_RESOLVE_DISTANCE)
    if not isValidNode(currentSpline) or type(currentTime) ~= "number" then
        currentSpline, currentTime = self:resolveNativeTrafficSpline(referenceNode, -1, self.SPLINE_RESOLVE_DISTANCE)
        resolverDirection = "reverseFallback"
    else
        resolverDirection = "forward"
    end

    if not isValidNode(currentSpline) or type(currentTime) ~= "number" then return nil end
    self.playerSplineCache = {spline=currentSpline, time=currentTime, resolverDirection=resolverDirection}
    return {
        referenceNode=referenceNode,
        currentSpline=currentSpline,
        currentTime=currentTime,
        resolverDirection=resolverDirection,
        forwardSpline=resolverDirection == "forward" and currentSpline or nil,
        reverseSpline=resolverDirection == "reverseFallback" and currentSpline or nil
    }
end

function TC:getPlayerContextForSpline(corridor, spline)
    if corridor == nil or not isValidNode(spline) then return nil end
    if corridor.currentSpline ~= spline or type(corridor.currentTime) ~= "number" then
        return nil
    end

    local playerTime = corridor.currentTime
    local positive, dot = self:getDirectionOnSpline(corridor.referenceNode, spline, playerTime)
    if positive == nil or dot == nil or math.abs(dot) < self.MIN_SPLINE_ALIGNMENT_DOT then return nil end
    return {time=playerTime, positiveDirection=positive, dot=dot}
end

function TC:getSplineMeta(spline)
    self.splineMetaCache = self.splineMetaCache or {}
    local meta = self.splineMetaCache[spline]
    if meta ~= nil then return meta end
    meta = {length=nil, closed=false}
    if type(getSplineLength) == "function" then
        local ok, length = pcall(getSplineLength, spline)
        if ok and type(length) == "number" then meta.length = length end
    end
    if type(getIsSplineClosed) == "function" then
        local ok, closed = pcall(getIsSplineClosed, spline)
        meta.closed = ok and closed == true
    end
    self.splineMetaCache[spline] = meta
    return meta
end

function TC:getDirectedSplineTimeDelta(spline, fromTime, toTime, positiveDirection)
    if type(fromTime) ~= "number" or type(toTime) ~= "number" then return nil end
    local meta = self:getSplineMeta(spline)
    local closed = meta.closed == true
    local delta
    if positiveDirection then
        delta = toTime - fromTime
        if closed and delta < 0 then delta = delta + 1 end
    else
        delta = fromTime - toTime
        if closed and delta < 0 then delta = delta + 1 end
    end
    if not closed and delta < -0.000001 then return nil end
    if delta < 0 then delta = 0 end
    return delta, closed
end

function TC:getSplineRoadDistance(spline, fromTime, toTime, positiveDirection, maxDistance)
    if not isValidNode(spline) or type(getSplinePosition) ~= "function" then return nil end
    local delta, closed = self:getDirectedSplineTimeDelta(spline, fromTime, toTime, positiveDirection)
    if delta == nil then return nil end
    if delta <= 0.0000001 then return 0 end

    local meta = self:getSplineMeta(spline)
    local approx = (meta.length or 200) * delta
    local spacing = self.SPLINE_SAMPLE_SPACING or 8.0
    local samples = math.max(2, math.min(self.SPLINE_MAX_SAMPLES, math.ceil(math.max(approx, 10) / spacing)))
    local signedDelta = positiveDirection and delta or -delta
    local total = 0
    local lastX, lastY, lastZ = nil, nil, nil
    for i = 0, samples do
        local t = fromTime + signedDelta * (i / samples)
        if closed then
            t = t % 1
            if t < 0 then t = t + 1 end
        else
            t = math.max(0, math.min(1, t))
        end
        local ok, x, y, z = pcall(getSplinePosition, spline, t)
        if not ok or x == nil then return nil end
        if lastX ~= nil then
            total = total + vectorDistance(x, y, z, lastX, lastY, lastZ)
            if maxDistance ~= nil and total > maxDistance + 8 then return total end
        end
        lastX, lastY, lastZ = x, y, z
    end
    return total
end

function TC:getKnownSplineTimeForNode(node, spline)
    if not isValidNode(node) or not isValidNode(spline) or type(getClosestSplinePosition) ~= "function" then return nil end
    local x, y, z = safeWorldPos(node)
    if x == nil then return nil end
    local ok, sx, sy, sz, splineTime = pcall(getClosestSplinePosition, spline, x, y, z, 0.05)
    if not ok or type(splineTime) ~= "number" then return nil end
    local offSpline = vectorDistance(x, y, z, sx, sy, sz)
    if offSpline > self.SPLINE_RESOLVE_DISTANCE + 2.0 then return nil end
    return splineTime, offSpline
end

function TC:getStrictSplineTimeForPosition(spline, x, y, z)
    if not isValidNode(spline) or x == nil or type(getClosestSplinePosition) ~= "function" then return nil end
    local ok, sx, sy, sz, splineTime = pcall(getClosestSplinePosition, spline, x, y, z, 0.05)
    if not ok or type(splineTime) ~= "number" or sx == nil then return nil end
    local dx, dz = x - sx, z - sz
    local lateral = math.sqrt(dx*dx + dz*dz)
    if lateral > (self.SAME_SPLINE_TOLERANCE or 1.35) then return nil end
    return splineTime, lateral
end


function TC:buildSplineTrafficCandidates(autoVisual, now)
    local corridor = self:getPlayerTrafficCorridor()
    if corridor == nil then return {}, nil end

    local entries = self:getTrafficVehicleEntries(corridor.referenceNode)
    local candidates = {}
    autoVisual.tracks = autoVisual.tracks or {}
    local seen = {}
    local lookAhead = autoVisual.scanRadius or self.DEFAULT_LOOK_AHEAD
    local playerContext = self:getPlayerContextForSpline(corridor, corridor.currentSpline)
    if playerContext == nil then return {}, corridor end

    for _, target in ipairs(entries) do
        if target.distance <= lookAhead + 1.0 and not self:isRearmBlocked(target, corridor) then
            local splineTime = self:getStrictSplineTimeForPosition(corridor.currentSpline, target.x, target.y, target.z)
            if type(splineTime) == "number" then
                local trafficPositive,trafficSplineDot = self:getDirectionOnSpline(target.node,corridor.currentSpline,splineTime)
                local directHeadingDot=self:getVehicleHeadingDot(corridor.referenceNode,target.node)
                local aligned=trafficSplineDot ~= nil and math.abs(trafficSplineDot) >= self.MIN_SPLINE_ALIGNMENT_DOT
                local directOncoming=directHeadingDot ~= nil and directHeadingDot <= self.MAX_ONCOMING_HEADING_DOT
                local splineOncoming=aligned and trafficPositive ~= playerContext.positiveDirection
                if splineOncoming then
                    local roadDistance = self:getSplineRoadDistance(corridor.currentSpline, playerContext.time, splineTime, playerContext.positiveDirection, lookAhead)
                    if roadDistance ~= nil and roadDistance <= lookAhead then
                        seen[target.node] = true
                        local track = autoVisual.tracks[target.node]
                        if track == nil then
                            track = {lastTime=now,lastSeen=now,lastX=target.x,lastY=target.y,lastZ=target.z,lastRoadDistance=roadDistance,worldSpeedMps=0,closingSpeedMps=0}
                            autoVisual.tracks[target.node] = track
                        else
                            local elapsedSec = math.max(0.001, (now - (track.lastTime or now)) / 1000)
                            track.worldSpeedMps = vectorDistance(target.x, target.y, target.z, track.lastX, track.lastY, track.lastZ) / elapsedSec
                            track.closingSpeedMps = ((track.lastRoadDistance or roadDistance) - roadDistance) / elapsedSec
                        end
                        track.lastSeen=now
                        track.lastTime=now
                        track.lastX,track.lastY,track.lastZ=target.x,target.y,target.z
                        track.lastRoadDistance=roadDistance

                        local emergency = roadDistance <= math.min(autoVisual.triggerRadius or self.DEFAULT_TRIGGER_DISTANCE, self.EMERGENCY_RADIUS)
                        local moving = (track.worldSpeedMps or 0) >= self.MIN_WORLD_SPEED_MPS
                        local closing = (track.closingSpeedMps or 0) >= self.MIN_CLOSING_SPEED_MPS
                        -- Direct heading gives an immediate straight-road decision. On bends,
                        -- the shared spline and a measured reduction in road distance confirm
                        -- the approach without requiring both vehicles to face each other yet.
                        local bendConfirmed=not directOncoming and moving and closing
                        if (directOncoming and emergency) or (moving and closing) then
                            target.spline=corridor.currentSpline
                            target.splineTime=splineTime
                            target.roadDistance=roadDistance
                            target.distance=roadDistance
                            target.playerSplineTime=playerContext.time
                            target.playerPositiveDirection=playerContext.positiveDirection
                            target.trafficPositiveDirection=trafficPositive
                            target.trafficSplineAlignment=trafficSplineDot
                            target.directHeadingDot=directHeadingDot
                            target.bendConfirmed=bendConfirmed
                            target.track=track
                            candidates[#candidates+1]=target
                        end
                    end
                end
            end
        end
    end

    for node, track in pairs(autoVisual.tracks) do
        if not seen[node] and now - (track.lastSeen or now) >= self.TRACK_FORGET_MS then
            autoVisual.tracks[node] = nil
        end
    end
    return candidates, corridor
end

function TC:beginVisualShift(target, offset, targetSpeedKph, releaseDistance)
    if target == nil or not isValidNode(target.node) or not self:isTrafficCandidate(target) then
        return false, "invalid traffic target"
    end
    if self.visualShift ~= nil then self:restoreVisualShift(false) end
    if self.paceBlocker ~= nil then self:stopPaceBlocker(true) end

    local root = target.node
    local count = safeChildCount(root)
    local children, skipped = {}, {}
    for i = 0, count - 1 do
        local child = safeChildAt(root, i)
        if isValidNode(child) then
            local include, reason = self:isVisualChildCandidate(child)
            local x, y, z = safeLocalPos(child)
            if include and x ~= nil then
                table.insert(children, {node=child, name=safeNodeName(child), x=x, y=y, z=z})
            else
                table.insert(skipped, {node=child, name=safeNodeName(child), reason=reason, rigid=safeRigidBodyType(child)})
            end
        end
    end
    if #children == 0 then
        tcDebug("Courtesy found no safe direct child nodes on traffic root=%s '%s'; childCount=%d", tostring(root), target.name, count)
        return false, "no safe visual children"
    end

    local collisionNodes = self:collectCollisionOffsetNodes(root)
    local rootShiftMode = false
    local collisionSuppressionMode = false
    local suppressedCollisionEntry = nil
    for _, entry in ipairs(collisionNodes) do
        if entry.isTrafficRoot and entry.kind == "trafficRigidBody" and entry.collisionFilterMask ~= nil then
            collisionSuppressionMode = true
            suppressedCollisionEntry = entry
            break
        end
    end

    local wrapper = nil
    local wrapperMode = false
    if not rootShiftMode and type(createTransformGroup) == "function" and type(link) == "function" then
        local okCreate, created = pcall(createTransformGroup, "DerwenCourtesyVisualOffset")
        if okCreate and isValidNode(created) then
            wrapper = created
            local okLinkRoot = pcall(link, root, wrapper)
            if okLinkRoot and safeParent(wrapper) == root then
                local moved = {}
                local allLinked = true
                for _, entry in ipairs(children) do
                    local okLink = pcall(link, wrapper, entry.node)
                    if okLink and safeParent(entry.node) == wrapper then
                        table.insert(moved, entry)
                    else
                        allLinked = false
                        break
                    end
                end
                if allLinked and #moved == #children then
                    wrapperMode = true
                    pcall(setTranslation, wrapper, 0, 0, 0)
                else
                    for _, entry in ipairs(moved) do
                        if isValidNode(entry.node) then pcall(link, root, entry.node) end
                    end
                end
            end
            if not wrapperMode then
                if isValidNode(wrapper) and type(delete) == "function" then pcall(delete, wrapper) end
                wrapper = nil
            end
        end
    end

    local now = g_time or 0
    local playerDistance = self:getPlayerDistanceToNode(root) or math.huge
    self.visualShift = {
        root=root,
        name=target.name,
        targetOffset=offset,
        currentOffset=0,
        children=children,
        wrapper=wrapper,
        wrapperMode=wrapperMode,
        startTime=now,
        state="pullIn",
        transitionStart=now,
        transitionFrom=0,
        transitionTo=offset,
        transitionDuration=self.PULL_IN_MS,
        releaseDistance=releaseDistance,
        passCloseDistance=self.DEFAULT_PASS_CLOSE_DISTANCE,
        minPlayerDistance=playerDistance,
        hasBeenClose=playerDistance <= self.DEFAULT_PASS_CLOSE_DISTANCE,
        maxEndTime=now+self.SAFETY_RECHECK_MS,
        reapplies=0,
        lastLog=now,
        lastSpeedSampleTime=now,
        lastRootX=target.x,
        lastRootY=target.y,
        lastRootZ=target.z,
        measuredSpeedKph=0,
        encounterSpline=target.spline,
        encounterPlayerPositiveDirection=target.playerPositiveDirection,
        encounterStartRoadDistance=target.roadDistance,
        splinePassed=false,
        nextRouteReleaseCheck=now,
        routeReleaseAvailable=false,
        nextDistanceCheck=now,
        cachedPlayerDistance=playerDistance,
        lastAppliedOffset=nil,
        collisionNodes=collisionNodes,
        rootShiftMode=rootShiftMode,
        collisionSuppressionMode=collisionSuppressionMode,
        suppressedCollisionEntry=suppressedCollisionEntry,
        collisionSuppressed=false,
        rootAppliedDx=0,
        rootAppliedDz=0,
        rootShiftedX=nil,
        rootShiftedZ=nil,
        rootShiftApplies=0,
        rootNativeResets=0,
        collisionLastAppliedOffset=nil,
        collisionReapplies=0,
        collisionNativeResets=0,
        convoyFollowers={},
        nextCollisionVerify=now
    }
    if self.visualShift.lastRootX == nil then
        self.visualShift.lastRootX, self.visualShift.lastRootY, self.visualShift.lastRootZ = safeWorldPos(root)
    end

    local paceOk, paceResult = self:beginPaceBlocker(target, targetSpeedKph)
    self.visualShift.paceStarted = paceOk
    self.visualShift.paceResult = paceResult

    tcDebug("=== COURTESY VISUAL + COLLISION SHIFT TRIGGERED ===")
    tcDebug("VISUAL root=%s '%s' safeChildren=%d offset=%.3fm pullIn=%.1fs targetSpeed=%.1fkm/h releaseDistance=%.1fm mode=%s", tostring(root), target.name, #children, offset, self.PULL_IN_MS/1000, targetSpeedKph, releaseDistance, collisionSuppressionMode and "visual+suppressedCollision" or (wrapperMode and "wrapper" or "perChild"))
    tcDebug("VISUAL pace=%s (%s); release prefers spline pass detection and %.1fm road-distance separation behind the player", tostring(paceOk), tostring(paceResult), releaseDistance)
    if #collisionNodes > 0 then
        for _, entry in ipairs(collisionNodes) do
            tcDebug("COLLISION target child[%d]=%s '%s' local=(%.3f,%.3f,%.3f) rigid=%s filter=%s children=%d", entry.index or -1, tostring(entry.node), entry.name, entry.x, entry.y, entry.z, tostring(entry.rigid), tostring(entry.collisionFilterGroup), entry.childCount or 0)
        end
    else
        tcWarn("No traffic collision child nodes found on '%s'; courtesy will be visual-only for this asset.", target.name)
    end
    local suppressionOk = self:setCourtesyCollisionSuppressed(self.visualShift, true)
    if collisionSuppressionMode and not suppressionOk then
        self:restoreVisualShift(true)
        tcWarn("Could not suppress centred native collision for '%s'; courtesy manoeuvre cancelled.", target.name)
        return false, "native traffic collision could not be suppressed"
    end
    self:applyVisualShift()
    self:applyCollisionShift()
    return true, string.format("%d visual children; %d collision nodes; mode=%s pace=%s", #children, #collisionNodes, collisionSuppressionMode and "visual+suppressedCollision" or (wrapperMode and "wrapper" or "perChild"), tostring(paceOk))
end

function TC:applyVisualShift()
    local shift = self.visualShift
    if shift == nil then return false end
    if shift.rootShiftMode then return self:applyRootShift() end
    local offset = shift.currentOffset or 0
    local applied = 0
    if shift.wrapperMode and isValidNode(shift.wrapper) and type(setTranslation) == "function" then
        local ok = pcall(setTranslation, shift.wrapper, offset, 0, 0)
        if ok then applied = #(shift.children or {}) end
    else
        for _, entry in ipairs(shift.children or {}) do
            if isValidNode(entry.node) and type(setTranslation) == "function" then
                local ok = pcall(setTranslation, entry.node, entry.x + offset, entry.y, entry.z)
                if ok then applied = applied + 1 end
            end
        end
    end
    if applied > 0 then
        shift.lastAppliedOffset = offset
        shift.reapplies = (shift.reapplies or 0) + 1
    end
    return applied > 0
end

function TC:startVisualRelease(reason)
    local shift = self.visualShift
    if shift == nil or shift.state == "release" then return false end
    local now = g_time or 0
    if self.paceBlocker ~= nil then self:stopPaceBlocker(false) end
    shift.state = "release"
    shift.transitionStart = now
    shift.transitionFrom = shift.currentOffset or 0
    shift.transitionTo = 0
    shift.transitionDuration = self.PULL_OUT_MS
    shift.releaseReason = reason or "release"
    tcDebug("VISUAL release started reason=%s distance=%.1fm currentOffset=%.3fm pullOut=%.1fs", tostring(shift.releaseReason), self:getPlayerDistanceToNode(shift.root) or -1, shift.currentOffset or 0, self.PULL_OUT_MS/1000)
    return true
end

function TC:updateVisualTransition(now)
    local shift = self.visualShift
    if shift == nil then return false end
    local duration = math.max(1, shift.transitionDuration or 1)
    local u = math.max(0, math.min(1, (now - (shift.transitionStart or now)) / duration))
    local eased = u * u * (3 - 2 * u)
    shift.currentOffset = (shift.transitionFrom or 0) + ((shift.transitionTo or 0) - (shift.transitionFrom or 0)) * eased
    if u >= 1 then
        shift.currentOffset = shift.transitionTo or 0
        if shift.state == "pullIn" then
            shift.state = "holding"
            tcDebug("VISUAL pull-in complete on '%s' at %.3fm offset", shift.name, shift.currentOffset)
        elseif shift.state == "release" then
            return true
        end
    end
    return false
end

function TC:restoreVisualShift(silent)
    local shift = self.visualShift
    if shift == nil then
        if self.paceBlocker ~= nil then self:stopPaceBlocker(silent) end
        return false
    end
    if self.paceBlocker ~= nil then self:stopPaceBlocker(silent) end
    local convoyRestored=self:restoreConvoyFollowers(shift,silent)
    local collisionRestored = self:restoreCollisionShift(shift)
    local restored = 0
    if shift.rootShiftMode then
        shift.currentOffset = 0
        if self:applyRootShift() then restored = 1 end
    elseif shift.wrapperMode and isValidNode(shift.wrapper) then
        if type(setTranslation) == "function" then pcall(setTranslation, shift.wrapper, 0, 0, 0) end
        if type(link) == "function" and isValidNode(shift.root) then
            for _, entry in ipairs(shift.children or {}) do
                if isValidNode(entry.node) then
                    local ok = pcall(link, shift.root, entry.node)
                    if ok then restored = restored + 1 end
                end
            end
        end
        if isValidNode(shift.wrapper) and type(delete) == "function" then pcall(delete, shift.wrapper) end
    else
        for _, entry in ipairs(shift.children or {}) do
            if isValidNode(entry.node) and type(setTranslation) == "function" then
                local ok = pcall(setTranslation, entry.node, entry.x, entry.y, entry.z)
                if ok then restored = restored + 1 end
            end
        end
    end
    if not silent then
        tcDebug("=== COURTESY VISUAL + COLLISION SHIFT COMPLETE ===")
        tcDebug("VISUAL restored %d/%d child nodes for root=%s '%s' reason=%s after %d reapplications mode=%s", restored, #(shift.children or {}), tostring(shift.root), shift.name, tostring(shift.releaseReason), shift.reapplies or 0, shift.collisionSuppressionMode and "visual+suppressedCollision" or (shift.wrapperMode and "wrapper" or "perChild"))
        tcDebug("COLLISION restored %d/%d node(s); applies=%d nativeResets=%d", collisionRestored, #(shift.collisionNodes or {}), shift.collisionReapplies or 0, shift.collisionNativeResets or 0)
        tcDebug("CONVOY restored %d follower visual node(s)",convoyRestored)
    end
    self:setCourtesyCollisionSuppressed(shift, false)
    if not silent and self.enabled then self:addRearmGuard(shift) end
    self.visualShift = nil
    return restored > 0
end

function TC:findTrafficSplineForNode(node)
    if not isValidNode(node) or g_currentMission == nil then
        return nil, nil, nil
    end

    local ts = g_currentMission.trafficSystem
    if type(ts) ~= "table" or ts.trafficSystemId == nil then
        return nil, nil, nil
    end

    local x, y, z = safeWorldPos(node)
    if x == nil then
        return nil, nil, nil
    end

    if type(findTrafficSystemBlockingPositionInformation) == "function" then
        local okDir, fx, fy, fz = pcall(localDirectionToWorld, node, 0, 0, 1)
        if okDir then
            local okFind, spline, splineTime = pcall(
                findTrafficSystemBlockingPositionInformation,
                ts.trafficSystemId, x, y, z, fx, fy, fz, 3
            )
            if okFind and isValidNode(spline) then
                return spline, splineTime, "nativeBlockerResolver"
            end
        end
    end

    if not isValidNode(ts.rootNodeId) or I3DUtil == nil or type(I3DUtil.iterateRecursively) ~= "function" then
        return nil, nil, nil
    end

    local bestSpline, bestTime, bestDistance = nil, nil, math.huge
    I3DUtil.iterateRecursively(ts.rootNodeId, function(candidate)
        local isSpline = false
        if I3DUtil.getIsSpline ~= nil then
            local okSpline, result = pcall(I3DUtil.getIsSpline, candidate)
            isSpline = okSpline and result == true
        end
        if isSpline and type(getClosestSplinePosition) == "function" then
            local okClosest, sx, sy, sz, st = pcall(getClosestSplinePosition, candidate, x, y, z, 0.05)
            if okClosest and sx ~= nil then
                local d = vectorDistance(x, y, z, sx, sy, sz)
                if d < bestDistance then
                    bestDistance = d
                    bestSpline = candidate
                    bestTime = st
                end
            end
        end
    end, true)

    if bestSpline ~= nil then
        return bestSpline, bestTime, string.format("closestSpline %.3fm", bestDistance)
    end

    return nil, nil, nil
end


function TC:update(dt)
    local now = g_time or 0
    if not self.hornHookInstalled and now >= (self.nextHornHookRetry or 0) then
        self.nextHornHookRetry=now+2000
        self:installHornHook()
    end
    self:pollLocalHorn(now)
    local shift = self.visualShift
    if shift ~= nil then
        if not isValidNode(shift.root) then
            if self.paceBlocker ~= nil then self:stopPaceBlocker(true) end
            self.visualShift = nil
        else
            self:updatePaceBlocker(now)

            if now >= (shift.nextDistanceCheck or 0) then
                shift.nextDistanceCheck = now + self.DISTANCE_CHECK_MS
                shift.cachedPlayerDistance = self:getPlayerDistanceToNode(shift.root)
            end
            local distance = shift.cachedPlayerDistance
            local routeReleaseAvailable = shift.routeReleaseAvailable == true

            if shift.state ~= "release" and isValidNode(shift.encounterSpline) and now >= (shift.nextRouteReleaseCheck or 0) then
                shift.nextRouteReleaseCheck = now + self.ROUTE_RELEASE_CHECK_MS
                local playerNode = self:getReferenceNode()
                local playerTime = self:getKnownSplineTimeForNode(playerNode, shift.encounterSpline)
                local npcTime = self:getKnownSplineTimeForNode(shift.root, shift.encounterSpline)
                if type(playerTime) == "number" and type(npcTime) == "number" and shift.encounterPlayerPositiveDirection ~= nil then
                    routeReleaseAvailable = true
                    shift.routeReleaseAvailable = true
                    local ahead = self:getSplineRoadDistance(shift.encounterSpline, playerTime, npcTime, shift.encounterPlayerPositiveDirection, shift.releaseDistance + 30)
                    local behind = self:getSplineRoadDistance(shift.encounterSpline, playerTime, npcTime, not shift.encounterPlayerPositiveDirection, shift.releaseDistance + 30)
                    local closeThreshold = shift.passCloseDistance or self.DEFAULT_PASS_CLOSE_DISTANCE
                    if ahead ~= nil and ahead <= closeThreshold then shift.hasBeenClose = true end
                    if ahead == nil and behind ~= nil then
                        shift.splinePassed = true
                    elseif behind ~= nil and behind <= closeThreshold and (ahead == nil or behind < ahead) then
                        shift.splinePassed = true
                        shift.hasBeenClose = true
                    end
                    shift.lastAheadRoadDistance = ahead
                    shift.lastBehindRoadDistance = behind
                    if shift.splinePassed and behind ~= nil and behind >= (shift.releaseDistance or self.DEFAULT_RELEASE_DISTANCE) then
                        self:startVisualRelease("passed and separated along traffic spline")
                    end
                end
            end

            if distance ~= nil then
                shift.minPlayerDistance = math.min(shift.minPlayerDistance or distance, distance)
                if distance <= (shift.passCloseDistance or self.DEFAULT_PASS_CLOSE_DISTANCE) then shift.hasBeenClose = true end
                if shift.state ~= "release" and not routeReleaseAvailable and shift.hasBeenClose and distance >= (shift.releaseDistance or self.DEFAULT_RELEASE_DISTANCE) and distance >= (shift.minPlayerDistance or distance) + 3.0 then
                    self:startVisualRelease("passed and separated")
                end
            end

            if shift.state ~= "release" and now >= (shift.maxEndTime or math.huge) then
                local keepDistance = math.max((shift.releaseDistance or self.DEFAULT_RELEASE_DISTANCE) + 5.0, 30.0)
                if distance ~= nil and distance <= keepDistance then
                    shift.maxEndTime = now + self.SAFETY_RECHECK_MS
                    tcDebug("Safety timeout deferred while player remains %.1fm from '%s'", distance, shift.name)
                else
                    self:startVisualRelease("safety timeout")
                end
            end

            if now - (shift.lastSpeedSampleTime or now) >= 500 then
                local rx, ry, rz = safeWorldPos(shift.root)
                if rx ~= nil then
                    local elapsed = math.max(1, now - (shift.lastSpeedSampleTime or now))
                    shift.measuredSpeedKph = vectorDistance(rx, ry, rz, shift.lastRootX, shift.lastRootY, shift.lastRootZ) / (elapsed / 1000) * 3.6
                    shift.lastRootX, shift.lastRootY, shift.lastRootZ = rx, ry, rz
                    shift.lastSpeedSampleTime = now
                end
            end

            local releaseFinished = self:updateVisualTransition(now)
            local needsApply = not shift.wrapperMode or shift.lastAppliedOffset == nil or math.abs((shift.currentOffset or 0) - (shift.lastAppliedOffset or 0)) >= 0.0005
            if needsApply then
                self:applyVisualShift()
            end
            -- Native traffic updates can restore their kinematic collision body every frame.
            -- Reapply after the visual transition so standard-map collision geometry follows the car.
            self:applyCollisionShift()
            if shift.collisionSuppressionMode then self:setCourtesyCollisionSuppressed(shift, true) end
            for _,follower in ipairs(shift.convoyFollowers or {}) do
                self:applyConvoyFollower(follower,shift.currentOffset or 0)
            end
            self:verifyCollisionShift(now)
            if releaseFinished then self:restoreVisualShift(false) end
        end
    end

    local auto = self.autoVisual
    if self.enabled and auto ~= nil and self.visualShift == nil and now >= (auto.nextScan or 0) then
        auto.nextScan = now + self.SCAN_INTERVAL_MS
        auto.scanCount = (auto.scanCount or 0) + 1
        local candidates = self:buildSplineTrafficCandidates(auto, now)
        local bestTarget, bestTrack, bestPriority = nil, nil, -math.huge
        for _, target in ipairs(candidates or {}) do
            local track = target.track
            local baseTrigger = auto.triggerRadius or self.DEFAULT_TRIGGER_DISTANCE
            local extra = 0
            if track ~= nil and (track.closingSpeedMps or 0) > 5.0 then
                extra = math.min(self.MAX_ADAPTIVE_EXTRA_RADIUS, ((track.closingSpeedMps or 0) - 5.0) * 0.75)
            end
            local effectiveTrigger = math.min(baseTrigger + extra, baseTrigger + self.MAX_ADAPTIVE_EXTRA_RADIUS)
            local emergency = target.roadDistance <= math.min(baseTrigger, self.EMERGENCY_RADIUS)
            if emergency or target.roadDistance <= effectiveTrigger then
                local closing = math.max((track and track.closingSpeedMps) or 0.1, 0.1)
                local priority = (emergency and 100000 or 50000) - (target.roadDistance / closing) * 100 - target.roadDistance
                if priority > bestPriority then
                    bestPriority=priority
                    bestTarget=target
                    bestTrack=track
                end
            end
        end
        if bestTarget ~= nil then
            local ok, result = self:beginVisualShift(bestTarget, auto.offset, auto.targetSpeedKph, auto.releaseDistance)
            if ok then
                if bestTrack ~= nil then bestTrack.triggered = true end
                local followers=self:beginConvoyFollowers(bestTarget,candidates)
                tcDebug("Courtesy triggered: %s at %.1fm (%s); convoyFollowers=%d", bestTarget.name, bestTarget.roadDistance or -1, tostring(result),followers)
            end
        end
    end
end

addModEventListener(DerwenTrafficCourtesy)
