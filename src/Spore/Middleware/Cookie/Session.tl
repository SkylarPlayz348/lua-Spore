--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore/>
--

local pairs = pairs
local find = string.find
local match = string.match
local sub = string.sub
local tconcat = table.concat
local _ENV = nil

local type Middleware = require'Spore.Middleware'

local record MiddlewareCookieSession is Middleware
    call: function(args: MiddlewareCookieSession, req: Middleware.Request): Middleware.CallRet

    store:  {string:string}
end

MiddlewareCookieSession.store = {}

local function set (header: string)
    local name, value = match(header, '^([^=]+)=([^;]*)')
    if name and value then
        if value == '' then
            MiddlewareCookieSession.store[name] = nil
        else
            MiddlewareCookieSession.store[name] = value
        end
    end
end

function MiddlewareCookieSession.call (_args: MiddlewareCookieSession, req: Middleware.Request): Middleware.CallRet
    local t: {string} = {}
    for k, v in pairs(MiddlewareCookieSession.store) do
        t[#t+1] = k .. '=' .. v
    end
    if #t > 0 then
        req.headers['cookie'] = tconcat(t, '; ')
    end

    return  function (res: Middleware.Response): Middleware.Response
                local header = res.headers and res.headers['set-cookie']
                if header then
                    local pos = 1
                    while true do
                        local start, end_ = find(header, ', ', pos, true)
                        if not start then
                            set(sub(header, pos))
                            break
                        end
                        set(sub(header, pos, start - 1))
                        pos = end_ + 1
                    end
                end
                return res
            end
end

return MiddlewareCookieSession
--
-- Copyright (c) 2024-2025 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
