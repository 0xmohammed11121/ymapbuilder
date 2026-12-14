fx_version 'cerulean'
game 'rdr3'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resource *will* become incompatible once RedM ships.'

author 'ymapbuilder'
description 'In-game YMAP editor with NUI panel and 3D axis gizmo'
version '2.0.0'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
}

shared_script 'config.lua'
client_script 'client.lua'
server_script 'server.lua'
