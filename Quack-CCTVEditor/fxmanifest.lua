fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'Quack-CCTVEditor'
description 'In-game CCTV camera editor: find camera props, preview, adjust, save, export Lua'
version '1.1.11'

shared_scripts {
    'config.lua',
    'shared/framework.lua',
    'shared/camera.lua',
}

client_scripts { 'client/main.lua' }
server_scripts { 'server/access.lua', 'server/update.lua', 'server/main.lua' }

ui_page 'html/index.html'
files { 'html/index.html', 'html/style.css', 'html/app.js', 'locales/*.lua' }
