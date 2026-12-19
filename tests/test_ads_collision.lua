-- Run in the Traffic Courtesy root with Lua 5.4. For the provider run, pass
-- a trusted ADS 0.13.1.0 directory as the first argument, or set adsPath
-- in the invoking harness. No provider files are bundled with this mod.
local root = adsPath or (arg and arg[1])
math.clamp = function(value, minimum, maximum)
    return math.min(math.max(value, minimum), maximum)
end
if root then
    AdvancedDamageSystem = {}
    dofile(root .. "/scripts/ADS_Config.lua")
    dofile(root .. "/scripts/ADS_Utils.lua")
    dofile(root .. "/scripts/core/ADS_VehiclePerformance.lua")
    dofile(root .. "/scripts/core/ADS_Components.lua")
else
    -- Detached component and fault records exercise only the TC adapter.
    ADS_VehiclePerformance = {initializeState=function() end}
    ADS_Components = {
        getComponentDefinition=function(id, vehicle)
            assert(vehicle.spec_AdvancedDamageSystem.components[id])
            return {systemId=id=="radiator" and "cooling" or "hitch"}
        end,
        applyCollisionImpact=function(vehicle, data)
            local id = next(vehicle.spec_AdvancedDamageSystem.components)
            return {applied=true,components={{id=id,resourceBefore=0.9,resourceAfter=0.9-data.severity*0.2}},
                faults={{id="RADIATOR_FAILURE",progressAfter=0.1}}}
        end
    }
end
local components = ADS_Components
local performance = ADS_VehiclePerformance
_G.FS25_AdvancedDamageSystem = { ADS_Components = components }
function addModEventListener(listener) assert(type(listener.update) == "function") end
dofile("scripts/TrafficIncidents.lua")
local incidents = DerwenTrafficIncidents
local legacyDamage, legacyFaults = incidents.applyADSDamage, incidents.rollADSBreakdowns
incidents.applyADSDamage = function() error("API path must not use legacy damage") end
incidents.rollADSBreakdowns = function() error("API path must not roll a second fault") end

local function vehicleWith(componentId)
    local vehicle = {
        isServer = true,
        spec_AdvancedDamageSystem = {
            components = {[componentId] = {resource = 0.9, stress = 0}},
            adsDirtyFlag_components = 1,
            adsDirtyFlag_breakdowns = 2
        },
        dirty = {},
        raiseDirtyFlags = function(self, flag) self.dirty[flag] = true end,
        reconcileEffectLifecycle = function(self) self.reconciled = true end
    }
    performance.initializeState(vehicle)
    return vehicle
end

local originalAPI, calls = components.applyCollisionImpact, {}
components.applyCollisionImpact = function(vehicle, data)
    calls[#calls + 1] = { vehicle=vehicle, zone=data.zone, severity=data.severity }
    return originalAPI(vehicle, data)
end
local function newEntry()
    return {
        incidentId="fixture", targetType="VEHICLE", severityClass="SEVERE",
        combinationMassKg=2000, targetPartMassKg=4000,
        impactLongitudinal="FRONT", targetImpactLongitudinal="REAR"
    }
end

local originalRandom = math.random
math.random = function() return 0 end
local source, target = vehicleWith("radiator"), vehicleWith("threePointHitch")
local entry = newEntry()
incidents:applyADSCollisionDamage(entry, source, target)
assert(#calls == 2 and calls[1].vehicle == source and calls[2].vehicle == target)
assert(calls[1].zone == "FRONT" and calls[2].zone == "REAR")
assert(calls[1].severity == 1 and calls[2].severity == 0.25)
assert(entry.adsSourceDamage > entry.adsTargetDamage and entry.adsTargetDamage > 0)
assert(entry.adsSourceConditionDeltas:match("^radiator="))
assert(entry.adsSourceSystems == "ads_spec_system_cooling" and entry.adsSourceStressDeltas == "radiator=0.000000")
assert(entry.adsSourceBreakdownCount == 1 and entry.adsSourceBreakdowns:find(":progress=", 1, true))
assert(entry.adsSourceBreakdownProgress > 0 and entry.adsSourceBreakdownStage == nil)
if root then assert(source.dirty[1] and source.dirty[2] and source.reconciled) end

calls = {}
entry = newEntry()
incidents:applyADSCollisionDamage(entry, source, source)
assert(#calls == 1 and entry.adsTargetDamage == nil, "shared root hit once")

calls = {}
entry = newEntry()
entry.targetType = "PEDESTRIAN"
incidents:applyADSCollisionDamage(entry, source, target)
assert(#calls == 0 and entry.adsSourceDamage == nil, "pedestrian incident leaves ADS untouched")

calls = {}
entry = newEntry()
target.isServer = false
incidents:applyADSCollisionDamage(entry, source, target)
assert(#calls == 1 and entry.adsTargetDamage == 0, "client-owned target is not mutated")
math.random = originalRandom

components.applyCollisionImpact = function() return nil, "unsupportedVehicle" end
entry = newEntry()
incidents:applyADSCollisionDamage(entry, source, nil)
assert(entry.adsSourceDamage == 0 and entry.adsSourceBreakdownCount == 0)
components.applyCollisionImpact = function() error("injected API failure") end
entry = newEntry()
incidents:applyADSCollisionDamage(entry, source, nil)
assert(entry.adsSourceDamage == 0 and entry.adsSourceBreakdownCount == 0)

local attempts = 0
components.applyCollisionImpact = function()
    attempts = attempts + 1
    return {applied=true}
end
entry = newEntry()
incidents:applyADSCollisionDamage(entry, source, nil)
assert(entry.adsSourceDamage==0 and attempts==1, "never retry a malformed response through the legacy adapter")

components.applyCollisionImpact = nil
incidents.applyADSDamage = legacyDamage
incidents.rollADSBreakdowns = legacyFaults
local legacyCalls = 0
local legacy = {
    isServer=true,
    spec_AdvancedDamageSystem={systems={chassis={condition=1, stress=0}, cooling={condition=1, stress=0}}},
}
legacy.applyInstantDamageToSystem = function(self, system, amount)
    legacyCalls = legacyCalls + 1
    local state = self.spec_AdvancedDamageSystem.systems[system:match("ads_spec_system_(.+)")]
    state.condition = state.condition - amount
end
entry = newEntry()
incidents:applyADSCollisionDamage(entry, legacy, nil)
assert(legacyCalls == 2 and math.abs(entry.adsSourceDamage - 0.45) < 1e-9, "existing system adapter still runs")
print("Traffic Courtesy collision API adoption checks passed")
