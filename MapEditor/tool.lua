local api = require("api")
local UI = require("lib.rpg.ui")

local hover = api.Color(255, 131, 218, 196)
local erase = api.Color(255, 255, 135, 125)

---@class rpg.Brush : rpg.EditorTool
local Brush = {}
Brush.__index = Brush

---@param editor rpg.Editor
---@param eraser boolean|nil 橡皮擦模式下左键也写入空格
function Brush.new(editor, eraser)
    local self = setmetatable({}, Brush)
    self.editor = editor
    self.eraser = eraser or false
    self.stroke = nil
    return self
end

local function paint(stroke, x, y)
    local before = stroke.layer:get_tile(x, y)
    -- 同一笔的目标图块固定，回到画过的格子时不会重复记录。
    if before == stroke.tile then return end
    local changes = stroke.changes
    changes[#changes + 1] = {x = x, y = y, before = before, after = stroke.tile}
    stroke.layer:set_tile(x, y, stroke.tile)
end

function Brush:finish()
    if not self.stroke then return end
    self.editor.history:commit(self.stroke.layer, self.stroke.changes)
    self.stroke = nil
end

-- 两帧之间可能跨过多格。沿变化较大的轴每次走一格，补上中间的格子。
local function extend(stroke, x, y)
    local dx, dy = x - stroke.x, y - stroke.y
    local steps = math.max(math.abs(dx), math.abs(dy))
    for i = 1, steps do
        local col = stroke.x + math.floor(dx * i / steps + 0.5)
        local row = stroke.y + math.floor(dy * i / steps + 0.5)
        paint(stroke, col, row)
    end
    stroke.x, stroke.y = x, y
end

---@param pointer rpg.ToolPointer
function Brush:update(pointer)
    local e = self.editor
    local x, y = pointer.col, pointer.row
    local stamp = not self.eraser and e.palette.stamp
    if stamp then
        -- 组合每次按下只落笔一次，鼠标移动不会把一棵树连续覆盖成一排碎片。
        if pointer.pressed then stamp:place(e, x, y, pointer.right) end
        return
    end
    if pointer.pressed then
        local erasing = self.eraser or pointer.right
        if not erasing and not e.selected_tile then return end
        local tile = not erasing and e.selected_tile or nil
        self.stroke = {layer = e.selected_layer, tile = tile, x = x, y = y, changes = {}}
        paint(self.stroke, x, y)
    elseif self.stroke then
        extend(self.stroke, x, y)
    end
end

---@param pointer rpg.ToolPointer
function Brush:render(pointer)
    local e = self.editor
    local map = e.map
    local x = map.ox + pointer.col * map.w
    local y = map.oy - (pointer.row + 1) * map.h
    local stamp = not self.eraser and e.palette.stamp
    if stamp then
        if pointer.down then return end
        local valid = stamp:fits(e.selected_layer, pointer.col, pointer.row)
        stamp:preview(map, pointer.col, pointer.row)
        local w, h = stamp.area.w * map.w, stamp.area.h * map.h
        UI.border(x, y + map.h - h, w, h, valid and hover or erase, 2/e.canvas.zoom)
        return
    end
    local erasing = self.eraser or (pointer.down and pointer.right)
    if not erasing and not pointer.down and e.selected_tile then
        e.selected_tile:draw(x + map.w/2, y + map.h/2, map.timer, 0.5)
    end
    UI.border(x, y, map.w, map.h, erasing and erase or hover, 1/e.canvas.zoom)
end

return Brush
