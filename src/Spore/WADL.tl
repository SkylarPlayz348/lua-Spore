
--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore>
--
-- Web Application Description Language
-- see https://www.w3.org/Submission/wadl/

-- LIMITATION: cross-references are not supported

local assert = assert
local ipairs = ipairs
local tonumber = tonumber
local gsub = string.gsub
local Spore = require'Spore'
local checktype = require'Spore'.checktype
local new_from_lua = require'Spore'.new_from_lua
local slurp = require'Spore.Protocols'.slurp
local parse = require'Spore.XML'.parse

local record WADL
    record API
        record Param
            -- id
            name: string
            style: string
            -- type
            -- default
            -- path
            required: string
            -- repeating
            -- fixed
        end

        record Request
            -- doc
            -- representation
            param: {Param}
        end

        record Response
            status: string
            -- doc
            -- representation
            -- param
        end

        record Method
            name: string
            id: string
            -- doc
            request: {Request}
            response: {Response}
        end

        record Resource
            -- id
            path: string
            -- type
            -- queryType
            -- doc
            -- param
            method: {Method}
            resource: {Resource}
        end

        record Resources
            base: string
            resource: {Resource}
        end

        -- doc
        -- gramars
        resources: {Resources}
        method: {Method}
    end

    convert: function(doc: string): Spore.API
    new_from_wadl: function(name: string, opts?: Spore.Options): Spore.SPORE
end

local function convert_uri_template (uri: string): string
    -- see RFC 6570
    return (gsub(uri, '{([%w_]+)}', ':%1'))
end

local function convert (doc: string): Spore.API
    local wadl = assert(assert(parse(doc)).application as WADL.API)
    local base_url: string
    local spore: Spore.API = {
        methods = {},
    }

    local function get_params (params: {WADL.API.Param}, required_prm: {string}, optional_prm: {string}): {string}, {string}
        local function clone (t: {string}): {string}
            if t then
                local r = {}
                for i = 1, #t do
                    r[i] = t[i]
                end
                return r
            end
        end -- clone

        local required_params = clone(required_prm)
        local optional_params = clone(optional_prm)
        for _, param in ipairs(params or {}) do
            if param.style ~= 'header' then
                if param.required and (param.required == 'true'
                                    or param.required == '1') then
                    if not required_params then
                        required_params = {}
                    end
                    required_params[#required_params+1] = param.name
                else
                    if not optional_params then
                        optional_params = {}
                    end
                    optional_params[#optional_params+1] = param.name
                end
            end
        end
        return required_params, optional_params
    end -- get_params

    local function populate (methods: {WADL.API.Method}, path?: string, required_prm?: {string}, optional_prm?: {string})
        path = path and convert_uri_template(path)
        for _, meth in ipairs(methods or {}) do
            local methname = assert(meth.id, "method name missing")
            local method = meth.name
            local request = meth.request and meth.request[1]
            local params = request and request.param
            local required_params, optional_params = get_params(params, required_prm, optional_prm)
            local expected_status: {integer}
            for _, response in ipairs(meth.response or {}) do
                local status = response.status
                if status then
                    if not expected_status then
                        expected_status = {}
                    end
                    expected_status[#expected_status+1] = tonumber(status) as integer
                end
            end
            spore.methods[methname] = {
                base_url = base_url,
                path = path,
                method = method,
                required_params = required_params,
                optional_params = optional_params,
                required_payload = (method == 'POST')
                                or (method == 'PUT')
                                or nil,
                expected_status = expected_status,
            }
        end
    end -- populate

    local function walk (resource: {WADL.API.Resource}, required_prm?: {string}, optional_prm?: {string})
        for _, _resource in ipairs(resource or {}) do
            local required_params, optional_params = get_params({}, required_prm, optional_prm)
            walk(_resource.resource, required_params, optional_params)
            populate(_resource.method, _resource.path, required_params, optional_params)
        end
    end --walk

    for _, _resources in ipairs(wadl.resources or {}) do
        base_url = _resources.base
        walk(_resources.resource)
    end

    populate(wadl.method)

    return spore
end
WADL.convert = convert

function WADL.new_from_wadl (name: string, opts?: Spore.Options): Spore.SPORE
    opts = opts or {}
    checktype('new_from_wadl', 1, name, 'string')
    checktype('new_from_wadl', 2, opts, 'table')
    local content = slurp(name, Spore.debug)
    return new_from_lua(convert(content), opts)
end

return WADL
--
-- Copyright (c) 2012-2025 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
