Target = Target or {}

local utils = Target.utils
local state = Target.state
local zones = Target.zones

local api = {}
Target.api = api

local invoker = utils.invoker

-- Everything added to `api` is also published as an export.
setmetatable(api, {
    __newindex = function(self, index, value)
        rawset(self, index, value)
        exports(index, value)
    end
})

---@param variable string
---@param expected string
---@param received string
local function typeError(variable, expected, received)
    error(("expected %s to have type '%s' (received %s)"):format(variable, expected, received))
end

---Accepts a single option or an array of options, always returns an array.
---@param options table
---@return table[]
local function checkOptions(options)
    local optionsType = type(options)

    if optionsType ~= 'table' then
        typeError('options', 'table', optionsType)
    end

    local tableType = table.type(options)

    if tableType == 'hash' and options.label then
        options = { options }
    elseif tableType ~= 'array' then
        typeError('options', 'array', ('%s table'):format(tableType))
    end

    return options
end

---@param data table
---@return table[]
local function prepareZoneOptions(data)
    data.resource = invoker()
    data.options = checkOptions(data.options)

    for i = 1, #data.options do
        data.options[i].resource = data.options[i].resource or data.resource
    end

    return data.options
end

---@param data table
---@return number
function api.addPolyZone(data)
    if data.debug then utils.warn('Creating new PolyZone with debug enabled.') end

    prepareZoneOptions(data)

    return zones.poly(data).id
end

---@param data table
---@return number
function api.addBoxZone(data)
    if data.debug then utils.warn('Creating new BoxZone with debug enabled.') end

    prepareZoneOptions(data)

    return zones.box(data).id
end

---@param data table
---@return number
function api.addSphereZone(data)
    if data.debug then utils.warn('Creating new SphereZone with debug enabled.') end

    prepareZoneOptions(data)

    return zones.sphere(data).id
end

---@param id number | string zone id or name
---@return boolean
function api.zoneExists(id)
    local all = zones.getAll()

    if type(id) == 'number' then
        return all[id] ~= nil
    elseif type(id) == 'string' then
        for _, zone in pairs(all) do
            if zone.name == id then return true end
        end
    end

    return false
end

---@param id number | string zone id or name
---@param suppressWarning boolean?
function api.removeZone(id, suppressWarning)
    local all = zones.getAll()

    if type(id) == 'string' then
        local found = false

        for _, zone in pairs(all) do
            if zone.name == id then
                found = true
                zone:remove()
            end
        end

        if found then return end
    elseif all[id] then
        return all[id]:remove()
    end

    if suppressWarning then return end

    utils.warn(('attempted to remove a zone that does not exist (id: %s)'):format(id))
end

---@param target table[]
---@param remove string | string[]
---@param resource string
---@param showWarning? boolean
local function removeTarget(target, remove, resource, showWarning)
    if type(remove) ~= 'table' then remove = { remove } end

    for i = #target, 1, -1 do
        local option = target[i]

        if option.resource == resource then
            for j = #remove, 1, -1 do
                if option.name == remove[j] then
                    table.remove(target, i)

                    if showWarning then
                        utils.warn(("Replacing existing target option '%s'."):format(option.name))
                    end

                    break
                end
            end
        end
    end
end

