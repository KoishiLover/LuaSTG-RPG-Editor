-- 图块画笔按格写入，物件工具则用同一组 Tile 创建独立实例。
---@class rpg.Stamp
local Stamp = {}
Stamp.__index = Stamp

function Stamp.template(editor, set_id, area)
    local tiles = {}
    local columns = editor.tilesets[set_id].columns
    for y = 0, area.h - 1 do
        for x = 0, area.w - 1 do
            tiles[#tiles+1] = editor:get_tile(set_id, (area.y + y) * columns + area.x + x)
        end
    end
    return {name = area.name, w = area.w, h = area.h, tiles = tiles, block = area.block}
end

-- 只匹配完整的家具。框选包含家具的其他区域、单独选中椅背时仍允许平面旋转。
function Stamp.facing(editor, source)
    if not source then return end
    local first = source.tiles[1]
    local entry = editor.tileset_config.by_id[first.set_id]
    local area = entry.stamp_by_id[first.id]
    if not area or not area.views or source.w ~= area.w or source.h ~= area.h then return end
    for i, tile in ipairs(source.tiles) do
        local col = area.x + (i-1) % area.w
        local row = area.y + math.floor((i-1) / area.w)
        if tile.set_id ~= entry.id or tile.id ~= row * entry.columns + col or tile.turns ~= 0 then return end
    end
    return area
end

-- 地图行号向下增长。旋转格子和小数碰撞矩形时都以组合的左上角为定位点。
local function rotate_rect(x, y, w, h, width, height, turns)
    if turns == 1 then return height - (y + h), x, h, w end
    if turns == 2 then return width - (x + w), height - (y + h), w, h end
    return y, width - (x + w), h, w
end

-- 物件和笔刷可能共用旧的 tiles 数组，每次旋转都产生一个独立的新布局。
function Stamp.rotate(editor, source, turns)
    turns = turns % 4
    if turns == 0 then return source end
    local w, h = source.w, source.h
    local result = {name = source.name, w = w, h = h, tiles = {}}
    if turns % 2 == 1 then result.w, result.h = h, w end
    for i, tile in ipairs(source.tiles) do
        local x, y = rotate_rect((i-1) % w, math.floor((i-1) / w), 1, 1, w, h, turns)
        result.tiles[y * result.w + x + 1] = editor:get_tile(tile.set_id, tile.id, (tile.turns + turns) % 4)
    end
    local b = source.block
    if b then
        local x, y, bw, bh = rotate_rect(b.x, b.y, b.w, b.h, w, h, turns)
        result.block = {x = x, y = y, w = bw, h = bh}
    end
    return result
end

-- 正面和侧面可能宽度不同。自定义碰撞框也跟着琴身等比例缩放。
function Stamp.resize_block(block, from_width, to_width)
    if not block or from_width == to_width then return block end
    local scale = to_width / from_width
    return {x = block.x * scale, y = block.y, w = block.w * scale, h = block.h}
end

function Stamp.turn(editor, source, turns)
    local current = Stamp.facing(editor, source)
    if not current then return Stamp.rotate(editor, source, turns) end
    local area = current.views[(current.facing - 1 + turns) % 4 + 1]
    local template = Stamp.template(editor, area.set_id, area)
    template.block = Stamp.resize_block(source.block, source.w, template.w)
    return template, area
end

function Stamp.new(area)
    local self = setmetatable({area = area, cells = {}, offsets = {}}, Stamp)
    for dy = 0, area.h - 1 do
        for dx = 0, area.w - 1 do
            local tile = area.tiles[dy * area.w + dx + 1]
            local cell = {x = dx, y = dy, tile = tile}
            self.cells[#self.cells + 1] = cell
            self.offsets[cell.tile] = cell
        end
    end
    return self
end

function Stamp:fits(layer, x, y)
    return x >= 0 and y >= 0 and x + self.area.w <= layer.columns and y + self.area.h <= layer.rows
end

-- 从点中的任意一格反推左上角，逐格核对，避免擦掉旁边的其他内容。
function Stamp:locate(layer, col, row)
    local offset = self.offsets[layer:get_tile(col, row)]
    if not offset then return end
    local x, y = col - offset.x, row - offset.y
    if not self:fits(layer, x, y) then return end
    for _, cell in ipairs(self.cells) do
        if layer:get_tile(x + cell.x, y + cell.y) ~= cell.tile then return end
    end
    return x, y
end

function Stamp:place(editor, x, y, erase)
    local layer = editor.selected_layer
    if erase then
        x, y = self:locate(layer, x, y)
        if not x then return end
    elseif not self:fits(layer, x, y) then
        return
    end
    local changes = {}
    for _, cell in ipairs(self.cells) do
        local col, row = x + cell.x, y + cell.y
        local before = layer:get_tile(col, row)
        local after
        if not erase then after = cell.tile end
        if before ~= after then
            changes[#changes + 1] = {x = col, y = row, before = before, after = after}
            layer:set_tile(col, row, after)
        end
    end
    editor.history:commit(layer, changes)
end

function Stamp:preview(map, x, y)
    -- 预览整张大图集时只绘制能落在地图上的部分。
    local cols = math.min(self.area.w, map.columns - x)
    local rows = math.min(self.area.h, map.rows - y)
    for row = 0, rows - 1 do
        local py = map.oy - (y + row + 0.5) * map.h
        for col = 0, cols - 1 do
            local px = map.ox + (x + col + 0.5) * map.w
            self.cells[row * self.area.w + col + 1].tile:draw(px, py, map.timer, 0.6)
        end
    end
end

return Stamp
