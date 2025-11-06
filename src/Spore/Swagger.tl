
--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore>
--

local decode = require'dkjson'.decode
local assert = assert
local pairs = pairs
local tonumber = tonumber
local char = string.char
local find = string.find
local match = string.match
local gmatch = string.gmatch
local gsub = string.gsub
local sub = string.sub
local upper = string.upper
local Spore = require'Spore'
local checktype = require'Spore'.checktype
local new_from_lua = require'Spore'.new_from_lua
local slurp = require'Spore.Protocols'.slurp

local record Swagger
    interface API
    end

    record API2 is API
        record Info
            title: string               -- required
            description: string
            -- termsOfService: string
            -- contact
            -- license
            version: string             -- required
        end

        enum PathKey
            'get'
            'put'
            'post'
            'delete'
            'options'
            'head'
            'patch'
            'parameters'
        end

        enum Location
            'query'
            'header'
            'path'
            'formData'
            'body'
        end

        record Parameter
            name: string                -- required
            ['in']: Location            -- required
            -- description: string
            required: boolean           -- required
        end

        record Response
            description: string         -- required
            -- schema
            -- headers
            -- examples
        end

        type Security = {string:{string}}

        record Operation
            tags: {string}
            summary: string
            description: string
            -- externalDocs
            operationId: string
            -- consumes: {string}
            -- produces: {string}
            parameters: {Parameter}
            responses: {string:Response}        -- required
            schemes: {string}
            deprecated: boolean
            security: Security
        end

        type Path = {PathKey:table}     -- {PathKey:Operation|{Parameter}}

        record Tag
            name: string                -- required
            description: string
            -- externalDocs
        end

        swagger: string                 -- required, must be '2.0'
        info:Info                       -- required
        host: string
        basePath: string
        schemes: {string}
        -- consumes: {string}
        -- produces: {string}
        paths: {string:Path}            -- required
        -- definitions
        -- parameters
        -- responses
        -- securityDefinitions
        security: Security
        tags: {Tag}
        -- externalDocs
    end

    record API3 is API
        record Info
            title: string               -- required
            -- summary: string
            description: string
            -- termsOfService: string
            -- contact
            -- license
            version: string             -- required
        end

        enum PathKey
            'get'
            'put'
            'post'
            'delete'
            'options'
            'head'
            'patch'
            'trace'
            'servers'
            'parameters'
        end

        record Server
            url: string                 -- required
            -- description: string
            -- variables
        end

        enum Location
            'query'
            'header'
            'path'
            'cookie'
        end

        record Parameter
            name: string                -- required
            ['in']: Location            -- required
            -- description: string
            required: boolean           -- required
            -- deprecated: boolean
            -- allowEmptyValue: boolean
        end

        record Schema
            properties: {string:string}
        end

        record MediaType
            schema: Schema
            -- example
            -- examples
            -- encoding
        end

        record RequestBody
            -- description: string
            content: {string:MediaType} -- required
            required: boolean
        end

        record Response
            description: string         -- required
            -- headers
            -- content
            -- links
        end

        record Reference
            ['$ref']: string            -- required
            -- summary: string
            -- description: string
        end

        type Security = {string:{string}}

        record Operation
            tags: {string}
            summary: string
            description: string
            -- externalDocs
            operationId: string
            parameters: {Parameter}
            requestBody: RequestBody
            responses: {string:Response}
            -- callbacks
            deprecated: boolean
            security: Security
            -- servers: {Server}
        end

        type Path = {PathKey:table}     -- {PathKey:Operation|{Parameter}|{Server}}

        record Tag
            name: string                -- required
            description: string
            -- externalDocs
        end

        openapi: string                 -- required
        info:Info                       -- required
        -- jsonSchemaDialect: string
        servers: {Server}
        paths: {string:Path}
        -- webhooks
        -- components
        security: Security
        tags: {Tag}
        -- externalDocs
    end

    spore: string

    convert: function(doc: API, tag?: string): Spore.API
    new_from_swagger: function(api: string, opts?: Spore.Options, tag?: string): Spore.SPORE
end

Swagger.spore = '1.1'

local function convert_uri_template (uri: string): string
    -- see RFC 6570
    return (gsub(uri, '{([%w_]+)}', ':%1'))
end

local ops: {Swagger.API3.PathKey:boolean} = {
    get = true,
    put = true,
    post = true,
    delete = true,
    options = true,
    head = true,
    patch = true,
    trace = true,
}

