local selectorOpen = false
local activeCharacter = nil
local stopping = false
local pendingSpawn = false

local function log(message)
    print(('[cc_characters] %s'):format(tostring(message)))
end

local function notify(message, kind)
    pcall(function()
        exports.cc_lib:Notify(message, kind or 'inform')
    end)
end

local function releaseSelector()
    if selectorOpen then
        selectorOpen = false
        SendNUIMessage({ action = 'close' })
    end
    SetNuiFocus(false, false)
    SetNuiFocusKeepInput(false)
    local ped = PlayerPedId()
    if ped and ped ~= 0 and DoesEntityExist(ped) then
        FreezeEntityPosition(ped, false)
        SetEntityVisible(ped, true, false)
    end
end

local function requestCharacters(callback)
    local ok, requestId = pcall(function()
        return exports.cc_lib:TriggerServerCallback('cc_characters:getCharacters', callback)
    end)
    if not ok or requestId == false then
        callback(false, { ok = false, error = 'Could not contact the character service.' })
    end
end

local function openSelector()
    if stopping or activeCharacter or selectorOpen then return end
    selectorOpen = true

    ShutdownLoadingScreen()
    ShutdownLoadingScreenNui()
    if IsScreenFadedOut() or IsScreenFadingOut() then
        DoScreenFadeIn(500)
    end

    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(false)

    local ped = PlayerPedId()
    if ped and ped ~= 0 and DoesEntityExist(ped) then
        FreezeEntityPosition(ped, true)
        SetEntityVisible(ped, false, false)
    end

    SendNUIMessage({ action = 'loading' })
    requestCharacters(function(succeeded, result)
        if not selectorOpen then return end
        if not succeeded or type(result) ~= 'table' or result.ok ~= true then
            SendNUIMessage({
                action = 'error',
                message = type(result) == 'table' and result.error or 'Character data could not be loaded.'
            })
            return
        end
        SendNUIMessage({
            action = 'characters',
            characters = result.characters or {},
            maxSlots = result.maxSlots or CC_CHARACTERS_CONFIG.MaxSlots,
            currencySymbol = CC_CHARACTERS_CONFIG.CurrencySymbol
        })
    end)
end

local function loadModel(modelName)
    local model = joaat(modelName)
    if not IsModelInCdimage(model) or not IsModelValid(model) then return false end
    RequestModel(model)
    local deadline = GetGameTimer() + 15000
    while not HasModelLoaded(model) and GetGameTimer() < deadline do
        if stopping then return false end
        Wait(100)
    end
    if not HasModelLoaded(model) then return false end

    SetPlayerModel(PlayerId(), model)
    local newPed = PlayerPedId()
    if newPed ~= 0 and DoesEntityExist(newPed) then
        SetPedDefaultComponentVariation(newPed)
    end
    SetModelAsNoLongerNeeded(model)
    return true
end

local function finishSpawn(character, spawn)
    if pendingSpawn or stopping or type(character) ~= 'table' or type(spawn) ~= 'table' then return end
    local x, y, z, heading = tonumber(spawn.x), tonumber(spawn.y), tonumber(spawn.z), tonumber(spawn.heading)
    if not x or not y or not z or not heading then
        log('server supplied invalid spawn data; refusing client-side coordinate substitution')
        notify('Your authorised spawn data is invalid. Please contact staff.', 'error')
        return
    end

    pendingSpawn = true
    activeCharacter = character
    releaseSelector()

    DoScreenFadeOut(250)
    local fadeDeadline = GetGameTimer() + 1000
    while not IsScreenFadedOut() and GetGameTimer() < fadeDeadline do
        if stopping then
            pendingSpawn = false
            return
        end
        Wait(10)
    end

    local modelName = character.sex == 'female' and 'mp_f_freemode_01' or 'mp_m_freemode_01'
    if not loadModel(modelName) then
        pendingSpawn = false
        local fallbackPed = PlayerPedId()
        if fallbackPed ~= 0 and DoesEntityExist(fallbackPed) then
            FreezeEntityPosition(fallbackPed, false)
            SetEntityVisible(fallbackPed, true, false)
        end
        DoScreenFadeIn(500)
        log('freemode model failed to load')
        notify('Your character model could not be loaded. Please reconnect.', 'error')
        return
    end

    local ped = PlayerPedId()
    if ped == 0 or not DoesEntityExist(ped) then
        pendingSpawn = false
        DoScreenFadeIn(500)
        notify('Your character could not be placed in the world.', 'error')
        return
    end

    FreezeEntityPosition(ped, true)
    SetEntityCoordsNoOffset(ped, x, y, z, false, false, false)
    SetEntityHeading(ped, heading)
    SetEntityVisible(ped, true, false)
    RequestCollisionAtCoord(x, y, z)

    local collisionDeadline = GetGameTimer() + 10000
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < collisionDeadline do
        if stopping then
            pendingSpawn = false
            return
        end
        Wait(100)
        local currentPed = PlayerPedId()
        if currentPed ~= 0 and DoesEntityExist(currentPed) then
            ped = currentPed
        end
    end

    ClearPedTasksImmediately(ped)
    SetEntityCoordsNoOffset(ped, x, y, z, false, false, false)
    SetEntityHeading(ped, heading)
    FreezeEntityPosition(ped, false)
    SetEntityVisible(ped, true, false)

    if IsScreenFadedOut() or IsScreenFadingOut() then
        DoScreenFadeIn(700)
    end
    pendingSpawn = false
    notify(('Welcome, %s %s.'):format(tostring(character.first_name or ''), tostring(character.last_name or '')), 'success')
