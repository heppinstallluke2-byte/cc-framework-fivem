local lastMessageAt = {}

local function validPlayer(src)
    return type(src) == 'number' and src > 0 and GetPlayerName(src) ~= nil
end

local function chatIdentity(src)
    local playerName = GetPlayerName(src) or 'Citizen'
    local name = exports.cc_lib:SanitizeInput(playerName, 64) or 'Citizen'
    local citizenId
    local ok, character = pcall(function() return exports.cc_characters:GetActiveCharacter(src) end)
    if ok and type(character) == 'table' then
        local first = exports.cc_lib:SanitizeInput(tostring(character.first_name or ''), 32) or ''
        local last = exports.cc_lib:SanitizeInput(tostring(character.last_name or ''), 32) or ''
        local fullName = (first .. ' ' .. last):gsub('^%s+', ''):gsub('%s+$', '')
        if fullName ~= '' then name = fullName end
        citizenId = character.citizenid or character.citizenId or character.id
    end
    local coreOk, corePlayer = pcall(function() return exports.cc_core:GetPlayer(src) end)
    if not coreOk or type(corePlayer) ~= 'table' or corePlayer.loaded ~= true then return nil end
    return name, citizenId and tostring(citizenId) or nil
end

local function broadcast(message, sourcePlayer, radius)
    local sourcePed = GetPlayerPed(sourcePlayer)
    if radius and sourcePed ~= 0 and DoesEntityExist(sourcePed) then
        local origin = GetEntityCoords(sourcePed)
        for _, rawTarget in ipairs(GetPlayers()) do
            local target = tonumber(rawTarget)
            if target and validPlayer(target) then
                local targetPed = GetPlayerPed(target)
                if targetPed ~= 0 and DoesEntityExist(targetPed) and #(GetEntityCoords(targetPed) - origin) <= radius then
                    TriggerClientEvent('cc_hud:client:chatMessage', target, message)
                end
            end
        end
    else
        TriggerClientEvent('cc_hud:client:chatMessage', -1, message)
    end
end

RegisterNetEvent('cc_hud:server:chatMessage', function(rawText)
    local src = source
    if not validPlayer(src) or type(rawText) ~= 'string' then return end
    local now = GetGameTimer()
    if now - (lastMessageAt[src] or 0) < CC_HUD_CONFIG.ChatCooldownMs then return end
    lastMessageAt[src] = now

    local text = exports.cc_lib:SanitizeInput(rawText, CC_HUD_CONFIG.ChatMaxLength)
    if type(text) ~= 'string' then return end
    text = text:gsub('^%s+', ''):gsub('%s+$', '')
    if text == '' then return end
    local name, citizenId = chatIdentity(src)
    if not name then
        exports.cc_lib:Notify(src, 'You need an active character to use roleplay chat.', 'warning')
        return
    end

    local messageType, body = 'ic', text
    local command, remainder = text:match('^/([%w_]+)%s*(.*)$')
    if command then
        command = command:lower()
        if command == 'ooc' or command == 'me' or command == 'do' then
            messageType, body = command, remainder
        else
            return
        end
    end
    if body == '' then return end

    local payload = { type = messageType, name = name, citizenId = citizenId, text = body }
    if messageType == 'ooc' then
        broadcast(payload, src, nil)
    else
        broadcast(payload, src, CC_HUD_CONFIG.ChatProximity)
    end
end)

AddEventHandler('playerDropped', function()
    lastMessageAt[source] = nil
end)
