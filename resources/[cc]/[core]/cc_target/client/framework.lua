-- Framework / inventory bridges. These only feed `groups` and `items` filtering on options.
-- Supported: cc_core (Capital Creed), ox_inventory, ESX, QBCore (qb-core), Qbox (qbx_core), ND_Core.
-- Whatever is running is detected automatically, in any start order.
Target = Target or {}

local utils = Target.utils
local playerItems = utils.getItems()

local usingOxInventory = false
local bridged = {}

---------------------------------------------------------------------
-- ox_inventory (item counts)
---------------------------------------------------------------------

local function bridgeOxInventory()
    if usingOxInventory or not utils.hasExport('ox_inventory.Items') then return end

    usingOxInventory = true

    setmetatable(playerItems, {
        __index = function(self, index)
            local count = exports.ox_inventory:Search('count', index) or 0
            rawset(self, index, count)

            return count
        end
    })

    for k in pairs(playerItems) do
        playerItems[k] = nil
    end

    AddEventHandler('ox_inventory:itemCount', function(name, count)
        playerItems[name] = count
    end)
end

---------------------------------------------------------------------
-- ESX
---------------------------------------------------------------------

local function bridgeESX()
    local ESX = exports.es_extended:getSharedObject()
    local groups = { 'job', 'job2' }
    local playerGroups = {}

    local function setPlayerData(playerData)
        for k in pairs(playerGroups) do playerGroups[k] = nil end
        if not usingOxInventory then
            for k in pairs(playerItems) do playerItems[k] = nil end
        end

        for i = 1, #groups do
            local data = playerData[groups[i]]

            if data then
                playerGroups[groups[i]] = data
            end
        end

        if usingOxInventory or not playerData.inventory then return end

        for _, v in pairs(playerData.inventory) do
            if v.count > 0 then
                playerItems[v.name] = v.count
            end
        end
    end

    if ESX.PlayerLoaded then
        setPlayerData(ESX.PlayerData)
    end

    RegisterNetEvent('esx:playerLoaded', function(data)
        if source == '' then return end
        setPlayerData(data)
    end)

    RegisterNetEvent('esx:setJob', function(job)
        if source == '' then return end
        playerGroups.job = job
    end)

    RegisterNetEvent('esx:setJob2', function(job)
        if source == '' then return end
        playerGroups.job2 = job
    end)

    RegisterNetEvent('esx:addInventoryItem', function(name, count)
        if usingOxInventory then return end
        playerItems[name] = count
    end)

    RegisterNetEvent('esx:removeInventoryItem', function(name, count)
        if usingOxInventory then return end
        playerItems[name] = count
    end)

    function utils.hasPlayerGotGroup(filter)
        local _type = type(filter)

        for i = 1, #groups do
            local data = playerGroups[groups[i]]

            if data then
                if _type == 'string' then
                    if filter == data.name then return true end
                elseif _type == 'table' then
                    if table.type(filter) == 'hash' then
                        for name, grade in pairs(filter) do
                            if data.name == name and grade <= data.grade then
                                return true
                            end
                        end
                    else
                        for j = 1, #filter do
                            if data.name == filter[j] then return true end
                        end
                    end
                end
            end
        end

        return false
    end
end

---------------------------------------------------------------------
-- QBCore
---------------------------------------------------------------------

local function bridgeQBCore()
    local QBCore = exports['qb-core']:GetCoreObject()
    local playerGroups = {}

    local function setPlayerData(data)
        for k in pairs(playerGroups) do playerGroups[k] = nil end

        if not data then return end

        local job, gang = data.job, data.gang

        if job and job.name then
            playerGroups[job.name] = type(job.grade) == 'table' and (job.grade.level or 0) or job.grade or 0
        end

        if gang and gang.name and gang.name ~= 'none' then
            playerGroups[gang.name] = type(gang.grade) == 'table' and (gang.grade.level or 0) or gang.grade or 0
        end

        if usingOxInventory or not data.items then return end

        for k in pairs(playerItems) do playerItems[k] = nil end

        for _, item in pairs(data.items) do
            local count = item.amount or item.count or 0

            if count > 0 then
                playerItems[item.name] = count
            end
        end
    end

    setPlayerData(QBCore.Functions.GetPlayerData())

    RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
        if source == '' then return end
        setPlayerData(QBCore.Functions.GetPlayerData())
    end)

    RegisterNetEvent('QBCore:Player:SetPlayerData', function(data)
        if source == '' then return end
        setPlayerData(data)
    end)

    RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
        if source == '' then return end
        setPlayerData(nil)
    end)

    function utils.hasPlayerGotGroup(filter)
        local _type = type(filter)

        if _type == 'string' then
            return playerGroups[filter] ~= nil
        elseif _type == 'table' then
            if table.type(filter) == 'hash' then
                for name, grade in pairs(filter) do
                    local playerGrade = playerGroups[name]

                    if playerGrade and grade <= playerGrade then
                        return true
                    end
                end
            else
                for i = 1, #filter do
                    if playerGroups[filter[i]] ~= nil then return true end
                end
            end
        end

        return false
    end
