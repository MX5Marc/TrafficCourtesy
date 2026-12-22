-- Traffic incident detection with optional Advanced Damage System integration.
-- No force, money or insurance mutations.
-- Overlap queries identify vehicle-level regions, not actual PhysX contacts.
DerwenTrafficIncidents = {}
local TI = DerwenTrafficIncidents
TI.VERSION = "1.0.0.0"
TI.API_VERSION = 1
TI.incidentListeners = TI.incidentListeners or {}
TI.SAMPLE_MS = 100
TI.REARM_MS = 1500
TI.SAME_INCIDENT_GUARD_MS = 600
TI.MAX_HISTORY = 100
TI.DEFAULT_MIN_SPEED_KPH = 5
TI.MIN_SPEED_OPTIONS_KPH = {0, 2, 5, 10, 15, 20, 30, 50}
TI.ADS_DAMAGE_BY_SEVERITY = {MINOR=0.005, MODERATE=0.020, SERIOUS=0.060, SEVERE=0.150}
TI.ADS_BREAKDOWN_ROLLS = {
    MINOR={{chance=0.10,stage=1}},
    MODERATE={{chance=0.45,stage=1}},
    SERIOUS={{chance=0.85,stage=1},{chance=0.35,stage=1}},
    SEVERE={{chance=1.00,stage=2},{chance=1.00,stage=2}}
}
TI.PEDESTRIAN_SCAN_DELAY_MS = 2000
TI.PEDESTRIAN_REFRESH_MS = 1000
TI.PEDESTRIAN_DISCOVERY_BUDGET = 128
TI.PEDESTRIAN_DISCOVERY_PAUSE_MS = 2000
TI.PEDESTRIAN_LENGTH_INSET = 0.75
TI.PEDESTRIAN_WIDTH_INSET = 0.20
TI.IGNORED_STATIC_NAME_PARTS = {"footpath","sidewalk","pathway"}
TI.DEUTSCHLAND_MODEL_EXCLUSIONS = {
    capanno_pollaio={ ["altro.001"]=true,["altro.004"]=true,["altro.005"]=true },
    capannotrincea={ ["capannotrincea_sha.009"]=true },
    casadeco_02={ ["altro.006"]=true,["casadeco_02_sha.003"]=true },
    casetta_rimessa={ ["casetta_rimessa_sha2.008"]=true },
    chiesetta={ ["altro.001"]=true },
    dorf_01={ ["altro_fs.006"]=true,["altro.019"]=true,["dorf_sha1.007"]=true,["strade_2"]=true },
    dorf_02={ ["altro.194"]=true,["dorf_02_sha_4.005"]=true },
    lindenhof={ ["lindenhof_sha_4"]=true },
    mulino={ ["mulino_l01_sha2.009"]=true },
    mundenhof={ ["altro.054"]=true,["altro.061"]=true,["intorno"]=true,
        ["mundenhof_sha_3.007"]=true,["mundenhof_sha_5.007"]=true,
        ["mundenhof_sha_7.006"]=true,["mundenhof_sha_7.007"]=true },
    sellgranaglie1={ ["altro.001"]=true },
    stalla_nuova={ ["altro.025"]=true,["stalla_nuova_sha_2.021"]=true },
    weinkellerei={ ["altro.002"]=true },
    zona_indu_nuova={ ["altro.008"]=true },
    zona_indu_vecchia={ ["altro"]=true,["altro.014"]=true }
}
TI.ADS_COLLISION_BREAKDOWNS = {
    FRONT = {
        {id="COOLANT_LEAK", weight=5},
        {id="FAN_CLUTCH_FAILURE", weight=3},
        {id="STEERING_LINKAGE_WEAR", weight=2}
    },
    REAR = {
        {id="HYDRAULIC_CYLINDER_INTERNAL_LEAK", weight=4},
        {id="PTO_CLUTCH_SLIP", weight=2},
        {id="FUEL_LINE_AIR_LEAK", weight=2}
    },
    SIDE = {
        {id="BEARING_WEAR", weight=4},
        {id="STEERING_LINKAGE_WEAR", weight=3},
        {id="BRAKE_MALFUNCTION", weight=2},
        {id="HYDRAULIC_CYLINDER_INTERNAL_LEAK", weight=1}
    }
}

local function valid(node)
    return type(node) == "number" and node ~= 0 and entityExists(node)
end

local function log(format, ...)
    print("[TrafficCourtesy Incidents] " .. string.format(format, ...))
end

local function length(x, y, z)
    return math.sqrt(x*x + y*y + z*z)
end

local function clamp(x, lo, hi)
    return math.max(lo, math.min(hi, x))
end

local function vehicleName(vehicle)
    return vehicle.getName ~= nil and vehicle:getName() or vehicle.typeName or "Vehicle"
end

-- Mass units in GIANTS physics are tonnes. Store explicit kg in incident records.
local function massKg(vehicle)
    local total = 0
    for _, component in ipairs(vehicle.components or {}) do
        if valid(component.node) then total = total + math.max(0, getMass(component.node)) end
    end
    return total * 1000
end

function TI:resetTracking()
    self.motion = {}
    self.contacts = {}
    self.recentTargetIncidents = {}
    self.boundaryByVehicle = setmetatable({}, {__mode="k"})
    self.boundary = nil
    self.elapsed = 0
    self.context = nil
    self.activeRoot = nil
    self.targetNodes = {}
end

function TI:resetPedestrians()
    self.pedestrians = {}
    self.pedestrianSet = {}
    self.pedestrianScanComplete = false
    self.pedestrianRefreshAt = 0
    self.pedestrianDiscoveryCursor = 0
    self.pedestrianDiscoveryAt = 0
    self.pedestrianDiscoveryRoot = nil
    self.pedestrianDiscoverySweeps = 0
end

function TI:loadMap()
    self.loaded = true
    self.minimumSpeedKph = 0
    self.enabled = false -- compatibility mirror for APIs and diagnostics
    self.settingsLoaded = false
    self.staticExclusions = {}
    self.staticExclusionEntries = {}
    self.history = {}
    self.nextId = 1
    self.clock = 0
    self:resetTracking()
    self:resetPedestrians()
    addConsoleCommand("drTCIncidents", "Traffic Courtesy: show recorded traffic incidents", "consoleHistory", self)
    addConsoleCommand("drTCAccidents", "Traffic Courtesy: minimum accident speed [off/kmh]", "consoleAccidents", self)
    addConsoleCommand("drTCMinSpeed", "Traffic Courtesy: minimum accident speed [off/kmh]", "consoleMinimumSpeed", self)
    addConsoleCommand("drTCPedestrians", "Traffic Courtesy: pedestrian discovery status", "consolePedestrians", self)
    addConsoleCommand("drTCObjects", "Traffic Courtesy: show recent collision object details", "consoleCollisionObjects", self)
    if g_modIsLoaded ~= nil and g_modIsLoaded.FS25_TrafficCollisionPhysics then
        log("The separate TrafficCollisionPhysics mod is active. Its wrecks and charges are independent; deselect it for incident-only testing.")
    end
end

function TI:deleteMap()
    self.loaded = false
    self.settingsLoaded = false
    self.staticExclusions = {}
    self.staticExclusionEntries = {}
    self:removeSettingsRow()
    self:resetTracking()
    self:resetPedestrians()
    self.history = {}
    removeConsoleCommand("drTCIncidents")
    removeConsoleCommand("drTCAccidents")
    removeConsoleCommand("drTCMinSpeed")
    removeConsoleCommand("drTCObjects")
    removeConsoleCommand("drTCPedestrians")
end

function TI:getSavePath()
    local mission = g_currentMission
    local info = mission ~= nil and mission.missionInfo or nil
    if info == nil or info.savegameDirectory == nil then return nil end
    return info.savegameDirectory .. "/trafficCourtesy.xml"
end

