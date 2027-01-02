local addon = LFGEnhanced
local Readable = addon.Filters.Readable
local Proximity = {}
addon.ActivityProximity = Proximity

local RETRY_INTERVAL, YELLOW_ZONE_STEPS = 10, 3
local zoneNames, zoneLabels, targets, nativeEntrances = {}, {}, {}, {}
local zonesAt, nativeAt
local pendingZoneIDs

local function Call(fn, ...)
    if type(fn) == "function" then
        local ok, value = pcall(fn, ...)
        if ok then return Readable(value) end
    end
end

local function Number(value)
    value = Readable(value, "number")
    return value and value > 0 and value or nil
end

local function Normalize(value)
    value = Readable(value, "string")
    if value then
        value = value:gsub("’", "'"):gsub("‘", "'"):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " "):lower()
        value = value:gsub("^the ", "")
        return value ~= "" and value or nil
    end
end

local function Now()
    return Readable(Call(GetTime), "number") or 0
end

local function AddAlias(aliases, value)
    local key = Normalize(value)
    if key then aliases[key] = true end
end

local function AddZoneAlias(name, id)
    local key = Normalize(name)
    if not key then return false end
    local previous = zoneNames[key]
    if previous == nil or previous == id then zoneNames[key] = id else zoneNames[key] = false end
    return true
end

