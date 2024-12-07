
--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore>
--

local encode = require'dkjson'.encode
local ltn12 = require'ltn12'            -- luasocket
local base64 = require'mime'.b64        -- luasocket
local parse = require'socket.url'.parse -- luasocket
local assert = assert
local pairs = pairs
local pcall = pcall
local require = require
local tostring = tostring
local type = type
local unpack = table.unpack or unpack
local open = io.open
local random = math.random
local char = string.char
local gsub = string.gsub
local sub = string.sub
local tconcat = table.concat

if _VERSION < 'Lua 5.4' then
    math.randomseed(os.time())
end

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

local function slurp (name)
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
                    debug = require'Spore'.debug,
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

local function boundary (size)
    local t = {}
    for _ = 1, 3 * size do
        t[#t+1] = random(256) - 1
    end
    return (gsub(base64(char(unpack(t))), '%W', 'X'))
end

local function _form_data (data)
    local p = {}
    for k, v in pairs(data) do
        if sub(v, 1, 1) == '@' then
            local fname = sub(v, 2)
            local content = slurp(fname)
            p[#p+1] = 'content-disposition: form-data; name="' .. k .. '"; filename="' .. fname ..'"\r\n'
                   .. 'content-type: application/octet-stream\r\n\r\n'
                   .. content
        else
            p[#p+1] = 'content-disposition: form-data; name="' .. k .. '"\r\n\r\n' .. v
        end
    end

    local b = boundary(10)
    local t = {}
    for i = 1, #p do
        t[#t+1] = '--'
        t[#t+1] = b
        t[#t+1] = '\r\n'
        t[#t+1] = p[i]
        t[#t+1] = '\r\n'
    end
    t[#t+1] = '--'
    t[#t+1] = b
    t[#t+1] = '--'
    t[#t+1] = '\r\n'
    return tconcat(t), b
end

local function request (req)
    local spore = req.env.spore
    local prot = protocol[spore.url_scheme]
    assert(prot, "not protocol " .. spore.url_scheme)

    local form_data = spore.form_data
    if form_data then
        local content, _boundary = _form_data(form_data)
        req.source = ltn12.source.string(content)
        req.headers['content-length'] = tostring(#content)
        req.headers['content-type'] = 'multipart/form-data; boundary=' .. _boundary
    end

    local payload = spore.payload
    if payload then
        if type(payload) == 'table' then
            payload = encode(payload)
        end
        req.source = ltn12.source.string(payload)
        req.headers['content-length'] = tostring(#payload)
        req.headers['content-type'] = req.headers['content-type'] or 'application/x-www-form-urlencoded'
    end

    if req.method == 'POST' then
        if req.body then
            req.headers['content-length'] = tostring(#req.body)
        elseif not req.headers['content-length'] then
            req.headers['content-length'] = '0'
        end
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
