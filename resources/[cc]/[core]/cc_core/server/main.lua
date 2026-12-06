local players = {}
local pendingSessions = {}
local sessionGeneration = {}
local stopping = false

local function log(message)
    print(('[cc_core] %s'):format(tostring(message)))
end

local function isValidPlayerId(playerId)
    return type(playerId) == 'number' and playerId > 0 and playerId % 1 == 0 and GetPlayerName(playerId) ~= nil
end

local function isValidMoneyAmount(amount)
    return exports.cc_lib:IsNumber(amount) and amount >= 0 and amount <= CC_CORE_CONFIG.MaxAccountBalance
end

local function normalizeMoney(amount, fallback)
    if exports.cc_lib:IsNumber(amount) and amount >= 0 and amount <= CC_CORE_CONFIG.MaxAccountBalance then
        return math.floor((amount * 100) + 0.5) / 100
    end
    return fallback
end

local function getPrimaryLicense(playerId)
    if type(GetPlayerIdentifierByType) == 'function' then
        local okLicense, license = pcall(GetPlayerIdentifierByType, playerId, 'license')
        if okLicense and type(license) == 'string' and license:sub(1, 8) == 'license:' then
            return license
        end

        local okLicense2, license2 = pcall(GetPlayerIdentifierByType, playerId, 'license2')
        if okLicense2 and type(license2) == 'string' and license2:sub(1, 9) == 'license2:' then
            return license2
        end
    end

    local fallback
    local ok, identifiers = pcall(GetPlayerIdentifiers, playerId)
    if not ok or type(identifiers) ~= 'table' then return nil end
    for _, identifier in pairs(identifiers) do
        if type(identifier) == 'string' and identifier:sub(1, 8) == 'license:' then
            return identifier
        elseif type(identifier) == 'string' and identifier:sub(1, 9) == 'license2:' then
            fallback = fallback or identifier
        end
    end
    -- Keep the identifier's prefix in MariaDB so cc_core and cc_characters share the same key format.
    return fallback
end

local function getSafeIdentifierDiagnostics(playerId)
    local foundLicense = false
    local foundLicense2 = false
    local identifierCount = 0
    local ok, identifiers = pcall(GetPlayerIdentifiers, playerId)
    if ok and type(identifiers) == 'table' then
        for _, identifier in pairs(identifiers) do
            if type(identifier) == 'string' then
                identifierCount = identifierCount + 1
                foundLicense = foundLicense or identifier:sub(1, 8) == 'license:'
                foundLicense2 = foundLicense2 or identifier:sub(1, 9) == 'license2:'
            end
        end
    end
    if not foundLicense and type(GetPlayerIdentifierByType) == 'function' then
        local nativeOk, identifier = pcall(GetPlayerIdentifierByType, playerId, 'license')
        foundLicense = nativeOk and type(identifier) == 'string' and identifier:sub(1, 8) == 'license:' or false
    end
    if not foundLicense2 and type(GetPlayerIdentifierByType) == 'function' then
        local nativeOk, identifier = pcall(GetPlayerIdentifierByType, playerId, 'license2')
        foundLicense2 = nativeOk and type(identifier) == 'string' and identifier:sub(1, 9) == 'license2:' or false
    end
    return ('license=%s, license2=%s, identifierCount=%d'):format(
        tostring(foundLicense), tostring(foundLicense2), identifierCount
    )
end

local function buildPlayerSnapshot(player)
    return {
        source = player.source,
        license = player.license,
        loaded = true,
        name = player.name,
        cash = player.cash,
        bank = player.bank,
        group = player.group
    }
end

local function syncPlayerState(playerId)
    local player = players[playerId]
    if not player or not isValidPlayerId(playerId) then return false end

    local snapshot = buildPlayerSnapshot(player)
    Player(playerId).state:set('ccCorePlayerData', snapshot, true)
    TriggerClientEvent('cc_core:client:syncPlayerData', playerId, snapshot)
    return true
end

