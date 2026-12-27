-- 编辑器统一入口。新模块用 local api = require("api")。
---@class MapEditorAPI : MapEditorResources, MapEditorInput
local api = {
    Color = lstg.Color,
    BeginScene = lstg.BeginScene,
    EndScene = lstg.EndScene,
    RenderClear = lstg.RenderClear,
    SetViewport = lstg.SetViewport,
    SetScissorRect = lstg.SetScissorRect,
    SetOrtho = lstg.SetOrtho,
    SetFog = lstg.SetFog,
    PushRenderTarget = lstg.PushRenderTarget,
    PopRenderTarget = lstg.PopRenderTarget,
    Render = lstg.Render,
    RenderRect = lstg.RenderRect,
    Render4V = lstg.Render4V,
    RenderTexture = lstg.RenderTexture,
    RenderAnimation = lstg.RenderAnimation,
    RenderTTF = lstg.RenderTTF,
    RenderText = lstg.RenderText,
    SetTitle = lstg.SetTitle,
    GetFPS = lstg.GetFPS,
    Log = lstg.Log,
    Snapshot = lstg.Snapshot,
    sqrt = math.sqrt,
    int = math.floor,
}

for name, fn in pairs(require("api.resources")) do api[name] = fn end
for name, fn in pairs(require("api.input")) do api[name] = fn end

---只在编辑器入口调用。共享的 RPG 和 Home 地图仍通过全局名称访问这些接口。
function api.installRPG()
    local names = {
        "LoadTexture", "SetTextureSamplerState", "GetTextureSize",
        "LoadImage", "LoadImageGroup", "SetImageCenter", "SetImageState",
        "Color", "Render", "KeyIsDown", "sqrt",
    }
    for _, name in ipairs(names) do
        _G[name] = assert(api[name], "缺少 RPG 接口 " .. name)
    end
end

return api
