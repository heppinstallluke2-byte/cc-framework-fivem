local shopOpen = false
local activeShopId = nil
local stopping = false
local createdBlips = {}
local registeredZones = {}

local TILL_MODELS = {
    'prop_till_01',
    'prop_till_02',
    'prop_till_03',
    'v_ret_gc_cashreg',
    'prop_cs_till_01'
}

local function notify(message, kind)
    pcall(function()
        exports.cc_lib:Notify(message, kind or 'inform')
    end)
end

local function closeShop()
    if shopOpen then
        shopOpen = false
        activeShopId = nil
        SendNUIMessage({ action = 'close' })
    end
    SetNuiFocus(false, false)
    SetNuiFocusKeepInput(false)
end

local function getNearestLocationForCoords(coords, maxRadius)
    if not coords then return nil, nil end
    local searchCoords = vector3(coords.x, coords.y, coords.z)
    local nearestId, nearestLoc = nil, nil
    local bestDist = maxRadius or 15.0

    for id, loc in pairs(CC_SHOPS_CONFIG.Locations or {}) do
        if type(loc) == 'table' and loc.coords then
            local locVec = vector3(loc.coords.x, loc.coords.y, loc.coords.z)
            local dist = #(searchCoords - locVec)
            if dist <= bestDist then
                bestDist = dist
                nearestId = id
                nearestLoc = loc
            end
        end
    end
    return nearestId, nearestLoc
end

local function openShop(locationId)
    if stopping or shopOpen then return end
    local loc = CC_SHOPS_CONFIG.Locations and CC_SHOPS_CONFIG.Locations[locationId]
    if type(loc) ~= 'table' then return end

    local category = CC_SHOPS_CONFIG.Categories and CC_SHOPS_CONFIG.Categories[loc.category]
    if type(category) ~= 'table' then
        notify('This store catalogue is currently unavailable.', 'error')
        return
    end

    local char = LocalPlayer.state.ccActiveCharacter
    if type(char) ~= 'table' or not tonumber(char.id) then
        notify('You must select a character before shopping.', 'error')
        return
    end

    shopOpen = true
    activeShopId = locationId
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(false)

    local playerData = LocalPlayer.state.ccCorePlayerData or {}
    SendNUIMessage({
        action = 'open',
        shop = {
            id = locationId,
            label = loc.label or category.label or 'Shop',
            category = loc.category,
            cashOnly = loc.cashOnly == true or category.cashOnly == true,
            currency = CC_SHOPS_CONFIG.CurrencySymbol or '£',
            items = category.items or {}
        },
        balances = {
            cash = tonumber(playerData.cash) or 0,
            bank = tonumber(playerData.bank) or 0
        }
    })
end

local function openShopFromTill(data)
    if type(data) ~= 'table' then return end
    local checkCoords = (data.entity and data.entity ~= 0 and DoesEntityExist(data.entity))
        and GetEntityCoords(data.entity) or data.coords
    local id = getNearestLocationForCoords(checkCoords, 15.0)
    if id then
        openShop(id)
    else
        notify('No active till found at this counter.', 'error')
    end
end

AddEventHandler('cc_shops:client:targetOpenShop', function(locationId)
    if type(locationId) == 'string' then openShop(locationId) end
end)
AddEventHandler('cc_shops:client:targetOpenFromTill', openShopFromTill)