local function savePlayerRecord(player)
    if type(player) ~= 'table' or type(CC_DB) ~= 'table' or type(CC_DB.SavePlayerData) ~= 'function' then
        return false
    end
    return CC_DB.SavePlayerData({
        license = player.license,
        name = player.name,
        cash = player.cash,
        bank = player.bank,
        player_group = player.group
    })
end

local function initializePlayer(playerId, license)
    if not isValidPlayerId(playerId) then return nil end
    if players[playerId] then return players[playerId] end

    if type(license) ~= 'string' or (license:sub(1, 8) ~= 'license:' and license:sub(1, 9) ~= 'license2:') then return nil end
    if type(CC_DB) ~= 'table' or type(CC_DB.EnsureSchema) ~= 'function' or CC_DB.EnsureSchema() ~= true then return nil end
    if type(CC_DB.IsReady) ~= 'function' or CC_DB.IsReady() ~= true then return nil end

    local safeName = exports.cc_lib:SanitizeInput(GetPlayerName(playerId) or 'Unknown', 64) or 'Unknown'
    local persisted = (type(CC_DB) == 'table' and type(CC_DB.LoadPlayerByLicense) == 'function')
        and CC_DB.LoadPlayerByLicense(license)
        or nil

    local cash = CC_CORE_CONFIG.StartingCash
    local bank = CC_CORE_CONFIG.StartingBank
    local group = CC_CORE_CONFIG.DefaultGroup

    if type(persisted) == 'table' then
        cash = normalizeMoney(tonumber(persisted.cash), CC_CORE_CONFIG.StartingCash)
        bank = normalizeMoney(tonumber(persisted.bank), CC_CORE_CONFIG.StartingBank)
        if CC_CORE.IsValidGroup(persisted.player_group) then
            group = persisted.player_group
        end
    end

    local player = {
        source = playerId,
        license = license,
        name = safeName,
        cash = cash,
        bank = bank,
        group = group
    }

    players[playerId] = player
    savePlayerRecord(player)
    syncPlayerState(playerId)
    return player
end

local function queuePlayerInitialization(playerId)
    if not isValidPlayerId(playerId) or players[playerId] or pendingSessions[playerId] then return false end

    local generation = (sessionGeneration[playerId] or 0) + 1
    sessionGeneration[playerId] = generation
    pendingSessions[playerId] = generation

    CreateThread(function()
        local function isCurrentSession()
            return not stopping and sessionGeneration[playerId] == generation and isValidPlayerId(playerId)
        end

        local license
        for attempt = 1, 20 do
            if not isCurrentSession() then
                if pendingSessions[playerId] == generation then pendingSessions[playerId] = nil end
                return
            end

            license = getPrimaryLicense(playerId)
            if license then break end
            if attempt < 20 then Wait(250) end
        end

        if not license then
            if pendingSessions[playerId] == generation then pendingSessions[playerId] = nil end
            if isCurrentSession() then
                log(('Rejected session setup for source %d: no license: or license2: identifier after 5 seconds (%s)'):format(
                    playerId, getSafeIdentifierDiagnostics(playerId)
                ))
                DropPlayer(playerId, 'Capital Creed could not verify your Rockstar license. Please reconnect.')
            end
            return
        end

        local banChecked = false
        for attempt = 1, 120 do
            if not isCurrentSession() then
                if pendingSessions[playerId] == generation then pendingSessions[playerId] = nil end
                return
            end

            local readyCallOk, databaseReady = pcall(function() return CC_DB.IsReady() end)
            if readyCallOk and databaseReady == true then
                if not banChecked then
                    local banCallOk, banRecord, banError = pcall(function() return CC_DB.GetActiveBan(license) end)
                    if banCallOk and not banError then
                        banChecked = true
                        if type(banRecord) == 'table' then
                            if pendingSessions[playerId] == generation then pendingSessions[playerId] = nil end
                            log(('Denied banned license on join for source %d (ban_id=%s)'):format(playerId, tostring(banRecord.id)))
                            DropPlayer(playerId, ('Capital Creed ban: %s'):format(tostring(banRecord.reason or 'Access denied.')))
                            return
                        end
                    end
                end
                if banChecked then
                local initCallOk, player = pcall(initializePlayer, playerId, license)
                if initCallOk and player then
                    if pendingSessions[playerId] == generation then pendingSessions[playerId] = nil end
                    return
                end
                end
            end

            if attempt == 20 then
                log(('Session for source %d has a valid identifier and is waiting for the database bridge'):format(playerId))
            end
            Wait(250)
        end

        if pendingSessions[playerId] == generation then pendingSessions[playerId] = nil end
        if isCurrentSession() then
            log(('Rejected session setup for source %d: database bridge did not become ready within 30 seconds'):format(playerId))
            DropPlayer(playerId, 'Capital Creed database is temporarily unavailable. Please reconnect shortly.')
        end
    end)

    return true
