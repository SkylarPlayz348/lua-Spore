--
-- lua-Spore : <https://fperrad.frama.io/lua-Spore>
--

local interface Middleware
    interface Env
        interface Method
            method: string  -- enum GET PUT POST
            path: string
            optional_params: {string}
            required_params: {string}
            unattended_params: boolean
            headers: {string:string}
            ['form-data']: {string:string}
            payload: {string}  -- build payload from others params
            required_payload: boolean
            optional_payload: boolean
            expected_status: {integer}
            description: string
            authentication: boolean
            base_url: string
            formats: {string}
            documentation: string
            deprecated: boolean
        end

        interface Spore
            authentication: boolean
            caller: string
            debug: FILE
            errors: FILE
            form_data: {string:string}
            headers: {string:string}
            method: Method
            format: {string}
            params: {string:any}
            payload: string|{string:any}
            url_scheme: string  -- enum http https
            expected: {integer}
            early_validate: boolean
            body: string
        end

        spore: Spore
        sporex: {string:any}
        HTTP_USER_AGENT: string
        PATH_INFO: string
        QUERY_STRING: string
        REQUEST_METHOD: string
        REQUEST_URI: string
        SERVER_NAME: string
        SERVER_PORT: string
    end

    interface Request
        env: Env
        redirect: boolean
        method: string
        url: string
        headers: {string:string}
        sink: any
        source: any

        finalize: function(self: Request)
    end

    interface Response
        request: Request
        status: integer
        headers: {string:string}
        body: string|{string:any}
    end

    type CallRet = thread|Response|function(Response): Response

    call: function(args: Middleware, req: Request): CallRet
    early_validate: boolean
end

return Middleware

--
-- Copyright (c) 2010-2024 Francois Perrad
--
-- This library is licensed under the terms of the MIT/X11 license,
-- like Lua itself.
--
