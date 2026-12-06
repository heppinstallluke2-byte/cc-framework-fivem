local activeCharacters = {}
local cooldowns = {}
local pendingSelectorRequests = {}
local stopping = false

local function log(message)
    print(('[cc_characters] %s'):format(tostring(message)))
end

local function trim(value)
    return (tostring(value or ''):gsub('^%s+', ''):gsub('%s+$', ''))
end

local function validPlayerId(src)
    return type(src) == 'number' and src > 0 and GetPlayerEndpoint(src) ~= nil
end

local function checkCooldown(src, action, seconds)
    local now = GetGameTimer()
    cooldowns[src] = cooldowns[src] or {}
    local untilMs = cooldowns[src][action] or 0
    if now < untilMs then return false end
    cooldowns[src][action] = now + math.floor((seconds or 1) * 1000)
    return true
end

local function readyCorePlayer(src)
    local dbOk, dbReady = pcall(function() return exports.cc_core:IsDatabaseReady() end)
    if not dbOk or dbReady ~= true then return nil end
    local ok, player = pcall(function() return exports.cc_core:GetPlayer(src) end)
    if not ok or type(player) ~= 'table' or player.loaded ~= true or type(player.license) ~= 'string' or player.license == '' then
        return nil
    end
    return player
end

local function isValidDate(value)
    local y, m, d = tostring(value or ''):match('^(%d%d%d%d)%-(%d%d)%-(%d%d)$')
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if not y or not m or not d or y < 1900 or y > 2012 or m < 1 or m > 12 or d < 1 or d > 31 then return false end
    local daysInMonth = { 31, (y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0)) and 29 or 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
    return d <= daysInMonth[m]
end

