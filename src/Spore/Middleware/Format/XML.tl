--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore/>
--

local find = string.find
local raises = require'Spore'.raises
local dump = require'Spore.XML'.dump
local parse = require'Spore.XML'.parse
local _ENV = nil

local type Middleware = require'Spore.Middleware'
local type XML = require'Spore.XML'

local record MiddlewareFormatXML is Middleware, XML.Options
    call: function(args: MiddlewareFormatXML, req: Middleware.Request): Middleware.CallRet

    ['content-type']: string
end

MiddlewareFormatXML['content-type'] = 'text/xml'

function MiddlewareFormatXML.call (args: MiddlewareFormatXML, req: Middleware.Request): Middleware.CallRet
    local spore = req.env.spore
    local payload = spore.payload
    if payload and payload is {string:any} then
        spore.payload = dump(payload as XML.Simple, args)
        req.headers['content-type'] = MiddlewareFormatXML['content-type']
    end
    req.headers['accept'] = MiddlewareFormatXML['content-type']

    return  function (res: Middleware.Response): Middleware.Response
                local header = res.headers and res.headers['content-type']
                local body = res.body
                if header and find(header, MiddlewareFormatXML['content-type'], 1, true) and body is string then
                    local r, msg = parse(body, args)
                    if r then
                        res.body = r
                    else
                        if spore.errors then
                            spore.errors:write(msg, "\n")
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

return MiddlewareFormatXML
--
-- Copyright (c) 2010-2025 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
