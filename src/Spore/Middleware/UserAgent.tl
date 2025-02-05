--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore/>
--

local type Middleware = require'Spore.Middleware'
local _ENV = nil

local record MiddlewareUserAgent is Middleware
    call: function(args: MiddlewareUserAgent, req: Middleware.Request): Middleware.CallRet

    useragent: string
end

function MiddlewareUserAgent.call (args: MiddlewareUserAgent, req: Middleware.Request): Middleware.CallRet
    if args.useragent then
        req.headers['user-agent'] = args.useragent
    end
end

return MiddlewareUserAgent
--
-- Copyright (c) 2010-2025 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
