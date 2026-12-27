-- 画笔和图层操作共用同一条时间线，每条记录负责回放自己的变更。
---@class rpg.History
local History = {}
History.__index = History

function History.new(limit)
    local self = setmetatable({}, History)
    self.limit = limit or 100
    self.undo_stack = {}
    self.redo_stack = {}
    self.saved_depth = 0
    return self
end

function History:mark_saved()
    self.saved_depth = #self.undo_stack
end

function History:is_dirty()
    return self.saved_depth ~= #self.undo_stack
end

function History:push(entry)
    local stack = self.undo_stack
    -- 撤销到保存点之前再画，保存点所在的重做分支将被舍弃。
    if self.saved_depth > #stack then self.saved_depth = -1 end
    stack[#stack + 1] = entry
    if #stack > self.limit then
        table.remove(stack, 1)
        self.saved_depth = math.max(-1, self.saved_depth - 1)
    end
    -- 撤销之后，只有产生真实改动才会开启新的编辑分支。
    self.redo_stack = {}
end

local function apply_stroke(entry, field)
    for _, change in ipairs(entry.changes) do
        -- 空格用 nil 表示，直接按字段读取，避免 and/or 把 nil 替换掉。
        entry.layer:set_tile(change.x, change.y, change[field])
    end
end

function History:commit(layer, changes)
    if #changes == 0 then return end
    self:push({layer = layer, changes = changes, apply = apply_stroke})
end

local function replay(source, target, field)
    local entry = table.remove(source)
    if not entry then return false end
    entry:apply(field)
    target[#target + 1] = entry
    return true
end

function History:undo()
    return replay(self.undo_stack, self.redo_stack, "before")
end

function History:redo()
    return replay(self.redo_stack, self.undo_stack, "after")
end

return History
