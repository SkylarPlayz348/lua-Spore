
--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore>
--

local load = require'lyaml'.load
local pairs = pairs
local tonumber = tonumber
local gmatch = string.gmatch
local gsub = string.gsub
local sub = string.sub
local upper = string.upper
local Spore = require'Spore'
local checktype = require'Spore'.checktype
local new_from_lua = require'Spore'.new_from_lua
local slurp = require'Spore.Protocols'.slurp

local record RAML
    enum Ops
        'get'
        'put'
        'post'
        'delete'
        'options'
        'head'
        'patch'
    end

    record Method
        record Parameter
            -- description
            required: boolean
        end

        record Header
            -- description
        end

        record Response
            -- description
            -- headers
            -- body
        end

        displayName: string
        description: string
        queryParameters: {string:Parameter}
        headers: {string:Header}
        -- queryString
        responses: {string:Response}
        body: {string:{string:{string:any}}}
        -- protocols
        -- is
        securedBy: {string}
    end

    record Resource
        -- displayName: string
        -- description: string
        -- is
        -- type
        securedBy: {string}
        -- uriParameters
    end
    type AltResource = {Ops:Method}

    record API
        title: string                   -- required
        description: string
        version: string
        baseUri: string
        -- baseUriParameters
        -- protocols
        -- mediaType
        -- documentation
        -- schemas
        -- types
        -- traits
        -- resourceTypes
        -- annotationTypes
        -- securitySchemes
        securedBy: {string}
        -- uses
    end
    type AltAPI = {string:Resource}

    spore: string

    convert: function(doc: API): Spore.API
    new_from_raml: function(api: string, opts?: Spore.Options): Spore.SPORE
end

RAML.spore = '1.1'

local function convert_uri_template (uri: string): string
    -- see RFC 6570
    return (gsub(uri, '{([%w_]+)}', ':%1'))
end

local ops: {RAML.Ops:boolean} = {
    get = true,
    put = true,
    post = true,
    delete = true,
    options = true,
    head = true,
    patch = true,
}

local function convert (doc: RAML.API): Spore.API
    local spore = {
        name = doc.title,
        description = doc.description,
        version = doc.version,
        base_url = doc.baseUri,
        methods = {},
        authentication = doc.securedBy and true or nil,
    }

    local function populate (resources: RAML.AltAPI, base: string, auth: boolean)
        for rpath, data in pairs(resources) do
            if sub(rpath, 1, 1) == '/' then
                local path = base .. rpath
                populate(data as RAML.AltAPI, path, data.securedBy and true or auth)
                for op, meth in pairs(data as RAML.AltResource) do
                    if ops[op] then
                        local headers: {string:string}
                        if meth.headers then
                            headers = {}
                            for name in pairs(meth.headers) do
                                headers[name] = ':' .. name
                            end
                        end

                        local required_params, optional_params: {string}, {string}
                        if meth.queryParameters then
                            for name, v in pairs(meth.queryParameters) do
                                if v.required then
                                    if not required_params then
                                        required_params = {}
                                    end
                                    required_params[#required_params+1] = name
                                else
                                    if not optional_params then
                                        optional_params = {}
                                    end
                                    optional_params[#optional_params+1] = name
                                end
                            end
                        end
                        for name in gmatch(path, '{([%w_]+)}') do
                            if not required_params then
                                required_params = {}
                            end
                            required_params[#required_params+1] = name
                        end

                        local expected_status: {integer}
                        if meth.responses then
                            expected_status = {}
                            for status in pairs(meth.responses) do
                                expected_status[#expected_status+1] = tonumber(status) as integer
                            end
                        end

                        local required_payload: boolean
                        local form_data: {string:string}
                        if meth.body then
                            local form = meth.body['multipart/form-data']
                            if form then
                                form_data = {}
                                for name in pairs(form.properties) do
                                    form_data[name] = ':' .. name
                                end
                            else
                                required_payload = true
                            end
                        end

                        spore.methods[meth.displayName or (op .. path)] = {
                            method = upper(op),
                            path = (RAML.spore == '1.0') and convert_uri_template(path) or path,
                            headers = headers,
                            ['form-data'] = form_data,
                            required_params = required_params,
                            optional_params = optional_params,
                            required_payload = required_payload,
                            expected_status = expected_status,
                            authentication = meth.securedBy and true or auth,
                            description = meth.description,
                        }
                    end
                end
            end
        end
    end  -- populate

    populate(doc as RAML.AltAPI, '', spore.authentication)
    return spore
end
RAML.convert = convert

function RAML.new_from_raml (api: string, opts?: Spore.Options): Spore.SPORE
    opts = opts or {}
    checktype('new_from_raml', 1, api, 'string')
    checktype('new_from_raml', 2, opts, 'table')
    local doc = load(slurp(api, Spore.debug)) as RAML.API
    return new_from_lua(convert(doc), opts, doc)
end

return RAML
--
-- Copyright (c) 2024-2025 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
