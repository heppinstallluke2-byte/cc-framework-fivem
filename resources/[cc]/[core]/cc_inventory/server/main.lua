local itemRegistry = {}
local cooldowns = {}
local schemaReady = false
local stopping = false

local function log(message)
    print(('[cc_inventory] %s'):format(tostring(message)))
end

local function validPlayer(src)
    return type(src) == 'number' and src > 0 and GetPlayerName(src) ~= nil
end

local function dbReady()
    if stopping then return false end
    local ok, ready = pcall(function() return exports.cc_core:IsDatabaseReady() end)
    return ok and ready == true
end

local function dbQuery(sql, params)
    if stopping then return nil, 'resource is stopping' end
    local ok, rows, err = pcall(function() return exports.cc_core:DbQuery(sql, params or {}) end)
    if not ok then return nil, tostring(rows) end
    if err ~= nil then return nil, tostring(err) end
    return rows, nil
end

local function dbSingle(sql, params)
    if stopping then return nil, 'resource is stopping' end
    local ok, row, err = pcall(function() return exports.cc_core:DbSingle(sql, params or {}) end)
    if not ok then return nil, tostring(row) end
    if err ~= nil then return nil, tostring(err) end
    return row, nil
end

local function dbUpdate(sql, params)
    if stopping then return nil, 'resource is stopping' end
    local ok, changed, err = pcall(function() return exports.cc_core:DbUpdate(sql, params or {}) end)
    if not ok then return nil, tostring(changed) end
    if err ~= nil then return nil, tostring(err) end
    return changed, nil
end

local function ensureSchema()
    if stopping then return false, 'resource is stopping' end
    if schemaReady then return true end
    if not dbReady() then return false, 'database bridge is not ready' end

    local _, err = dbQuery([[CREATE TABLE IF NOT EXISTS `cc_inventory_items` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `character_id` INT UNSIGNED NOT NULL,
        `license` VARCHAR(96) NOT NULL,
        `item_name` VARCHAR(64) NOT NULL,
        `count` INT UNSIGNED NOT NULL DEFAULT 0,
        `quick_slot` TINYINT UNSIGNED NULL DEFAULT NULL,
        `metadata_json` LONGTEXT NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        UNIQUE KEY `uq_cc_inventory_character_item` (`character_id`, `item_name`),
        UNIQUE KEY `uq_cc_inventory_character_quick_slot` (`character_id`, `quick_slot`),
        KEY `idx_cc_inventory_license` (`license`),
        CONSTRAINT `chk_cc_inventory_count` CHECK (`count` > 0)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]], {})
    if err then
        log(('schema initialization failed: %s'):format(err))
        return false, err
    end

    schemaReady = true
    log('cc_inventory_items schema ready')
    return true
end

local function corePlayer(src)
    if not validPlayer(src) or not dbReady() then return nil end
    local ok, player = pcall(function() return exports.cc_core:GetPlayer(src) end)
    if not ok or type(player) ~= 'table' or player.loaded ~= true or type(player.license) ~= 'string' then
        return nil
    end
    return player
end

local function activeCharacter(src, player)
    local ok, character = pcall(function() return exports.cc_characters:GetActiveCharacter(src) end)
    if not ok or type(character) ~= 'table' or type(tonumber(character.id)) ~= 'number' then
        return nil
    end
    return {
        id = math.floor(tonumber(character.id)),
        license = player.license
    }
end

local function characterFor(src)
    local player = corePlayer(src)
    if not player then return nil end
    return activeCharacter(src, player)
end

local function safeItemName(value)
    return type(value) == 'string' and #value >= 1 and #value <= 64 and value:match('^[a-z0-9_]+$') ~= nil
end

local function validCount(value, maximum)
    return type(value) == 'number' and value == math.floor(value) and value >= 1 and value <= maximum
end

local function getDefinition(itemName)
    return safeItemName(itemName) and itemRegistry[itemName] or nil
end

local function getRows(character)
    local ready, err = ensureSchema()
    if not ready then return nil, err end

    local rows, queryError = dbQuery([[SELECT `item_name`, `count`, `quick_slot`, `metadata_json`
        FROM `cc_inventory_items`
        WHERE `character_id` = ? AND `license` = ?
        ORDER BY `item_name` ASC]], { character.id, character.license })
    if type(rows) ~= 'table' then
        return nil, queryError or 'inventory query failed'
    end
    return rows, nil
end

