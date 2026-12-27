local keyboard = lstg.Input.Keyboard
local Window = require("lstg.Window")
local GetKeyState = keyboard.GetKeyState
---@class MapEditorInput
local input = {
    Keyboard = keyboard,
    GetKeyState = GetKeyState,
    GetMousePosition = lstg.GetMousePosition,
    GetMouseState = lstg.GetMouseState,
    GetMouseWheelDelta = lstg.GetMouseWheelDelta,
}

-- 窗口在 GameInit 后才可用。文本输入和输入法仅在编辑名称时开启。
function input.GetTextInput()
    local window = Window.getMain()
    return window:queryInterface("lstg.Window.TextInputExtension"),
        window:queryInterface("lstg.Window.InputMethodExtension")
end

-- 与草地测试的角色按键保持一致。编辑器快捷键可直接使用 GetKeyState。
local keys = {
    left = keyboard.Left, right = keyboard.Right,
    up = keyboard.Up, down = keyboard.Down,
    slow = keyboard.LeftShift, shoot = keyboard.Z, z = keyboard.Z, x = keyboard.X,
}

function input.KeyIsDown(action)
    local key = keys[action]
    return key ~= nil and GetKeyState(key)
end

return input
