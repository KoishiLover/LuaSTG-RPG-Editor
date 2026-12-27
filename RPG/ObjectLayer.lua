-- 物件坐标是左上格。tiles 按行排列，block 是相对左上角的碰撞矩形（单位为格）。
---@class rpg.MapObject
---@field x integer
---@field y integer
---@field w integer
---@field h integer
---@field tiles rpg.Tile[]
---@field name? string
---@field block? {x:number, y:number, w:number, h:number}

---@class rpg.ObjectLayer
local ObjectLayer = {}
ObjectLayer.__index = ObjectLayer

function ObjectLayer.new(columns, rows, w, h)
    return setmetatable({
        columns = columns, rows = rows, w = w, h = h,
        items = {}, cell_count = 0,
    }, ObjectLayer)
end

local function integer(n)
    return type(n) == "number" and n % 1 == 0
end

function ObjectLayer:fits(obj, x, y)
    return integer(x) and integer(y) and x >= 0 and y >= 0
        and x + obj.w <= self.columns and y + obj.h <= self.rows
end

function ObjectLayer.check_block(block, w, h)
    if block == nil then return end
    assert(type(block) == "table" and type(block.x) == "number" and type(block.y) == "number"
        and type(block.w) == "number" and type(block.h) == "number"
        and block.x >= 0 and block.y >= 0 and block.w > 0 and block.h > 0
        and block.x + block.w <= w and block.y + block.h <= h, "物件碰撞矩形无效")
end

function ObjectLayer:contains(obj)
    return obj ~= nil and self.items[obj._index] == obj
end

-- items 保留放置顺序，撤销删除时插回原位，保证同一行的前后关系不变。
---@param obj rpg.MapObject
---@param index? integer
function ObjectLayer:add(obj, index)
    assert(not obj._index, "物件已在图层中")
    assert(integer(obj.w) and integer(obj.h) and obj.w > 0 and obj.h > 0
        and self:fits(obj, obj.x, obj.y), "物件尺寸或坐标无效")
    assert(type(obj.tiles) == "table" and #obj.tiles == obj.w * obj.h, "物件图块数量不符")
    assert(obj.name == nil or type(obj.name) == "string", "物件名称无效")
    ObjectLayer.check_block(obj.block, obj.w, obj.h)
    index = index or #self.items + 1
    assert(integer(index) and index >= 1 and index <= #self.items + 1, "物件序号无效")
    table.insert(self.items, index, obj)
    for i = index, #self.items do self.items[i]._index = i end
    self.cell_count = self.cell_count + #obj.tiles
    self.sorted = nil
    return obj
end

function ObjectLayer:remove(obj)
    if not self:contains(obj) then return end
    local index = obj._index
    table.remove(self.items, index)
    obj._index = nil
    for i = index, #self.items do self.items[i]._index = i end
    self.cell_count = self.cell_count - #obj.tiles
    self.sorted = nil
    return index
end

function ObjectLayer:move(obj, x, y)
    if not self:contains(obj) or not self:fits(obj, x, y) then return false end
    if obj.y ~= y then self.sorted = nil end
    obj.x, obj.y = x, y
    return true
end

local function foot(obj)
    local block = obj.block
    return obj.y + (block and block.y + block.h or obj.h)
end

local function behind(a, b)
    local ay, by = foot(a), foot(b)
    if ay == by then return a._index < b._index end
    return ay < by
end

function ObjectLayer:draw_order()
    if not self.sorted then
        local sorted = {}
        for i, obj in ipairs(self.items) do sorted[i] = obj end
        table.sort(sorted, behind)
        self.sorted = sorted
    end
    return self.sorted
end

---按绘制顺序从前往后查找。传入当前物件时继续选下方的物件，最后回到最上方。
---@return rpg.MapObject|nil
function ObjectLayer:pick(col, row, after)
    local list = self:draw_order()
    local first
    for i = #list, 1, -1 do
        local obj = list[i]
        if col >= obj.x and col < obj.x + obj.w and row >= obj.y and row < obj.y + obj.h then
            first = first or obj
            if not after then return obj end
            if obj == after then after = nil end
        end
    end
    return first
end

-- 坐标和半尺寸均以格为单位。矩形贴边允许通行，点检测保留左闭右开规则。
function ObjectLayer:blocks(x, y, half_width, half_height)
    local hw, hh = half_width or 0, half_height or 0
    local left, right, top, bottom = x-hw, x+hw, y-hh, y+hh
    for _, obj in ipairs(self.items) do
        local b = obj.block
        if b then
            local bx, by = obj.x + b.x, obj.y + b.y
            if left < bx+b.w and top < by+b.h
                and (right > bx or (hw == 0 and right == bx))
                and (bottom > by or (hh == 0 and bottom == by)) then
                return true
            end
        end
    end
    return false
end

function ObjectLayer:draw_object(obj, x, y, ox, oy, timer, alpha)
    for row = 0, obj.h - 1 do
        local py = oy - (y + row + 0.5) * self.h
        for col = 0, obj.w - 1 do
            obj.tiles[row * obj.w + col + 1]:draw(ox + (x + col + 0.5) * self.w, py, timer, alpha)
        end
    end
end

-- 角色的世界 y 向上，物件的行号向下。按脚底位置合并两个有序列表。
function ObjectLayer:render(ox, oy, timer, alpha, characters)
    characters = characters or {}
    local i = 1
    for _, obj in ipairs(self:draw_order()) do
        local bottom = oy - foot(obj) * self.h
        while characters[i] and characters[i].y > bottom do
            characters[i]:render(alpha)
            i = i + 1
        end
        self:draw_object(obj, obj.x, obj.y, ox, oy, timer, alpha)
    end
    while characters[i] do
        characters[i]:render(alpha)
        i = i + 1
    end
end

return ObjectLayer
