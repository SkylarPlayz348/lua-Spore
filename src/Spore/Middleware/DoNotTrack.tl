--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore/>
--

local type Middleware = require'Spore.Middleware'
local _ENV = nil

local record MiddlewareDoNotTrack is Middleware
    call: function(args: MiddlewareDoNotTrack, req: Middleware.Request): Middleware.CallRet
end

function MiddlewareDoNotTrack.call (_args: MiddlewareDoNotTrack, req: Middleware.Request): Middleware.CallRet
    req.headers['x-do-not-track'] = '1'
end

return MiddlewareDoNotTrack
--
-- Copyright (c) 2011-2025 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
