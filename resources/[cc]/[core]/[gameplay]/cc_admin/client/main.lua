local menuOpen = false
local noclipEnabled = false
local godmodeEnabled = false
local invisibleEnabled = false
local blipsEnabled = false
local ammoEnabled = false
local gamerTags = {}
local playerBlips = {}
local dashboardPlayers = {}
local spectatingServerId = nil
local stopping = false

local function log(msg)
    print(('[cc_admin] %s'):format(tostring(msg)))
end

local function notify(msg, kind)
    pcall(function()
        exports.cc_lib:Notify(msg, kind or 'inform')
    end)
end

local function closeMenu()
    if menuOpen then
        menuOpen = false
        SendNUIMessage({ action = 'close' })
    end
    SetNuiFocus(false, false)
    SetNuiFocusKeepInput(false)
end

local function syncToggleStates()
    if not menuOpen then return end
    SendNUIMessage({
        action = 'updateStates',
        states = {
            noclip = noclipEnabled,
            godmode = godmodeEnabled,
            invisible = invisibleEnabled,
            blips = blipsEnabled,
            ammo = ammoEnabled
        }
    })
end

local function requestDashboard()
    if stopping then return end
    log('Requesting staff dashboard...')
    TriggerServerEvent('cc_admin:server:requestDashboard')
end

RegisterNetEvent('cc_admin:client:updateVehicleCatalog', function(categories)
    if menuOpen and type(categories) == 'table' then
        SendNUIMessage({ action = 'vehicleCatalog', categories = categories })
    end
end)

RegisterNetEvent('cc_admin:client:receiveDashboard', function(payload)
    if stopping or type(payload) ~= 'table' then return end
    if payload.ok ~= true then
        local err = payload.error or 'You are not authorised to access the staff menu.'
        log(err)
        notify(err, 'error')
        return
    end

    menuOpen = true
    dashboardPlayers = type(payload.players) == 'table' and payload.players or {}
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(false)
    SendNUIMessage({
        action = 'open',
        data = payload,
        group = payload.group or payload.selfGroup,
        states = payload.states or payload.state or {},
        players = dashboardPlayers
    })
end)

RegisterNetEvent('cc_admin:client:receivePlayers', function(players)
    if stopping or not menuOpen or type(players) ~= 'table' then return end
    dashboardPlayers = players
    SendNUIMessage({ action = 'players', players = dashboardPlayers })
end)

RegisterNetEvent('cc_admin:client:receiveResources', function(resources)
    if stopping or not menuOpen or type(resources) ~= 'table' then return end
    SendNUIMessage({ action = 'resources', resources = resources })
end)

RegisterNetEvent('cc_admin:client:receiveAudit', function(entries)
    if stopping or not menuOpen or type(entries) ~= 'table' then return end
    SendNUIMessage({ action = 'audit', audit = entries })
end)

RegisterNetEvent('cc_admin:client:receiveReports', function(reports)
    if stopping or not menuOpen or type(reports) ~= 'table' then return end
    SendNUIMessage({ action = 'reports', reports = reports })
end)

RegisterCommand((CC_ADMIN_CONFIG and CC_ADMIN_CONFIG.CommandName) or 'admin', function()
    if menuOpen then
        closeMenu()
    else
        requestDashboard()
    end
end, false)

RegisterKeyMapping((CC_ADMIN_CONFIG and CC_ADMIN_CONFIG.CommandName) or 'admin', 'Open Capital Creed Admin Menu', 'keyboard', (CC_ADMIN_CONFIG and CC_ADMIN_CONFIG.DefaultKeybind) or 'F10')