TI.STRING_FIELDS = {"incidentId", "vehicleName", "vehicleFilename", "partName", "partFilename", "targetName", "targetType", "impactZone", "contactQuality", "severityClass", "faultAssessment"}
TI.FLOAT_FIELDS = {"x", "y", "z", "sourceSpeedMps", "trafficSpeedMps", "relativeSpeedMps", "closingSpeedMps", "combinationMassKg", "partMassKg", "localX", "localY", "localZ"}
TI.INT_FIELDS = {"farmId", "day", "dayTimeMs", "physicsComponentCount"}
-- Optional fields keep older incident files readable.
for _, field in ipairs({"targetVehicleName", "targetFilename", "targetVehicleFilename", "vehicleId", "partId", "targetVehicleId", "targetPartId", "impactLongitudinal", "impactSide", "targetImpactZone", "targetImpactLongitudinal", "targetImpactSide", "targetObjectName", "targetObjectFilename", "targetOwnershipQuality", "impactSpeedBasis"}) do
    TI.STRING_FIELDS[#TI.STRING_FIELDS+1] = field
end
for _,field in ipairs({"targetCollisionNodeName","targetCollisionNodePath","targetCollisionHierarchy",
    "targetMappedObjectName","targetMappedObjectClass"}) do TI.STRING_FIELDS[#TI.STRING_FIELDS+1]=field end
TI.FLOAT_FIELDS[#TI.FLOAT_FIELDS+1] = "targetSpeedMps"
TI.FLOAT_FIELDS[#TI.FLOAT_FIELDS+1] = "targetPartMassKg"
for _, field in ipairs({"targetLocalX", "targetLocalY", "targetLocalZ"}) do TI.FLOAT_FIELDS[#TI.FLOAT_FIELDS+1] = field end
TI.INT_FIELDS[#TI.INT_FIELDS+1] = "targetFarmId"
TI.INT_FIELDS[#TI.INT_FIELDS+1] = "targetVehicleFarmId"
TI.INT_FIELDS[#TI.INT_FIELDS+1] = "sourcePhysicsComponentIndex"
TI.INT_FIELDS[#TI.INT_FIELDS+1] = "targetPhysicsComponentIndex"
TI.INT_FIELDS[#TI.INT_FIELDS+1] = "targetFarmlandId"
TI.INT_FIELDS[#TI.INT_FIELDS+1] = "targetCollisionNodeId"
TI.INT_FIELDS[#TI.INT_FIELDS+1] = "targetCollisionFilterGroup"
for _, field in ipairs({"adsSourceSystems", "adsTargetSystems", "adsSourceBreakdown", "adsTargetBreakdown",
    "adsSourceBreakdowns", "adsTargetBreakdowns",
    "adsSourceConditionDeltas", "adsTargetConditionDeltas", "adsSourceStressDeltas", "adsTargetStressDeltas"}) do TI.STRING_FIELDS[#TI.STRING_FIELDS+1] = field end
for _, field in ipairs({"adsSourceDamage", "adsTargetDamage", "adsSourceBreakdownProgress", "adsTargetBreakdownProgress"}) do TI.FLOAT_FIELDS[#TI.FLOAT_FIELDS+1] = field end
TI.INT_FIELDS[#TI.INT_FIELDS+1] = "adsSourceBreakdownStage"
TI.INT_FIELDS[#TI.INT_FIELDS+1] = "adsTargetBreakdownStage"
TI.INT_FIELDS[#TI.INT_FIELDS+1] = "adsSourceBreakdownCount"
TI.INT_FIELDS[#TI.INT_FIELDS+1] = "adsTargetBreakdownCount"

function TI:getApiVersion()
    return self.API_VERSION
end

function TI:getIncidentHistory()
    if self.loaded then self:loadSettings() end
    return self.history
end

function TI:getLatestIncident()
    return self.history ~= nil and self.history[#self.history] or nil
end

function TI:registerIncidentListener(owner, callback)
    if callback == nil and type(owner) == "function" then callback,owner=owner,nil end
    if type(callback) ~= "function" then return false end
    for _, listener in ipairs(self.incidentListeners) do
        if listener.owner == owner and listener.callback == callback then return true end
    end
    self.incidentListeners[#self.incidentListeners+1] = {owner=owner,callback=callback}
    return true
end

function TI:unregisterIncidentListener(owner)
    for i=#self.incidentListeners,1,-1 do
        if self.incidentListeners[i].owner == owner then table.remove(self.incidentListeners,i) end
    end
end

function TI:publishIncident(entry)
    for _, listener in ipairs(self.incidentListeners) do
        local ok,err
        if listener.owner ~= nil then ok,err=pcall(listener.callback,listener.owner,entry)
        else ok,err=pcall(listener.callback,entry) end
        if not ok then log("Incident listener failed for %s: %s",entry.incidentId,tostring(err)) end
    end
end

function TI:getADSDamageVehicle(vehicle)
    if vehicle == nil then return nil end
    local root = vehicle.getRootVehicle ~= nil and vehicle:getRootVehicle() or vehicle
    local spec = root.spec_AdvancedDamageSystem
    if spec == nil or spec.isExcludedVehicle == true or spec.isExcludedByUser == true
        or (type(root.getIsADSExcluded) == "function" and root:getIsADSExcluded())
        or (type(root.applyInstantDamageToSystem) ~= "function"
            and not (type(spec.components) == "table" and type(root.getApplicableComponents) == "function"
                and type(root.getComponentState) == "function")) then return nil end
    return root
end

function TI:getADSSystemPlan(longitudinal)
    if longitudinal == "FRONT" then
        return {{"ads_spec_system_chassis", 1.0}, {"ads_spec_system_cooling", 0.5}}
    elseif longitudinal == "REAR" then
        return {{"ads_spec_system_chassis", 1.0}, {"ads_spec_system_hydraulics", 0.35},
            {"ads_spec_system_fuel", 0.25}}
    end
    return {{"ads_spec_system_chassis", 1.0}}
end

-- ADS globals belong to its mod environment, not Traffic Courtesy's environment.
local function getADSModule(name)
    local environment = _G["FS25_AdvancedDamageSystem"]
    return type(environment) == "table" and rawget(environment, name) or _G[name]
end

TI.ADS_COMPONENT_IMPACT_PLAN = {
    FRONT = {{"frontDriveAxle", 1}, {"steeringMechanism", 1}, {"radiator", 0.5}, {"coolingFanDrive", 0.5}},
    REAR = {{"threePointHitch", 1}, {"hitchLiftCylinders", 0.35}, {"ptoClutch", 0.25}},
    SIDE = {{"brakeMechanisms", 1}, {"steeringMechanism", 1}, {"frontDriveAxle", 0.5},
        {"workEquipmentHydraulicCylinders", 0.35}}
}

function TI:getADSImpactComponents(vehicle, longitudinal)
    local ok, definitions = pcall(vehicle.getApplicableComponents, vehicle)
    if not ok or type(definitions) ~= "table" then return {} end
    local installed, result = {}, {}
    for _, definition in ipairs(definitions) do installed[definition.id] = definition end
    for _, item in ipairs(self.ADS_COMPONENT_IMPACT_PLAN[longitudinal] or self.ADS_COMPONENT_IMPACT_PLAN.SIDE) do
        local definition = installed[item[1]]
        local stateOK, state = pcall(vehicle.getComponentState, vehicle, item[1])
        if definition ~= nil and stateOK and type(state) == "table" then
            result[#result+1] = {definition=definition, state=state, weight=item[2]}
        end
    end
    return result
end

function TI:applyADSComponentDamage(vehicle, longitudinal, damageAmount)
    if vehicle.isServer ~= true then return 0, nil end
    local components = getADSModule("ADS_Components")
    local performance = getADSModule("ADS_VehiclePerformance")
    -- Match ADS's own component console mutation/refresh path. Do not mutate
    -- until the owning module can refresh condition, effects and synchronization.
    if type(components) ~= "table" or type(components.raiseDirty) ~= "function"
        or type(components.recalculateSystemResources) ~= "function"
        or type(performance) ~= "table" or type(performance.invalidateResolvedEffects) ~= "function"
        or type(vehicle.reconcileEffectLifecycle) ~= "function" then return 0, nil end
    local applied, systems, seen, deltas, stresses = 0, {}, {}, {}, {}
    local choices, totalWeight = self:getADSImpactComponents(vehicle, longitudinal), 0
    for _, item in ipairs(choices) do totalWeight = totalWeight + item.weight end
    local budget = longitudinal == "FRONT" and 1.5 or (longitudinal == "REAR" and 1.6 or 1.0)
    for _, item in ipairs(choices) do
        local before = tonumber(item.state.resource)
        if before ~= nil and before == before and before >= 0 and before <= 1 then
            local delta = math.min(before, damageAmount * budget * item.weight / totalWeight)
            if delta > 0 then
                item.state.resource = before - delta
                applied = applied + delta
                local system = "ads_spec_system_" .. item.definition.systemId
                if not seen[system] then systems[#systems+1], seen[system] = system, true end
                deltas[#deltas+1] = string.format("%s=%.6f", item.definition.id, delta)
                stresses[#stresses+1] = string.format("%s=0.000000", item.definition.id)
            end
        end
    end
    if applied <= 0 then return 0, nil end
    components.recalculateSystemResources(vehicle)
    components.raiseDirty(vehicle)
    performance.invalidateResolvedEffects(vehicle)
    vehicle:reconcileEffectLifecycle()
    return applied, table.concat(systems, ","), table.concat(deltas, ";"), table.concat(stresses, ";")
end

function TI:rollADSComponentBreakdowns(vehicle, longitudinal, severity)
    local rolls = self.ADS_BREAKDOWN_ROLLS[severity]
    if vehicle.isServer ~= true or rolls == nil or type(vehicle.addBreakdown) ~= "function"
        or type(vehicle.setBreakdownProgress) ~= "function" then return nil,nil,0 end
    local performance = getADSModule("ADS_VehiclePerformance")
    local registry = type(performance) == "table" and performance.ConditionRegistry or nil
    if type(registry) ~= "table" then return nil,nil,0 end
    local choices, selected, used = self:getADSImpactComponents(vehicle, longitudinal), {}, {}
    for _, roll in ipairs(rolls) do
        if math.random() < roll.chance then
            local candidates, total = {}, 0
            for _, item in ipairs(choices) do
                local id = (item.definition.failureModes or {})[1]
                local definition = id ~= nil and registry[id] or nil
                if definition ~= nil and definition.componentId == item.definition.id and not used[id] then
                    candidates[#candidates+1] = {id=id, weight=item.weight}
                    total = total + item.weight
                end
            end
            if total > 0 then
                local pick, chosen = math.random()*total, candidates[1]
                for _, item in ipairs(candidates) do
                    pick = pick-item.weight
                    if pick <= 0 then chosen=item break end
                end
                used[chosen.id] = true
                local active = (vehicle.spec_AdvancedDamageSystem.activeBreakdowns or {})[chosen.id]
                local progress = roll.stage >= 2 and 0.60 or 0.25
                local before = active ~= nil and (tonumber(active.breakdownProgress) or 0) or nil
                local ok, changed
                if active ~= nil then
                    progress = math.min(1, math.max(progress, (before or 0)+0.25))
                    ok, changed = pcall(vehicle.setBreakdownProgress, vehicle, chosen.id, progress, true)
                else
                    ok, changed = pcall(vehicle.addBreakdown, vehicle, chosen.id, {breakdownProgress=progress})
                end
                local result = (vehicle.spec_AdvancedDamageSystem.activeBreakdowns or {})[chosen.id]
                if ok and changed == true and result ~= nil then
                    selected[#selected+1] = {id=chosen.id, progress=result.breakdownProgress}
                end
            end
        end
    end
    if #selected == 0 then return nil,nil,0 end
    local encoded = {}
    for _, item in ipairs(selected) do encoded[#encoded+1]=string.format("%s:progress=%.3f",item.id,item.progress) end
    return table.concat(encoded,";"), selected[1], #selected
end

function TI:applyADSDamage(vehicle, longitudinal, damageAmount)
    vehicle = self:getADSDamageVehicle(vehicle)
    if vehicle == nil or damageAmount <= 0 or vehicle.isServer ~= true then return 0, nil end
    if type(vehicle.spec_AdvancedDamageSystem.components) == "table" then
        return self:applyADSComponentDamage(vehicle, longitudinal, damageAmount)
    end
    local applied, systems, conditionDeltas, stressDeltas = 0, {}, {}, {}
    for _, item in ipairs(self:getADSSystemPlan(longitudinal)) do
        local amount = damageAmount * item[2]
        local systemKey = string.match(item[1], "^ads_spec_system_(.+)$")
        local systemData = systemKey ~= nil and vehicle.spec_AdvancedDamageSystem.systems[systemKey] or nil
        local conditionBefore = systemData ~= nil and tonumber(systemData.condition) or nil
        local stressBefore = systemData ~= nil and tonumber(systemData.stress) or nil
        local ok = pcall(vehicle.applyInstantDamageToSystem, vehicle, item[1], amount)
        if ok then
            local conditionAfter = systemData ~= nil and tonumber(systemData.condition) or nil
            local stressAfter = systemData ~= nil and tonumber(systemData.stress) or nil
            local conditionDelta = conditionBefore ~= nil and conditionAfter ~= nil
                and math.max(conditionBefore-conditionAfter,0) or amount
            local stressDelta = stressBefore ~= nil and stressAfter ~= nil
                and math.max(stressAfter-stressBefore,0) or 0
            applied = applied + conditionDelta
            systems[#systems+1] = item[1]
            conditionDeltas[#conditionDeltas+1] = string.format("%s=%.6f",systemKey or item[1],conditionDelta)
            stressDeltas[#stressDeltas+1] = string.format("%s=%.6f",systemKey or item[1],stressDelta)
        end
    end
    if applied <= 0 then return 0, nil, nil, nil end
    if type(vehicle.updateConditionLevel) == "function" then
        pcall(vehicle.updateConditionLevel, vehicle)
    end
    if type(vehicle.recalculateAndApplyEffects) == "function" then
        pcall(vehicle.recalculateAndApplyEffects, vehicle)
    end
    local spec = vehicle.spec_AdvancedDamageSystem
    if vehicle.isServer and spec ~= nil and spec.adsDirtyFlag_wear ~= nil
        and type(vehicle.raiseDirtyFlags) == "function" then
        vehicle:raiseDirtyFlags(spec.adsDirtyFlag_wear)
    end
    return applied, table.concat(systems, ","), table.concat(conditionDeltas, ";"), table.concat(stressDeltas, ";")
end

function TI:rollADSBreakdowns(vehicle, longitudinal, severity)
    vehicle = self:getADSDamageVehicle(vehicle)
    local rolls = self.ADS_BREAKDOWN_ROLLS[severity]
    if vehicle == nil or vehicle.isServer ~= true or rolls == nil or type(vehicle.addBreakdown) ~= "function" then return nil,nil,0 end
    if type(vehicle.spec_AdvancedDamageSystem.components) == "table" then
        return self:rollADSComponentBreakdowns(vehicle, longitudinal, severity)
    end
    local breakdowns = getADSModule("ADS_Breakdowns")
    local registry = breakdowns ~= nil and breakdowns.BreakdownRegistry or nil
    if registry == nil then return nil,nil,0 end
    local plan = self.ADS_COLLISION_BREAKDOWNS[longitudinal] or self.ADS_COLLISION_BREAKDOWNS.SIDE
    local selected, selectedSet = {}, {}
    for _, roll in ipairs(rolls) do
        if math.random() < roll.chance then
            local candidates,totalWeight = {},0
            for _, item in ipairs(plan) do
                local definition = registry[item.id]
                local applicable = not selectedSet[item.id] and definition ~= nil and definition.isSelectable == true
                if applicable and type(definition.isApplicable) == "function" then
                    local ok,result=pcall(definition.isApplicable,vehicle)
                    applicable=ok and result == true
                end
                if applicable then
                    candidates[#candidates+1]=item
                    totalWeight=totalWeight+item.weight
                end
            end
            if totalWeight > 0 then
                local pick,chosen=math.random()*totalWeight,candidates[1]
                for _,item in ipairs(candidates) do
                    pick=pick-item.weight
                    if pick <= 0 then chosen=item break end
                end
                selectedSet[chosen.id]=true
                local active=vehicle.spec_AdvancedDamageSystem.activeBreakdowns[chosen.id]
                local requestedStage=roll.stage
                local ok
                if active ~= nil and type(vehicle.changeBreakdownStage) == "function" then
                    requestedStage=math.max(requestedStage,(tonumber(active.stage) or 1)+1)
                    ok=pcall(vehicle.changeBreakdownStage,vehicle,chosen.id,requestedStage)
                else
                    ok=pcall(vehicle.addBreakdown,vehicle,chosen.id,requestedStage)
                end
                local result=vehicle.spec_AdvancedDamageSystem.activeBreakdowns[chosen.id]
                if ok and result ~= nil then
                    selected[#selected+1]={id=chosen.id,stage=tonumber(result.stage) or requestedStage}
                end
            end
        end
    end
    if #selected == 0 then return nil,nil,0 end
    local encoded={}
    for _,item in ipairs(selected) do encoded[#encoded+1]=string.format("%s:%d",item.id,item.stage) end
    return table.concat(encoded,";"),selected[1],#selected
end

-- The public API reports detached component and fault changes. Keep the
-- existing incident fields and encoding used by claim consumers.
local function applyPublicADSImpact(components, vehicle, longitudinal, severity)
    if vehicle == nil or vehicle.isServer ~= true then return 0 end
    local zone = (longitudinal == "FRONT" or longitudinal == "REAR") and longitudinal or "SIDE"
    local ok, result = pcall(components.applyCollisionImpact, vehicle, { zone=zone, severity=severity })
    if not ok then
        log("ADS collision API failed: %s", tostring(result))
        return 0
    end
    if type(result) ~= "table" or result.applied ~= true
        or type(result.components) ~= "table" or type(result.faults) ~= "table" then return 0 end

    local damage, seen, systems, conditionDeltas, stressDeltas = 0, {}, {}, {}, {}
    for _, change in ipairs(result.components) do
        if type(change) ~= "table" or type(change.id) ~= "string"
            or type(change.resourceBefore) ~= "number" or type(change.resourceAfter) ~= "number" then return 0 end
        local amount = change.resourceBefore - change.resourceAfter
        local id = change.id
        damage = damage + amount
        conditionDeltas[#conditionDeltas+1] = string.format("%s=%.6f", id, amount)
        stressDeltas[#stressDeltas+1] = string.format("%s=0.000000", id)
        local systemId
        if type(components.getComponentDefinition) == "function" then
            local found, definition = pcall(components.getComponentDefinition, id, vehicle)
            if found and type(definition) == "table" then systemId = definition.systemId end
        end
        if systemId ~= nil and not seen[systemId] then
            seen[systemId] = true
            systems[#systems+1] = "ads_spec_system_" .. systemId
        end
    end

    local breakdowns = {}
    for _, change in ipairs(result.faults) do
        if type(change) ~= "table" or type(change.id) ~= "string" or type(change.progressAfter) ~= "number" then return 0 end
        breakdowns[#breakdowns+1] = string.format("%s:progress=%.3f", change.id, change.progressAfter)
    end
    local first = result.faults[1]
    return damage,
        #systems > 0 and table.concat(systems, ",") or nil,
        #conditionDeltas > 0 and table.concat(conditionDeltas, ";") or nil,
        #stressDeltas > 0 and table.concat(stressDeltas, ";") or nil,
        #breakdowns > 0 and table.concat(breakdowns, ";") or nil,
        first ~= nil and { id=first.id, progress=first.progressAfter } or nil,
        #breakdowns
end

local function recordADSImpact(incidents, entry, prefix, vehicle, zone, damage, maxDamage, components)
    local applied, systems, condition, stress, breakdowns, first, count
    if type(components) == "table" and type(components.applyCollisionImpact) == "function" then
        -- Only absence of the public method selects legacy mutation. An API
        -- rejection or error may follow work already performed by ADS.
        applied, systems, condition, stress, breakdowns, first, count =
            applyPublicADSImpact(components, vehicle, zone, clamp(damage / maxDamage, 0, 1))
    else
        applied, systems, condition, stress = incidents:applyADSDamage(vehicle, zone, damage)
        breakdowns, first, count = incidents:rollADSBreakdowns(vehicle, zone, entry.severityClass)
    end
    entry[prefix .. "Damage"] = applied
    entry[prefix .. "Systems"] = systems
    entry[prefix .. "ConditionDeltas"] = condition
    entry[prefix .. "StressDeltas"] = stress
    entry[prefix .. "Breakdowns"] = breakdowns
    entry[prefix .. "BreakdownCount"] = count or 0
    if first ~= nil then
        entry[prefix .. "Breakdown"] = first.id
        entry[prefix .. "BreakdownStage"] = first.stage
        entry[prefix .. "BreakdownProgress"] = first.progress
    end
end

function TI:applyADSCollisionDamage(entry, sourceRoot, targetRoot)
    -- A pedestrian impact is an accident record, not credible heavy-equipment
    -- system damage. Leave personal injury/insurance consequences to consumers.
    if entry.targetType == "PEDESTRIAN" then return end
    local baseDamage = self.ADS_DAMAGE_BY_SEVERITY[entry.severityClass] or 0
    if baseDamage <= 0 then return end
    local sourceMass = math.max(entry.combinationMassKg or 0, 1)
    local targetMass = entry.targetPartMassKg
    local maxMassFactor = 2.0
    local sourceFactor, targetFactor = 1, 1
    if targetMass ~= nil and targetMass > 0 then
        sourceFactor = clamp(targetMass/sourceMass, 0.5, maxMassFactor)
        targetFactor = clamp(sourceMass/targetMass, 0.5, maxMassFactor)
    end
    -- Map the existing per-side impact scale to the API's 0..1 range.
    -- A severe impact at the maximum mass advantage defines the upper anchor.
    local maxDamage = self.ADS_DAMAGE_BY_SEVERITY.SEVERE * maxMassFactor
    local components = getADSModule("ADS_Components")
    recordADSImpact(self, entry, "adsSource", sourceRoot, entry.impactLongitudinal,
        baseDamage * sourceFactor, maxDamage, components)
    if targetRoot ~= nil and targetRoot ~= sourceRoot then
        recordADSImpact(self, entry, "adsTarget", targetRoot, entry.targetImpactLongitudinal,
            baseDamage * targetFactor, maxDamage, components)
    end
    if (entry.adsSourceDamage or 0) > 0 or (entry.adsTargetDamage or 0) > 0
        or (entry.adsSourceBreakdownCount or 0) > 0 or (entry.adsTargetBreakdownCount or 0) > 0 then
        log("ADS %s sourceDamage=%.4f sourceSystems=%s sourceCondition=%s sourceStress=%s sourceBreakdowns=%s targetDamage=%.4f targetSystems=%s targetCondition=%s targetStress=%s targetBreakdowns=%s",
            entry.incidentId, entry.adsSourceDamage or 0, entry.adsSourceSystems or "NONE",
            entry.adsSourceConditionDeltas or "NONE",entry.adsSourceStressDeltas or "NONE",
            entry.adsSourceBreakdowns or "NONE",
            entry.adsTargetDamage or 0,entry.adsTargetSystems or "NONE",
            entry.adsTargetConditionDeltas or "NONE",entry.adsTargetStressDeltas or "NONE",
            entry.adsTargetBreakdowns or "NONE")
    end
end


function TI:isPedestrianNode(node)
    if not valid(node) then return false end
    local name = getName(node)
    return name == "playerM_pedestrian" or name == "playerF_pedestrian"
end

function TI:addPedestrian(node)
    if not self:isPedestrianNode(node) or self.pedestrianSet[node] then return false end
    local x,y,z = getWorldTranslation(node)
    if math.abs(x) < 0.01 and math.abs(y) < 0.01 and math.abs(z) < 0.01 then return false end
    self.pedestrianSet[node] = true
    self.pedestrians[#self.pedestrians+1] = node
    return true
end

function TI:scanPedestrians()
    -- Registry entries may be off-map templates rather than moving runtime
    -- characters. Retain discovered live nodes, then merge the registry.
    local retained, retainedSet = {}, {}
    for _, node in ipairs(self.pedestrians) do
        if self:isPedestrianNode(node) then
            local x,y,z = getWorldTranslation(node)
            if not (math.abs(x)<0.01 and math.abs(y)<0.01 and math.abs(z)<0.01) then
                retained[#retained+1], retainedSet[node] = node, true
            end
        end
    end
    self.pedestrians, self.pedestrianSet = retained, retainedSet
    local system = g_currentMission ~= nil and g_currentMission.pedestrianSystem or nil
    local nodes = system ~= nil and system.pedestrianNodes or nil
    for _, node in ipairs(type(nodes) == "table" and nodes or {}) do self:addPedestrian(node) end
    self.pedestrianScanComplete = true
    self.pedestrianRefreshAt = self.clock + self.PEDESTRIAN_REFRESH_MS
end

function TI:discoverRuntimePedestrians()
    if self.clock < self.pedestrianDiscoveryAt then return end
    local root = getRootNode ~= nil and getRootNode() or nil
    if not valid(root) then return end
    if root ~= self.pedestrianDiscoveryRoot then
        self.pedestrianDiscoveryRoot, self.pedestrianDiscoveryCursor = root, 0
    end
    -- Strict shallow budget: at most 128 direct children per incident sample.
    -- Do not build a stack or recurse into map, character or editor subtrees.
    local count = getNumOfChildren(root)
    local cursor = self.pedestrianDiscoveryCursor
    if cursor >= count then cursor = 0 end
    local stop = math.min(count, cursor + self.PEDESTRIAN_DISCOVERY_BUDGET)
    local added = 0
    for i=cursor,stop-1 do
        if self:addPedestrian(getChildAt(root,i)) then added=added+1 end
    end
    self.pedestrianDiscoveryCursor = stop
    if added > 0 then
        log("Pedestrian discovery: %d live nodes cached (%d new); bounded direct-root scan.", #self.pedestrians, added)
    end
    if stop >= count then
        self.pedestrianDiscoveryCursor = 0
        self.pedestrianDiscoverySweeps = self.pedestrianDiscoverySweeps + 1
        self.pedestrianDiscoveryAt = self.clock + self.PEDESTRIAN_DISCOVERY_PAUSE_MS
    end
end

function TI:consolePedestrians()
    local system = g_currentMission ~= nil and g_currentMission.pedestrianSystem or nil
    local nodes = system ~= nil and system.pedestrianNodes or nil
    local registryCount = type(nodes) == "table" and #nodes or 0
    local status = string.format("Traffic Courtesy pedestrians: live=%d registry=%d cursor=%d sweeps=%d budget=%d",
        #self.pedestrians, registryCount, self.pedestrianDiscoveryCursor,
        self.pedestrianDiscoverySweeps, self.PEDESTRIAN_DISCOVERY_BUDGET)
    print(status)
    return status
end

function TI:refreshPedestrians()
    if self.clock < self.PEDESTRIAN_SCAN_DELAY_MS then return end
    if not self.pedestrianScanComplete or self.clock >= self.pedestrianRefreshAt then self:scanPedestrians() end
    self:discoverRuntimePedestrians()
end

function TI:scanPedestrianContacts(context)
    local motion = context.motion
    if motion == nil or not motion.valid then return end
    local speed = length(motion.vx,motion.vy,motion.vz)
    if speed < self.minimumSpeedKph/3.6 then return end
    for _, node in ipairs(self.pedestrians) do
        if valid(node) then
            local px,py,pz = getWorldTranslation(node)
            local lx,ly,lz = worldToLocal(context.node,px,py,pz)
            lx,ly,lz = lx-context.ox,ly-context.oy,lz-context.oz
            local pedestrianHalfWidth=math.max(0.70,context.width/2-self.PEDESTRIAN_WIDTH_INSET)
            local pedestrianHalfLength=math.max(1.25,context.length/2-self.PEDESTRIAN_LENGTH_INSET)
            if math.abs(lx) <= pedestrianHalfWidth
                and math.abs(lz) <= pedestrianHalfLength
                and math.abs(ly) <= context.height/2+1.0 then
                local pairId = tostring(context.node)..":"..tostring(node)
                local pair = self.contacts[pairId]
                if pair == nil then
                    pair={lastSeen=self.clock,enteredAt=self.clock,accepted=false,
                        sourceNode=context.node,targetNode=node,targetKey=node}
                    local recent=self.recentTargetIncidents[node]
                    if recent ~= nil and self.clock-recent < self.SAME_INCIDENT_GUARD_MS then pair.accepted=true end
                    self.contacts[pairId]=pair
                end
                pair.lastSeen=self.clock
                if not pair.accepted then
                    pair.candidate={context=context,
                        target={node=node,key=node,targetType="PEDESTRIAN",isStatic=true,
                            objectName="Pedestrian",contactX=px,contactY=py,contactZ=pz},
                        approach={relative=speed,closing=speed,sourceSpeed=speed,trafficSpeed=0}}
                end
            end
        end
    end
end

local exclusionsRoot = "trafficCourtesyExclusions"
local exclusionsFilename = "/trafficCourtesyExclusions.xml"

local function exclusionKey(index)
    return string.format("%s.exclude(%d)", exclusionsRoot, index)
end

function TI:getExclusionsPath()
    local mission = g_currentMission
    local info = mission ~= nil and mission.missionInfo or nil
    if info == nil or info.savegameDirectory == nil then return nil end
    return info.savegameDirectory .. exclusionsFilename
end

local function readExclusion(xml, key)
    local node = getXMLString(xml, key .. "#node")
    local hierarchy = getXMLString(xml, key .. "#hierarchy")
    if node == nil or not node:find("%S") or (hierarchy ~= nil and not hierarchy:find("%S")) then
        return nil
    end
    return {node=node, hierarchy=hierarchy, label=getXMLString(xml, key .. "#label")}
end

local function readExclusions(xml)
    local lookup, entries = {}, {}
    local index = 0
    while hasXMLProperty(xml, exclusionKey(index)) do
        local entry = readExclusion(xml, exclusionKey(index))
        if entry == nil then
            log("Skipping invalid static exclusion %d", index + 1)
        else
            local rules = lookup[entry.node] or {}
            local hierarchy = entry.hierarchy or ""
            if not rules[hierarchy] then entries[#entries + 1] = entry end
            rules[hierarchy] = true
            lookup[entry.node] = rules
        end
        index = index + 1
    end
    return lookup, entries, index
end

function TI:openExclusions(path, create)
    if fileExists(path) then
        local xml = loadXMLFile(exclusionsRoot, path)
        if xml ~= 0 and hasXMLProperty(xml, exclusionsRoot) then return xml end
        if xml ~= 0 then delete(xml) end
        log("Invalid static exclusions XML in %s", path)
        return nil, "The exclusions XML could not be read. Correct the file and try again."
    end
    if not create then return nil end
    local xml = createXMLFile(exclusionsRoot, path, exclusionsRoot)
    if xml ~= 0 then return xml end
    return nil, "The exclusions XML could not be created."
end

function TI:loadStaticExclusions(path)
    local xml = self:openExclusions(path, false)
    if xml == nil then return end
    self.staticExclusions, self.staticExclusionEntries = readExclusions(xml)
    delete(xml)
end

function TI:canManageExclusions()
    local mission = g_currentMission
    return self.loaded and g_server ~= nil and mission ~= nil
        and (mission.missionDynamicInfo == nil or not mission.missionDynamicInfo.isMultiplayer)
        and self:getExclusionsPath() ~= nil
end

function TI:changeStaticExclusion(entry, add)
    if not self:canManageExclusions() then return false, "Exclusions are unavailable in this game." end
    if g_savegameController ~= nil and g_savegameController:getIsSaving() then
        return false, "The game is saving. Try again when it finishes."
    end
    local xml, errorText = self:openExclusions(self:getExclusionsPath(), add)
    if xml == nil then return false, errorText or "That exclusion is no longer in the file." end

    local lookup, entries, count = readExclusions(xml)
    local rules = lookup[entry.node] or {}
    local exists = rules[entry.hierarchy or ""] == true
    if add and (exists or rules[""]) then
        self.staticExclusions, self.staticExclusionEntries = lookup, entries
        delete(xml)
        return false, "This collider is already excluded."
    end
    if not add and not exists then
        self.staticExclusions, self.staticExclusionEntries = lookup, entries
        delete(xml)
        return false, "That exclusion is no longer in the file."
    end

    if add then
        local key = exclusionKey(count)
        setXMLString(xml, key .. "#node", entry.node)
        setXMLString(xml, key .. "#hierarchy", entry.hierarchy)
        setXMLString(xml, key .. "#label", entry.label)
    else
        -- Work backwards so removal cannot change the indices still to examine.
        for index = count - 1, 0, -1 do
            local key = exclusionKey(index)
            local rule = readExclusion(xml, key)
            if rule ~= nil and rule.node == entry.node and rule.hierarchy == entry.hierarchy then
                removeXMLProperty(xml, key)
            end
        end
    end

    lookup, entries = readExclusions(xml)
    local updated = lookup[entry.node] or {}
    if (updated[entry.hierarchy or ""] == true) ~= add then
        delete(xml)
        return false, "The exclusions XML could not be updated."
    end
    local saved = saveXMLFile(xml)
    if saved then self.staticExclusions, self.staticExclusionEntries = lookup, entries end
    delete(xml)
    if not saved then return false, "The exclusions XML could not be saved." end
    return true
end

function TI:copyExclusionsToNativeSave(info)
    -- A server saving a previously single-player slot must preserve its file,
    -- even when the manager and collision detection are disabled for hosting.
    if not self.loaded or g_server == nil or g_currentMission == nil or info == nil
        or info ~= g_currentMission.missionInfo or info.savegameIndex == nil
        or info.savegameDirectory == nil then return end
    -- The save controller may assign a temporary target directory while writing.
    local source = info:getSavegameDirectory(info.savegameIndex)
    local target = info.savegameDirectory
    if source == nil or source:gsub("\\", "/"):gsub("/+$", ""):lower()
        == target:gsub("\\", "/"):gsub("/+$", ""):lower() then return end
    source, target = source .. exclusionsFilename, target .. exclusionsFilename
    if fileExists(source) then
        local copied = copyFile(source, target, true)
        if copied == false or not fileExists(target) then log("Could not copy static exclusions to %s", target) end
    end
end

function TI:loadSettings()
    if self.settingsLoaded then return end
    local path = self:getSavePath()
    if path == nil then return end
    self.settingsLoaded = true
    if g_server ~= nil then
        self:loadStaticExclusions(self:getExclusionsPath())
    end
    if fileExists(path) then
        local xml = loadXMLFile("trafficCourtesy", path)
        if xml ~= 0 then
            local savedMinimum = getXMLFloat(xml, "trafficCourtesy#minimumAccidentSpeedKph")
            if savedMinimum == nil then
                -- v0.1.1-v0.1.2 migration: On becomes the closest equivalent threshold.
                savedMinimum = getXMLBool(xml, "trafficCourtesy#accidentsEnabled") == true and self.DEFAULT_MIN_SPEED_KPH or 0
            end
            self.minimumSpeedKph = math.max(0, savedMinimum)
            self.enabled = self.minimumSpeedKph > 0
            self.nextId = math.max(1, getXMLInt(xml, "trafficCourtesy#nextIncidentId") or 1)
            local count = clamp(getXMLInt(xml, "trafficCourtesy.incidents#count") or 0, 0, self.MAX_HISTORY)
            for i = 0, count - 1 do
                local key = string.format("trafficCourtesy.incidents.incident(%d)", i)
                local entry = {}
                for _, field in ipairs(self.STRING_FIELDS) do entry[field] = getXMLString(xml, key .. "#" .. field) end
                for _, field in ipairs(self.FLOAT_FIELDS) do entry[field] = getXMLFloat(xml, key .. "#" .. field) end
                for _, field in ipairs(self.INT_FIELDS) do entry[field] = getXMLInt(xml, key .. "#" .. field) end
                if entry.incidentId ~= nil then self.history[#self.history + 1] = entry end
            end
            delete(xml)
        end
    end
    log("v%s loaded. Minimum accident speed %s; %d incident records. ADS damage is applied when supported; no charges.", self.VERSION, self:getMinimumSpeedText(), #self.history)
end

function TI:saveSettings()
    if not self.loaded or not self.settingsLoaded or g_server == nil then return end
    local path = self:getSavePath()
    if path == nil then return end
    local xml = createXMLFile("trafficCourtesy", path, "trafficCourtesy")
    if xml == 0 then return end
    setXMLInt(xml, "trafficCourtesy#schemaVersion", 2)
    setXMLBool(xml, "trafficCourtesy#accidentsEnabled", self.enabled)
    setXMLFloat(xml, "trafficCourtesy#minimumAccidentSpeedKph", self.minimumSpeedKph)
    setXMLInt(xml, "trafficCourtesy#nextIncidentId", self.nextId)
    setXMLInt(xml, "trafficCourtesy.incidents#count", #self.history)
    for i, entry in ipairs(self.history) do
        local key = string.format("trafficCourtesy.incidents.incident(%d)", i - 1)
        for _, field in ipairs(self.STRING_FIELDS) do
            if entry[field] ~= nil then setXMLString(xml, key .. "#" .. field, entry[field]) end
        end
        for _, field in ipairs(self.FLOAT_FIELDS) do
            if entry[field] ~= nil then setXMLFloat(xml, key .. "#" .. field, entry[field]) end
        end
        for _, field in ipairs(self.INT_FIELDS) do
            if entry[field] ~= nil then setXMLInt(xml, key .. "#" .. field, entry[field]) end
        end
    end
    if not saveXMLFile(xml) then log("Could not save %s", path) end
    delete(xml)
end

function TI:getMinimumSpeedText()
    return self.minimumSpeedKph > 0 and string.format("%.0f km/h", self.minimumSpeedKph) or "OFF"
end

function TI:setMinimumSpeed(speedKph)
    self:loadSettings()
    self.minimumSpeedKph = math.max(0, tonumber(speedKph) or 0)
    self.enabled = self.minimumSpeedKph > 0
    self:resetTracking()
    log("Minimum accident speed %s. Setting will be stored with the savegame.", self:getMinimumSpeedText())
end

function TI:setEnabled(enabled)
    self:setMinimumSpeed(enabled == true and self.DEFAULT_MIN_SPEED_KPH or 0)
end

function TI:consoleAccidents(value)
    return self:consoleMinimumSpeed(value)
end

function TI:consoleMinimumSpeed(value)
    if value == "off" then self:setMinimumSpeed(0)
    elseif value == "on" then self:setMinimumSpeed(self.DEFAULT_MIN_SPEED_KPH)
    elseif tonumber(value) ~= nil then self:setMinimumSpeed(tonumber(value)) end
    return "Traffic Courtesy minimum accident speed: " .. self:getMinimumSpeedText() .. ". Usage: drTCMinSpeed off/kmh"
end

function TI:consoleHistory()
    log("Minimum accident speed %s; %d records (last %d retained).", self:getMinimumSpeedText(), #self.history, self.MAX_HISTORY)
    for i = math.max(1, #self.history - 9), #self.history do
        local e = self.history[i]
        log("%s part=%s target=%s closing=%.1fkm/h zone=%s severity=%s", e.incidentId, e.partName or "?", e.targetName or "?", (e.closingSpeedMps or 0)*3.6, e.impactZone or "UNKNOWN", e.severityClass or "UNKNOWN")
    end
    return "Traffic Courtesy: recent incidents written to log.txt"
end

local function escapeXMLAttribute(value)
    return (value:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;")
        :gsub("\t", "&#9;"):gsub("\n", "&#10;"):gsub("\r", "&#13;"))
end

local staticIncidentTypes = {
    BUILDING=true, FENCE=true, GATE=true, WALL=true, TREE=true, STREET_FURNITURE=true, OTHER_STATIC=true
}

function TI:getIncidentExclusion(incident)
    if type(incident) ~= "table" then return nil end
    local node = incident.targetCollisionNodeName
    local hierarchy = incident.targetCollisionHierarchy
    if not staticIncidentTypes[incident.targetType] or type(node) ~= "string" or not node:find("%S")
        or node == "<unnamed>" or type(hierarchy) ~= "string" or not hierarchy:find("%S") then return nil end
    return {node=node, hierarchy=hierarchy, label=incident.targetName or node}
end

local function matchesStaticExclusion(self, node, hierarchy)
    local rules = self.staticExclusions[node]
    return rules ~= nil and (rules[""] == true or rules[hierarchy] == true)
end

-- Public read-only query for the exact collider recorded with an incident.
function TI:isStaticIncidentExcluded(incident)
    if not self:canManageExclusions() then return false end
    self:loadSettings()
    local rule = self:getIncidentExclusion(incident)
    return rule ~= nil and matchesStaticExclusion(self, rule.node, rule.hierarchy)
end

function TI:consoleCollisionObjects()
    log("Recent collision-object diagnostics:")
    local printed=0
    for i=#self.history,math.max(1,#self.history-19),-1 do
        local e=self.history[i]
        if e.targetCollisionNodeName ~= nil then
            log("OBJECT %s type=%s node=%s id=%s filter=%s mapped=%s class=%s path='%s' hierarchy='%s'",
                e.incidentId or "?",e.targetType or "?",e.targetCollisionNodeName or "?",
                tostring(e.targetCollisionNodeId or "?"),tostring(e.targetCollisionFilterGroup or "?"),
                e.targetMappedObjectName or "NONE",e.targetMappedObjectClass or "NONE",
                e.targetCollisionNodePath or "UNKNOWN",e.targetCollisionHierarchy or "UNKNOWN")
            local rule = self:getIncidentExclusion(e)
            if rule ~= nil then
                log('EXCLUDE %s: <exclude node="%s" hierarchy="%s" />', e.incidentId or "?",
                    escapeXMLAttribute(rule.node), escapeXMLAttribute(rule.hierarchy))
            end
            printed=printed+1
        end
    end
    return string.format("Traffic Courtesy: %d recent collision objects written to log.txt",printed)
end

-- Recording and matching must use exactly the same depth and name fallback.
local function collisionNames(node)
    local names,current={},node
    for _=1,10 do
        if not valid(current) then break end
        names[#names+1]=tostring(getName(current) or "<unnamed>")
        current=getParent(current)
    end
    return names
end

function TI:describeCollisionTarget(target)
    local node=target ~= nil and target.node or nil
    if not valid(node) then return {} end
    local path=nil
    if I3DUtil ~= nil and type(I3DUtil.getNodePath) == "function" then
        local ok,value=pcall(I3DUtil.getNodePath,node)
        if ok then path=value end
    end
    local names=collisionNames(node)
    local object=target.object
    local objectName=object ~= nil and object.getName ~= nil and object:getName() or nil
    return {
        nodeId=node,nodeName=names[1],nodePath=path,
        hierarchy=table.concat(names," <- "),filterGroup=getCollisionFilterGroup(node),
        mappedObjectName=objectName,mappedObjectClass=object ~= nil and (object.className or object.typeName) or nil
    }
end

-- Track actual frame displacement, retaining one recent pre-impact sample.
-- Reject initial observations, pauses, resets and implausible/teleported motion.
function TI:sample(node, x, y, z)
    local previous = self.motion[node]
    local state = {x=x, y=y, z=z, time=self.clock, valid=false}
    if previous ~= nil then
        local dt = self.clock - previous.time
        local dx, dy, dz = x-previous.x, y-previous.y, z-previous.z
        local distance = length(dx, dy, dz)
        if dt > 0 and dt <= 250 and distance <= 10 and distance * 1000 / dt <= 70 then
            state.vx, state.vy, state.vz = dx*1000/dt, dy*1000/dt, dz*1000/dt
            state.valid = true
            if previous.valid then state.previous = previous end
        end
        -- Only one historical velocity is needed; do not retain a linked history.
        previous.previous = nil
    end
    self.motion[node] = state
    return state
end

function TI:getTrafficPosition(node)
    local shift = DerwenTrafficCourtesy.visualShift
    -- Only use a courtesy displacement when collision geometry was moved too.
    local offset = shift ~= nil and shift.root == node and not shift.rootShiftMode
        and #(shift.collisionNodes or {}) > 0 and (shift.currentOffset or 0) or 0
    return localToWorld(node, offset, 0, 0)
end

function TI:normalizeTraffic(node)
    local rootSet=DerwenTrafficCourtesy:getTrafficVehiclesRootSet()
    if next(rootSet)==nil then return nil end
    for _ = 1, 32 do
        if not valid(node) or rootSet[node] then return nil end
        local group=getCollisionFilterGroup(node)
        local rigid=getRigidBodyType ~= nil and getRigidBodyType(node) or 0
        if rigid ~= 0 and CollisionFlag ~= nil and CollisionFlag.TRAFFIC_VEHICLE ~= nil
            and bit32.band(group,CollisionFlag.TRAFFIC_VEHICLE) ~= 0 then return node end
        local parent = getParent(node)
        if rootSet[parent] then return node end
        node = parent
    end
    return nil
end

-- Keep the sign: objects moving apart are not a new impact.
function TI:measureApproach(source, target)
    if source == nil or target == nil or not source.valid or not target.valid then return nil end
    local dx, dz = target.x-source.x, target.z-source.z
    local distance = math.sqrt(dx*dx + dz*dz)
    if distance < 0.1 then return nil end
    local vx, vy, vz = source.vx-target.vx, source.vy-target.vy, source.vz-target.vz
    local relative = length(vx, vy, vz)
    local closing = (vx*dx + vz*dz)/distance
    local minimumMs = self.minimumSpeedKph / 3.6
    if relative < minimumMs or closing < minimumMs then return nil end
    return {relative=relative, closing=closing,
        sourceSpeed=length(source.vx, source.vy, source.vz),
        trafficSpeed=length(target.vx, target.vy, target.vz)}
end

function TI:getVehiclePhysicsNode(part)
    if part == nil then return nil end
    if part.getParentComponent ~= nil and valid(part.rootNode) then
        local ok, node = pcall(part.getParentComponent, part, part.rootNode)
        if ok and valid(node) then return node end
    end
    if part.components ~= nil and part.components[1] ~= nil and valid(part.components[1].node) then
        return part.components[1].node
    end
    return valid(part.rootNode) and part.rootNode or nil
end

function TI:getVehiclePosition(part)
    local size = part.size or {}
    local node = self:getVehiclePhysicsNode(part)
    return localToWorld(node, size.widthOffset or 0,
        (size.heightOffset or 0)+(size.height or 0)/2, size.lengthOffset or 0)
end

function TI:collectVehicleTargets(sourceRoot)
    self.targetNodes = {}
    local system = g_currentMission.vehicleSystem
    local sx, sy, sz = getWorldTranslation(sourceRoot.rootNode)
    for _, part in ipairs(system ~= nil and system.vehicles or {}) do
        if not part.isDeleted and not part.isDeleting and valid(part.rootNode) then
            local root = part.getRootVehicle ~= nil and part:getRootVehicle() or part
            if root ~= sourceRoot and valid(root.rootNode) then
                local x,y,z = self:getVehiclePosition(part)
                if length(x-sx,y-sy,z-sz) < 150 then
                    local physicsNode = self:getVehiclePhysicsNode(part)
                    local target = {node=physicsNode, key=root.rootNode, part=part, root=root, targetType="VEHICLE"}
                    self.targetNodes[part.rootNode] = target
                    for _, component in ipairs(part.components or {}) do
                        if valid(component.node) then self.targetNodes[component.node] = target end
                    end
                    self:sample(physicsNode,x,y,z)
                end
            end
        end
    end
end

function TI:resolveTarget(hitNode)
    -- Sensors/triggers are not physical vehicle contacts.
    if getHasTrigger ~= nil and getHasTrigger(hitNode) then return nil end
    local node = hitNode
    for _ = 1,32 do
        if not valid(node) then break end
        local target = self.targetNodes[node]
        if target ~= nil then return target end
        node = getParent(node)
    end
    local traffic = self:normalizeTraffic(hitNode)
    if traffic ~= nil and DerwenTrafficCourtesy.isCourtesyCollisionSuppressed ~= nil
        and DerwenTrafficCourtesy:isCourtesyCollisionSuppressed(traffic) then return nil end
    if traffic ~= nil then return {node=traffic,key=traffic,targetType="AI_VEHICLE"} end
    return self:resolveStaticTarget(hitNode)
end

function TI:getMappedObject(node)
    local current = node
    for _ = 1,32 do
        if not valid(current) then break end
        local object = g_currentMission:getNodeObject(current)
        if object ~= nil then return object end
        current = getParent(current)
    end
    return nil
end

function TI:resolveStaticTarget(node)
    local group = getCollisionFilterGroup(node)
    local has = function(flag) return bit32.band(group,flag) ~= 0 end
    if not (has(CollisionFlag.TREE) or has(CollisionFlag.BUILDING) or has(CollisionFlag.STATIC_OBJECT)) then return nil end
    local object = self:getMappedObject(node)
    local objectName = object ~= nil and object.getName ~= nil and object:getName() or getName(node)
    local hierarchyNames=collisionNames(node)
    local nodeNameForRule = hierarchyNames[1]
    if self.staticExclusions[nodeNameForRule] ~= nil
        and matchesStaticExclusion(self, nodeNameForRule, table.concat(hierarchyNames, " <- ")) then return nil end
    local combined = string.lower(table.concat(hierarchyNames," ") .. " " .. tostring(objectName or ""))
    for _,namePart in ipairs(self.IGNORED_STATIC_NAME_PARTS) do
        if string.find(combined,namePart,1,true) ~= nil then return nil end
    end
    local nodeName=string.lower(tostring(getName(node) or ""))
    if string.find(combined,"deutschland.i3d",1,true) ~= nil then
        -- The map marks road surfaces, pavements and kerbs as BUILDING/STATIC.
        -- Their Italian names make the driveable surface role explicit.
        if string.find(nodeName,"ts_asfalto",1,true)==1
            or string.find(nodeName,"ts_cordol",1,true)==1
            or string.find(nodeName,"ts_sterrato_cordol",1,true)==1
            or string.find(nodeName,"pavimentazione",1,true)==1
            or string.find(nodeName,"strade_",1,true)==1
            or nodeName=="strade_dorf" then return nil end
        -- Exact model/node pairs from the Deutschland I3D audit. These are
        -- grates, drains and port-trim/edge meshes, not impact obstacles.
        for modelName,nodes in pairs(self.DEUTSCHLAND_MODEL_EXCLUSIONS) do
            if nodes[nodeName] and string.find(combined,modelName,1,true) ~= nil then return nil end
        end
    end
    local targetType
    local displayName = objectName
    if has(CollisionFlag.TREE) then
        targetType="TREE"
        displayName="Tree"
    elseif object ~= nil and object.spec_fence ~= nil then targetType="FENCE"
    elseif string.find(combined,"gate",1,true) then targetType="GATE"
    elseif string.find(combined,"fence",1,true) then targetType="FENCE"
    elseif string.find(combined,"wall",1,true) then targetType="WALL"
    elseif string.find(combined,"telegraphpole",1,true) or string.find(combined,"telegraph pole",1,true) then
        targetType="STREET_FURNITURE"
        displayName="Telegraph Pole"
    elseif string.find(combined,"sign",1,true) or string.find(combined,"lamp",1,true)
        or string.find(combined,"bollard",1,true) or string.find(combined,"barrier",1,true)
        or string.find(combined,"bench",1,true) then targetType="STREET_FURNITURE"
    elseif has(CollisionFlag.BUILDING) then targetType="BUILDING"
    else targetType="OTHER_STATIC" end
    local key = object ~= nil and valid(object.rootNode) and object.rootNode or node
    return {node=node,key=key,object=object,targetType=targetType,isStatic=true,objectName=displayName}
end

-- Both Welsh catalogues use GIANTS FenceSegment, even for stone. Resolve
-- each new overlap once, including slow contacts that can continue a strike.
-- A fence root is shared by many, potentially disconnected, runs.
local welshCatalogues = {
    ["cleanwall.xml"] = {kind="WALL", label="Welsh stone wall", terminal="BREACHED",
        ids={SEGMENT=true, WEATHERED=true, DIPPED=true, CRUMBLING=true, BROKEN=true, BREACHED=true}},
    ["timber.xml"] = {kind="FENCE", label="Welsh timber fence", terminal="BROKEN",
        ids={SEGMENT=true, WEATHERED=true, PATCHED=true, FAILING=true, BROKEN=true}}
}

local function welshPanel(target)
    local fence = target.object
    if not target.isStatic or type(fence) ~= "table" or not fence.root
        or type(fence.getSegmentFromNode) ~= "function" then return nil end
    local parent = fence.parentObject
    if type(parent) ~= "table" then return nil end
    local path = tostring(parent.configFileName or fence.xmlFilename or ""):lower():gsub("\\", "/")
    local catalogue = welshCatalogues[path:match("([^/]+)$")]
    if not catalogue then return nil end
    -- Placeable:setFilename supplies the owning mod. Only fall back to the
    -- two known catalogue locations when no environment was supplied.
    local owner = parent.customEnvironment
    if owner == nil or owner == "" then
        local absolute = "/"..path
        if not absolute:match("/fs25_dm_welshfencing/objects/fences/[^/]+$")
            and not absolute:match("/fs25_welshfencing/[^/]+$") then return nil end
    elseif owner ~= "FS25_DM_WelshFencing" and owner ~= "FS25_WelshFencing" then
        return nil
    end
    if type(parent.getFence) ~= "function" or parent:getFence() ~= fence then return nil end
    local segment = fence:getSegmentFromNode(target.node)
    if not segment or segment.fence ~= fence then return nil end
    local template = segment:getId()
    if not catalogue.ids[template] then return nil end
    local panel,index = segment:getDeletablePanelFromNode(target.node)
    if not panel then return nil end
    local ax,ay,az,bx,by,bz = segment:getSegmentPartStartEnd(panel)
    if not ax or not ay or not az or not bx or not by or not bz then return nil end
    return {root=fence.root, ax=ax,ay=ay,az=az, bx=bx,by=by,bz=bz, catalogue=catalogue,
        terminal=template==catalogue.terminal, direct=segment:getSegmentPartFromNode(target.node)==panel,
        segment=segment.id, index=index}
end

function TI:onOverlap(hitNode)
    local context = self.context
    if context == nil then return true end
    local object = self:resolveTarget(hitNode)
    if object == nil or object.root == context.root then return true end
    local pairId = tostring(context.node) .. ":" .. tostring(object.key)
    local pair = self.contacts[pairId]
    if pair == nil then
        pair = {lastSeen=self.clock, enteredAt=self.clock, accepted=false,
            sourceNode=context.node,targetNode=object.node,targetKey=object.key}
        local recent = self.recentTargetIncidents[object.key]
        if recent ~= nil and self.clock-recent < self.SAME_INCIDENT_GUARD_MS then pair.accepted=true end
        pair.span = welshPanel(object)
        self.contacts[pairId] = pair
    end
    pair.lastSeen = self.clock
    if pair.accepted then
        if pair.span then self.boundary.spans[pair.span] = self.clock end
        return true
    end
    local source, target = context.motion, self.motion[object.node]
    local approach
    if object.isStatic and source ~= nil and source.valid then
        local speed = length(source.vx,source.vy,source.vz)
        if speed >= self.minimumSpeedKph/3.6 then
            approach={relative=speed,closing=speed,sourceSpeed=speed,trafficSpeed=0}
            local ox,oy,oz=getWorldTranslation(object.node)
            local distance=length(ox-source.x,0,oz-source.z)
            if distance > math.max(context.width,context.length)*1.5 and speed > 0 then
                local scale=math.max(context.width,context.length)*0.5/speed
                ox,oy,oz=source.x+source.vx*scale,source.y,source.z+source.vz*scale
            end
            object.contactX,object.contactY,object.contactZ=ox,oy,oz
        end
    else
        approach = self:measureApproach(source, target)
    end
    -- Allow a recent approaching sample on entry if the physics step already stopped us.
    if not object.isStatic and approach == nil and self.clock == pair.enteredAt and source ~= nil and target ~= nil
        and source.valid and target.valid then
        local dx, dz = target.x-source.x, target.z-source.z
        local separating = (source.vx-target.vx)*dx + (source.vz-target.vz)*dz < -0.01
        if not separating then approach = self:measureApproach(source.previous, target.previous) end
    end
    if approach ~= nil and (pair.candidate == nil or approach.closing > pair.candidate.approach.closing) then
        pair.candidate = {context=context, target=object, approach=approach}
    end
    return true
end

function TI:classifyImpactZone(localX, localZ, width, length)
    local longitudinal = localZ > length*0.25 and "FRONT" or (localZ < -length*0.25 and "REAR" or "SIDE")
    local side = localX > width*0.20 and "LEFT" or (localX < -width*0.20 and "RIGHT" or "CENTRE")
    return longitudinal .. "_" .. side, longitudinal, side
end

function TI:getPhysicsComponentIndex(part, node)
    for index, component in ipairs(part.components or {}) do
        if component.node == node then return index end
    end
    return nil
end

function TI:record(candidate)
    local c, a = candidate.context, candidate.approach
    local target = candidate.target
    local tx, ty, tz
    if target.isStatic then tx,ty,tz=target.contactX,target.contactY,target.contactZ
    elseif target.part ~= nil then tx,ty,tz = self:getVehiclePosition(target.part)
    else tx,ty,tz = self:getTrafficPosition(target.node) end
    local lx, ly, lz = worldToLocal(c.node, tx, ty, tz)
    lx, ly, lz = lx-c.ox, ly-c.oy, lz-c.oz
    -- Classification is explicitly approximate; no literal radiator/mesh inference.
    local zone, longitudinal, side = self:classifyImpactZone(lx, lz, c.width, c.length)
    local targetZone, targetLongitudinal, targetSide, targetLx, targetLy, targetLz, targetPhysicsIndex
    if target.part ~= nil and target.part.size ~= nil
        and (target.part.size.width or 0) > 0 and (target.part.size.length or 0) > 0 then
        local targetSize = target.part.size
        targetLx,targetLy,targetLz = worldToLocal(target.node,c.motion.x,c.motion.y,c.motion.z)
        targetLx = targetLx-(targetSize.widthOffset or 0)
        targetLy = targetLy-((targetSize.heightOffset or 0)+(targetSize.height or 0)/2)
        targetLz = targetLz-(targetSize.lengthOffset or 0)
        targetZone,targetLongitudinal,targetSide = self:classifyImpactZone(targetLx,targetLz,targetSize.width,targetSize.length)
        targetPhysicsIndex = self:getPhysicsComponentIndex(target.part,target.node)
    end
    local px, py, pz = localToWorld(c.node,
        c.ox+clamp(lx, -c.width/2, c.width/2),
        c.oy+clamp(ly, -c.height/2, c.height/2),
        c.oz+clamp(lz, -c.length/2, c.length/2))
    local env = g_currentMission.environment
    local collision=self:describeCollisionTarget(target)
    local entry = {
        incidentId=string.format("TC-%08d", self.nextId),
        vehicleName=vehicleName(c.root), vehicleFilename=c.root.configFileName or "",
        partName=vehicleName(c.part), partFilename=c.part.configFileName or "",
        vehicleId=c.root.uniqueId, partId=c.part.uniqueId,
        targetName=target.part ~= nil and vehicleName(target.part) or target.objectName or getName(target.node), targetType=target.targetType,
        targetObjectName=target.objectName,
        targetObjectFilename=target.object ~= nil and target.object.configFileName or nil,
        targetCollisionNodeId=collision.nodeId,targetCollisionNodeName=collision.nodeName,
        targetCollisionNodePath=collision.nodePath,targetCollisionHierarchy=collision.hierarchy,
        targetCollisionFilterGroup=collision.filterGroup,
        targetMappedObjectName=collision.mappedObjectName,targetMappedObjectClass=collision.mappedObjectClass,
        targetVehicleName=target.root ~= nil and vehicleName(target.root) or nil,
        targetFilename=target.part ~= nil and target.part.configFileName or nil,
        targetVehicleFilename=target.root ~= nil and target.root.configFileName or nil,
        targetVehicleId=target.root ~= nil and target.root.uniqueId or nil,
        targetPartId=target.part ~= nil and target.part.uniqueId or nil,
        targetFarmId=target.part ~= nil and target.part.getOwnerFarmId ~= nil and target.part:getOwnerFarmId()
            or (target.object ~= nil and target.object.ownerFarmId or nil),
        targetVehicleFarmId=target.root ~= nil and target.root.getOwnerFarmId ~= nil and target.root:getOwnerFarmId() or nil,
        targetFarmlandId=g_farmlandManager ~= nil and g_farmlandManager:getFarmlandIdAtWorldPosition(tx,tz) or nil,
        targetOwnershipQuality=target.object ~= nil and "OBJECT" or "FARMLAND_ONLY",
        targetPartMassKg=target.part ~= nil and massKg(target.part) or nil,
        targetSpeedMps=a.trafficSpeed,
        farmId=c.root.getOwnerFarmId ~= nil and c.root:getOwnerFarmId() or 0,
        day=env ~= nil and env.currentDay or 0, dayTimeMs=env ~= nil and math.floor(env.dayTime or 0) or 0,
        x=px, y=py, z=pz, localX=lx, localY=ly, localZ=lz,
        sourceSpeedMps=a.sourceSpeed, trafficSpeedMps=a.trafficSpeed,
        relativeSpeedMps=a.relative, closingSpeedMps=a.closing,
        combinationMassKg=c.combinationMassKg, partMassKg=massKg(c.part),
        physicsComponentCount=#(c.part.components or {}), impactZone=zone,
        impactLongitudinal=longitudinal, impactSide=side,
        sourcePhysicsComponentIndex=self:getPhysicsComponentIndex(c.part,c.node),
        targetImpactZone=targetZone,targetImpactLongitudinal=targetLongitudinal,targetImpactSide=targetSide,
        targetLocalX=targetLx,targetLocalY=targetLy,targetLocalZ=targetLz,
        targetPhysicsComponentIndex=targetPhysicsIndex,
        contactQuality="ESTIMATED_CENTRE_PROJECTION", faultAssessment="UNKNOWN",
        impactSpeedBasis=target.isStatic and "SOURCE_SPEED_STATIC" or "SIGNED_CLOSING_SPEED",
        -- Provisional speed bands for diagnostics, not damage/insurance values.
        severityClass=a.closing >= 14 and "SEVERE" or (a.closing >= 8 and "SERIOUS" or (a.closing >= 4 and "MODERATE" or "MINOR"))
    }
    self.nextId = self.nextId + 1
    self.history[#self.history + 1] = entry
    if #self.history > self.MAX_HISTORY then table.remove(self.history, 1) end
    log("INCIDENT %s farm=%d vehicle='%s' part='%s' traffic='%s' source=%.1fkm/h trafficSpeed=%.1fkm/h relative=%.1fkm/h closing=%.1fkm/h partMass=%.0fkg combinationMass=%.0fkg zone=%s quality=%s severity=%s position=%.2f,%.2f,%.2f fault=UNKNOWN",
        entry.incidentId, entry.farmId, entry.vehicleName, entry.partName, entry.targetName,
        a.sourceSpeed*3.6, a.trafficSpeed*3.6, a.relative*3.6, a.closing*3.6,
        entry.partMassKg, entry.combinationMassKg, zone, entry.contactQuality, entry.severityClass, px, py, pz)
    log("TARGET %s type=%s part='%s' vehicle='%s' ownerFarm=%s partMassKg=%s",
        entry.incidentId,entry.targetType,entry.targetName,entry.targetVehicleName or entry.targetName,
        tostring(entry.targetFarmId or "UNKNOWN"),tostring(entry.targetPartMassKg or "UNKNOWN"))
    log("OBJECT %s node='%s' id=%s filter=%s mapped='%s' class='%s' path='%s' hierarchy='%s'",
        entry.incidentId,entry.targetCollisionNodeName or "UNKNOWN",tostring(entry.targetCollisionNodeId or "UNKNOWN"),
        tostring(entry.targetCollisionFilterGroup or "UNKNOWN"),entry.targetMappedObjectName or "NONE",
        entry.targetMappedObjectClass or "NONE",entry.targetCollisionNodePath or "UNKNOWN",
        entry.targetCollisionHierarchy or "UNKNOWN")
    log("ZONES %s source=%s component=%s local=%.2f,%.2f,%.2f target=%s targetComponent=%s targetLocal=%s",
        entry.incidentId,entry.impactZone,tostring(entry.sourcePhysicsComponentIndex or "UNKNOWN"),lx,ly,lz,
        entry.targetImpactZone or "UNKNOWN",tostring(entry.targetPhysicsComponentIndex or "UNKNOWN"),
        entry.targetLocalX ~= nil and string.format("%.2f,%.2f,%.2f",entry.targetLocalX,entry.targetLocalY,entry.targetLocalZ) or "UNKNOWN")
    self:applyADSCollisionDamage(entry, c.root, target.root)
    self:publishIncident(entry)
    if g_currentMission.addIngameNotification ~= nil then
        local damageText
        if entry.targetType == "PEDESTRIAN" then damageText=" No vehicle system damage applied."
        else damageText=((entry.adsSourceDamage or 0) > 0 or (entry.adsTargetDamage or 0) > 0
            or (entry.adsSourceBreakdownCount or 0) > 0 or (entry.adsTargetBreakdownCount or 0) > 0)
            and " ADS damage applied." or " No compatible ADS vehicle affected." end
        g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_INFO,
            string.format("Accident recorded: %s / %s.%s", entry.partName, entry.targetName, damageText))
    end
end

local function sameEnd(x,y,z,u,v,w)
    local dx,dy,dz=x-u,y-v,z-w
    return dx*dx+dy*dy+dz*dz < 0.02*0.02
end

local function joined(a,b)
    return a.root==b.root and (sameEnd(a.ax,a.ay,a.az,b.ax,b.ay,b.az)
        or sameEnd(a.ax,a.ay,a.az,b.bx,b.by,b.bz) or sameEnd(a.bx,a.by,a.bz,b.ax,b.ay,b.az)
        or sameEnd(a.bx,a.by,a.bz,b.bx,b.by,b.bz))
end

-- A whole candidate wins, including its actual collider for exclusions,
-- damage, ownership and the Welsh listener. Overlap callback order varies.
local function preferContact(a,b)
    if not a then return false end
    if not b then return true end
    if a.span.terminal~=b.span.terminal then return not a.span.terminal end
    if a.approach.closing~=b.approach.closing then return a.approach.closing>b.approach.closing end
    if a.span.direct~=b.span.direct then return a.span.direct end
    if a.span.segment~=b.span.segment then return a.span.segment<b.span.segment end
    if a.span.index~=b.span.index then return a.span.index<b.span.index end
    if a.target.node~=b.target.node then return a.target.node<b.target.node end
    return a.context.node<b.context.node
end

local function addBoundaryContact(self, groups, pair)
    local span, candidate = pair.span, pair.candidate
    if candidate then
        candidate.span = span
        candidate.target.targetType = span.catalogue.kind
        candidate.target.objectName = span.catalogue.label
    end
    local group = {members={pair}, winner=candidate}
    for previous,seen in pairs(self.boundary.spans) do
        -- Time on foot or in a different tractor is not observed clearance.
        -- Only an overlap when this combination resumes extends a held hit.
        if (seen==self.boundary.lastScan or self.clock-seen<self.SAME_INCIDENT_GUARD_MS)
            and joined(span,previous) then group.reported=true break end
    end
    -- A middle panel can arrive last and join two previously separate sets.
    for i=#groups,1,-1 do
        local other=groups[i]
        for _,member in ipairs(other.members) do
            if joined(span,member.span) then
                for _,v in ipairs(other.members) do group.members[#group.members+1]=v end
                if preferContact(other.winner,group.winner) then group.winner=other.winner end
                group.reported=group.reported or other.reported
                table.remove(groups,i)
                break
            end
        end
    end
    groups[#groups+1]=group
end

function TI:scan()
    local controlled = DerwenTrafficCourtesy:getLocalVehicle()
    if controlled == nil then
        -- Retain contact latches while on foot to avoid duplicate incidents on re-entry.
        self.motion = {}
        return
    end
    local root = controlled.getRootVehicle ~= nil and controlled:getRootVehicle() or controlled
    if root ~= self.activeRoot then
        self.motion = {}
        self.contacts = {}
        self.boundary = self.boundaryByVehicle[root] or {spans={}}
        self.boundaryByVehicle[root] = self.boundary
        self.activeRoot = root
    end
    local parts = root.getChildVehicles ~= nil and root:getChildVehicles() or {root}
    parts = parts ~= nil and #parts > 0 and parts or {root}
    local comboMass = 0
    for _, part in ipairs(parts) do comboMass = comboMass + massKg(part) end
    self:refreshPedestrians()
    self:collectVehicleTargets(root)
    -- Motion is sampled before any overlap callback so each query sees the same time step.
    for _, traffic in ipairs(DerwenTrafficCourtesy:getTrafficVehicleEntries(root.rootNode)) do
        if traffic.distance < 150 then
            local x, y, z = self:getTrafficPosition(traffic.node)
            self:sample(traffic.node, x, y, z)
        end
    end
    for pairId, pair in pairs(self.contacts) do
        pair.candidate = nil
        if not valid(pair.sourceNode) or not valid(pair.targetNode)
            or self.clock-pair.lastSeen > self.REARM_MS then self.contacts[pairId] = nil end
    end
    for targetKey, acceptedAt in pairs(self.recentTargetIncidents) do
        if not valid(targetKey) or self.clock-acceptedAt > self.SAME_INCIDENT_GUARD_MS then
            self.recentTargetIncidents[targetKey] = nil
        end
    end
    for _, part in ipairs(parts) do
        local node = self:getVehiclePhysicsNode(part)
        local size = part.size
        -- Missing bounds are skipped, never invented for financial-quality detection.
        if valid(node) and size ~= nil and (size.width or 0) > 0 and (size.length or 0) > 0 and (size.height or 0) > 0 then
            local width, height, depth = size.width, size.height, size.length
            local ox, oy, oz = size.widthOffset or 0, (size.heightOffset or 0)+height/2, size.lengthOffset or 0
            local x, y, z = localToWorld(node, ox, oy, oz)
            local motion = self:sample(node, x, y, z)
            self.context = {root=root, part=part, node=node, motion=motion,
                width=width, height=height, length=depth, ox=ox, oy=oy, oz=oz, combinationMassKg=comboMass}
            local rx, ry, rz = getWorldRotation(node)
            overlapBox(x, y, z, rx, ry, rz, math.max(0.05, width/2-0.03), height/2, math.max(0.05, depth/2-0.03),
                "onOverlap", self, CollisionFlag.TRAFFIC_VEHICLE + CollisionFlag.VEHICLE
                    + CollisionFlag.STATIC_OBJECT + CollisionFlag.BUILDING + CollisionFlag.TREE,
                true, true, true, true)
            self:scanPedestrianContacts(self.context)
        end
    end
    self.context = nil
    local groups
    for _, pair in pairs(self.contacts) do
        if pair.span and pair.lastSeen == self.clock and not pair.accepted then
            groups = groups or {}
            addBoundaryContact(self, groups, pair)
            pair.candidate = nil
        elseif pair.candidate ~= nil and not pair.accepted then
            pair.accepted = true
            local lastAccepted = self.recentTargetIncidents[pair.targetKey]
            if lastAccepted == nil or self.clock-lastAccepted >= self.SAME_INCIDENT_GUARD_MS then
                self.recentTargetIncidents[pair.targetKey] = self.clock
                self:record(pair.candidate)
            end
            pair.candidate = nil
        end
    end
    if groups then
        for _,group in ipairs(groups) do
            -- Slow overlaps can carry an existing latch across a join, but
            -- cannot start an incident or prevent a later qualifying hit.
            if group.reported or group.winner then
                for _,member in ipairs(group.members) do
                    member.accepted = true
                    self.boundary.spans[member.span] = self.clock
                end
                if not group.reported then self:record(group.winner) end
            end
        end
    end
    self.boundary.lastScan = self.clock
    for span,lastSeen in pairs(self.boundary.spans) do
        if self.clock-lastSeen >= self.SAME_INCIDENT_GUARD_MS then self.boundary.spans[span]=nil end
    end
    for node, state in pairs(self.motion) do
        if not valid(node) or self.clock-state.time > 1000 then self.motion[node] = nil end
    end
end

function TI:update(dt)
    if not self.loaded or g_currentMission == nil then return end
    self:loadSettings()
    if not self.enabled or g_server == nil then return end
    -- Courtesy remains single-player in this release; do not imply MP validation.
    if g_currentMission.missionDynamicInfo ~= nil and g_currentMission.missionDynamicInfo.isMultiplayer then return end
    if g_currentMission.paused or dt <= 0 or dt > 250 then
        self.motion = {}
        self.elapsed = 0
        return
    end
    self.clock = self.clock + dt
    self.elapsed = self.elapsed + dt
    if self.elapsed < self.SAMPLE_MS then return end
    self.elapsed = 0
    self:scan()
end

addModEventListener(TI)