local function publicInventory(rows)
    local items = {}
    local weight = 0.0
    for i = 1, #rows do
        local row = rows[i]
        local definition = itemRegistry[row.item_name]
        local count = math.floor(tonumber(row.count) or 0)
        if definition and count > 0 then
            local unitWeight = tonumber(definition.weight) or CC_INVENTORY_CONFIG.DefaultItemWeight
            weight = weight + (unitWeight * count)
            items[#items + 1] = {
                name = row.item_name,
                label = definition.label,
                description = definition.description or '',
                type = definition.type or 'item',
                count = count,
                weight = unitWeight,
                quickSlot = tonumber(row.quick_slot),
                usable = definition.type == 'consumable'
                    or definition.type == 'weapon'
                    or definition.type == 'repair'
                    or definition.type == 'clean'
            }
        end
    end
    return {
        items = items,
        weight = math.floor(weight * 100 + 0.5) / 100,
        maxWeight = CC_INVENTORY_CONFIG.MaxWeight
    }
end

local function syncInventory(src)
    if stopping or not validPlayer(src) then return false, 'Unavailable.' end
    local character = characterFor(src)
    if not character then return false, 'No active character.' end
    local rows, err = getRows(character)
    if not rows then return false, err end
    TriggerClientEvent('cc_inventory:client:sync', src, publicInventory(rows))
    return true
end

local function currentWeight(character)
    local rows, err = getRows(character)
    if not rows then return nil, err end
    local weight = 0.0
    for i = 1, #rows do
        local definition = itemRegistry[rows[i].item_name]
        if definition then
            local unitWeight = tonumber(definition.weight) or CC_INVENTORY_CONFIG.DefaultItemWeight
            weight = weight + (unitWeight * (tonumber(rows[i].count) or 0))
        end
    end
    return weight, nil
end

