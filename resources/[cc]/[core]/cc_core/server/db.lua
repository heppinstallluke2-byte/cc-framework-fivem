CC_DB = CC_DB or {}

local schemaReady = false

local function log(message)
    print(('[cc_core:db] %s'):format(tostring(message)))
end

local function isDbReady()
    if type(MySQL) ~= 'table' then return false end
    local dbResource = (type(CC_CORE_CONFIG) == 'table' and type(CC_CORE_CONFIG.DatabaseResource) == 'string' and #CC_CORE_CONFIG.DatabaseResource > 0)
        and CC_CORE_CONFIG.DatabaseResource
        or 'oxmysql'

    return GetResourceState(dbResource) == 'started'
        and type(MySQL.query) == 'table'
        and type(MySQL.query.await) == 'function'
        and type(MySQL.single) == 'table'
        and type(MySQL.single.await) == 'function'
        and type(MySQL.insert) == 'table'
        and type(MySQL.insert.await) == 'function'
        and type(MySQL.update) == 'table'
        and type(MySQL.update.await) == 'function'
        and type(MySQL.ready) == 'table'
        and type(MySQL.ready.await) == 'function'
end

local function awaitDatabaseConnection()
    if not isDbReady() then return false, 'database bridge is not ready' end
    local ok, err = pcall(function()
        MySQL.ready.await()
    end)
    if not ok then
        return false, tostring(err)
    end
    return true
end

local function sanitizeMoney(value, fallback)
    if exports.cc_lib:IsNumber(value) and value >= 0 then
        return math.floor((value * 100) + 0.5) / 100
    end
    return fallback
end

function CC_DB.EnsureSchema()
    if schemaReady then return true end
    local ready, readyError = awaitDatabaseConnection()
    if not ready then
        log(('Database bridge not ready yet; skipping schema initialization: %s'):format(tostring(readyError)))
        return false
    end

    local ok, err = pcall(function()
        MySQL.query.await([[
            CREATE TABLE IF NOT EXISTS `cc_players` (
                `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
                `license` VARCHAR(96) NOT NULL,
                `name` VARCHAR(64) NOT NULL DEFAULT 'Unknown',
                `cash` DECIMAL(12, 2) NOT NULL DEFAULT 100.00,
                `bank` DECIMAL(12, 2) NOT NULL DEFAULT 500.00,
                `player_group` VARCHAR(32) NOT NULL DEFAULT 'user',
                `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
                `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                UNIQUE KEY `uq_cc_players_license` (`license`),
                KEY `idx_cc_players_group` (`player_group`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        ]], {})
        MySQL.query.await([[
            CREATE TABLE IF NOT EXISTS `cc_admin_warnings` (
                `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
                `license` VARCHAR(96) NOT NULL,
                `player_name` VARCHAR(64) NOT NULL,
                `reason` VARCHAR(255) NOT NULL,
                `staff_license` VARCHAR(96) NOT NULL,
                `staff_name` VARCHAR(64) NOT NULL,
                `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                KEY `idx_cc_admin_warnings_license` (`license`),
                KEY `idx_cc_admin_warnings_created` (`created_at`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        ]], {})
        MySQL.query.await([[
            CREATE TABLE IF NOT EXISTS `cc_admin_bans` (
                `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
                `license` VARCHAR(96) NOT NULL,
                `player_name` VARCHAR(64) NOT NULL,
                `reason` VARCHAR(255) NOT NULL,
                `staff_license` VARCHAR(96) NOT NULL,
                `staff_name` VARCHAR(64) NOT NULL,
                `active` TINYINT(1) NOT NULL DEFAULT 1,
                `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
                `expires_at` DATETIME NULL DEFAULT NULL,
                PRIMARY KEY (`id`),
                KEY `idx_cc_admin_bans_license_active` (`license`, `active`),
                KEY `idx_cc_admin_bans_expires` (`expires_at`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        ]], {})
        MySQL.query.await([[
            CREATE TABLE IF NOT EXISTS `cc_admin_reports` (
                `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
                `reporter_license` VARCHAR(96) NOT NULL,
                `reporter_name` VARCHAR(64) NOT NULL,
                `message` VARCHAR(500) NOT NULL,
                `status` VARCHAR(16) NOT NULL DEFAULT 'open',
                `assigned_license` VARCHAR(96) NULL DEFAULT NULL,
                `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
                `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                KEY `idx_cc_admin_reports_status_created` (`status`, `created_at`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        ]], {})
        MySQL.query.await([[
            CREATE TABLE IF NOT EXISTS `cc_admin_audit_logs` (
                `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
                `staff_license` VARCHAR(96) NOT NULL,
                `staff_name` VARCHAR(64) NOT NULL,
                `action` VARCHAR(64) NOT NULL,
                `details` VARCHAR(500) NOT NULL DEFAULT '',
                `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                KEY `idx_cc_admin_audit_created` (`created_at`),
                KEY `idx_cc_admin_audit_staff` (`staff_license`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        ]], {})
    end)

    if not ok then
        log(('Failed to ensure cc_players schema: %s'):format(tostring(err)))
        return false
    end

    schemaReady = true
    return true
end

function CC_DB.IsReady()
    return schemaReady == true and isDbReady()
end

function CC_DB.LoadPlayerByLicense(license)
    if type(license) ~= 'string' or #license == 0 then return nil end
    if not CC_DB.EnsureSchema() then return nil end

    local ok, rows = pcall(function()
        return MySQL.query.await(
            'SELECT `license`, `name`, `cash`, `bank`, `player_group` FROM `cc_players` WHERE `license` = ? LIMIT 1',
            { license }
        )
    end)

    if not ok then
        log(('Failed to query player by license %s: %s'):format(license, tostring(rows)))
        return nil
    end

    if type(rows) == 'table' and rows[1] then
        return rows[1]
    end
    return nil
end

function CC_DB.GetActiveBan(license)
    if type(license) ~= 'string' or #license == 0 or not CC_DB.EnsureSchema() then return nil end
    local row, err = CC_DB.DbSingle([[
        SELECT `id`, `reason`, `expires_at`
        FROM `cc_admin_bans`
        WHERE `license` = ? AND `active` = 1
          AND (`expires_at` IS NULL OR `expires_at` > CURRENT_TIMESTAMP)
        ORDER BY `id` DESC LIMIT 1
    ]], { license })
    if err then return nil, err end
    return row
end

function CC_DB.SavePlayerData(player)
    if type(player) ~= 'table' or type(player.license) ~= 'string' or #player.license == 0 then
        return false
    end
    if not CC_DB.EnsureSchema() then return false end

    local defaultCash = (type(CC_CORE_CONFIG) == 'table' and CC_CORE_CONFIG.StartingCash) or 100.0
    local defaultBank = (type(CC_CORE_CONFIG) == 'table' and CC_CORE_CONFIG.StartingBank) or 500.0
    local defaultGroup = (type(CC_CORE_CONFIG) == 'table' and CC_CORE_CONFIG.DefaultGroup) or 'user'

    local name = exports.cc_lib:SanitizeInput(player.name or 'Unknown', 64) or 'Unknown'
    local cash = sanitizeMoney(player.cash, defaultCash)
    local bank = sanitizeMoney(player.bank, defaultBank)
    local group = type(player.player_group) == 'string' and player.player_group
        or (type(player.group) == 'string' and player.group or defaultGroup)

    local ok, err = pcall(function()
        MySQL.insert.await([[
            INSERT INTO `cc_players` (`license`, `name`, `cash`, `bank`, `player_group`)
            VALUES (?, ?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE
                `name` = VALUES(`name`),
                `cash` = VALUES(`cash`),
                `bank` = VALUES(`bank`),
                `player_group` = VALUES(`player_group`),
                `updated_at` = CURRENT_TIMESTAMP
        ]], { player.license, name, cash, bank, group })
    end)

    if not ok then
        log(('Failed to save player %s: %s'):format(player.license, tostring(err)))
        return false
    end

    return true
end

local function runDatabaseOperation(operation, sql, params, fallback, execute)
    params = params or {}
    if type(sql) ~= 'string' or #sql == 0 or type(params) ~= 'table' then
        return fallback, 'invalid SQL or parameter list'
    end
    local ready, readyError = awaitDatabaseConnection()
    if not ready then
        return fallback, readyError
    end

    local summary = sql:gsub('%s+', ' '):sub(1, 120)
    local startedAt = GetGameTimer()
    local ok, result = pcall(execute)
    local elapsedMs = GetGameTimer() - startedAt
    if elapsedMs >= 150 then
        log(('Slow %s (%d ms): %s'):format(operation, elapsedMs, summary))
    end
    if not ok then
        log(('Failed %s (%d ms): %s; %s'):format(operation, elapsedMs, summary, tostring(result)))
        return fallback, tostring(result)
    end
    return result, nil
end

function CC_DB.DbQuery(sql, params)
    return runDatabaseOperation('query', sql, params, {}, function()
        return MySQL.query.await(sql, params or {})
    end)
end

function CC_DB.DbSingle(sql, params)
    return runDatabaseOperation('single', sql, params, nil, function()
        return MySQL.single.await(sql, params or {})
    end)
end

function CC_DB.DbScalar(sql, params)
    return runDatabaseOperation('scalar', sql, params, nil, function()
        return MySQL.scalar.await(sql, params or {})
    end)
end

function CC_DB.DbInsert(sql, params)
    return runDatabaseOperation('insert', sql, params, 0, function()
        return MySQL.insert.await(sql, params or {})
    end)
end

function CC_DB.DbUpdate(sql, params)
    return runDatabaseOperation('update', sql, params, 0, function()
        return MySQL.update.await(sql, params or {})
    end)
end

exports('DbQuery', CC_DB.DbQuery)
exports('DbSingle', CC_DB.DbSingle)
exports('DbScalar', CC_DB.DbScalar)
exports('DbInsert', CC_DB.DbInsert)
exports('DbUpdate', CC_DB.DbUpdate)
exports('IsDatabaseReady', CC_DB.IsReady)