local function toggleNoclip(state)
    noclipEnabled = state
    local ped = PlayerPedId()
    local entity = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or ped
    SetEntityCollision(entity, not noclipEnabled, not noclipEnabled)
    FreezeEntityPosition(entity, noclipEnabled)
    SetEntityVisible(ped, not (noclipEnabled or invisibleEnabled), false)

    if noclipEnabled then
        CreateThread(function()
            while noclipEnabled and not stopping do
                Wait(0)
                local currentPed = PlayerPedId()
                local target = IsPedInAnyVehicle(currentPed, false) and GetVehiclePedIsIn(currentPed, false) or currentPed
                local coords = GetEntityCoords(target)
                local camRot = GetGameplayCamRot(2)
                local heading = math.rad(camRot.z)
                local pitch = math.rad(camRot.x)

                local dirX = -math.sin(heading) * math.cos(pitch)
                local dirY = math.cos(heading) * math.cos(pitch)
                local dirZ = math.sin(pitch)

                local speed = 1.2
                if IsControlPressed(0, 21) then speed = 4.5 end -- Shift
                if IsControlPressed(0, 36) then speed = 0.35 end -- Ctrl

                if IsControlPressed(0, 32) then -- W
                    coords = vector3(coords.x + dirX * speed, coords.y + dirY * speed, coords.z + dirZ * speed)
                end
                if IsControlPressed(0, 33) then -- S
                    coords = vector3(coords.x - dirX * speed, coords.y - dirY * speed, coords.z - dirZ * speed)
                end
                if IsControlPressed(0, 34) then -- A
                    coords = vector3(coords.x - dirY * speed, coords.y + dirX * speed, coords.z)
                end
                if IsControlPressed(0, 35) then -- D
                    coords = vector3(coords.x + dirY * speed, coords.y - dirX * speed, coords.z)
                end
                if IsControlPressed(0, 22) then -- Space
                    coords = vector3(coords.x, coords.y, coords.z + speed)
                end

                SetEntityCoordsNoOffset(target, coords.x, coords.y, coords.z, true, true, true)
                SetEntityHeading(target, camRot.z)
            end
        end)
    end
end

local function reviveLocalCharacter()
    local ped = PlayerPedId()
    if ped == 0 or not DoesEntityExist(ped) then
        return false
    end

    local coords = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)
    NetworkResurrectLocalPlayer(coords.x, coords.y, coords.z, heading, 0, false)

    local deadline = GetGameTimer() + 4000
    repeat
        Wait(100)
        ped = PlayerPedId()
    until (ped ~= 0 and DoesEntityExist(ped) and not IsEntityDead(ped)) or GetGameTimer() >= deadline

    if ped == 0 or not DoesEntityExist(ped) or IsEntityDead(ped) then
        return false
    end

    ClearPedTasksImmediately(ped)
    ClearPedBloodDamage(ped)
    ResetPedVisibleDamage(ped)
    SetEntityCoordsNoOffset(ped, coords.x, coords.y, coords.z, false, false, false)
    SetEntityHeading(ped, heading)
    SetEntityCollision(ped, true, true)
    SetEntityHealth(ped, GetEntityMaxHealth(ped))
    SetPedArmour(ped, 100)

    if IsScreenFadedOut() then
        DoScreenFadeIn(400)
    end
    return true
