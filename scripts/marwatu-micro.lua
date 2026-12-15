VERSION = "1.0.0"

-- Installed by victoria-shell (marwatu-micro.sh) as ~/.config/micro/plug/mangolive/mangolive.lua. Do not edit: it is overwritten.
-- Reloads the "mango" colour scheme in this micro when victoria-shell rewrites colorschemes/mango.micro, so an already open
-- micro follows the shell theme too. Does nothing unless the active colorscheme is "mango".

local micro = import("micro")
local config = import("micro/config")
local os = import("os")
local time = import("time")

local scheme = "mango"
local last = nil

local function mtime()
    local ok, res = pcall(function()
        local info, err = os.Stat(config.ConfigDir .. "/colorschemes/" .. scheme .. ".micro")
        if err ~= nil or info == nil then return nil end
        return info:ModTime():UnixNano()
    end)
    if ok then return res end
    return nil
end

local function check()
    local m = mtime()
    if m ~= nil and m ~= last then
        if last ~= nil and config.GetGlobalOption("colorscheme") == scheme then
            -- setting the same value may be a no-op, so go through another scheme first
            pcall(function()
                config.SetGlobalOption("colorscheme", "default")
                config.SetGlobalOption("colorscheme", scheme)
            end)
            pcall(function() import("micro/screen").Redraw() end)
        end
        last = m
    end
    micro.After(time.Second, check)
end

function init()
    last = mtime()
    micro.After(time.Second, check)
end
