local running = true
local chatOpen = false
local chatEnabled = true

local function suppressWantedLevel()
    if not CC_HUD_CONFIG.DisableWantedLevel then return end
    local player = PlayerId()
    SetMaxWantedLevel(0)
    SetPoliceIgnorePlayer(player, true)
    SetDispatchCopsForPlayer(player, false)
    SetPlayerWantedLevel(player, 0, false)
    SetPlayerWantedLevelNow(player, false)
end

local function suppressAmbientPolice()
    if not CC_HUD_CONFIG.DisableAmbientPolice then return end
    SetCreateRandomCops(false)
    SetCreateRandomCopsNotOnScenarios(false)
    SetCreateRandomCopsOnScenarios(false)
    suppressWantedLevel()
end

local function closeChat()
    chatOpen = false
    SetNuiFocus(false, false)
    SetNuiFocusKeepInput(false)
    SendNUIMessage({ action = 'chatClose' })
end

local function openChat()
    if not chatEnabled or chatOpen then return end
    if type(LocalPlayer.state.ccActiveCharacter) ~= 'table' then
        exports.cc_lib:Notify('Load a character before using chat.', 'warning')
        return
    end
    chatOpen = true
    SetNuiFocus(true, false)
    SetNuiFocusKeepInput(false)
    SendNUIMessage({ action = 'chatOpen' })
end

RegisterCommand('cc_hud_open_chat', openChat, false)
RegisterKeyMapping('cc_hud_open_chat', 'Open Capital Creed chat', 'keyboard', 'T')

RegisterNUICallback('chatSubmit', function(data, cb)
    local message = type(data) == 'table' and tostring(data.message or '') or ''
    message = message:gsub('^%s+', ''):gsub('%s+$', '')
    if message ~= '' and #message <= CC_HUD_CONFIG.ChatMaxLength then
        local command = message:match('^/([%w_]+)')
        command = command and command:lower() or nil
        if command and command ~= 'ooc' and command ~= 'me' and command ~= 'do' then
            ExecuteCommand(message:sub(2))
        else
            TriggerServerEvent('cc_hud:server:chatMessage', message)
        end
    end
    closeChat()
    cb({ ok = true })
end)

RegisterNUICallback('chatClose', function(_, cb)
    closeChat()
    cb({ ok = true })
end)

RegisterNetEvent('cc_hud:client:chatMessage', function(message)
    if not chatEnabled or type(message) ~= 'table' then return end
    SendNUIMessage({
        action = 'chatMessage',
        data = message,
        fadeMs = CC_HUD_CONFIG.ChatFadeMs
    })
end)

CreateThread(function()
    DisplayRadar(true)
    SetRadarBigmapEnabled(false, false)
    suppressAmbientPolice()
    while running do
        Wait(math.max(500, CC_HUD_CONFIG.PoliceEnforcementIntervalMs or 1500))
        suppressAmbientPolice()
    end
end)

AddEventHandler('onClientResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    running = false
    chatOpen = false
    SetNuiFocus(false, false)
    SetNuiFocusKeepInput(false)
end)

exports('SetVisible', function(state)
    chatEnabled = state == true
    if not chatEnabled then closeChat() end
end)