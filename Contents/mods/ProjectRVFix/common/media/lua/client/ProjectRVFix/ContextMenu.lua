-- Project RV Fix - ContextMenu
--
-- The vehicle's real Heater part (see server/ProjectRVFix/ClimateFix.lua)
-- already has a full driver-seat radial toggle in vanilla, but you're not
-- seated in anything once teleported into the RV interior room - so that
-- control is unreachable from in here. This adds the one thing missing: a
-- right-click option that flips the same switch from inside the cabin.

local function isInRVInterior(player)
    return player:getX() > 22500 and player:getY() > 12000
end

local function climateControlEnabled()
    local sv = SandboxVars and SandboxVars.ProjectRVFix
    if not sv or sv.EnableCabinClimateControl == nil then return true end
    return sv.EnableCabinClimateControl
end

local function onFillWorldObjectContextMenu(playerIndex, context, worldobjects)
    if not climateControlEnabled() then return end
    local player = getSpecificPlayer(playerIndex)
    if not player or not isInRVInterior(player) then return end
    context:addOption(getText("ContextMenu_ProjectRVFix_ToggleHeater"), player, function()
        sendClientCommand("ProjectRVFix", "toggleHeater", {})
    end, player)
end
Events.OnFillWorldObjectContextMenu.Add(onFillWorldObjectContextMenu)
