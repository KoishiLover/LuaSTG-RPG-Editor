local api = require("api") 
local RPG = require("RPG") 
local UI = require("lib.rpg.ui")
local Tilesets = require("lib.rpg.tilesets")
local MapIO = require("lib.rpg.map_io")
local FileDialog = require("lib.rpg.file_dialog")
local utf8 = require("utf8")
local Canvas = require('canvas')
local Palette = require('palette')
local ToolManager = require("lib.rpg.tool_manager")
local Brush = require("tool")
local History = require("history")
local LayerPanel = require("layerpanel")
local Rectangle = require("rectangle")
local Bucket = require("bucket")
local Picker = require("picker")
local CellPanel = require("cellpanel")
local CellBrush = require("cellbrush")
local ObjectTool = require("objecttool")
local WaterBrush = require("waterbrush")
local bar = api.Color(255, 45, 49, 60)
local panel = api.Color(255, 35, 38, 47)
local line = api.Color(255, 79, 90, 108)
local text = api.Color(255, 224, 230, 240)
local accent = api.Color(255, 131, 218, 196)
local disabled = api.Color(255, 148, 156, 173)
local warning = api.Color(255, 255, 170, 130)
local buttons = {
    {action = "new", label = "新建", key = api.Keyboard.N, shortcut = "Ctrl+N"},
    {action = "load", label = "打开", key = api.Keyboard.O, shortcut = "Ctrl+O"},
    {action = "save", label = "保存", key = api.Keyboard.S, shortcut = "Ctrl+S"},
    {action = "save_as", label = "另存为", shortcut = "Ctrl+Shift+S"},
    {action = "undo", label = "撤销", key = api.Keyboard.Z, shortcut = "Ctrl+Z"},
    {action = "redo", label = "重做", key = api.Keyboard.Y, shortcut = "Ctrl+Y"},
}

---@class rpg.Editor
local Editor = {} 
Editor.__index = Editor

---@enum rpg.EditMode
local EditMode = {
    TILE = 1,
    COLLISION = 2,
    EVENT = 3,
}
Editor.mode = EditMode 

local function blank_map(columns, rows)
    local map = RPG.TileMap.new(columns, rows, 32, 32, 0, rows*32)
    local ground = map:create_layer("地面", 0)
    map:create_layer("装饰", 10)
    return map, ground
end

---@return rpg.Editor
function Editor.new(width,height)   
    local self = setmetatable({},Editor)
    self.width = width 
    self.height = height 
    
    self.toolbar_height = 50 
    self.statusbar_height = 30 
    self.palette_width = 240
    self.layerpanel_width = 240

    self.mouse_x = 0 
    self.mouse_y = 0
    ---编辑状态
    self.edit_mode = EditMode.TILE
    self.show_grid = true

    self.tilesets, self.tileset_config = Tilesets.load("RPG/tilesets.json")
    self.tileset = self.tilesets[self.tileset_config.default]
    self.tile_cache = {}
    self.tile_keys = {}
    self.keys_down = {}
    self.status_frames = 0

    ---@type rpg.Tile|nil 
    self.selected_tile = nil 
    ---@type rpg.TileMap 
    self.map, self.selected_layer = blank_map(30, 17)
    self.map_path = nil
    self.left_down = false
    self.history = History.new(100)
    self.canvas = Canvas.new(self)
    self.palette = Palette.new(self)
    self.tools = ToolManager.new(self)
    self.tools:register("brush", "画笔", "B", Brush.new(self))
    self.tools:register("eraser", "橡皮擦", "E", Brush.new(self, true))
    self.tools:register("rectangle","矩形","R",Rectangle.new(self))
    self.tools:register("bucket","油漆桶","G",Bucket.new(self))
    self.tools:register("picker","吸管","I",Picker.new(self))
    self.tools:register("object", "物件", "O", ObjectTool.new(self, false))
    self.tools:register("move", "移动", "M", ObjectTool.new(self, true))
    local water = self.tileset_config.by_id.water
    if water and water.terrains and water.terrains[1] and water.terrain_corners then
        self.tools:register("water", "水面", "A", WaterBrush.new(self, water))
    end
    self.layer_panel = LayerPanel.new(self)
    self.collision_panel = CellPanel.new(self, false)
    self.event_panel = CellPanel.new(self, true)
    self.collision_brush = CellBrush.new(self, self.collision_panel)
    self.event_brush = CellBrush.new(self, self.event_panel)
    return self 
