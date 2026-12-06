fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'cc_hud'
author 'Capital Creed'
description 'Capital Creed roleplay chat and ambient wanted-level suppression.'
version '1.0.0'

shared_scripts { 'config.lua' }
server_scripts { 'server/main.lua' }
client_scripts { 'client/main.lua' }
ui_page 'ui/index.html'

files {
    'ui/index.html',
    'ui/style.css',
    'ui/chat.css',
    'ui/app.js'
}

dependencies { 'cc_lib', 'cc_core', 'cc_characters' }
