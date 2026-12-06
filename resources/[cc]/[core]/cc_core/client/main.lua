local cachedPlayerData = nil

local function syncFromStateBag()
    local stateData = LocalPlayer.state.ccCorePlayerData
    if type(stateData) == 'table' then
        cachedPlayerData = exports.cc_lib:DeepCopy(stateData)
    end
end

function CC_CORE.GetPlayerData()
    if not cachedPlayerData then
        syncFromStateBag()
    end
    return cachedPlayerData and exports.cc_lib:DeepCopy(cachedPlayerData) or nil
end

function CC_CORE.HasPermission(requiredGroup)
    local data = CC_CORE.GetPlayerData()
    if not data then return false end
    return CC_CORE.HasGroupPermission(data.group, requiredGroup)
end

RegisterNetEvent('cc_core:client:syncPlayerData', function(playerData)
    if type(playerData) ~= 'table' then return end
    cachedPlayerData = exports.cc_lib:DeepCopy(playerData)
end)

AddEventHandler('onClientResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    syncFromStateBag()
    if not cachedPlayerData then
        TriggerServerEvent('cc_core:server:requestSync')
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    cachedPlayerData = nil
end)

exports('GetPlayerData', CC_CORE.GetPlayerData)
exports('HasPermission', CC_CORE.HasPermission)
exports('FormatMoney', CC_CORE.FormatMoney)