fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'cc_inventory'
author 'Capital Creed'
description 'Persistent first-party inventory for Capital Creed characters and shops.'
version '1.0.1'

shared_script 'config.lua'
server_script 'server/main.lua'
client_script 'client/main.lua'

ui_page 'ui/index.html'

files {
    'ui/index.html',
    'ui/style.css',
    'ui/app.js'
}

dependencies {
    'cc_lib',
    'cc_core',
    'cc_characters'
}
