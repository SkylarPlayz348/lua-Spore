--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore/>
--


local type Middleware = require'Spore.Middleware'
local _ENV = nil

local record MiddlewareLogging is Middleware
    call: function(args: MiddlewareLogging, req: Middleware.Request): Middleware.CallRet

    logger: any
end

function MiddlewareLogging.call (args: MiddlewareLogging, req: Middleware.Request): Middleware.CallRet
    req.env.sporex.logger = args.logger
end

return MiddlewareLogging
--
-- Copyright (c) 2010-2025 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
