local api = require("api")
local UI = require("lib.rpg.ui")
local Layers = require("lib.rpg.layers")
local Dialog = require("lib.rpg.layer_dialog")
local utf8 = require("utf8")

local text = api.Color(255, 224, 230, 240)
local accent = api.Color(255, 131, 218, 196)
local muted = api.Color(255, 145, 157, 177)
local dim = api.Color(255, 99, 108, 125)
local field = api.Color(255, 48, 54, 66)
local hot = api.Color(255, 65, 73, 91)
local selected = api.Color(255, 39, 74, 73)
local danger = api.Color(255, 255, 160, 145)
local orange = api.Color(255, 255, 176, 88)

-- 坐标相对于面板左下角。上移、下移的方向与 render_list 的下标一致。
local buttons = {
    {"up", "上移", 8, 54, 108},
    {"down", "下移", 124, 54, 108},
    {"add", "添加", 8, 12, 64},
    {"rename", "重命名", 80, 12, 80},
    {"remove", "删除", 168, 12, 64},
}

local block_buttons = {
    {"full", "整件", 8, 56, 70},
    {"bottom", "底行", 85, 56, 70},
    {"off", "关闭", 162, 56, 70},
    {"edit", "编辑碰撞范围    F2", 8, 12, 224},
}

---@class rpg.LayerPanel
local LayerPanel = {}
LayerPanel.__index = LayerPanel

function LayerPanel.new(editor)
    local self = setmetatable({}, LayerPanel)
    self.editor = editor
    self.x = editor.width - editor.layerpanel_width
    self.bottom = editor.statusbar_height
    self.top = editor.height - editor.toolbar_height - 44
    self.rows = math.floor((self.top - self.bottom - 104) / 40)
    self.scroll = 0
    return self
end

-- 面板从上往下显示，序号仍从底层开始。物件行不占用 render_list 的下标。
local function panel_order(editor)
    local objects = Layers.object_index(editor)
    local index = Layers.index(editor)
    if editor.tools.current.is_object then
        index = objects
    elseif index >= objects then
        index = index + 1
    end
    return #editor.map.render_list + 1, index, objects
end

local function layer_at(editor, i, objects)
    if i == objects then return editor.map.objects end
    return editor.map.render_list[i > objects and i - 1 or i]
end

function LayerPanel:reveal()
    local count, index = panel_order(self.editor)
    local row = count - index
    self.scroll = math.max(0, math.min(self.scroll, count-self.rows, row))
    self.scroll = math.max(self.scroll, row-self.rows+1)
end

-- 移动模式复用图层操作区。改变可见行数时保持选中层在列表内。
function LayerPanel:layout()
    local moving = self.editor.tools.current.moving
    local rows = math.floor((self.top - self.bottom - (moving and 204 or 104)) / 40)
    if self.rows ~= rows then
        self.rows = rows
        self:reveal()
    end
    return moving
end

function LayerPanel:over(x, y, w, h)
    local mx, my = self.editor.mouse_x, self.editor.mouse_y
    return mx >= x and mx < x+w and my > y and my <= y+h
end

local function enabled(action, index, count)
    if action == "up" then return index < count end
    if action == "down" then return index > 1 end
    if action == "remove" then return count > 2 end
    return true
end

function LayerPanel:act(action)
    local editor = self.editor
    editor.status_frames = 0
    if action == "rename" or (action == "remove" and next(editor.selected_layer.data)) then
        editor.dialog = Dialog.new(editor, action)
    elseif action == "remove" then
        Layers.remove(editor)
    elseif action == "add" then
        local ok, err = Layers.add(editor)
        if not ok then editor:status(err, true) end
    else
        Layers.move(editor, action == "up" and 1 or -1)
    end
    self:reveal()
end

