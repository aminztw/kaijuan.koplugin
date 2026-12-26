-- 輕量 TTL 記憶體快取
local Cache = {}
Cache.__index = Cache

function Cache.new(ttl_seconds, max_entries)
    return setmetatable({
        ttl = ttl_seconds or 300,
        max_entries = max_entries or 100,
        items = {},
        order = {},
    }, Cache)
end

function Cache:get(key)
    local entry = self.items[key]
    if not entry then
        return nil
    end
    if self.ttl > 0 and (os.time() - entry.at) >= self.ttl then
        self.items[key] = nil
        return nil
    end
    return entry.value
end

function Cache:set(key, value)
    if not self.items[key] then
        table.insert(self.order, key)
    end
    self.items[key] = { value = value, at = os.time() }
    while #self.order > self.max_entries do
        local oldest = table.remove(self.order, 1)
        if oldest ~= nil then
            self.items[oldest] = nil
        end
    end
end

function Cache:clear()
    self.items = {}
    self.order = {}
end

return Cache
