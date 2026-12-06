fx_version 'cerulean'
game 'gta5'
lua54 'yes'
name 'cc_clothing'
author 'Capital Creed'
description 'First-party clothing shops, live try-on, purchases, and saved outfits.'
version '1.0.1'
shared_scripts { 'config.lua' }
server_scripts { 'server/main.lua' }
client_scripts { 'client/main.lua' }
ui_page 'ui/index.html'
files { 'ui/index.html', 'ui/style.css', 'ui/app.js' }
dependencies { 'cc_lib', 'cc_core', 'cc_characters', 'cc_target' }
