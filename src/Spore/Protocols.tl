
--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore>
--

local ltn12 = require'ltn12'            -- luasocket
local parse = require'socket.url'.parse -- luasocket
local assert = assert
local pairs = pairs
local pcall = pcall
local require = require
local tonumber = tonumber
local tostring = tostring
local create = coroutine.create
local yield = coroutine.yield
local open = io.open
local match = string.match
local tconcat = table.concat
local _ENV = nil

local type Middleware = require'Spore.Middleware'

local record OpensslContext
    VERIFY_NONE: integer
end

local record HttpTls
    record Context
        setVerify: function(self: Context, integer)
    end

    new_client_context: function(): Context
end

local record HttpRequest
    record REQUEST
        record Headers
            append: function(self: Headers, name: string, value: string)
            each: function(self: Headers): (function(): string, string)
            get: function(self: Headers, name: string): string
            get_comma_separated: function(self: Headers, name: string): string
            upsert: function(self: Headers, name: string, value: string)
        end

        record Stream
            get_body_as_string: function(self: Stream): string
            get_body_until: function(self: Stream, sep: string, plain: boolean): string
            shutdown: function(Stream: self)
        end

        go: function(self: REQUEST): Headers, Stream
        set_body: function(self: REQUEST, body: string)
        to_uri: function(self: REQUEST): string

        ctx: HttpTls.Context
        env: any
        follow_redirects: boolean
        headers: Headers
        tls: boolean
    end

    new_from_uri: function(uri: string): REQUEST
end

local record Protocol
    request: function(Middleware.Request): string, integer, {string:string}, string
end

local protocol: {string:Protocol}
local http_request: HttpRequest
local http_tls: HttpTls
local openssl_context: OpensslContext
if pcall(require, 'http.version') then                  -- lua-http
    http_request = require'http.request' as HttpRequest
    http_tls = require'http.tls' as HttpTls
    openssl_context = require'openssl.ssl.context' as OpensslContext
else
    local r, https = pcall(require, 'ssl.https') as (boolean, Protocol)         -- luasec
    protocol = {
        http  = require'socket.http' as Protocol,                               -- luasocket
        https = r and https or nil,
    }
end

local record Protocols
    slurp: function(name: string, debug_: FILE): string
    request: function(req: Middleware.Request): thread|Middleware.Response
end

local function slurp (name: string, debug_: FILE): string
    local uri = parse(name)
    if not uri.scheme or uri.scheme == 'file' then
        local f, msg = open(uri.path)
        assert(f, msg)
        local content = f:read '*a'
        f:close()
        return content
    else
        local res = Protocols.request{
            env = {
                spore = {
                    url_scheme = uri.scheme,
                    debug = debug_,
                },
            },
            method = 'GET',
            url = name,
        } as Middleware.Response
        assert(res.status == 200, tostring(res.status) .. " not expected")
        return res.body as string
    end
end
Protocols.slurp = slurp

if protocol then
    local function request (req: Middleware.Request): Middleware.Response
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
        assert(_, status)
        if spore.debug then
            spore.debug:write(line, "\n")
        end
        return {
            request = req,
            status = status,
            headers = headers,
            body = tconcat(t),
        }
    end
    Protocols.request = request
else
    local function request (sreq: Middleware.Request): thread|Middleware.Response
        local env = sreq.env
        local spore = env.spore
        local req = http_request.new_from_uri(sreq.url)
        req.env = env
        req.follow_redirects = sreq.redirect
        req.headers:upsert(':method', sreq.method)
        for k, v in pairs(sreq.headers) do
            if k == 'host' then
                req.headers:upsert(':authority', v)
            elseif k == 'user-agent' then
                req.headers:upsert(k, v)
            else
                req.headers:append(k, v)
            end
        end

        local body = spore.body
        if body then
            req:set_body(body)
        end

        if req.tls then
            local ctx = http_tls.new_client_context()
            ctx:setVerify(openssl_context.VERIFY_NONE)
            req.ctx = ctx
        end

        if spore.debug then
            spore.debug:write(req.headers:get(':method'), " ", req:to_uri(), "\n")
            for k, v in req.headers:each() do
                spore.debug:write(k, ": ", v, "\n")
            end
        end
        local headers, stream = req:go()
        assert(headers, stream)
        if spore.debug then
            for k, v in headers:each() do
                spore.debug:write(k, ": ", v, "\n")
            end
        end

        local ct = headers:get('content-type')
        if ct and match(ct, '^text/event%-stream') then
            return create(function ()
                while true do
                    local line = stream:get_body_until('\n\n', true)
                    if line == '' then
                        break
                    end
                    yield(line)
                end
            end)
        end

        local status = tonumber(headers:get(':status')) as integer
        local h = {}
        for k in headers:each() do
            if k ~= ':status' and not h[k] then
                h[k] = headers:get_comma_separated(k)
            end
        end
        body = stream:get_body_as_string()
        stream:shutdown()
        return {
            request = sreq,
            status = status,
            headers = h,
            body = body,
        }
    end
    Protocols.request = request
end

return Protocols
--
-- Copyright (c) 2010-2025 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
