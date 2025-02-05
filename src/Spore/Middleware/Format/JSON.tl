--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore/>
--

local decode = require'dkjson'.decode
local encode = require'dkjson'.encode
local find = string.find
local raises = require'Spore'.raises
local _ENV = nil

local type Middleware = require'Spore.Middleware'

local record MiddlewareFormatJSON is Middleware
    call: function(args: MiddlewareFormatJSON, req: Middleware.Request): Middleware.CallRet

    ['content-type']: string
end

MiddlewareFormatJSON['content-type'] = 'application/json'

function MiddlewareFormatJSON.call (_args: MiddlewareFormatJSON, req: Middleware.Request): Middleware.CallRet
    local spore = req.env.spore
    local payload = spore.payload
    if payload and payload is {string:any} then
        spore.payload = encode(payload)
        req.headers['content-type'] = MiddlewareFormatJSON['content-type']
    end
    req.headers['accept'] = MiddlewareFormatJSON['content-type']

    return  function (res: Middleware.Response): Middleware.Response
                local header = res.headers and res.headers['content-type']
                local body = res.body
                if header and find(header, MiddlewareFormatJSON['content-type'], 1, true) and body is string then
                    local r, _, msg = decode(body)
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

return MiddlewareFormatJSON
--
-- Copyright (c) 2010-2025 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
