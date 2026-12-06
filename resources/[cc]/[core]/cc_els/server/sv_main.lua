local EVENT_COOLDOWN_MS = 75
local lastActionAt = {}
local vehicleGeneration = 0
local vehicleGenerations = {}

local function validSource(src)
    return type(src) == 'number' and src > 0 and GetPlayerName(src) ~= nil
end

local function isRateLimited(src, eventName)
    local now = GetGameTimer()
    local playerActions = lastActionAt[src]
    if not playerActions then
        playerActions = {}
        lastActionAt[src] = playerActions
    end

    local last = playerActions[eventName] or 0
    if now - last < EVENT_COOLDOWN_MS then return true end
    playerActions[eventName] = now
    return false
end

local function getPlayerVehicleNetId(src)
    if not validSource(src) then return nil end

    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return nil end

    local vehicle = GetVehiclePedIsIn(ped, false)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return nil end

    -- ELS input is available to the driver and front passenger only.
    local seat = GetPedInVehicleSeat(vehicle, -1) == ped or GetPedInVehicleSeat(vehicle, 0) == ped
    if not seat then return nil end

    local netId = NetworkGetNetworkIdFromEntity(vehicle)
    if not netId or netId <= 0 then return nil end

    local state = Entity(vehicle).state
    local generation = state.ccElsGeneration
    if type(generation) ~= 'string' then
        vehicleGeneration = vehicleGeneration + 1
        generation = ('%s:%s'):format(GetGameTimer(), vehicleGeneration)
        state:set('ccElsGeneration', generation, true)
    end
    vehicleGenerations[netId] = generation
    return netId, vehicle, generation
end

local function relay(src, eventName, ...)
    local netId, vehicle, generation = getPlayerVehicleNetId(src)
    if not netId or isRateLimited(src, eventName) then return end
    local model = GetEntityModel(vehicle)
    local plate = GetVehicleNumberPlateText(vehicle) or ''
    TriggerClientEvent(eventName, -1, src, netId, generation, model, plate, ...)
end

RegisterNetEvent('ELS:ChangeStage', function(stage)
    local src = source
    if type(stage) ~= 'number' or stage % 1 ~= 0 or stage < 0 or stage > 2 then return end
    relay(src, 'ELS:ChangeStage', stage)
end)

RegisterNetEvent('ELS:ToggleSiren', function(tone)
    local src = source
    if type(tone) ~= 'number' or tone % 1 ~= 0 or tone < 0 or tone > 8 then return end
    relay(src, 'ELS:ToggleSiren', tone)
end)

RegisterNetEvent('ELS:ToggleBullhorn', function(enabled)
    local src = source
    if type(enabled) ~= 'boolean' then return end
    relay(src, 'ELS:ToggleBullhorn', enabled)
end)

RegisterNetEvent('ELS:PatternChange', function(patternName, enabled)
    local src = source
    local allowedPatterns = {
        PRIMARY = true,
        REARPRIMARY = true,
        SECONDARY = true,
        WARNING = true
    }
    if type(patternName) ~= 'string' or not allowedPatterns[patternName] or type(enabled) ~= 'boolean' then return end
    relay(src, 'ELS:PatternChange', patternName, enabled)
end)

RegisterNetEvent('ELS:IndicatorChange', function(mode, enabled)
    local src = source
    if type(mode) ~= 'number' or mode % 1 ~= 0 or mode < 1 or mode > 3 or type(enabled) ~= 'boolean' then return end
    local netId, vehicle, generation = getPlayerVehicleNetId(src)
    if not netId or isRateLimited(src, 'ELS:IndicatorChange') then return end
    local model = GetEntityModel(vehicle)
    local plate = GetVehicleNumberPlateText(vehicle) or ''
    TriggerClientEvent('ELS:IndicatorChange', -1, netId, generation, model, plate, mode, enabled)
end)

AddEventHandler('playerDropped', function()
    lastActionAt[source] = nil
end)

AddEventHandler('entityRemoved', function(entity)
    if type(entity) ~= 'number' or entity == 0 then return end
    local ok, entityType = pcall(GetEntityType, entity)
    if not ok or entityType ~= 2 then return end
    local netId = NetworkGetNetworkIdFromEntity(entity)
    if type(netId) == 'number' and netId > 0 then
        local stateOk, stateBag = pcall(function() return Entity(entity).state end)
        local generation = vehicleGenerations[netId] or (stateOk and stateBag and stateBag.ccElsGeneration)
        vehicleGenerations[netId] = nil
        if type(generation) == 'string' then
            TriggerClientEvent('ELS:VehicleRemoved', -1, netId, generation)
        end
    end
end)
