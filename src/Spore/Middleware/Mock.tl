--
-- lua-Spore : https://fperrad.frama.io/lua-Spore/>
--

local match = string.match
local _ENV = nil

local type Middleware = require'Spore.Middleware'

local record MiddlewareMock is Middleware
    call: function(args: MiddlewareMock, req: Middleware.Request): Middleware.CallRet
--    {any}
end

function MiddlewareMock.call (args: MiddlewareMock, req: Middleware.Request): Middleware.CallRet
    req:finalize()
    for i = 1, #args, 2 do
        local r: boolean
        local cond, func = args[i], args[i+1] as (string|function(Middleware.Request):(boolean), function(Middleware.Request): Middleware.Response)
        if cond is string then
            r = match(req.url, cond) as boolean
        else
            r = cond(req)
        end
        if r then
            return func(req)
        end
    end
end

return MiddlewareMock
--
-- Copyright (c) 2010-2025 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
