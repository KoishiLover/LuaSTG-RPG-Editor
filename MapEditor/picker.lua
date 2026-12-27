local api = require("api")
local UI = require("lib.rpg.ui") 
local hover = api.Color(255, 131, 218, 196)
local empty = api.Color(255, 148, 156, 173)
local function pick_object(editor, col, row)
    if api.GetKeyState(api.Keyboard.LeftAlt) or api.GetKeyState(api.Keyboard.RightAlt) then return end
    -- 当前层有盖在物件上方的图块时，吸取该图块，避免拾到下面的树。
    local layer = editor.selected_layer
    if layer.visible and layer.z > editor.map.character_z and layer:get_tile(col, row) then return end
    return editor.map.objects:pick(col, row)
end
---@class rpg.Picker :rpg.EditorTool
local Picker = {}
Picker.__index = Picker 

---@param editor rpg.Editor
---@return rpg.Picker
function Picker.new(editor) 
    local self = setmetatable({},Picker) 
    self.editor = editor 
    return self
end

function Picker:update(pointer)
    if not pointer.pressed or pointer.right then 
        return 
    end
    local editor = self.editor 
    local obj = pick_object(editor, pointer.col, pointer.row)
    if obj then
        editor.palette:select_tile(obj.tiles[1], nil, nil, obj)
        return
    end
    local layer =editor.selected_layer

    local tile = layer:get_tile(pointer.col,pointer.row)
    if tile and editor.palette:select_tile(tile, pointer.col, pointer.row) then
        editor.tools:select("brush")
    end
end

function Picker:render(pointer)
    local editor = self.editor
    local map = editor.map

    local col = pointer.col
    local row = pointer.row

    local obj = pick_object(editor, col, row)
    if obj then
        UI.border(map.ox + obj.x * map.w, map.oy - (obj.y + obj.h) * map.h,
            obj.w * map.w, obj.h * map.h, hover, 2/editor.canvas.zoom)
        return
    end
    local tile = editor.selected_layer:get_tile(col, row)

    local color = tile and editor.tile_keys[tile] and hover or empty
    local x = map.ox + col * map.w
    local y = map.oy - (row + 1) * map.h

    UI.border(x, y, map.w, map.h, color, 1/editor.canvas.zoom)
end

function Picker:finish()
end

return Picker
