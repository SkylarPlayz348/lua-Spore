--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore/>
--

local dump = require'lyaml'.dump
local load = require'lyaml'.load
local pcall = pcall
local find = string.find
local raises = require'Spore'.raises
local _ENV = nil

local type Middleware = require'Spore.Middleware'

local record MiddlewareFormatYAML is Middleware
    call: function(args: MiddlewareFormatYAML, req: Middleware.Request): Middleware.CallRet

    ['content-type']: string
end

MiddlewareFormatYAML['content-type'] = 'text/x-yaml'

function MiddlewareFormatYAML.call (_args: MiddlewareFormatYAML, req: Middleware.Request): Middleware.CallRet
    local spore = req.env.spore
    local payload = spore.payload
    if payload and payload is {string:any} then
        spore.payload = dump({ payload })
        req.headers['content-type'] = MiddlewareFormatYAML['content-type']
    end
    req.headers['accept'] = MiddlewareFormatYAML['content-type']

    return  function (res: Middleware.Response): Middleware.Response
                local header = res.headers and res.headers['content-type']
                local body = res.body
                if header and find(header, MiddlewareFormatYAML['content-type'], 1, true) and body is string then
                    local r, msg = pcall(function ()
                        res.body = load(body)
                    end) as (boolean, string)
                    if not r then
                        if spore.errors then
                            spore.errors:write(msg)
                            spore.errors:write(body, "\n")
                        end
                        if res.status == 200 then
                            raises(res, msg)
                        end
                    end
                end
                return res
            end
end

return MiddlewareFormatYAML
--
-- Copyright (c) 2010-2025 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
