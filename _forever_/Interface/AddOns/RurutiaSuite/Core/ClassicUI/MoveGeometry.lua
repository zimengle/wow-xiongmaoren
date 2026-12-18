local _, ns = ...
local G = {}
ns.MoveGeometry = G

-- Rectangles have left/bottom/right/top edges in the same coordinate space.
-- The live UI uses UIParent coordinates; deltas are converted at the setter.
local min, max, abs, floor = math.min, math.max, math.abs, math.floor
function G.RoundCoordinate(value)
    if abs(value) >= 2^52 then return value end
    local rounded = floor(value * 10 + 0.5) / 10
    return rounded == 0 and 0 or rounded
end

local function clamp(v, lo, hi) return max(lo, min(v, hi)) end
local function box(x, y, w, h)
    return { left = x, bottom = y, right = x + w, top = y + h }
end
local function overlap(a, b)
    return max(0, min(a.right, b.right) - max(a.left, b.left))
        * max(0, min(a.top, b.top) - max(a.bottom, b.bottom))
end
local function expand(r, gap)
    return { left = r.left-gap, right = r.right+gap, bottom = r.bottom-gap, top = r.top+gap }
end
function G.ComputeLabelPlacement(target, screen, width, height, gap, frames, labels)
    local centerX = (target.left + target.right - width) / 2
    local centerY = (target.bottom + target.top - height) / 2
    local bestSide, bestRect, bestOverlap, bestVisible
    for side = 1, 4 do
        local x, y = centerX, centerY
        if side == 1 then y = target.top + gap
        elseif side == 2 then y = target.bottom - height - gap
        elseif side == 3 then x = target.left - width - gap
        else x = target.right + gap end
        local rect = box(x, y, width, height)
        local inside = rect.left >= screen.left and rect.right <= screen.right
            and rect.bottom >= screen.bottom and rect.top <= screen.top
        local visible = inside and math.huge or overlap(rect, screen)
        local covered = 0
        for _, frame in ipairs(frames) do
            if frame ~= target then covered = covered + overlap(rect, frame) end
        end
        for _, label in ipairs(labels) do covered = covered + overlap(rect, label) end
        if inside and covered == 0 then return side, rect end
        -- With no fully visible side, keep as much of the label visible as possible.
        if not bestSide or visible > bestVisible or (visible == bestVisible and covered < bestOverlap) then
            bestSide, bestRect, bestOverlap, bestVisible = side, rect, covered, visible
        end
    end
    return bestSide, bestRect
end
function G.ComputeMinHitInsets(w, h, size)
    size = size or 16
    local x, y = -max(0, size-w)/2, -max(0, size-h)/2
    return x, x, y, y
end
function G.VisibleArea(r, screen)
    return r and overlap(r, screen or r) or 0
end
function G.SortByVisibleAreaDesc(entries)
    for _,entry in ipairs(entries) do
        if entry.rect then entry.visibleArea=G.VisibleArea(entry.rect,entry.screenRect) end
    end
    table.sort(entries, function(a,b)
        if a.visibleArea == b.visibleArea then return a.id < b.id end
        return a.visibleArea > b.visibleArea
    end)
    return entries
end
function G.ConvertPhysicalPixelsToCoordDelta(x,y,targetScale,screenScale)
    local scale = targetScale or screenScale or 1
    return x/scale, y/scale
end
function G.ComputeGridStep(w,h,base,budget)
    base, budget = base and base>0 and base or 32, max(0,budget or 256)
    -- Reserve the two center axes drawn by MoveConsole.
    budget = max(0, budget - 2)
    local multiple = max(1, math.ceil((w+h)/(base*(budget+4))))
    while 2*(floor(w/(2*base*multiple))+floor(h/(2*base*multiple))) > budget do
        multiple = multiple+1
    end
    return base*multiple
end
function G.ComputePopoverPlacement(t,w,h,s,console,margin,consoleGap)
    local gap = margin or 4
    local safe = expand(s,-gap)
    local avoid = console and expand(console,consoleGap or 8)
    local top = t.top+t.bottom >= s.top+s.bottom
    local vertical = top and "TOP" or "BOTTOM"
    local y = top and t.top-h or t.bottom
    local right = { t.right+gap,y, vertical.."LEFT",vertical.."RIGHT",gap,0 }
    local left = { t.left-w-gap,y, vertical.."RIGHT",vertical.."LEFT",-gap,0 }
    local preferRight = t.left+t.right <= s.left+s.right
    local x = (t.left+t.right-w)/2
    local choices = { preferRight and right or left, preferRight and left or right,
        {x,t.bottom-h-gap,"TOP","BOTTOM",0,-gap}, {x,t.top+gap,"BOTTOM","TOP",0,gap} }
    local best, score, shiftX, shiftY
    for _, c in ipairs(choices) do
        local r = box(c[1],c[2],w,h)
        if overlap(r,safe) >= w*h and (not avoid or overlap(r,avoid)==0) then
            return c[3],c[4],c[5],c[6]
        end
    end
    local distance, targetOverlap
    for _, c in ipairs(choices) do
        local xs,ys={c[1]},{c[2]}
        if avoid then
            xs[2],xs[3]=avoid.left-w,avoid.right
            ys[2],ys[3]=avoid.bottom-h,avoid.top
        end
        for _,x0 in ipairs(xs) do
            for _,y0 in ipairs(ys) do
                local cx,cy=clamp(x0,safe.left,safe.right-w),clamp(y0,safe.bottom,safe.top-h)
                local r=box(cx,cy,w,h)
                local visible=overlap(r,safe)-(avoid and overlap(r,avoid) or 0)
                local covered=overlap(r,t)
                local drift=abs(cx-c[1])+abs(cy-c[2])
                if not score or visible>score or (visible==score and
                    (covered<targetOverlap or (covered==targetOverlap and drift<distance))) then
                    best,score,targetOverlap,distance=c,visible,covered,drift
                    shiftX,shiftY=cx-c[1],cy-c[2]
                end
            end
        end
    end
    return best[3],best[4],best[5]+shiftX,best[6]+shiftY
end

function G.ComputeConsoleAvoidance(desired,s,obstacles,gap)
    local w,h = desired.right-desired.left, desired.top-desired.bottom
    local bounds, xs, ys = {}, {desired.left}, {desired.bottom}
    for _,r in ipairs(obstacles or {}) do
        local b = expand(r,gap or 12)
        bounds[#bounds+1] = b
        ys[#ys+1],ys[#ys+2] = b.bottom-h,b.top
        xs[#xs+1],xs[#xs+2] = b.left-w,b.right
    end
    local best, bestOverlap, bestDistance, below, belowDistance
    -- Prefer the desired column, then below, above, and lateral alternatives.
    for _,x in ipairs(xs) do
        for _,y in ipairs(ys) do
            local r = box(clamp(x,s.left,s.right-w),clamp(y,s.bottom,s.top-h),w,h)
            local covered = 0
            for _,b in ipairs(bounds) do covered = covered+overlap(r,b) end
            local distance = abs(r.left-desired.left)+abs(r.bottom-desired.bottom)
            if covered == 0 and x == desired.left and y == desired.bottom then return r end
            if covered == 0 and x == desired.left and y < desired.bottom and
                (not belowDistance or distance < belowDistance) then
                below,belowDistance = r,distance
            end
            if not best or covered < bestOverlap or (covered == bestOverlap and distance < bestDistance) then
                best,bestOverlap,bestDistance=r,covered,distance
            end
        end
    end
    return below or best
end
