
local record yaml
   load: function(string): {string:any}
   dump: function({{string:any}}): string
end

return yaml
