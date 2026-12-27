local api = require("api")
local UI = require("lib.rpg.ui")
local MapIO = require("lib.rpg.map_io")
local Stamp = require("lib.rpg.stamp")
local BlockDialog = require("lib.rpg.block_dialog")
local outline = api.Color(255, 131, 218, 196)
local hover = api.Color(220, 232, 241, 251)
local invalid = api.Color(255, 255, 110, 100)

---@class rpg.ObjectTool : rpg.EditorTool
local ObjectTool = {is_object = true}
ObjectTool.__index = ObjectTool

function ObjectTool.new(editor, moving)
    return setmetatable({editor = editor, moving = moving}, ObjectTool)
end

-- 用同一个物件引用回放，移除后再插入时保留原索引和相同行的遮挡关系。
local function apply(entry, field)
    local layer, obj = entry.layer, entry.obj
    local pos = entry[field]
    if not pos then
        layer:remove(obj)
        return
    end
    if not layer:contains(obj) then layer:add(obj, entry.index) end
    layer:move(obj, pos.x, pos.y)
end

local function record(editor, obj, index, before, after)
    editor.history:push({
        layer = editor.map.objects, obj = obj, index = index,
        before = before, after = after, apply = apply,
    })
end

function ObjectTool:remove(obj)
    local editor = self.editor
    local index = editor.map.objects:remove(obj)
    if not index then return end
    record(editor, obj, index, {x = obj.x, y = obj.y}, nil)
    if editor.selected_object == obj then editor.selected_object = nil end
end

-- 碰撞框也决定物件的脚底排序。历史记录保留各自的矩形，修改时整表替换。
local function apply_block(entry, field)
    entry.obj.block = entry[field]
    entry.layer.sorted = nil
end

function ObjectTool:set_block(obj, block)
    local e = self.editor
    local layer = e.map.objects
    if not layer:contains(obj) then return end
    layer.check_block(block, obj.w, obj.h)
    local old = obj.block
    if old == block or (old and block and old.x == block.x and old.y == block.y
        and old.w == block.w and old.h == block.h) then return end
    local entry = {layer = layer, obj = obj, before = old, after = block, apply = apply_block}
    entry:apply("after")
    e.history:push(entry)
    e.status_frames = 0
end

function ObjectTool:edit_block()
    local e = self.editor
    if e.map.objects:contains(e.selected_object) then
        e.dialog = BlockDialog.new(e, e.selected_object)
    else
        e:status("请先选择一个物件", true)
    end
end

local function apply_rotation(entry, field)
    local obj, shape = entry.obj, entry[field]
    entry.layer.cell_count = entry.layer.cell_count - #obj.tiles + #shape.tiles
    obj.w, obj.h = shape.w, shape.h
    obj.tiles, obj.block = shape.tiles, shape.block
    -- 脚底排序取决于高度及碰撞框，即使物件的左上角没动也要重新排序。
    entry.layer.sorted = nil
end

function ObjectTool:rotate(turns)
    local e = self.editor
    local layer, obj = e.map.objects, e.selected_object
    if not layer:contains(obj) or self.drag then return false end
    local shape = Stamp.turn(e, obj, turns)
    if layer.cell_count - #obj.tiles + #shape.tiles > MapIO.max_cells then
        e:status("物件总格数超过限制", true)
        return false
    end
    if not layer:fits(shape, obj.x, obj.y) then
        e:status("旋转后会超出地图，请先将物件向内移动", true)
        return false
    end
    local entry = {
        layer = layer, obj = obj, apply = apply_rotation,
        before = {w = obj.w, h = obj.h, tiles = obj.tiles, block = obj.block}, after = shape,
    }
    entry:apply("after")
    e.history:push(entry)
    return true
end

function ObjectTool:place(x, y)
    local editor = self.editor
    local layer = editor.map.objects
    local source = editor.palette.object_template
    if not source or not layer:fits(source, x, y) then return end
    if layer.cell_count + #source.tiles > MapIO.max_cells then
        editor:status("物件总格数超过限制", true)
        return
    end
    local b = source.block
    local obj = layer:add({
        x = x, y = y, w = source.w, h = source.h,
        name = source.name, tiles = source.tiles,
        block = b and {x = b.x, y = b.y, w = b.w, h = b.h},
    })
    record(editor, obj, obj._index, nil, {x = x, y = y})
    editor.selected_object = obj
end

function ObjectTool:update(p)
    local editor = self.editor
    local layer = editor.map.objects
    if p.pressed then
        if p.right then
            self:remove(layer:pick(p.col, p.row))
        elseif not self.moving then
            self:place(p.col, p.row)
        else
            local cycle = api.GetKeyState(api.Keyboard.LeftAlt) or api.GetKeyState(api.Keyboard.RightAlt)
            local obj = layer:pick(p.col, p.row, cycle and editor.selected_object)
            editor.selected_object = obj
            if obj then
                self.drag = {obj = obj, x = obj.x, y = obj.y, dx = p.col - obj.x, dy = p.row - obj.y}
            end
        end
    elseif self.drag then
        local d = self.drag
        layer:move(d.obj, p.col - d.dx, p.row - d.dy)
    end
end

function ObjectTool:finish()
    local d = self.drag
    if not d then return end
    self.drag = nil
    local obj = d.obj
    local p = self.editor.tools.pointer
    local layer = self.editor.map.objects
    -- 释放时可能跳过了最后一格；拖出画布或放到无效位置时恢复原位。
    if not p.col or not layer:move(obj, p.col - d.dx, p.row - d.dy) then
        layer:move(obj, d.x, d.y)
        return
    end
    if obj.x == d.x and obj.y == d.y then return end
    record(self.editor, obj, obj._index, {x = d.x, y = d.y}, {x = obj.x, y = obj.y})
end

local function border(editor, obj, x, y, color, thickness)
    local map = editor.map
    UI.border(map.ox + x * map.w, map.oy - (y + obj.h) * map.h,
        obj.w * map.w, obj.h * map.h, color, thickness / editor.canvas.zoom)
end

function ObjectTool:render(p)
    local e = self.editor
    local map, layer = e.map, e.map.objects
    if self.moving then
        local obj = e.selected_object
        if layer:contains(obj) then
            border(e, obj, obj.x, obj.y, outline, 2)
            if obj.block then
                BlockDialog.draw_box(obj.block, map.ox + obj.x * map.w, map.oy - obj.y * map.h,
                    map.w, map.h, 1 / e.canvas.zoom)
            end
        end
        if self.drag then
            local x, y = p.col - self.drag.dx, p.row - self.drag.dy
            if not layer:fits(obj, x, y) then border(e, obj, x, y, invalid, 2) end
        elseif p.col then
            local target = layer:pick(p.col, p.row)
            if target and target ~= obj then border(e, target, target.x, target.y, hover, 1) end
        end
    elseif not p.down then
        local obj = e.palette.object_template
        if not obj then return end
        local valid = layer:fits(obj, p.col, p.row)
        layer:draw_object(obj, p.col, p.row, map.ox, map.oy, map.timer, 0.6)
        border(e, obj, p.col, p.row, valid and outline or invalid, 2)
    end
end

return ObjectTool
