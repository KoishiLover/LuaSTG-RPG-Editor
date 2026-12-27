local api = require("api")
local UI = require("lib.rpg.ui")
local Stamp = require("lib.rpg.stamp")

local text = api.Color(255, 226, 231, 241)
local accent = api.Color(255, 131, 218, 196)
local muted = api.Color(255, 168, 180, 198)
local field = api.Color(255, 48, 54, 66)
local active = api.Color(255, 39, 74, 73)
local hot = api.Color(255, 65, 73, 91)
local facing_names = {"正面", "朝左", "背面", "朝右"}
local facing_headers = {"正", "左", "背", "右"}
local controls = {
    {x = 0, w = 64, label = "左转 Q", turns = -1},
    {x = 112, w = 64, label = "右转 W", turns = 1},
    {x = 180, w = 44, label = "整图"},
}

---@class rpg.Palette
local Palette = {}
Palette.__index = Palette

---@param editor rpg.Editor
function Palette.new(editor)
    local self = setmetatable({},Palette) 
    self.editor = editor 

    self.items = {}
    for _, entry in ipairs(editor.tileset_config.tilesets) do
        if not entry.source_only then self.items[#self.items+1] = entry end
    end

    self.open = false 
    self.left_down = false 

    self.left = 8
    self.right = editor.palette_width - 8
    self.row_h  = 36

    self.button_top = editor.height - editor.toolbar_height - 44 
    self.menu_top = self.button_top - self.row_h 

    self.size = 28
    self.top = self.menu_top - 8 
    self.bottom = editor.statusbar_height + 94

    self.cols = math.floor((self.right - self.left) / self.size) 
    self.rows = math.floor((self.top - self.bottom)/ self.size) 

    self:set_tileset(editor.tileset_config.default)
    return self     

end

---@param id string 
function Palette:set_tileset(id) 
    local editor = self.editor 
    local set = assert(editor.tilesets[id],"未知图集:"..tostring(id)) 

    self.open = false 
    self.drag = nil
    if self.id == id  then 
        return 
    end 
    self.id = id 
    self.set = set 
    self.info = editor.tileset_config.by_id[id] 
    self.show_facings = self.info.facing_rows ~= nil

    editor.tileset = set

    self.scroll_x = 0
    self.scroll_y = 0

    self.selection = nil
    self.stamp = nil
    self.object_template = nil
    editor.selected_tile = nil 

end

local function single_mode()
    return api.GetKeyState(api.Keyboard.LeftAlt) or api.GetKeyState(api.Keyboard.RightAlt)
end

function Palette:area_for(id, single)
    local area = self.info.stamp_by_id[id]
    if area and not single then return area end
    local cell = {x = id % self.set.columns, y = math.floor(id / self.set.columns), w = 1, h = 1}
    if not single and self.info.placement == "object" then
        cell.name = self.info.display_name
    end
    return cell
end

-- selection 始终对应图集上的原始选框，template 对应实际落笔时的方向和尺寸。
function Palette:set_template(template)
    self.object_template = template
    if template.w == 1 and template.h == 1 then
        self.stamp = nil
        self.editor.selected_tile = template.tiles[1]
    else
        self.stamp = Stamp.new(template)
        self.editor.selected_tile = nil
    end
end

-- 预设物件自动进入 O 工具。手动框选仍可用 B 平铺，也可按 O 放到物件层。
function Palette:select_area(area, template)
    local editor = self.editor
    self.selection = area
    self:set_template(template or Stamp.template(editor, area.set_id or self.id, area))
    if area.placement == "tile" then
        -- 光照等覆盖图直接画在选中的图块层，避免被物件的脚底排序影响。
        editor.tools:select("brush")
    elseif area.name or editor.tools.current.is_object then
        editor.tools:select("object")
    elseif self.stamp then
        editor.tools:select("brush")
    end
end

function Palette:rotation_target()
    local e = self.editor
    local tool = e.tools.current
    if tool == e.tools.by_id.move then
        if e.map.objects:contains(e.selected_object) then return e.selected_object end
    elseif not tool.panel then
        return self.object_template
    end
end

function Palette:rotate(turns)
    local e = self.editor
    local target = self:rotation_target()
    if not target or self.open or self.drag or e.tools.active then return end
    e.status_frames = 0
    if e.tools.current == e.tools.by_id.move then
        e.tools.current:rotate(turns)
    else
        local template, area = Stamp.turn(e, target, turns)
        if area then
            self:set_tileset(area.catalog)
            self.show_facings = true
            self.selection = area
        end
        self:set_template(template)
    end
end

function Palette:select_all()
    local area = {x = 0, y = 0, w = self.set.columns, h = self.set.rows, name = "整图", placement = "tile"}
    self:select_area(area)
    local map = self.editor.map
    if (area.w > map.columns or area.h > map.rows) and (area.h > map.columns or area.w > map.rows) then
        self.editor:status("整张图集超出地图范围，可在左侧框选一部分", true)
    end
end

function Palette:over_control(button)
    local x, y = self.editor.mouse_x - self.left, self.editor.mouse_y - (self.bottom - 36)
    return x >= button.x and x < button.x + button.w and y >= 0 and y < 32
end

function Palette:render_controls()
    local target = self:rotation_target()
    local y = self.bottom - 36
    for _, button in ipairs(controls) do
        local enabled = not button.turns or target
        local hover = enabled and self:over_control(button)
        UI.rect(self.left + button.x, y, button.w, 32, hover and hot or field)
        local label = button.label
        if not button.turns and self.info.facing_rows then label = self.show_facings and "原图" or "四向" end
        UI.text(label, self.left + button.x, y, button.w, 32, enabled and text or muted, 0x05)
    end
    local face = Stamp.facing(self.editor, target)
    local angle = face and facing_names[face.facing] or (target and (target.tiles[1].turns * 90 .. "°") or "—")
    UI.text(angle, self.left + 64, y, 48, 32, accent, 0x05)
end

---@param tile rpg.Tile
---@return boolean
function Palette:select_tile(tile, map_col, map_row, object)
    local editor = self.editor
    if not editor.tile_keys[tile] then return false end
    local id, turns = tile.id, tile.turns
    self:set_tileset(tile.set_id)
    local area = self:area_for(id, single_mode())
    local template
    if object then
        -- 已放置的物件保存了旋转后的排列，反向推回原图集选框即可。
        local w, h = object.w, object.h
        if turns % 2 == 1 then w, h = h, w end
        for _, part in ipairs(object.tiles) do
            if part.set_id == tile.set_id then id = math.min(id, part.id) end
        end
        area = {x = id % self.set.columns, y = math.floor(id/self.set.columns), w = w, h = h, name = object.name}
        template = {name = object.name, w = object.w, h = object.h, tiles = object.tiles, block = object.block}
    else
        template = Stamp.rotate(editor, Stamp.template(editor, self.id, area), turns)
        if map_col and #template.tiles > 1 and not Stamp.new(template):locate(editor.selected_layer, map_col, map_row) then
            area = self:area_for(id, true)
            template = {w = 1, h = 1, tiles = {tile}}
        end
    end
    local face = Stamp.facing(editor, template)
    if face then
        self:set_tileset(face.catalog)
        self.show_facings = true
        self:select_area(face, template)
        if object then editor.tools:select("object") end
        return true
    end
    self.show_facings = false
    self:select_area(area, template)
    if object then self.editor.tools:select("object") end

    --计算图块所在行列
    local col = id % self.set.columns 
    local row = math.floor(id/self.set.columns)

    ---横向翻页
    self.scroll_x = math.min(math.floor(col/self.cols) * self.cols, math.max(0, self.set.columns-self.cols))
    ---纵向滚动
    if area.y < self.scroll_y or area.y + area.h > self.scroll_y + self.rows then
        local target = row - math.floor(self.rows/2)
        local limit = self.set.rows - self.rows 

        self.scroll_y = math.max(0, math.min(target, limit))
    end

    return true

end

---@param mx number 
---@param my number 
---@return integer|nil 
function Palette:menu_index(mx,my) 
    if not (mx >= self.left and mx < self.right and my <= self.menu_top) then 
        return nil 
    end 
    local index = math.floor((self.menu_top - my) / self.row_h)+1
    if self.items[index] then 
        return index 
    end
end

function Palette:render_menu()
    local x = self.left
    local y = self.menu_top 
    local w = self.right - x
    local h = self.row_h

    UI.rect(x,y,w ,h, field) 

    UI.text(self.info.display_name, x+10, y, w-42, h, text)

    for i = 0,4 do 
        local dy = self.open and i or 4-i 
        UI.rect(self.right-18-i,y+15+dy,2*i+1,1,accent)
    end

    if not self.open then 
        return 
    end 

    local editor =self.editor

    local hover = self:menu_index(editor.mouse_x,editor.mouse_y)

    for i ,item in ipairs(self.items) do 
        local bottom = y -i*h
        local current = item.id == self.id 
        local color =field 

        if i == hover then 
            color = hot 
        elseif current then 
            color =active 
        end 
        UI.rect(x,bottom,w,h,color)
        UI.text(item.display_name,x+10,bottom,w-80,h,current and accent or text)
        UI.text(tostring(item.tile_count),self.right-72,bottom,60,h,muted,0x06)
    end
end

---偏移量以图块为单位。普通滚轮滚动三行，Shift + 滚轮横向翻一页。
---@param wheel number
function Palette:scroll(wheel)
    if wheel == 0 then return end

    local step = wheel > 0 and -1 or 1
    local key = api.Keyboard
    if api.GetKeyState(key.LeftShift) or api.GetKeyState(key.RightShift) then
        local limit = math.max(0, self.set.columns - self.cols)
        self.scroll_x = math.max(0, math.min(limit, self.scroll_x + step * self.cols))
    else
        local limit = math.max(0, self.set.rows - self.rows)
        self.scroll_y = math.max(0, math.min(limit, self.scroll_y + step * 3))
    end
end

function Palette:contains(mx, my)
    return mx >= self.left and mx < self.right and my > self.bottom and my <= self.top
end

---将预览区坐标换算为原图集中的编号，空白区域没有图块。
---@return integer|nil
function Palette:get_id(mx, my)
    if not self:contains(mx, my) then return nil end
    local col = math.floor((mx - self.left) / self.size) + self.scroll_x
    local row = math.floor((self.top - my) / self.size) + self.scroll_y
    if col >= self.set.columns or row >= self.set.rows then return nil end
    return row * self.set.columns + col
end

-- 点击按配置选整件，跨格拖动则使用手动框选的矩形，支持从任一角开始。
function Palette:drag_area()
    local drag = self.drag
    if drag.first == drag.last then return self:area_for(drag.first, drag.single) end
    local columns = self.set.columns
    local x1, y1 = drag.first % columns, math.floor(drag.first / columns)
    local x2, y2 = drag.last % columns, math.floor(drag.last / columns)
    return {
        x = math.min(x1, x2), y = math.min(y1, y2),
        w = math.abs(x2 - x1) + 1, h = math.abs(y2 - y1) + 1,
    }
end

function Palette:update()
    local editor =self.editor
    local mx ,my = editor.mouse_x,editor.mouse_y
    local down = api.GetMouseState(0)
    local pressed = down and not self.left_down
    self.left_down = down 

    if self.drag then
        self.drag.last = self:get_id(mx, my) or self.drag.last
        if not down then
            self:select_area(self:drag_area())
            self.drag = nil
        end
        return true
    end

    if pressed and mx >= self.left and mx < self.right and my > self.menu_top and my <= self.button_top then 
        self.open = not self.open
        return true  
    end

    if self.open then 
        if pressed then 
            local index = self:menu_index(mx,my)
            self.open = false 
            if index then 
                self:set_tileset(self.items[index].id) 
            end
        end
        return true 
    end

    if pressed then
        for _, button in ipairs(controls) do
            if self:over_control(button) then
                if button.turns then
                    self:rotate(button.turns)
                elseif self.info.facing_rows then
                    self.show_facings = not self.show_facings
                else
                    self:select_all()
                end
                return true
            end
        end
    end
    if self:contains(mx, my) then
        if self.show_facings then
            local face = self:facing_grid(false)
            if pressed and face then self:select_area(face) end
            return true
        end
        self:scroll(api.GetMouseWheelDelta())
        if pressed then
            local id = self:get_id(mx, my)
            if id ~= nil then
                self.drag = {first = id, last = id, single = single_mode()}
            end
        end
        return true
    end

    return false
end

function Palette:mark(area, color, thickness)
    if area.set_id and area.set_id ~= self.id then return end
    local x = self.left + (area.x - self.scroll_x) * self.size
    local y = self.top - (area.y + area.h - self.scroll_y) * self.size
    UI.border(x, y, area.w * self.size, area.h * self.size, color, thickness)
end

-- 同一行展示四个独立视图。即使正面来自基础图集，点选时也按其原始编号落笔。
function Palette:facing_grid(draw)
    local e = self.editor
    local active_face = Stamp.facing(e, self:rotation_target())
    local x0, y, step = self.left, self.top - 30, 34
    local rows, units = self.info.facing_rows, 0
    for _, row in ipairs(rows) do units = units + row[1].h end
    local row_step = math.min(step, math.floor((y - self.bottom - 2 * #rows) / units))
    local hover
    if draw then
        for i, label in ipairs(facing_headers) do
            UI.text(label, x0 + (i-1)*step, y, step, 30, muted, 0x05)
        end
    end
    for _, row in ipairs(rows) do
        local height = row[1].h * row_step + 2
        y = y - height
        for i, area in ipairs(row) do
            local x = x0 + (i-1)*step
            if not self.open and e.mouse_x >= x and e.mouse_x < x+step
                and e.mouse_y > y and e.mouse_y <= y+height then
                hover = area
            end
            if draw then
                local bg = area == active_face and active or (area == hover and hot or field)
                UI.rect(x+1, y+1, step-2, height-2, bg)
                local columns = e.tilesets[area.set_id].columns
                local size = math.min(row_step, (step-2)/area.w)
                for dy = 0, area.h-1 do
                    for dx = 0, area.w-1 do
                        local id = (area.y+dy)*columns + area.x+dx
                        local px = x + step/2 + (dx + 0.5 - area.w/2)*size
                        local py = y + height/2 - (dy + 0.5 - area.h/2)*size
                        e:get_tile(area.set_id, id):draw(px, py, e.map.timer, 1, 0, size/32)
                    end
                end
                if area == active_face then UI.border(x, y, step, height, accent, 2) end
            end
        end
        if draw then
            local selected = active_face and active_face.views == row
            UI.text(row[1].name, x0+4*step+6, y, 82, height, selected and accent or text)
        end
    end
    return hover, active_face
end

function Palette:render_preview()
    if self.show_facings then
        local hover, current = self:facing_grid(true)
        local area = hover or current
        self:render_controls()
        local y = self.editor.statusbar_height
        local label = area and (area.name .. "  " .. facing_names[area.facing]) or "点击选择物件和朝向"
        UI.text(label, self.left, y+26, self.right-self.left, 28, accent, 0x05)
        UI.text("Q / W 切换朝向", self.left, y, self.right-self.left, 26, muted, 0x05)
        return
    end
    local set, size = self.set, self.size
    -- 裁剪区域固定，整张预览图随浏览方向反向移动。
    local x = self.left - self.scroll_x * size
    local y = self.top + self.scroll_y * size

    api.SetScissorRect(self.left, self.right, self.bottom, self.top)
    api.RenderRect(set.tex, x, x + set.columns * size, y - set.rows * size, y)
    local hover
    if self.drag then
        hover = self:drag_area()
    elseif not self.open then
        local id = self:get_id(self.editor.mouse_x, self.editor.mouse_y)
        if id then hover = self:area_for(id, single_mode()) end
    end
    if self.selection and not self.drag then self:mark(self.selection, accent, 2) end
    if hover then self:mark(hover, text, 1) end
    api.SetScissorRect(0, self.editor.width, 0, self.editor.height)

    local area = hover or self.selection
    local width = self.right - self.left
    -- 单行序列帧保留原图供选择起始帧，在下面显示实际播放效果。
    if self.info.animation and self.info.animation.stride == 1 and set.rows == 1 then
        local cx, cy = self.left + width / 2, self.top - size - 88
        local first = area and area.x or 0
        UI.rect(cx - 56, cy - 56, 112, 112, field)
        local turns = area and area == self.selection and self.object_template.tiles[1].turns or 0
        self.editor:get_tile(self.id, first, turns):draw(cx, cy, self.editor.map.timer, 1, 0, 3)
        UI.text("点击上方选择起始帧", self.left, cy - 100, width, 32, muted, 0x05)
    end
    self:render_controls()
    local y0 = self.editor.statusbar_height
    UI.rect(self.left, y0 + 26, width, 28, field)
    local moving = self.editor.tools.current == self.editor.tools.by_id.move and self:rotation_target()
    if moving and not hover then
        local label = (moving.name or "物件") .. "  " .. moving.w .. " × " .. moving.h
        UI.text(label, self.left + 6, y0 + 26, width - 12, 28, accent)
    elseif area then
        local id = area.y * set.columns + area.x
        local label = area.name or (area.w * area.h == 1 and "单格" or "框选")
        local color = hover and text or accent
        local shape = area == self.selection and self.object_template or area
        UI.text(label .. "  " .. shape.w .. " × " .. shape.h, self.left + 6, y0 + 26, width - 76, 28, color)
        UI.text("#" .. id, self.right - 72, y0 + 26, 66, 28, muted, 0x06)
    else
        UI.text("点击选择或拖动框选", self.left + 6, y0 + 26, width - 12, 28, muted)
    end

    if set.columns > self.cols then
        local page = math.ceil(self.scroll_x / self.cols) + 1
        local pages = math.ceil(set.columns / self.cols)
        local hint = ("Shift + 滚轮横移    %d/%d"):format(page, pages)
        UI.text(hint, self.left, self.editor.statusbar_height, self.right - self.left, 26, muted)
    else
        UI.text("拖动框选    Alt + 点击单格", self.left, y0, width, 26, muted)
    end
end

function Palette:render()
    self:render_preview()
    self:render_menu()
end



return Palette
