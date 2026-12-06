local cooldowns = {}
local shopIndex = {}
local stopping = false

local function log(message)
    print(('[cc_shops] %s'):format(tostring(message)))
end

local function validPlayerId(src)
    return type(src) == 'number' and src > 0 and GetPlayerEndpoint(src) ~= nil
end

local function checkCooldown(src, action, seconds)
    local now = GetGameTimer()
    cooldowns[src] = cooldowns[src] or {}
    local untilMs = cooldowns[src][action] or 0
    if now < untilMs then return false end
    cooldowns[src][action] = now + math.floor((seconds or 1) * 1000)
    return true
end

local function buildShopIndex()
    shopIndex = {}
    local cfg = CC_SHOPS_CONFIG or {}
    local categories = cfg.Categories or {}
    local locations = cfg.Locations or {}

    for i = 1, #locations do
        local loc = locations[i]
        local cat = type(loc) == 'table' and categories[loc.category] or nil
        if type(loc) == 'table' and loc.id and type(cat) == 'table' then
            local itemsById = {}
            local catItems = cat.items or {}
            for j = 1, #catItems do
                local item = catItems[j]
                if type(item) == 'table' and item.id then
                    itemsById[item.id] = item
                end
            end
            shopIndex[loc.id] = {
                id = loc.id,
                categoryId = loc.category,
                category = cat,
                coords = loc.coords,
                items = itemsById
            }
        end
    end
end