end

---------------------------------------------------------------------
-- Qbox
---------------------------------------------------------------------

local function bridgeQbox()
    function utils.hasPlayerGotGroup(filter)
        return exports.qbx_core:HasGroup(filter) and true or false
    end
end

---------------------------------------------------------------------
-- ND_Core
---------------------------------------------------------------------

local function bridgeND()
    local NDCore = exports['ND_Core']
    local player = NDCore:getPlayer()
    local playerGroups = player and player.groups or {}

    RegisterNetEvent('ND:characterLoaded', function(data)
        playerGroups = data.groups or {}
    end)

    RegisterNetEvent('ND:updateCharacter', function(data)
        if source == '' then return end
        playerGroups = data.groups or {}
    end)

    function utils.hasPlayerGotGroup(filter)
        local _type = type(filter)

        if _type == 'string' then
            return playerGroups[filter] ~= nil
        elseif _type == 'table' then
            if table.type(filter) == 'hash' then
                for name, grade in pairs(filter) do
                    local group = playerGroups[name]
                    local playerGrade = group and group.rank

                    if playerGrade and grade <= playerGrade then
                        return true
                    end
                end
            else
                for i = 1, #filter do
                    if playerGroups[filter[i]] ~= nil then return true end
                end
            end
        end

        return false
    end
end

---------------------------------------------------------------------
-- cc_core (Capital Creed permission groups)
---------------------------------------------------------------------

local function bridgeCC()
    local playerGroup
    local permissionCache = {}

    local function setGroup(data)
        local group = type(data) == 'table' and data.group or nil

        if group ~= playerGroup then
            playerGroup = group

            for k in pairs(permissionCache) do
                permissionCache[k] = nil
            end
        end
    end

    setGroup(exports.cc_core:GetPlayerData())

    RegisterNetEvent('cc_core:client:syncPlayerData', function(data)
        if source == '' then return end
        setGroup(data)
    end)

    -- group levels live in cc_core, so ask it once per required group and remember the answer until our group changes
    local function hasPermission(required)
        if not playerGroup or type(required) ~= 'string' then return false end

        local cached = permissionCache[required]

        if cached == nil then
            local ok, result = pcall(function()
                return exports.cc_core:HasPermission(required)
            end)

            cached = ok and result == true
            permissionCache[required] = cached
        end

        return cached
    end

    -- `groups` filters use cc_core's hierarchy: 'admin' matches admin, owner and superadmin.
    -- For { name = grade } tables the grade is ignored, cc_core groups have no grades.
    function utils.hasPlayerGotGroup(filter)
        local _type = type(filter)

        if _type == 'string' then
            return hasPermission(filter)
        elseif _type == 'table' then
            if table.type(filter) == 'hash' then
                for name in pairs(filter) do
                    if hasPermission(name) then return true end
                end
            else
                for i = 1, #filter do
                    if hasPermission(filter[i]) then return true end
                end
            end
        end

        return false
    end
end

---------------------------------------------------------------------
-- detection
---------------------------------------------------------------------

local frameworks = {
    { resource = 'cc_core', export = 'cc_core.GetPlayerData', init = bridgeCC },
    { resource = 'qbx_core', export = 'qbx_core.HasGroup', init = bridgeQbox },
    { resource = 'es_extended', export = 'es_extended.getSharedObject', init = bridgeESX },
    { resource = 'qb-core', export = 'qb-core.GetCoreObject', init = bridgeQBCore },
    { resource = 'ND_Core', export = 'ND_Core.getPlayer', init = bridgeND },
}

local function detect()
    bridgeOxInventory()

    if bridged.framework then return end

    for i = 1, #frameworks do
        local fw = frameworks[i]

        if utils.hasExport(fw.export) then
            local ok, err = pcall(fw.init)

            if ok then
                bridged.framework = fw.resource
            else
                utils.warn(('failed to bridge %s: %s'):format(fw.resource, err))
            end

            return
        end
    end
end

CreateThread(function()
    -- frameworks may start after us, so keep looking for a little while
    for _ = 1, 60 do
        detect()

        if bridged.framework and (usingOxInventory or GetResourceState('ox_inventory') == 'missing') then
            break
        end

        Wait(1000)
    end
end)

AddEventHandler('onClientResourceStart', function(resource)
    if resource == 'ox_inventory' or resource == 'cc_core' or resource == 'qbx_core' or resource == 'es_extended' or resource == 'qb-core'
        or resource == 'ND_Core' then
        SetTimeout(500, detect)
    end
end)
