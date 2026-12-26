local addon = LFGEnhanced
local Layout = {}
addon.InviteLayout = Layout

local MARGIN, GAP = 8, 8
local SCALES = { 1, 0.95, 0.90, 0.85, 0.80 }

local function Finite(value)
    return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- All coordinates are in UIParent units, with the origin at its top-left.
-- This module only calculates positions; it never moves or hides game frames.
function Layout.Find(screenWidth, screenHeight, width, height, rects, minScale)
    if not Finite(screenWidth) or not Finite(screenHeight) or not Finite(width) or not Finite(height)
        or screenWidth <= 0 or screenHeight <= 0 or width <= 0 or height <= 0 then
        return nil
    end
    minScale = Finite(minScale) and math.max(0.8, math.min(1, minScale)) or 1
    local obstacles = {}
    for _, rect in ipairs(rects or {}) do
        local left, top = rect.left or rect[1], rect.top or rect[2]
        local right, bottom = rect.right or rect[3], rect.bottom or rect[4]
        -- Unknown occupied bounds must not silently become free space.
        if not Finite(left) or not Finite(top) or not Finite(right) or not Finite(bottom)
            or right < left or bottom < top then
            return nil
        end
        if right > left and bottom > top then
            obstacles[#obstacles + 1] = { left = left, top = top, right = right, bottom = bottom }
        end
    end

    for _, scale in ipairs(SCALES) do
        if scale >= minScale then
            local w, h = width * scale, height * scale
            local maxX, maxY = screenWidth - MARGIN - w, screenHeight - MARGIN - h
            if maxX >= MARGIN and maxY >= MARGIN then
                local function Fits(x, y)
                    if x < MARGIN or x > maxX or y < MARGIN or y > maxY then return false end
                    for _, rect in ipairs(obstacles) do
                        if x < rect.right + GAP and x + w + GAP > rect.left
                            and y < rect.bottom + GAP and y + h + GAP > rect.top then
                            return false
                        end
                    end
                    return true
                end
                local function Candidate(x, y)
                    -- Preserve edge alignment when the dock extends below the screen.
                    x, y = math.max(MARGIN, math.min(maxX, x)), math.max(MARGIN, math.min(maxY, y))
                    if Fits(x, y) then return x, y, scale end
                end
                local main = obstacles[1]
                if not main then
                    return (screenWidth - w) / 2, math.min(100, maxY), scale
                end

                local left, top, right, bottom = main.left, main.top, main.right, main.bottom
                for index = 2, #obstacles do
                    local rect = obstacles[index]
                    left, top = math.min(left, rect.left), math.min(top, rect.top)
                    right, bottom = math.max(right, rect.right), math.max(bottom, rect.bottom)
                end
                -- Prefer the familiar side-panel area, including a third column when
                -- the conversation is already using the first side column.
                local direct = {
                    { main.right + GAP, main.top }, { right + GAP, main.top },
                    { main.left - GAP - w, main.top }, { left - GAP - w, main.top },
                    { main.left, main.bottom + GAP }, { main.left, bottom + GAP },
                    { main.left, main.top - GAP - h }, { main.left, top - GAP - h },
                }
                for _, point in ipairs(direct) do
                    local x, y, foundScale = Candidate(point[1], point[2])
                    if x then return x, y, foundScale end
                end

                -- A small edge grid finds gaps around an inbox or offset drawer.
                -- Each possible free rectangle has a boundary at the screen or an
                -- occupied edge, so this also handles mixed left/right layouts.
                local xs, ys = { MARGIN, maxX }, { MARGIN, maxY }
                for _, rect in ipairs(obstacles) do
                    xs[#xs + 1], xs[#xs + 2] = rect.left - GAP - w, rect.right + GAP
                    xs[#xs + 1], xs[#xs + 2] = rect.left, rect.right - w
                    ys[#ys + 1], ys[#ys + 2] = rect.top - GAP - h, rect.bottom + GAP
                    ys[#ys + 1], ys[#ys + 2] = rect.top, rect.bottom - h
                end
                local bestX, bestY, bestScore
                local targetX, targetY = main.right + GAP, main.top
                for _, rawX in ipairs(xs) do
                    local x = math.max(MARGIN, math.min(maxX, rawX))
                    for _, rawY in ipairs(ys) do
                        local y = math.max(MARGIN, math.min(maxY, rawY))
                        if Fits(x, y) then
                            local score = (x - targetX) ^ 2 + (y - targetY) ^ 2
                            if not bestScore or score < bestScore
                                or (score == bestScore and (y < bestY or (y == bestY and x < bestX))) then
                                bestX, bestY, bestScore = x, y, score
                            end
                        end
                    end
                end
                if bestX then return bestX, bestY, scale end
            end
        end
    end
    return nil
end

