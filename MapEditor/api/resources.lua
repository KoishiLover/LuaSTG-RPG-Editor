-- 图集与字体加载。直接调用引擎，不依赖 Lresources.lua 的全局表。
local CreateImage = lstg.LoadImage
local GetResourceStatus, RemoveResource = lstg.GetResourceStatus, lstg.RemoveResource
local LoadTexture = lstg.LoadTexture
local GetTextureSize = lstg.GetTextureSize
local LoadAnimation = lstg.LoadAnimation
local LoadTTF = lstg.LoadTTF
local CheckRes, EnumRes = lstg.CheckRes, lstg.EnumRes
local FileExist = lstg.FileManager.FileExist

-- 当前项目的引擎没有原生的图片尺寸查询与复制接口，按资源池记录切图参数。
local images = { global = {}, stage = {} }
local function LoadImage(name, tex, x, y, w, h, a, b, rect)
    local pool = images[GetResourceStatus()]
    CreateImage(name, tex, x, y, w, h, a or 0, b or 0, rect or false)
    if pool and not pool[name] then
        pool[name] = {tex, x, y, w, h, a or 0, b or 0, rect or false}
    end
end

local function image_params(name)
    local pool = images[CheckRes(2, name)]
    assert(pool and pool[name], "找不到编辑器加载的图片 " .. tostring(name))
    return pool[name]
end

---@class MapEditorResources
local resources = {
    LoadTextFile = lstg.LoadTextFile,
    SetResourceStatus = lstg.SetResourceStatus,
    GetResourceStatus = GetResourceStatus,
    LoadTexture = LoadTexture,
    GetTextureSize = GetTextureSize,
    SetTextureSamplerState = lstg.SetTextureSamplerState,
    LoadImage = LoadImage,
    SetImageCenter = lstg.SetImageCenter,
    SetImageState = lstg.SetImageState,
    SetImageScale = lstg.SetImageScale,
    GetImageScale = lstg.GetImageScale,
    LoadAnimation = LoadAnimation,
    SetAnimationCenter = lstg.SetAnimationCenter,
    SetAnimationState = lstg.SetAnimationState,
    SetAnimationScale = lstg.SetAnimationScale,
    GetAnimationScale = lstg.GetAnimationScale,
    LoadFont = lstg.LoadFont,
    SetFontState = lstg.SetFontState,
    CacheTTFString = lstg.CacheTTFString,
    CreateRenderTarget = lstg.CreateRenderTarget,
    IsRenderTarget = lstg.IsRenderTarget,
}

function resources.GetImageSize(name)
    local params = image_params(name)
    return params[4], params[5]
end

function resources.CopyImage(name, source)
    LoadImage(name, unpack(image_params(source)))
end

local function check_grid(cols, rows)
    assert(cols > 0 and cols % 1 == 0 and rows > 0 and rows % 1 == 0,
        "图集的列数和行数必须是正整数")
end

---按行切图，从左上角开始。角色行走图依赖 prefix1、prefix2 … 的命名顺序。
function resources.LoadImageGroup(prefix, tex, x, y, w, h, cols, rows, a, b, rect)
    check_grid(cols, rows)
    for row = 0, rows - 1 do
        for col = 0, cols - 1 do
            local name = prefix .. (row * cols + col + 1)
            LoadImage(name, tex, x + col * w, y + row * h, w, h, a or 0, b or 0, rect or false)
        end
    end
end

local function load_texture(name, path, mipmap)
    LoadTexture(name, path, mipmap or false)
    return GetTextureSize(name)
end

function resources.LoadImageFromFile(name, path, mipmap, a, b, rect)
    local w, h = load_texture(name, path, mipmap)
    LoadImage(name, name, 0, 0, w, h, a or 0, b or 0, rect or false)
end

function resources.LoadImageGroupFromFile(name, path, mipmap, cols, rows, a, b, rect)
    check_grid(cols, rows)
    local w, h = load_texture(name, path, mipmap)
    resources.LoadImageGroup(name, name, 0, 0, w / cols, h / rows, cols, rows, a, b, rect)
end

function resources.LoadAniFromFile(name, path, mipmap, cols, rows, interval, a, b, rect)
    check_grid(cols, rows)
    local w, h = load_texture(name, path, mipmap)
    LoadAnimation(name, name, 0, 0, w / cols, h / rows, cols, rows, interval,
        a or 0, b or 0, rect or false)
end

function resources.LoadTTF(name, path, size)
    LoadTTF(name, path, 0, size)
end

local types = {tex=1, img=2, ani=3, bgm=4, snd=5, psi=6, fnt=7, ttf=8, fx=9}

local function resource_type(kind)
    if type(kind) == "number" then return kind end
    assert(types[kind], "未知资源类型 " .. tostring(kind))
    return types[kind]
end

function resources.RemoveResource(pool, kind, name)
    if kind == nil then
        RemoveResource(pool)
        images[pool] = {}
    else
        local id = resource_type(kind)
        RemoveResource(pool, id, name)
        if id == 2 then images[pool][name] = nil end
    end
end

function resources.CheckRes(kind, name)
    return CheckRes(resource_type(kind), name)
end

function resources.EnumRes(kind)
    return EnumRes(resource_type(kind))
end

function resources.FileExist(path)
    return FileExist(path, true)
end

return resources
