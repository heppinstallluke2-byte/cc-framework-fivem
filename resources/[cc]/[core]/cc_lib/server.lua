RegisterNetEvent('cc_lib:server:check', function()
    local src = source
    if not src or src <= 0 then return end
    Player(src).state:set('ccPingOk', true, true)
end)
