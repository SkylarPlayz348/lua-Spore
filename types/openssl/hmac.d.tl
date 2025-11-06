
local record hmac
   record HMAC
      update: function(self: HMAC, ...: string): HMAC
      final: function(self: HMAC, ...: string): string
   end

   enum Algo
      "md5"
      "sha1"
      "sha256"
   end

   interpose: function(name: string, fct: function): function
   new: function(key: string, algo: Algo): HMAC
end

return hmac
