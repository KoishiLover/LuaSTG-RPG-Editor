package.path = "./?.lua;./?/init.lua;../?.lua;../?/init.lua;" .. package.path

local api = require("api")
local Editor = require("editor")
local UI = require("lib.rpg.ui" )


api.installRPG()
local keyboard = api.Keyboard

local WIDTH = 1440 
local HEIGHT = 810

local editor
local escape_down = false

function GameInit()
    api.SetResourceStatus("global")
    UI.init()
    editor = Editor.new(WIDTH,HEIGHT)
    editor:update_title()
end

function FrameFunc()
    local escape = api.GetKeyState(keyboard.Escape)
    local exit = escape and not escape_down and not editor.dialog
    escape_down = escape

    editor:update()
    if exit and not editor.dialog then editor:submit_file({action = "exit"}) end
    editor:update_title()

    return editor.exiting == true
end

function RenderFunc()
    api.BeginScene()
    UI.begin()
    api.RenderClear(api.Color(255,24,26,32))
    api.SetViewport(0,WIDTH,0,HEIGHT) 
    api.SetScissorRect(0,WIDTH,0,HEIGHT) 
    api.SetOrtho(0,WIDTH,0,HEIGHT) 
    api.SetImageScale(1)
    api.SetFog()

    editor:render()

    api.EndScene()
end

function GameExit()
    if editor then 
        editor:destroy()
    end
end
