-- Native feedback surface shared by Retail and ClassicFamily.
local _, ns = ...

local PTRFeedback = { addonName = "Blizzard_PTRFeedback" }

function PTRFeedback.GetFrames()
    return _G.PTR_IssueReporter, _G.PTRIssueReporterAlertFrame
end

function PTRFeedback.IsAvailable()
    local reporter, alert = PTRFeedback.GetFrames()
    return reporter ~= nil or alert ~= nil
        or (type(_G.IsPublicTestClient) == "function" and _G.IsPublicTestClient())
        or (type(_G.IsTestBuild) == "function" and _G.IsTestBuild())
        or (type(_G.IsBetaBuild) == "function" and _G.IsBetaBuild())
end

function PTRFeedback.CanHide(frame)
    local kind = type(frame)
    return (kind == "table" or kind == "userdata")
        and not (type(frame.IsForbidden) == "function" and frame:IsForbidden())
        and not (type(frame.IsProtected) == "function" and frame:IsProtected())
        and type(frame.IsShown) == "function"
        and type(frame.Show) == "function"
        and type(frame.Hide) == "function"
end

function PTRFeedback.GetStandaloneAlert(reporter)
    local survey = reporter.StandaloneSurvey
    return survey and survey.SurveyFrame
end

local function GetButton(entry)
    local kind = type(entry)
    if kind ~= "table" and kind ~= "userdata" then return nil end
    -- Older builds store a registration record; Mainline stores the button itself.
    return entry.Button or entry
end

function PTRFeedback.ForEachButton(reporter, callback, owner)
    local buttons = reporter.RegisteredUIPanelButtons
    if type(buttons) ~= "table" then return end
    for _, entry in pairs(buttons) do
        callback(owner, GetButton(entry))
    end
end

function PTRFeedback.GetPanelButton(reporter, event, panel)
    local buttons = reporter.RegisteredUIPanelButtons
    if type(buttons) == "table" and type(event) == "string" and buttons[event] then
        return GetButton(buttons[panel])
    end
end

function PTRFeedback.GetPanelEvents()
    local events = _G.EventRegistry
    return events and type(events.TriggerEvent) == "function" and events or nil
end

ns.ExtraToolsPTRFeedback = PTRFeedback
