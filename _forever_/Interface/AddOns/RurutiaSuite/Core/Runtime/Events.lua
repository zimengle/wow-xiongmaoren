local _, ns = ...

local Runtime = ns and ns.Runtime
if type(Runtime) ~= "table" or type(Runtime._ModulePrototype) ~= "table" then
    error("RurutiaSuite Runtime.lua must load before Events.lua", 2)
end

local Module = Runtime._ModulePrototype

Runtime:RegisterResourceKind("events", function(_, module, event, record)
    if record.frame and type(record.frame.UnregisterEvent) == "function" then
        record.frame:UnregisterEvent(event)
    end
    if next(module._resources.events) == nil and record.frame and type(record.frame.SetScript) == "function" then
        record.frame:SetScript("OnEvent", nil)
        module._eventFrameActive = false
    end
end)

local function ensureEventFrame(module)
    local frame = module._eventFrame
    if frame == nil then
        frame = module._runtime._environment.CreateFrame("Frame")
        if (type(frame) ~= "table" and type(frame) ~= "userdata") or type(frame.SetScript) ~= "function" then
            error("CreateFrame did not return a Frame-like table", 3)
        end
        module._eventFrame = frame
    end

    if not module._eventFrameActive then
        frame:SetScript("OnEvent", function(_, event, ...)
            if module._state ~= "enabled" then
                return
            end

            local record = module._resources.events[event]
            if record ~= nil then
                module._runtime:_CallModule(module, record.phase, record.callback, event, ...)
            end
        end)
        module._eventFrameActive = true
    end
    return frame
end

local function register(module, event, callback, unit, apiName)
    if type(event) ~= "string" or event == "" then
        error(apiName .. " expects a non-empty event name", 3)
    end
    if type(callback) ~= "function" then
        error(apiName .. " expects a callback", 3)
    end

    module._runtime:_AssertModuleCanOwnResources(module)
    local existing = module._resources.events[event]
    if existing then
        if existing.unit ~= unit then
            error("Unregister " .. event .. " before changing its unit filter", 3)
        end
        existing.callback = callback
        return event
    end

    local frame = ensureEventFrame(module)
    local record = {
        frame = frame,
        callback = callback,
        unit = unit,
        phase = "Event:" .. event,
    }
    module._runtime:_TrackResource(module, "events", event, record)

    local ok, result
    if unit then
        ok, result = pcall(frame.RegisterUnitEvent, frame, event, unit)
    else
        ok, result = pcall(frame.RegisterEvent, frame, event)
    end
    if not ok or result == false then
        module._runtime:_ReleaseResource(module, "events", event)
        error("Unable to register event " .. event .. ": " .. tostring(result), 3)
    end

    return event
end

function Module:RegisterEvent(event, callback)
    local registered = register(self, event, callback, nil, "Module:RegisterEvent")
    return registered
end

function Module:RegisterUnitEvent(event, callback, unit)
    if type(unit) ~= "string" or unit == "" then
        error("Module:RegisterUnitEvent expects a unit token", 2)
    end
    local registered = register(self, event, callback, unit, "Module:RegisterUnitEvent")
    return registered
end

function Module:UnregisterEvent(event)
    return self._runtime:_ReleaseResource(self, "events", event)
end

function Module:UnregisterAllEvents()
    self._runtime:_ReleaseResourceKind(self, "events")
end
