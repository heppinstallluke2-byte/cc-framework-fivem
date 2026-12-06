-- Server side only tracks networked entities that have target options (so clients can drop
-- them when the entity goes away) and relays vehicle door toggles to the entity owner.

---@type table<number, true>
local trackedEntities = {}

local MAX_DOOR_DISTANCE = 15.0

---@param netId any
---@return number? entity
local function resolveEntity(netId)
    if type(netId) ~= 'number' then return end

    local entity = NetworkGetEntityFromNetworkId(netId)

    if entity and entity ~= 0 and DoesEntityExist(entity) then
        return entity
    end
end

RegisterNetEvent('ox_target:setEntityHasOptions', function(netId)
    local entity = resolveEntity(netId)

    if not entity then return end

    Entity(entity).state.hasTargetOptions = true
    trackedEntities[netId] = true
end)

RegisterNetEvent('ox_target:toggleEntityDoor', function(netId, door)
    local src = source
    local entity = resolveEntity(netId)

    if not entity or type(door) ~= 'number' or door < 0 or door > 5 or door % 1 ~= 0 then return end

    -- the sender has to be standing near the vehicle
    local ped = GetPlayerPed(src)

    if not ped or ped == 0 then return end

    if #(GetEntityCoords(ped) - GetEntityCoords(entity)) > MAX_DOOR_DISTANCE then return end

    local owner = NetworkGetEntityOwner(entity)

    if owner and owner > 0 then
        TriggerClientEvent('ox_target:toggleEntityDoor', owner, netId, door)
    end
end)

CreateThread(function()
    local removed = {}

    while true do
        Wait(10000)

        local count = 0

        for netId in pairs(trackedEntities) do
            local entity = resolveEntity(netId)

            if not entity or not Entity(entity).state.hasTargetOptions then
                trackedEntities[netId] = nil
                count = count + 1
                removed[count] = netId
            end
        end

        if count > 0 then
            TriggerClientEvent('ox_target:removeEntity', -1, removed)
            removed = {}
        end
    end
end)
