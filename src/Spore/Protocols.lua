
--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore>
--

local ltn12 = require'ltn12'            -- luasocket
local parse = require'socket.url'.parse -- luasocket
local assert = assert
local pairs = pairs
local pcall = pcall
local tostring = tostring
local open = io.open
local tconcat = table.concat

local r, http, https
r, http = pcall(require, 'http.compat.socket')  -- lua-http
if not r then
    http = nil
    r, https = pcall(require, 'ssl.https')      -- luasec
    if not r then
        https = nil
    end
end
local protocol = {
    http    = http or require'socket.http',
    https   = http or https,
}

local _ENV = nil
local m = {}

local function slurp (name, debug_)
    local uri = parse(name)
    if not uri.scheme or uri.scheme == 'file' then
        local f, msg = open(uri.path)
        assert(f, msg)
        local content = f:read '*a'
        f:close()
        return content
    else
        local res = m.request{
            env = {
                spore = {
                    url_scheme = uri.scheme,
                    debug = debug_,
                },
            },
            method = 'GET',
            url = name,
        }
        assert(res.status == 200, tostring(res.status) .. " not expected")
        return res.body
    end
end
m.slurp = slurp

local function request (req)
    local spore = req.env.spore
    local prot = protocol[spore.url_scheme]
    assert(prot, "not protocol " .. spore.url_scheme)

    local body = spore.body
    if body then
        req.source = ltn12.source.string(body)
    end

    if req.method == 'POST' and not req.headers['content-length'] then
        req.headers['content-length'] = '0'
    end

    local t = {}
    req.sink = ltn12.sink.table(t)

    if spore.debug then
        spore.debug:write(req.method, " ", req.url, "\n")
        for k, v in pairs(req.headers or {}) do
            spore.debug:write(k, ": ", v, "\n")
        end
    end
    local _, status, headers, line = prot.request(req)
    if spore.debug then
        spore.debug:write(line or status, "\n")
    end
    return {
        request = req,
        status = status,
        headers = headers,
        body = tconcat(t),
    }
end
m.request = request

return m
--
-- Copyright (c) 2010-2024 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