end

-- 图块选择器和地图加载器共用同一份 Tile，重画相同图块不会产生新笔画。
function Editor:get_tile(set_id, id, turns)
    local set = assert(self.tilesets[set_id], "未知图集 " .. set_id)
    local key = RPG.Tile.key(set_id, id, turns)
    assert(id >= 0 and id < set.count and id % 1 == 0, "图块编号越界 " .. key)
    if not self.tile_cache[key] then
        local tile = RPG.Tile.from_tileset(set, id, self.tileset_config.by_id[set_id], turns)
        self.tile_cache[key] = tile
        self.tile_keys[tile] = key
    end
    return self.tile_cache[key]
end

function Editor:status(message, is_warning)
    self.status_text = message
    self.status_color = is_warning and warning or accent
    self.status_frames = 240
end

local function error_message(err)
    -- 状态栏只显示原因，去掉 Lua 自动附加的文件路径和行号。
    return (tostring(err):gsub("^.-:%d+:%s*", ""))
end

function Editor:filename()
    return self.map_path and self.map_path:match("[^/]+$") or "未命名"
end

function Editor:update_title()
    local name = (self.history:is_dirty() and "* " or "") .. self:filename()
    if self.title ~= name then
        self.title = name
        api.SetTitle(("%s    %d × %d    Hatta Map Editor"):format(name, self.map.columns, self.map.rows))
    end
end

local function switch_map(self, path, map, selected)
    self.map_path, self.map, self.selected_layer = path, map, selected
    self.title = nil
    self.selected_object = nil
    self.history = History.new(self.history.limit)
    self.canvas = Canvas.new(self)
    self:set_edit_mode(EditMode.TILE)
    self.tools:select("brush")
    self.layer_panel:reveal()
end

local function show_dialog(self, action, pending)
    if self.dialog then self.dialog:close() end
    self.palette.open, self.palette.drag = false, nil
    self.dialog = FileDialog.new(self, action, pending)
end

local function save_current(self, path, create_only)
    MapIO.save(path, self.map, self.selected_layer, self.tile_keys, create_only)
    self.map_path = path
    self.history:mark_saved()
    self:status("已保存 " .. path)
end

-- 确认保存时可能还要先给未命名地图取名。pending 保留原操作，取消或失败均不切图。
local function perform_file(self, request, decision)
    local action, path = request.action
    if not request.name and (action == "load" or action == "new" or action == "save_as") then
        return show_dialog(self, action)
    end
    if action == "new" or action == "save_as" then
        path = MapIO.new_path(request.name)
    end
    if action == "new" then
        local w, h = request.width, request.height
        assert(w:match("^%d+$") and h:match("^%d+$") and tonumber(w)>0 and tonumber(h)>0,
            "宽度和高度必须是正整数")
        assert(tonumber(w)*tonumber(h)*2 <= MapIO.max_cells, "初始两层合计不能超过 100 万格")
    end
    if action == "save_as" then
        if request.pending and request.pending.action == "new" then
            assert(path:lower() ~= MapIO.new_path(request.pending.name):lower(), "当前地图和新地图需要不同的文件名")
        end
        save_current(self, path, true)
    elseif action == "save" then
        if not self.map_path then return show_dialog(self, "save_as") end
        save_current(self, self.map_path)
    else
        if self.history:is_dirty() then
            if not decision then return show_dialog(self, "confirm", request) end
            if decision == "save" then
                if not self.map_path then return show_dialog(self, "save_as", request) end
                save_current(self, self.map_path)
            end
        end
        if action == "new" then
            local map, selected = blank_map(tonumber(request.width), tonumber(request.height))
            MapIO.save(path, map, selected, self.tile_keys, true)
            switch_map(self, path, map, selected)
            self:status("已创建 " .. path)
        elseif action == "load" then
            path = MapIO.path(request.name)
            local map, selected = MapIO.load(path, function(set_id, id, turns)
                return self:get_tile(set_id, id, turns)
            end)
            switch_map(self, path, map, selected)
            self:status("已打开 " .. path)
        elseif action == "exit" then
            self.exiting = true
        end
    end
    if self.dialog then self.dialog:close() end
    if request.pending then perform_file(self, request.pending) end
