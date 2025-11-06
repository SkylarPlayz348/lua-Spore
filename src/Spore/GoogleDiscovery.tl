
--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore>
--

local decode = require'dkjson'.decode
local assert = assert
local error = error
local pairs = pairs
local type = type
local gsub = string.gsub
local Spore = require'Spore'
local checktype = require'Spore'.checktype
local new_from_lua = require'Spore'.new_from_lua
local slurp = require'Spore.Protocols'.slurp

local record GoogleDiscovery
    record API
        record Parameter
            -- id: string
            -- type: string
            -- description: string
            -- default: string
            required: boolean
            -- deprecated: boolean
        end

        record Method
            id: string
            path: string
            -- flatPath: string
            httpMethod: string
            -- description: string
            -- deprecated: boolean
            parameters: {string:Parameter}
        end

        record Resource
            methods: {string:Method}
        end

        -- kind: string
        -- discoveryVersion: string
        -- id: string
        -- name: string
        -- canonicalName: string
        version: string
        -- revision: string
        title: string
        description: string
        documentationLink: string
        -- protocol: string
        -- rootUrl: string
        -- endpoints
        -- parameters
        -- auth
        -- schemas
        -- methods
        -- baseUrl: string (deprecated)
        basePath: string                -- deprecated
        servicePath: string
        -- batchPath: string
        resources: {string:Resource}
    end

    record Disco is Spore.SPORE
        record Params
            api: string
            version: string
        end

        record Response
            body: GoogleDiscovery.API
            status: integer
        end

        get: function(self: Disco, api: Params): Response
    end

    convert: function (gdoc: API): Spore.API
    new_from_discovery: function(api: string|Disco.Params, opts?: Spore.Options): Spore.SPORE
end

local expected_status: {string:{integer}} = {
    GET     = { 200, 404 },
    DELETE  = { 204 },
}

local function convert (gdoc: GoogleDiscovery.API): Spore.API
    local meta: {string:string}
    local documentation = gdoc.documentationLink
    if documentation then
        meta = {
            documentation = documentation,
        }
    end
    local spore: Spore.API = {
        name = gdoc.title,
        version = gdoc.version,
        description = gdoc.description,
        base_url = 'https://www.googleapis.com' .. (gdoc.servicePath or gdoc.basePath),
        methods = {},
        meta = meta,
    }

    local function populate (resources: {string:GoogleDiscovery.API.Resource})
        for _, resource in pairs(resources) do
            if not resource.methods then
                populate(resource as {string:GoogleDiscovery.API.Resource})
            else
                for _, meth in pairs(resource.methods) do
                    local methname = gsub(gsub(meth.id, '%w+%.', '', 1), '%.', '_')
                    local required_params: {string}
                    local optional_params = { 'alt', 'fields', 'key', 'prettyPrint', 'userIp' }
                    for pname, param in pairs(meth.parameters or {}) do
                        if param.required then
                            if not required_params then
                                required_params = {}
                            end
                            required_params[#required_params+1] = pname
                        else
                            optional_params[#optional_params+1] = pname
                        end
                    end
                    spore.methods[methname] = {
                        path = gsub(meth.path, '{([%w_]+)}', ':%1'),
                        method = meth.httpMethod,
                        required_params = required_params,
                        optional_params = optional_params,
                        required_payload = (meth.httpMethod == 'POST')
                                        or (meth.httpMethod == 'PUT')
                                        or nil,
                        expected_status = expected_status[meth.httpMethod],
                    }
                end
            end
        end
    end  -- populate

    populate(gdoc.resources)
    return spore
end
GoogleDiscovery.convert = convert

function GoogleDiscovery.new_from_discovery (api: string|GoogleDiscovery.Disco.Params, opts?: Spore.Options): Spore.SPORE
    opts = opts or {}
    checktype('new_from_discovery', 2, opts, 'table')
    if api is string then
        local gdoc, _, msg = decode(slurp(api, Spore.debug)) as (GoogleDiscovery.API, any, string)
        assert(gdoc, msg)
        return new_from_lua(convert(gdoc), opts, gdoc)
    end
    if api is GoogleDiscovery.Disco.Params then
        local discovery = new_from_lua {
            base_url = 'https://www.googleapis.com/discovery/v1/',
            methods = {
                get = {
                    path = 'apis/:api/:version/rest',
                    method = 'GET',
                    required_params = { 'api', 'version' },
                    expected_status = { 200 },
                },
            },
        } as GoogleDiscovery.Disco
        discovery:enable('Format.JSON')
        local r = discovery:get(api)
        return new_from_lua(convert(r.body), opts)
    end
    error("bad argument #1 to new_from_discovery (string or table expected, got "
          .. type(api) .. ")")
end

return GoogleDiscovery
--
-- Copyright (c) 2011-2025 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
