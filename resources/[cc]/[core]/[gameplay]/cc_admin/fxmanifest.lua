fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'cc_admin'
author 'Capital Creed'
description 'Capital Creed server-authoritative staff, moderation, resource, report, and audit console'
version '1.2.8'

dependencies {
    'cc_lib',
    'cc_core',
    'cc_characters'
}

shared_scripts {
    'config.lua'
}

client_scripts {
    'client/main.lua'
}

server_scripts {
    'server/main.lua'
}

ui_page 'ui/index.html'

files {
    'ui/index.html',
    'ui/style.css',
    'ui/app.js',
    'ui/vehicles/land.jpg',
    'ui/vehicles/air.jpg',
    'ui/vehicles/sea.jpg',
    'ui/vehicles/nhs.jpg',
    'ui/vehicles/police.jpg',
    'ui/vehicles/ATTRIBUTION.txt',
    'server/game_vehicles.json',
    'server/wl_vehicles.json'
}
