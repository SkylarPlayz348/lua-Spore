
local record dkjson
   decode: function(string): {string:any}, integer, string
   encode: function({string:any}): string
end

return dkjson
