local api = require("api")
local UI = require("lib.rpg.ui")
local Layers = require("lib.rpg.layers")
local AutoTile = require("lib.rpg.autotile")

local text = api.Color(255, 224, 230, 240)
local muted = api.Color(255, 167, 180, 198)
local accent = api.Color(255, 131, 218, 196)
local erase = api.Color(255, 255, 135, 125)
local field = api.Color(255, 48, 54, 66)
local hot = api.Color(255, 65, 73, 91)
local active = api.Color(255, 39, 74, 73)

local Panel = {}
Panel.__index = Panel

local function inside(e, x, y, w, h)
    return e.mouse_x >= x and e.mouse_x < x+w and e.mouse_y > y and e.mouse_y <= y+h
end

local function card(panel, i)
    local w = (panel.editor.palette_width - 24) / 2
    return 8 + ((i-1) % 2) * (w+8), panel.top - 44 - math.ceil(i/2)*116, w, 108
end

function Panel:update(clicked)
    local e = self.editor
    self.hovered = nil
    if not inside(e, 0, e.statusbar_height, e.palette_width, self.top-e.statusbar_height) then
        return false
    end
    for i, style in ipairs(self.atlas.styles) do
        if inside(e, card(self, i)) then
            self.hovered = i
            if clicked then self.selected = style end
            break
        end
    end
    if clicked and inside(e, 8, self.top-562, e.palette_width-16, 36) then
        e.status_frames = 0
        -- 在地面上新建时，保留更上方的装饰层，方便继续摆放睡莲等物件。
        local above = e.map.render_list[Layers.index(e) + 1]
        local z = above and (e.selected_layer.z + above.z) / 2
        local ok, err = Layers.add(e, "水面", z)
        if ok then e.layer_panel:reveal() else e:status(err, true) end
    end
    return true
end

-- 在缩略图中直接展示完整池塘，九格分别对应四角、四岸和中心。
local preview = {28, 124, 112, 31, 255, 241, 7, 199, 193}
function Panel:render()
    local e, top = self.editor, self.top
    local width = e.palette_width - 16
    UI.text("自动水面", 16, top-46, width, 44, text)
    for i, style in ipairs(self.atlas.styles) do
        local x, y, w, h = card(self, i)
        local selected = style == self.selected
        UI.rect(x, y, w, h, selected and active or (self.hovered == i and hot or field))
        for j, code in ipairs(preview) do
            local px = x + w/2 + ((j-1)%3 - 1) * 24
            local py = y + 65 - (math.floor((j-1)/3) - 1) * 24
            e:get_tile(self.atlas.id, style.ids[code]):draw(px, py, e.map.timer, 1, 0, 0.75)
        end
        UI.text(style.name, x, y, w, 30, selected and accent or text, 0x05)
        if selected then UI.border(x, y, w, h, accent, 2) end
    end
    local y = top - 562
    UI.rect(8, y, width, 36, inside(e, 8, y, width, 36) and hot or field)
    UI.text("+ 新建水面层", 8, y, width, 36, accent, 0x05)
    UI.text("左键绘制    右键擦水", 14, y-44, width, 32, text)
    UI.text("Shift + 拖动绘制矩形", 14, y-76, width, 32, text)
    UI.text("B 返回普通画笔", 14, y-108, width, 32, text)
    UI.text("单独建层可保留草地", 14, y-148, width, 32, muted)
end

---@class rpg.WaterBrush : rpg.EditorTool
local WaterBrush = {}
WaterBrush.__index = WaterBrush

function WaterBrush.new(editor, entry)
    local atlas = AutoTile.new(entry)
    local panel = setmetatable({
        editor = editor, top = editor.height - editor.toolbar_height,
        atlas = atlas, selected = atlas.styles[2] or atlas.styles[1],
    }, Panel)
    return setmetatable({editor = editor, panel = panel}, WaterBrush)
end

local function bounds(s, x, y)
    return math.min(s.x0, x), math.min(s.y0, y), math.max(s.x0, x), math.max(s.y0, y)
end

local function extend(s, x, y)
    if x == s.x and y == s.y then return end
    if s.rect then
        -- 每次从按下前的状态预览，缩小或反向拖动也不会留下多余图块。
        s:reset()
        s:paint(bounds(s, x, y))
    else
        local dx, dy = x - s.x, y - s.y
        local steps = math.max(math.abs(dx), math.abs(dy))
        for i = 1, steps do
            local col = s.x + math.floor(dx * i / steps + 0.5)
            local row = s.y + math.floor(dy * i / steps + 0.5)
            s:paint(col, row, col, row)
        end
    end
    s.x, s.y = x, y
end

function WaterBrush:update(p)
    if p.pressed then
        local e, panel = self.editor, self.panel
        local s = panel.atlas:begin(e, e.selected_layer, panel.selected, p.right)
        s.x0, s.y0, s.x, s.y = p.col, p.row, p.col, p.row
        s.rect = api.GetKeyState(api.Keyboard.LeftShift) or api.GetKeyState(api.Keyboard.RightShift)
        s:paint(p.col, p.row, p.col, p.row)
        self.stroke = s
    elseif self.stroke then
        extend(self.stroke, p.col, p.row)
    end
end

function WaterBrush:finish()
    local s = self.stroke
    if not s then return end
    local p = self.editor.tools.pointer
    if not p.down and p.col then extend(s, p.col, p.row) end
    s:commit()
    self.stroke = nil
end

function WaterBrush:render(p)
    local e, s = self.editor, self.stroke
    local map = e.map
    local left, top, right, bottom = p.col, p.row, p.col, p.row
    if s and s.rect then left, top, right, bottom = bounds(s, p.col, p.row) end
    UI.border(map.ox + left * map.w, map.oy - (bottom+1) * map.h,
        (right-left+1)*map.w, (bottom-top+1)*map.h, p.right and erase or accent, 2/e.canvas.zoom)
end

return WaterBrush
