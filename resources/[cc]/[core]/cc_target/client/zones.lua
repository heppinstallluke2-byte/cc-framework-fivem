-- Box / sphere / poly zones (replacement for ox_lib's lib.zones).
-- `rotation` on box zones is a heading in degrees, same convention as GetEntityHeading.
Target = Target or {}

local ZoneLib = {}
Target.zones = ZoneLib

local zones = {}
local nearby = {}
local nextId = 0
local lastRefresh = 0
local debugZones = {}
local debugRunning = false

local REFRESH_MS = 250
local NEARBY_PADDING = 30.0

local Zone = {}
Zone.__index = Zone

function Zone:remove()
    if not zones[self.id] then return end

    zones[self.id] = nil
    debugZones[self.id] = nil
    self.removed = true
    lastRefresh = 0
end

local function byId(a, b)
    return a.id < b.id
end

local function startDebugThread()
    if debugRunning then return end

    debugRunning = true

    CreateThread(function()
        while next(debugZones) do
            local playerCoords = GetEntityCoords(cache.ped)

            for _, zone in pairs(debugZones) do
                if #(playerCoords - zone.coords) < zone.boundRadius + 100.0 then
                    zone:drawDebug()
                end
            end

            Wait(0)
        end

        debugRunning = false
    end)
end

---@param zone table
---@param data table
local function register(zone, data)
    nextId = nextId + 1

    zone.id = nextId
    zone.name = data.name
    zone.options = data.options or {}
    zone.resource = data.resource
    zone.debug = data.debug
    zone.drawSprite = data.drawSprite
    zone.playerDistance = math.huge

    setmetatable(zone, Zone)
    zones[zone.id] = zone

    if zone.debug then
        debugZones[zone.id] = zone
        startDebugThread()
    end

    lastRefresh = 0

    return zone
end

local function line(a, b, r, g, bl, alpha)
    DrawLine(a.x, a.y, a.z, b.x, b.y, b.z, r, g, bl, alpha)
end

---@param data table { coords, size?, rotation?, options, name?, debug?, drawSprite?, resource? }
function ZoneLib.box(data)
    local size = data.size or vec3(2, 2, 2)
    local center = data.coords
    local heading = data.rotation or 0.0
    local rad = math.rad(heading)
    local cosH, sinH = math.cos(rad), math.sin(rad)
    local hx, hy, hz = size.x / 2, size.y / 2, size.z / 2
    local cx, cy, cz = center.x, center.y, center.z

    local zone = {
        kind = 'box',
        coords = vec3(cx, cy, cz),
        size = size,
        rotation = heading,
        boundRadius = math.sqrt(size.x * size.x + size.y * size.y + size.z * size.z) / 2,
    }

    function zone:contains(point)
        local dx, dy, dz = point.x - cx, point.y - cy, point.z - cz
        -- project onto the box axes: right = (cos h, sin h), forward = (-sin h, cos h)
        local lx = dx * cosH + dy * sinH
        local ly = -dx * sinH + dy * cosH

        return math.abs(lx) <= hx and math.abs(ly) <= hy and math.abs(dz) <= hz
    end

    function zone:drawDebug()
        local corners = {}

        for i = 0, 7 do
            local sx = (i & 1 == 0) and -hx or hx
            local sy = (i & 2 == 0) and -hy or hy
            local sz = (i & 4 == 0) and -hz or hz

            corners[i + 1] = vec3(
                cx + sx * cosH - sy * sinH,
                cy + sx * sinH + sy * cosH,
                cz + sz
            )
        end

        local edges = {
            { 1, 2 }, { 3, 4 }, { 5, 6 }, { 7, 8 },
            { 1, 3 }, { 2, 4 }, { 5, 7 }, { 6, 8 },
            { 1, 5 }, { 2, 6 }, { 3, 7 }, { 4, 8 },
        }

        for i = 1, #edges do
            line(corners[edges[i][1]], corners[edges[i][2]], 42, 107, 255, 200)
        end
    end

    return register(zone, data)
end

---@param data table { coords, radius?, options, name?, debug?, drawSprite?, resource? }
function ZoneLib.sphere(data)
    local radius = (data.radius or 2) + 0.0
    local center = data.coords
    local cx, cy, cz = center.x, center.y, center.z
    local radiusSq = radius * radius

    local zone = {
        kind = 'sphere',
        coords = vec3(cx, cy, cz),
        radius = radius,
        boundRadius = radius,
    }

    function zone:contains(point)
        local dx, dy, dz = point.x - cx, point.y - cy, point.z - cz

        return dx * dx + dy * dy + dz * dz <= radiusSq
    end

    function zone:drawDebug()
        DrawMarker(28, cx, cy, cz, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, radius, radius, radius, 42, 107, 255, 100, false, false,
            0, false, nil, nil, false)
    end

    return register(zone, data)
end

---@param data table { points, thickness?, options, name?, debug?, drawSprite?, resource? }
function ZoneLib.poly(data)
    local points = data.points
    local count = #points

    assert(count >= 3, 'poly zones need at least 3 points')

    local thickness = (data.thickness or 4) + 0.0
    local halfThickness = thickness / 2
    local xs, ys = {}, {}
    local sumX, sumY, sumZ = 0.0, 0.0, 0.0
    local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge

    for i = 1, count do
        local p = points[i]

        xs[i], ys[i] = p.x, p.y
        sumX, sumY, sumZ = sumX + p.x, sumY + p.y, sumZ + p.z

        if p.x < minX then minX = p.x end
        if p.x > maxX then maxX = p.x end
        if p.y < minY then minY = p.y end
        if p.y > maxY then maxY = p.y end
    end

    local cx, cy, cz = sumX / count, sumY / count, sumZ / count
    local radius = 0.0

    for i = 1, count do
        local dx, dy = xs[i] - cx, ys[i] - cy
        local d = math.sqrt(dx * dx + dy * dy)

        if d > radius then radius = d end
    end

    local zone = {
        kind = 'poly',
        coords = vec3(cx, cy, cz),
        points = points,
        thickness = thickness,
        boundRadius = radius + halfThickness,
    }

    function zone:contains(point)
        local px, py = point.x, point.y

        if math.abs(point.z - cz) > halfThickness then return false end
        if px < minX or px > maxX or py < minY or py > maxY then return false end

        local inside = false
        local j = count

        for i = 1, count do
            local xi, yi, xj, yj = xs[i], ys[i], xs[j], ys[j]

            if (yi > py) ~= (yj > py) and px < (xj - xi) * (py - yi) / (yj - yi) + xi then
                inside = not inside
            end

            j = i
        end

        return inside
    end

    function zone:drawDebug()
        local topZ, bottomZ = cz + halfThickness, cz - halfThickness

        for i = 1, count do
            local j = i % count + 1

            line(vec3(xs[i], ys[i], topZ), vec3(xs[j], ys[j], topZ), 42, 107, 255, 200)
            line(vec3(xs[i], ys[i], bottomZ), vec3(xs[j], ys[j], bottomZ), 42, 107, 255, 200)
            line(vec3(xs[i], ys[i], bottomZ), vec3(xs[i], ys[i], topZ), 42, 107, 255, 200)
        end
    end

    return register(zone, data)
end

---@return table<number, table>
function ZoneLib.getAll()
    return zones
end

---Zones close enough to the player to be worth testing, ordered by id. Refreshed a few times a second.
---@param playerCoords vector3
---@return table[]
function ZoneLib.getNearby(playerCoords)
    local now = GetGameTimer()

    if now - lastRefresh >= REFRESH_MS then
        lastRefresh = now

        for i = #nearby, 1, -1 do
            nearby[i] = nil
        end

        local n = 0

        for _, zone in pairs(zones) do
            local distance = #(playerCoords - zone.coords)
            zone.playerDistance = distance

            if distance <= zone.boundRadius + NEARBY_PADDING then
                n = n + 1
                nearby[n] = zone
            end
        end

        table.sort(nearby, byId)
    end

    return nearby
end
