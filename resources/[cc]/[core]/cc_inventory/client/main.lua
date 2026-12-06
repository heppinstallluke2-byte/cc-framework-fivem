local isOpen = false
local pendingRequest = false
local inventoryData = { items = {}, weight = 0, maxWeight = CC_INVENTORY_CONFIG.MaxWeight }

local function resetNuiFocus()
    SetNuiFocus(false, false)
    SetNuiFocusKeepInput(false)
end

local function closestVehicleNetworkId()
    local ped = PlayerPedId()
    if ped == 0 or not DoesEntityExist(ped) then return nil end
    local coords = GetEntityCoords(ped)
    local vehicle = GetClosestVehicle(coords.x, coords.y, coords.z, 4.0, 0, 70)
    if vehicle == 0 or not DoesEntityExist(vehicle) then return nil end
    local netId = NetworkGetNetworkIdFromEntity(vehicle)
    return netId and netId > 0 and netId or nil
end

local function vehicleIdForItem(itemName)
    for _, item in ipairs(inventoryData.items or {}) do
        if item.name == itemName and (item.type == 'repair' or item.type == 'clean') then
            return closestVehicleNetworkId()
        end
    end
    return nil
end

local function setOpen(value)
    local nextOpen = value == true
    if isOpen == nextOpen then
        if not nextOpen then resetNuiFocus() end
        return
    end
    isOpen = nextOpen
    if isOpen then
        SetNuiFocus(true, true)
        SetNuiFocusKeepInput(false)
        SendNUIMessage({ action = 'open', inventory = inventoryData })
    else
        resetNuiFocus()
        SendNUIMessage({ action = 'close' })
    end
end

local function notify(message, kind)
    exports.cc_lib:Notify(message, kind or 'inform')
end

local function fetchInventory(onComplete)
    if pendingRequest then
        if onComplete then onComplete(false, 'Please wait.') end
        return
    end
    pendingRequest = true
    local ok, requestId = pcall(function()
        return exports.cc_lib:TriggerServerCallback('cc_inventory:getInventory', function(succeeded, result)
            pendingRequest = false
            if succeeded and type(result) == 'table' and result.ok == true and type(result.inventory) == 'table' then
                inventoryData = result.inventory
                if onComplete then onComplete(true, inventoryData) end
            else
                local message = type(result) == 'table' and result.error or 'Inventory could not be loaded.'
                if onComplete then onComplete(false, message) end
            end
        end)
    end)
    if not ok or requestId == false then
        pendingRequest = false
        if onComplete then onComplete(false, 'Could not contact the inventory service.') end
    end
end

RegisterNetEvent('cc_inventory:client:open', function()
    if isOpen or pendingRequest then return end
    fetchInventory(function(ok, payloadOrError)
        if ok then
            setOpen(true)
        else
            notify(payloadOrError or 'Inventory could not be loaded.', 'error')
        end
    end)
end)

RegisterNetEvent('cc_inventory:client:sync', function(data)
    if type(data) ~= 'table' then return end
    inventoryData = data
    if isOpen then
        SendNUIMessage({ action = 'sync', inventory = inventoryData })
    end
end)

RegisterNetEvent('cc_inventory:client:useAuthorized', function(item, vehicleNetId)
    if type(item) ~= 'table' then return end
    local ped = PlayerPedId()
    if ped == 0 or not DoesEntityExist(ped) then return end

    if item.type == 'consumable' then
        local health = GetEntityHealth(ped)
        local maxHealth = GetEntityMaxHealth(ped)
        local heal = math.max(0, math.min(100, math.floor(tonumber(item.heal) or 0)))
        if heal > 0 and health > 0 then
            SetEntityHealth(ped, math.min(maxHealth, health + heal))
        end
        local armour = math.max(0, math.min(100, math.floor(tonumber(item.armour) or 0)))
        if armour > 0 then
            SetPedArmour(ped, math.min(100, GetPedArmour(ped) + armour))
        end
        notify(('Used %s.'):format(tostring(item.label or 'item')), 'success')
    elseif item.type == 'weapon' and type(item.weapon) == 'string' then
        local weaponHash = joaat(item.weapon)
        GiveWeaponToPed(ped, weaponHash, math.max(0, math.floor(tonumber(item.ammo) or 0)), false, false)
        SetCurrentPedWeapon(ped, weaponHash, true)
        notify(('Equipped %s.'):format(tostring(item.label or 'weapon')), 'success')
    elseif item.type == 'repair' or item.type == 'clean' then
        local netId = tonumber(vehicleNetId)
        if not netId or not NetworkDoesNetworkIdExist(netId) then
            notify('The vehicle is no longer available.', 'error')
            return
        end
        local vehicle = NetToVeh(netId)
        if vehicle == 0 or not DoesEntityExist(vehicle) or #(GetEntityCoords(ped) - GetEntityCoords(vehicle)) > 5.0 then
            notify('Move closer to the vehicle and try again.', 'error')
            return
        end
        if item.type == 'repair' then
            SetVehicleFixed(vehicle)
            SetVehicleDeformationFixed(vehicle)
            SetVehicleUndriveable(vehicle, false)
            SetVehicleEngineOn(vehicle, true, true, false)
            notify('Vehicle repaired.', 'success')
        else
            SetVehicleDirtLevel(vehicle, 0.0)
            WashDecalsFromVehicle(vehicle, 1.0)
            notify('Vehicle cleaned.', 'success')
        end
    end

    fetchInventory(function(ok, data)
        if ok and isOpen then
            SendNUIMessage({ action = 'sync', inventory = data })
        end
    end)
end)

