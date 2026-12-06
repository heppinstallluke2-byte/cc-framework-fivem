fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'cc_core'
author 'Capital Creed'
description 'Capital Creed core sessions, GBP accounts, permissions, moderation, reports, and audit APIs.'
version '1.1.0'

shared_scripts {
    'config.lua',
    'shared/main.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/db.lua',
    'server/main.lua'
}

client_scripts {
    'client/main.lua'
}

dependencies {
    'cc_lib',
    'oxmysql'
}
