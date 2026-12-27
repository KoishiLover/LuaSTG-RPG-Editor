local api = require("api")
local UI = require("lib.rpg.ui")
local Collision = require("RPG.Collision")
local CollisionType = Collision.type 
local grid = api.Color(255, 57, 63, 75)
local block_color = api.Color(120, 255, 65, 65)
local trunk_color = api.Color(220, 255, 148, 55)
local Trigger = require("RPG.EventSystem").trigger
local enter_color = api.Color(195, 255, 210, 50)
local action_color = api.Color(195, 95, 199, 255)
---@class rpg.Canvas
local Canvas = {}
Canvas.__index = Canvas

---@param editor rpg.Editor
---@return rpg.Canvas
function Canvas.new(editor)
    local self = setmetatable({}, Canvas)

    self.editor = editor

    self.left = editor.palette_width
    self.right = editor.width - editor.layerpanel_width
    self.bottom = editor.statusbar_height
    self.top = editor.height - editor.toolbar_height

    self.w = self.right - self.left
    self.h = self.top - self.bottom

    self.cam_x = editor.map.ox
    self.cam_y = editor.map.oy
    self.zoom = 1

    self.dragging = false 
    self.middle_down = false 

    self.last_x = 0 
    self.last_y = 0

    return self
end

function Canvas:get_cell(mx,my)
    local map = self.editor.map

    if not map or not self:contains(mx,my) then 
        return nil
    end 

    local x,y = self:screen_to_map(mx,my) 
    local col,row = map.collision:get_cell(x,y)

    if map.collision:in_bounds(col,row) then
        return col, row, x, y
    end

end

function Canvas:render_grid()
    local map = self.editor.map

    local w,h = map.w, map.h
    local mw = map.columns * w
    local mh = map.rows * h 

    local t = 1/self.zoom

    for i = 0, map.columns - 1 do 
        UI.rect(map.ox + i*w, map.oy - mh, t,mh, grid)
    end
    for j = 0,map.rows-1 do 
        UI.rect(map.ox,map.oy - (j+1)*h,mw,t,grid) 
    end


end

function Canvas:render()
    local editor = self.editor
    local map = editor.map

    if not map then 
        return 
    end 

    local cam_x ,cam_y ,w ,h, zoom =self.cam_x , self.cam_y,self.w,self.h,self.zoom

    api.SetViewport(self.left, self.right, self.bottom, self.top)
    api.SetScissorRect(self.left, self.right, self.bottom, self.top)
    api.SetOrtho(cam_x, cam_x+w/zoom , cam_y - h/zoom, cam_y)

    map:render()
    if editor.edit_mode ~= editor.mode.TILE then
        self:render_collision()
    end
    if editor.edit_mode == editor.mode.EVENT then self:render_events() end
    if editor.show_grid then 
        self:render_grid() 
    end
    editor.tools:render()

    api.SetViewport(0, editor.width, 0, editor.height)
    api.SetScissorRect(0, editor.width, 0, editor.height)
    api.SetOrtho(0, editor.width, 0, editor.height)

end

function Canvas:contains(mx,my) 
    return mx >= self.left and mx < self.right and my > self.bottom and my <= self.top
end

function Canvas:screen_to_map(mx,my) 
    local x = self.cam_x + (mx - self.left) / self.zoom 
    local y = self.cam_y + (my - self.top) / self.zoom

    return x,y
end

function Canvas:update()
    local mx,my = self.editor.mouse_x,self.editor.mouse_y 
    local down = api.GetMouseState(1) 
    local pressed = down and not self.middle_down
    self.middle_down = down 

    if not self:contains(mx,my) then 
        self.dragging = false 
        return 
    end 

    if pressed then 
        self.dragging = true 
    elseif not down then    
        self.dragging = false 
    end 

    if self.dragging and not pressed then 
        local dx = mx - self.last_x
        local dy = my - self.last_y 

        self.cam_x = self.cam_x - dx / self.zoom 
        self.cam_y = self.cam_y - dy / self.zoom 
    end 

    self.last_x ,self.last_y = mx, my

    local wheel = api.GetMouseWheelDelta()
    if wheel ~= 0 then 
        local x,y = self:screen_to_map(mx,my) 
        local factor = wheel > 0 and 2 or 0.5

        self.zoom = math.max(0.25, math.min(8, self.zoom * factor))
        
        self.cam_x  = x -(mx - self.left) /self.zoom 
        self.cam_y  = y - (my - self.top) / self.zoom
    end
end

function Canvas:render_collision()
    local map = self.editor.map 
    local collision = map.collision 
    for row = 0, map.rows - 1 do 
        for col = 0,map.columns - 1 do
            if collision:get_collision(col,row) == CollisionType.BLOCK then
                local x = map.ox + col * map.w 
                local y = map.oy - (row + 1)*map.h 
                UI.rect(x,y,map.w,map.h,block_color)
            end
        end
    end
    for _, obj in ipairs(map.objects.items) do
        local b = obj.block
        if b then
            UI.rect(map.ox + (obj.x + b.x) * map.w, map.oy - (obj.y + b.y + b.h) * map.h,
                b.w * map.w, b.h * map.h, trunk_color)
        end
    end
end

function Canvas:render_events()
    local map = self.editor.map
    -- 事件标记缩进，给底下的阻挡色留出边缘。
    for index, event in pairs(map.events.data) do
        local col = (index - 1) % map.columns
        local row = math.floor((index - 1) / map.columns)
        local x = map.ox + (col + 0.2) * map.w
        local y = map.oy - (row + 0.8) * map.h
        local color = event.trigger == Trigger.ENTER and enter_color or action_color
        UI.rect(x, y, map.w * 0.6, map.h * 0.6, color)
    end
end

return Canvas