end

function CC_CORE.SavePlayer(playerId)
    if not isValidPlayerId(playerId) then return false, 'invalid player' end
    local player = players[playerId]
    if not player then return false, 'player not loaded' end
    if not savePlayerRecord(player) then return false, 'database save failed' end
    return true
end

function CC_CORE.GetPlayer(playerId)
    if not isValidPlayerId(playerId) then return nil end
    local player = players[playerId]
    if not player then return nil end
    return buildPlayerSnapshot(player)
end

function CC_CORE.GetGroup(playerId)
    local player = isValidPlayerId(playerId) and players[playerId] or nil
    return player and player.group or nil
end

function CC_CORE.HasPermission(playerId, requiredGroup)
    local player = isValidPlayerId(playerId) and players[playerId] or nil
    if not player then return false end
    return CC_CORE.HasGroupPermission(player.group, requiredGroup)
end

function CC_CORE.SetGroup(targetPlayerId, group)
    if not isValidPlayerId(targetPlayerId) then return false, 'invalid target player' end
    if not CC_CORE.IsValidGroup(group) then return false, 'invalid permission group' end

    local target = players[targetPlayerId]
    if not target then return false, 'target player not loaded' end

    target.group = group
    savePlayerRecord(target)
    syncPlayerState(targetPlayerId)
    exports.cc_lib:Notify(targetPlayerId, ('Your permission group is now %s.'):format(group), 'success')
    return true
end

function CC_CORE.AddWarning(actorId, targetId, reason)
    local actor = isValidPlayerId(actorId) and players[actorId] or nil
    local target = isValidPlayerId(targetId) and players[targetId] or nil
    if not actor or not target then return false, 'staff or target session is not loaded' end
    if not CC_CORE.HasPermission(actorId, 'moderator') then return false, 'permission denied' end
    if type(reason) ~= 'string' then return false, 'invalid warning reason' end
    reason = exports.cc_lib:SanitizeInput(reason, 255)
    if type(reason) ~= 'string' or reason:gsub('%s+', '') == '' then return false, 'warning reason is required' end
    local _, err = CC_DB.DbInsert([[
        INSERT INTO `cc_admin_warnings` (`license`, `player_name`, `reason`, `staff_license`, `staff_name`)
        VALUES (?, ?, ?, ?, ?)
    ]], { target.license, target.name, reason, actor.license, actor.name })
    if err then return false, 'database write failed' end
    exports.cc_lib:Notify(targetId, ('Staff warning: %s'):format(reason), 'error')
    return true
end