local function setupShops()
    for id, loc in pairs(CC_SHOPS_CONFIG.Locations or {}) do
        if type(loc) == 'table' and loc.coords then
            local category = CC_SHOPS_CONFIG.Categories and CC_SHOPS_CONFIG.Categories[loc.category]
            if loc.blip ~= false and category and category.blip then
                local blip = AddBlipForCoord(loc.coords.x, loc.coords.y, loc.coords.z)
                SetBlipSprite(blip, category.blip.sprite or 52)
                SetBlipDisplay(blip, 4)
                SetBlipScale(blip, category.blip.scale or 0.75)
                SetBlipColour(blip, category.blip.colour or 2)
                SetBlipAsShortRange(blip, true)
                BeginTextCommandSetBlipName('STRING')
                AddTextComponentSubstringPlayerName(loc.label or category.label or 'Shop')
                EndTextCommandSetBlipName(blip)
                createdBlips[#createdBlips + 1] = blip
            end

            if loc.useZoneFallback == true or loc.category == 'blackmarket' then
                local zoneName = ('cc_shops_zone_%s'):format(tostring(id))
                exports.cc_target:AddSphereZone({
                    name = zoneName,
                    coords = vector3(loc.coords.x, loc.coords.y, loc.coords.z),
                    radius = 1.6,
                    options = {
                        {
                            name = 'browse_shop_zone',
                            label = ('Browse %s'):format(loc.label or 'Store'),
                            icon = 'fa-solid fa-cash-register',
                            distance = 2.5,
                            event = 'cc_shops:client:targetOpenShop',
                            args = id,
                            canInteract = function()
                                return not shopOpen
                            end,
                            onSelect = function()
                                openShop(id)
                            end
                        }
                    }
                })
                registeredZones[#registeredZones + 1] = zoneName
            end
        end
    end

    exports.cc_target:AddModel(TILL_MODELS, {
        {
            name = 'cc_shops_use_till',
            label = 'Use Till',
            icon = 'fa-solid fa-cash-register',
            distance = 2.5,
            event = 'cc_shops:client:targetOpenFromTill',
            canInteract = function(entity, _, coords)
                if shopOpen then return false end
                local checkCoords = (entity and entity ~= 0 and DoesEntityExist(entity)) and GetEntityCoords(entity) or coords
                local id = getNearestLocationForCoords(checkCoords, 15.0)
                return id ~= nil
            end,
            onSelect = openShopFromTill
        }
    })
end

RegisterNUICallback('close', function(_, cb)
    closeShop()
    cb({ ok = true })
end)

RegisterNUICallback('purchase', function(data, cb)
    if not shopOpen or not activeShopId or type(data) ~= 'table' then
        cb({ ok = false, error = 'Shop session is closed.' })
        return
    end
    local paymentMethod = tostring(data.paymentMethod or 'cash')
    local items = data.items
    if type(items) ~= 'table' or #items == 0 then
        cb({ ok = false, error = 'Your basket is empty.' })
        return
    end

    local ok, reqId = pcall(function()
        return exports.cc_lib:TriggerServerCallback('cc_shops:purchase', function(succeeded, result)
            if succeeded and type(result) == 'table' and result.ok == true then
                cb({
                    ok = true,
                    balances = result.balances,
                    message = result.message or 'Purchase completed.'
                })
                notify(result.message or 'Purchase completed.', 'success')
            else
                local err = type(result) == 'table' and result.error or 'Purchase failed.'
                cb({ ok = false, error = err })
                notify(err, 'error')
            end
        end, activeShopId, paymentMethod, items)
    end)

    if not ok or reqId == false then
        cb({ ok = false, error = 'Could not contact shop service.' })
    end
end)

local function clearShopRegistrations()
    for i = 1, #registeredZones do
        exports.cc_target:RemoveZone(registeredZones[i])
    end
    registeredZones = {}
    for i = 1, #createdBlips do
        if DoesBlipExist(createdBlips[i]) then RemoveBlip(createdBlips[i]) end
    end
    createdBlips = {}
end

AddEventHandler('onClientResourceStart', function(resourceName)
    if resourceName == GetCurrentResourceName() then
        setupShops()
    elseif resourceName == 'cc_target' then
        -- cc_target owns its registrations in memory. Rebuild ours whenever it
        -- restarts so shops do not silently lose their target options.
        clearShopRegistrations()
        setupShops()
    end
end)

AddEventHandler('onClientResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    stopping = true
    closeShop()
    for i = 1, #registeredZones do
        exports.cc_target:RemoveZone(registeredZones[i])
    end
    registeredZones = {}
    for i = 1, #createdBlips do
        if DoesBlipExist(createdBlips[i]) then
            RemoveBlip(createdBlips[i])
        end
    end
    createdBlips = {}
end)
