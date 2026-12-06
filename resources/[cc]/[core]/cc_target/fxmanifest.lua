fx_version 'cerulean'
use_experimental_fxv2_oal 'yes'
nui_callback_strict_mode 'true'
lua54 'yes'
game 'gta5'

name 'cc_target'
version '1.0.0'
description 'Standalone third-eye targeting. No ox_lib required. Drop-in API for ox_target and qtarget.'

ui_page 'web/index.html'

client_scripts {
    'client/cache.lua',
    'client/locale.lua',
    'client/zones.lua',
    'client/utils.lua',
    'client/state.lua',
    'client/api.lua',
    'client/framework.lua',
    'client/defaults.lua',
    'client/compat/qtarget.lua',
    'client/debug.lua',
    'client/main.lua',
}

server_scripts {
    'server/main.lua',
}

files {
    'web/index.html',
    'web/style.css',
    'web/js/*.js',
    'web/vendor/**/*',
    'locales/*.json',
}

-- Existing scripts that call exports.ox_target / exports.qtarget keep working.
-- Make sure the original ox_target / qtarget resources are NOT installed alongside this one.
provide 'ox_target'
provide 'qtarget'
