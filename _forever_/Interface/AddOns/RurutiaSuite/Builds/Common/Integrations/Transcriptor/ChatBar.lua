local _, ns = ...
local Adapter = ns.ChatBarAdapter
if not Adapter then return end

function Adapter:GetTranscriptorState()
    local tr = _G.Transcriptor
    if type(tr) ~= "table" or type(tr.IsLogging) ~= "function" then return nil end
    local ok, active = pcall(tr.IsLogging, tr)
    if not ok then return nil end
    return active ~= nil and active ~= false and active ~= 0
end
