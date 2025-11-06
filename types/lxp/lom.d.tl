
local record lom
   type Attr = {string}
   type AttrMap = {string:string}

   record Element
      {Element|string}
      tag: string
      attr: AttrMap
   end

   parse: function(string): Element, string, integer, integer, integer
end

return lom