local function IndexZones()
    if pendingZoneIDs and #pendingZoneIDs == 0 then return end
    local now = Now()
    if zonesAt and now - zonesAt < RETRY_INTERVAL then return end
    local connections = addon.ZoneConnections
    if not connections then return end
    zonesAt = now
    if not pendingZoneIDs then
        pendingZoneIDs = connections:GetZoneIDs()
        for _, id in ipairs(pendingZoneIDs) do
            local name = connections:GetZoneName(id)
            AddZoneAlias(name, id)
            zoneLabels[id] = name
        end
    end

    -- Area names are stable once available. Retry only unresolved metadata,
    -- keeping the existing English aliases usable while the client loads it.
    local missing = {}
    for _, id in ipairs(pendingZoneIDs) do
        local areaID = connections:GetAreaID(id)
        local localized = C_Map and Call(C_Map.GetAreaInfo, areaID) or nil
        localized = Readable(localized or Call(GetAreaInfo, areaID), "string")
        if AddZoneAlias(localized, id) then
            zoneLabels[id] = localized
        else
            missing[#missing + 1] = id
        end
    end
    pendingZoneIDs = missing
end

-- Native map IDs are used only to discover entrance names. Known zones resolve
-- to private graph keys by name, even when map IDs or parent metadata differ.
local function IndexNativeEntrances()
    local now = Now()
    if nativeAt and now - nativeAt < RETRY_INTERVAL then return end
    nativeAt, nativeEntrances = now, {}
    if not C_Map or not C_EncounterJournal then return end
    local roots, seen = {}, {}
    local id = Number(Call(C_Map.GetFallbackWorldMapID))
    for _ = 1, 32 do
        if not id or roots[id] then break end
        roots[id] = true
        local info = Readable(Call(C_Map.GetMapInfo, id), "table")
        id = info and Number(info.parentMapID)
    end
    for _, candidate in ipairs({ 1414, 1415, 947 }) do
        if Readable(Call(C_Map.GetMapInfo, candidate), "table") then roots[candidate] = true end
    end
    local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
    for rootID in pairs(roots) do
        local children = Readable(Call(C_Map.GetMapChildrenInfo, rootID, zoneType, true), "table")
        for _, child in ipairs(children or {}) do
            child = Readable(child, "table")
            local mapID = child and Number(child.mapID)
            if mapID and not seen[mapID] then
                seen[mapID] = true
                local info = Readable(Call(C_Map.GetMapInfo, mapID), "table") or child
                local zoneID = zoneNames[Normalize(info.name) or ""]
                if zoneID and Readable(info.mapType, "number") == zoneType then
                    local entries = Readable(Call(C_EncounterJournal.GetDungeonEntrancesForMap, mapID), "table")
                    for _, entry in ipairs(entries or {}) do
                        entry = Readable(entry, "table")
                        local journalID = entry and Number(entry.journalInstanceID)
                        if journalID then
                            local target = nativeEntrances[journalID] or { zones = {}, aliases = {} }
                            nativeEntrances[journalID] = target
                            target.zones[zoneID] = true
                            AddAlias(target.aliases, entry.name)
                        end
                    end
                end
            end
        end
    end
end

local function NamedTarget(name, label)
    local registry = addon.DungeonLocations
    local record = registry and registry:GetByName(name)
    if not record then return nil end
    local target = { activityName = label or name or record.name, instanceID = record.mapID, aliases = {}, zones = {} }
    for _, alias in ipairs(record.aliases) do AddAlias(target.aliases, alias) end
    for _, zoneID in ipairs(record.zones) do target.zones[zoneID] = true end
    return target
end

local function ResolveTarget(activityID, fallbackName)
    local cached = targets[activityID]
    if cached and Now() - cached.checkedAt < RETRY_INTERVAL then return cached.target end
    local info = C_LFGList and Readable(Call(C_LFGList.GetActivityInfoTable, activityID), "table")
    if not info then return NamedTarget(fallbackName) end
    local category = Readable(info.categoryID, "number")
    -- Forever uses 114 for raids; 3 is retained for older clients.
    if category and category ~= 2 and category ~= 3 and category ~= 114 then return nil end
    local fullName, shortName = Readable(info.fullName, "string"), Readable(info.shortName, "string")
    local label = Normalize(fullName) and fullName or Normalize(shortName) and shortName or fallbackName
    local target = NamedTarget(fullName, label) or NamedTarget(shortName, label)
    if not target and not Normalize(fullName) and not Normalize(shortName) then
        target = NamedTarget(fallbackName, label)
    end
    local mapID = Number(info.mapID)
    local instanceName = mapID and Readable(Call(GetRealZoneText, mapID), "string")
    target = target or NamedTarget(instanceName, label)
    if not target and (category == 2 or category == 3 or category == 114) and Normalize(label) then
        target = { activityName = label, aliases = {}, zones = {} }
        AddAlias(target.aliases, fullName)
        AddAlias(target.aliases, shortName)
        AddAlias(target.aliases, instanceName)
        local journalID = mapID and C_EncounterJournal
            and Number(Call(C_EncounterJournal.GetInstanceForGameMap, mapID))
        if journalID then
            IndexNativeEntrances()
            local entrance = nativeEntrances[journalID]
            if entrance then
                for zoneID in pairs(entrance.zones) do target.zones[zoneID] = true end
                for alias in pairs(entrance.aliases) do target.aliases[alias] = true end
            end
        end
    end
    if target then
        targets[activityID] = { target = target, checkedAt = Now() }
    end
    return target
end

local function Result(status, target, description, steps, maxSteps)
    local labels = {
        otherContinent = "Different continent", unknown = "Zone distance unknown",
    }
    local label = steps and addon.Locale.Format(steps == 1 and "%d zone away" or "%d zones away", steps) or addon.Locale.Text(labels[status])
    if steps == 0 then label = addon.Locale.Text("In same zone as dungeon") end
    if maxSteps and maxSteps ~= steps then label = addon.Locale.Format("%d–%d zones away", steps, maxSteps) end
    return { status = status, label = label, activityName = target and target.activityName,
        description = description, zoneSteps = steps, maxZoneSteps = maxSteps }
end

local function Unknown(reason, target)
    return Result("unknown", target, addon.Locale.Text(reason))
end

local function Compare(sourceZones, target)
    local connections = addon.ZoneConnections
    local best, sameContinent, otherContinent, unknownContinent
    for zoneID in pairs(sourceZones) do
        for entranceID in pairs(target.zones) do
            if entranceID == zoneID then
                return Result("near", target, addon.Locale.Text("The reported location is in this activity's entrance zone."), 0)
            end
            local sourceContinent = connections:GetContinentID(zoneID)
            local entranceContinent = connections:GetContinentID(entranceID)
            if sourceContinent == nil or entranceContinent == nil then
                unknownContinent = true
            elseif sourceContinent == entranceContinent then
                sameContinent = true
                local steps = connections:Distance(zoneID, entranceID)
                if steps then best = math.min(best or steps, steps) end
            else
                otherContinent = true
            end
        end
    end
    if best then
        return Result(best <= YELLOW_ZONE_STEPS and "nearby" or "far", target,
            addon.Locale.Format(best == 1 and "The shortest mapped zone path crosses %d border to reach the entrance zone."
                or "The shortest mapped zone path crosses %d borders to reach the entrance zone.", best), best)
    elseif sameContinent then
        return Unknown("These locations are on the same continent, but their zone distance could not be determined.", target)
    elseif otherContinent and not unknownContinent then
        return Result("otherContinent", target, addon.Locale.Text("The reported location and activity entrance are on different continents."))
    end
end

function Proximity:Get(areaName, activityIDs, activityNames, verifiedZoneID)
    local area = Normalize(areaName)
    if not area then return Unknown("No location was returned by the last check.") end
    IndexZones()
    local zoneID = zoneNames[area]
    local sourceZones, sourceInstanceID, parentZoneName, sharedLocation, needsZoneConfirmation
    if zoneID == nil then
        zoneID = addon.SubzoneLocations and addon.SubzoneLocations:Get(areaName)
        if zoneID == false and addon.SubzoneLocations.GetZoneIDs then
            local ids = addon.SubzoneLocations:GetZoneIDs(areaName)
            if ids and #ids > 0 then
                sourceZones, sharedLocation, zoneID = {}, true, nil
                for _, id in ipairs(ids) do sourceZones[id] = true end
                needsZoneConfirmation = #ids == 2 and sourceZones[1416] and sourceZones[1421]
                local verified = Number(verifiedZoneID)
                if verified and sourceZones[verified] then
                    zoneID, sourceZones, sharedLocation = verified, nil, nil
                end
            end
        end
        if type(zoneID) == "number" then parentZoneName = zoneLabels[zoneID] end
        local instanceName = addon.InstanceLocations and addon.InstanceLocations:Get(areaName)
        if instanceName == false then zoneID = false end
        local instance = addon.DungeonLocations and addon.DungeonLocations:GetByName(instanceName or areaName)
        if instance and sharedLocation then zoneID = false end
        if instance and zoneID ~= false then
            local entrances = {}
            for _, id in ipairs(instance.zones) do entrances[id] = true end
            if zoneID and not entrances[zoneID] then
                zoneID = false
            else
                sourceZones, sourceInstanceID = entrances, instance.mapID
                parentZoneName = parentZoneName or instance.name
            end
        end
    end
    if zoneID == false then return Unknown("The reported zone name matches more than one mapped zone.") end
    if zoneID then sourceZones = { [zoneID] = true } end
    local function Finish(result)
        result.parentZoneName = parentZoneName
        return result
    end
    activityIDs, activityNames = Readable(activityIDs, "table"), Readable(activityNames, "table")
    local candidates, missingActivity = {}, false
    if activityIDs and #activityIDs > 0 then
        for index, value in ipairs(activityIDs) do
            local id = Number(value)
            local fallback = activityNames and #activityNames == #activityIDs and activityNames[index] or nil
            local target = id and ResolveTarget(id, Readable(fallback, "string"))
            if target then candidates[#candidates + 1] = target else missingActivity = true end
        end
    else
        for _, name in ipairs(activityNames or {}) do
            local target = NamedTarget(Readable(name, "string"))
            if target then candidates[#candidates + 1] = target else missingActivity = true end
        end
    end
    if #candidates == 0 then return Finish(Unknown("No mapped dungeon could be identified for this listing.")) end
    local function FromSource(zones)
        local best, unresolved = nil, missingActivity
        for _, target in ipairs(candidates) do
            if (not sharedLocation and target.aliases[area]) or (sourceInstanceID and sourceInstanceID == target.instanceID) then
                local result = Result("near", target, addon.Locale.Text("The reported location matches this dungeon or raid."), 0)
                result.atDungeon = true
                result.label = addon.Locale.Text("In dungeon or at entrance")
                return result
            end
            local candidate = zones and Compare(zones, target)
            if not candidate or candidate.status == "unknown" then
                unresolved = true
            elseif candidate.status == "near" then
                return candidate
            elseif not best or (candidate.zoneSteps or math.huge) < (best.zoneSteps or math.huge) then
                best = candidate
            end
        end
        if not zones then return Unknown("The reported location is not in the mapped zone connections.") end
        if unresolved then
            if best and best.status == "nearby" then
                best.partial = true
                best.description = best.description .. addon.Locale.Text(" Other listed activities could not be compared.")
                return best
            end
            return Unknown("Some activity entrances could not be mapped, so the overall proximity is unknown.")
        end
        return best or Unknown("The activity's entrance zone is not mapped.")
    end
    if sharedLocation then
        local minimum, maximum, different, example, partial
        for id in pairs(sourceZones) do
            local result = FromSource({ [id] = true })
            if result.status == "unknown" then return Finish(result) end
            partial = partial or result.partial
            if result.status == "otherContinent" then
                different = result
            else
                minimum = math.min(minimum or result.zoneSteps, result.zoneSteps)
                maximum = math.max(maximum or result.zoneSteps, result.zoneSteps)
                example = result
            end
        end
        if different and minimum then
            return Finish(Unknown("The shared location name can refer to different continents."))
        elseif different then
            return Finish(different)
        end
        if needsZoneConfirmation and minimum ~= maximum then
            local result = Unknown("A map-filtered location check is needed to identify which part of Lordamere Lake was reported.")
            result.label = addon.Locale.Text("Zone not confirmed")
            return Finish(result)
        end
        local status = maximum == 0 and "near" or maximum <= YELLOW_ZONE_STEPS and "nearby"
            or minimum > YELLOW_ZONE_STEPS and "far" or "unknown"
        local result = Result(status, example, addon.Locale.Text("The reported name is shared by more than one zone; the distance covers all mapped locations."),
            minimum, maximum ~= minimum and maximum or nil)
        result.partial = partial
        return Finish(result)
    end
    return Finish(FromSource(sourceZones))
end

