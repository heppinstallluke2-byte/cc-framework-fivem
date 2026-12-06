-- Minimal replacement for ox_lib's `cache` table.
Target = Target or {}

cache = {
    ped = PlayerPedId(),
    playerId = PlayerId(),
    vehicle = false,
}

CreateThread(function()
    while true do
        local ped = PlayerPedId()
        local vehicle = GetVehiclePedIsIn(ped, false)

        cache.ped = ped
        cache.playerId = PlayerId()
        cache.vehicle = vehicle ~= 0 and vehicle or false

        Wait(100)
    end
end)
