-- Tiny locale loader. Reads locales/<lang>.json, language comes from the same
-- `ox:locale` convar ox_lib uses (default "en"), always falls back to English.
local resource = GetCurrentResourceName()
local strings = {}

local function load(lang)
    local raw = LoadResourceFile(resource, ('locales/%s.json'):format(lang))
    if not raw then return end

    raw = raw:gsub('^\239\187\191', '')

    local ok, data = pcall(json.decode, raw)

    if ok and type(data) == 'table' then
        return data
    end
end

strings = load('en') or {}

local lang = GetConvar('ox:locale', 'en')

if lang ~= 'en' then
    local data = load(lang) or load(lang:match('^(%a+)') or lang)

    if data then
        for k, v in pairs(data) do
            strings[k] = v
        end
    end
end

---@param key string
---@param ... any
---@return string
function locale(key, ...)
    local str = strings[key] or key

    if select('#', ...) > 0 then
        return str:format(...)
    end

    return str
end