function LayerPanel:update(clicked)
    local editor = self.editor
    if not self:over(self.x, self.bottom, editor.layerpanel_width, self.top+44-self.bottom) then
        return false
    end
    local moving = self:layout()
    if moving and editor.mouse_y <= self.bottom+204 then
        local obj = editor.selected_object
        if clicked and editor.map.objects:contains(obj) then
            for _, b in ipairs(block_buttons) do
                if self:over(self.x+b[3], self.bottom+b[4], b[5], 36) then
                    local tool = editor.tools.by_id.move
                    if b[1] == "edit" then
                        tool:edit_block()
                    elseif b[1] == "off" then
                        tool:set_block(obj, nil)
                    else
                        local h = b[1] == "bottom" and 1 or obj.h
                        tool:set_block(obj, {x=0, y=obj.h-h, w=obj.w, h=h})
                    end
                    break
                end
            end
        end
        return true
    end
    local count, index, objects = panel_order(editor)
    local wheel = api.GetMouseWheelDelta()
    if wheel ~= 0 then
        self.scroll = math.max(0, math.min(count-self.rows, self.scroll + (wheel > 0 and -3 or 3)))
    end
    if clicked then
        for _, b in ipairs(buttons) do
            if self:over(self.x+b[3], self.bottom+b[4], b[5], 34) then
                if index ~= objects and enabled(b[1], index, count) then
                    self:act(b[1])
                end
                return true
            end
        end
        local row = math.floor((self.top-editor.mouse_y)/40)
        local layer = layer_at(editor, count-self.scroll-row, objects)
        if row >= 0 and row < self.rows and layer and
            self:over(self.x+8, self.top-row*40-36, editor.layerpanel_width-16, 36) then
            if layer == editor.map.objects then
                editor:set_edit_mode(editor.mode.TILE)
                editor.tools:select("move")
            else
                if editor.tools.current.is_object then editor.tools:select("brush") end
                editor.selected_layer = layer
            end
        end
    end
    return true
end

local function short_name(name)
    local cut = utf8.offset(name, 9)
    if cut and cut <= #name then return name:sub(1, cut-1) .. "…" end
    return name
end

function LayerPanel:render_block()
    local editor, x, y = self.editor, self.x, self.bottom
    local obj = editor.selected_object
    UI.rect(x+8, y+200, 224, 1, hot)
    UI.text("物件碰撞", x+14, y+160, 112, 36, text)
    if not editor.map.objects:contains(obj) then
        UI.text("点击画布上的物件", x+14, y+114, 212, 34, muted)
        UI.text("Alt + 点击选择下层", x+14, y+80, 212, 34, muted)
        return
    end
    local block = obj.block
    UI.text(block and "已启用" or "已关闭", x+140, y+160, 88, 36, block and orange or muted, 0x06)
    UI.text(short_name(obj.name or "物件"), x+14, y+130, 152, 30, accent)
    UI.text(obj.w .. " × " .. obj.h, x+146, y+130, 82, 30, muted, 0x06)
    local size = block and ("范围  %g × %g 格"):format(block.w, block.h) or "点击整件或底行启用"
    UI.text(size, x+14, y+96, 216, 32, muted)
    for _, b in ipairs(block_buttons) do
        local bx, by, bw = x+b[3], y+b[4], b[5]
        local over = self:over(bx, by, bw, 36)
        local primary = b[1] == "edit"
        UI.rect(bx, by, bw, 36, over and hot or (primary and selected or field))
        UI.text(b[2], bx, by, bw, 36, primary and accent or (b[1] == "off" and danger or text), 0x05)
    end
end

function LayerPanel:render()
    local editor, x = self.editor, self.x
    local moving = self:layout()
    local count, index, objects = panel_order(editor)
    local w = editor.layerpanel_width - 16
    UI.text("图层", x+16, self.top, 98, 44, text)
    UI.text(count .. " 层", x+108, self.top, 112, 44, muted, 0x06)
    for row = 0, self.rows-1 do
        local i = count-self.scroll-row
        local layer = layer_at(editor, i, objects)
        if not layer then break end
        local y = self.top-row*40-36
        if i == index then
            UI.rect(x+8, y, w, 36, selected)
            UI.rect(x+8, y, 3, 36, accent)
        elseif self:over(x+8, y, w, 36) then
            UI.rect(x+8, y, w, 36, i == objects and hot or field)
        elseif i == objects then
            UI.rect(x+8, y, w, 36, field)
        end
        local name = i == objects and "物件层  M" or short_name(layer.name)
        local detail = i == objects and (#layer.items .. " 件") or ("z " .. layer.z)
        UI.text(name, x+20, y, w-62, 36, i == index and accent or text)
        UI.text(detail, x+152, y, 68, 36, muted, 0x06)
    end
    if count > self.rows then
        local step = self.rows * 40 / count
        UI.rect(x+w+11, self.top-step*(self.scroll+self.rows), 3, step*self.rows, muted)
    end
    if moving then return self:render_block() end
    UI.rect(x+8, self.bottom+99, w, 1, field)
    for _, b in ipairs(buttons) do
        local bx, by, bw = x+b[3], self.bottom+b[4], b[5]
        local active = index ~= objects and enabled(b[1], index, count)
        local color = b[1] == "remove" and danger or (b[1] == "add" and accent or text)
        UI.rect(bx, by, bw, 34, active and self:over(bx, by, bw, 34) and hot or field)
        UI.text(b[2], bx, by, bw, 34, active and color or dim, 0x05)
    end
end

return LayerPanel
