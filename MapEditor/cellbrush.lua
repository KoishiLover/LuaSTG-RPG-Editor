local api = require("api")
local UI = require("lib.rpg.ui")
local CollisionType = require("RPG.Collision").type

local hover = api.Color(255, 255, 255, 255)

---@class rpg.CellBrush : rpg.EditorTool
local CellBrush = {}
CellBrush.__index = CellBrush

---@param editor rpg.Editor
function CellBrush.new(editor, panel)
    return setmetatable({editor = editor, panel = panel}, CellBrush)
end

-- 每笔只记录一个目标，擦除事件时 after 为 nil，碰撞状态保持原样。
local function paint(stroke, x, y)
    local before = stroke.get(stroke.target, x, y)
    local after = stroke.after
    if before == after then return end
    if stroke.is_event and before and after
        and before.trigger == after.trigger and before.id == after.id then return end

    local changes = stroke.changes
    changes[#changes + 1] = {x = x, y = y, before = before, after = after}
    stroke.set(stroke.target, x, y, after)
end

local function extend(stroke, x, y)
    local dx = x - stroke.x
    local dy = y - stroke.y

    local steps = math.max(math.abs(dx), math.abs(dy))

    for i = 1, steps do
        local col = stroke.x + math.floor(dx * i / steps + 0.5)
        local row = stroke.y + math.floor(dy * i / steps + 0.5)

        paint(stroke, col, row)
    end

    stroke.x, stroke.y = x, y
end

---@param pointer rpg.ToolPointer
function CellBrush:update(pointer)
    local map, panel = self.editor.map, self.panel
    local x, y = pointer.col, pointer.row

    if pointer.pressed then
        local stroke = {x = x, y = y, changes = {}, is_event = panel.is_event}
        if panel.is_event then
            stroke.target = map.events
            stroke.get, stroke.set = map.events.get_event, map.events.set_event
            if not pointer.right then
                stroke.after = {trigger = panel.selected, id = panel.event_id}
            end
        else
            stroke.target = map.collision
            stroke.get, stroke.set = map.collision.get_collision, map.collision.set_collision
            stroke.after = pointer.right and CollisionType.NORMAL or panel.selected
        end
        self.stroke = stroke
        paint(stroke, x, y)

    elseif self.stroke then
        extend(self.stroke, x, y)
    end
end

local function apply(stroke, field)
    for _, change in ipairs(stroke.changes) do
        stroke.set(stroke.target, change.x, change.y, change[field])
    end
end

function CellBrush:finish()
    local stroke = self.stroke
    self.stroke = nil

    if not stroke or #stroke.changes == 0 then
        return
    end

    stroke.apply = apply

    self.editor.history:push(stroke)
end

---@param pointer rpg.ToolPointer
function CellBrush:render(pointer)
    local editor = self.editor
    local map = editor.map

    local x = map.ox + pointer.col * map.w
    local y = map.oy - (pointer.row + 1) * map.h

    UI.border(
        x, y,
        map.w, map.h,
        hover,
        1 / editor.canvas.zoom
    )
end

return CellBrush
