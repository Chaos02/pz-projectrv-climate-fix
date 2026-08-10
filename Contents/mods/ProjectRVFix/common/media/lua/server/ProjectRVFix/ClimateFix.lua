-- Project RV Fix - ClimateFix
--
-- PROJECT RV Interior's cabins are plain map tiles at x >= 22560, y in
-- [12060, 12420] - far outside the normal playable map, shipped by the mod's
-- own common/media/maps data. The engine's room/roof detection runs once at
-- map load from roof sprite coverage and never found a roof over these tiles,
-- so square:isOutside() is baked in as true for every square in every RV
-- cabin. That flag has no Lua setter, so it can't be flipped after the fact.
--
-- The result: full outdoor rain and temperature apply inside the cabin
-- exactly as if you were standing in a field, worst during rain. The base
-- mod's own RVServerMP_V3.lua even ships a FillRainCollectorsInRoom function
-- that fills any rain barrel placed in the room from "rain" - proof the room
-- is being rained on, from the author's own code, just treated as a feature
-- instead of the bug it also is for the player standing next to that barrel.
--
-- Since isOutside can't be flipped, this counters its two player-facing
-- effects directly, once a second, for anyone standing in any RV interior:
--   - wetness (body + every worn clothing item) is always driven back to 0 -
--     the cabin physically has a roof regardless of power, so rain shouldn't
--     reach you, full stop
--   - body temperature is corrected ONLY if the RV actually has a real,
--     switched-on, powered Heater part (vanilla Build 42 vehicles can have
--     one - it's the same part behind the driver-seat "Heater On/Off" radial
--     option, and it doubles as AC via a negative temperature offset). No
--     heater, heater off, or no battery charge = no correction at all, so a
--     desert-parked RV with no AC running still cooks you and a snowed-in one
--     with no heater still freezes you, exactly like it should.
--
-- v1.0.0 used a flat "always comfortable" indoor temperature band instead.
-- Deliberately dropped: it made every RV a free climate-controlled shelter
-- regardless of whether its heater/AC was even on, which undersells exactly
-- the danger an unpowered RV in bad weather should represent.
--
-- Can be turned off entirely via the EnableCabinClimateControl sandbox
-- option (page "Project RV Fix") - when off, this file only fixes wetness
-- and leaves temperature untouched (full outdoor weather, same as vanilla
-- PROJECT RV Interior). See NOTES.md for the two other reported RV Interior
-- bugs (bus back-row tile/pathing, furniture placement) this file does not
-- address.

if isClient() then return end

local RV = require("RVVehicleTypes")
local VehicleTypes = RV.VehicleTypes

local ProjectRVFix = ProjectRVFix or {}

-- Mirrors PROJECT RV Interior's own interior check (RV_CheckIfInRV in
-- RVClientMP_V3.lua / RVFunction.CheckIfInRV in RVClientSP.lua): every room,
-- across every vehicle type, sits at x >= 22560, y in [12060, 12420]. Reusing
-- the same coarse bounding check upstream uses (rather than deriving one from
-- RVVehicleTypes) means this keeps working even if upstream adds more room
-- columns or vehicle types.
local function isInRVInterior(player)
    return player:getX() > 22500 and player:getY() > 12000
end

local function climateControlEnabled()
    local sv = SandboxVars and SandboxVars.ProjectRVFix
    if not sv or sv.EnableCabinClimateControl == nil then return true end
    return sv.EnableCabinClimateControl
end

local function getBaseModData()
    return ModData.getOrCreate("modPROJECTRVInterior")
end

-- The base mod's own shared save data - {ActualRoom, VehicleId, Seat,
-- RoomType} - written identically by RVServerMP_V3.lua and RVClientSP.lua.
-- Reading it is no more fragile than the coupling this mod already has via
-- require=\PROJECTRVInterior42; guarded throughout in case the shape ever
-- changes or the player isn't actually inside a tracked room.
local function getPlayerRoomData(player)
    local pmd = player:getModData()
    local playerId = pmd.projectRV_playerId
    if not playerId then return nil end
    local baseData = getBaseModData()
    return baseData.Players and baseData.Players[playerId]
end

