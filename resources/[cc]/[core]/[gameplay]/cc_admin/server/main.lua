local noclipStates = {}
local godmodeStates = {}
local invisibleStates = {}
local blipsStates = {}
local ammoStates = {}
local frozenStates = {}
local wlVehiclesCache = {}
local wlPackVehiclesCache = {}
local wlPackVehicleIndex = {}
local gameVehicleApprovals = {}
local gameVehicleModels = {}
local auditEntries = {}
local protectedResources = {
    cc_lib = true,
    cc_core = true,
    cc_characters = true,
    cc_admin = true,
    oxmysql = true,
    ox_lib = true,
    ox_inventory = true,
    ox_target = true,
    sessionmanager = true,
    mapmanager = true
}
local stopping = false

local function log(message)
    print(('[cc_admin] %s'):format(tostring(message)))
end

local function loadGameVehicleCatalogue()
    local readOk, raw = pcall(LoadResourceFile, GetCurrentResourceName(), 'server/game_vehicles.json')
    if not readOk or type(raw) ~= 'string' or raw == '' then
        log('GTA vehicle catalogue file could not be read.')
        return
    end

    local decodeOk, entries = pcall(json.decode, raw)
    if not decodeOk or type(entries) ~= 'table' then
        log('GTA vehicle catalogue JSON could not be decoded.')
        return
    end

    for _, vehicle in ipairs(entries) do
        if type(vehicle) == 'table' and type(vehicle.model) == 'string' then
            local model = vehicle.model:lower()
            if model:match('^[%w_]+$') then
                local vehicleType = 'land'
                if vehicle.type == 'air' or vehicle.type == 'sea' then vehicleType = vehicle.type end
                gameVehicleModels[model] = {
                    model = model,
                    label = type(vehicle.label) == 'string' and vehicle.label or model,
                    type = vehicleType
                }
            end
        end
    end
    local count = 0
    for _ in pairs(gameVehicleModels) do count = count + 1 end
    log(('Loaded %d GTA vehicle models for approval.'):format(count))
end

loadGameVehicleCatalogue()

