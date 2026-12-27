-- PIPOYA 水面：每种地形有 8×6 的图块组，横向重复的是动画帧。
-- 从正上方顺时针给八个邻格分配 1、2、4、8、16、32、64、128。
-- 斜角只有在相邻两条边连通时才生效，斜对角相接的池塘不会串在一起。
local function mask(n, e, s, w, ne, se, sw, nw)
    return (n and 1 or 0) + (e and 4 or 0) + (s and 16 or 0) + (w and 64 or 0)
        + (n and e and ne and 2 or 0) + (e and s and se and 8 or 0)
        + (s and w and sw and 32 or 0) + (w and n and nw and 128 or 0)
end

-- TSX 只标注了四角地形。这里补足单格、细水道、分岔和多个内角。
-- -1 留给 TSX 的岸边、池心及右下角的空白格。
local extra = {
    {  0,   4,  68, 64, 16,  -1,  -1,  -1},
    { 20,  80,  21, 84, 17,  -1,  -1,  -1},
    {  5,  65,  69, 81,  1,  -1,  -1,  -1},
    { 23, 209, 116, 92, -1,  -1, 213,  87},
    { 29, 113, 197, 71, -1,  -1, 117,  93},
    {125, 215, 245, 95, 221, 119,  85,  -1},
}

local AutoTile = {}
AutoTile.__index = AutoTile

function AutoTile.new(entry)
    local self = setmetatable({id = entry.id, styles = {}, by_key = {}}, AutoTile)
    for i, terrain in ipairs(entry.terrains) do
        local ids = {[255] = terrain.tile}
        local start = terrain.tile - entry.columns - 6
        for y, row in ipairs(extra) do
            for x, code in ipairs(row) do
                if code >= 0 then ids[code] = start + (y - 1) * entry.columns + x - 1 end
            end
        end
        for id, corners in pairs(entry.terrain_corners) do
            local tl, tr = corners[1] == terrain.id, corners[2] == terrain.id
            local bl, br = corners[3] == terrain.id, corners[4] == terrain.id
            if tl or tr or bl or br then
                local code = mask(tl or tr, tr or br, bl or br, tl or bl, tr, br, bl, tl)
                assert(not ids[code], "水面地形标记重复 " .. terrain.name)
                ids[code] = id
            end
        end
        local style = {name = terrain.name, ids = ids}
        self.styles[i] = style
        -- 通过现有图块键识别水域，读档后也能继续画。相邻格保留手选的帧。
        local count = 0
        for offset = 0, entry.columns - 8, 8 do
            local variant = {style = style, offset = offset}
            for _, id in pairs(ids) do
                local key = entry.id .. ":" .. (id + offset)
                assert(id >= 0 and id + offset < entry.tile_count and not self.by_key[key],
                    "水面图块配置无效 " .. key)
                self.by_key[key] = variant
                if offset == 0 then count = count + 1 end
            end
        end
        assert(count == 47, "水面地形标记不完整 " .. terrain.name)
    end
    return self
end

local Stroke = {}
Stroke.__index = Stroke

function AutoTile:begin(editor, layer, style, erase)
    return setmetatable({
        editor = editor, layer = layer, atlas = self, style = style, erase = erase, changes = {},
    }, Stroke)
end

local function water_at(stroke, x, y)
    local layer = stroke.layer
    if x < 0 or y < 0 or x >= layer.columns or y >= layer.rows then return end
    local tile = layer.data[y * layer.columns + x + 1]
    if not tile or tile.set_id ~= stroke.atlas.id then return end
    local key = stroke.editor.tile_keys[tile]
    if tile.turns ~= 0 then key = tile.set_id .. ":" .. tile.id end
    return stroke.atlas.by_key[key], tile.turns
end

local function matches(stroke, x, y, style)
    local variant = water_at(stroke, x, y)
    return variant and variant.style == style
end

-- 一笔中同一个格子可能多次变成外角、直岸、池心。只记录最初的状态。
local function write(stroke, x, y, tile)
    local layer = stroke.layer
    local index = layer:get_index(x, y)
    if layer.data[index] == tile then return end
    if not stroke.changes[index] then
        stroke.changes[index] = {x = x, y = y, before = layer.data[index]}
    end
    layer.data[index] = tile
end

local function refresh(stroke, x, y, affected)
    local variant, turns = water_at(stroke, x, y)
    if not variant or not affected[variant.style] then return end
    local style = variant.style
    local code = mask(
        matches(stroke, x, y-1, style), matches(stroke, x+1, y, style),
        matches(stroke, x, y+1, style), matches(stroke, x-1, y, style),
        matches(stroke, x+1, y-1, style), matches(stroke, x+1, y+1, style),
        matches(stroke, x-1, y+1, style), matches(stroke, x-1, y-1, style))
    -- 邻接掩码每 90° 对应两位。先逆转到贴图本地方向，再保留手选的旋转和帧。
    if turns ~= 0 then
        local shift = 4 ^ turns
        code = math.floor(code / shift) + (code % shift) * (256 / shift)
    end
    local id = style.ids[code] + variant.offset
    write(stroke, x, y, stroke.editor:get_tile(stroke.atlas.id, id, turns))
end

function Stroke:paint(left, top, right, bottom)
    local tile, affected = nil, {}
    if not self.erase then
        tile = self.editor:get_tile(self.atlas.id, self.style.ids[255])
        affected[self.style] = true
    end
    for y = top, bottom do
        for x = left, right do
            local old = water_at(self, x, y)
            if old then affected[old.style] = true end
            -- 擦除只清水面。重涂同色水域时保留原来手选的帧。
            if self.erase and old then
                write(self, x, y, nil)
            elseif tile and (not old or old.style ~= self.style) then
                write(self, x, y, tile)
            end
        end
    end
    if not next(affected) then return end
    -- 先更新水域范围，再重算它及外围一圈，擦除和替换水色也会更新旧岸边。
    for y = math.max(0, top-1), math.min(self.layer.rows-1, bottom+1) do
        for x = math.max(0, left-1), math.min(self.layer.columns-1, right+1) do
            refresh(self, x, y, affected)
        end
    end
end

function Stroke:reset()
    for index, change in pairs(self.changes) do
        self.layer.data[index] = change.before
    end
    self.changes = {}
end

function Stroke:commit()
    local changes = {}
    for index, change in pairs(self.changes) do
        change.after = self.layer.data[index]
        if change.after ~= change.before then changes[#changes + 1] = change end
    end
    self.editor.history:commit(self.layer, changes)
end

return AutoTile
