RegisterCommand('ccping', function()
    TriggerServerEvent('cc_lib:server:check')
end, false)
