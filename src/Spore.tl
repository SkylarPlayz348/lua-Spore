
--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore>
--
local decode = require'dkjson'.decode
local parse = require'socket.url'.parse
local assert = assert
local error = error
local pairs = pairs
local require = require
local setmetatable = setmetatable
local tonumber = tonumber
local tostring = tostring
local type = type
local unpack = table.unpack
local resume = coroutine.resume
local yield = coroutine.yield
local stderr = io.stderr
local gsub = string.gsub
local match = string.match
local request = require'Spore.Protocols'.request
local slurp = require'Spore.Protocols'.slurp
local Request = require'Spore.Request'.new

local type Middleware = require'Spore.Middleware'

local record Spore
    interface SPORE
        type Cond = function(req?: Middleware.Request): boolean

        enable_if: function(self: SPORE, cond: Cond, mw: string, args?: Middleware)
        enable: function(self: SPORE, mw: string, args?: Middleware)
        reset_middlewares: function(self: SPORE)
        _src: any
    end

    record API
        name: string
        description: string
        authority: string
        base_url: string
        formats: {string}
        version: string
        authentication: boolean
        methods: {string:Middleware.Env.Method}
        unattended_params: boolean
        expected_status: {integer}
        meta: {string:string}
    end

    record Options
        base_url: string
        formats: {string}
        authentication: boolean
        unattended_params: boolean
        expected_status: {integer}
    end

    raises: function(response: Middleware.Response, reason: string)
    checktype: function(caller: string, narg: integer, arg: any, tname: string)
    new_from_lua: function(spec: API, opts?: Options, src?: any): SPORE
    new_from_string: function(...: string|Options): SPORE
    new_from_spec: function(...: string|Options): SPORE
    methname_modifier: function(string): string
    debug: FILE
    errors: FILE

    _NAME: string
    _VERSION: string
    _DESCRIPTION: string
    _COPYRIGHT: string
end

local record Impl is Spore.SPORE
    type Params = {integer|string:any}

    _http_request: function(self: Impl, env: Middleware.Env): thread|Middleware.Response
    _wrap: function(self: Impl, name: string, method: Middleware.Env.Method, prms: Params): thread|Middleware.Response

    record MIDDLEWARE
        cond: Spore.SPORE.Cond
        code: function(req: Middleware.Request): Middleware.CallRet
    end

    _middlewares: {MIDDLEWARE}
    _early_validate: boolean
end

local type METHOD = function(Impl, Impl.Params): thread|Middleware.Response
local type ALT = {string:METHOD}

local record Exception
    response: Middleware.Response
    reason: string
end

local function raises (response: Middleware.Response, reason: string)
    local ex: Exception = { response = response, reason = reason }
    local mt = { __tostring = function (self: Exception): string return self.reason end }
    error(setmetatable(ex, mt))
end
Spore.raises = raises

local function checktype (caller: string, narg: integer, arg: any, tname: string)
    assert(type(arg) == tname, "bad argument #" .. tostring(narg) .. " to "
          .. caller .. " (" .. tname .. " expected, got " .. type(arg) .. ")")
end
Spore.checktype = checktype

local function _enable_if (self: Impl, cond: Spore.SPORE.Cond, mw: string, args: Middleware)
    if not match(mw, '^Spore%.Middleware%.') then
        mw = 'Spore.Middleware.' .. mw
    end
    local _m = require(mw) as Middleware
    assert(type(_m.call) == 'function', mw .. " without a function call")
    local t = self._middlewares
    t[#t+1] = {
        cond = cond,
        code = function (req: Middleware.Request): Middleware.CallRet
            local res = _m.call(args, req)
            if res is thread then
                yield()
                res = select(2, resume(res)) as Middleware.CallRet
            end
            return res
        end,
    }
    if _m.early_validate == false then
        self._early_validate = false
    end
end

function Impl:enable_if (cond: Spore.SPORE.Cond, mw: string, args?: Middleware)
    checktype('enable_if', 2, cond, 'function')
    checktype('enable_if', 3, mw, 'string')
    args = args or {}
    checktype('enable_if', 4, args, 'table')
    _enable_if(self, cond, mw, args)
end

function Impl:enable (mw: string, args?: Middleware)
    checktype('enable', 2, mw, 'string')
    args = args or {}
    checktype('enable', 3, args, 'table')
    _enable_if(self, function (): boolean return true end, mw, args)
end

function Impl:reset_middlewares ()
    self._middlewares = {}
    self._early_validate = true
end

