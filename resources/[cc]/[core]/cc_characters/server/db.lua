CC_CHARACTERS_DB = {}

local schemaReady = false
local function log(message)
    print(('[cc_characters] %s'):format(tostring(message)))
end

local function callCoreDatabase(method, sql, params)
    params = params or {}
    local ok, result, err = pcall(function()
        if method == 'query' then return exports.cc_core:DbQuery(sql, params) end
        if method == 'single' then return exports.cc_core:DbSingle(sql, params) end
        if method == 'insert' then return exports.cc_core:DbInsert(sql, params) end
        if method == 'update' then return exports.cc_core:DbUpdate(sql, params) end
        error('unsupported core database operation')
    end)
    if not ok then
        log(('cc_core database %s export failed: %s'):format(method, tostring(result)))
        return nil, tostring(result)
    end
    if err ~= nil then
        log(('cc_core database %s failed: %s'):format(method, tostring(err)))
        return nil, tostring(err)
    end
    return result, nil
end

function CC_CHARACTERS_DB.EnsureSchema()
    if schemaReady then return true end
    local _, err = callCoreDatabase('query', [[
        CREATE TABLE IF NOT EXISTS `cc_characters` (
            `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
            `license` VARCHAR(96) NOT NULL,
            `slot` TINYINT UNSIGNED NOT NULL,
            `first_name` VARCHAR(30) NOT NULL,
            `last_name` VARCHAR(30) NOT NULL,
            `date_of_birth` DATE NOT NULL,
            `sex` VARCHAR(16) NOT NULL,
            `nationality` VARCHAR(50) NOT NULL DEFAULT 'British',
            `cash` DECIMAL(12,2) NOT NULL DEFAULT 100.00,
            `bank` DECIMAL(12,2) NOT NULL DEFAULT 500.00,
            `last_x` DECIMAL(10,5) NULL DEFAULT NULL,
            `last_y` DECIMAL(10,5) NULL DEFAULT NULL,
            `last_z` DECIMAL(10,5) NULL DEFAULT NULL,
            `last_heading` DECIMAL(7,3) NULL DEFAULT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            UNIQUE KEY `uq_cc_characters_license_slot` (`license`, `slot`),
            KEY `idx_cc_characters_license` (`license`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]], {})

    if err then
        log(('table initialization failed: %s'):format(err))
        return false, err
    end
    schemaReady = true
    log('cc_characters schema ready')
    return true
end

function CC_CHARACTERS_DB.GetCharactersByLicense(license)
    if type(license) ~= 'string' or #license < 8 or #license > 96 then return {}, 'invalid license' end
    local ready, schemaError = CC_CHARACTERS_DB.EnsureSchema()
    if not ready then return {}, schemaError end
    local rows, err = callCoreDatabase('query', [[
        SELECT `id`, `slot`, `first_name`, `last_name`, `date_of_birth`, `sex`, `nationality`, `cash`, `bank`,
               `last_x`, `last_y`, `last_z`, `last_heading`, `created_at`, `updated_at`
        FROM `cc_characters` WHERE `license` = ? ORDER BY `slot` ASC
    ]], { license })
    if type(rows) ~= 'table' then return {}, err or 'query returned an invalid result' end
    return rows, nil
end

function CC_CHARACTERS_DB.GetCharacterById(id, license)
    if type(id) ~= 'number' or id < 1 or id % 1 ~= 0 or type(license) ~= 'string' then return nil, 'invalid character lookup' end
    local ready, schemaError = CC_CHARACTERS_DB.EnsureSchema()
    if not ready then return nil, schemaError end
    return callCoreDatabase('single', [[
        SELECT `id`, `license`, `slot`, `first_name`, `last_name`, `date_of_birth`, `sex`, `nationality`, `cash`, `bank`,
               `last_x`, `last_y`, `last_z`, `last_heading`, `created_at`, `updated_at`
        FROM `cc_characters` WHERE `id` = ? AND `license` = ? LIMIT 1
    ]], { id, license })
end

function CC_CHARACTERS_DB.CreateCharacter(license, slot, payload, airportSpawn)
    if type(license) ~= 'string' or type(slot) ~= 'number' or type(payload) ~= 'table' or type(airportSpawn) ~= 'vector4' then
        return nil, 'invalid character insert data'
    end
    local ready, schemaError = CC_CHARACTERS_DB.EnsureSchema()
    if not ready then return nil, schemaError end

    local insertId, err = callCoreDatabase('insert', [[
        INSERT INTO `cc_characters`
            (`license`, `slot`, `first_name`, `last_name`, `date_of_birth`, `sex`, `nationality`, `cash`, `bank`,
             `last_x`, `last_y`, `last_z`, `last_heading`)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ]], {
        license, slot, payload.first_name, payload.last_name, payload.date_of_birth, payload.sex,
        payload.nationality, payload.cash, payload.bank,
        airportSpawn.x, airportSpawn.y, airportSpawn.z, airportSpawn.w
    })
    if err or type(insertId) ~= 'number' or insertId < 1 then return nil, err or 'insert did not return a character id' end
    return CC_CHARACTERS_DB.GetCharacterById(insertId, license)
end

function CC_CHARACTERS_DB.DeleteCharacter(id, license)
    if type(id) ~= 'number' or id < 1 or id % 1 ~= 0 or type(license) ~= 'string' then return false, 'invalid character delete data' end
    local ready, schemaError = CC_CHARACTERS_DB.EnsureSchema()
    if not ready then return false, schemaError end
    local _, err = callCoreDatabase('query', 'DELETE FROM `cc_characters` WHERE `id` = ? AND `license` = ?', { id, license })
    if err then return false, err end
    return true
end

function CC_CHARACTERS_DB.UpdateCharacterPosition(id, license, coords)
    if type(id) ~= 'number' or id < 1 or id % 1 ~= 0 or type(license) ~= 'string' or type(coords) ~= 'table' then
        return false, 'invalid position update data'
    end
    local ready, schemaError = CC_CHARACTERS_DB.EnsureSchema()
    if not ready then return false, schemaError end
    local _, err = callCoreDatabase('update', [[
        UPDATE `cc_characters`
        SET `last_x` = ?, `last_y` = ?, `last_z` = ?, `last_heading` = ?, `updated_at` = CURRENT_TIMESTAMP
        WHERE `id` = ? AND `license` = ?
    ]], { coords.x, coords.y, coords.z, coords.heading, id, license })
    if err then return false, err end
    return true
end

function CC_CHARACTERS_DB.UpdateCharacterMoney(id, license, cash, bank)
    if type(id) ~= 'number' or id < 1 or id % 1 ~= 0 or type(license) ~= 'string' then
        return false, 'invalid character money update data'
    end
    local function validAmount(value)
        return type(value) == 'number' and value == value and value >= 0 and value <= 1000000000
            and value ~= math.huge and value ~= -math.huge
    end
    if not validAmount(cash) or not validAmount(bank) then return false, 'invalid character balance' end
    local ready, schemaError = CC_CHARACTERS_DB.EnsureSchema()
    if not ready then return false, schemaError end
    local _, err = callCoreDatabase('update', [[
        UPDATE `cc_characters`
        SET `cash` = ?, `bank` = ?, `updated_at` = CURRENT_TIMESTAMP
        WHERE `id` = ? AND `license` = ?
    ]], { cash, bank, id, license })
    if err then return false, err end
    return true
end