end

function Editor:submit_file(request, decision)
    self.tools:finish()
    local ok, err = pcall(perform_file, self, request, decision)
    if not ok then
        local message = error_message(err)
        if self.dialog then self.dialog.error = message else self:status(message, true) end
    end
end

function Editor:save_map(as_copy)
    self:submit_file({action = as_copy and "save_as" or "save"})
end

function Editor:load_map(filename)
    self:submit_file({action = "load", name = filename})
end

local function button_rect(editor, i)
    return editor.width - 4 - (#buttons-i+1)*96, editor.height - editor.toolbar_height + 9, 90, 32
end

local function inside(editor, x, y, w, h)
    return editor.mouse_x >= x and editor.mouse_x < x+w
        and editor.mouse_y > y and editor.mouse_y <= y+h
end

-- 只响应按下的第一帧，按住快捷键不会每帧撤销一笔。
function Editor:toolbar_action(clicked)
    local key, down = api.Keyboard, api.GetKeyState
    local ctrl = down(key.LeftControl) or down(key.RightControl)
    local action
    for i, button in ipairs(buttons) do
        local held = button.key and down(button.key)
        if ctrl and held and not self.keys_down[button.key] then
            action = button.action
            if down(key.LeftShift) or down(key.RightShift) then
                if action == "undo" then action = "redo" end
                if action == "save" then action = "save_as" end
            end
        elseif clicked and inside(self, button_rect(self, i)) then
            action = button.action
        end
        if button.key then self.keys_down[button.key] = held end
    end
    local del = down(key.Delete)
    if not action and not ctrl and del and not self.keys_down[key.Delete]
        and self.tools.current == self.tools.by_id.move then
        action = "delete_object"
    end
    self.keys_down[key.Delete] = del
    local q, w = down(key.Q), down(key.W)
    if not action and not ctrl and not down(key.LeftAlt) and not down(key.RightAlt)
        and not self.dialog and not self.palette.open and not self.palette.drag
        and not self.tools.active and not self.left_down and not api.GetMouseState(1) and not api.GetMouseState(2)
        and self.palette:rotation_target() then
        if q and not self.keys_down[key.Q] then action = "rotate_left"
        elseif w and not self.keys_down[key.W] then action = "rotate_right" end
    end
    self.keys_down[key.Q], self.keys_down[key.W] = q, w
    return action
end

function Editor:update()
    -- 所有图块、物件及画笔预览共用地图时钟。切帧不写入地图数据和撤销记录。
    self.map:update()
    self.mouse_x,self.mouse_y = api.GetMousePosition()
    local down = api.GetMouseState(0)
    local clicked = down and not self.left_down
    self.left_down = down
    local f2 = api.GetKeyState(api.Keyboard.F2)
    local rename = f2 and not self.f2_down
    self.f2_down = f2
    local c, v = api.GetKeyState(api.Keyboard.C), api.GetKeyState(api.Keyboard.V)
    local mode = (c and not self.c_down and EditMode.COLLISION)
        or (v and not self.v_down and EditMode.EVENT)
    self.c_down, self.v_down = c, v
    if self.dialog then
        -- 弹窗独占输入，仍同步按键状态以免关窗时绘制或触发快捷键。
        self.palette.drag = nil
        self.palette.left_down = down
        self:toolbar_action(false)
        self.tools:handle_toolbar(false, true)
        self.tools:update(true)
        self.dialog:update(clicked)
        return
    end

    if mode
        and not api.GetKeyState(api.Keyboard.LeftControl)
        and not api.GetKeyState(api.Keyboard.RightControl) then 

        self:set_edit_mode(self.edit_mode == mode and EditMode.TILE or mode)
    end

    local tile_mode = self.edit_mode == EditMode.TILE

    local blocked

    local panel = self.tools.current.panel
    if panel then
        self.palette.drag = nil
        self.palette.open = false
        self.palette.left_down = down
        blocked = panel:update(clicked)
    else
        blocked = self.palette:update()
    end
    local action = self:toolbar_action(clicked and not blocked)
    if rename and not self.palette.open and not self.palette.drag and not action then
        if self.tools.current.moving then
            action = "edit_block"
        elseif not self.tools.current.is_object then
            action = "rename"
        end
    end

    local switched = self.tools:handle_toolbar(
    clicked and not blocked,
    not tile_mode or action ~= nil or self.palette.open)

    self.status_frames = math.max(0, self.status_frames - 1)
    if action or self.tools.active or switched then
        self.status_frames = 0
    end
    if action or switched then
        blocked = true
    elseif not blocked then
        blocked = self.layer_panel:update(clicked)
    end
    if blocked then
        self.canvas.dragging = false
    else
        self.canvas:update()
    end
    -- 快捷键打断拖动时，先提交当前笔画，再执行工具栏操作。
    self.tools:update(blocked)
    if action == "save" or action == "save_as" then
        self:save_map(action == "save_as")
    elseif action == "load" then
        self:load_map()
    elseif action == "new" then
        self:submit_file({action = "new"})
    elseif action == "undo" then
        if self.history:undo() then self.layer_panel:reveal() end
    elseif action == "redo" then
        if self.history:redo() then self.layer_panel:reveal() end
    elseif action == "rename" then
        self.layer_panel:act("rename")
    elseif action == "edit_block" then
        self.tools.by_id.move:edit_block()
    elseif action == "delete_object" then
        self.tools.by_id.move:remove(self.selected_object)
    elseif action == "rotate_left" or action == "rotate_right" then
        self.palette:rotate(action == "rotate_right" and 1 or -1)
    end
end

function Editor:render()
    local w,h = self.width,self.height

    local left = self.palette_width
    local right =w - self.layerpanel_width
    local bottom = self.statusbar_height
    local top = h - self.toolbar_height

    local cw= right - left 
    local ch= top - bottom 

    UI.rect(0,top,w,h-top,bar)
    UI.rect(0,0,w,bottom,bar)
    UI.rect(0,bottom,left,ch,panel)
    UI.rect(right,bottom,w-right,ch,panel) 

    self.canvas:render()

    if self.tools.current.panel then
        self.tools.current.panel:render()
    else
        self.palette:render()
        UI.text("图块    C 碰撞    V 事件",16, top - 44,left - 32, 44,text)
    end
    if self.edit_mode == EditMode.TILE then
        self.tools:render_toolbar(button_rect(self, 1))
    else
        local hint = self.edit_mode == EditMode.EVENT and "事件模式    V 返回图块    C 碰撞"
            or "碰撞模式    C 返回图块    V 事件"
        UI.text(hint,left + 8,top,400, h - top,accent)
    end
    UI.border(left,bottom,cw,ch,line)

    local name = self:filename()
    local cut = utf8.offset(name, 12)
    if cut and cut <= #name then name = name:sub(1, cut-1) .. "…" end
    UI.text((self.history:is_dirty() and "* " or "") .. name, 16, top, left-24, h-top, accent)
    
    local shortcut_hint
    for i, button in ipairs(buttons) do
        local x, y, bw, bh = button_rect(self, i)
        local stack = self.history[button.action .. "_stack"]
        local enabled = not stack or #stack > 0
        local hover = enabled and inside(self, x, y, bw, bh)
        if hover then shortcut_hint = button.label .. "    " .. button.shortcut end
        UI.rect(x, y, bw, bh, hover and line or panel)
        UI.text(button.label, x, y, bw, bh, enabled and accent or disabled, 0x05)
    end
    
    self.layer_panel:render()
    -- 拖动画布或隐藏图层时也显示位置，不依赖当前工具能否绘制。
    local col, row, x, y = self.canvas:get_cell(self.mouse_x, self.mouse_y)
    if col and not self.dialog then
        -- 格子包含左边和上边，缩放后取整时保持坐标在当前格内。
        local pos = ("地图坐标 (%d, %d)"):format(math.floor(x), math.ceil(y))
        UI.text(pos, 16, 0, 220, bottom, text)
        UI.text(("格子 (%d, %d)"):format(col, row), 424, 0, 180, bottom, accent)
    else
        UI.text("地图坐标 --", 16, 0, 220, bottom, disabled)
    end
    local zoom = ("缩放: %.0f%%"):format(self.canvas.zoom * 100)
    UI.text(zoom, 240, 0, 180, bottom, text)
    local pointer = self.tools.pointer
    local stamp = self.edit_mode == EditMode.TILE and self.palette.stamp
    local current = self.tools.current
    if shortcut_hint and self.status_frames == 0 then
        UI.text(shortcut_hint, 620, 0, w-636, bottom, accent)
    elseif self.status_frames > 0 then
        UI.text(self.status_text, 620, 0, w-636, bottom, self.status_color)
    elseif current == self.tools.by_id.water then
        local hint = current.panel.selected.name .. "    当前层「" .. self.selected_layer.name .. "」"
        if not self.selected_layer.visible then
            hint = hint .. "已隐藏"
        else
            hint = hint .. "    同层同色自动连接    C 编辑碰撞"
        end
        if self.history:is_dirty() then hint = hint .. "    有未保存的修改" end
        UI.text(hint, 620, 0, w-636, bottom, self.selected_layer.visible and accent or warning)
    elseif current.is_object then
        local hint, color = "选择图块或框选物件", accent
        local source = self.palette.object_template
        if current.moving then
            local obj = self.selected_object
            local name = self.map.objects:contains(obj) and (obj.name or "物件") or "物件层"
            hint = name .. "    F2 编辑碰撞    Alt + 点击选下层    Delete 删除    右键移除最上层"
        elseif source then
            hint = "物件层    左键放置    右键移除    M 选择和移动    B 图块"
            if pointer.col and not self.map.objects:fits(source, pointer.col, pointer.row) then
                hint, color = "物件超出地图范围", warning
            end
        end
        if self.history:is_dirty() then hint = hint .. "    有未保存的修改" end
        UI.text(hint, 620, 0, w-636, bottom, color)
    elseif stamp and (current == self.tools.by_id.rectangle or current == self.tools.by_id.bucket) then
        UI.text("此工具使用单格，按住 Alt 点击图块或按 B 放置组合", 620, 0, w-636, bottom, warning)
    elseif stamp and current == self.tools.by_id.brush then
        local hint = "图块层    覆盖已有格子    按 O 切换到物件层"
        local color = accent
        if stamp.area.w > self.map.columns or stamp.area.h > self.map.rows then
            hint, color = "选区超出地图尺寸，请旋转或框选较小的区域", warning
        elseif pointer.col and not stamp:fits(self.selected_layer, pointer.col, pointer.row) then
            hint, color = "组合超出地图范围，请将左上角移入可放置区域", warning
        end
        if self.history:is_dirty() then hint = hint .. "    有未保存的修改" end
        UI.text(hint, 620, 0, w-636, bottom, color)
    elseif self.edit_mode == EditMode.EVENT and pointer.col
        and self.map.events:get_event(pointer.col, pointer.row) then
        local event = self.map.events:get_event(pointer.col, pointer.row)
        local trigger = event.trigger == RPG.EventSystem.trigger.ENTER and "进入" or "按 Z"
        local dirty = self.history:is_dirty() and "    有未保存的修改" or ""
        UI.text(trigger .. "    " .. (event.id or "默认回调") .. dirty, 620, 0, w-636, bottom, accent)
    elseif self.history:is_dirty() then
        UI.text("有未保存的修改", 620, 0, w-636, bottom, warning)
    end
    if self.dialog then self.dialog:render() end
end

function Editor:destroy()
    self.tools:finish()
    if self.dialog then self.dialog:close() end
    -- 直接关闭系统窗口时 GameExit 不能弹窗，另写恢复副本，绝不覆盖当前文件。
    if not self.exiting and self.history:is_dirty() then
        local path = "userdata/恢复-" .. os.date("%Y%m%d-%H%M%S") .. ".json"
        local ok, err = pcall(MapIO.save, path, self.map, self.selected_layer, self.tile_keys, true)
        if not ok then api.Log(4, "地图恢复副本保存失败 " .. tostring(err)) end
    end
end

function Editor:set_edit_mode(mode)
    if self.edit_mode == mode then
        return
    end

    self.tools:finish()
    self.palette.drag = nil

    if self.edit_mode == EditMode.TILE then
        self.tile_tool = self.tools.current
    end
    if mode == EditMode.COLLISION then
        self.tools.current = self.collision_brush
    elseif mode == EditMode.EVENT then
        self.tools.current = self.event_brush
    else
        self.tools.current = self.tile_tool
    end

    self.edit_mode = mode
end


return Editor