function Impl:_http_request (env: Middleware.Env): thread|Middleware.Response
    local req = Request(env)
    local callbacks = {}
    local response: thread|Middleware.Response
    local middlewares = self._middlewares
    for i = 1, #middlewares do
        local mw = middlewares[i]
        if mw.cond(req) then
            local res = mw.code(req)
            if res is function(Middleware.Response): Middleware.Response then
                callbacks[#callbacks+1] = res
            elseif res is Middleware.Response then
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
        if response is Middleware.Response then
            local cb = callbacks[i]
            response = cb(response)
        end
    end

    return response
end

function Impl:_wrap (name: string, method: Middleware.Env.Method, prms: Impl.Params): thread|Middleware.Response
    prms = prms or {}
    checktype(name, 2, prms, 'table')
    local params: {string:any} = {}
    for k, v in pairs(prms) do
        if k is integer then
            v = tostring(v)
            params[v as string] = v
        else
            params[tostring(k)] = v
        end
    end
    local payload = (params.spore_payload or params.payload) as {string:any}
    params.spore_payload = nil
    params.payload = nil
    if method.payload then
        payload = {}
        for i = 1, #method.payload do
            local v = method.payload[i]
            payload[v] = params[v]
        end
    end

    local base_url = parse(method.base_url)
    local path_url = parse(method.path) or {}
    local path_info = (base_url.path or '') .. (path_url.path or '')
    path_info = gsub(path_info, '//', '/')

    local env: Middleware.Env = {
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
            errors          = Spore.errors or stderr,
            debug           = Spore.debug,
            url_scheme      = base_url.scheme,
            format          = method.formats,
            early_validate  = self._early_validate,
        },
        sporex = {},
    }
    if method.deprecated and Spore.debug then
        Spore.debug:write(name, " is deprecated\n")
    end
    local response = self:_http_request(env)

    local expected_status = method.expected_status
    if expected_status and response is Middleware.Response then
        local status = response.status
        local found = false
        for i = 1, #expected_status do
            if status == tonumber(expected_status[i]) then
                found = true
                break
            end
        end
        if not found then
            if Spore.errors then
                local req = response.request
                Spore.errors:write(req.method, " ", req.url, "\n")
                Spore.errors:write(status, "\n")
            end
            raises(response, tostring(status) .. ' not expected')
        end
    end
    return response
end

local function new (): Spore.SPORE
    local obj: Impl = {
        _early_validate = true,
        _middlewares = {}
    }
    return setmetatable(obj, { __index = Impl })
end

local function populate (obj: Spore.SPORE, spec: Spore.API, opts: Spore.Options)
    assert(spec.methods, "no method in spec")
    local methname_modifier = Spore.methname_modifier
    for k, v in pairs(spec.methods) do
        if methname_modifier is function(string): string then
            k = methname_modifier(k)
        end
        v.authentication = opts.authentication or v.authentication or spec.authentication
        v.base_url = opts.base_url or v.base_url or spec.base_url
        v.expected_status = opts.expected_status or v.expected_status or spec.expected_status
        v.formats = opts.formats or v.formats or spec.formats
        v.unattended_params = opts.unattended_params or v.unattended_params or spec.unattended_params
        assert((obj as ALT)[k] == nil, k .. " duplicated")
        assert(v.method, k .. " without field method")
        assert(v.path, k .. " without field path")
        assert(type(v.expected_status or {}) == 'table', "expected_status of " .. k .. " is not an array")
        assert(type(v.required_params or {}) == 'table', "required_params of " .. k .. " is not an array")
        assert(type(v.optional_params or {}) == 'table', "optional_params of " .. k .. " is not an array")
        assert(type(v.payload or {}) == 'table', "payload of " .. k .. " is not an array")
        assert(type(v['form-data'] or {}) == 'table', "form-data of " .. k .. " is not an hash")
        assert(type(v.headers or {}) == 'table', "headers of " .. k .. " is not an hash")
        assert(v.base_url, k .. ": base_url is missing")
        local uri = parse(v.base_url)
        assert(uri, k .. ": base_url is invalid")
        assert(uri.host, k .. ": base_url without host")
        assert(uri.scheme, k .. ": base_url without scheme")
        if v.required_payload or v.optional_payload then
            assert(not v['form-data'], "payload and form-data are exclusive")
            assert(not v.payload, "payload and required_payload|optional_payload are exclusive")
        end
        (obj as ALT)[k] =  function (self: Impl, prms: Impl.Params): thread|Middleware.Response
                      return self:_wrap(k, v, prms)
                  end
    end
end

local function new_from_lua (spec: Spore.API, opts?: Spore.Options, src?: any): Spore.SPORE
    opts = opts or {}
    checktype('new_from_lua', 1, spec, 'table')
    checktype('new_from_lua', 2, opts, 'table')
    local obj = new()
    populate(obj, spec, opts)
    obj._src = src
    return obj
end
Spore.new_from_lua = new_from_lua

local function new_from_string (...: string|Spore.Options): Spore.SPORE
    local args: {string|Spore.Options} = {...}
    local opts: Spore.Options = {}
    local nb: integer
    for i = 1, #args do
        local arg = args[i]
        if i > 1 and arg is Spore.Options then
            opts = arg
            break
        end
        checktype('new_from_string', i, arg, 'string')
        nb = i
    end

    local obj = new()
    for i = 1, nb do
        local spec, _, msg = decode(args[i] as string) as (Spore.API, any, string)
        assert(spec, msg)
        populate(obj, spec, opts)
    end
    return obj
end
Spore.new_from_string = new_from_string

local function new_from_spec (...: string|Spore.Options): Spore.SPORE
    local args: {string|Spore.Options} = {...}
    local opts: Spore.Options = {}
    local t: {string|Spore.Options} = {}
    for i = 1, #args do
        local arg = args[i]
        if i > 1 and arg is Spore.Options then
            opts = arg
            break
        end
        checktype('new_from_spec', i, arg, 'string')
        t[#t+1] = slurp(arg as string, Spore.debug)
    end
    t[#t+1] = opts
    return new_from_string(unpack(t))
end
Spore.new_from_spec = new_from_spec

Spore._NAME = ...
Spore._VERSION = '0.4.2'
Spore._DESCRIPTION = "lua-Spore : a generic ReST client"
Spore._COPYRIGHT = "Copyright (c) 2010-2025 Francois Perrad"
return Spore
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