local function sanitiseName(value)
    local cleaned = trim(value):gsub('%s+', ' ')
    if #cleaned < CC_CHARACTERS_CONFIG.NameMinLength or #cleaned > CC_CHARACTERS_CONFIG.NameMaxLength then return nil end
    if not cleaned:match("^[A-Za-z][A-Za-z '%-]*[A-Za-z]$") and not (#cleaned == 2 and cleaned:match('^[A-Za-z][A-Za-z]$')) then return nil end
    return cleaned
end

local function sanitiseNationality(value)
    local cleaned = trim(value):gsub('%s+', ' ')
    if #cleaned < 2 or #cleaned > CC_CHARACTERS_CONFIG.NationalityMaxLength then return nil end
    if not cleaned:match("^[A-Za-z][A-Za-z '%-]*[A-Za-z]$") then return nil end
    return cleaned
end

local function getFallbackSpawn()
    if type(CC_CHARACTERS_CONFIG.DefaultSpawn) == 'table' then
        local d = CC_CHARACTERS_CONFIG.DefaultSpawn
        return {
            x = tonumber(d.x) or -1037.9,
            y = tonumber(d.y) or -2737.8,
            z = tonumber(d.z) or 20.17,
            heading = tonumber(d.heading) or 329.0
        }
    end
    local airport = CC_CHARACTERS_CONFIG.AirportSpawn
    if type(airport) == 'vector4' then
        return { x = airport.x, y = airport.y, z = airport.z, heading = airport.w }
    end
    return { x = -1037.9, y = -2737.8, z = 20.17, heading = 329.0 }
end

local function sanitiseSpawn(row)
    local fallback = getFallbackSpawn()
    local x = tonumber(row and row.last_x)
    local y = tonumber(row and row.last_y)
    local z = tonumber(row and row.last_z)
    local heading = tonumber(row and row.last_heading) or fallback.heading
    if not x or not y or not z or x < -4500.0 or x > 4500.0 or y < -4500.0 or y > 8500.0 or z < -200.0 or z > 2000.0 then
        return { x = fallback.x, y = fallback.y, z = fallback.z, heading = fallback.heading }
    end
    return { x = x, y = y, z = z, heading = heading % 360.0 }
end

local function publicCharacter(row)
    return {
        id = tonumber(row.id),
        slot = tonumber(row.slot),
        first_name = tostring(row.first_name or ''),
        last_name = tostring(row.last_name or ''),
        date_of_birth = tostring(row.date_of_birth or ''),
        sex = tostring(row.sex or 'male'),
        nationality = tostring(row.nationality or 'British'),
        cash = tonumber(row.cash) or 0,
        bank = tonumber(row.bank) or 0,
        spawn = sanitiseSpawn(row)
    }
end

local function fetchPlayerCharacters(license)
    local rows, err = CC_CHARACTERS_DB.GetCharactersByLicense(license)
    if err then return nil end
    local list = {}
    for i = 1, #rows do
        list[#list + 1] = publicCharacter(rows[i])
    end
    return list
end

local function setReplicatedCharacter(src, character)
    local state = Player(src).state
    state:set('ccActiveCharacter', character, true)
    state:set('ccCharacterId', character and character.id or nil, true)
    state:set('ccCharacterName', character and (character.first_name .. ' ' .. character.last_name) or nil, true)
end

local function restoreActiveCharacter(src)
    if not validPlayerId(src) or activeCharacters[src] then return end
    local existing = Player(src).state.ccActiveCharacter
    if type(existing) == 'table' and tonumber(existing.id) then
        activeCharacters[src] = existing
    end
end

local function saveActiveCharacterPosition(src)
    local current = activeCharacters[src]
    if not current or not tonumber(current.id) or not validPlayerId(src) then return end
    local player = readyCorePlayer(src)
    if not player then return end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return end
    local coords = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)
    CC_CHARACTERS_DB.UpdateCharacterPosition(current.id, player.license, {
        x = coords.x,
        y = coords.y,
        z = coords.z,
        heading = heading
    })
end

local function registerCallbacks()
    exports.cc_lib:RegisterServerCallback('cc_characters:getCharacters', function(src)
        if not validPlayerId(src) then return { ok = false, error = 'Invalid session.' } end
        if not checkCooldown(src, 'list', CC_CHARACTERS_CONFIG.ActionCooldownSeconds.list) then
            return { ok = false, error = 'Please wait a moment before refreshing your characters.' }
        end
        local player = readyCorePlayer(src)
        if not player then return { ok = false, error = 'Your core account session is still loading.' } end
        local list = fetchPlayerCharacters(player.license)
        if not list then return { ok = false, error = 'Character records could not be loaded.' } end
        return { ok = true, characters = list, maxSlots = CC_CHARACTERS_CONFIG.MaxSlots }
    end)

    exports.cc_lib:RegisterServerCallback('cc_characters:createCharacter', function(src, slot, payload)
        if not validPlayerId(src) then return { ok = false, error = 'Invalid session.' } end
        if activeCharacters[src] then return { ok = false, error = 'You already have an active character loaded.' } end
        if not checkCooldown(src, 'create', CC_CHARACTERS_CONFIG.ActionCooldownSeconds.create) then
            return { ok = false, error = 'Please wait before creating another character.' }
        end
        local player = readyCorePlayer(src)
        if not player then return { ok = false, error = 'Your core account session is not ready yet.' } end
        if type(payload) ~= 'table' then return { ok = false, error = 'Invalid character submission.' } end

        slot = math.floor(tonumber(slot) or 0)
        if slot < 1 or slot > CC_CHARACTERS_CONFIG.MaxSlots then
            return { ok = false, error = 'Please select a valid character slot.' }
        end

        local firstName = sanitiseName(payload.first_name)
        local lastName = sanitiseName(payload.last_name)
        local dob = trim(payload.date_of_birth)
        local sex = tostring(payload.sex or ''):lower()
        local nationality = sanitiseNationality(payload.nationality)

        if not firstName or not lastName then
            return { ok = false, error = 'Enter valid first and last names using letters, spaces, hyphens, or apostrophes.' }
        end
        if not isValidDate(dob) then
            return { ok = false, error = 'Enter a valid date of birth between 1900 and 2012.' }
        end
        if sex ~= 'male' and sex ~= 'female' then
            return { ok = false, error = 'Please choose a valid biological sex option.' }
        end
        if not nationality then
            return { ok = false, error = 'Enter a valid nationality.' }
        end

        local existing = fetchPlayerCharacters(player.license)
        if not existing then return { ok = false, error = 'Character slots could not be verified.' } end
        if #existing >= CC_CHARACTERS_CONFIG.MaxSlots then
            return { ok = false, error = 'All character slots are full.' }
        end
        for i = 1, #existing do
            if existing[i].slot == slot then
                return { ok = false, error = 'That character slot is already occupied.' }
            end
        end

        local def = getFallbackSpawn()
        local spawnVec = vector4(def.x, def.y, def.z, def.heading)
        local createdRow, err = CC_CHARACTERS_DB.CreateCharacter(player.license, slot, {
            first_name = firstName,
            last_name = lastName,
            date_of_birth = dob,
            sex = sex,
            nationality = nationality,
            cash = CC_CHARACTERS_CONFIG.StartingCash,
            bank = CC_CHARACTERS_CONFIG.StartingBank
        }, spawnVec)

        if err or type(createdRow) ~= 'table' then
            return { ok = false, error = 'The character could not be created in the database.' }
        end
        return { ok = true, character = publicCharacter(createdRow) }
    end)

    exports.cc_lib:RegisterServerCallback('cc_characters:selectCharacter', function(src, characterId)
        if not validPlayerId(src) then return { ok = false, error = 'Invalid session.' } end
        if activeCharacters[src] then return { ok = false, error = 'You already have an active character loaded.' } end
        if not checkCooldown(src, 'select', CC_CHARACTERS_CONFIG.ActionCooldownSeconds.select) then
            return { ok = false, error = 'Please wait before selecting a character.' }
        end
        local player = readyCorePlayer(src)
        if not player then return { ok = false, error = 'Your core account session is not ready yet.' } end

        characterId = math.floor(tonumber(characterId) or 0)
        if characterId <= 0 then return { ok = false, error = 'Invalid character selection.' } end

        local row, err = CC_CHARACTERS_DB.GetCharacterById(characterId, player.license)
        if err or type(row) ~= 'table' or not tonumber(row.id) then
            return { ok = false, error = 'That character does not belong to your account.' }
        end

        local character = publicCharacter(row)
        activeCharacters[src] = character
        setReplicatedCharacter(src, character)

        pcall(function()
            exports.cc_core:SetMoney(src, 'cash', character.cash, 'Character selected')
            exports.cc_core:SetMoney(src, 'bank', character.bank, 'Character selected')
        end)

        TriggerEvent('cc_characters:server:characterSelected', src, character)
        TriggerClientEvent('cc_characters:client:characterLoaded', src, character, character.spawn)
        return { ok = true, character = character, spawn = character.spawn }
    end)

    exports.cc_lib:RegisterServerCallback('cc_characters:deleteCharacter', function(src, characterId)
        if not validPlayerId(src) then return { ok = false, error = 'Invalid session.' } end
        if activeCharacters[src] then return { ok = false, error = 'You cannot delete a character while one is loaded.' } end
        if not checkCooldown(src, 'delete', CC_CHARACTERS_CONFIG.ActionCooldownSeconds.delete) then
            return { ok = false, error = 'Please wait before deleting another character.' }
        end
        local player = readyCorePlayer(src)
        if not player then return { ok = false, error = 'Your core account session is not ready yet.' } end

        characterId = math.floor(tonumber(characterId) or 0)
        if characterId <= 0 then return { ok = false, error = 'Invalid character selected.' } end

        local ok, err = CC_CHARACTERS_DB.DeleteCharacter(characterId, player.license)
        if not ok then
            return { ok = false, error = err or 'That character could not be deleted.' }
        end
        return { ok = true }
    end)
end

RegisterNetEvent('cc_characters:server:requestSelector', function()
    local src = source
    if not validPlayerId(src) or pendingSelectorRequests[src] then return end
    pendingSelectorRequests[src] = true

    CreateThread(function()
        local deadline = GetGameTimer() + 15000
        while not stopping and validPlayerId(src) and GetGameTimer() < deadline do
            if readyCorePlayer(src) then
                pendingSelectorRequests[src] = nil
                local stateCharacter = Player(src).state.ccActiveCharacter
                if type(stateCharacter) == 'table' and tonumber(stateCharacter.id) then
                    activeCharacters[src] = stateCharacter
                    return
                end
                if activeCharacters[src] or not checkCooldown(src, 'selector', CC_CHARACTERS_CONFIG.ActionCooldownSeconds.selector) then
                    return
                end
                TriggerClientEvent('cc_characters:client:openSelector', src)
                return
            end
            Wait(250)
        end
        pendingSelectorRequests[src] = nil
        if validPlayerId(src) then
            log(('timed out waiting for core session on source %d'):format(src))
        end
    end)
end)

AddEventHandler('playerDropped', function()
    local src = source
    saveActiveCharacterPosition(src)
    activeCharacters[src] = nil
    cooldowns[src] = nil
    pendingSelectorRequests[src] = nil
end)

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    stopping = false
    CreateThread(function()
        for attempt = 1, 80 do
            if stopping then return end
            local ok, ready = pcall(function() return CC_CHARACTERS_DB.EnsureSchema() end)
            if ok and ready == true then
                registerCallbacks()
                local players = GetPlayers()
                for i = 1, #players do
                    local src = tonumber(players[i])
                    if src then restoreActiveCharacter(src) end
                end
                log('character service ready')
                return
            end
            Wait(250)
        end
        log('character schema did not become ready within 20 seconds')
    end)
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    stopping = true
    for src, _ in pairs(activeCharacters) do
        saveActiveCharacterPosition(src)
    end
    activeCharacters = {}
    cooldowns = {}
    pendingSelectorRequests = {}
end)

exports('GetActiveCharacter', function(src)
    return activeCharacters[tonumber(src) or 0]
end)

exports('HasActiveCharacter', function(src)
    return activeCharacters[tonumber(src) or 0] ~= nil
end)
