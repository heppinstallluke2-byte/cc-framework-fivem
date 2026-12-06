CC_LIB = {}

local function isFiniteNumber(value)
    return type(value) == 'number' and value == value and value ~= math.huge and value ~= -math.huge
end

function CC_LIB.IsNumber(value)
    return isFiniteNumber(value)
end

function CC_LIB.IsString(value, maximumLength)
    if type(value) ~= 'string' then return false end
    if maximumLength ~= nil and (not isFiniteNumber(maximumLength) or maximumLength < 0) then return false end
    return maximumLength == nil or #value <= maximumLength
end

function CC_LIB.DeepCopy(value, seen)
    if type(value) ~= 'table' then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end

    local copy = {}
    seen[value] = copy
    for key, child in pairs(value) do
        copy[CC_LIB.DeepCopy(key, seen)] = CC_LIB.DeepCopy(child, seen)
    end
    return copy
end

function CC_LIB.FormatCurrency(amount)
    if not isFiniteNumber(amount) then return nil, 'amount must be a finite number' end

    local symbol = type(CC_LIB_CONFIG) == 'table' and CC_LIB_CONFIG.CurrencySymbol or '£'
    local formatted = string.format('%.2f', math.abs(amount))
    local whole, fraction = formatted:match('^(%d+)%.(%d%d)$')
    whole = whole:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')
    return (amount < 0 and '-' or '') .. symbol .. whole .. '.' .. fraction
end

function CC_LIB.SanitizeInput(value, maximumLength)
    if type(value) ~= 'string' then return nil end
    maximumLength = isFiniteNumber(maximumLength) and math.max(0, math.floor(maximumLength)) or 512
    value = value:gsub('[%z\1-\8\11\12\14-\31\127]', '')
    if #value > maximumLength then value = value:sub(1, maximumLength) end
    return value
end

function CC_LIB.IsValidCallbackName(name)
    return type(name) == 'string' and #name <= 96 and name:match('^cc_[%w_%.:%-]+$') ~= nil
end

function CC_LIB.IsCallable(callback)
    if type(callback) == 'function' then return true end
    return type(callback) == 'table' and type(callback.__cfx_functionReference) == 'string'
end

exports('GetLib', function() return CC_LIB end)
exports('IsNumber', CC_LIB.IsNumber)
exports('IsString', CC_LIB.IsString)
exports('DeepCopy', CC_LIB.DeepCopy)
exports('FormatCurrency', CC_LIB.FormatCurrency)
exports('SanitizeInput', CC_LIB.SanitizeInput)