end
RegisterNetEvent('cc_admin:client:applySelfAction', function(action, value)
    local ped = PlayerPedId()
    if action == 'noclip' then
        toggleNoclip(value == true)
        notify(('NoClip %s.'):format(noclipEnabled and 'enabled' or 'disabled'), 'inform')
    elseif action == 'godmode' then
        godmodeEnabled = value == true
        SetEntityInvincible(ped, godmodeEnabled)
        SetPlayerInvincible(PlayerId(), godmodeEnabled)
        notify(('God Mode %s.'):format(godmodeEnabled and 'enabled' or 'disabled'), 'inform')
    elseif action == 'ammo' then
        ammoEnabled = value == true
        SetPedInfiniteAmmoClip(ped, ammoEnabled)
        notify(('Infinite ammo %s.'):format(ammoEnabled and 'enabled' or 'disabled'), 'inform')
    elseif action == 'invisible' then
        invisibleEnabled = value == true
        SetEntityVisible(ped, not (invisibleEnabled or noclipEnabled), false)
        notify(('Invisibility %s.'):format(invisibleEnabled and 'enabled' or 'disabled'), 'inform')
    elseif action == 'heal' then
        SetEntityHealth(ped, GetEntityMaxHealth(ped))
        SetPedArmour(ped, 100)
        ClearPedBloodDamage(ped)
        notify('Health and armour restored.', 'success')
    elseif action == 'revive' or action == 'revive_character' then
        CreateThread(function()
            if reviveLocalCharacter() then
                notify('Your character has been revived by staff.', 'success')
            else
                notify('Revive failed. Please ask staff to try again.', 'error')
            end
        end)
    elseif action == 'tpm' then
        local blip = GetFirstBlipInfoId(8)
        if not DoesBlipExist(blip) then
            notify('No waypoint set on the map.', 'error')
            return
        end
        local coords = GetBlipInfoIdCoord(blip)
        local found, groundZ = false, 0.0
        for z = 1000.0, 0.0, -25.0 do
            RequestCollisionAtCoord(coords.x, coords.y, z)
            Wait(10)
            found, groundZ = GetGroundZFor_3dCoord(coords.x, coords.y, z, false)
            if found then break end
        end
        local target = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or ped
        SetEntityCoordsNoOffset(target, coords.x, coords.y, found and (groundZ + 1.0) or (coords.z + 2.0), false, false, false)
        notify('Teleported to waypoint.', 'success')
    elseif action == 'freeze' then
        FreezeEntityPosition(ped, value == true)
        notify(value and 'You have been frozen by staff.' or 'You have been unfrozen by staff.', 'inform')
    elseif action == 'teleport' and type(value) == 'table' then
        local target = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or ped
        SetEntityCoordsNoOffset(target, tonumber(value.x) or 0.0, tonumber(value.y) or 0.0, tonumber(value.z) or 72.0, false, false, false)
    elseif action == 'spectate' then
        if spectatingServerId then
            NetworkSetInSpectatorMode(false, ped)
            spectatingServerId = nil
            notify('Spectating stopped.', 'inform')
        else
            local targetServerId = tonumber(value)
            local targetPlayer = targetServerId and GetPlayerFromServerId(targetServerId) or -1
            local targetPed = targetPlayer and targetPlayer ~= -1 and GetPlayerPed(targetPlayer) or 0
            if not targetPed or targetPed == 0 or not DoesEntityExist(targetPed) then
                notify('That player is not currently in scope.', 'error')
            else
                spectatingServerId = targetServerId
                NetworkSetInSpectatorMode(true, targetPed)
                notify(('Now spectating player %d. Press the action again to stop.'):format(targetServerId), 'inform')
                CreateThread(function()
                    while spectatingServerId == targetServerId and not stopping do
                        Wait(1000)
                        local playerIndex = GetPlayerFromServerId(targetServerId)
                        local trackedPed = playerIndex ~= -1 and GetPlayerPed(playerIndex) or 0
                        if trackedPed == 0 or not DoesEntityExist(trackedPed) then
                            NetworkSetInSpectatorMode(false, PlayerPedId())
                            spectatingServerId = nil
                            notify('Spectating stopped because the player left your scope.', 'inform')
                        end
                    end
                end)
            end
        end
    elseif action == 'blips' then
        blipsEnabled = value == true
        if not blipsEnabled then
            for player, blip in pairs(playerBlips) do
                if DoesBlipExist(blip) then RemoveBlip(blip) end
                playerBlips[player] = nil
            end
            for player, tag in pairs(gamerTags) do
                if IsMpGamerTagActive(tag) then RemoveMpGamerTag(tag) end
                gamerTags[player] = nil
            end
        else
            CreateThread(function()
                while blipsEnabled and not stopping do
                    local seen = {}
                    for _, player in ipairs(GetActivePlayers()) do
                        if player ~= PlayerId() then
                            local pedForPlayer = GetPlayerPed(player)
                            if pedForPlayer ~= 0 and DoesEntityExist(pedForPlayer) then
                                seen[player] = true
                                if not playerBlips[player] or not DoesBlipExist(playerBlips[player]) then
                                    local blip = AddBlipForEntity(pedForPlayer)
                                    SetBlipSprite(blip, 1)
                                    SetBlipColour(blip, 3)
                                    SetBlipScale(blip, 0.75)
                                    SetBlipAsShortRange(blip, false)
                                    playerBlips[player] = blip
                                end
                            end
                        end
                    end
                    for player, blip in pairs(playerBlips) do
                        if not seen[player] then
                            if DoesBlipExist(blip) then RemoveBlip(blip) end
                            playerBlips[player] = nil
                        end
                    end
                    Wait(1000)
                end
            end)
        end
        notify(('Player blips %s.'):format(blipsEnabled and 'enabled' or 'disabled'), 'inform')
    end
    syncToggleStates()
end)

