local api = require("api") 
local UI = require("lib.rpg.ui") 
local hover = api.Color(255, 131, 218, 196)
local erase = api.Color(255, 255, 135, 125)
local erase_fill = api.Color(60, 255, 135, 125)

---@class rpg.Rectangle:rpg.EditorTool
local Rectangle = {} 
Rectangle.__index = Rectangle 

---@param editor rpg.Editor 
---@return rpg.Rectangle
function Rectangle.new(editor)
    local self = setmetatable({},Rectangle) 
    self.editor = editor 
    self.drag = nil 
    return self 
end

function Rectangle:update(pointer)
    local editor = self.editor 
    local x,y = pointer.col , pointer.row

    if pointer.pressed then 
        local tile = editor.selected_tile 
        if pointer.right then 
            tile = nil
        elseif not tile then 
            return 
        end

        self.drag = {
            x1 = x , y1 = y,
            x2 = x , y2 = y,
            layer = editor.selected_layer ,
            tile = tile 
        }
    elseif self.drag then 
        self.drag.x2 = x 
        self.drag.y2 = y 
    end
end 

function Rectangle:render(pointer)
    local editor = self.editor
    local map = editor.map
    local drag =self.drag 
    local thickness = 1/editor.canvas.zoom

    if not drag then 
        local x = map.ox + pointer.col * map.w 
        local y = map.oy -(pointer.row + 1) *map.h 

        UI.border(x,y, map.w, map.h, hover, thickness) 
        return 
    end
    local left,top,right,bottom = self:get_bounds() 

    ---计算矩形的渲染坐标和尺寸
    local x = map.ox + left * map.w 
    local y = map.oy - (bottom+1) * map.h 
    local w = (right - left + 1) * map.w 
    local h =(bottom - top + 1) * map.h 
    ---绘制预览
    if drag.tile then 
        for row = top, bottom do 
            for col = left, right do 
                local px = map.ox + (col +0.5) * map.w 
                local py = map.oy - (row + 0.5) * map.h 

                drag.tile:draw(px,py,map.timer,0.5)
            end
        end
    else
        UI.rect(x,y,w,h,erase_fill) 
    end

    ---绘制外边框
    local color = drag.tile and hover or erase 

    UI.border(x,y,w,h,color,thickness)
end 

function Rectangle:finish()
    local drag = self.drag
    if not drag then 
        return 
    end 
    local left, top, right, bottom = self:get_bounds()

    local changes = {}
    local layer = drag.layer 
    local tile = drag.tile 

    for row = top, bottom do
        for col = left, right do
            local before = layer:get_tile(col, row)

            if before ~= tile then
                changes[#changes + 1] = {
                    x = col,
                    y = row,
                    before = before,
                    after = tile 
                }
                layer:set_tile(col, row, tile)
            end
        end
    end
    self.editor.history:commit(layer,changes) 
    self.drag =nil
end

function Rectangle:get_bounds()
    local drag = self.drag 
    local left = math.min(drag.x1,drag.x2) 
    local right = math.max(drag.x1,drag.x2) 
    local top = math.min(drag.y1,drag.y2 ) 
    local bottom = math.max(drag.y1,drag.y2)

    return left, top, right, bottom
end

return Rectangle 