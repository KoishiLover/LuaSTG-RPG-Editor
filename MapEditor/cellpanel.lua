local api = require("api")
local UI = require("lib.rpg.ui")
local CollisionType = require("RPG.Collision").type
local Trigger = require("RPG.EventSystem").trigger
local Dialog = require("lib.rpg.layer_dialog")

local collisions = {
    {
        kind = CollisionType.NORMAL,
        label = "普通通行",
        color = api.Color(255, 131, 218, 196)
    },
    {
        kind = CollisionType.BLOCK,
        label = "禁止通行",
        color = api.Color(255, 255, 95, 95)
    }
}

local triggers = {
    {kind = Trigger.ENTER, label = "进入格子", color = api.Color(255, 255, 210, 50)},
    {kind = Trigger.ACTION, label = "面朝目标按 Z", color = api.Color(255, 95, 199, 255)},
}

local text = api.Color(255, 224, 230, 240)
local field = api.Color(255, 48, 54, 66)
local hot = api.Color(255, 65, 73, 91)

---@class rpg.CellPanel
local CellPanel = {}
CellPanel.__index = CellPanel

---@param editor rpg.Editor
---@return rpg.CellPanel
function CellPanel.new(editor, is_event)
    local self = setmetatable({}, CellPanel)

    self.editor = editor

    self.is_event = is_event
    self.items = is_event and triggers or collisions
    self.selected = is_event and Trigger.ENTER or CollisionType.BLOCK
    self.hovered = nil

    self.top = editor.height - editor.toolbar_height

    return self
end

---@param i integer
---@return number x
---@return number y
---@return number w
---@return number h
function CellPanel:row_rect(i)
    local y = self.top - 44 - (i - 1) * 44 - 38

    return 8, y, self.editor.palette_width - 16, 38
end
---@param clicked boolean
---@return boolean blocked
function CellPanel:update(clicked)
    local editor = self.editor
    local mx = editor.mouse_x
    local my = editor.mouse_y

    self.hovered = nil

    -- 判断鼠标是否位于面板内
    if mx < 0 or mx >= editor.palette_width
        or my <= editor.statusbar_height
        or my > self.top then
        return false
    end

    -- 遍历所有选项
    for i, item in ipairs(self.items) do
        local x, y, w, h = self:row_rect(i)

        if mx >= x and mx < x + w
            and my > y and my <= y + h then

            self.hovered = i

            if clicked then
                self.selected = item.kind
            end

            break
        end
    end

    if self.is_event then
        local x, y, w, h = self:row_rect(4)
        if mx >= x and mx < x + w and my > y and my <= y + h then
            self.hovered = 4
            if clicked then editor.dialog = Dialog.new(editor, "event_id") end
        end
    end
    return true
end

function CellPanel:render()
    UI.text(
        self.is_event and "事件触发方式" or "碰撞类型",
        16, self.top - 44,
        200, 44,
        text
    )

    for i, item in ipairs(self.items) do
        local x, y, w, h = self:row_rect(i)

        local selected = self.selected == item.kind
        local hovered = self.hovered == i

        -- 按钮背景
        UI.rect(
            x, y, w, h,
            hovered and hot or field
        )

        -- 左侧颜色标记
        UI.rect(
            x + 12, y + 12,
            14, 14,
            item.color
        )

        -- 按钮文字
        UI.text(
            item.label,
            x + 38, y,
            w - 46, h,
            selected and item.color or text
        )

        -- 选中边框
        if selected then
            UI.border(x, y, w, h, item.color, 2)
        end
    end
    if self.is_event then
        local x, y, w, h = self:row_rect(4)
        UI.text("事件 ID（点击编辑）", x+8, y+44, w-16, h, text)
        UI.rect(x, y, w, h, self.hovered == 4 and hot or field)
        UI.text(self.event_id or "使用地图默认回调", x+8, y, w-16, h, text)
        UI.text("右键仅擦除事件", x+8, y-44, w-16, h, text)
    end
end

return CellPanel