function CC_CORE.BanPlayer(actorId, targetId, reason, durationHours)
    local actor = isValidPlayerId(actorId) and players[actorId] or nil
    local target = isValidPlayerId(targetId) and players[targetId] or nil
    if not actor or not target then return false, 'staff or target session is not loaded' end
    if not CC_CORE.HasPermission(actorId, 'admin') then return false, 'permission denied' end
    if type(reason) ~= 'string' then return false, 'invalid ban reason' end
    if type(durationHours) ~= 'number' or durationHours % 1 ~= 0 or durationHours < 0 or durationHours > 87600 then
        return false, 'invalid ban duration'
    end
    reason = exports.cc_lib:SanitizeInput(reason, 255)
    if type(reason) ~= 'string' or reason:gsub('%s+', '') == '' then return false, 'ban reason is required' end
    local sql, params
    if durationHours == 0 then
        sql = [[
            INSERT INTO `cc_admin_bans` (`license`, `player_name`, `reason`, `staff_license`, `staff_name`, `expires_at`)
            VALUES (?, ?, ?, ?, ?, NULL)
        ]]
        params = { target.license, target.name, reason, actor.license, actor.name }
    else
        sql = [[
            INSERT INTO `cc_admin_bans` (`license`, `player_name`, `reason`, `staff_license`, `staff_name`, `expires_at`)
            VALUES (?, ?, ?, ?, ?, TIMESTAMPADD(HOUR, ?, CURRENT_TIMESTAMP))
        ]]
        params = { target.license, target.name, reason, actor.license, actor.name, durationHours }
    end
    local _, err = CC_DB.DbInsert(sql, params)
    if err then return false, 'database write failed' end
    DropPlayer(targetId, ('Capital Creed ban: %s'):format(reason))
    return true
end

function CC_CORE.CreateReport(playerId, message)
    local player = isValidPlayerId(playerId) and players[playerId] or nil
    if not player then return false, 'player session is not loaded' end
    if type(message) ~= 'string' then return false, 'invalid report message' end
    message = exports.cc_lib:SanitizeInput(message, 500)
    if type(message) ~= 'string' or message:gsub('%s+', '') == '' then return false, 'report message is required' end
    local _, err = CC_DB.DbInsert([[
        INSERT INTO `cc_admin_reports` (`reporter_license`, `reporter_name`, `message`)
        VALUES (?, ?, ?)
    ]], { player.license, player.name, message })
    if err then return false, 'database write failed' end
    return true
end

function CC_CORE.GetOpenReports(playerId)
    if not isValidPlayerId(playerId) or not CC_CORE.HasPermission(playerId, 'moderator') then return nil, 'permission denied' end
    local rows, err = CC_DB.DbQuery([[
        SELECT `id`, `reporter_name`, `message`, `status`, `created_at`
        FROM `cc_admin_reports`
        WHERE `status` <> 'resolved'
        ORDER BY `created_at` ASC LIMIT 100
    ]], {})
    if err then return nil, 'database read failed' end
    return type(rows) == 'table' and rows or {}
end

function CC_CORE.SetReportStatus(playerId, reportId, status)
    local player = isValidPlayerId(playerId) and players[playerId] or nil
    if not player or not CC_CORE.HasPermission(playerId, 'moderator') then return false, 'permission denied' end
    if type(reportId) ~= 'number' or reportId % 1 ~= 0 or reportId < 1 then return false, 'invalid report id' end
    if status ~= 'claimed' and status ~= 'resolved' then return false, 'invalid report status' end
    local _, err = CC_DB.DbUpdate([[
        UPDATE `cc_admin_reports`
        SET `status` = ?, `assigned_license` = CASE WHEN ? = 'claimed' THEN ? ELSE NULL END,
            `updated_at` = CURRENT_TIMESTAMP
        WHERE `id` = ? AND `status` <> 'resolved'
    ]], { status, status, player.license, reportId })
    if err then return false, 'database update failed' end
    return true
end

function CC_CORE.RecordAdminAudit(playerId, action, details)
    local staff = isValidPlayerId(playerId) and players[playerId] or nil
    if not staff or not CC_CORE.HasPermission(playerId, 'moderator') then return false, 'permission denied' end
    if type(action) ~= 'string' or type(details) ~= 'string' then return false, 'invalid audit data' end
    action = exports.cc_lib:SanitizeInput(action, 64)
    details = exports.cc_lib:SanitizeInput(details, 500) or ''
    if type(action) ~= 'string' or action == '' then return false, 'invalid audit action' end
    local _, err = CC_DB.DbInsert([[
        INSERT INTO `cc_admin_audit_logs` (`staff_license`, `staff_name`, `action`, `details`)
        VALUES (?, ?, ?, ?)
    ]], { staff.license, staff.name, action, details })
    if err then return false, 'audit database write failed' end
    return true
