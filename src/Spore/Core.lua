
--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore/>
--

local parse = require'socket.url'.parse
local assert = assert
local pairs = pairs
local require = require
local select = select
local tonumber = tonumber
local tostring = tostring
local type = type
local resume = coroutine.resume
local yield = coroutine.yield
local stderr = io.stderr
local gsub = string.gsub
local match = string.match
local Request = require'Spore.Request'.new
local request = require'Spore.Protocols'.request

local _ENV = nil
local m = {}

local function _enable_if (self, cond, mw, args)
    if not match(mw, '^Spore%.Middleware%.') then
        mw = 'Spore.Middleware.' .. mw
    end
    local _m = require(mw)
    assert(type(_m.call) == 'function', mw .. " without a function call")
    local t = self.middlewares
    t[#t+1] = {
        cond = cond,
        code = function (req)
            local res = _m.call(args, req)
            if type(res) == 'thread' then
                yield()
                res = select(2, resume(res))
            end
            return res
        end,
    }
end

function m:enable_if (cond, mw, args)
    local checktype = require'Spore'.checktype
    checktype('enable_if', 2, cond, 'function')
    checktype('enable_if', 3, mw, 'string')
    args = args or {}
    checktype('enable_if', 4, args, 'table')
    _enable_if(self, cond, mw, args)
end

function m:enable (mw, args)
    local checktype = require'Spore'.checktype
    checktype('enable', 2, mw, 'string')
    args = args or {}
    checktype('enable', 3, args, 'table')
    _enable_if(self, function () return true end, mw, args)
end

function m:reset_middlewares ()
    self.middlewares = {}
end

function m:_http_request (env)
    local req = Request(env)
    local callbacks = {}
    local response
    local middlewares = self.middlewares
    for i = 1, #middlewares do
        local mw = middlewares[i]
        if mw.cond(req) then
            local res = mw.code(req)
            if type(res) == 'function' then
                callbacks[#callbacks+1] = res
            elseif type(res) == 'table' then
                if res.status == 599 then
                    return res
                end
                response = res
                break
            end
        end
    end

    if response == nil then
        req:finalize()
        response = request(req)
    end

    for i = #callbacks, 1, -1 do
        local cb = callbacks[i]
        response = cb(response)
    end

    return response
end

local function validate (caller, method, params, payload)
    if method.required_payload then
        assert(payload, "payload is required for method " .. caller)
    end
    if payload then
        assert(method.required_payload
            or method.optional_payload
            or method.payload, "payload is not expected for method " .. caller)
    end

    local required_params = method.required_params or {}
    for i = 1, #required_params do
        local v = required_params[i]
        assert(params[v], v .. " is required for method " .. caller)
    end

    if not method.unattended_params then
        local optional_params = method.optional_params or {}
        for param in pairs(params) do
            if not match(param, '^oauth_') then
                local found = false
                for i = 1, #required_params do
                    if param == required_params[i] then
                        found = true
                        break
                    end
                end
                if not found then
                    for i = 1, #optional_params do
                        if param == optional_params[i] then
                            found = true
                            break
                        end
                    end
                end
                assert(found, param .. " is not expected for method " .. caller)
            end
        end
    end
end
m.validate = validate

function m:_wrap (name, method, args, spore)
    args = args or {}
    local checktype = require'Spore'.checktype
    checktype(name, 2, args, 'table')
    local params = {}
    for k, v in pairs(args) do
        if type(k) == 'number' then
            v = tostring(v)
            params[v] = v
        else
            params[tostring(k)] = v
        end
    end
    local payload = params.spore_payload or params.payload
    params.spore_payload = nil
    params.payload = nil
    if method.payload then
        payload = {}
        for i = 1, #method.payload do
            local v = method.payload[i]
            payload[v] = params[v]
        end
    end
    if require'Spore'.early_validate then
        validate(name, method, params, payload)
    end

    local base_url = parse(method.base_url)
    local path_url = parse(method.path) or {}
    local path_info = (base_url.path or '') .. (path_url.path or '')
    path_info = gsub(path_info, '//', '/')

    local env = {
        REQUEST_METHOD  = method.method,
        SERVER_NAME     = base_url.host,
        SERVER_PORT     = base_url.port,
        PATH_INFO       = path_info,
        REQUEST_URI     = '',
        QUERY_STRING    = path_url.query,
        HTTP_USER_AGENT = 'lua-Spore',
        spore = {
            caller          = name,
            method          = method,
            expected        = method.expected_status,
            authentication  = method.authentication,
            params          = params,
            form_data       = method['form-data'],
            headers         = method.headers,
            payload         = payload,
            errors          = spore.errors or stderr,
            debug           = spore.debug,
            url_scheme      = base_url.scheme,
            format          = method.formats,
        },
        sporex = {},
    }
    if method.deprecated and spore.debug then
        spore.debug:write(name, " is deprecated\n")
    end
    local response = self:_http_request(env)

    local expected_status = method.expected_status
    if expected_status then
        local status = response.status
        local found = false
        for i = 1, #expected_status do
            if status == tonumber(expected_status[i]) then
                found = true
                break
            end
        end
        if not found then
            if spore.errors then
                local req = response.request
                spore.errors:write(req.method, " ", req.url, "\n")
                spore.errors:write(status, "\n")
            end
            local raises = require'Spore'.raises
            raises(response, tostring(status) .. ' not expected')
        end
    end
    return response
end

return m
--
-- Copyright (c) 2010-2024 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
