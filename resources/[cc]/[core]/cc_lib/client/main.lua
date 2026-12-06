local pendingServerCallbacks = {}
local clientCallbacks = {}
local nextCallbackId = 0

local function log(message)
    print(('[cc_lib] %s'):format(tostring(message)))
end

local function invoke(callback, ...)
    return callback(...)
end

function CC_LIB.Notify(message, kind)
    if type(message) ~= 'string' then return false end
    message = CC_LIB.SanitizeInput(message, 500)
    kind = ({ inform = true, success = true, warning = true, error = true })[kind] and kind or 'inform'

    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(('~y~Capital Creed~s~: %s'):format(message))
    EndTextCommandThefeedPostTicker(false, false)
    return true
end

function CC_LIB.RegisterClientCallback(name, callback)
    if not CC_LIB.IsValidCallbackName(name) then return false, 'invalid callback name' end
    if not CC_LIB.IsCallable(callback) then return false, 'callback must be callable' end
    clientCallbacks[name] = callback
    return true
end

function CC_LIB.TriggerServerCallback(name, callback, ...)
    if not CC_LIB.IsValidCallbackName(name) then return false, 'invalid callback name' end
    if not CC_LIB.IsCallable(callback) then return false, 'callback must be callable' end

    nextCallbackId = nextCallbackId + 1
    if nextCallbackId > 2147483000 then nextCallbackId = 1 end
    pendingServerCallbacks[nextCallbackId] = callback
    TriggerServerEvent('cc_lib:server:callbackRequest', nextCallbackId, name, { ... })
    return nextCallbackId
end

RegisterNetEvent('cc_lib:client:callbackResponse', function(callbackId, succeeded, result)
    local callback = pendingServerCallbacks[callbackId]
    if not callback then return end
    pendingServerCallbacks[callbackId] = nil
    local ok, err = pcall(invoke, callback, succeeded == true, result)
    if not ok then log(('server callback response handler failed: %s'):format(err)) end
end)

RegisterNetEvent('cc_lib:client:callbackRequest', function(callbackId, name, arguments)
    if type(callbackId) ~= 'number' or callbackId % 1 ~= 0 or not CC_LIB.IsValidCallbackName(name) then return end
    local callback = clientCallbacks[name]
    if not callback or type(arguments) ~= 'table' then
        TriggerServerEvent('cc_lib:server:clientCallbackResponse', callbackId, false, 'callback unavailable')
        return
    end

    local result = table.pack(pcall(invoke, callback, table.unpack(arguments)))
    local succeeded = result[1] == true
    local value = succeeded and result[2] or 'client callback failed'
    TriggerServerEvent('cc_lib:server:clientCallbackResponse', callbackId, succeeded, value)
end)

RegisterNetEvent('cc_lib:client:notify', function(message, kind)
    CC_LIB.Notify(message, kind)
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    pendingServerCallbacks = {}
    clientCallbacks = {}
end)

exports('RegisterClientCallback', CC_LIB.RegisterClientCallback)
exports('TriggerServerCallback', CC_LIB.TriggerServerCallback)
exports('Notify', CC_LIB.Notify)
