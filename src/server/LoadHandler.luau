local LoadHandler = {}

local loaded = {}

function LoadHandler:Load(instance, mechanic)
    if loaded[instance] then
        return
    end

    loaded[instance] = mechanic.new(instance)
end

function LoadHandler:Unload(instance)
    local controller = loaded[instance]

    if not controller then
        return 
    end

    controller:Destroy()
    loaded[instance] = nil
end

function LoadHandler:IsLoaded(instance)
    return loaded[instance] ~= nil
end

return LoadHandler