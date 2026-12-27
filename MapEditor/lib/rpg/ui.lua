local api = require("api") 

---@class rpg.UI 
local UI = {} 

local target = "ui.target"
local pixel = "ui.pixel" 
local font = "ui.font"

local white = api.Color(255,255,255,255)

function UI.init()
    api.CreateRenderTarget(target,16,16) 
    api.LoadImage(pixel, target, 4, 4, 8, 8) 
    api.LoadTTF(font,"Font/jnbbh-Bold.ttf",32)
end

function UI.begin()
    api.PushRenderTarget(target) 
    api.RenderClear(white)
    api.PopRenderTarget() 
end

function UI.rect(x,y,w,h,color)
    if w <= 0 or h <= 0 then 
        return 
    end
    api.SetImageState(pixel,"",color)
    api.RenderRect(pixel,x,x+w,y,y+h)
end

function UI.border(x,y,w,h,color,t)
    if w <= 0 or h <= 0 then 
        return 
    end
    t = t or 1
    UI.rect(x,y,w,t,color)
    if h > 1 then 
        UI.rect(x,y+h-t,w,t,color) 
    end
    UI.rect(x,y+t,t,h-2*t,color) 
    if w > 1 then 
        UI.rect(x+w-t,y+t,t,h-2*t,color)
    end
end

function UI.text(text,x,y,w,h,color,align)
    align = align or 0x04
    api.RenderTTF(font,text,x,x+w,y,y+h,align,color)
end

return UI