local function loadWLVehicleCatalogue()
    local readOk, raw = pcall(LoadResourceFile, GetCurrentResourceName(), 'server/wl_vehicles.json')
    if not readOk or type(raw) ~= 'string' or raw == '' then
        log('WL-Vehicles catalogue file could not be read.')
        return
    end
    local decodeOk, entries = pcall(json.decode, raw)
    if not decodeOk or type(entries) ~= 'table' then
        log('WL-Vehicles catalogue JSON could not be decoded.')
        return
    end
    for _, vehicle in ipairs(entries) do
        if type(vehicle) == 'table' and type(vehicle.model) == 'string' then
            local model = vehicle.model:lower()
            if model:match('^[%w_%-]+$') then
                wlPackVehicleIndex[#wlPackVehicleIndex + 1] = {
                    model = model,
                    label = type(vehicle.label) == 'string' and vehicle.label or model,
                    type = 'land'
                }
            end
        end
    end
    log(('Loaded %d WL-Vehicles models into the catalogue.'):format(#wlPackVehicleIndex))
end

loadWLVehicleCatalogue()

local function validPlayerId(src)
    return type(src) == 'number' and src > 0 and src % 1 == 0 and GetPlayerName(src) ~= nil
end

local function getPlayerGroup(src)
    local ok, grp = pcall(function()
        return exports.cc_core:GetGroup(src)
    end)
    if ok and type(grp) == 'string' and grp ~= '' then
        return grp
    end
    return 'user'
end

local function hasStaffPermission(src, requiredGroup)
    if not validPlayerId(src) then return false end
    local minGroup = requiredGroup or (CC_ADMIN_CONFIG and CC_ADMIN_CONFIG.MinOpenGroup) or 'moderator'
    local ok, allowed = pcall(function()
        return exports.cc_core:HasPermission(src, minGroup)
    end)
    return ok and allowed == true
end

local function auditLog(src, action, details)
    local rawName = GetPlayerName(src) or 'Unknown'
    local rawDetails = tostring(details or '')
    local cleanNameOk, cleanName = pcall(function() return exports.cc_lib:SanitizeInput(rawName, 64) end)
    local cleanDetailsOk, cleanDetails = pcall(function() return exports.cc_lib:SanitizeInput(rawDetails, 500) end)
    local name = cleanNameOk and type(cleanName) == 'string' and cleanName or rawName:gsub('%c', ' ')
    details = cleanDetailsOk and type(cleanDetails) == 'string' and cleanDetails or rawDetails:gsub('%c', ' ')
    table.insert(auditEntries, 1, {
        actor = name,
        source = src,
        action = tostring(action),
        details = tostring(details or ''),
        time = os.date('%H:%M:%S')
    })
    while #auditEntries > 40 do table.remove(auditEntries) end
    log(('[AUDIT] %s (%d) -> %s | %s'):format(name, src, tostring(action), tostring(details or '')))
    if validPlayerId(src) then
        pcall(function()
            exports.cc_core:RecordAdminAudit(src, tostring(action), tostring(details or ''))
        end)
        TriggerClientEvent('cc_admin:client:receiveAudit', src, auditEntries)
    end
end

local function buildResourceList()
    local result = {}
    local count = type(GetNumResources) == 'function' and GetNumResources() or 0
    for index = 0, count - 1 do
        local name = GetResourceByFindIndex(index)
        if type(name) == 'string' and name ~= '' then
            result[#result + 1] = {
                name = name,
                state = GetResourceState(name),
                protected = protectedResources[name] == true
            }
        end
    end
    table.sort(result, function(a, b) return a.name:lower() < b.name:lower() end)
    return result
end

local function buildVehicleCategories()
    local categories = {}
    local categorized = {}
    categories.game = { label = 'GTA V vehicle approval list', vehicles = {} }
    local packModels = {}
    for _, vehicle in ipairs(wlPackVehiclesCache) do
        if type(vehicle.model) == 'string' then
            packModels[vehicle.model:lower()] = true
        end
    end
    for key, definition in pairs((CC_ADMIN_CONFIG and CC_ADMIN_CONFIG.VehicleCategories) or {}) do
        if key == 'game' then
            categories.game.label = definition.label or categories.game.label
        else
            categories[key] = { label = definition.label or key, vehicles = {} }
        end
        for _, vehicle in ipairs(definition.vehicles or {}) do
            local item = {
                label = tostring(vehicle.label or vehicle.model),
                model = tostring(vehicle.model or ''):lower(),
                type = tostring(vehicle.type or key),
                image = type(vehicle.image) == 'string' and vehicle.image or nil
            }
            if item.model ~= '' then
                if gameVehicleModels[item.model] then
                    item.approved = gameVehicleApprovals[item.model] == true
                    categories.game.vehicles[#categories.game.vehicles + 1] = item
                    categorized['game:' .. item.model] = true
                elseif key ~= 'game' and categories[key] then
                    categories[key].vehicles[#categories[key].vehicles + 1] = item
                    categorized[key .. ':' .. item.model] = true
                end
            end
        end
    end

    for model, vehicle in pairs(gameVehicleModels) do
        if not categorized['game:' .. model] then
            categories.game.vehicles[#categories.game.vehicles + 1] = {
                label = tostring(vehicle.label or model),
                model = model,
                type = tostring(vehicle.type or 'land'),
                approved = gameVehicleApprovals[model] == true
            }
            categorized['game:' .. model] = true
        end
    end

    local function addTo(category, vehicle)
        if type(vehicle.model) ~= 'string' then return end
        local model = vehicle.model:lower()
        if gameVehicleModels[model] then
            category = 'game'
            vehicle.approved = gameVehicleApprovals[model] == true
        end
        if not categories[category] then return end
        local key = category .. ':' .. model
        if categorized[key] then return end
        categorized[key] = true
        categories[category].vehicles[#categories[category].vehicles + 1] = {
            label = tostring(vehicle.label or model),
            model = model,
            type = tostring(vehicle.type or category)
        }
    end

    for _, vehicle in ipairs(wlPackVehicleIndex) do
        addTo('wl', vehicle)
    end

    for _, vehicle in ipairs(wlVehiclesCache) do
        local model = tostring(vehicle.model or ''):lower()
        if model ~= '' then
            local lower = model:lower()
            local isAir = lower:find('heli', 1, true) or lower:find('maverick', 1, true)
                or lower:find('polmav', 1, true) or lower:find('buzzard', 1, true)
                or lower:find('frogger', 1, true) or lower:find('npas', 1, true)
            local isSea = lower:find('dinghy', 1, true) or lower:find('predator', 1, true)
                or lower:find('seashark', 1, true) or lower:find('boat', 1, true)
            local isNhs = lower:find('nhs', 1, true) or lower:find('ambulance', 1, true)
                or lower:find('bloodvan', 1, true) or lower:find('las', 1, true)
            local isPolice = lower:find('police', 1, true) or lower:find('btp', 1, true)
                or lower:find('cid', 1, true) or lower:find('ctpopo', 1, true)
                or lower:find('cvu', 1, true) or lower:find('ert', 1, true)
                or lower:find('tsg', 1, true) or lower:find('traffic', 1, true)
                or lower:find('eod', 1, true) or lower:find('soco', 1, true)
                or lower:find('polmav', 1, true) or lower:find('prisonlorry', 1, true)

            local vehicleType = isAir and 'air' or (isSea and 'sea' or (isNhs and 'nhs' or (isPolice and 'police' or 'land')))
            if packModels[model] then
                addTo('wl', { label = vehicle.label or model, model = model, type = vehicleType })
            end

            if isAir then addTo('air', vehicle)
            elseif isSea then addTo('sea', vehicle)
            else addTo('land', vehicle) end
            if isNhs then addTo('nhs', vehicle) end
            if isPolice then addTo('police', vehicle) end
        end
    end

    local categoryImages = {
        land = 'vehicles/land.jpg',
        air = 'vehicles/air.jpg',
        sea = 'vehicles/sea.jpg',
        nhs = 'vehicles/nhs.jpg',
        police = 'vehicles/police.jpg'
    }
    for key, definition in pairs(categories) do
        for _, vehicle in ipairs(definition.vehicles) do
            vehicle.image = categoryImages[vehicle.type] or categoryImages[key] or categoryImages.land
            vehicle.imageLabel = 'Real vehicle photo - category reference'
        end
    end

    for _, definition in pairs(categories) do
        table.sort(definition.vehicles, function(a, b)
            return a.label:lower() < b.label:lower()
        end)
    end
    return categories
end

local function notify(src, message, kind)
    pcall(function()
        exports.cc_lib:Notify(src, message, kind or 'inform')
    end)
end

local function scanWhitelistedVehicles()
    local list = {}
    local packList = {}
    local seen = {}
    local packSeen = {}
    local packAllowed = {}

    if CC_ADMIN_CONFIG then
        local configured = {}
        for _, entry in ipairs(CC_ADMIN_CONFIG.QuickVehicles or {}) do configured[#configured + 1] = entry end
        for _, entry in ipairs(CC_ADMIN_CONFIG.WhitelistedVehicles or {}) do configured[#configured + 1] = entry end
        for _, entry in ipairs(configured) do
            if type(entry) == 'table' and type(entry.model) == 'string' and entry.model ~= '' then
                local key = entry.model:lower()
                if not seen[key] then
                    seen[key] = true
                    list[#list + 1] = {
                        label = tostring(entry.label or entry.model),
                        model = key
                    }
                end
            end
        end
    end

    for _, packVehicle in ipairs(wlPackVehicleIndex) do
        local rawModel = packVehicle.model
        if type(rawModel) == 'string' and rawModel:match('^[%w_%-]+$') then
            local model = rawModel:lower()
            packAllowed[model] = true
            if not packSeen[model] then
                packSeen[model] = true
                packList[#packList + 1] = { label = packVehicle.label or rawModel, model = model }
            end
            if not seen[model] then
                seen[model] = true
                list[#list + 1] = { label = packVehicle.label or rawModel, model = model }
            end
        end
    end

    for model in pairs(gameVehicleApprovals) do
        if gameVehicleModels[model] and not seen[model] then
            seen[model] = true
            list[#list + 1] = { label = gameVehicleModels[model].label or model, model = model }
        end
    end

    local okPath, resPath = pcall(function()
        return GetResourcePath(GetCurrentResourceName())
    end)
    if okPath and type(resPath) == 'string' and resPath ~= '' then
        local normalized = resPath:gsub('\\', '/')
        local resourcesRoot = normalized:match('^(.-/resources)/')
        if resourcesRoot then
            local wlPath = resourcesRoot .. '/[assets]/WL-Vehicles'
            local isWindows = resPath:find('\\') ~= nil
            local cmd = isWindows
                and ('dir /b /s "' .. wlPath:gsub('/', '\\') .. '\\*.yft" 2>nul')
                or ('find "' .. wlPath .. '" -type f -name "*.yft" 2>/dev/null')
            local okPop, pipe = pcall(io.popen, cmd)
            if okPop and pipe then
                for line in pipe:lines() do
                    local filename = line:match('([^/\\]+)%.yft$')
                    if filename and not filename:find('_hi$') and packAllowed[filename:lower()] then
                        local model = filename:lower()
                        if not seen[model] then
                            seen[model] = true
                            list[#list + 1] = {
                                label = filename,
                                model = model
                            }
                        end
                        if not packSeen[model] then
                            packSeen[model] = true
                            packList[#packList + 1] = { label = filename, model = model }
                        end
                    end
                end
                pcall(function() pipe:close() end)
            end
        end
    end

    table.sort(list, function(a, b)
        return tostring(a.label):lower() < tostring(b.label):lower()
    end)

    wlVehiclesCache = list
    wlPackVehiclesCache = packList
    table.sort(wlPackVehiclesCache, function(a, b)
        return a.model < b.model
    end)
    log(('Indexed %d WL-Vehicles pack models (%d total spawn-allowlisted)'):format(#wlPackVehiclesCache, #wlVehiclesCache))
end

local function loadGameVehicleApprovals()
    gameVehicleApprovals = {}
    local ok, saved = pcall(GetResourceKvpString, 'cc_admin_game_vehicle_approvals')
    if not ok or type(saved) ~= 'string' or saved == '' then return end
    local decodedOk, decoded = pcall(json.decode, saved)
    if not decodedOk or type(decoded) ~= 'table' then
        log('Saved game-vehicle approvals could not be read; treating all as pending.')
        return
    end
    for model, approved in pairs(decoded) do
        if type(model) == 'string' and approved == true and gameVehicleModels[model] then
            gameVehicleApprovals[model] = true
        end
    end
end

local function buildOnlinePlayers()
    local result = {}
    local players = GetPlayers()
    for i = 1, #players do
        local src = tonumber(players[i])
        if src and validPlayerId(src) then
            local charName = 'No Character'
            local cash = 0
            local bank = 0

            local okChar, charData = pcall(function()
                return exports.cc_characters:GetActiveCharacter(src)
            end)
            if okChar and type(charData) == 'table' then
                charName = ('%s %s'):format(tostring(charData.first_name or ''), tostring(charData.last_name or '')):gsub('^%s+', ''):gsub('%s+$', '')
                if charName == '' then charName = 'No Character' end
            end

            local okCash, cVal = pcall(function() return exports.cc_core:GetMoney(src, 'cash') end)
            if okCash and type(cVal) == 'number' then cash = cVal end

            local okBank, bVal = pcall(function() return exports.cc_core:GetMoney(src, 'bank') end)
            if okBank and type(bVal) == 'number' then bank = bVal end

            result[#result + 1] = {
                id = src,
                name = GetPlayerName(src) or ('Player ' .. src),
                characterName = charName,
                group = getPlayerGroup(src),
                cash = cash,
                bank = bank,
                frozen = frozenStates[src] == true
            }
        end
    end
    table.sort(result, function(a, b) return a.id < b.id end)
    return result
end

RegisterNetEvent('cc_admin:server:requestDashboard', function()
    local src = source
    if not validPlayerId(src) then return end

    local grp = getPlayerGroup(src)
    if not hasStaffPermission(src) then
        log(('Denied dashboard request from source %d (group=%s)'):format(src, grp))
        notify(src, 'You are not authorised to access the staff menu.', 'error')
        return
    end

    local auditOk, persistedAudit = pcall(function() return exports.cc_core:GetAdminAudit(src) end)
    local payload = {
        ok = true,
        selfId = src,
        selfGroup = grp,
        group = grp,
        currencySymbol = (CC_ADMIN_CONFIG and CC_ADMIN_CONFIG.CurrencySymbol) or '£',
        players = buildOnlinePlayers(),
        wlVehicles = wlVehiclesCache,
        quickVehicles = (CC_ADMIN_CONFIG and CC_ADMIN_CONFIG.QuickVehicles) or {},
        vehicleCategories = buildVehicleCategories(),
        groups = (CC_ADMIN_CONFIG and CC_ADMIN_CONFIG.Groups) or { 'user', 'mod', 'admin' },
        resources = buildResourceList(),
        audit = auditOk and type(persistedAudit) == 'table' and persistedAudit or auditEntries,
        serverName = GetConvar('sv_hostname', 'Capital Creed RP'),
        state = {
            noclip = noclipStates[src] == true,
            godmode = godmodeStates[src] == true,
            invisible = invisibleStates[src] == true,
            blips = blipsStates[src] == true,
            ammo = ammoStates[src] == true
        }
    }
    payload.states = payload.state

    log(('Sending dashboard to source %d (group=%s, wl=%d)'):format(src, grp, #wlVehiclesCache))
    TriggerClientEvent('cc_admin:client:receiveDashboard', src, payload)
end)

RegisterNetEvent('cc_admin:server:requestPlayers', function()
    local src = source
    if not validPlayerId(src) or not hasStaffPermission(src) then return end
    TriggerClientEvent('cc_admin:client:receivePlayers', src, buildOnlinePlayers())
end)

RegisterNetEvent('cc_admin:server:requestResources', function()
    local src = source
    if not validPlayerId(src) or not hasStaffPermission(src, 'admin') then return end
    TriggerClientEvent('cc_admin:client:receiveResources', src, buildResourceList())
end)

RegisterNetEvent('cc_admin:server:resourceAction', function(resourceName, action)
    local src = source
    if not validPlayerId(src) or not hasStaffPermission(src, 'admin') then return end
    if type(resourceName) ~= 'string' or #resourceName > 64 or not resourceName:match('^[%w_-]+$') then
        notify(src, 'Invalid resource name.', 'error')
        return
    end
    if action ~= 'start' and action ~= 'stop' and action ~= 'restart' then
        notify(src, 'Invalid resource action.', 'error')
        return
    end
    if protectedResources[resourceName] then
        notify(src, 'Core resources are protected from in-game control.', 'error')
        return
    end

    local found = false
    for _, resource in ipairs(buildResourceList()) do
        if resource.name == resourceName then found = true break end
    end
    if not found then
        notify(src, 'Resource is not currently available.', 'error')
        return
    end

    auditLog(src, 'resource_' .. action, resourceName)
    ExecuteCommand(('%s %s'):format(action, resourceName))
    notify(src, ('Sent %s for %s.'):format(action, resourceName), 'success')
    SetTimeout(500, function()
        if validPlayerId(src) then
            TriggerClientEvent('cc_admin:client:receiveResources', src, buildResourceList())
        end
    end)
end)

RegisterNetEvent('cc_admin:server:requestReports', function()
    local src = source
    if not validPlayerId(src) or not hasStaffPermission(src, 'moderator') then return end
    local ok, reports = pcall(function() return exports.cc_core:GetOpenReports(src) end)
    if not ok or type(reports) ~= 'table' then
        notify(src, 'Could not load staff reports from cc_core.', 'error')
        return
    end
    TriggerClientEvent('cc_admin:client:receiveReports', src, reports)
end)

RegisterNetEvent('cc_admin:server:reportAction', function(reportId, status)
    local src = source
    if not validPlayerId(src) or not hasStaffPermission(src, 'moderator') then return end
    reportId = tonumber(reportId)
    if not reportId or reportId % 1 ~= 0 or reportId < 1 or (status ~= 'claimed' and status ~= 'resolved') then
        notify(src, 'Invalid report action.', 'error')
        return
    end
    local ok, changed, err = pcall(function() return exports.cc_core:SetReportStatus(src, reportId, status) end)
    if not ok or changed ~= true then
        notify(src, ('Report update failed: %s'):format(tostring(ok and err or changed)), 'error')
        return
    end
    auditLog(src, 'report_' .. status, ('report=%d'):format(reportId))
    notify(src, ('Report #%d %s.'):format(reportId, status), 'success')
    local listOk, reports = pcall(function() return exports.cc_core:GetOpenReports(src) end)
    if listOk and type(reports) == 'table' then TriggerClientEvent('cc_admin:client:receiveReports', src, reports) end
end)

local actionPermissionKey = {
    toggle_noclip = 'noclip',
    toggle_godmode = 'godmode',
    toggle_invisible = 'invisible',
    toggle_blips = 'blips_names',
    toggle_ammo = 'infinite_ammo',
    heal_self = 'heal_self',
    tp_waypoint = 'teleport_wp',
    goto_player = 'goto_player',
    bring_player = 'bring_player',
    freeze_player = 'freeze_player',
    heal_player = 'heal_player',
    revive_player = 'revive_player',
    kick_player = 'kick_player',
    give_money = 'give_money',
    set_group = 'set_group',
    spawn_vehicle = 'spawn_vehicle',
    approve_vehicle = 'approve_vehicle',
    repair_vehicle = 'repair_vehicle',
    delete_vehicle = 'delete_vehicle',
    announce = 'announce',
    warn_player = 'warn_player',
    ban_player = 'ban_player',
    spectate_player = 'spectate_player'
}

RegisterNetEvent('cc_admin:server:action', function(data)
    local src = source
    if not validPlayerId(src) or type(data) ~= 'table' or type(data.action) ~= 'string' then return end
    local action = data.action
    local permissionKey = actionPermissionKey[action]
    if not permissionKey then
        notify(src, 'Unknown staff action.', 'error')
        return
    end

    local requiredGroup = CC_ADMIN_CONFIG and CC_ADMIN_CONFIG.Permissions and CC_ADMIN_CONFIG.Permissions[permissionKey]
    if type(requiredGroup) ~= 'string' then
        log(('Denied unconfigured action %s from source %d'):format(action, src))
        notify(src, 'This staff action is not configured.', 'error')
        return
    end

    if not hasStaffPermission(src, requiredGroup) then
        notify(src, 'You do not have permission for this staff action.', 'error')
        return
    end

    if action == 'toggle_noclip' then
        noclipStates[src] = not noclipStates[src]
        auditLog(src, action, tostring(noclipStates[src]))
        TriggerClientEvent('cc_admin:client:applySelfAction', src, 'noclip', noclipStates[src])
        return
    elseif action == 'toggle_godmode' then
        godmodeStates[src] = not godmodeStates[src]
        auditLog(src, action, tostring(godmodeStates[src]))
        TriggerClientEvent('cc_admin:client:applySelfAction', src, 'godmode', godmodeStates[src])
        return
    elseif action == 'toggle_invisible' then
        invisibleStates[src] = not invisibleStates[src]
        auditLog(src, action, tostring(invisibleStates[src]))
        TriggerClientEvent('cc_admin:client:applySelfAction', src, 'invisible', invisibleStates[src])
        return
    elseif action == 'toggle_blips' then
        blipsStates[src] = not blipsStates[src]
        auditLog(src, action, tostring(blipsStates[src]))
        TriggerClientEvent('cc_admin:client:applySelfAction', src, 'blips', blipsStates[src])
        return
    elseif action == 'toggle_ammo' then
        ammoStates[src] = not ammoStates[src]
        auditLog(src, action, tostring(ammoStates[src]))
        TriggerClientEvent('cc_admin:client:applySelfAction', src, 'ammo', ammoStates[src])
        return
    elseif action == 'heal_self' then
        auditLog(src, action, 'self')
        TriggerClientEvent('cc_admin:client:applySelfAction', src, 'heal')
        return
    elseif action == 'tp_waypoint' then
        auditLog(src, action, 'waypoint')
        TriggerClientEvent('cc_admin:client:applySelfAction', src, 'tpm')
        return
    elseif action == 'spawn_vehicle' then
        local model = tostring(data.model or ''):gsub('[^%w_%-]', '')
        if model == '' or #model > 48 then
            notify(src, 'Enter a valid vehicle model name.', 'error')
            return
        end
        local modelKey = model:lower()
        local isGameVehicle = gameVehicleModels[modelKey] ~= nil
        local allowed = isGameVehicle and gameVehicleApprovals[modelKey] == true
        if not isGameVehicle then
            for _, vehicle in ipairs(wlVehiclesCache) do
                if vehicle.model == modelKey then allowed = true break end
            end
        end
        if not allowed then
            notify(src, 'That vehicle model is not on the staff allowlist.', 'error')
            return
        end
        auditLog(src, action, model)
        TriggerClientEvent('cc_admin:client:spawnVehicle', src, model)
        return
    elseif action == 'approve_vehicle' then
        local model = type(data.model) == 'string' and data.model:lower() or ''
        if not gameVehicleModels[model] or type(data.approved) ~= 'boolean' then
            notify(src, 'Choose a valid GTA vehicle and approval state.', 'error')
            return
        end
        local previous = gameVehicleApprovals[model]
        if data.approved then gameVehicleApprovals[model] = true else gameVehicleApprovals[model] = nil end
        local saved, saveErr = pcall(function()
            SetResourceKvp('cc_admin_game_vehicle_approvals', json.encode(gameVehicleApprovals))
        end)
        if not saved then
            gameVehicleApprovals[model] = previous
            notify(src, 'Could not save vehicle approval: ' .. tostring(saveErr), 'error')
            return
        end
        auditLog(src, data.approved and 'approve_vehicle' or 'revoke_vehicle_approval', model)
        notify(src, ('%s approval for %s.'):format(data.approved and 'Saved' or 'Removed', model), 'success')
        TriggerClientEvent('cc_admin:client:updateVehicleCatalog', src, buildVehicleCategories())
        return
    elseif action == 'repair_vehicle' then
        auditLog(src, action, 'repair')
        TriggerClientEvent('cc_admin:client:vehicleAction', src, 'repair')
        return
    elseif action == 'delete_vehicle' then
        auditLog(src, action, 'delete')
        TriggerClientEvent('cc_admin:client:vehicleAction', src, 'delete')
        return
    elseif action == 'announce' then
        local msg = tostring(data.message or ''):gsub('^%s+', ''):gsub('%s+$', '')
        if msg == '' or #msg > 240 then
            notify(src, 'Announcement must be between 1 and 240 characters.', 'error')
            return
        end
        auditLog(src, action, msg)
        local players = GetPlayers()
        for i = 1, #players do
            local target = tonumber(players[i])
            if target then
                notify(target, ('[STAFF ANNOUNCEMENT] %s'):format(msg), 'inform')
            end
        end
        return
    end

    local targetId = tonumber(data.targetId)
    if not targetId or not validPlayerId(targetId) then
        notify(src, 'Target player is no longer online.', 'error')
        return
    end

    if action == 'warn_player' then
        local reason = tostring(data.reason or ''):sub(1, 255)
        local ok, added, err = pcall(function() return exports.cc_core:AddWarning(src, targetId, reason) end)
        if not ok or added ~= true then
            notify(src, ('Warning failed: %s'):format(tostring(ok and err or added)), 'error')
            return
        end
        auditLog(src, action, ('target=%d reason=%s'):format(targetId, reason))
        notify(src, ('Warning sent to player %d.'):format(targetId), 'success')
    elseif action == 'ban_player' then
        local reason = tostring(data.reason or ''):sub(1, 255)
        local durationHours = tonumber(data.durationHours) or 0
        local ok, banned, err = pcall(function() return exports.cc_core:BanPlayer(src, targetId, reason, durationHours) end)
        if not ok or banned ~= true then
            notify(src, ('Ban failed: %s'):format(tostring(ok and err or banned)), 'error')
            return
        end
        auditLog(src, action, ('target=%d durationHours=%d reason=%s'):format(targetId, durationHours, reason))
        notify(src, ('Player %d was banned.'):format(targetId), 'success')
    elseif action == 'spectate_player' then
        auditLog(src, action, ('target=%d'):format(targetId))
        TriggerClientEvent('cc_admin:client:applySelfAction', src, 'spectate', targetId)
    elseif action == 'revive_player' then
        local characterOk, character = pcall(function()
            return exports.cc_characters:GetActiveCharacter(targetId)
        end)
        local targetPed = GetPlayerPed(targetId)
        if not characterOk or type(character) ~= 'table' then
            notify(src, 'That player has no active character to revive.', 'error')
            return
        end
        if not targetPed or targetPed == 0 or not DoesEntityExist(targetPed) then
            notify(src, 'The character ped is not available right now.', 'error')
            return
        end

        auditLog(src, action, ('target=%d character=%s %s'):format(
            targetId,
            tostring(character.first_name or ''),
            tostring(character.last_name or '')
        ))
        TriggerClientEvent('cc_admin:client:applySelfAction', targetId, 'revive_character')
        notify(src, ('Revive request sent for %s (ID %d).'):format(GetPlayerName(targetId) or 'player', targetId), 'success')
    elseif action == 'heal_player' then
        auditLog(src, action, ('target=%d'):format(targetId))
        TriggerClientEvent('cc_admin:client:applySelfAction', targetId, 'heal')
        notify(src, ('Healed player %d.'):format(targetId), 'success')
    elseif action == 'goto_player' then
        local targetPed = GetPlayerPed(targetId)
        if targetPed and targetPed ~= 0 and DoesEntityExist(targetPed) then
            local coords = GetEntityCoords(targetPed)
            auditLog(src, action, ('target=%d'):format(targetId))
            TriggerClientEvent('cc_admin:client:applySelfAction', src, 'teleport', { x = coords.x, y = coords.y, z = coords.z })
        end
    elseif action == 'bring_player' then
        local staffPed = GetPlayerPed(src)
        if staffPed and staffPed ~= 0 and DoesEntityExist(staffPed) then
            local coords = GetEntityCoords(staffPed)
            auditLog(src, action, ('target=%d'):format(targetId))
            TriggerClientEvent('cc_admin:client:applySelfAction', targetId, 'teleport', { x = coords.x, y = coords.y, z = coords.z })
            notify(src, ('Brought player %d to your location.'):format(targetId), 'success')
        end
    elseif action == 'freeze_player' then
        frozenStates[targetId] = not frozenStates[targetId]
        auditLog(src, action, ('target=%d state=%s'):format(targetId, tostring(frozenStates[targetId])))
        TriggerClientEvent('cc_admin:client:applySelfAction', targetId, 'freeze', frozenStates[targetId])
        notify(src, ('Player %d %s.'):format(targetId, frozenStates[targetId] and 'frozen' or 'unfrozen'), 'success')
    elseif action == 'give_money' then
        local account = tostring(data.account or 'cash')
        local amount = tonumber(data.amount)
        local maxGrant = tonumber(CC_ADMIN_CONFIG and CC_ADMIN_CONFIG.MaxMoneyGrant) or 0
        if (account ~= 'cash' and account ~= 'bank') or not amount or amount ~= amount or amount <= 0 or amount > maxGrant then
            notify(src, 'Enter a valid GBP amount.', 'error')
            return
        end
        local ok, err = exports.cc_core:AddMoney(targetId, account, amount, ('Staff grant by %s'):format(GetPlayerName(src) or src))
        if ok then
            auditLog(src, action, ('target=%d account=%s amount=%.2f'):format(targetId, account, amount))
            notify(src, ('Granted £%.2f (%s) to player %d.'):format(amount, account, targetId), 'success')
            notify(targetId, ('Staff granted you £%.2f (%s).'):format(amount, account), 'success')
        else
            notify(src, ('Failed to grant money: %s'):format(tostring(err)), 'error')
        end
    elseif action == 'set_group' then
        local group = tostring(data.group or '')
        local validGroup = false
        for _, allowedGroup in ipairs(CC_ADMIN_CONFIG.Groups or {}) do
            if allowedGroup == group then validGroup = true break end
        end
        if not validGroup then
            notify(src, 'Select a valid permission group.', 'error')
            return
        end
        local ok, err = exports.cc_core:SetGroup(targetId, group)
        if ok then
            auditLog(src, action, ('target=%d group=%s'):format(targetId, group))
            notify(src, ('Updated player %d group to %s.'):format(targetId, group), 'success')
        else
            notify(src, ('Failed to update group: %s'):format(tostring(err)), 'error')
        end
    elseif action == 'kick_player' then
        local reason = tostring(data.reason or 'Kicked by Capital Creed staff.'):sub(1, 180)
        auditLog(src, action, ('target=%d reason=%s'):format(targetId, reason))
        DropPlayer(targetId, reason)
        notify(src, ('Kicked player %d.'):format(targetId), 'success')
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    noclipStates[src] = nil
    godmodeStates[src] = nil
    invisibleStates[src] = nil
    blipsStates[src] = nil
    ammoStates[src] = nil
    frozenStates[src] = nil
end)

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    stopping = false
    loadGameVehicleApprovals()
    scanWhitelistedVehicles()
    local gameCount = 0
    for _ in pairs(gameVehicleModels) do gameCount = gameCount + 1 end
    log(('admin service ready; %d GTA models in approval catalogue'):format(gameCount))
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    stopping = true
    noclipStates = {}
    godmodeStates = {}
    invisibleStates = {}
    blipsStates = {}
    ammoStates = {}
    frozenStates = {}
end)
