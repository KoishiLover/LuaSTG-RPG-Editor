---@enum rpg.TriggerType
local Trigger = { ENTER = 1, ACTION = 2 }

---@class rpg.MapEvent
---@field trigger rpg.TriggerType
---@field id? string

---@class rpg.EventSystem
local EventSystem = {}
EventSystem.__index = EventSystem
EventSystem.trigger = Trigger

-- 复用地图的坐标转换和边界，事件不读写通行状态。
---@param grid rpg.Collision
function EventSystem.new(grid)
    local self = setmetatable({}, EventSystem)
    self.grid = grid
    ---@type table<integer, rpg.MapEvent>
    self.data = {}
    self.handlers = {}
    self.on_event = nil
    return self
end

---@param event? rpg.MapEvent 传入 nil 清除事件
function EventSystem:set_event(x, y, event)
    if not self.grid:in_bounds(x, y) then return end
    local index = self.grid:get_index(x, y)
    if event == nil then
        self.data[index] = nil
        return
    end
    assert(event.trigger == Trigger.ENTER or event.trigger == Trigger.ACTION, "无效的事件触发方式")
    assert(event.id == nil or (type(event.id) == "string" and event.id:find("%S")), "无效的事件 ID")
    self.data[index] = {trigger = event.trigger, id = event.id}
end

---@return rpg.MapEvent|nil
function EventSystem:get_event(x, y)
    if self.grid:in_bounds(x, y) then
        return self.data[self.grid:get_index(x, y)]
    end
    return nil
end

---回调按地图注册，不写入地图文件。
---@param id string
---@param callback fun(character: rpg.Character, x: integer, y: integer, event: rpg.MapEvent)
function EventSystem:register(id, callback)
    assert(type(id) == "string" and id:find("%S"), "无效的事件 ID")
    assert(type(callback) == "function", "事件回调必须是函数")
    self.handlers[id] = callback
end

local function dispatch(self, character, x, y, trigger)
    local event = self:get_event(x, y)
    if not event or event.trigger ~= trigger then return false end
    local callback = self.handlers[event.id] or self.on_event
    if not callback then return false end
    callback(character, x, y, event)
    return true
end

function EventSystem:on_enter(character, old_x, old_y)
    -- 只有脚底中心跨格才触发，碰撞框边缘可以提前进入相邻格。
    local ox, oy = self.grid:get_cell(old_x, old_y)
    local x, y = self.grid:get_cell(character.x, character.y)
    if x == ox and y == oy then return false end
    return dispatch(self, character, x, y, Trigger.ENTER)
end

-- 地图行号向下递增。交互只检查前方相邻的一排或一列，横向范围取脚底投影。
local offsets = {front = {0, 1}, back = {0, -1}, left = {-1, 0}, right = {1, 0}}

function EventSystem:interact(character)
    local offset = offsets[character.orient]
    if not offset then return false end
    local grid = self.grid
    local x, y = grid:get_cell(character.x, character.y)
    local dx, dy = offset[1], offset[2]
    local tx, ty = x + dx, y + dy
    -- 不做通行检查，允许对着被床、钢琴等物件阻挡的事件格按 Z。
    if dispatch(self, character, tx, ty, Trigger.ACTION) then return true end

    local left, top, right, bottom = grid:cell_range(character.x, character.y,
        character.half_width, character.half_height)
    -- 正前方没有可执行事件时，再从近到远检查矩形跨到的邻格，一次只派发一个事件。
    local lo, hi, center = left, right, x
    if dx ~= 0 then lo, hi, center = top, bottom, y end
    for d = 1, math.max(center-lo, hi-center) do
        local sx, sy = d*math.abs(dy), d*math.abs(dx)
        if center-d >= lo and dispatch(self, character, tx-sx, ty-sy, Trigger.ACTION) then return true end
        if center+d <= hi and dispatch(self, character, tx+sx, ty+sy, Trigger.ACTION) then return true end
    end
    return false
end

return EventSystem