RegisterNetEvent('cc_admin:client:spawnVehicle', function(modelName)
    local hash = joaat(tostring(modelName or ''))
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then
        notify(('Invalid vehicle model: %s'):format(tostring(modelName)), 'error')
        return
    end
    RequestModel(hash)
    local deadline = GetGameTimer() + 10000
    while not HasModelLoaded(hash) and GetGameTimer() < deadline do
        Wait(50)
    end
    if not HasModelLoaded(hash) then
        notify('Vehicle model timed out while loading.', 'error')
        return
    end
    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)
    if IsPedInAnyVehicle(ped, false) then
        DeleteEntity(GetVehiclePedIsIn(ped, false))
    end
    local veh = CreateVehicle(hash, coords.x, coords.y, coords.z, heading, true, false)
    SetPedIntoVehicle(ped, veh, -1)
    SetVehicleOnGroundProperly(veh)
    SetModelAsNoLongerNeeded(hash)
    notify(('Spawned %s.'):format(tostring(modelName)), 'success')
end)

RegisterNetEvent('cc_admin:client:vehicleAction', function(action)
    local ped = PlayerPedId()
    local veh = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or GetClosestVehicle(GetEntityCoords(ped), 8.0, 0, 71)
    if not veh or veh == 0 or not DoesEntityExist(veh) then
        notify('No vehicle nearby.', 'error')
        return
    end
    if action == 'repair' then
        SetVehicleFixed(veh)
        SetVehicleDirtLevel(veh, 0.0)
        SetVehicleEngineHealth(veh, 1000.0)
        notify('Vehicle repaired and cleaned.', 'success')
    elseif action == 'delete' then
        NetworkRequestControlOfEntity(veh)
        DeleteEntity(veh)
        notify('Vehicle deleted.', 'success')
    end
end)

RegisterNUICallback('close', function(_, cb)
    closeMenu()
    cb({ ok = true })
end)

RegisterNUICallback('action', function(data, cb)
    if type(data) ~= 'table' or not data.action then
        cb({ ok = false })
        return
    end
    TriggerServerEvent('cc_admin:server:action', data)
    cb({ ok = true, message = 'Staff action sent; the server will validate permission.' })
end)

local function requestStaffAction(action, data)
    if type(action) ~= 'string' then return false end
    data = type(data) == 'table' and data or {}
    data.action = action
    TriggerServerEvent('cc_admin:server:action', data)
    return true
end

RegisterNUICallback('getPlayers', function(_, cb)
    if not menuOpen then
        cb({ ok = false, players = {}, error = 'The staff menu is closed.' })
        return
    end
    TriggerServerEvent('cc_admin:server:requestPlayers')
    cb({ ok = true, players = dashboardPlayers, message = 'Refreshing player list…' })
end)

RegisterNUICallback('getResources', function(_, cb)
    if not menuOpen then
        cb({ ok = false, error = 'The staff menu is closed.' })
        return
    end
    TriggerServerEvent('cc_admin:server:requestResources')
    cb({ ok = true, message = 'Refreshing resource list…' })
end)

RegisterNUICallback('resourceAction', function(data, cb)
    if not menuOpen or type(data) ~= 'table' or type(data.resource) ~= 'string' or type(data.action) ~= 'string' then
        cb({ ok = false, error = 'Invalid resource request.' })
        return
    end
    TriggerServerEvent('cc_admin:server:resourceAction', data.resource, data.action)
    cb({ ok = true, message = 'Resource action sent for server validation.' })
end)

RegisterNUICallback('getReports', function(_, cb)
    if not menuOpen then cb({ ok = false, error = 'The staff menu is closed.' }); return end
    TriggerServerEvent('cc_admin:server:requestReports')
    cb({ ok = true, message = 'Refreshing reports…' })
end)

