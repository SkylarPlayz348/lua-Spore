
local record digest
   record Digest
      update: function(self: Digest, ...: string): Digest
      final: function(self: Digest, ...: string): string
   end

   enum Algo
      "md5"
      "sha1"
      "sha256"
   end

   interpose: function(name: string, fct: function): function
   new: function(algo: Algo): Digest
end

return digest