local function addItem(src, itemName, count)
    if stopping then return false, 'Inventory service is restarting.' end
    local character = characterFor(src)
    local definition = getDefinition(itemName)
    if not character then return false, 'An active character is required.' end
    if not definition then return false, 'This item is not registered by a Capital Creed shop.' end
    if not validCount(count, CC_INVENTORY_CONFIG.MaxStack) then return false, 'Invalid item quantity.' end

    local ready, schemaError = ensureSchema()
    if not ready then return false, schemaError end

    local weight, weightError = currentWeight(character)
    if weight == nil then return false, weightError end

    local itemWeight = tonumber(definition.weight) or CC_INVENTORY_CONFIG.DefaultItemWeight
    if weight + (itemWeight * count) > CC_INVENTORY_CONFIG.MaxWeight then
        return false, 'Your inventory is too heavy.'
    end

    local encoded = '{}'
    local meta = {
        label = definition.label,
        description = definition.description or '',
        type = definition.type or 'item',
        weapon = definition.weapon,
        ammo = tonumber(definition.ammo) or 0,
        heal = tonumber(definition.heal) or 0,
        armour = tonumber(definition.armour) or 0
    }
    local encodeOk, encodedValue = pcall(json.encode, meta)
    if encodeOk and type(encodedValue) == 'string' then
        encoded = encodedValue
    end

    local _, err = dbUpdate([[INSERT INTO `cc_inventory_items` (`character_id`, `license`, `item_name`, `count`, `metadata_json`)
        VALUES (?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE
            `count` = `count` + VALUES(`count`),
            `metadata_json` = VALUES(`metadata_json`)]],
        { character.id, character.license, itemName, count, encoded })
    if err then return false, err end

    syncInventory(src)
    return true
end

local function getItemCount(src, itemName)
    if stopping then return 0 end
    local character = characterFor(src)
    if not character or not getDefinition(itemName) then return 0 end
    local row = dbSingle([[SELECT `count` FROM `cc_inventory_items`
        WHERE `character_id` = ? AND `license` = ? AND `item_name` = ?
        LIMIT 1]], { character.id, character.license, itemName })
    return type(row) == 'table' and (tonumber(row.count) or 0) or 0
end

local function removeItem(src, itemName, count)
    if stopping then return false, 'Inventory service is restarting.' end
    local character = characterFor(src)
    if not character then return false, 'An active character is required.' end
    if not getDefinition(itemName) or not validCount(count, CC_INVENTORY_CONFIG.MaxStack) then
        return false, 'Invalid item removal.'
    end

    local row, err = dbSingle([[SELECT `count` FROM `cc_inventory_items`
        WHERE `character_id` = ? AND `license` = ? AND `item_name` = ?
        LIMIT 1]], { character.id, character.license, itemName })
    if err then return false, err end
    if type(row) ~= 'table' or (tonumber(row.count) or 0) < count then
        return false, 'Not enough items.'
    end

    local remaining = tonumber(row.count) - count
    local _, updateError
    if remaining <= 0 then
        _, updateError = dbUpdate([[DELETE FROM `cc_inventory_items`
            WHERE `character_id` = ? AND `license` = ? AND `item_name` = ?]],
            { character.id, character.license, itemName })
    else
        _, updateError = dbUpdate([[UPDATE `cc_inventory_items`
            SET `count` = ?
            WHERE `character_id` = ? AND `license` = ? AND `item_name` = ?]],
            { remaining, character.id, character.license, itemName })
    end
    if updateError then return false, updateError end

    syncInventory(src)
    return true
end

local function allowAction(src, action, delay)
    local now = GetGameTimer()
    cooldowns[src] = cooldowns[src] or {}
    if now < (cooldowns[src][action] or 0) then return false end
    cooldowns[src][action] = now + delay
    return true
end

exports('RegisterItems', function(items)
    if type(items) ~= 'table' then return false, 'items must be a table' end
    for i = 1, #items do
        local sourceItem = items[i]
        if type(sourceItem) == 'table' and safeItemName(sourceItem.id) and type(sourceItem.label) == 'string' then
            local itemType = sourceItem.type
            if itemType ~= 'consumable' and itemType ~= 'weapon' and itemType ~= 'repair' and itemType ~= 'clean' then
                itemType = 'item'
            end
            itemRegistry[sourceItem.id] = {
                label = exports.cc_lib:SanitizeInput(sourceItem.label, 64) or sourceItem.id,
                description = exports.cc_lib:SanitizeInput(sourceItem.description or '', 240) or '',
                type = itemType,
                weapon = type(sourceItem.weapon) == 'string' and sourceItem.weapon:match('^WEAPON_[A-Z0-9_]+$') and sourceItem.weapon or nil,
                ammo = math.max(0, math.min(10000, math.floor(tonumber(sourceItem.ammo) or 0))),
                heal = math.max(0, math.min(100, math.floor(tonumber(sourceItem.heal) or 0))),
                armour = math.max(0, math.min(100, math.floor(tonumber(sourceItem.armour) or 0))),
                weight = math.max(0.01, math.min(50, tonumber(sourceItem.weight) or CC_INVENTORY_CONFIG.DefaultItemWeight))
            }
        end
    end
    return true
end)

exports('AddItem', addItem)
exports('RemoveItem', removeItem)
exports('GetItemCount', getItemCount)
exports('HasItem', function(src, itemName, count)
    local requested = math.max(1, math.floor(tonumber(count) or 1))
    return getItemCount(src, itemName) >= requested
end)
exports('CanCarryItems', function(src, items)
    if stopping then return false, 'Inventory service is restarting.' end
    local character = characterFor(src)
    if not character or type(items) ~= 'table' then return false, 'An active character is required.' end
    local weight, err = currentWeight(character)
    if weight == nil then return false, err end
    local addedWeight = 0.0
    for i = 1, #items do
        local entry = items[i]
        local definition = type(entry) == 'table' and getDefinition(entry.name) or nil
        local count = type(entry) == 'table' and tonumber(entry.count) or nil
        if not definition or not count or count ~= math.floor(count) or count < 1 or count > CC_INVENTORY_CONFIG.MaxStack then
            return false, 'One or more items are invalid.'
        end
        addedWeight = addedWeight + ((tonumber(definition.weight) or CC_INVENTORY_CONFIG.DefaultItemWeight) * count)
    end
    if weight + addedWeight > CC_INVENTORY_CONFIG.MaxWeight then
        return false, 'Your inventory is too heavy.'
    end
    return true
end)
exports('GetInventory', function(src)
    if stopping then return nil, 'Inventory service is restarting.' end
    local character = characterFor(src)
    if not character then return nil, 'An active character is required.' end
    local rows, err = getRows(character)
    if not rows then return nil, err end
    return publicInventory(rows)
end)

exports.cc_lib:RegisterServerCallback('cc_inventory:getInventory', function(src)
    if stopping then return { ok = false, error = 'Inventory service is restarting.' } end
    if not allowAction(src, 'fetch', 500) then return { ok = false, error = 'Please wait before refreshing.' } end
    local character = characterFor(src)
    if not character then return { ok = false, error = 'Load a character before opening your inventory.' } end
    local rows, err = getRows(character)
    if not rows then return { ok = false, error = err or 'Inventory could not be loaded.' } end
    return { ok = true, inventory = publicInventory(rows) }
end)

exports.cc_lib:RegisterServerCallback('cc_inventory:useItem', function(src, itemName, requestedVehicleNetId)
    if stopping then return { ok = false, error = 'Inventory service is restarting.' } end
    if not allowAction(src, 'use', 500) then return { ok = false, error = 'Please wait before using another item.' } end
    local character = characterFor(src)
    local definition = getDefinition(itemName)
    if not character or not definition then return { ok = false, error = 'That item is not available.' } end

    local vehicleNetId
    if definition.type == 'repair' or definition.type == 'clean' then
        vehicleNetId = tonumber(requestedVehicleNetId)
        if not vehicleNetId or vehicleNetId % 1 ~= 0 or vehicleNetId < 1 then
            return { ok = false, error = 'Move closer to a vehicle first.' }
        end
        local vehicle = NetworkGetEntityFromNetworkId(vehicleNetId)
        local ped = GetPlayerPed(src)
        if vehicle == 0 or not DoesEntityExist(vehicle) or GetEntityType(vehicle) ~= 2
            or ped == 0 or not DoesEntityExist(ped)
            or #(GetEntityCoords(ped) - GetEntityCoords(vehicle)) > 4.5 then
            return { ok = false, error = 'That vehicle is too far away.' }
        end
    elseif definition.type ~= 'consumable' and definition.type ~= 'weapon' then
        return { ok = false, error = 'This item cannot be used.' }
    end

    local row, err = dbSingle([[SELECT `count` FROM `cc_inventory_items`
        WHERE `character_id` = ? AND `license` = ? AND `item_name` = ?
        LIMIT 1]], { character.id, character.license, itemName })
    if err or type(row) ~= 'table' or (tonumber(row.count) or 0) < 1 then
        return { ok = false, error = 'You do not have that item.' }
    end

    if definition.type == 'consumable' or definition.type == 'repair' or definition.type == 'clean' then
        local removed, removeError = removeItem(src, itemName, 1)
        if not removed then return { ok = false, error = removeError or 'Could not use that item.' } end
    end

    TriggerClientEvent('cc_inventory:client:useAuthorized', src, {
        type = definition.type,
        weapon = definition.weapon,
        ammo = definition.ammo,
        heal = definition.heal,
        armour = definition.armour,
        label = definition.label
    }, vehicleNetId)
    return { ok = true }
end)

exports.cc_lib:RegisterServerCallback('cc_inventory:setQuickSlot', function(src, itemName, slot)
    if stopping then return { ok = false, error = 'Inventory service is restarting.' } end
    if not allowAction(src, 'quickslot', 250) then return { ok = false, error = 'Please wait.' } end
    local character = characterFor(src)
    slot = tonumber(slot)
    if not character or not getDefinition(itemName) or not slot or slot % 1 ~= 0 or slot < 1 or slot > CC_INVENTORY_CONFIG.QuickSlots then
        return { ok = false, error = 'Invalid quick slot.' }
    end

    local row = dbSingle([[SELECT `count` FROM `cc_inventory_items`
        WHERE `character_id` = ? AND `license` = ? AND `item_name` = ?
        LIMIT 1]], { character.id, character.license, itemName })
    if type(row) ~= 'table' or (tonumber(row.count) or 0) < 1 then
        return { ok = false, error = 'You do not have that item.' }
    end

    local _, clearError = dbUpdate([[UPDATE `cc_inventory_items`
        SET `quick_slot` = NULL
        WHERE `character_id` = ? AND `license` = ? AND `quick_slot` = ?]],
        { character.id, character.license, slot })
    if clearError then return { ok = false, error = 'Could not update quick slots.' } end

    local _, setError = dbUpdate([[UPDATE `cc_inventory_items`
        SET `quick_slot` = ?
        WHERE `character_id` = ? AND `license` = ? AND `item_name` = ?]],
        { slot, character.id, character.license, itemName })
    if setError then return { ok = false, error = 'Could not update quick slots.' } end

    syncInventory(src)
    return { ok = true }
end)

RegisterCommand(CC_INVENTORY_CONFIG.OpenCommand, function(src)
    if stopping or src <= 0 then return end
    TriggerClientEvent('cc_inventory:client:open', src)
end, false)

RegisterNetEvent('cc_inventory:server:requestSync', function()
    local src = source
    if stopping or not validPlayer(src) or not allowAction(src, 'sync', 1000) then return end
    syncInventory(src)
end)

AddEventHandler('playerDropped', function()
    cooldowns[source] = nil
end)

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    stopping = false
    CreateThread(function()
        for _ = 1, 120 do
            if stopping then return end
            if ensureSchema() then
                TriggerEvent('cc_inventory:server:registryReady')
                return
            end
            Wait(250)
        end
        log('database bridge was not ready after 30 seconds; inventory callbacks will retry schema setup when used')
    end)
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    stopping = true
    cooldowns = {}
end)
