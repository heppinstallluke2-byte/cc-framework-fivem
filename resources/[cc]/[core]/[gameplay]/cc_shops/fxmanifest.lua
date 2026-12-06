fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'cc_shops'
author 'Capital Creed'
description 'Capital Creed unified shop system powered by cc_target'
version '1.1.0'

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
    'ui/app.js'
}

dependencies {
    'cc_lib',
    'cc_core',
    'cc_characters',
    'cc_target',
    'cc_inventory'
}