end

function CC_CORE.GetAdminAudit(playerId)
    if not isValidPlayerId(playerId) or not CC_CORE.HasPermission(playerId, 'moderator') then return nil, 'permission denied' end
    local rows, err = CC_DB.DbQuery([[
        SELECT `staff_name` AS `actor`, `action`, `details`, DATE_FORMAT(`created_at`, '%H:%i:%s') AS `time`
        FROM `cc_admin_audit_logs`
        ORDER BY `id` DESC LIMIT 100
    ]], {})
    if err then return nil, 'audit database read failed' end
    return type(rows) == 'table' and rows or {}
end

function CC_CORE.GetMoney(playerId, account)
    if not isValidPlayerId(playerId) or not CC_CORE.IsValidAccount(account) then return nil end
    local player = players[playerId]
    return player and player[account] or nil
end

function CC_CORE.SetMoney(playerId, account, amount, reason)
    if not isValidPlayerId(playerId) then return false, 'invalid player' end
    if not CC_CORE.IsValidAccount(account) then return false, 'invalid account' end
    if not isValidMoneyAmount(amount) then return false, 'invalid amount' end

    local player = players[playerId]
    if not player then return false, 'player not loaded' end

    local normalized = math.floor((amount * 100) + 0.5) / 100
    player[account] = normalized
    savePlayerRecord(player)
    syncPlayerState(playerId)
    log(('Set %s for %s (%s) to %s (%s)'):format(
        account, player.name, player.license, CC_CORE.FormatMoney(normalized) or tostring(normalized), tostring(reason or 'unspecified')
    ))
    return true
end

function CC_CORE.AddMoney(playerId, account, amount, reason)
    if not isValidPlayerId(playerId) then return false, 'invalid player' end
    if not CC_CORE.IsValidAccount(account) then return false, 'invalid account' end
    if not exports.cc_lib:IsNumber(amount) or amount <= 0 then return false, 'amount must be greater than zero' end

    local player = players[playerId]
    if not player then return false, 'player not loaded' end

    local updated = player[account] + amount
    if updated > CC_CORE_CONFIG.MaxAccountBalance then return false, 'balance limit exceeded' end
    return CC_CORE.SetMoney(playerId, account, updated, reason)
end

function CC_CORE.RemoveMoney(playerId, account, amount, reason)
    if not isValidPlayerId(playerId) then return false, 'invalid player' end
    if not CC_CORE.IsValidAccount(account) then return false, 'invalid account' end
    if not exports.cc_lib:IsNumber(amount) or amount <= 0 then return false, 'amount must be greater than zero' end

    local player = players[playerId]
    if not player then return false, 'player not loaded' end
    if player[account] < amount then return false, 'insufficient funds' end

    return CC_CORE.SetMoney(playerId, account, player[account] - amount, reason)
end

AddEventHandler('playerJoining', function()
    local src = source
    queuePlayerInitialization(src)
end)

AddEventHandler('playerDropped', function()
    local src = source
    local player = players[src]
    if player then
        savePlayerRecord(player)
        players[src] = nil
    end
    pendingSessions[src] = nil
    sessionGeneration[src] = (sessionGeneration[src] or 0) + 1
end)

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    stopping = false
    CreateThread(function()
        for attempt = 1, 120 do
            if stopping then return end
            local ok, ready = pcall(function() return CC_DB.EnsureSchema() end)
            if ok and ready == true then
                for _, rawId in ipairs(GetPlayers()) do
                    local playerId = tonumber(rawId)
                    if playerId then queuePlayerInitialization(playerId) end
                end
                return
            end
            Wait(250)
        end
        log('Database schema initialization did not become ready within 30 seconds.')
    end)
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    stopping = true
    pendingSessions = {}
    for playerId in pairs(sessionGeneration) do
        sessionGeneration[playerId] = sessionGeneration[playerId] + 1
    end
    for playerId, player in pairs(players) do
        savePlayerRecord(player)
        if isValidPlayerId(playerId) then
            Player(playerId).state:set('ccCorePlayerData', nil, true)
        end
    end
    players = {}
