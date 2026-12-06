Target = Target or {}

local utils = {}
Target.utils = utils

local resourceName = GetCurrentResourceName()

local function warn(msg)
    print(('^3[%s] warning:^7 %s'):format(resourceName, msg))
end

utils.warn = warn

---Name of the resource calling an export, or this resource when called internally.
---@return string
function utils.invoker()
    return GetInvokingResource() or resourceName
end

---@param flag number
---@param options number
---@param distance number
---@return boolean hit
---@return number entityHit
---@return vector3 endCoords
---@return vector3 surfaceNormal
---@return number materialHash
function utils.raycastFromCamera(flag, options, distance)
    local coords, normal = GetWorldCoordFromScreenCoord(0.5, 0.5)
    local destination = coords + normal * distance
    local handle = StartShapeTestLosProbe(coords.x, coords.y, coords.z, destination.x, destination.y, destination.z,
        flag, cache.ped, options)

    while true do
        Wait(0)

        local retval, hit, endCoords, surfaceNormal, materialHash, entityHit = GetShapeTestResultIncludingMaterial(handle)

        if retval ~= 1 then
            return hit, entityHit, endCoords, surfaceNormal, materialHash
        end
    end
end

---@param dict string
---@return string
function utils.requestTextureDict(dict)
    if HasStreamedTextureDictLoaded(dict) then return dict end

    RequestStreamedTextureDict(dict, false)

    local timeout = GetGameTimer() + 5000

    while not HasStreamedTextureDictLoaded(dict) and GetGameTimer() < timeout do
        Wait(0)
    end

    return dict
end

function utils.getTexture()
    return utils.requestTextureDict('shared'), 'emptydot_32'
end

-- SetDrawOrigin is limited to 32 calls per frame. Set the convar to 0 to disable sprites.
local drawZoneSprites = GetConvarInt('ox_target:drawSprite', 24)
local colour = { r = 155, g = 155, b = 155, a = 175 }
local hover = { r = 98, g = 135, b = 236, a = 255 }
local currentZones = {}
local previousZones = {}
local drawZones = {}
local drawHover = {}
local drawN = 0
local width = 0.02
local height = width * GetAspectRatio(false)

if drawZoneSprites == 0 then drawZoneSprites = -1 end

---Zones containing `coords`, and whether that set changed since the last call.
---@param coords vector3
---@return table[] zones
---@return boolean changed
function utils.getNearbyZones(coords)
    local nearbyZones = Target.zones.getNearby(GetEntityCoords(cache.ped))
    local n = 0

    drawN = 0
    previousZones, currentZones = currentZones, previousZones

    for i = #currentZones, 1, -1 do
        currentZones[i] = nil
    end

    for i = 1, #nearbyZones do
        local zone = nearbyZones[i]
        local contains = zone:contains(coords)

        if contains then
            n = n + 1
            currentZones[n] = zone
        end

        if drawN < drawZoneSprites and zone.drawSprite ~= false and (contains or zone.playerDistance < 7) then
            drawN = drawN + 1
            drawZones[drawN] = zone
            drawHover[drawN] = contains
        end
    end

    local previousN = #previousZones

    if n ~= previousN then
        return currentZones, true
    end

    for i = 1, n do
        local found = false

        for j = 1, previousN do
            if currentZones[i] == previousZones[j] then
                found = true
                break
            end
        end

        if not found then
            return currentZones, true
        end
    end

    return currentZones, false
end

function utils.drawZoneSprites(dict, texture)
    if drawN == 0 then return end

    for i = 1, drawN do
        local zone = drawZones[i]
        local c = drawHover[i] and hover or colour

        SetDrawOrigin(zone.coords.x, zone.coords.y, zone.coords.z)
        DrawSprite(dict, texture, 0.0, 0.0, width, height, 0.0, c.r, c.g, c.b, c.a)
    end

    ClearDrawOrigin()
end

---Is the export `resource.name` callable right now?
---@param export string
---@return boolean
function utils.hasExport(export)
    local resource, exportName = export:match('^([^.]+)%.(.+)$')

    if not resource or GetResourceState(resource) ~= 'started' then return false end

    return (pcall(function()
        return exports[resource][exportName]
    end))
end

local progressResource = 'ox_lib'

---Only knows about ox_lib's progress bar, since that is what most servers run. Harmless without it.
---@return boolean
function utils.progressActive()
    if GetResourceState(progressResource) ~= 'started' then return false end

    local ok, active = pcall(function()
        return exports[progressResource]:progressActive()
    end)

    return ok and active or false
end

---Item counts for the local player, filled in by the framework bridge.
local playerItems = {}

function utils.getItems()
    return playerItems
end

---@param filter string | string[] | table<string, number>
---@param hasAny boolean?
---@return boolean
function utils.hasPlayerGotItems(filter, hasAny)
    local _type = type(filter)

    if _type == 'string' then
        return (playerItems[filter] or 0) > 0
    elseif _type == 'table' then
        local tabletype = table.type(filter)

        if tabletype == 'hash' then
            for name, amount in pairs(filter) do
                local hasItem = (playerItems[name] or 0) >= amount

                if hasAny then
                    if hasItem then return true end
                elseif not hasItem then
                    return false
                end
            end
        elseif tabletype == 'array' then
            for i = 1, #filter do
                local hasItem = (playerItems[filter[i]] or 0) > 0

                if hasAny then
                    if hasItem then return true end
                elseif not hasItem then
                    return false
                end
            end
        end
    end

    return not hasAny
end

---Replaced by the framework bridge. With no framework, group filters never hide an option.
---@param filter string | string[] | table<string, number>
---@return boolean
function utils.hasPlayerGotGroup(filter)
    return true
end
