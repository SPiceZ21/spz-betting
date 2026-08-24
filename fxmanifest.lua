fx_version 'cerulean'
game 'gta5'

name 'spz-betting'
description 'SPiceZ Betting — live pari-mutuel spectator betting. Non-racers wager credits on the winner; odds shift live with the pool and standings; the pool settles when the race ends. Server-authoritative, escrow by player_id.'
version '1.0.0'
author 'SPiceZ-Core'
lua54 'yes'

shared_scripts {
  '@ox_lib/init.lua',
  'config.lua',
}

client_scripts {
  'client/main.lua',
}

server_scripts {
  '@oxmysql/lib/MySQL.lua',
  'server/main.lua',
}

ui_page 'ui/index.html'

files {
  'ui/index.html',
  'ui/style.css',
  'ui/app.js',
  'ui/asset/fonts/*.ttf',
  'ui/asset/flags/*.webp',
}

dependencies {
  'ox_lib',
  'spz-core',
  'oxmysql',
}
