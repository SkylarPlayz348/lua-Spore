--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore/>
--

local _ENV = nil

local type Middleware = require'Spore.Middleware'

local record MiddlewareAuthBearer is Middleware
    call: function(args: MiddlewareAuthBearer, req: Middleware.Request): Middleware.CallRet

    bearer_token: string
end

--[[
        The OAuth 2.0 Protocol: Bearer Tokens
--]]

function MiddlewareAuthBearer.call (args: MiddlewareAuthBearer, req: Middleware.Request): Middleware.CallRet
    if req.env.spore.authentication and args.bearer_token then
        req.headers['authorization'] = 'Bearer ' .. args.bearer_token
    end
end

return MiddlewareAuthBearer
--
-- Copyright (c) 2011-2025 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
