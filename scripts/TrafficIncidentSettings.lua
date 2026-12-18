-- Reuse the native traffic setting row and binary control. No base-game XML edits.
local TI = DerwenTrafficIncidents
local unpack = unpack or table.unpack
local managerTitle = "Manage collision exclusions"

local function chooseExclusion(add, mission)
    local labels, entries = {}, {}
    if add then
        for i = #TI.history, 1, -1 do
            local incident = TI.history[i]
            local rule = TI:getIncidentExclusion(incident)
            local existing = rule ~= nil and TI.staticExclusions[rule.node] or nil
            if rule ~= nil and (existing == nil or not (existing[""] or existing[rule.hierarchy])) then
                local minutes = math.floor((incident.dayTimeMs or 0) / 60000) % 1440
                labels[#labels + 1] = string.format("%s | %s | Day %d %02d:%02d",
                    rule.label, incident.incidentId or "?", incident.day or 0, math.floor(minutes / 60), minutes % 60)
                entries[#entries + 1] = rule
            end
        end
    else
        for i, rule in ipairs(TI.staticExclusionEntries) do
            labels[i] = string.format("%d. %s", i, rule.label or rule.hierarchy or rule.node)
            entries[i] = rule
        end
    end
    if #entries == 0 then
        InfoDialog.show(add and "There are no recent static incidents available to exclude." or "There are no saved exclusions.")
        return
    end

    local action = add and "Ignore this object" or "Remove exclusion"
    OptionDialog.show(function(index)
        local entry = entries[index]
        if entry == nil or g_currentMission ~= mission or not TI:canManageExclusions() then return end
        local identity = entry.hierarchy or ("All static colliders named " .. entry.node)
        local label = entry.label ~= nil and (entry.label .. "\n") or ""
        YesNoDialog.show(function(confirmed)
            if not confirmed or g_currentMission ~= mission then return end
            local saved, message = TI:changeStaticExclusion(entry, add)
            InfoDialog.show(saved and (add and "Object excluded." or "Exclusion removed.") or message)
        end, nil, label .. identity, action, action)
    end, add and "Select a recent static collision." or "Select a saved exclusion.", action, labels)
end

function TI:showExclusionsManager()
    if not self:canManageExclusions() then return end
    local mission = g_currentMission
    MultiOptionDialog.show(function(action)
        if g_currentMission ~= mission or not self:canManageExclusions() then return end
        if action == MultiOptionDialog.ACTION.ACCEPT then
            chooseExclusion(true, mission)
        elseif action == MultiOptionDialog.ACTION.ACTIVATE then
            chooseExclusion(false, mission)
        end
    end, nil, "Manage the static objects ignored in this save.", managerTitle,
        "Add exclusion", "Close", "Remove exclusion")
end

local function createExclusionsRow(frame, layout, template, index)
    local row = template:clone(layout, false, true)
    row.id = "derwenTrafficExclusionsRow"
    for _, element in ipairs(row.elements) do
        if element.setTexts ~= nil then
            local x, y = element.position[1], element.position[2]
            local width, height = element.size[1], element.size[2]
            local anchors, pivot = element.anchors, element.pivot
            element:delete()
            local button = ButtonElement.new()
            button.id = "derwenTrafficManageExclusions"
            button.target = frame
            row:addElement(button)
            button:applyProfile("buttonOK")
            g_gui:assignPlaySampleCallback(button)
            button:setAnchors(unpack(anchors))
            button:setPivot(unpack(pivot))
            button.inputActionName = nil
            button.isTriggerableByGlobalAction = false
            button.hideKeyboardGlyph = true
            button.fitToContent = false
            button.handleFocus = true
            button:setPosition(x, y)
            button:setSize(width, height)
            button:setText("Manage")
            button.onClickCallback = function() TI:showExclusionsManager() end
            button:reloadFocusHandling()
            button:onGuiSetupFinished()
            TI.exclusionsButton = button
            break
        end
    end
    for _, element in ipairs(row.elements) do
        if element ~= TI.exclusionsButton and element.setText ~= nil then
            element:setText(managerTitle)
        end
    end
    -- GUI elements are appended on clone. Put this row below the speed control.
    for i, element in ipairs(layout.elements) do
        if element == row then table.remove(layout.elements, i); break end
    end
    table.insert(layout.elements, index, row)
    return row
end

function TI:ensureSettingsRow(frame)
    if not self.loaded then return end
    self:loadSettings()
    if self.settingsFrame ~= frame then self:removeSettingsRow() end
    if self.settingsRow == nil then
        local template = frame.multiDirt ~= nil and frame.multiDirt.parent or nil
        local layout = frame.gameSettingsLayout
        if template == nil or layout == nil then return end
        local row = template:clone(layout, false, true)
        self.settingsRow = row
        self.settingsFrame = frame
        row.id = "derwenTrafficAccidentsRow"
        for _, element in ipairs(row.elements) do
            if element.setTexts ~= nil then
                self.settingsToggle = element
                element.id = "derwenTrafficMinimumSpeed"
                local texts = {"Off"}
                for i = 2, #self.MIN_SPEED_OPTIONS_KPH do
                    local speed = self.MIN_SPEED_OPTIONS_KPH[i]
                    local displaySpeed = g_i18n ~= nil and g_i18n:getSpeed(speed) or speed
                    local unit = g_i18n ~= nil and g_i18n:getSpeedMeasuringUnit() or "km/h"
                    texts[i] = string.format("%.0f %s", displaySpeed, unit)
                end
                element:setTexts(texts)
                -- Leave the native control's target intact for focus/sound callbacks.
                element.onClickCallback = function(_, state)
                    if TI.loaded then TI:setMinimumSpeed(TI.MIN_SPEED_OPTIONS_KPH[state] or 0) end
                end
                local tooltip = element:getDescendantByName("ignore")
                if tooltip ~= nil then
                    tooltip:setText("Vehicle contacts use signed closing speed; static-object contacts use the impacting vehicle/attachment speed. Slower contacts are ignored. Off disables records.")
                end
            elseif element.setText ~= nil then
                element:setText("Minimum Accident Speed")
            end
        end
        -- Place the additional control immediately below the standard traffic setting.
        for i, element in ipairs(layout.elements) do
            if element == row then table.remove(layout.elements, i); break end
        end
        local index = #layout.elements + 1
        for i, element in ipairs(layout.elements) do
            if element == template then index = i + 1; break end
        end
        table.insert(layout.elements, index, row)
        self.exclusionsRow = createExclusionsRow(frame, layout, template, index + 1)
        layout:invalidateLayout()
    end
    if self.settingsToggle ~= nil then
        local state, bestDifference = 1, math.huge
        for i, speed in ipairs(self.MIN_SPEED_OPTIONS_KPH) do
            local difference = math.abs(speed - self.minimumSpeedKph)
            if difference < bestDifference then state, bestDifference = i, difference end
        end
        self.settingsToggle:setState(state, false)
        self.settingsToggle:setDisabled(g_server == nil or (g_currentMission.missionDynamicInfo ~= nil and g_currentMission.missionDynamicInfo.isMultiplayer))
    end
    if self.exclusionsButton ~= nil then
        self.exclusionsButton:setDisabled(not self:canManageExclusions())
    end
    frame:updateAlternatingElements(frame.gameSettingsLayout)
end

function TI:removeSettingsRow()
    if self.exclusionsRow ~= nil then self.exclusionsRow:delete() end
    self.exclusionsRow = nil
    self.exclusionsButton = nil
    if self.settingsRow ~= nil then
        local layout = self.settingsRow.parent
        self.settingsRow:delete()
        if layout ~= nil then layout:invalidateLayout() end
    end
    self.settingsRow = nil
    self.settingsToggle = nil
    self.settingsFrame = nil
end

InGameMenuSettingsFrame.onFrameOpen = Utils.appendedFunction(InGameMenuSettingsFrame.onFrameOpen, function(frame)
    TI:ensureSettingsRow(frame)
end)

FSCareerMissionInfo.saveToXMLFile = Utils.appendedFunction(FSCareerMissionInfo.saveToXMLFile, function(info)
    if g_currentMission ~= nil and g_currentMission.missionInfo == info then
        TI:saveSettings()
        TI:copyExclusionsToNativeSave(info)
    end
end)
