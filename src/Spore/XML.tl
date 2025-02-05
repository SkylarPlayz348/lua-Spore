--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore/>
--
-- see https://metacpan.org/pod/XML::Simple
--
-- a XML document without mixed content could be represented by a simplified data structure
--

local ipairs = ipairs
local next = next
local pairs = pairs
local tostring = tostring
local gsub = string.gsub
local match = string.match
local rep = string.rep
local parse = require'lxp.lom'.parse
local _ENV = nil

local type lom = require'lxp.lom'

local record XML
    interface Options
        indent: string
        key_attr: {string:string}
    end

    type Simple = {string:table|string} -- {string:Simple|{string}|string}

    dump: function(t: Simple, options?: Options): string
    parse: function(doc: string, options?: Options): Simple, string
end

local function escape (val: any, attr?: boolean): string
    local str = tostring(val)
    str = gsub(str, '&', '&amp;')
    str = gsub(str, '<', '&lt;')
    str = gsub(str, '>', '&gt;')
    if attr then
        str = gsub(str, '"', '&quot;')
        str = gsub(str, "'", '&apos;')
    end
    return str
end

local function element (name: string, t: table|string, options: XML.Options, level: integer): string
    local indent = options.indent
    local r = ''
    if indent then
        r = r .. rep(indent, level)
    end
    r = r .. '<' .. name
    local h: {any:boolean} = {}
    if t is table then
        for i in ipairs(t as {string}) do
            h[i] = true
        end
        for k, v in pairs(t as XML.Simple) do
            if not h[k] and not v is table then
                r = r .. ' ' .. k .. '="' .. escape(v, true) .. '"'
            end
        end
    end
    r = r .. '>'
    if t is table then
        local first = true
        for k, v in pairs(t as XML.Simple) do
            if v is table then
                if indent and first then
                    r = r .. '\n'
                    first = false
                end
                local n = 0
                for _ in pairs(v) do
                    n = n + 1
                end
                if #v == n then
                    for i = 1, #v do
                        r = r .. element(k, v[i] as table|string, options, level+1)
                    end
                else
                    local key_attr = options.key_attr or {}
                    local key = key_attr[k]
                    if key then
                        for kk, vv in pairs(v as XML.Simple) do
                            if key then
                                (vv as table)[key] = kk
                            end
                            r = r .. element(k, vv, options, level+1)
                        end
                    else
                        r = r .. element(k, v, options, level+1)
                    end
                end
            elseif h[k] then
                r = r .. escape(v)
            end
        end
        if indent and not first then
            r = r .. rep(indent, level)
        end
    else
        r = r .. escape(t)
    end
    r = r .. '</' .. name .. '>'
    if indent then
        r = r .. '\n'
    end
    return r
end

function XML.dump (t: XML.Simple, options?:  XML.Options): string
    local k, v = next(t)
    return k and element(k, v, options or {}, 0) or ''
end

local function simplify (doc: lom.Element, options: XML.Options): XML.Simple
    local string_leaf = true
    local t = {}
    for k, v in pairs(doc.attr) do
        if k is string then
            t[k] = v
            string_leaf = false
        end
    end
    for i = 1, #doc do
        local v = doc[i]
        if v is string then
            if not match(v, '^%s+') then
                t[#t+1] = v
            end
        else
            local name = v.tag
            t[name] = t[name] or {}
            local tt = t[name]
            local key_attr = options.key_attr or {}
            local key = v.attr[key_attr[name]]
            if key then
                tt[key] = simplify(v, options)
            else
                tt[#tt+1] = simplify(v, options)
            end
            string_leaf = false
        end
    end
    if string_leaf and #t <= 1 then
        return t[1]
    else
        return t
    end
end

function XML.parse (doc: string, options?:  XML.Options): XML.Simple, string
    local r, msg = parse(doc)
    if r then
        return { [r.tag] = simplify(r, options or {}) }
    else
        return nil, msg
    end
end

return XML
--
-- Copyright (c) 2010-2025 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
