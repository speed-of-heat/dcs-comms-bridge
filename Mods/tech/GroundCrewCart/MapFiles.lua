-- MapFiles.lua - an airfield's taxi lines, read from the player's own DCS (Hook.lua loads it; plain Lua 5.1, DCS's own side)
--
-- Nothing of a map comes with the mod, and nothing made from one is stored (29 Dec): the lines are read again for every mission, only those of
-- the airfield you're at, and are gone when it ends. So there's nothing to go out of date when a map is updated either. DCS's own functions are asked
-- first (Hook.lua: which file an airfield has, its stands); they don't give the taxi lines.
--
-- MapFiles.index(folder)     the airfields { { name, path, box = { x0, z0, x1, z1 } }, ... } with a file there; or nil and why
-- MapFiles.read(path)        a file, whole; nil if it can't be read
-- MapFiles.box(data)         x0, z0, x1, z1 round the airfield's lines, or nil
-- MapFiles.job(data)         job:step(ms) works on it for that long; true once it's done: then job.lines is the lines as Lua ('{x,z,x,z,...},\n{...}', map
--                            metres: x north, z east; nil if there are none), job.note what's worth logging
local M = {}
local byte, find, format = string.byte, string.find, string.format
local floor, sqrt, abs, huge = math.floor, math.sqrt, math.abs, math.huge
local clock = os.clock

local TOLERANCE = 0.25     -- metres: a line's points that make no more difference than this are left out
local MIN_BYTES = 3000     -- smaller files are helipads, without lines
local JOIN = 2             -- metres: line ends this close belong together (the mission joins them so: Taxiways.lua)
local GAP_JOIN = 15        -- metres: a gap left after the junctions are joined, up to this, is joined as well
local CELL = 4             -- metres: the grid for finding what's near

local function i32(d, o)
    local a, b, c, e = byte(d, o + 1, o + 4)
    if not e then return nil end
    local v = a + b * 256 + c * 65536 + e * 16777216
    return v >= 2147483648 and v - 4294967296 or v
end
local POWER = {}
for e = 0, 2047 do POWER[e] = 2 ^ (e - 1023) end
local function f64(d, o)
    local a, b, c, e, f, g, h, i = byte(d, o + 1, o + 8)
    if not i then return huge end
    local x = (i % 128) * 16 + floor(h / 16)
    if x == 0 then return 0 elseif x == 2047 then return huge end
    local v = (1 + ((((((h % 16) * 256 + g) * 256 + f) * 256 + e) * 256 + c) * 256 + b) / 17592186044416 + a / 4503599627370496) * POWER[x]
    return i >= 128 and -v or v
end
local function dist(ax, az, bx, bz) return sqrt((ax - bx) ^ 2 + (az - bz) ^ 2) end

-- Where the links start, how many there are and how many node types: nil if it isn't such a file
local function head(d)
    local _, p = find(d, 't5::rn5file', 1, true)
    if not p then return nil end
    p = p + 4
    while i32(d, p) == 0 do p = p + 4 end
    local types
    for _ = 1, 2 do
        types = i32(d, p); p = p + 4
        if not types or types < 0 or types > 10000 then return nil end
        for _ = 1, types do
            local n = i32(d, p)
            if not n or n < 0 or n > 1000 then return nil end
            p = p + 4 + n
        end
    end
    local links = i32(d, p)
    if not links or links < 1 or links > 100000 then return nil end
    return p + 4, links, types
end
-- One link: its points { x, z, x, z, ... }, its two nodes, and where the next one starts
local function link(d, o)
    local n = i32(d, o + 32)
    if not n or n < 2 or n > 20000 or i32(d, o + 28) ~= 0 then return nil end
    local p, q = {}, o + 36
    for k = 1, n do
        local x, z = f64(d, q), f64(d, q + 16)
        if abs(x) > 3e6 or abs(z) > 3e6 then return nil end
        p[2 * k - 1], p[2 * k] = x, z
        q = q + 24
    end
    local curves = i32(d, q)
    if not curves or curves < 0 or curves > 20000 then return nil end
    return p, i32(d, o + 12), i32(d, o + 20), q + 4 + 84 * curves + 40
end

M.box = function(d)
    local o, n = head(d)
    if not o then return nil end
    local x0, z0, x1, z1 = huge, huge, -huge, -huge
    for _ = 1, n do
        local p, _, _, nxt = link(d, o)
        if not p then return nil end
        for k = 1, #p, 2 do
            local x, z = p[k], p[k + 1]
            if x < x0 then x0 = x end
            if x > x1 then x1 = x end
            if z < z0 then z0 = z end
            if z > z1 then z1 = z end
        end
        o = nxt
    end
    return x0, z0, x1, z1
