local api = require("api")
local utf8 = require("utf8")

local Dialog = {}

function Dialog:focus_text(value, x, y)
    self.input, self.ime = api.GetTextInput()
    self.input:clear()
    self.input:setEnabled(true)
    if self.ime then
        self.ime:setInputMethodEnabled(true)
        self.ime:setInputMethodPosition(x, self.editor.height - y)
    end
    self.selection = value ~= "" and value or nil
    self.last_value = value
end

function Dialog:close()
    if self.input then
        self.input:clear()
        self.input:setEnabled(false)
        if self.ime then self.ime:setInputMethodEnabled(false) end
    end
    self.editor.dialog = nil
end

function Dialog:pressed(key)
    local down = api.GetKeyState(key)
    local pressed = down and not self.keys[key]
    self.keys[key] = down
    return pressed
end

function Dialog:edit()
    local key, input = api.Keyboard, self.input
    local value = input:toString()
    if value ~= "" then self.selection = nil end
    local left, right = self:pressed(key.Left), self:pressed(key.Right)
    local home, last = self:pressed(key.Home), self:pressed(key.End)
    local back, delete = self:pressed(key.Back), self:pressed(key.Delete)
    if self:pressed(key.A) and (api.GetKeyState(key.LeftControl) or api.GetKeyState(key.RightControl)) then
        self.selection = self.selection or value
        input:clear()
    elseif self.selection then
        if back or delete then
            self.selection = nil
        elseif left or right or home or last then
            input:insert(self.selection)
            input:setCursorPosition((home or left) and 0 or utf8.len(self.selection))
            self.selection = nil
        end
    elseif back then input:backspace()
    elseif delete then input:remove()
    elseif home then input:setCursorPosition(0)
    elseif last then input:setCursorPosition(utf8.len(value))
    elseif left then input:addCursorPosition(-1)
    elseif right then input:addCursorPosition(1)
    end
    local current = self.selection or input:toString()
    if current ~= self.last_value then self.error = nil end
    self.last_value = current
end

return Dialog