---@param target table[]
---@param options table
---@param resource string
local function addTarget(target, options, resource)
    options = checkOptions(options)

    local checkNames = {}

    for i = 1, #options do
        local option = options[i]
        option.resource = resource

        if option.name then
            checkNames[#checkNames + 1] = option.name
        end
    end

    -- re-registering a named option replaces it instead of stacking duplicates
    if checkNames[1] then
        removeTarget(target, checkNames, resource, true)
    end

    local num = #target

    for i = 1, #options do
        num = num + 1
        target[num] = options[i]
    end
end

---@type table[]
local peds = {}

function api.addGlobalPed(options)
    addTarget(peds, options, invoker())
end

function api.removeGlobalPed(options)
    removeTarget(peds, options, invoker())
end

---@type table[]
local vehicles = {}

function api.addGlobalVehicle(options)
    addTarget(vehicles, options, invoker())
end

function api.removeGlobalVehicle(options)
    removeTarget(vehicles, options, invoker())
end

---@type table[]
local objects = {}

function api.addGlobalObject(options)
    addTarget(objects, options, invoker())
end

function api.removeGlobalObject(options)
    removeTarget(objects, options, invoker())
end

---@type table[]
local players = {}

function api.addGlobalPlayer(options)
    addTarget(players, options, invoker())
end

function api.removeGlobalPlayer(options)
    removeTarget(players, options, invoker())
end

---@type table<number, table[]>
local models = {}

---@param arr (number | string) | (number | string)[]
---@param options table
function api.addModel(arr, options)
    if type(arr) ~= 'table' then arr = { arr } end

    local resource = invoker()

    for i = 1, #arr do
        local model = arr[i]
        model = tonumber(model) or joaat(model)

        if not models[model] then
            models[model] = {}
        end

        addTarget(models[model], options, resource)
    end
end

---@param arr (number | string) | (number | string)[]
---@param options? string | string[]
function api.removeModel(arr, options)
    if type(arr) ~= 'table' then arr = { arr } end

    local resource = invoker()

    for i = 1, #arr do
        local model = arr[i]
        model = tonumber(model) or joaat(model)

        if models[model] then
            if options then
                removeTarget(models[model], options, resource)
            end

            if not options or #models[model] == 0 then
                models[model] = nil
            end
        end
    end
end

---@type table<number, table[]>
local entities = {}

---@param arr number | number[] network ids
---@param options table
function api.addEntity(arr, options)
    if type(arr) ~= 'table' then arr = { arr } end

    local resource = invoker()

    for i = 1, #arr do
        local netId = arr[i]

        if NetworkDoesNetworkIdExist(netId) then
            if not entities[netId] then
                entities[netId] = {}

                if not Entity(NetworkGetEntityFromNetworkId(netId)).state.hasTargetOptions then
                    TriggerServerEvent('ox_target:setEntityHasOptions', netId)
                end
            end

            addTarget(entities[netId], options, resource)
        end
    end
end

---@param arr number | number[] network ids
---@param options? string | string[]
function api.removeEntity(arr, options)
    if type(arr) ~= 'table' then arr = { arr } end

    local resource = invoker()

    for i = 1, #arr do
        local netId = arr[i]

        if entities[netId] then
            if options then
                removeTarget(entities[netId], options, resource)
            end

            if not options or #entities[netId] == 0 then
                entities[netId] = nil
            end
        end
    end
end

-- Sent by the server when a networked entity no longer has options (deleted, or state cleared).
RegisterNetEvent('ox_target:removeEntity', function(netIds)
    if source == '' or type(netIds) ~= 'table' then return end

    for i = 1, #netIds do
        entities[netIds[i]] = nil
    end
end)

---@type table<number, table[]>
local localEntities = {}

---@param arr number | number[] entity handles
---@param options table
function api.addLocalEntity(arr, options)
    if type(arr) ~= 'table' then arr = { arr } end

    local resource = invoker()

    for i = 1, #arr do
        local entityId = arr[i]

        if DoesEntityExist(entityId) then
            if not localEntities[entityId] then
                localEntities[entityId] = {}
            end

            addTarget(localEntities[entityId], options, resource)
        else
            utils.warn(("No entity with id '%s' exists in %s."):format(entityId, resource))
        end
    end
end

---@param arr number | number[] entity handles
---@param options? string | string[]
function api.removeLocalEntity(arr, options)
    if type(arr) ~= 'table' then arr = { arr } end

    local resource = invoker()

    for i = 1, #arr do
        local entity = arr[i]

        if localEntities[entity] then
            if options then
                removeTarget(localEntities[entity], options, resource)
            end

            if not options or #localEntities[entity] == 0 then
                localEntities[entity] = nil
            end
        end
    end
end

CreateThread(function()
    while true do
        Wait(60000)

        for entityId in pairs(localEntities) do
            if not DoesEntityExist(entityId) then
                localEntities[entityId] = nil
            end
        end
    end
end)

---@param resource string
---@param target table[]
local function removeResourceGlobals(resource, target)
    for i = 1, #target do
        local options = target[i]

        for j = #options, 1, -1 do
            if options[j].resource == resource then
                table.remove(options, j)
            end
        end
    end
end

---@param resource string
---@param target table[]
local function removeResourceTargets(resource, target)
    for i = 1, #target do
        local tbl = target[i]

        for key, options in pairs(tbl) do
            for j = #options, 1, -1 do
                if options[j].resource == resource then
                    table.remove(options, j)
                end
            end

            if #options == 0 then
                tbl[key] = nil
            end
        end
    end
end

-- Clean up after resources that stop without removing their own targets.
AddEventHandler('onClientResourceStop', function(resource)
    removeResourceGlobals(resource, { peds, vehicles, objects, players })
    removeResourceTargets(resource, { models, entities, localEntities })

    for _, zone in pairs(zones.getAll()) do
        if zone.resource == resource then
            zone:remove()
        end
    end
end)

local globalOptions = {}

---@param options table
function api.addGlobalOption(options)
    addTarget(globalOptions, options, invoker())
end

---@param options string | string[]
function api.removeGlobalOption(options)
    removeTarget(globalOptions, options, invoker())
end

--- The set of option lists that apply to whatever the player is looking at right now.
---@class TargetOptions
local options_mt = {}
options_mt.__index = options_mt

local sourceCount = 1

---Number of option sources currently in play (1 = only the world / global options).
---@return number
function options_mt:getSize()
    return sourceCount
end

function options_mt:wipe()
    sourceCount = 1
    self.globalTarget = nil
    self.model = nil
    self.entity = nil
    self.localEntity = nil

    if self.__global[1] and self.__global[1].name == 'builtin:goback' then
        table.remove(self.__global, 1)
    end
end

---@param entity? number
---@param _type? number
---@param model? number
function options_mt:set(entity, _type, model)
    if not entity then return end

    if _type == 1 and IsPedAPlayer(entity) then
        self:wipe()
        self.globalTarget = players
        sourceCount = 2

        return
    end

    local netId = NetworkGetEntityIsNetworked(entity) and NetworkGetNetworkIdFromEntity(entity)

    self.globalTarget = _type == 1 and peds or _type == 2 and vehicles or objects
    self.model = models[model]
    self.entity = netId and entities[netId] or nil
    self.localEntity = localEntities[entity]

    sourceCount = 2

    if self.model then sourceCount = sourceCount + 1 end
    if self.entity then sourceCount = sourceCount + 1 end
    if self.localEntity then sourceCount = sourceCount + 1 end
end

---@type TargetOptions
local options = setmetatable({
    __global = globalOptions
}, options_mt)

---@param entity? number
---@param _type? number
---@param model? number
function api.getTargetOptions(entity, _type, model)
    if not entity then return options end

    if IsPedAPlayer(entity) then
        return {
            global = players,
        }
    end

    local netId = NetworkGetEntityIsNetworked(entity) and NetworkGetNetworkIdFromEntity(entity)

    return {
        global = _type == 1 and peds or _type == 2 and vehicles or objects,
        model = models[model],
        entity = netId and entities[netId] or nil,
        localEntity = localEntities[entity],
    }
end

---@param value boolean
function api.disableTargeting(value)
    if value then
        state.setActive(false)
    end

    state.setDisabled(value)
end

---@return boolean
function api.isActive()
    return state.isActive()
end

-- Uppercase aliases retained for existing Capital Creed resource calls.
api.AddGlobalPed = api.addGlobalPed
api.RemoveGlobalPed = api.removeGlobalPed
api.AddGlobalVehicle = api.addGlobalVehicle
api.RemoveGlobalVehicle = api.removeGlobalVehicle
api.AddGlobalObject = api.addGlobalObject
api.RemoveGlobalObject = api.removeGlobalObject
api.AddGlobalPlayer = api.addGlobalPlayer
api.RemoveGlobalPlayer = api.removeGlobalPlayer
api.AddGlobalOption = api.addGlobalOption
api.RemoveGlobalOption = api.removeGlobalOption
api.AddModel = api.addModel
api.RemoveModel = api.removeModel
api.AddEntity = api.addEntity
api.RemoveEntity = api.removeEntity
api.AddLocalEntity = api.addLocalEntity
api.RemoveLocalEntity = api.removeLocalEntity
api.AddBoxZone = api.addBoxZone
api.AddSphereZone = api.addSphereZone
api.AddPolyZone = api.addPolyZone
api.ZoneExists = api.zoneExists
api.RemoveZone = api.removeZone
api.DisableTargeting = api.disableTargeting
api.IsActive = api.isActive
