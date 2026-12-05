fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'lumo-postalmap'
author 'Lumo'
description '3D-style map with optional postal codes and street names, day/night tiles, Cayo Perico and an in-game settings panel'
version '1.0.2'
repository 'https://github.com/lumo073/lumo-postalmap'

-- Streams the day tiles, and the other tile sets under their own prefixes
-- (nm_ night, lsd_/lsn_ street names), from stream/.
this_is_a_map 'yes'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}

shared_scripts {
    'config.lua',
    'shared/settings.lua',
}

client_scripts {
    'client/main.lua',
    'client/minimap.lua',
    'client/cayo.lua',
    'client/radar.lua',
    'client/ui.lua',
}

server_script 'server/main.lua'

-- Open source: nothing is escrowed. Every file stays readable and editable.
escrow_ignore {
    '*.lua',
    'client/*.lua',
    'server/*.lua',
    'shared/*.lua',
    'html/*',
    'assets/*',
    'stream/**/*',
}