end

-- The place on line l nearest x, z, and how far off it is
local function nearest(l, x, z)
    local qx, qz, best
    for k = 3, #l, 2 do
        local ax, az = l[k - 2], l[k - 1]
        local dx, dz = l[k] - ax, l[k + 1] - az
        local len2 = dx * dx + dz * dz
        local t = len2 == 0 and 0 or ((x - ax) * dx + (z - az) * dz) / len2
        if t < 0 then t = 0 elseif t > 1 then t = 1 end
        local px, pz = ax + dx * t, az + dz * t
        local e = dist(x, z, px, pz)
        if not best or e < best then qx, qz, best = px, pz, e end
    end
    return qx, qz, best
end
-- Without the points that make next to no difference (Douglas-Peucker)
local function simplify(p)
    local n = #p / 2
    if n < 3 then return p end
    local keep, stack = { [1] = true, [n] = true }, { 1, n }
    while #stack > 0 do
        local b = table.remove(stack); local a = table.remove(stack)
        local ax, az = p[2 * a - 1], p[2 * a]
        local dx, dz = p[2 * b - 1] - ax, p[2 * b] - az
        local len = sqrt(dx * dx + dz * dz)
        if len == 0 then len = 1e-9 end
        local best, at = -1, nil
        for k = a + 1, b - 1 do
            local e = abs((p[2 * k - 1] - ax) * dz - (p[2 * k] - az) * dx) / len
            if e > best then best, at = e, k end
        end
        if at and best > TOLERANCE then
            keep[at] = true
            stack[#stack + 1] = a; stack[#stack + 1] = at
            stack[#stack + 1] = at; stack[#stack + 1] = b
        end
    end
    local out = {}
    for k = 1, n do if keep[k] then out[#out + 1] = p[2 * k - 1]; out[#out + 1] = p[2 * k] end end
    return out
end
-- Where stretches a-b and c-d cross, not within 1 m of an end of either
local function crossing(ax, az, bx, bz, cx, cz, dx, dz)
    local rx, rz, sx, sz = bx - ax, bz - az, dx - cx, dz - cz
    local den = rx * sz - rz * sx
    if abs(den) < 1e-9 then return nil end
    local lp, lq = sqrt(rx * rx + rz * rz), sqrt(sx * sx + sz * sz)
    if lp < 2 or lq < 2 then return nil end
    local t = ((cx - ax) * sz - (cz - az) * sx) / den
    local u = ((cx - ax) * rz - (cz - az) * rx) / den
    if t > 1 / lp and t < 1 - 1 / lp and u > 1 / lq and u < 1 - 1 / lq then return ax + t * rx, az + t * rz end
end
-- A line of 1 m from x, z along a stretch through it: an end there, where the line itself has none
local function stub(x, z, ax, az, bx, bz)
    local len = dist(ax, az, bx, bz)
    local ux, uz = (bx - ax) / len, (bz - az) / len
    local s = (x - ax) * ux + (z - az) * uz
    if s + 1 >= len - 0.5 then ux, uz = -ux, -uz end
    return { x, z, x + ux, z + uz }
end

M.read = function(path)
    local h = io.open(path, 'rb')
    if not h then return nil end
    local d = h:read('*a'); h:close()
    return d
end
M.index = function(folder)
    if lfs.attributes(folder, 'mode') ~= 'directory' then return nil, 'no folder ' .. folder end
    local names, out = {}, {}
    for f in lfs.dir(folder) do if f:match('%.rn5$') then names[#names + 1] = f end end
    table.sort(names)
    for _, f in ipairs(names) do
        local d = M.read(folder .. f)
        if d and #d >= MIN_BYTES then
            local ok, x0, z0, x1, z1 = pcall(M.box, d)
            if ok and x0 then out[#out + 1] = { name = f:sub(1, -5), path = folder .. f, box = { x0, z0, x1, z1 } } end
        end
    end
    if #out == 0 then return nil, 'no airfield files in ' .. folder end
    return out
end

----------------------------------------------------------------------------------------
-- The job. It's done in small steps (no freeze): each part is a loop that stops when its time is up, and says what comes after it
local Job = {}
Job.__index = Job
-- fn(i) for i = 1 .. n, then after()
local function loop(job, n, fn, after)
    local i = 0
    job.run = function(stop)
        while i < n do
            i = i + 1
            fn(i)
            if clock() >= stop then return end
        end
        after()
    end
end
function Job:step(ms)
    local stop = clock() + ms / 1000
    while not self.done and clock() < stop do self.run(stop) end
    return self.done
end

-- The pieces of the network that aren't joined to its main one, with the shortest way to join each: { gap, x, z (from), x, z (to), its lines }, the
-- shortest first. Line ends count as joined within JOIN metres of another line's point or stretch, as the mission does it
local function pieces(job, lines, after)
    local X, Z, of, ends, sa = {}, {}, {}, {}, {}          -- the points; a stretch goes from point sa[s] to the next
    local parent, near, over = {}, {}, {}
    local function root(i)
        while parent[i] ~= i do parent[i] = parent[parent[i]]; i = parent[i] end
        return i
    end
    local function join(a, b)
        a, b = root(a), root(b)
        if a ~= b then parent[a] = b end
    end
    local function put(grid, i, j, v)
        local key = i * 4194304 + j
        local c = grid[key]
        if c then c[#c + 1] = v else grid[key] = { v } end
    end
    local comps, order, main = {}, {}, nil
    local function best()                                  -- each loose piece's shortest way to the main one
        local loose, todo = {}, {}
        for k, c in ipairs(order) do
            if c ~= main then
                c.k, c.e = k, huge
                loose[#loose + 1] = c
                for _, i in ipairs(c.ends) do todo[#todo + 1] = { c, i, main.segs } end
                for _, i in ipairs(main.ends) do todo[#todo + 1] = { c, i, c.segs } end
            end
        end
        loop(job, #todo, function(n)
            local c, i, segs = todo[n][1], todo[n][2], todo[n][3]
            local x, z = X[i], Z[i]
            for k = 1, #segs do
                local a = segs[k]
                local ax, az = X[a], Z[a]
                local dx, dz = X[a + 1] - ax, Z[a + 1] - az
                local len2 = dx * dx + dz * dz
                local t = len2 == 0 and 0 or ((x - ax) * dx + (z - az) * dz) / len2
                if t < 0 then t = 0 elseif t > 1 then t = 1 end
                local qx, qz = ax + dx * t, az + dz * t
                local e = (x - qx) ^ 2 + (z - qz) ^ 2
                if e < c.e then c.e, c.x, c.z, c.tx, c.tz = e, x, z, qx, qz end
            end
        end, function()
            local function r1(v) return tonumber(format('%.1f', v)) end
            local out = {}
            for n, c in ipairs(loose) do
                local mine = {}
                for _, a in ipairs(c.segs) do mine[of[a]] = true end
                out[n] = { gap = tonumber(format('%.2f', sqrt(c.e))), k = c.k, r1(c.x), r1(c.z), r1(c.tx), r1(c.tz), lines = mine }
            end
            table.sort(out, function(a, b) if a.gap ~= b.gap then return a.gap < b.gap end return a.k < b.k end)
            after(out)
        end)
    end
    local function part3()
        loop(job, #sa, function(s)
            local a = sa[s]
            local r = root(a)
            local c = comps[r]
            if not c then c = { len = 0, segs = {}, ends = {} }; comps[r] = c; order[#order + 1] = c end
            c.len = c.len + dist(X[a], Z[a], X[a + 1], Z[a + 1])
            c.segs[#c.segs + 1] = a
        end, function()
            for _, i in ipairs(ends) do
                local c = comps[root(i)]
                if c then c.ends[#c.ends + 1] = i end
            end
            main = order[1]
            for _, c in ipairs(order) do if c.len > main.len then main = c end end
            best()
        end)
    end
    local function part2()
        loop(job, #ends, function(n)
            local i = ends[n]
            local x, z = X[i], Z[i]
            local cx, cz = floor(x / CELL), floor(z / CELL)
            for a = cx - 1, cx + 1 do
                for b = cz - 1, cz + 1 do
                    local key = a * 4194304 + b
                    for _, j in ipairs(near[key] or {}) do
                        if j ~= i and dist(X[j], Z[j], x, z) <= JOIN then join(i, j) end
                    end
                    for _, s in ipairs(over[key] or {}) do
                        if s ~= i and s + 1 ~= i then
                            local dx, dz = X[s + 1] - X[s], Z[s + 1] - Z[s]
                            local len2 = dx * dx + dz * dz
                            local t = len2 == 0 and 0 or ((x - X[s]) * dx + (z - Z[s]) * dz) / len2
                            if t > 0 and t < 1 and dist(x, z, X[s] + dx * t, Z[s] + dz * t) <= JOIN then join(i, s) end
                        end
                    end
                end
            end
        end, part3)
    end
    loop(job, #lines, function(n)
        local l = lines[n]
        local first = #X + 1
        for k = 1, #l, 2 do
            local i = #X + 1
            local x, z = l[k], l[k + 1]
            X[i], Z[i], of[i], parent[i] = x, z, n, i
            put(near, floor(x / CELL), floor(z / CELL), i)
            if i > first then
                sa[#sa + 1] = i - 1
                parent[i] = root(i - 1)
                local ax, az = X[i - 1], Z[i - 1]
                -- (the cells it runs through, column by column; not all of the box round it: a slanting runway's has half a million)
                local x0, z0, x1, z1 = ax, az, x, z
                if x0 > x1 then x0, z0, x1, z1 = x1, z1, x0, z0 end
                local slope = x1 > x0 and (z1 - z0) / (x1 - x0) or 0
                local c0, c1 = floor(x0 / CELL), floor(x1 / CELL)
                for a = c0, c1 do
                    local za = a == c0 and z0 or z0 + (a * CELL - x0) * slope
                    local zb = a == c1 and z1 or z0 + ((a + 1) * CELL - x0) * slope
                    if za > zb then za, zb = zb, za end
                    for b = floor(za / CELL), floor(zb / CELL) do put(over, a, b, i - 1) end
                end
            end
        end
        ends[#ends + 1] = first; ends[#ends + 1] = #X
    end, part2)
end

M.job = function(d)
    local job = setmetatable({ done = false }, Job)
    local o, count, types = head(d)
    local raw, from, to, lines = {}, {}, {}, {}
    local nodes, order = {}, {}
    local function finish()
        local out = {}
        loop(job, #lines, function(i)
            local l, v = lines[i], {}
            for k = 1, #l do v[k] = format('%.1f', l[k]) end
            out[i] = '{' .. table.concat(v, ',') .. '}'
        end, function()
            job.lines = #lines > 0 and table.concat(out, ',\n') or nil
            job.done = true
        end)
    end
    if not o then job.note = 'not a file it knows'; job.done = true; return job end

    -- the gaps that are left: where a loose piece crosses the rest they're joined there (Andoya: a taxiway's line over the perimeter's, without a
    -- junction - 20 Dec), and then the short ones, the shortest first
    local function gaps(tries)
        pieces(job, lines, function(loose)
            local g = loose[1]
            if not g or g.gap > GAP_JOIN or tries == 0 then return finish() end
            lines[#lines + 1] = { g[1], g[2], g[3], g[4] }
            gaps(tries - 1)
        end)
    end
    local function crossings()
        pieces(job, lines, function(loose)
            if #loose == 0 then return finish() end
            local inpiece, todo, rest = {}, {}, #lines
            for _, g in ipairs(loose) do for li in pairs(g.lines) do inpiece[li] = true end end
            for _, g in ipairs(loose) do
                local mine = {}
                for li in pairs(g.lines) do mine[#mine + 1] = li end
                table.sort(mine)
                for _, li in ipairs(mine) do
                    for k = 3, #lines[li], 2 do todo[#todo + 1] = { lines[li], k } end
                end
            end
            loop(job, #todo, function(n)
                local l, k = todo[n][1], todo[n][2]
                local ax, az, bx, bz = l[k - 2], l[k - 1], l[k], l[k + 1]
                local x0, x1, z0, z1 = math.min(ax, bx), math.max(ax, bx), math.min(az, bz), math.max(az, bz)
                for mi = 1, rest do
                    if not inpiece[mi] then
                        local m = lines[mi]
                        for q = 3, #m, 2 do
                            local cx, cz, dx, dz = m[q - 2], m[q - 1], m[q], m[q + 1]
                            if not (cx < x0 and dx < x0 or cx > x1 and dx > x1 or cz < z0 and dz < z0 or cz > z1 and dz > z1) then
                                local x, z = crossing(ax, az, bx, bz, cx, cz, dx, dz)
                                if x then
                                    lines[#lines + 1] = stub(x, z, ax, az, bx, bz)
                                    lines[#lines + 1] = stub(x, z, cx, cz, dx, dz)
                                end
                            end
                        end
                    end
                end
            end, function() gaps(20) end)
        end)
    end

    -- the junctions: each pair of links that meets at one is joined directly, as the junction's own curve joins them
    local function junctions()
        local at, seq = {}, {}             -- node -> { links in order, [link] = { x, z } where it meets it }
        local function meet(n, li, x, z)
            local a = at[n]
            if not a then a = { list = {} }; at[n] = a; seq[#seq + 1] = n end
            if not a[li] then a.list[#a.list + 1] = li end
            a[li] = { x, z }
        end
        for li, l in ipairs(raw) do
            for e = 1, 2 do
                local n = e == 1 and from[li] or to[li]
                local x, z = e == 1 and l[1] or l[#l - 1], e == 1 and l[2] or l[#l]
                local nd = nodes[n]
                if nd and dist(x, z, nd.x, nd.z) >= 120 then x, z = nearest(l, nd.x, nd.z) end      -- (Balad: an end 138 m off its node)
                meet(n, li, x, z)
            end
        end
        for _, n in ipairs(order) do
            local nd = nodes[n]
            if not at[n] then at[n] = { list = {} }; seq[#seq + 1] = n end
            for _, li in ipairs(nd.links) do
                if not at[n][li] then local x, z = nearest(raw[li], nd.x, nd.z); meet(n, li, x, z) end      -- (part of the way along it: a runway's turn-off)
            end
        end
        loop(job, #seq, function(s)
            local n = seq[s]
            local a, nd = at[n], nodes[n]
            if #a.list < 2 then return end
            local nx, nz = 0, 0
            if nd then nx, nz = nd.x, nd.z
            else                                                       -- (it didn't read: their middle)
                for _, li in ipairs(a.list) do nx, nz = nx + a[li][1], nz + a[li][2] end
                nx, nz = nx / #a.list, nz / #a.list
            end
            local pts = {}
            for _, li in ipairs(a.list) do
                local x, z = a[li][1], a[li][2]
                if dist(x, z, nx, nz) <= 0.3 then                      -- (it runs through the junction, no end there: a crossing, Balad)
                    local l = raw[li]
                    x, z = nearest(l, nx, nz)
                    for k = 3, #l, 2 do
                        local ax, az, bx, bz = l[k - 2], l[k - 1], l[k], l[k + 1]
                        if dist(ax, az, bx, bz) > 2 then
                            local _, _, e = nearest({ ax, az, bx, bz }, nx, nz)
                            if e <= 0.3 then lines[#lines + 1] = stub(nx, nz, ax, az, bx, bz); break end
                        end
                    end
                end
                pts[#pts + 1] = { x, z }
            end
            for i = 1, #pts do
                for j = i + 1, #pts do
                    local e = dist(pts[i][1], pts[i][2], pts[j][1], pts[j][2])
                    if e > 0.3 and e < 240 then lines[#lines + 1] = { pts[i][1], pts[i][2], pts[j][1], pts[j][2] } end
                end
            end
        end, crossings)
    end

    -- the nodes, in the order of their numbers. A few don't read this way: they're passed over
    local function readNodes()
        local p, last, n = o, -1, #d
        job.run = function(stop)
            local tick = 0
            while p + 12 <= n do
                local id, moved = i32(d, p), false
                if id > last and id <= last + 50 then
                    local t, k = i32(d, p + 4), i32(d, p + 8)
                    if t >= 0 and t < types and k >= 1 and k <= 12 and p + 12 + 4 * k + 120 <= n then
                        local ids, seen, ok = {}, {}, true
                        for j = 1, k do
                            local li = i32(d, p + 8 + 4 * j)
                            if li < 0 or li >= count or seen[li] then ok = false; break end
                            ids[j] = li + 1; seen[li] = true
                        end
                        if ok then
                            local e = p + 12 + 4 * k
                            local x, z = f64(d, e + 96), f64(d, e + 112)
                            ok = abs(x) < 3e6 and abs(z) < 3e6
                            for j = 1, ok and k or 0 do
                                local _, _, off = nearest(raw[ids[j]], x, z)
                                if off >= 30 then ok = false; break end
                            end
                            if ok then
                                nodes[id] = { x = x, z = z, links = ids }
                                order[#order + 1] = id
                                last, p, moved = id, e, true
                            end
                        end
                    end
                end
                if not moved then p = p + 1 end
                tick = tick + 1
                if tick % 256 == 0 and clock() >= stop then return end
            end
            junctions()
        end
    end

    local bad = false
    loop(job, count, function(n)
        if bad then return end
        local p, a, b, nxt = link(d, o)
        if not p then bad = true; return end
        raw[n], from[n], to[n], lines[n] = p, a, b, simplify(p)
        o = nxt
    end, function()
        if bad then job.note = format('only %d of %d lines read', #raw, count); crossings() else readNodes() end
    end)
    return job
end

return M
