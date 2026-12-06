CC_CORE = {}

function CC_CORE.IsValidGroup(group)
    return type(group) == 'string' and type(CC_CORE_CONFIG.PermissionGroups[group]) == 'table'
end

function CC_CORE.GetGroupLevel(group)
    if not CC_CORE.IsValidGroup(group) then return 0 end
    return CC_CORE_CONFIG.PermissionGroups[group].level or 0
end

function CC_CORE.HasGroupPermission(playerGroup, requiredGroup)
    if not CC_CORE.IsValidGroup(requiredGroup) then return false end
    return CC_CORE.GetGroupLevel(playerGroup) >= CC_CORE.GetGroupLevel(requiredGroup)
end

function CC_CORE.IsValidAccount(account)
    return account == 'cash' or account == 'bank'
end

function CC_CORE.FormatMoney(amount)
    local formatted, err = exports.cc_lib:FormatCurrency(amount)
    if formatted then return formatted end
    return nil, err or 'invalid amount'
end