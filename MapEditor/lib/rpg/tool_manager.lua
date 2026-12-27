local api = require("api")
local UI = require("lib.rpg.ui")
local utf8 = require("utf8")

local panel = api.Color(255, 35, 38, 47)
local hot = api.Color(255, 65, 73, 91)
local selected = api.Color(255, 39, 74, 73)
local text = api.Color(255, 224, 230, 240)
local accent = api.Color(255, 131, 218, 196)

---@class rpg.ToolPointer
---@field col integer|nil
---@field row integer|nil
---@field down boolean
---@field pressed boolean
---@field right boolean

---@class rpg.EditorTool
---@field update fun(self: rpg.EditorTool, pointer: rpg.ToolPointer)
---@field render fun(self: rpg.EditorTool, pointer: rpg.ToolPointer)
---@field finish fun(self: rpg.EditorTool)

---@class rpg.ToolManager
local ToolManager = {}
ToolManager.__index = ToolManager

function ToolManager.new(editor)
    local self = setmetatable({}, ToolManager)
    self.editor = editor
    ---@type table<string, rpg.EditorTool>
    self.by_id = {}
    self.buttons = {}
    ---@type rpg.ToolPointer
    self.pointer = {down = false, pressed = false, right = false}
    self.active = false
    return self
end

-- 注册顺序就是工具栏顺序，首个工具为默认工具。
---@param tool rpg.EditorTool
function ToolManager:register(id, label, shortcut, tool)
    assert(not self.by_id[id], "重复的工具 ID " .. id)
    local key = assert(api.Keyboard[shortcut], "未知快捷键 " .. shortcut)
    for _, button in ipairs(self.buttons) do
        assert(button.key ~= key, "重复的工具快捷键 " .. shortcut)
    end
    self.by_id[id] = tool
    local previous = self.buttons[#self.buttons]
    local offset = previous and previous.offset + previous.width + 6 or 8
    self.buttons[#self.buttons+1] = {
        id = id, label = label .. " " .. shortcut, key = key,
        offset = offset, width = 68 + math.max(0, utf8.len(label)-2)*16,
    }
    if not self.current then self:select(id) end
end

function ToolManager:finish()
    if not self.active then return end
    self.current:finish()
    self.active = false
    self.layer = nil
end

function ToolManager:select(id)
    local tool = assert(self.by_id[id], "未知工具 " .. id)
    if tool == self.current then return false end
    self:finish()
    self.current = tool
    -- 切换时保留 pointer.down，按住鼠标不会在新工具上开始第二笔。
    return true
end

local function button_rect(editor, button)
    return editor.palette_width + button.offset, editor.height-editor.toolbar_height+9, button.width, 32
end

local function inside(editor, x, y, w, h)
    return editor.mouse_x >= x and editor.mouse_x < x+w
        and editor.mouse_y > y and editor.mouse_y <= y+h
end

-- 弹窗期间仍记录按键边沿，避免在名称里输入字母后切换工具。
function ToolManager:handle_toolbar(clicked, disabled)
    local key, down = api.Keyboard, api.GetKeyState
    local modified = down(key.LeftControl) or down(key.RightControl)
        or down(key.LeftAlt) or down(key.RightAlt)
    local choice
    for i, button in ipairs(self.buttons) do
        local held = down(button.key)
        if not disabled and ((held and not button.held and not modified)
            or (clicked and inside(self.editor, button_rect(self.editor, button)))) then
            choice = button.id
        end
        button.held = held
    end
    return choice and self:select(choice)
end

-- 只有在可编辑格子上按下鼠标才开始操作。松开、越界、平移和弹窗都会结束它。
function ToolManager:update(blocked)
    local e, p = self.editor, self.pointer
    local left, right = api.GetMouseState(0), api.GetMouseState(2)
    local tile_mode = e.edit_mode == e.mode.TILE
    local layer = e.selected_layer
    if self.current.is_object then layer = e.map.objects end
    if e.edit_mode == e.mode.COLLISION then layer = e.map.collision end
    if e.edit_mode == e.mode.EVENT then layer = e.map.events end

    local changed = self.active and (self.layer ~= layer or p.right ~= right)

    p.pressed = (left or right) and not p.down
    p.down = left or right
    p.right = right
    p.col, p.row = nil, nil
    if not blocked and layer and (not tile_mode or self.current.is_object or layer.visible)
        and not api.GetMouseState(1) then
         p.col, p.row = e.canvas:get_cell(e.mouse_x, e.mouse_y)
    end
    if not p.col or left == right or changed then
        self:finish()
        return
    end
    if p.pressed then
        self.active, self.layer = true, layer
    end
    if self.active then self.current:update(p) end
end

-- 在地图的正交投影下绘制当前工具的预览。
function ToolManager:render()
    if self.pointer.col or self.current == self.by_id.move then
        self.current:render(self.pointer)
    end
end

function ToolManager:render_toolbar(right)
    local e = self.editor
    for i, button in ipairs(self.buttons) do
        local x, y, w, h = button_rect(e, button)
        local active = self.by_id[button.id] == self.current
        local hover = inside(e, x, y, w, h)
        UI.rect(x, y, w, h, active and selected or (hover and hot or panel))
        if active then UI.rect(x, y, w, 2, accent) end
        UI.text(button.label, x, y, w, h, active and accent or text, 0x05)
    end
    local x, y, width = button_rect(e, self.buttons[#self.buttons])
    x = x + width + 6
    if right-x >= 290 then
        UI.text("右键擦除    中键拖动    滚轮缩放", x, y, right-x, 32, text, 0x05)
    end
end

return ToolManager
