local api = require('api')
local UI = require("lib.rpg.ui") 
local hover = api.Color(255, 131, 218, 196)
local erase = api.Color(255, 255, 135, 125)
---@class rpg.Bucket : rpg.EditorTool
local Bucket =  {}
Bucket.__index = Bucket 

---@param editor rpg.Editor
---@return rpg.Bucket
function Bucket.new(editor)
    local self = setmetatable({},Bucket) 
    self.editor = editor
    return self 
end

function Bucket:update(pointer)
    ---获取目标图块
    if not pointer.pressed then 
        return 
    end

    local editor = self.editor
    local layer = editor.selected_layer

    local x = pointer.col
    local y =pointer.row

    local before = layer:get_tile(x,y)
    local after = editor.selected_tile

    if pointer.right then 
        after = nil 
    elseif not after then 
        return 
    end

    if before == after then
        return 
    end

    local changes = {}
    local function visit(col,row)
        if col < 0 or col >= layer.columns or row < 0 or row >= layer.rows then
            return
        end
        if layer:get_tile(col, row) ~= before then 
            return 
        end 
        changes[#changes + 1] = {
            x = col,
            y = row,
            before = before,
            after = after
        }
        layer:set_tile(col, row, after)
    end
    visit(x,y)
    local head = 1
    while head <= #changes do 
        local cell = changes[head] 
        head = head + 1

        visit(cell.x-1,cell.y) 
        visit(cell.x+1,cell.y) 
        visit(cell.x, cell.y-1)
        visit(cell.x, cell.y+1)
    end
    editor.history:commit(layer,changes)
end

function Bucket:render(pointer)
    local editor = self.editor
    local map = editor.map

    local x = map.ox + pointer.col * map.w
    local y = map.oy - (pointer.row + 1) * map.h

    local color = pointer.right and erase or hover

    UI.border(x,y,map.w,map.h,color,1/editor.canvas.zoom)
end

function Bucket:finish()
end

return Bucket
