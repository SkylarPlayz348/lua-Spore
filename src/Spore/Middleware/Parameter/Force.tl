--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore/>
--

local pairs = pairs
local _ENV = nil

local type Middleware = require'Spore.Middleware'

local record MiddlewareParameterForce is Middleware
    call: function(args: MiddlewareParameterForce, req: Middleware.Request): Middleware.CallRet
end

MiddlewareParameterForce.early_validate = false

function MiddlewareParameterForce.call (args: MiddlewareParameterForce, req: Middleware.Request): Middleware.CallRet
    local params = req.env.spore.params
    for k, v in pairs(args as {string:any}) do
        params[k] = v
    end
end

return MiddlewareParameterForce
--
-- Copyright (c) 2010-2025 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
