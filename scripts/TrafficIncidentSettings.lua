-- Reuse the native traffic setting row and binary control. No base-game XML edits.
local TI = DerwenTrafficIncidents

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
    frame:updateAlternatingElements(frame.gameSettingsLayout)
end

function TI:removeSettingsRow()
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
    if g_currentMission ~= nil and g_currentMission.missionInfo == info then TI:saveSettings() end
end)
