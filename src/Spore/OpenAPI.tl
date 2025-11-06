
--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore>
--

local load = require'lyaml'.load
local Spore = require'Spore'
local checktype = require'Spore'.checktype
local new_from_lua = require'Spore'.new_from_lua
local slurp = require'Spore.Protocols'.slurp
local convert = require'Spore.Swagger'.convert

local type Swagger = require'Spore.Swagger'

local record OpenAPI
    convert: function(doc: Swagger.API, tag?: string): Spore.API
    new_from_swagger: function(api: string, opts?: Spore.Options, tag?: string): Spore.SPORE
end

OpenAPI.convert = convert

function OpenAPI.new_from_openapi (api: string, opts?: Spore.Options, tag?: string): Spore.SPORE
    opts = opts or {}
    checktype('new_from_openapi', 1, api, 'string')
    checktype('new_from_openapi', 2, opts, 'table')
    checktype('new_from_openapi', 3, tag or '', 'string')
    local doc = load(slurp(api, Spore.debug)) as Swagger.API
    return new_from_lua(convert(doc, tag), opts, doc)
end

return OpenAPI
--
-- Copyright (c) 2024-2025 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
