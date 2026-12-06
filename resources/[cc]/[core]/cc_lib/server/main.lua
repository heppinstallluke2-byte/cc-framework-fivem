local serverCallbacks = {}
local pendingClientCallbacks = {}
local callbackSequence = 0
local lastRequestAt = {}
local cooldowns = {}
local minimumCallbackIntervalMs = 50

local function log(message)
    print(('[cc_lib] %s'):format(tostring(message)))
end

local function invoke(callback, ...)
    return callback(...)
end

local function isValidPlayerId(playerId)
    return type(playerId) == 'number' and playerId > 0 and playerId % 1 == 0 and GetPlayerName(playerId) ~= nil
end

function CC_LIB.RegisterServerCallback(name, callback)
    if not CC_LIB.IsValidCallbackName(name) then return false, 'invalid callback name' end
    if not CC_LIB.IsCallable(callback) then return false, 'callback must be callable' end
    if serverCallbacks[name] then return false, 'callback already registered' end
    serverCallbacks[name] = callback
    return true
end

function CC_LIB.TriggerClientCallback(playerId, name, callback, ...)
    if not isValidPlayerId(playerId) then return false, 'invalid player id' end
    if not CC_LIB.IsValidCallbackName(name) then return false, 'invalid callback name' end
    if not CC_LIB.IsCallable(callback) then return false, 'callback must be callable' end

    callbackSequence = callbackSequence + 1
    if callbackSequence > 2147483000 then callbackSequence = 1 end
    local callbackId = callbackSequence
    pendingClientCallbacks[('%d:%d'):format(playerId, callbackId)] = callback
    TriggerClientEvent('cc_lib:client:callbackRequest', playerId, callbackId, name, { ... })
    return callbackId
end

function CC_LIB.Notify(playerId, message, kind)
    if not isValidPlayerId(playerId) or type(message) ~= 'string' then return false end
    message = CC_LIB.SanitizeInput(message, 500)
    kind = ({ inform = true, success = true, warning = true, error = true })[kind] and kind or 'inform'
    TriggerClientEvent('cc_lib:client:notify', playerId, message, kind)
    return true
end

function CC_LIB.CooldownAdd(playerId, cooldownName, durationSeconds)
    if not isValidPlayerId(playerId) or type(cooldownName) ~= 'string' or #cooldownName < 1 or #cooldownName > 64 then return false end
    if not CC_LIB.IsNumber(durationSeconds) or durationSeconds < 0 or durationSeconds > 86400 then return false end
    cooldowns[playerId] = cooldowns[playerId] or {}
    cooldowns[playerId][cooldownName] = GetGameTimer() + math.floor(durationSeconds * 1000)
    return true
end

function CC_LIB.CooldownCheck(playerId, cooldownName)
    if not isValidPlayerId(playerId) or type(cooldownName) ~= 'string' then return false end
    local playerCooldowns = cooldowns[playerId]
    if not playerCooldowns or not playerCooldowns[cooldownName] then return true end
    if GetGameTimer() >= playerCooldowns[cooldownName] then
        playerCooldowns[cooldownName] = nil
        return true
    end
    return false
end

RegisterNetEvent('cc_lib:server:callbackRequest', function(callbackId, name, arguments)
    local src = source
    if not isValidPlayerId(src) or type(callbackId) ~= 'number' or callbackId % 1 ~= 0 or
        not CC_LIB.IsValidCallbackName(name) or type(arguments) ~= 'table' then return end

    local now = GetGameTimer()
    if lastRequestAt[src] and now - lastRequestAt[src] < minimumCallbackIntervalMs then
        TriggerClientEvent('cc_lib:client:callbackResponse', src, callbackId, false, 'callback rate limit exceeded')
        return
    end
    lastRequestAt[src] = now

    local callback = serverCallbacks[name]
    if not callback then
        TriggerClientEvent('cc_lib:client:callbackResponse', src, callbackId, false, 'callback not registered')
        return
    end

    local result = table.pack(pcall(invoke, callback, src, table.unpack(arguments)))
    local succeeded = result[1] == true
    local value = succeeded and result[2] or 'server callback failed'
    if not succeeded then log(('callback %s failed for source %d: %s'):format(name, src, result[2])) end
    TriggerClientEvent('cc_lib:client:callbackResponse', src, callbackId, succeeded, value)
end)

RegisterNetEvent('cc_lib:server:clientCallbackResponse', function(callbackId, succeeded, result)
    local src = source
    if not isValidPlayerId(src) or type(callbackId) ~= 'number' then return end
    local key = ('%d:%d'):format(src, callbackId)
    local callback = pendingClientCallbacks[key]
    if not callback then return end
    pendingClientCallbacks[key] = nil
    local ok, err = pcall(invoke, callback, succeeded == true, result)
    if not ok then log(('client callback response handler failed for source %d: %s'):format(src, err)) end
end)

AddEventHandler('playerDropped', function()
    local src = source
    cooldowns[src] = nil
    lastRequestAt[src] = nil
    local prefix = ('%d:'):format(src)
    for key in pairs(pendingClientCallbacks) do
        if key:sub(1, #prefix) == prefix then pendingClientCallbacks[key] = nil end
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    serverCallbacks = {}
    pendingClientCallbacks = {}
    cooldowns = {}
    lastRequestAt = {}
end)

exports('RegisterServerCallback', CC_LIB.RegisterServerCallback)
exports('TriggerClientCallback', CC_LIB.TriggerClientCallback)
exports('CooldownAdd', CC_LIB.CooldownAdd)
exports('CooldownCheck', CC_LIB.CooldownCheck)
exports('Notify', CC_LIB.Notify)
