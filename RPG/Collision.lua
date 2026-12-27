---@enum rpg.CollisionType
local CollisionType = {}

CollisionType.NORMAL = 1
CollisionType.BLOCK = 2 

---@class rpg.Collision
local Collision = {} 

Collision.type = CollisionType 
Collision.__index = Collision 

---创建一个碰撞系统
---@param columns int 
---@param rows int 
---@param w number 
---@param h number 
---@param ox number 
---@param oy number 
function Collision.new(columns, rows, w, h, ox, oy)
    local self = setmetatable({}, Collision)

    self.ox = ox 
    self.oy = oy 
    self.columns = columns 
    self.rows = rows 
    self.w = w 
    self.h = h 
    self.data = {}

    return self 
end
---检测cell坐标是否位于地图之内
---@param x int 
---@param y int
function Collision:in_bounds(x,y) 
    assert(x == math.floor(x) and y == math.floor(y) ,"坐标必须是整数") 
    return  x >= 0 and 
            x <= self.columns-1 and 
            y >=0 and 
            y <= self.rows - 1 
end
---获取cell的在存储表中的索引
---@param x int 
---@param y int 
function Collision:get_index(x,y)
    return y * self.columns + x +1
end
---设置cell的碰撞
---@see rpg.CollisionType 
---@param x int 
---@param y int 
---@param collision_type rpg.CollisionType 碰撞类型 
function Collision:set_collision(x,y,collision_type)
    if not self:in_bounds(x,y) then 
        return 
    end 
    assert(collision_type == self.type.NORMAL or collision_type == self.type.BLOCK, "无效的通行类型")
    self.data[self:get_index(x,y)] = collision_type == self.type.BLOCK and collision_type or nil
end

---获取通行类型
---@param x int 
---@param y int 
---@return rpg.CollisionType
function Collision:get_collision(x,y)
    if not self:in_bounds(x,y) then 
        return self.type.BLOCK
    end 

    local index = self:get_index(x,y) 
    return self.data[index] or self.type.NORMAL
end

function Collision:get_cell(x,y)
    local ix = math.floor((x - self.ox) / self.w) 
    local iy = math.floor((self.oy - y) / self.h) 
    return ix,iy 
end

-- 返回脚底矩形覆盖的首末格。右边或下边刚好贴到格线时，不包含格线另一侧。
function Collision:cell_range(px, py, half_width, half_height)
    local hw, hh = half_width or 0, half_height or 0
    local x, y = px - self.ox, self.oy - py
    local left = math.floor((x - hw) / self.w)
    local top = math.floor((y - hh) / self.h)
    local right = hw > 0 and math.ceil((x + hw) / self.w) - 1 or left
    local bottom = hh > 0 and math.ceil((y + hh) / self.h) - 1 or top
    return left, top, right, bottom
end

-- 省略半尺寸时仍支持原来的点检测。
function Collision:can_move(px, py, half_width, half_height)
    local left, top, right, bottom = self:cell_range(px, py, half_width, half_height)
    if left < 0 or top < 0 or right >= self.columns or bottom >= self.rows then return false end
    for row = top, bottom do
        for col = left, right do
            if self:get_collision(col, row) == self.type.BLOCK then return false end
        end
    end
    if self.objects then
        return not self.objects:blocks((px - self.ox) / self.w, (self.oy - py) / self.h,
            (half_width or 0) / self.w, (half_height or 0) / self.h)
    end
    return true
end

return Collision