RegisterNUICallback('close', function(_, cb)
    setOpen(false)
    cb({ ok = true })
end)

RegisterNUICallback('refresh', function(_, cb)
    fetchInventory(function(ok, payloadOrError)
        if ok then
            SendNUIMessage({ action = 'sync', inventory = payloadOrError })
            cb({ ok = true })
        else
            cb({ ok = false, error = payloadOrError or 'Inventory refresh failed.' })
        end
    end)
end)

RegisterNUICallback('useItem', function(data, cb)
    if type(data) ~= 'table' or type(data.name) ~= 'string' then
        cb({ ok = false, error = 'Invalid item.' })
        return
    end
    local vehicleNetId = vehicleIdForItem(data.name)
    local definitionType
    for _, item in ipairs(inventoryData.items or {}) do
        if item.name == data.name then
            definitionType = item.type
            break
        end
    end
    if (definitionType == 'repair' or definitionType == 'clean') and not vehicleNetId then
        cb({ ok = false, error = 'Move within four metres of a vehicle first.' })
        return
    end

    local ok, requestId = pcall(function()
        return exports.cc_lib:TriggerServerCallback('cc_inventory:useItem', function(succeeded, result)
            if succeeded and type(result) == 'table' and result.ok then
                cb({ ok = true })
            else
                local message = type(result) == 'table' and result.error or 'Could not use item.'
                cb({ ok = false, error = message })
                notify(message, 'error')
            end
        end, data.name, vehicleNetId)
    end)
    if not ok or requestId == false then
        cb({ ok = false, error = 'Inventory service is unavailable.' })
    end
end)

RegisterNUICallback('quickSlot', function(data, cb)
    if type(data) ~= 'table' then
        cb({ ok = false, error = 'Invalid quick-slot request.' })
        return
    end
    local ok, requestId = pcall(function()
        return exports.cc_lib:TriggerServerCallback('cc_inventory:setQuickSlot', function(succeeded, result)
            if succeeded and type(result) == 'table' and result.ok then
                cb({ ok = true })
            else
                cb({ ok = false, error = type(result) == 'table' and result.error or 'Could not assign quick slot.' })
            end
        end, data.name, tonumber(data.slot))
    end)
    if not ok or requestId == false then
        cb({ ok = false, error = 'Inventory service is unavailable.' })
    end
end)

RegisterCommand('cc_inventory_close', function()
    if isOpen then setOpen(false) end
end, false)
RegisterKeyMapping('cc_inventory_close', 'Close Capital Creed inventory', 'keyboard', 'ESCAPE')

RegisterCommand('cc_inventory_open', function()
    if not isOpen then TriggerEvent('cc_inventory:client:open') end
end, false)
RegisterKeyMapping('cc_inventory_open', 'Open Capital Creed inventory', 'keyboard', CC_INVENTORY_CONFIG.OpenKey)

for slot = 1, CC_INVENTORY_CONFIG.QuickSlots do
    RegisterCommand(('cc_inventory_slot_%d'):format(slot), function()
        if isOpen then return end
        for _, item in ipairs(inventoryData.items or {}) do
            if tonumber(item.quickSlot) == slot then
                local vehicleNetId = vehicleIdForItem(item.name)
                if (item.type == 'repair' or item.type == 'clean') and not vehicleNetId then
                    notify('Move within four metres of a vehicle first.', 'error')
                    return
                end
                exports.cc_lib:TriggerServerCallback('cc_inventory:useItem', function(succeeded, result)
                    if not succeeded or type(result) ~= 'table' or not result.ok then
                        notify(type(result) == 'table' and result.error or 'Could not use quick-slot item.', 'error')
                    end
                end, item.name, vehicleNetId)
                return
            end
        end
    end, false)
    RegisterKeyMapping(('cc_inventory_slot_%d'):format(slot), ('Use inventory quick slot %d'):format(slot), 'keyboard', tostring(slot))
end

AddEventHandler('onClientResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    isOpen = false
    pendingRequest = false
    inventoryData = { items = {}, weight = 0, maxWeight = CC_INVENTORY_CONFIG.MaxWeight }
    resetNuiFocus()
end)

AddEventHandler('onClientResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    isOpen = false
    pendingRequest = false
    inventoryData = { items = {}, weight = 0, maxWeight = CC_INVENTORY_CONFIG.MaxWeight }
    resetNuiFocus()
end)

exports('GetInventory', function()
    return inventoryData
end)