end

RegisterNetEvent('cc_characters:client:openSelector', openSelector)

RegisterNetEvent('cc_characters:client:characterLoaded', function(character, spawn)
    finishSpawn(character, spawn)
end)

RegisterNetEvent('cc_core:client:syncPlayerData', function()
    if not activeCharacter and not selectorOpen then
        SetTimeout(500, function()
            if not stopping and not activeCharacter and not selectorOpen then
                TriggerServerEvent('cc_characters:server:requestSelector')
            end
        end)
    end
end)

AddEventHandler('onClientResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    stopping = false
    pendingSpawn = false
    local existing = LocalPlayer.state.ccActiveCharacter
    if type(existing) == 'table' and tonumber(existing.id) then
        activeCharacter = existing
        return
    end
    SetTimeout(750, function()
        if not stopping and not activeCharacter and not selectorOpen then
            TriggerServerEvent('cc_characters:server:requestSelector')
        end
    end)
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    stopping = true
    releaseSelector()
end)

RegisterCommand('characters', function()
    if activeCharacter then
        notify('You already have a character loaded.', 'inform')
        return
    end
    TriggerServerEvent('cc_characters:server:requestSelector')
end, false)

RegisterNUICallback('close', function(_, cb)
    releaseSelector()
    cb({ ok = true })
end)

RegisterNUICallback('refresh', function(_, cb)
    if not selectorOpen then
        cb({ ok = false, error = 'The character selector is closed.' })
        return
    end
    requestCharacters(function(succeeded, result)
        if succeeded and type(result) == 'table' and result.ok == true then
            SendNUIMessage({
                action = 'characters',
                characters = result.characters or {},
                maxSlots = result.maxSlots or CC_CHARACTERS_CONFIG.MaxSlots,
                currencySymbol = CC_CHARACTERS_CONFIG.CurrencySymbol
            })
            cb({ ok = true })
        else
            local message = type(result) == 'table' and result.error or 'Character data could not be loaded.'
            cb({ ok = false, error = message })
        end
    end)
end)

RegisterNUICallback('create', function(data, cb)
    if not selectorOpen or type(data) ~= 'table' then
        cb({ ok = false, error = 'The character selector is closed.' })
        return
    end
    local slot = tonumber(data.slot)
    local payload = {
        first_name = data.first_name,
        last_name = data.last_name,
        date_of_birth = data.date_of_birth,
        sex = data.sex,
        nationality = data.nationality
    }
    local ok, requestId = pcall(function()
        return exports.cc_lib:TriggerServerCallback('cc_characters:createCharacter', function(succeeded, result)
            if succeeded and type(result) == 'table' and result.ok == true then
                cb({ ok = true, character = result.character })
                requestCharacters(function(listOk, list)
                    if listOk and type(list) == 'table' and list.ok == true and selectorOpen then
                        SendNUIMessage({
                            action = 'characters',
                            characters = list.characters or {},
                            maxSlots = list.maxSlots or CC_CHARACTERS_CONFIG.MaxSlots,
                            currencySymbol = CC_CHARACTERS_CONFIG.CurrencySymbol
                        })
                    end
                end)
            else
                cb({ ok = false, error = type(result) == 'table' and result.error or 'The character could not be created.' })
            end
        end, slot, payload)
    end)
    if not ok or requestId == false then
        cb({ ok = false, error = 'Could not contact the character service.' })
    end
end)

RegisterNUICallback('select', function(data, cb)
    if not selectorOpen or type(data) ~= 'table' then
        cb({ ok = false, error = 'The character selector is closed.' })
        return
    end
    local characterId = tonumber(data.id)
    local ok, requestId = pcall(function()
        return exports.cc_lib:TriggerServerCallback('cc_characters:selectCharacter', function(succeeded, result)
            if succeeded and type(result) == 'table' and result.ok == true then
                cb({ ok = true })
            else
                cb({ ok = false, error = type(result) == 'table' and result.error or 'The character could not be loaded.' })
            end
        end, characterId)
    end)
    if not ok or requestId == false then
        cb({ ok = false, error = 'Could not contact the character service.' })
    end
end)

RegisterNUICallback('delete', function(data, cb)
    if not selectorOpen or type(data) ~= 'table' then
        cb({ ok = false, error = 'The character selector is closed.' })
        return
    end
    local characterId = tonumber(data.id)
    local ok, requestId = pcall(function()
        return exports.cc_lib:TriggerServerCallback('cc_characters:deleteCharacter', function(succeeded, result)
            if succeeded and type(result) == 'table' and result.ok == true then
                cb({ ok = true })
                requestCharacters(function(listOk, list)
                    if listOk and type(list) == 'table' and list.ok == true and selectorOpen then
                        SendNUIMessage({
                            action = 'characters',
                            characters = list.characters or {},
                            maxSlots = list.maxSlots or CC_CHARACTERS_CONFIG.MaxSlots,
                            currencySymbol = CC_CHARACTERS_CONFIG.CurrencySymbol
                        })
                    end
                end)
            else
                cb({ ok = false, error = type(result) == 'table' and result.error or 'The character could not be deleted.' })
            end
        end, characterId)
    end)
    if not ok or requestId == false then
        cb({ ok = false, error = 'Could not contact the character service.' })
    end
end)