-- Resolves the *actual* vehicle object from its last known position (base
-- mod's own modData.Vehicles cache, updated on EveryOneMinute by the driver).
-- getOrCreateGridSquare forces the chunk to load if it hasn't already - same
-- trade the base mod's own UpdateGen already makes for the hidden generator,
-- see mod-patches/ProjectRVInterior-IsoGenerator-chunk-nullguard.md. Can
-- return nil (vehicle moved, chunk still streaming, vehicle destroyed) - all
-- callers must handle that and simply skip this update, not fail loudly.
local function findVehicle(playerData)
    if not playerData or not playerData.VehicleId then return nil end
    local baseData = getBaseModData()
    local pos = baseData.Vehicles and baseData.Vehicles[playerData.VehicleId]
    if not pos then return nil end
    local square = nil
    pcall(function() square = getCell():getOrCreateGridSquare(pos.x, pos.y, pos.z) end)
    if not square then return nil end
    local vehicle = nil
    pcall(function() vehicle = square:getVehicleContainer() end)
    return vehicle
end

-- Same "does this interior currently have power" signal the base mod's own
-- UpdateGen computes for lights/appliances (RVServerMP_V3.lua) - reused here
-- rather than re-deriving battery charge ourselves, so the heater/AC draws
-- from the same single power model as everything else in the cabin.
local function roomHasPower(playerData)
    if not playerData or not playerData.ActualRoom or not playerData.RoomType then return false end
    local typeDef = VehicleTypes[playerData.RoomType]
    if not typeDef then return false end
    local room = playerData.ActualRoom
    local genX = typeDef.genX or -1
    local genY = typeDef.genY or -1
    local genFloor = typeDef.genFloor or 1
    local square = nil
    pcall(function()
        square = getCell():getGridSquare(room.x + genX, room.y + genY, (room.z or 0) + genFloor)
    end)
    if not square then return false end
    local generator = nil
    pcall(function() generator = square:getGenerator() end)
    if not generator then return false end
    local active = false
    pcall(function() active = generator:isActivated() end)
    return active
end

local function getHeater(vehicle)
    if not vehicle then return nil end
    local heater = nil
    pcall(function() heater = vehicle:getPartById("Heater") end)
    return heater
end

local TEMP_BLEND = 0.15                -- fraction of the outdoor+heater/target gap closed per update
local HEATER_DEFAULT_TEMP_OFFSET = 5   -- used only if turned on here before ever being set from the dashboard

local UPDATE_EVERY_TICKS = 60 -- roughly once a second at 60 ticks/s
local tickCounter = 0

local function fixTemperature(player, playerData)
    if not climateControlEnabled() then return end
    local vehicle = findVehicle(playerData)
    local heater = getHeater(vehicle)
    if not heater then return end
    local md = heater:getModData()
    if not md.active then return end
    if not roomHasPower(playerData) then return end
    local outdoorTemp = getWorld():getGlobalTemperature()
    local target = outdoorTemp + (md.temperature or 0)
    local current = player:getTemperature()
    if current and math.abs(current - target) > 0.01 then
        player:setTemperature(current + (target - current) * TEMP_BLEND)
    end
end

local function fixWetness(player)
    local stats = player:getStats()
    local wetness = stats and stats:get(CharacterStat.WETNESS)
    if wetness and wetness > 0 then
        player:getBodyDamage():decreaseBodyWetness(wetness)
    end
    local worn = player:getWornItems()
    if worn then
        for i = 0, worn:size() - 1 do
            local wornItem = worn:get(i)
            local item = wornItem and wornItem:getItem()
            if item and item.getWetness and item:getWetness() > 0 then
                item:setWetness(0)
            end
        end
    end
end

local function onTick()
    tickCounter = tickCounter + 1
    if tickCounter < UPDATE_EVERY_TICKS then return end
    tickCounter = 0
    local players = IsoPlayer.getPlayers()
    for i = 0, players:size() - 1 do
        local player = players:get(i)
        if player and not player:isDead() and isInRVInterior(player) then
            fixWetness(player)
            fixTemperature(player, getPlayerRoomData(player))
        end
    end
end
Events.OnTick.Add(onTick)

-- Reachability fix for the Heater/AC toggle itself: vanilla's own
-- Commands.toggleHeater (server/Vehicles/VehicleCommands.lua) requires
-- player:getVehicle() to be non-nil, which is never true once you've been
-- teleported into the interior room - so the existing driver-seat radial
-- toggle is unreachable from in here. This is the same three-line effect
-- (flip active, keep/seed temperature, transmit) via our own vehicle lookup
-- instead, triggered from the context-menu option in
-- client/ProjectRVFix/ContextMenu.lua.
local function onToggleHeaterRequest(player)
    if not climateControlEnabled() then
        HaloTextHelper.addBadText(player, getText("IGUI_ProjectRVFix_ClimateControlDisabled"))
        return
    end
    local playerData = getPlayerRoomData(player)
    local vehicle = findVehicle(playerData)
    if not vehicle then
        HaloTextHelper.addBadText(player, getText("IGUI_ProjectRVFix_VehicleUnreachable"))
        return
    end
    local heater = getHeater(vehicle)
    if not heater then
        HaloTextHelper.addBadText(player, getText("IGUI_ProjectRVFix_NoHeater"))
        return
    end
    if not roomHasPower(playerData) then
        HaloTextHelper.addBadText(player, getText("IGUI_ProjectRVFix_NoPower"))
        return
    end
    local md = heater:getModData()
    md.active = not md.active
    if md.temperature == nil then md.temperature = HEATER_DEFAULT_TEMP_OFFSET end
    pcall(function() vehicle:transmitPartModData(heater) end)
    if md.active then
        HaloTextHelper.addGoodText(player, getText("IGUI_ProjectRVFix_HeaterOn"))
    else
        HaloTextHelper.addBadText(player, getText("IGUI_ProjectRVFix_HeaterOff"))
    end
end

local function onClientCommand(module, command, player, args)
    if module ~= "ProjectRVFix" then return end
    if command == "toggleHeater" then
        onToggleHeaterRequest(player)
    end
end
Events.OnClientCommand.Add(onClientCommand)

return ProjectRVFix
