--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore/>
--

local collectgarbage = collectgarbage
local setmetatable = setmetatable
local _ENV = nil

local type Middleware = require'Spore.Middleware'

local record MiddlewareCache is Middleware
    call: function(args: MiddlewareCache, req: Middleware.Request): Middleware.CallRet
    reset: function()
end

local cache: {string:Middleware.Response} = setmetatable({}, {__mode = 'v'})

function MiddlewareCache.reset ()
    collectgarbage 'collect'
end

function MiddlewareCache.call (_args: MiddlewareCache, req: Middleware.Request): Middleware.CallRet
    req:finalize()
    local key = req.url
    local res = cache[key]
    if res then
        return res
    else
        return  function (res_: Middleware.Response): Middleware.Response
                    cache[key] = res_
                    return res_
                end
    end
end

return MiddlewareCache
--
-- Copyright (c) 2010-2025 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