end)

RegisterNetEvent('cc_core:server:requestSync', function()
    local src = source
    if not isValidPlayerId(src) then return end
    if not exports.cc_lib:CooldownCheck(src, 'cc_core_sync') then return end
    exports.cc_lib:CooldownAdd(src, 'cc_core_sync', 2)

    local player = players[src]
    if not player then queuePlayerInitialization(src) end
    if player then
        syncPlayerState(src)
    end
end)

RegisterNetEvent('cc_core:server:setGroup', function(targetPlayerId, group)
    local src = source
    if not isValidPlayerId(src) then return end
    if not CC_CORE.HasPermission(src, CC_CORE_CONFIG.AdminSetGroupMin) then
        exports.cc_lib:Notify(src, 'You do not have permission to change player groups.', 'error')
        return
    end

    local ok, err = CC_CORE.SetGroup(targetPlayerId, group)
    if ok then
        exports.cc_lib:Notify(src, ('Updated player %d group to %s.'):format(targetPlayerId, group), 'success')
    else
        exports.cc_lib:Notify(src, ('Could not update group: %s.'):format(err or 'unknown error'), 'error')
    end
end)

exports.cc_lib:RegisterServerCallback('cc_core:getPlayerData', function(src)
    local player = players[src]
    if not player then queuePlayerInitialization(src) end
    if not player then return nil end
    return buildPlayerSnapshot(player)
end)

function CC_CORE.IsDatabaseReady()
    return type(CC_DB) == 'table' and type(CC_DB.IsReady) == 'function' and CC_DB.IsReady() == true
end
RegisterCommand('setgroup', function(source, args)
    if source ~= 0 then return end
    local targetId = tonumber(args[1])
    local group = tostring(args[2] or '')
    if not targetId or group == '' then
        print('[cc_core] Usage: setgroup <playerId> <group>')
        return
    end
    local ok, err = CC_CORE.SetGroup(targetId, group)
    if ok then
        print(('[cc_core] Updated player %d group to %s.'):format(targetId, group))
    else
        print(('[cc_core] Failed to update group: %s'):format(tostring(err)))
    end
end, true)

exports('SavePlayer', CC_CORE.SavePlayer)
exports('GetPlayer', CC_CORE.GetPlayer)
exports('GetGroup', CC_CORE.GetGroup)
exports('HasPermission', CC_CORE.HasPermission)
exports('SetGroup', CC_CORE.SetGroup)
exports('GetMoney', CC_CORE.GetMoney)
exports('SetMoney', CC_CORE.SetMoney)
exports('AddMoney', CC_CORE.AddMoney)
exports('RemoveMoney', CC_CORE.RemoveMoney)
exports('FormatMoney', CC_CORE.FormatMoney)
exports('IsDatabaseReady', CC_CORE.IsDatabaseReady)
exports('AddWarning', CC_CORE.AddWarning)
exports('BanPlayer', CC_CORE.BanPlayer)
exports('CreateReport', CC_CORE.CreateReport)
exports('GetOpenReports', CC_CORE.GetOpenReports)
exports('SetReportStatus', CC_CORE.SetReportStatus)
exports('RecordAdminAudit', CC_CORE.RecordAdminAudit)
exports('GetAdminAudit', CC_CORE.GetAdminAudit)

RegisterCommand('report', function(source, args)
    if source <= 0 then return end
    local message = table.concat(args or {}, ' ')
    if not exports.cc_lib:CooldownCheck(source, 'cc_core_report') then
        exports.cc_lib:Notify(source, 'Please wait before submitting another report.', 'error')
        return
    end
    exports.cc_lib:CooldownAdd(source, 'cc_core_report', 30)
    local ok, err = CC_CORE.CreateReport(source, message)
    exports.cc_lib:Notify(source, ok and 'Your report has been sent to staff.' or ('Report failed: %s'):format(tostring(err)), ok and 'success' or 'error')
end, false)