RegisterNUICallback('reportAction', function(data, cb)
    if not menuOpen or type(data) ~= 'table' then cb({ ok = false, error = 'Invalid report request.' }); return end
    TriggerServerEvent('cc_admin:server:reportAction', data.id, data.status)
    cb({ ok = true, message = 'Report action sent for server validation.' })
end)

RegisterNUICallback('toggleSelf', function(data, cb)
    local map = { noclip = 'toggle_noclip', godmode = 'toggle_godmode', invisible = 'toggle_invisible', blips = 'toggle_blips', ammo = 'toggle_ammo' }
    local action = type(data) == 'table' and map[data.toggle] or nil
    if not action or not requestStaffAction(action) then
        cb({ ok = false, error = 'Unknown staff toggle.' })
        return
    end
    cb({ ok = true, message = 'Toggle request sent.' })
end)

RegisterNUICallback('selfAction', function(data, cb)
    if type(data) ~= 'table' then cb({ ok = false, error = 'Invalid request.' }); return end
    if data.action == 'coords' then
        local ped = PlayerPedId()
        local coords = GetEntityCoords(ped)
        local heading = GetEntityHeading(ped)
        cb({ ok = true, coords = ('vector4(%.3f, %.3f, %.3f, %.2f)'):format(coords.x, coords.y, coords.z, heading), message = 'Coordinates copied.' })
        return
    end
    local map = { heal = 'heal_self', tpm = 'tp_waypoint' }
    local action = map[data.action]
    if not action or not requestStaffAction(action) then cb({ ok = false, error = 'Unknown self action.' }); return end
    cb({ ok = true, message = 'Action request sent.' })
end)

RegisterNUICallback('playerAction', function(data, cb)
    if type(data) ~= 'table' then cb({ ok = false, error = 'Invalid player action.' }); return end
    local map = { teleport_to = 'goto_player', bring = 'bring_player', heal = 'heal_player', revive = 'revive_player', freeze = 'freeze_player', spectate = 'spectate_player', warn = 'warn_player', ban = 'ban_player', give_money = 'give_money', set_group = 'set_group', kick = 'kick_player' }
    local action = map[data.action]
    if not action then cb({ ok = false, error = 'Unknown player action.' }); return end
    local targetId = tonumber(data.targetId)
    if not targetId or targetId < 1 or targetId % 1 ~= 0 then cb({ ok = false, error = 'Invalid target player.' }); return end
    data.targetId = targetId
    if not requestStaffAction(action, data) then cb({ ok = false, error = 'Could not send player action.' }); return end
    cb({ ok = true, message = 'Player action sent; the server will validate it.' })
end)

RegisterNUICallback('vehicleAction', function(data, cb)
    if type(data) ~= 'table' then cb({ ok = false, error = 'Invalid vehicle action.' }); return end
    if data.action == 'spawn' then
        if not requestStaffAction('spawn_vehicle', { model = data.model }) then cb({ ok = false, error = 'Could not send vehicle action.' }); return end
    elseif data.action == 'repair' then
        requestStaffAction('repair_vehicle')
    elseif data.action == 'delete' then
        requestStaffAction('delete_vehicle')
    else
        cb({ ok = false, error = 'Unknown vehicle action.' })
        return
    end
    cb({ ok = true, message = 'Vehicle action sent; the server will validate it.' })
end)

RegisterNUICallback('announce', function(data, cb)
    if type(data) ~= 'table' or type(data.message) ~= 'string' then cb({ ok = false, error = 'Enter an announcement.' }); return end
    requestStaffAction('announce', { message = data.message })
    cb({ ok = true, message = 'Announcement request sent.' })
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    stopping = true
    closeMenu()
    if noclipEnabled then toggleNoclip(false) end
    blipsEnabled = false
    for _, blip in pairs(playerBlips) do if DoesBlipExist(blip) then RemoveBlip(blip) end end
    playerBlips = {}
    local ped = PlayerPedId()
    if ped ~= 0 and DoesEntityExist(ped) then
        SetEntityInvincible(ped, false)
        SetEntityVisible(ped, true, false)
        FreezeEntityPosition(ped, false)
        SetPedInfiniteAmmoClip(ped, false)
    end
    if spectatingServerId then
        NetworkSetInSpectatorMode(false, ped)
        spectatingServerId = nil
    end
end)
