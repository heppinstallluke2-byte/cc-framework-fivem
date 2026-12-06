fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'cc_characters'
author 'Capital Creed'
description 'First-party character selection, creation, persistence, and airport or saved-location spawning.'
version '1.0.1'

shared_scripts {
    'config.lua'
}

server_scripts {
    'server/db.lua',
    'server/main.lua'
}

client_scripts {
    'client/main.lua'
}

ui_page 'ui/index.html'

files {
    'ui/index.html',
    'ui/style.css',
    'ui/app.js'
}

dependencies {
    'cc_lib',
    'cc_core'
}