local function registerInventoryItems()
    local itemsById = {}
    for _, category in pairs((CC_SHOPS_CONFIG and CC_SHOPS_CONFIG.Categories) or {}) do
        for _, item in ipairs(category.items or {}) do
            if type(item) == 'table' and type(item.id) == 'string' then
                itemsById[item.id] = item
            end
        end
    end
    local items = {}
    for _, item in pairs(itemsById) do items[#items + 1] = item end
    local ok, registered, reason = pcall(function()
        return exports.cc_inventory:RegisterItems(items)
    end)
    if not ok or registered ~= true then
        log(('could not register shop catalogue with cc_inventory: %s'):format(tostring(reason or registered)))
        return false
    end
    log(('registered %d shop items with cc_inventory'):format(#items))
    return true
end

local function formatGBP(amount)
    local symbol = (CC_SHOPS_CONFIG and CC_SHOPS_CONFIG.CurrencySymbol) or '£'
    return ('%s%.2f'):format(symbol, tonumber(amount) or 0.0)
end

local function deliverItem(src, item, quantity)
    local cfg = CC_SHOPS_CONFIG or {}
    if cfg.UseInventoryExport then
        local ok, added = pcall(function()
            return exports.cc_inventory:AddItem(src, item.id, quantity, {})
        end)
        if not ok or added ~= true then
            return false, 'Your inventory is full or unavailable.'
        end
        return true
    end

    TriggerClientEvent('cc_shops:client:applyPurchasedItem', src, {
        id = item.id,
        label = item.label,
        type = item.type,
        weapon = item.weapon,
        ammo = item.ammo,
        heal = item.heal,
        armour = item.armour
    }, quantity)
    return true
end

local function registerCallbacks()
    exports.cc_lib:RegisterServerCallback('cc_shops:purchase', function(src, shopId, paymentMethod, basket)
        if not validPlayerId(src) then
            return { ok = false, error = 'Invalid session.' }
        end

        local cfg = CC_SHOPS_CONFIG or {}
        if not checkCooldown(src, 'purchase', cfg.PurchaseCooldownSeconds or 1.0) then
            return { ok = false, error = 'Please wait a moment before making another purchase.' }
        end

        local hasCharOk, hasChar = pcall(function()
            return exports.cc_characters:HasActiveCharacter(src)
        end)
        if not hasCharOk or hasChar ~= true then
            return { ok = false, error = 'You must have an active character loaded.' }
        end

        local shop = shopIndex[tostring(shopId or '')]
        if not shop or not shop.coords then
            return { ok = false, error = 'Shop could not be verified.' }
        end

        paymentMethod = tostring(paymentMethod or 'cash'):lower()
        if paymentMethod ~= 'cash' and paymentMethod ~= 'bank' then
            return { ok = false, error = 'Invalid payment method.' }
        end
        if shop.category.cashOnly and paymentMethod ~= 'cash' then
            return { ok = false, error = 'This dealer only accepts cash.' }
        end

        local ped = GetPlayerPed(src)
        if not ped or ped == 0 or not DoesEntityExist(ped) then
            return { ok = false, error = 'Character entity could not be verified.' }
        end

        local pCoords = GetEntityCoords(ped)
        local sCoords = vector3(shop.coords.x, shop.coords.y, shop.coords.z)
        if #(pCoords - sCoords) > (cfg.MaxServerDistance or 6.5) then
            return { ok = false, error = 'You are too far from the shop counter.' }
        end

        if type(basket) ~= 'table' or next(basket) == nil then
            return { ok = false, error = 'Your basket is empty.' }
        end

        local validatedLines = {}
        local totalCost = 0.0
        local lineCount = 0

        local seenItems = {}
        for key, rawEntry in pairs(basket) do
            lineCount = lineCount + 1
            if lineCount > 25 then
                return { ok = false, error = 'Too many distinct items in one transaction.' }
            end
            local itemId = type(rawEntry) == 'table' and rawEntry.id or key
            local rawQty = type(rawEntry) == 'table' and rawEntry.quantity or rawEntry
            itemId = tostring(itemId or '')
            local numericQty = tonumber(rawQty)
            local qty = numericQty and math.floor(numericQty) or 0
            local item = shop.items[tostring(itemId)]
            if not item or not numericQty or numericQty ~= qty or qty < 1 or qty > 50 or seenItems[itemId] then
                return { ok = false, error = 'One or more items in your basket are invalid.' }
            end
            seenItems[itemId] = true
            local lineTotal = math.floor(((item.price * qty) * 100) + 0.5) / 100
            totalCost = math.floor(((totalCost + lineTotal) * 100) + 0.5) / 100
            validatedLines[#validatedLines + 1] = { item = item, quantity = qty }
        end

        if totalCost <= 0 then
            return { ok = false, error = 'Invalid transaction total.' }
        end

        if cfg.UseInventoryExport then
            local inventoryLines = {}
            for i = 1, #validatedLines do
                inventoryLines[i] = { name = validatedLines[i].item.id, count = validatedLines[i].quantity }
            end
            local carryOk, canCarry, carryError = pcall(function()
                return exports.cc_inventory:CanCarryItems(src, inventoryLines)
            end)
            if not carryOk or canCarry ~= true then
                return { ok = false, error = carryError or 'Your inventory cannot carry these items.' }
            end
        end

        local payOk, paid, payErr = pcall(function()
            return exports.cc_core:RemoveMoney(src, paymentMethod, totalCost, ('Shop purchase (%s)'):format(shop.category.label))
        end)
        if not payOk or paid ~= true then
            return { ok = false, error = payErr or ('Insufficient %s funds.'):format(paymentMethod == 'bank' and 'bank' or 'cash') }
        end

        for i = 1, #validatedLines do
            local line = validatedLines[i]
            local delivered, deliverErr = deliverItem(src, line.item, line.quantity)
            if not delivered then
                for rollback = 1, i - 1 do
                    local previous = validatedLines[rollback]
                    pcall(function()
                        exports.cc_inventory:RemoveItem(src, previous.item.id, previous.quantity)
                    end)
                end
                pcall(function()
                    exports.cc_core:AddMoney(src, paymentMethod, totalCost, 'Shop purchase refund')
                end)
                return { ok = false, error = deliverErr or 'Could not deliver purchased items.' }
            end
        end

        return {
            ok = true,
            total = totalCost,
            formattedTotal = formatGBP(totalCost),
            paymentMethod = paymentMethod
        }
    end)
end

AddEventHandler('playerDropped', function()
    local src = source
    cooldowns[src] = nil
end)

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    stopping = false
    buildShopIndex()
    registerInventoryItems()
    registerCallbacks()
    local count = 0
    for _ in pairs(shopIndex) do count = count + 1 end
    log(('shop service ready (%d locations indexed)'):format(count))
end)

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= 'cc_inventory' or GetCurrentResourceName() ~= 'cc_shops' then return end
    registerInventoryItems()
end)

AddEventHandler('cc_inventory:server:registryReady', function()
    if GetCurrentResourceName() == 'cc_shops' then
        registerInventoryItems()
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    stopping = true
    cooldowns = {}
    shopIndex = {}
end)