local function convert2 (doc: Swagger.API2, tag?: string): Spore.API
    local spore: Spore.API = {
        name = doc.info.title,
        description = doc.info.description,
        version = doc.info.version,
        methods = {},
        authentication = doc.security and true or nil,
    }
    if tag and doc.tags then
        for i = 1, #doc.tags do
            local item = doc.tags[i]
            if item.name == tag then
                spore.description = item.description or spore.description
                break
            end
        end
    end
    if doc.host and doc.basePath and doc.schemes and doc.schemes[1] then
        spore.base_url = doc.schemes[1] .. '://' .. doc.host .. doc.basePath
    end

    local function populate (paths: {string:Swagger.API2.Path})
        for path, methods in pairs(paths) do
            for op, meth in pairs(methods) do
                if ops[op as Swagger.API3.PathKey] then
                    local found: boolean
                    if tag and (meth as Swagger.API2.Operation).tags then
                        for i = 1, #(meth as Swagger.API2.Operation).tags do
                            if tag == (meth as Swagger.API2.Operation).tags[i] then
                                found = true
                                break
                            end
                        end
                    end
                    if found or not tag then
                        local required_payload, optional_payload: boolean, boolean
                        local required_params, optional_params: {string}, {string}
                        local headers, form_data: {string:string}, {string:string}

                        local function aggregate_param (param: Swagger.API2.Parameter)
                            if param['in'] == 'body' then
                                if param.required then
                                    required_payload = true
                                else
                                    optional_payload = true
                                end
                            else
                                local name = assert(param.name)
                                if param.required then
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
                                if     param['in'] == 'header' then
                                    if not headers then
                                        headers = {}
                                    end
                                    headers[name] = ':' .. name
                                elseif param['in'] == 'formData' then
                                    if not form_data then
                                        form_data = {}
                                    end
                                    form_data[name] = ':' .. name
                                end
                            end
                        end  -- aggregate_param

                        if methods.parameters then
                            for i = 1, #(methods.parameters as {Swagger.API2.Parameter}) do
                                aggregate_param((methods.parameters as {Swagger.API2.Parameter})[i])
                            end
                        end
                        if meth.parameters then
                            for i = 1, #(meth.parameters as {Swagger.API2.Parameter}) do
                                aggregate_param((meth.parameters as {Swagger.API2.Parameter})[i])
                            end
                        end

                        local expected_status: {integer}
                        if not (meth as Swagger.API2.Operation).responses.default then
                            expected_status = {}
                            for status in pairs((meth as Swagger.API2.Operation).responses) do
                                expected_status[#expected_status+1] = tonumber(status) as integer
                            end
                        end

                        spore.methods[(meth as Swagger.API2.Operation).operationId] = {
                            method = upper(op),
                            path = (Swagger.spore == '1.0') and convert_uri_template(path) or path,
                            headers = headers,
                            ['form-data'] = form_data,
                            required_params = required_params,
                            optional_params = optional_params,
                            required_payload = required_payload,
                            optional_payload = optional_payload,
                            expected_status = expected_status,
                            deprecated = (meth as Swagger.API2.Operation).deprecated,
                            authentication = (meth as Swagger.API2.Operation).security and true or nil,
                            description = (meth as Swagger.API2.Operation).summary or (meth as Swagger.API2.Operation).description,
                        }
                    end
                end
            end
        end
    end  -- populate

    populate(doc.paths)
    return spore
end

local function split_ref (s: string): string, string
    local pos = find(s, '#', 1, true)
    if pos then
        if pos == 1 then
            return nil, sub(s, 2)
        else
            return sub(s, 1, pos - 1), sub(s, pos + 1)
        end
    else
        return s, ''
    end
end

local function get_rfc6901 (doc: {string:any}, ptr: string): {string:any}, string
    if ptr ~= '' then
        if not match(ptr, '^/') then  -- must start with /'
            return nil, 'invalid pointer'
        end
        if match(ptr, '~[^01]') then
            return nil, 'invalid escape'
        end
        for tok in gmatch(ptr, '/([^/]*)') do
            tok = gsub(tok, '~1', '/')
            tok = gsub(tok, '~0', '~')
            if (tok == '0' or match(tok, '^[1-9][0-9]*$') as boolean) and not doc[tok] then
                tok = 1 + tonumber(tok) as integer
            end
            if tok == '-' and #(doc as {{string:any}}) > 0 then
                doc = (doc as {{string:any}})[#(doc as {{string:any}})]
            else
                doc = doc[tok] as {string:any}
            end
            if doc == nil then
                return nil, 'not found'
            end
        end
    end
    return doc
end

local function convert3 (doc: Swagger.API3, tag?: string): Spore.API
    local spore: Spore.API = {
        name = doc.info.title,
        description = doc.info.description,
        version = doc.info.version,
        methods = {},
        authentication = doc.security and true or nil,
    }
    if tag and doc.tags then
        for i = 1, #doc.tags do
            local item = doc.tags[i]
            if item.name == tag then
                spore.description = item.description or spore.description
                break
            end
        end
    end
    if doc.servers and doc.servers[1] then
        spore.base_url = doc.servers[1].url
    end

    local function populate (paths: {string:Swagger.API3.Path})
        local function deref (obj: Swagger.API3.Reference): Swagger.API3.Reference
            local ref = obj['$ref']
            if ref then
                local path, fragment = split_ref(ref)
                assert(not path, 'external ref: ' .. ref)
                local jptr = gsub(fragment, '%%(%x%x)', function (n: string): string
                                                            return char(tonumber(n, 16))
                                                        end)
                obj = assert(get_rfc6901(doc, jptr)) as Swagger.API3.Reference
            end
            return obj
        end  -- deref

        for path, methods in pairs(paths) do
            for op, meth in pairs(methods) do
                if ops[op] then
                    local found: boolean
                    if tag and (meth as Swagger.API3.Operation).tags then
                        for i = 1, #(meth as Swagger.API3.Operation).tags do
                            if tag == (meth as Swagger.API3.Operation).tags[i] then
                                found = true
                                break
                            end
                        end
                    end
                    if found or not tag then
                        local required_params, optional_params: {string}, {string}
                        local headers: {string:string}

                        local function aggregate_param (param: Swagger.API3.Parameter)
                            param = deref(param as Swagger.API3.Reference) as Swagger.API3.Parameter
                            local name = assert(param.name)
                            if param.required then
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
                            if param['in'] == 'header' then
                                if not headers then
                                    headers = {}
                                end
                                headers[name] = ':' .. name
                            end
                        end  -- aggregate_param

                        if methods.parameters then
                            for i = 1, #(methods.parameters as {Swagger.API3.Parameter}) do
                                aggregate_param((methods.parameters as {Swagger.API3.Parameter})[i])
                            end
                        end
                        if meth.parameters then
                            for i = 1, #(meth.parameters as {Swagger.API3.Parameter}) do
                                aggregate_param((meth.parameters as {Swagger.API3.Parameter})[i])
                            end
                        end

                        local required_payload, optional_payload: boolean, boolean
                        local form_data: {string:string}
                        local request_body = (meth as Swagger.API3.Operation).requestBody
                        if request_body then
                            request_body = deref(request_body as Swagger.API3.Reference) as Swagger.API3.RequestBody
                            local form = request_body.content['multipart/form-data']
                            if form then
                                form_data = {}
                                for name in pairs(form.schema.properties) do
                                    form_data[name] = ':' .. name
                                end
                            else
                                if request_body.required then
                                    required_payload = true
                                else
                                    optional_payload = true
                                end
                            end
                        end

                        local expected_status: {integer}
                        if not (meth as Swagger.API3.Operation).responses.default then
                            expected_status = {}
                           for status in pairs((meth as Swagger.API3.Operation).responses) do
                                expected_status[#expected_status+1] = tonumber(status) as integer
                            end
                        end

                        spore.methods[(meth as Swagger.API3.Operation).operationId] = {
                            method = upper(op),
                            path = (Swagger.spore == '1.0') and convert_uri_template(path) or path,
                            headers = headers,
                            ['form-data'] = form_data,
                            required_params = required_params,
                            optional_params = optional_params,
                            required_payload = required_payload,
                            optional_payload = optional_payload,
                            expected_status = expected_status,
                            deprecated = (meth as Swagger.API3.Operation).deprecated,
                            authentication = (meth as Swagger.API3.Operation).security and true or nil,
                            description = (meth as Swagger.API3.Operation).summary or (meth as Swagger.API3.Operation).description,
                        }
                    end
                end
            end
        end
    end  -- populate

    populate(doc.paths)
    return spore
end

local function convert (doc: Swagger.API, tag?: string): Spore.API
    if (doc as Swagger.API2).swagger then
        return convert2(doc as Swagger.API2, tag)
    else
        return convert3(doc as Swagger.API3, tag)
    end
end
Swagger.convert = convert

function Swagger.new_from_swagger (api: string, opts?: Spore.Options, tag?: string): Spore.SPORE
    opts = opts or {}
    checktype('new_from_swagger', 1, api, 'string')
    checktype('new_from_swagger', 2, opts, 'table')
    checktype('new_from_swagger', 3, tag or '', 'string')
    local doc, _, msg = decode(slurp(api, Spore.debug)) as (Swagger.API, any, string)
    assert(doc, msg)
    return new_from_lua(convert(doc, tag), opts, doc)
end

return Swagger
--
-- Copyright (c) 2016-2025 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
