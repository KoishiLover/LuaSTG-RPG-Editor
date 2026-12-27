local api = require("api")
local UI = require("lib.rpg.ui")
local Layers = require("lib.rpg.layers")
local utf8 = require("utf8")

local Dialog = setmetatable({}, {__index = require("lib.rpg.text_dialog")})
Dialog.__index = Dialog

local overlay = api.Color(155, 10, 12, 18)
local panel = api.Color(255, 45, 49, 60)
local field = api.Color(255, 26, 30, 39)
local text = api.Color(255, 224, 230, 240)
local accent = api.Color(255, 131, 218, 196)
local warning = api.Color(255, 255, 160, 145)

function Dialog.new(editor, action)
    local self = setmetatable({}, Dialog)
    self.editor, self.action = editor, action
    self.x, self.y = editor.width / 2 - 240, editor.height / 2 - 100
    self.keys = {}
    if action == "rename" or action == "event_id" then
        -- 旧名称全选，第一次输入直接替换。方向键可切换到局部编辑。
        local value
        if action == "event_id" then
            value = editor.event_panel.event_id
        else
            value = editor.selected_layer.name
        end
        self:focus_text(value, self.x + 30, self.y + 94)
    end
    return self
end

function Dialog:over(offset)
    local mx, my = self.editor.mouse_x - self.x, self.editor.mouse_y - self.y
    return mx >= offset and mx < offset + 104 and my > 16 and my <= 50
end

function Dialog:update(clicked)
    if self:pressed(api.Keyboard.Escape) or (clicked and self:over(236)) then
        self:close()
        return
    end
    if self.input then self:edit() end
    if self:pressed(api.Keyboard.Enter) or (clicked and self:over(352)) then
        local ok, err
        if self.action == "event_id" then
            local id = (self.selection or self.input:toString()):match("^%s*(.-)%s*$")
            if id:find("%c") then
                self.error = "事件 ID 不能包含控制字符"
                return
            end
            self.editor.event_panel.event_id = id ~= "" and id or nil
            self:close()
            return
        elseif self.action == "rename" then
            ok, err = Layers.rename(self.editor, self.selection or self.input:toString())
        else
            ok, err = Layers.remove(self.editor)
        end
        if ok then
            self.editor.layer_panel:reveal()
            self:close()
        else
            self.error = err
        end
    end
end

function Dialog:render()
    local x, y = self.x, self.y
    UI.rect(0, 0, self.editor.width, self.editor.height, overlay)
    UI.rect(x, y, 480, 200, panel)
    local title = self.action == "event_id" and "设置事件 ID"
        or (self.input and "重命名图层" or "删除图层")
    UI.text(title, x+24, y+146, 432, 42, text)
    if self.input then
        local value = self.selection or self.input:toString()
        if not self.selection then
            local pos = utf8.offset(value, self.input:getCursorPosition() + 1) or #value + 1
            value = value:sub(1, pos-1) .. "|" .. value:sub(pos)
        end
        UI.rect(x+24, y+96, 432, 42, field)
        UI.border(x+24, y+96, 432, 42, accent)
        UI.text(value, x+34, y+96, 412, 42, self.selection and accent or text)
    else
        UI.text("确定删除「" .. self.editor.selected_layer.name .. "」及其图块？", x+24, y+96, 432, 42, text)
    end
    local hint = self.action == "event_id" and "用于接下来绘制的格子，留空使用默认回调"
        or (self.input and "直接输入新名称，方向键编辑原名称" or "删除后可按 Ctrl+Z 撤销")
    UI.text(self.error or hint, x+24, y+56, 432, 34, self.error and warning or accent)
    UI.rect(x+236, y+16, 104, 34, self:over(236) and text or field)
    UI.text("取消", x+236, y+16, 104, 34, self:over(236) and field or text, 0x05)
    UI.rect(x+352, y+16, 104, 34, self:over(352) and text or (self.input and accent or warning))
    UI.text(self.input and "确定" or "删除", x+352, y+16, 104, 34, field, 0x05)
end

return Dialog
