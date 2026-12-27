local json = require("cjson")
local lfs = require("lfs")
local utf8 = require("utf8")
local MapLoader = require("RPG.MapLoader")
local Kind = require("RPG.Collision").type

local MapIO = {}
MapIO.max_cells = MapLoader.max_cells
local folder = "userdata/"

function MapIO.list()
    local files = {}
    for name in lfs.dir(folder) do
        if name:lower():match("%.json$") and lfs.attributes(folder .. name, "mode") == "file" then
            files[#files+1] = name
        end
    end
    table.sort(files, function(a, b) return a:lower() < b:lower() end)
    return files
end

-- 只接受文件名，禁止路径、Windows 设备名以及会被系统忽略的末尾字符。
function MapIO.new_path(name)
    name = name:match("^%s*(.-)%s*$"):gsub("%.[jJ][sS][oO][nN]$", "")
    assert(name ~= "" and not name:find('[%c<>:"/\\|?*]') and not name:find("[. ]$"),
        "请填写有效文件名，不能包含路径或特殊符号")
    local stem = name:match("^[^.]*"):upper():gsub(" +$", "")
    assert(not (stem == "CON" or stem == "PRN" or stem == "AUX" or stem == "NUL"
        or stem:match("^COM%d$") or stem:match("^LPT%d$")), "这是系统保留名称，请换个名称")
    assert(utf8.len(name) <= 28, "文件名最多 28 个字符")
    local path = folder .. name .. ".json"
    assert(not lfs.attributes(path, "mode"), "同名文件已存在，请换个名称")
    return path
end

function MapIO.path(filename)
    assert(filename:lower():match("%.json$") and not filename:find("[/\\:]"), "无效地图文件")
    return folder .. filename
end

-- 格子按从左到右、从上到下的顺序排列。数字 0 是空格，"grass:0" 是有效图块。
local function encode(map, selected_layer, tile_keys)
    local count = map.columns * map.rows
    MapLoader.check_size(count, map.render_list)
    local data = {
        version = 4, columns = map.columns, rows = map.rows,
        tile_width = map.w, tile_height = map.h, ox = map.ox, oy = map.oy,
        selected_layer = selected_layer.name, layers = {}, collision = {}, events = {}, objects = {},
    }
    local function tile_key(tile)
        -- 只有实际使用旋转图块的地图才需要 v5。
        if tile.turns and tile.turns ~= 0 then data.version = 5 end
        return assert(tile_keys[tile], "图块缺少图集编号")
    end
    -- 通行状态覆盖全图，事件只保存有标记的格子，按行排列。
    for index = 1, count do
        data.collision[index] = map.collision.data[index] or Kind.NORMAL
        local event = map.events.data[index]
        if event then
            data.events[#data.events + 1] = {
                x = (index - 1) % map.columns, y = math.floor((index - 1) / map.columns),
                trigger = event.trigger, id = event.id,
            }
        end
    end
    for i, layer in ipairs(map.render_list) do
        local cells = {}
        for index = 1, count do
            local tile = layer.data[index]
            cells[index] = tile and tile_key(tile) or 0
        end
        data.layers[i] = {name = layer.name, z = layer.z, visible = layer.visible, cells = cells}
    end
    -- 以放置顺序保存每件物品的完整图块和碰撞范围，不依赖编辑器的预设名称。
    assert(map.objects.cell_count <= MapLoader.max_cells, "物件总格数超过限制")
    for i, obj in ipairs(map.objects.items) do
        local tiles = {}
        for j, tile in ipairs(obj.tiles) do
            tiles[j] = tile_key(tile)
        end
        data.objects[i] = {
            x = obj.x, y = obj.y, w = obj.w, h = obj.h,
            name = obj.name, block = obj.block, tiles = tiles,
        }
    end
    return json.encode(data)
end

function MapIO.load(path, resolve_tile)
    local file = assert(io.open(path, "rb"), "无法打开 " .. path)
    local source = file:read("*a")
    file:close()
    return MapLoader.decode(source, resolve_tile)
end

function MapIO.save(path, map, selected_layer, tile_keys, create_only)
    local source = encode(map, selected_layer, tile_keys)
    local temp, backup = path .. ".tmp", path .. ".bak"
    local file = assert(io.open(temp, "wb"), "无法创建临时文件")
    local written = file:write(source)
    local closed = file:close()
    assert(written and closed, "地图写入失败")

    -- Windows 不能直接重命名覆盖已有文件，先把上一次保存移到备份。
    local old = lfs.attributes(path, "mode")
    if old then
        assert(not create_only, "同名文件已存在，请换个名称")
        assert(old == "file", "无法替换目标文件")
        os.remove(backup)
        assert(os.rename(path, backup), "无法备份原地图")
    end
    if not os.rename(temp, path) then
        if old then assert(os.rename(backup, path), "保存失败，原地图在 " .. backup) end
        error("无法替换地图文件")
    end
end

return MapIO
