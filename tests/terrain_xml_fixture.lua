-- TerrainPersistence harness: fake the narrow GIANTS XML surface used by RE.

local files = {}
local function newXml(path)
    local values = {}
    local xml = {}
    function xml:setInt(k,v) values[k]=v end
    function xml:setFloat(k,v) values[k]=tonumber(string.format("%.6f",v)) end
    function xml:setString(k,v) values[k]=v end
    function xml:setBool(k,v) values[k]=v end
    function xml:getBool(k,d) local v=values[k]; if v==nil then return d end; return v end
    function xml:getInt(k,d) local v=values[k]; if v==nil then return d end; return v end
    function xml:getFloat(k,d) local v=values[k]; if v==nil then return d end; return v end
    function xml:getString(k,d) local v=values[k]; if v==nil then return d end; return v end
    function xml:iterate(prefix, fn)
        local indices = {}
        for key in pairs(values) do
            local n = key:match("^" .. prefix:gsub("%.", "%%.") .. "%((%d+)%)#")
            if n ~= nil then indices[tonumber(n)] = true end
        end
        local ordered = {}
        for n in pairs(indices) do ordered[#ordered+1]=n end
        table.sort(ordered)
        for _,n in ipairs(ordered) do fn(n, prefix .. "(" .. n .. ")") end
    end
    function xml:save() files[path]=values end
    function xml:delete() end
    xml._values=values
    return xml
end

XMLFile = {}
function XMLFile.create(_,path,root) return newXml(path) end
function XMLFile.load(_,path)
    if files[path]==nil then return nil end
    local xml=newXml(path)
    xml._values=files[path]
    function xml:getInt(k,d) local v=self._values[k]; if v==nil then return d end; return v end
    function xml:getFloat(k,d) local v=self._values[k]; if v==nil then return d end; return v end
    function xml:getString(k,d) local v=self._values[k]; if v==nil then return d end; return v end
    function xml:getBool(k,d) local v=self._values[k]; if v==nil then return d end; return v end
    function xml:iterate(prefix,fn)
        local indices={}
        for key in pairs(self._values) do
            local n=key:match("^"..prefix:gsub("%.","%%.").."%((%d+)%)#")
            if n~=nil then indices[tonumber(n)]=true end
        end
        local ordered={}; for n in pairs(indices) do ordered[#ordered+1]=n end; table.sort(ordered)
        for _,n in ipairs(ordered) do fn(n,prefix.."("..n..")") end
    end
    return xml
end
function fileExists(path) return files[path]~=nil end

return files
