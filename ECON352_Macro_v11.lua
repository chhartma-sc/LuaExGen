-- ECON352 v11 Notes & Search (v10 base with solver, input and coverage upgrades)
----------------------------------------------------------------------
-- 1. CORE: palette, metrics, formatting, parsing, drawing helpers
----------------------------------------------------------------------
local SW, SH = 318, 212            -- refreshed from platform.window every paint

local COL = {
  ink    = { 26,  30,  42}, mute   = { 96, 104, 120}, faint  = {168, 174, 186},
  white  = {255, 255, 255}, paper  = {250, 248, 242}, panel  = {236, 240, 246},
  cream  = {251, 246, 232}, navy   = { 22,  36,  66}, navy2  = { 38,  56,  96},
  foot   = { 30,  34,  48}, footTx = {226, 230, 240}, line   = {198, 204, 216},
  ch1    = { 58,  76, 140}, ch2    = {  0, 108,  98}, ch3    = {158,  78,  38},
  ch4    = {108,  58, 122}, guide  = { 60,  92,  60}, ref    = { 84,  90, 104},
  solve  = { 20,  92, 140}, graph  = { 44,  52,  64}, gloss  = {140,  98,  20},
  keyBg  = {253, 242, 204}, keyBar = {196, 146,  32},
  mixBg  = {252, 228, 226}, mixBar = {176,  52,  52},
  cauBg  = {224, 242, 228}, cauBar = { 40, 128,  72},
  exBg   = {228, 236, 248}, exBar  = { 60,  96, 168},
  fxBg   = {238, 238, 250}, fxBar  = { 98,  90, 170},
  ansBg  = {214, 238, 222}, ansBar = { 24, 120,  64},
  selBg  = {255, 236, 170}, errBg  = {255, 232, 228}, err = {170, 30, 30},
  subBg  = {226, 232, 242},
}

local MET = { ok = false, hb = 14, hs = 11, hh = 16 }   -- measured font heights

local U = {}

function U.setc(gc, c) gc:setColorRGB(c[1], c[2], c[3]) end
function U.font(gc, style, size) gc:setFont("sansserif", style, size) end
function U.tw(gc, s) return gc:getStringWidth(s) end
function U.text(gc, s, x, y) gc:drawString(s, x, y, "top") end

function U.measure(gc)
  if MET.ok then return end
  U.font(gc, "r", 9);  MET.hb = math.max(12, math.min(18, gc:getStringHeight("Ag")))
  U.font(gc, "r", 7);  MET.hs = math.max(10, math.min(14, gc:getStringHeight("Ag")))
  U.font(gc, "b", 10); MET.hh = math.max(14, math.min(20, gc:getStringHeight("Ag")))
  MET.ok = true
end

-- right-aligned text ending at xr
function U.textR(gc, s, xr, y) U.text(gc, s, xr - U.tw(gc, s), y) end

-- shorten a string with ".." so it fits maxW (used only for list rows/labels)
function U.fit(gc, s, maxW)
  if U.tw(gc, s) <= maxW then return s end
  local n = #s
  while n > 1 and U.tw(gc, s:sub(1, n) .. "..") > maxW do n = n - 1 end
  return s:sub(1, n) .. ".."
end

-- word wrap; appends lines to out
function U.wrap(gc, s, maxW, out)
  if s == "" then out[#out + 1] = "" return end
  if U.tw(gc, s) <= maxW then out[#out + 1] = s return end
  local line = ""
  for word in s:gmatch("%S+") do
    local try = (line == "") and word or (line .. " " .. word)
    if U.tw(gc, try) <= maxW then
      line = try
    else
      if line ~= "" then out[#out + 1] = line end
      while #word > 1 and U.tw(gc, word) > maxW do
        local n = #word
        while n > 1 and U.tw(gc, word:sub(1, n)) > maxW do n = n - 1 end
        out[#out + 1] = word:sub(1, n)
        word = word:sub(n + 1)
      end
      line = word
    end
  end
  if line ~= "" then out[#out + 1] = line end
end

function U.clamp(x, lo, hi)
  if hi < lo then return lo end
  if x < lo then return lo elseif x > hi then return hi end
  return x
end

-- number formatting ---------------------------------------------------
local function commas(s)
  local neg = (s:sub(1, 1) == "-")
  if neg then s = s:sub(2) end
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  if out:sub(1, 1) == "," then out = out:sub(2) end
  if neg then out = "-" .. out end
  return out
end

-- fmt(x [,d]) : fixed d decimals max, trailing zeros trimmed, thousands commas
function U.fmt(x, d)
  if x == nil then return "?" end
  if x ~= x then return "undefined" end
  if x == math.huge then return "infinity" end
  if x == -math.huge then return "-infinity" end
  local ax = math.abs(x)
  if ax < 1e-11 then return "0" end
  if d == nil then
    if ax >= 1000 then d = 2 elseif ax >= 1 then d = 4 else d = 6 end
  end
  if ax ~= 0 and (ax >= 1e13 or ax < 1e-7) then return string.format("%.4g", x) end
  local s = string.format("%." .. d .. "f", x)
  local ip, fp = s:match("^(-?%d+)%.?(%d*)$")
  if not ip then return s end
  fp = (fp:gsub("0+$", ""))
  if fp == "" and (ip == "-0") then ip = "0" end
  local r = commas(ip)
  if fp ~= "" then r = r .. "." .. fp end
  return r
end

function U.pct(x) return U.fmt(x, 4) .. "%" end       -- x already in percent units

-- numeric entry ---------------------------------------------------------
function U.parse(s)
  if s == nil or s == "" then return nil end
  local a, b = s:match("^([^/]*)/(.*)$")
  if a then
    local x, y = tonumber(a), tonumber(b)
    if not x or not y then return nil, "is not a valid fraction" end
    if y == 0 then return nil, "divides by zero" end
    return x / y
  end
  local x = tonumber(s)
  if not x then return nil, "is not a valid number" end
  return x
end

function U.typeChar(cur, ch)
  if ch == "\226\136\146" then ch = "-" end          -- the (-) key
  if ch == "-" then                                   -- minus toggles the sign
    local tail = cur:match("([^/]*)$")
    if cur:find("/", 1, true) and tail == "" then return cur .. "-" end
    if cur:sub(1, 1) == "-" then return cur:sub(2) end
    return "-" .. cur
  end
  if #cur >= 14 then return cur end
  if ch == "%" then
    if cur:match("%d$") then return cur .. "%" end
    return cur
  end
  if cur:sub(-1) == "%" then return cur end
  if ch:match("^%d$") then return cur .. ch end
  local tail = cur:match("([^/]*)$")
  if ch == "." and not tail:find(".", 1, true) then return cur .. ch end
  if ch == "/" and not cur:find("/", 1, true) and cur:match("%d") then return cur .. ch end
  return cur
end

-- drawing helpers ---------------------------------------------------------
function U.dashLine(gc, x1, y1, x2, y2, on, off)
  local dx, dy = x2 - x1, y2 - y1
  local len = math.sqrt(dx * dx + dy * dy)
  if len < 1 then return end
  local ux, uy = dx / len, dy / len
  local p = 0
  while p < len do
    local q = math.min(len, p + on)
    gc:drawLine(x1 + ux * p, y1 + uy * p, x1 + ux * q, y1 + uy * q)
    p = q + off
  end
end

-- clip segment to box; returns nil if fully outside
function U.clipSeg(x1, y1, x2, y2, bx1, by1, bx2, by2)
  local t0, t1 = 0, 1
  local dx, dy = x2 - x1, y2 - y1
  local function edge(p, q)
    if p == 0 then return q >= 0 end
    local r = q / p
    if p < 0 then
      if r > t1 then return false end
      if r > t0 then t0 = r end
    else
      if r < t0 then return false end
      if r < t1 then t1 = r end
    end
    return true
  end
  if edge(-dx, x1 - bx1) and edge(dx, bx2 - x1) and edge(-dy, y1 - by1) and edge(dy, by2 - y1) then
    return x1 + t0 * dx, y1 + t0 * dy, x1 + t1 * dx, y1 + t1 * dy
  end
  return nil
end

-- chip: small filled label (badge). returns width used
function U.chip(gc, s, x, y, bg, fg)
  U.font(gc, "b", 7)
  local w = U.tw(gc, s) + 6
  U.setc(gc, bg); gc:fillRect(x, y, w, MET.hs + 1)
  U.setc(gc, fg or COL.white); U.text(gc, s, x + 3, y)
  return w
end

-- header / footer bars shared by every screen
function U.header(gc, badge, title, right, color)
  local h = MET.hh + 3
  U.setc(gc, color); gc:fillRect(0, 0, SW, h)
  U.setc(gc, COL.ink); gc:fillRect(0, h, SW, 1)
  local x = 4
  x = x + U.chip(gc, badge, x, 3, COL.white, color) + 5
  local rw = 0
  if right and right ~= "" then
    U.font(gc, "r", 7); rw = U.tw(gc, right) + 6
    U.setc(gc, COL.white); U.textR(gc, right, SW - 4, 3)
  end
  U.font(gc, "b", 10); U.setc(gc, COL.white)
  U.text(gc, U.fit(gc, title, SW - x - rw - 2), x, 1)
  return h + 1
end

function U.footer(gc, hint)
  local h = MET.hs + 3
  U.setc(gc, COL.foot); gc:fillRect(0, SH - h, SW, h)
  U.font(gc, "r", 7); U.setc(gc, COL.footTx)
  U.text(gc, U.fit(gc, hint, SW - 8), 4, SH - h + 1)
  return h
end

-- vertical scrollbar (position cue that does not rely on colour)
function U.scrollbar(gc, y, h, first, visible, total)
  if total <= visible then return end
  U.setc(gc, COL.line); gc:fillRect(SW - 4, y, 3, h)
  local th = math.max(8, math.floor(h * visible / total))
  local ty = y + math.floor((h - th) * (first - 1) / math.max(1, total - visible))
  U.setc(gc, COL.ink); gc:fillRect(SW - 5, ty, 5, th)
end
----------------------------------------------------------------------
-- 2. DOCUMENT MODEL: authoring helpers, row layout, row painter
----------------------------------------------------------------------
local DOCS, DOCBY = {}, {}
local cur, exOn = nil, false

local function doc(id, badge, title, color)
  cur = { id = id, badge = badge, title = title, color = color, items = {}, secs = {}, keys = {} }
  DOCS[#DOCS + 1] = cur
  DOCBY[id] = cur
  exOn = false
end

local function put(k, s, extra)
  local it = { k = k, s = s, ex = exOn }
  if extra then for a, b in pairs(extra) do it[a] = b end end
  cur.items[#cur.items + 1] = it
  return it
end

local function H(s, key)                       -- section header (listed in contents)
  exOn = false
  local it = put("H", s)
  cur.secs[#cur.secs + 1] = { title = s, item = #cur.items }
  if key then cur.keys[key] = #cur.items end
end
local function S(s, key)                       -- sub-header (TAB stop, glossary anchor)
  exOn = false
  put("S", s)
  if key then cur.keys[key] = #cur.items end
end
local function P(s) put("p", s) end            -- plain idea
local function B(s) put("b", s) end            -- bullet
local function B2(s) put("b", s, { ind = 1 }) end
local function N(n, s) put("n", s, { lab = n }) end   -- ordered step
local function F(s) put("f", s) end            -- formula
local function K(s) put("k", "KEY: " .. s) end                 -- key point
local function M(s) put("w", "DON'T MIX UP: " .. s) end        -- commonly confused
local function C(s) put("c", "CAUSE > EFFECT: " .. s) end      -- causal link
local function E(s) exOn = true put("et", "EXAMPLE: " .. s) end -- example block start
local function EE() exOn = false end                           -- example block end
local function T(cells, hdr) put("t", "", { cells = cells, hdr = hdr }) end

-- build display rows for a list of items at the current width --------------
local LAY = {}

LAY.style = {
  H  = { f = "b", z = 10 }, S  = { f = "b", z = 9 }, p = { f = "r", z = 9 },
  b  = { f = "r", z = 9 },  n  = { f = "r", z = 9 }, f = { f = "b", z = 9 },
  k  = { f = "r", z = 9 },  w  = { f = "r", z = 9 }, c = { f = "r", z = 9 },
  et = { f = "b", z = 9 },  t  = { f = "r", z = 9 }, card = { f = "b", z = 9 },
  ans = { f = "b", z = 9 }, note = { f = "r", z = 8 },
}
LAY.box = {   -- kind -> {bg, bar}
  k = { "keyBg", "keyBar" }, w = { "mixBg", "mixBar" }, c = { "cauBg", "cauBar" },
  f = { "fxBg", "fxBar" }, ans = { "ansBg", "ansBar" }, et = { "exBg", "exBar" },
}

function LAY.textX(it)
  local x = 7
  if it.ex or LAY.box[it.k] then x = x + 7 end
  if it.ind then x = x + 10 * it.ind end
  if it.k == "b" then x = x + 9 elseif it.k == "n" then x = x + 17 end
  return x
end

-- table column layout shared by consecutive table rows (no overlap) ---------
function LAY.tblGroup(gc, items, i0, i1, x0, right)
  local n = #items[i0].cells
  local W = right - x0
  local gap = 6
  local function nat(z)
    local w = {}
    for c = 1, n do w[c] = 0 end
    for i = i0, i1 do
      local it = items[i]
      U.font(gc, it.hdr and "b" or "r", z)
      for c = 1, n do
        local t = U.tw(gc, tostring(it.cells[c] or ""))
        if t > w[c] then w[c] = t end
      end
    end
    local tot = gap * (n - 1)
    for c = 1, n do tot = tot + w[c] end
    return w, tot
  end
  local zs = (SW < 300) and { 7 } or { 9, 7 }
  for k = 1, #zs do
    local w, tot = nat(zs[k])
    if tot <= W then
      local ex = (W - tot) / n
      for c = 1, n do w[c] = w[c] + ex end
      return { z = zs[k], w = w, wrap = false, gap = gap }
    end
  end
  local w = nat(7)
  local avail = W - gap * (n - 1)
  local mn = {}
  for c = 1, n do mn[c] = 12 end
  U.font(gc, "r", 7)
  for i = i0, i1 do
    for c = 1, n do
      for word in tostring(items[i].cells[c] or ""):gmatch("%S+") do
        local t = U.tw(gc, word)
        if t > mn[c] then mn[c] = t end
      end
    end
  end
  local smin, sextra = 0, 0
  for c = 1, n do smin = smin + mn[c]; sextra = sextra + math.max(0, w[c] - mn[c]) end
  local out = {}
  if smin >= avail then
    for c = 1, n do out[c] = mn[c] * avail / smin end
  else
    local room = avail - smin
    for c = 1, n do
      local want = math.max(0, w[c] - mn[c])
      out[c] = mn[c] + ((sextra > 0) and (want * math.min(1, room / sextra)) or 0)
    end
    if sextra < room then
      local spare = (room - sextra) / n
      for c = 1, n do out[c] = out[c] + spare end
    end
  end
  return { z = 7, w = out, wrap = true, gap = gap }
end

function LAY.build(gc, items)
  local rows, itemRow = {}, {}
  local right = SW - 9
  local tmp = {}
  for i = 1, #items do items[i].g = nil end
  for i = 1, #items do
    local it = items[i]
    if (it.k == "H" or it.k == "S" or it.k == "card") and #rows > 0 then
      rows[#rows + 1] = { k = "x", item = i }
    end
    itemRow[i] = #rows + 1
    if it.k == "t" then
      if not it.g then
        local j = i
        while items[j + 1] and items[j + 1].k == "t" and #items[j + 1].cells == #it.cells do j = j + 1 end
        local g = LAY.tblGroup(gc, items, i, j, LAY.textX(it), right)
        for q = i, j do items[q].g = g end
      end
      local g = it.g
      if g.wrap then
        local cols, nl = {}, 1
        U.font(gc, it.hdr and "b" or "r", g.z)
        for c = 1, #it.cells do
          cols[c] = {}
          U.wrap(gc, tostring(it.cells[c] or ""), g.w[c], cols[c])
          if #cols[c] > nl then nl = #cols[c] end
        end
        for l = 1, nl do
          local lc = {}
          for c = 1, #it.cells do lc[c] = cols[c][l] or "" end
          rows[#rows + 1] = { k = "t", item = i, it = it, cells = lc, first = (l == 1), last = (l == nl) }
        end
      else
        local lc = {}
        for c = 1, #it.cells do lc[c] = tostring(it.cells[c] or "") end
        rows[#rows + 1] = { k = "t", item = i, it = it, cells = lc, first = true, last = true }
      end
    else
      local st = LAY.style[it.k] or LAY.style.p
      U.font(gc, st.f, st.z)
      local x = LAY.textX(it)
      for j = #tmp, 1, -1 do tmp[j] = nil end
      U.wrap(gc, it.s, right - x, tmp)
      for j = 1, #tmp do
        rows[#rows + 1] = { k = it.k, s = tmp[j], item = i, it = it, first = (j == 1), last = (j == #tmp), x = x }
      end
    end
  end
  return rows, itemRow
end

function LAY.drawRow(gc, r, y, rh, color)
  local it = r.it
  local right = SW - 9
  if r.k == "x" then return end
  if r.k == "H" then
    U.setc(gc, color); gc:fillRect(0, y, SW - 6, rh)
    U.setc(gc, COL.white); U.font(gc, "b", 10); U.text(gc, r.s, 7, y - 1)
    return
  end
  if r.k == "S" or r.k == "card" then
    U.setc(gc, COL.subBg); gc:fillRect(3, y, right - 1, rh)
    U.setc(gc, color); gc:fillRect(3, y, 3, rh)
    if r.last then gc:fillRect(3, y + rh - 1, right - 1, 1) end
    U.setc(gc, COL.ink); U.font(gc, "b", 9); U.text(gc, r.s, r.x, y)
    return
  end
  -- example-block shading sits under everything inside it
  local bx = LAY.box[r.k]
  if it.ex and not bx then bx = LAY.box.et end
  if bx then
    U.setc(gc, COL[bx[1]]); gc:fillRect(5, y, right - 3, rh)
    U.setc(gc, COL[bx[2]]); gc:fillRect(5, y, 3, rh)
  end
  if r.k == "t" then
    local cells = r.cells
    local n = #cells
    local g = it.g
    U.font(gc, it.hdr and "b" or "r", g.z)
    local x = LAY.textX(it)
    U.setc(gc, COL.ink)
    local ty = (g.z < 9) and (y + 1) or y
    for c = 1, n do
      local cw = g.w[c]
      if g.wrap or c == 1 then
        U.text(gc, cells[c], x, ty)
      else
        U.textR(gc, cells[c], x + cw, ty)
      end
      x = x + cw + g.gap
    end
    if (it.hdr or g.wrap) and r.last then U.setc(gc, COL.mute); gc:fillRect(LAY.textX(it), y + rh - 1, right - LAY.textX(it), 1) end
    return
  end
  local st = LAY.style[r.k] or LAY.style.p
  U.font(gc, st.f, st.z)
  U.setc(gc, r.k == "note" and COL.mute or COL.ink)
  if r.first and r.k == "b" then
    gc:fillRect(r.x - 7, y + math.floor(rh / 2) - 1, 3, 3)
  elseif r.first and r.k == "n" then
    U.font(gc, "b", 9); U.text(gc, it.lab, r.x - 16, y); U.font(gc, st.f, st.z)
  end
  U.text(gc, r.s, r.x, y)
end

-- a scrolling row view (used by the notes reader and by solver results) -----
local function newView() return { items = nil, rows = nil, w = 0, top = 1, vis = 1, pend = nil, itemRow = nil } end

local function viewLayout(gc, v)
  if v.rows == nil or v.w ~= SW then
    local keepItem = nil
    if v.rows and v.rows[v.top] then keepItem = v.rows[v.top].item end
    v.rows, v.itemRow = LAY.build(gc, v.items)
    v.w = SW
    if keepItem then v.top = v.itemRow[keepItem] or 1 end
  end
  if v.pend then
    v.top = v.itemRow[v.pend] or 1
    v.pend = nil
  end
end

local function viewPaint(gc, v, yTop, yBot, color)
  viewLayout(gc, v)
  local rh = MET.hb
  v.vis = math.max(1, math.floor((yBot - yTop) / rh))
  v.top = U.clamp(v.top, 1, math.max(1, #v.rows - v.vis + 1))
  for i = 0, v.vis - 1 do
    local r = v.rows[v.top + i]
    if not r then break end
    LAY.drawRow(gc, r, yTop + i * rh, rh, color)
  end
  U.scrollbar(gc, yTop, yBot - yTop, v.top, v.vis, #v.rows)
end

local function viewScroll(v, d)
  if not v.rows then return end
  v.top = U.clamp(v.top + d, 1, math.max(1, #v.rows - v.vis + 1))
end

local function viewPct(v)
  if not v.rows or #v.rows <= v.vis then return "100%" end
  local last = math.min(#v.rows, v.top + v.vis - 1)
  return math.floor(100 * last / #v.rows + 0.5) .. "%"
end

-- jump to next / previous header row
local function viewJump(v, dir)
  if not v.rows then return end
  local i = v.top + dir
  while i >= 1 and i <= #v.rows do
    local r = v.rows[i]
    if r.first and (r.k == "H" or r.k == "S" or r.k == "card") then v.top = i break end
    i = i + dir
  end
  v.top = U.clamp(v.top, 1, math.max(1, #v.rows - v.vis + 1))
end

local function viewSection(v, d)   -- title of the H section containing the top row
  if not v.rows or not v.rows[v.top] then return d.title end
  local item = v.rows[v.top].item
  local name = d.title
  for i = 1, #d.secs do
    if d.secs[i].item <= item + 1 then name = d.secs[i].title end
  end
  return name
end

----------------------------------------------------------------------
-- 1b. EXTRA HELPERS: general number format, percent, text-box wrapping
----------------------------------------------------------------------
-- ~6 significant digits, trailing zeros trimmed, thousands commas
function U.num(x)
  if x == nil then return "?" end
  if x ~= x then return "undefined" end
  if x == math.huge then return "inf" end
  if x == -math.huge then return "-inf" end
  if x == 0 or math.abs(x) < 1e-9 then return "0" end
  local ax = math.abs(x)
  if ax < 1e-6 or ax >= 1e13 then return string.format("%.4g", x) end
  local d
  if ax >= 1e6 then d = 2
  elseif ax >= 1000 then d = 3
  elseif ax >= 100 then d = 4
  elseif ax >= 10 then d = 5
  elseif ax >= 1 then d = 6
  else d = 6 + math.floor(-math.log(ax) / math.log(10)) end
  if d > 12 then d = 12 end
  return U.fmt(x, d)
end

-- decimal -> percent text:  0.0659 -> "6.59%"
function U.pd(x)
  if x == nil then return "?" end
  if x ~= x or x == math.huge or x == -math.huge then return U.num(x) end
  if math.abs(x) < 1e-11 then return "0%" end
  return U.fmt(x * 100, 4) .. "%"
end

function U.isNum(x) return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge end

-- wrap a string into lines by characters (for the typing box). returns list of {a,b}
function U.wrapChars(gc, s, maxW)
  local lines = {}
  local a, n = 1, #s
  if n == 0 then lines[1] = { a = 1, b = 0 } return lines end
  while a <= n do
    local b = a
    while b < n and U.tw(gc, s:sub(a, b + 1)) <= maxW do b = b + 1 end
    lines[#lines + 1] = { a = a, b = b }
    a = b + 1
  end
  return lines
end

-- normalise characters typed on the keypad
function U.normChar(ch)
  if ch == "\226\136\146" then return "-" end
  if ch == "\195\151" then return "*" end
  if ch == "\195\183" then return "/" end
  if ch == "\206\177" then return "alpha" end
  if ch == "\206\180" then return "d" end
  if ch == "\206\187" then return "lam" end
  return ch
end

local GL = {}   -- glossary, filled by the glossary module

----------------------------------------------------------------------
-- 3. EQUATION ENGINE: parse equations, solve any unknown, chain steps
----------------------------------------------------------------------
local ENG = { rels = {}, dom = {}, domList = {}, relCache = {} }

ENG.FUN = { ln = math.log, exp = math.exp, sqrt = math.sqrt, abs = math.abs, min = math.min, max = math.max }

function ENG.tok(s)
  local t, i, n = {}, 1, #s
  while i <= n do
    local c = s:sub(i, i)
    if c:match("%s") then i = i + 1
    elseif c:match("[%d%.]") then
      local num = s:match("^%d+%.?%d*", i) or s:match("^%.%d+", i)
      if not num then error("bad number") end
      t[#t + 1] = { k = "n", v = tonumber(num), s = num }
      i = i + #num
    elseif c:match("[%a_]") then
      local id = s:match("^[%a_][%w_]*", i)
      t[#t + 1] = { k = "i", v = id }
      i = i + #id
    else
      t[#t + 1] = { k = "o", v = c }
      i = i + 1
    end
  end
  return t
end

function ENG.parse(tokens)
  local pos = 1
  local expr, unary
  local function isOp(v) local t = tokens[pos]; return t and t.k == "o" and t.v == v end
  local function atom()
    local t = tokens[pos]
    if not t then error("unexpected end") end
    if t.k == "n" then pos = pos + 1; return { "n", t.v } end
    if t.k == "i" then
      pos = pos + 1
      if ENG.FUN[t.v] and isOp("(") then
        pos = pos + 1
        local args = { expr() }
        while isOp(",") do pos = pos + 1; args[#args + 1] = expr() end
        if not isOp(")") then error("missing )") end
        pos = pos + 1
        return { "f", t.v, args }
      end
      return { "v", t.v }
    end
    if t.v == "(" then
      pos = pos + 1
      local e = expr()
      if not isOp(")") then error("missing )") end
      pos = pos + 1
      return e
    end
    error("bad token " .. tostring(t.v))
  end
  local function power()
    local b = atom()
    if isOp("^") then pos = pos + 1; return { "^", b, unary() } end
    return b
  end
  unary = function()
    if isOp("-") then pos = pos + 1; return { "neg", unary() } end
    if isOp("+") then pos = pos + 1; return unary() end
    return power()
  end
  local function term()
    local a = unary()
    while isOp("*") or isOp("/") do
      local op = tokens[pos].v; pos = pos + 1
      a = { op, a, unary() }
    end
    return a
  end
  expr = function()
    local a = term()
    while isOp("+") or isOp("-") do
      local op = tokens[pos].v; pos = pos + 1
      a = { op, a, term() }
    end
    return a
  end
  local e = expr()
  if pos <= #tokens then error("extra tokens") end
  return e
end

function ENG.ev(n, env)
  local op = n[1]
  if op == "n" then return n[2]
  elseif op == "v" then
    local x = env[n[2]]
    if x == nil then error("unbound " .. n[2]) end
    return x
  elseif op == "neg" then return -ENG.ev(n[2], env)
  elseif op == "+" then return ENG.ev(n[2], env) + ENG.ev(n[3], env)
  elseif op == "-" then return ENG.ev(n[2], env) - ENG.ev(n[3], env)
  elseif op == "*" then return ENG.ev(n[2], env) * ENG.ev(n[3], env)
  elseif op == "/" then return ENG.ev(n[2], env) / ENG.ev(n[3], env)
  elseif op == "^" then return ENG.ev(n[2], env) ^ ENG.ev(n[3], env)
  elseif op == "f" then
    local a = {}
    for i = 1, #n[3] do a[i] = ENG.ev(n[3][i], env) end
    local fn = ENG.FUN[n[2]]
    if #a == 1 then return fn(a[1]) end
    return fn(a[1], a[2])
  end
  error("bad node")
end

local function collectVars(n, set, list)
  local op = n[1]
  if op == "v" then
    if not set[n[2]] then set[n[2]] = true; list[#list + 1] = n[2] end
  elseif op == "neg" then collectVars(n[2], set, list)
  elseif op == "f" then for i = 1, #n[3] do collectVars(n[3][i], set, list) end
  elseif op ~= "n" then collectVars(n[2], set, list); collectVars(n[3], set, list) end
end

-- relation registration: R(id, "dom1,dom2", "Name", "lhs = rhs", {soft=true})
function ENG.R(id, doms, name, eq, extra)
  local r = { id = id, name = name, eq = eq, doms = {} }
  for d in doms:gmatch("[%w_]+") do r.doms[d] = true end
  if extra then for k, v in pairs(extra) do r[k] = v end end
  ENG.rels[#ENG.rels + 1] = r
end

function ENG.prep(r)
  if r.lhs then return r end
  local a, b = r.eq:match("^(.-)=(.*)$")
  r.lt, r.rt = ENG.tok(a), ENG.tok(b)
  r.lhs, r.rhs = ENG.parse(r.lt), ENG.parse(r.rt)
  r.lset, r.rset, r.vars = {}, {}, {}
  local ll, rl = {}, {}
  collectVars(r.lhs, r.lset, ll)
  collectVars(r.rhs, r.rset, rl)
  local seen = {}
  for _, l in ipairs({ ll, rl }) do
    for _, v in ipairs(l) do if not seen[v] then seen[v] = true; r.vars[#r.vars + 1] = v end end
  end
  r.lvar = (r.lhs[1] == "v") and r.lhs[2] or nil
  r.rvar = (r.rhs[1] == "v") and r.rhs[2] or nil
  return r
end

function ENG.relsFor(dom)
  local c = ENG.relCache[dom]
  if c then return c end
  c = {}
  for _, r in ipairs(ENG.rels) do
    if r.doms[dom] then c[#c + 1] = ENG.prep(r) end
  end
  ENG.relCache[dom] = c
  return c
end

-- domain registration ---------------------------------------------------------
-- var line: "name|description|kind|default|alias1,alias2"
function ENG.defDomain(id, title, lines, extra)
  local D = { id = id, title = title, vars = {}, by = {}, alias = {} }
  for _, ln in ipairs(lines) do
    local name, desc, kind, def, al = ln:match("^([^|]*)|([^|]*)|([^|]*)|([^|]*)|?(.*)$")
    local v = { name = name, desc = desc, kind = (kind ~= "") and kind or "any", def = tonumber(def) }
    v.aliases = {}
    for a in (al or ""):gmatch("[^,]+") do v.aliases[#v.aliases + 1] = a end
    D.vars[#D.vars + 1] = v
    D.by[name] = v
  end
  for _, v in ipairs(D.vars) do
    for _, a in ipairs(v.aliases) do if D.alias[a] == nil then D.alias[a] = v.name end end
  end
  for _, v in ipairs(D.vars) do
    local lo = v.name:lower()
    if D.alias[lo] == nil then D.alias[lo] = v.name end
  end
  if extra then for k, val in pairs(extra) do D[k] = val end end
  ENG.dom[id] = D
  ENG.domList[#ENG.domList + 1] = D
  return D
end

-- number acceptable for this variable kind?
function ENG.okKind(kind, x)
  if not U.isNum(x) then return false end
  if kind == "pos" then return x > 0 end
  if kind == "ratio" then return x >= 0 end
  if kind == "nn" then return x > -1e-9 end
  if kind == "unit" then return x > -1e-9 and x < 1 + 1e-9 end
  if kind == "rate" then return x > -1 end
  return true
end

local function finiteVal(x) return U.isNum(x) end

-- numeric solve of lhs - rhs = 0 for x ---------------------------------------
local function numSolve(rel, x, env, kind)
  local function f(v)
    env[x] = v
    local ok, a = pcall(ENG.ev, rel.lhs, env)
    if not ok then return nil end
    local ok2, b = pcall(ENG.ev, rel.rhs, env)
    if not ok2 then return nil end
    local d = a - b
    if d ~= d or d == math.huge or d == -math.huge then return nil end
    return d
  end
  -- linear?  (probe with a step as large as the biggest given number so huge values keep their precision)
  local sc = 1
  for k, v in pairs(env) do
    if type(v) == "number" and v == v and math.abs(v) > sc and math.abs(v) < 1e15 then sc = math.abs(v) end
  end
  for _, mult in ipairs({ sc, 1 }) do
    for _, b0 in ipairs({ 0, 0.5, 3, 7 }) do
      local h = mult
      local base = b0 * h
      local f0, f1, f2 = f(base), f(base + h), f(base + 2 * h)
      if f0 and f1 and f2 then
        local tol = 1e-9 * (math.abs(f0) + math.abs(f1) + math.abs(f2)) + 1e-12
        if math.abs(f2 - 2 * f1 + f0) <= tol then
          if f1 == f0 then return nil, "no unique solution" end
          return base - f0 * h / (f1 - f0), "lin"
        end
      end
    end
    if sc == 1 then break end
  end
  -- scan for sign changes
  local pts = {}
  if kind == "unit" then
    for i = 1, 400 do pts[#pts + 1] = i / 401 end
  elseif kind == "pos" or kind == "nn" or kind == "ratio" then
    local v = 1e-9
    while v < 1e10 do pts[#pts + 1] = v; v = v * 1.07 end
  elseif kind == "rate" then
    for i = -190, 400 do pts[#pts + 1] = i * 0.005 end
    local v = 2.5
    while v < 1e4 do v = v * 1.1; pts[#pts + 1] = v end
  else
    local v = 1e-6
    local neg = {}
    while v < 1e10 do pts[#pts + 1] = v; neg[#neg + 1] = -v; v = v * 1.1 end
    for i = #neg, 1, -1 do table.insert(pts, 1, neg[i]) end
    table.insert(pts, 0)
    table.sort(pts)
  end
  local roots = {}
  local px, pf
  for i = 1, #pts do
    local xv = pts[i]
    local fv = f(xv)
    if fv ~= nil then
      if fv == 0 then roots[#roots + 1] = xv
      elseif px and pf and pf * fv < 0 then
        local lo, hi, flo = px, xv, pf
        for _ = 1, 70 do
          local mid = (lo + hi) / 2
          local fm = f(mid)
          if fm == nil then break end
          if fm == 0 then lo, hi = mid, mid break end
          if flo * fm < 0 then hi = mid else lo = mid; flo = fm end
        end
        roots[#roots + 1] = (lo + hi) / 2
      end
      px, pf = xv, fv
    else
      px, pf = nil, nil
    end
  end
  local valid = {}
  for _, v in ipairs(roots) do
    local fv = f(v)
    local dup = false
    for _, u in ipairs(valid) do if math.abs(v-u) <= 1e-7 * math.max(1, math.abs(v)) then dup = true end end
    if fv and math.abs(fv) < 1e-6 and ENG.okKind(kind, v) and not dup then valid[#valid+1] = v end
  end
  roots = valid
  if #roots == 0 then return nil, "no solution found" end
  if #roots > 1 then return nil, "multiple admissible roots; an economic restriction is needed", roots end
  -- Newton polish on the first root
  local r = roots[1]
  for _ = 1, 3 do
    local h = math.max(1e-7, math.abs(r) * 1e-7)
    local f0, f1 = f(r), f(r + h)
    if f0 and f1 and f1 ~= f0 then
      local nr = r - f0 * h / (f1 - f0)
      if U.isNum(nr) and math.abs(nr - r) < math.abs(r) * 1e-4 + 1e-9 then r = nr end
    end
  end
  return r, "num", roots
end

-- solve relation rel for variable x given env of the others -----------------------
function ENG.solveFor(rel, x, known, kind)
  local env = {}
  for k, v in pairs(known) do env[k] = v end
  if rel.lvar == x and not rel.rset[x] then
    local ok, v = pcall(ENG.ev, rel.rhs, env)
    if ok and finiteVal(v) then return v, "direct" end
    return nil
  end
  if rel.rvar == x and not rel.lset[x] then
    local ok, v = pcall(ENG.ev, rel.lhs, env)
    if ok and finiteVal(v) then return v, "direct" end
    return nil
  end
  local ok, v, mode, roots = pcall(numSolve, rel, x, env, kind)
  if ok then return v, mode, roots end
  return nil
end

-- substituted equation text ---------------------------------------------------
local function tokText(tokens, env, skip)
  local out = {}
  for i, t in ipairs(tokens) do
    local s
    if t.k == "i" then
      local v = env[t.v]
      local sk = (type(skip) == "table") and skip[t.v] or (skip == t.v)
      if v ~= nil and not sk then
        s = U.num(v)
        if v < 0 then s = "(" .. s .. ")" end
      else s = t.v end
    elseif t.k == "n" then s = t.s
    else s = t.v end
    if (t.v == "+" or t.v == "-") and t.k == "o" then
      local p = tokens[i - 1]
      local binary = p and (p.k ~= "o" or p.v == ")")
      if binary then s = " " .. s .. " " end
    end
    out[#out + 1] = s
  end
  return table.concat(out)
end
ENG.tokText = tokText

-- joint solve of two unknowns from two relations (Newton, finite-difference Jacobian) --
function ENG.joint(rels, known, D)
  local cand = {}
  for _, r in ipairs(rels) do
    if not r.fallback then
    local unk = {}
    for _, v in ipairs(r.vars) do if known[v] == nil then unk[#unk + 1] = v end end
    if #unk >= 1 and #unk <= 2 then cand[#cand + 1] = { r = r, unk = unk } end
    end
  end
  for i = 1, #cand do
    for j = i + 1, #cand do
      local set, list = {}, {}
      for _, c in ipairs({ cand[i], cand[j] }) do
        for _, v in ipairs(c.unk) do if not set[v] then set[v] = true; list[#list + 1] = v end end
      end
      if #list == 2 then
        local ra, rb = cand[i].r, cand[j].r
        local u1, u2 = list[1], list[2]
        local env = {}
        for k, v in pairs(known) do env[k] = v end
        local function F(x, y)
          env[u1], env[u2] = x, y
          local ok1, a1 = pcall(ENG.ev, ra.lhs, env)
          local ok2, a2 = pcall(ENG.ev, ra.rhs, env)
          local ok3, b1 = pcall(ENG.ev, rb.lhs, env)
          local ok4, b2 = pcall(ENG.ev, rb.rhs, env)
          if not (ok1 and ok2 and ok3 and ok4) then return nil end
          local f1, f2 = a1 - a2, b1 - b2
          if not (U.isNum(f1) and U.isNum(f2)) then return nil end
          return f1, f2
        end
        local starts = { { 1, 1 }, { 0.5, 0.5 }, { 10, 10 }, { 100, 1 }, { 1, 100 }, { 1000, 10 } }
        for _, st in ipairs(starts) do
          local x, y = st[1], st[2]
          local good = false
          for _ = 1, 60 do
            local f1, f2 = F(x, y)
            if not f1 then break end
            local hx, hy = math.max(1e-6, math.abs(x) * 1e-6), math.max(1e-6, math.abs(y) * 1e-6)
            local a1, a2 = F(x + hx, y)
            local b1, b2 = F(x, y + hy)
            if not (a1 and b1) then break end
            local j11, j21 = (a1 - f1) / hx, (a2 - f2) / hx
            local j12, j22 = (b1 - f1) / hy, (b2 - f2) / hy
            local det = j11 * j22 - j12 * j21
            if math.abs(det) < 1e-14 then break end
            local dx = (f1 * j22 - f2 * j12) / det
            local dy = (j11 * f2 - j21 * f1) / det
            x, y = x - dx, y - dy
            if math.abs(dx) < 1e-12 * (1 + math.abs(x)) and math.abs(dy) < 1e-12 * (1 + math.abs(y)) then good = true break end
          end
          if good then
            local f1, f2 = F(x, y)
            local k1 = D.by[u1] and D.by[u1].kind or "any"
            local k2 = D.by[u2] and D.by[u2].kind or "any"
            if f1 and math.abs(f1) < 1e-7 * (1 + math.abs(x)) and math.abs(f2) < 1e-7 * (1 + math.abs(y))
               and ENG.okKind(k1, x) and ENG.okKind(k2, y) then
              local vars, seen = {}, {}
              for _, rr in ipairs({ ra, rb }) do
                for _, v in ipairs(rr.vars) do if not seen[v] then seen[v] = true; vars[#vars + 1] = v end end
              end
              local pr = { id = "joint", name = "two equations solved together", eq = ra.eq .. "   and   " .. rb.eq,
                           vars = vars, joint = { ra, rb }, lset = {}, rset = {}, unk = { u1, u2 } }
              return { [u1] = x, [u2] = y }, pr
            end
          end
        end
      end
    end
  end
  return nil
end

-- forward chaining ----------------------------------------------------------------
-- given: name -> number.  Returns res = { known, how, steps, warn, assumed }
function ENG.run(dom, given)
  local D = ENG.dom[dom]
  local rels = ENG.relsFor(dom)
  local known, how, steps, warn = {}, {}, {}, {}
  for k, v in pairs(given) do
    local vi=D.by[k]
    if vi and not ENG.okKind(vi.kind,v) then
      return {known={},how={},steps={},warn={k.." is outside the economic domain"},dom=dom}
    end
    known[k] = v; how[k] = { given = true }
  end
  for _, v in ipairs(D.vars) do
    local skip = false
    if D.dropDef and D.dropDef[v.name] then
      for _, w in ipairs(D.dropDef[v.name]) do if given[w] ~= nil then skip = true end end
    end
    if v.def ~= nil and known[v.name] == nil and not skip then known[v.name] = v.def; how[v.name] = { default = true } end
  end
  for round = 1, 40 do
    local new, order = {}, {}
    for _, r in ipairs(rels) do
      local unk, cnt = nil, 0
      for _, v in ipairs(r.vars) do
        if known[v] == nil then cnt = cnt + 1; unk = v; if cnt > 1 then break end end
      end
      if cnt == 1 and not new[unk] and not r.fallback then
        local kind = D.by[unk] and D.by[unk].kind or "any"
        local val, mode, roots = ENG.solveFor(r, unk, known, kind)
        if val ~= nil and ENG.okKind(kind, val) then
          new[unk] = { val = val, rel = r, mode = mode, roots = roots, round = round }
          order[#order + 1] = unk
        elseif mode and mode:find("multiple",1,true) then
          local msg=unk..": multiple admissible roots; specify an economic restriction."
          local seen=false
          for _,w in ipairs(warn) do if w==msg then seen=true end end
          if not seen then warn[#warn+1]=msg end
        end
      end
    end
    if #order == 0 then
      local jv, jr = ENG.joint(rels, known, D)
      if jv then
        for _, u in ipairs(jr.unk) do
          new[u] = { val = jv[u], rel = jr, mode = "joint", round = round }
          order[#order + 1] = u
        end
      else
        for _, r in ipairs(rels) do
          if r.fallback then
            local unk, cnt = nil, 0
            for _, v in ipairs(r.vars) do
              if known[v] == nil then cnt = cnt + 1; unk = v end
            end
            if cnt == 1 then
              local val, mode = ENG.solveFor(r, unk, known, "any")
              if val ~= nil then
                new[unk] = { val = val, rel = r, mode = mode, round = round, assumed = true }
                order[#order + 1] = unk
                break
              end
            end
          end
        end
        if #order == 0 then break end
      end
    end
    for _, u in ipairs(order) do
      local nv = new[u]
      known[u] = nv.val
      steps[#steps + 1] = { var = u, val = nv.val, rel = nv.rel, mode = nv.mode, roots = nv.roots, round = round, assumed = nv.assumed }
      how[u] = { step = #steps }
    end
  end
  -- consistency of fully known hard relations
  for _, r in ipairs(rels) do
    if not r.soft then
      local all = true
      for _, v in ipairs(r.vars) do if known[v] == nil then all = false break end end
      if all then
        local ok, a = pcall(ENG.ev, r.lhs, known)
        local ok2, b = pcall(ENG.ev, r.rhs, known)
        if ok and ok2 and U.isNum(a) and U.isNum(b) then
          local scale = math.max(math.abs(a), math.abs(b), 1e-9)
          if math.abs(a - b) > 0.02 * scale and math.abs(a - b) > 1e-6 then
            -- only a conflict if both sides come from givens/steps not derived from this relation
            local derivedHere = false
            for _, s in ipairs(steps) do if s.rel == r then derivedHere = true break end end
            if not derivedHere then
              warn[#warn + 1] = "Your numbers do not fit '" .. r.name .. "' (" .. r.eq .. "): " .. U.num(a) .. " vs " .. U.num(b) .. "."
            end
          end
        end
      end
    end
  end
  return { known = known, how = how, steps = steps, warn = warn, dom = dom }
end

-- which variables does a derivation of v rely on (steps pruned) ------------------
function ENG.need(res, v, stepsOut, givenOut, seen)
  seen = seen or {}
  if seen[v] then return end
  seen[v] = true
  local h = res.how[v]
  if not h then return end
  if h.given or h.default then givenOut[#givenOut + 1] = v return end
  local st = res.steps[h.step]
  for _, w in ipairs(st.rel.vars) do
    if w ~= v then ENG.need(res, w, stepsOut, givenOut, seen) end
  end
  for _, q in ipairs(stepsOut) do if q == h.step then return end end
  stepsOut[#stepsOut + 1] = h.step
end

-- can we get target if we additionally learn one of the unknown variables? ----------
function ENG.suggest(dom, given, target)
  local D = ENG.dom[dom]
  local out = {}
  for _, v in ipairs(D.vars) do
    if given[v.name] == nil and v.name ~= target then
      local g2 = {}
      for k, x in pairs(given) do g2[k] = x end
      g2[v.name] = (v.kind == "unit") and 0.3 or 2
      local r = ENG.run(dom, g2)
      if r.known[target] ~= nil then out[#out + 1] = v.name end
    end
  end
  return out
end

-- notes attached to particular derived variables ---------------------------------------
ENG.notes = {}

-- write a full derivation for the target variables into R --------------------------------
function ENG.report(R, dom, given, res, targets)
  local D = ENG.dom[dom]
  local function label(v)
    local vi = D.by[v]
    return v .. ((vi and vi.desc ~= "") and (" (" .. vi.desc .. ")") or "")
  end
  local shownAny = false
  for _, tg in ipairs(targets) do
    if res.known[tg] ~= nil then
      shownAny = true
      local steps, gv = {}, {}
      ENG.need(res, tg, steps, gv)
      table.sort(steps)
      R.card("FIND " .. tg)
      if #gv > 0 then
        local parts = {}
        for _, g in ipairs(gv) do
          local h = res.how[g]
          parts[#parts + 1] = g .. "=" .. U.num(res.known[g]) .. (h.default and " (assumed)" or "")
        end
        R.p("Uses: " .. table.concat(parts, ", "))
      end
      for i, si in ipairs(steps) do
        local st = steps[i] and res.steps[si]
        R.f(st.rel.name .. ":  " .. st.rel.eq)
        local env = res.known
        local rel = st.rel
        if rel.joint then
          local sk = {}
          for _, u in ipairs(rel.unk) do sk[u] = true end
          R.p("Two unknowns appear in both equations, so solve them together:")
          for _, rr in ipairs(rel.joint) do R.b(tokText(rr.lt, env, sk) .. " = " .. tokText(rr.rt, env, sk)) end
          local parts = {}
          for _, u in ipairs(rel.unk) do parts[#parts + 1] = u .. " = " .. U.num(env[u]) end
          if i == #steps then R.a(table.concat(parts, ",  ")) else R.b(table.concat(parts, ",  ")) end
        else
        if st.mode == "direct" then
          local other = (rel.lvar == st.var and not rel.rset[st.var]) and rel.rt or rel.lt
          R.p(st.var .. " = " .. tokText(other, env, st.var))
        else
          R.p(tokText(rel.lt, env, st.var) .. " = " .. tokText(rel.rt, env, st.var))
        end
        local line = st.var .. " = " .. U.num(st.val)
        local vk = D.by[st.var]
        if vk and (vk.kind == "unit" or vk.kind == "ratio" or vk.kind == "rate") then line = line .. "  (" .. U.pd(st.val) .. ")" end
        if (st.mode == "num") and st.roots and #st.roots > 1 then
          local alt = {}
          for k = 2, math.min(3, #st.roots) do alt[#alt + 1] = U.num(st.roots[k]) end
          line = line .. "   (other root: " .. table.concat(alt, ", ") .. ")"
        end
        if i == #steps then R.a(line) else R.b(line) end
        local nt = ENG.notes[st.var]
        if nt then local m = nt(st.val, env); if m then R.k(m) end end
        end
      end
      if #steps == 0 then R.a(tg .. " = " .. U.num(res.known[tg]) .. "  (given)") end
    end
  end
  return shownAny
end

-- list of every variable found, grouped as 'given' and 'derived' ---------------------------
function ENG.summary(R, dom, res, skip)
  local D = ENG.dom[dom]
  local rows = {}
  for _, v in ipairs(D.vars) do
    local h = res.how[v.name]
    if h and h.step and not (skip and skip[v.name]) and v.kind ~= "sw" then
      local tx = U.num(res.known[v.name])
      if v.kind == "unit" or v.kind == "ratio" or v.kind == "rate" then tx = tx .. " (" .. U.pd(res.known[v.name]) .. ")" end
      rows[#rows + 1] = { v.name .. "  " .. v.desc, tx }
    end
  end
  if #rows > 0 then
    R.card("EVERYTHING ELSE I COULD WORK OUT")
    for _, r in ipairs(rows) do R.t({ r[1], r[2] }) end
  end
end

----------------------------------------------------------------------
-- 5. SOLVER FRAMEWORK (result builder + helpers)
----------------------------------------------------------------------
local SOLVERS, GRAPHS, SCN = {}, {}, {}
local nm, pd = U.num, U.pd

local function newR()
  local R = { items = {} }
  local function add(k, s, extra)
    local it = { k = k, s = s }
    if extra then for a, b in pairs(extra) do it[a] = b end end
    R.items[#R.items + 1] = it
  end
  function R.card(s) add("card", s) end
  function R.p(s) add("p", s) end
  function R.b(s) add("b", s) end
  function R.f(s) add("f", s) end
  function R.a(s) add("ans", s) end
  function R.t(cells, hdr) add("t", "", { cells = cells, hdr = hdr }) end
  function R.w(s) add("w", "CHECK: " .. s) end
  function R.k(s) add("k", "NOTE: " .. s) end
  return R
end

local function bad(x) return x == nil or x ~= x or x == math.huge or x == -math.huge end
local function sgn(x) if x > 1e-12 then return "UP" elseif x < -1e-12 then return "DOWN" else return "no change" end end
local function chg(a, b)   -- percent change text
  if bad(a) or bad(b) or a == 0 then return "-" end
  return U.fmt((b / a - 1) * 100, 2) .. "%"
end
local function yrLabel(v, t)
  if v.y0 then return tostring(math.floor(v.y0 + 0.5) + t) end
  return "t=" .. t
end
-- pick rows to display from 0..N
local function pickRows(N)
  if N <= 15 then
    local r = {}
    for t = 0, N do r[#r + 1] = t end
    return r
  end
  local want, r = { 0, 1, 2, 3, 4, 5, 10, 15, 20, 25, 30, 40, 50, 60, 80, 100 }, {}
  for _, t in ipairs(want) do if t < N then r[#r + 1] = t end end
  r[#r + 1] = N
  return r
end
local function rateList(R, items)   -- "Rates read as: s=25%, d=10%"
  local parts = {}
  for i = 1, #items, 2 do
    if items[i + 1] ~= nil then parts[#parts + 1] = items[i] .. "=" .. pd(items[i + 1]) end
  end
  if #parts > 0 then R.p("Rates read as: " .. table.concat(parts, ", ")) end
end
local function bisectF(fn, lo, hi, it)
  local flo, fhi = fn(lo), fn(hi)
  if bad(flo) or bad(fhi) or flo * fhi > 0 then return nil end
  for _ = 1, (it or 100) do
    local mid = (lo + hi) / 2
    local fm = fn(mid)
    if bad(fm) then return nil end
    if flo * fm <= 0 then hi = mid else lo = mid; flo = fm end
  end
  return (lo + hi) / 2
end

----------------------------------------------------------------------
-- 3b. CONTENT: sheet domains for the Exam-3 unit (Ch 9-12 + PS5/PS6)
--     ENG.defDomain(id, title, {"name|description|kind|default|alias1,alias2"})
--     kinds: any, pos, nn, unit (0..1, typed >=1 = percent), rate (> -1, typed >=1 = percent), sw (switch)
--     ENG.R(id, "dom", "Name", "lhs = rhs", {soft=true})   soft = used but never reported as a conflict
--     Every relation here comes from the course material (source tag in the comment).
----------------------------------------------------------------------

-- Money.pptx 36-57, Chapter10 10.7, PS5 Q3-Q4 ----------------------------------------------
ENG.defDomain("money", "Money supply & multiplier", {
  "cu|currency-deposit ratio CU/DEP|ratio||currency ratio,currency-deposit ratio,currency deposit ratio,currency to deposit ratio,cu",
  "res|reserve-deposit ratio RES/DEP|unit||reserve ratio,reserve-deposit ratio,reserve deposit ratio,reserve to deposit ratio,reserve requirement,res",
  "BASE|monetary base (CU + RES)|nn||monetary base,base money,high-powered money,base",
  "M|money supply (CU + DEP)|nn||money supply,quantity of money,stock of money,money stock,total money",
  "CU|currency held by the nonbank public|nn||currency held by the public,currency held by the nonbank public,currency in the hands of the public,public holds currency,currency",
  "DEP|bank deposits|nn||bank deposits,deposits,checking deposits,deposit",
  "RES|bank reserves|nn||bank reserves,reserves,total reserves",
  "VAULT|vault cash (currency held by banks)|nn||vault cash,currency held by banks,cash in bank vaults",
  "DDI|deposits of banks at the central bank|nn||deposits of banks at the central bank,deposits of banks at the fed,deposits by depositary institutions at the central bank,deposits by depository institutions at the central bank,deposits held at the central bank,deposits at the central bank,deposits of depositary institutions,deposits of depository institutions,deposits at the fed,banks deposits at the central bank,deposits at central bank,deposits at the central bank by banks,deposits by banks at the central bank,reserves at the central bank,reserves at the fed,deposits with the central bank",
  "mm|money multiplier (cu+1)/(cu+res)|pos||money multiplier,multiplier,mm",
})
ENG.R("m1", "money", "Money", "M = CU + DEP")
ENG.R("m2", "money", "Monetary base", "BASE = CU + RES")
ENG.R("m3", "money", "Reserves", "RES = VAULT + DDI")
ENG.R("m4", "money", "Currency ratio", "cu = CU / DEP")
ENG.R("m5", "money", "Reserve ratio", "res = RES / DEP")
ENG.R("m6", "money", "Money multiplier", "mm = (cu + 1) / (cu + res)")
ENG.R("m7", "money", "Money from the base", "M = mm * BASE")
ENG.R("m8", "money", "Base per dollar of deposits", "BASE = (cu + res) * DEP")
ENG.R("m9", "money", "Money per dollar of deposits", "M = (1 + cu) * DEP")

-- Money.pptx 7-32, Chapter10 10.3-10.5, PS5 Q5-Q7 ----------------------------------------
ENG.defDomain("mdem", "Money demand, velocity, inflation", {
  "Md|nominal money demand|nn||nominal money demand,money demand,demand for money,nominal demand for money,md",
  "M|nominal money supply|nn||money supply,nominal money supply,quantity of money,stock of money,money stock,money",
  "P|price level|pos||price level,nominal price,prices,price,p",
  "Y|real income / output|pos||real income,income,real output,output,real gdp,gdp,production",
  "i|nominal interest rate|rate||nominal interest rate,nominal rate,interest rate,nominal interest,i",
  "r|real interest rate|rate||real interest rate,real rate,real interest,r",
  "pie|expected inflation|rate||expected inflation,expected inflation rate,anticipated inflation,expected rate of inflation",
  "L|real money demand L(Y,i)|nn||real money demand,real demand for money,real money balances,real balances,real money",
  "L0|real demand: intercept|any||money demand intercept",
  "LY|real demand: coefficient on Y|any||income coefficient",
  "Li|real demand: coefficient on i (positive = falls with i)|any||interest coefficient",
  "V|velocity of money PY/M|pos||velocity,velocity of money,v",
  "k|k = 1/V (real money demand per unit of income)|pos||k",
  "etaY|income elasticity of real money demand|any||income elasticity,income elasticity of money demand,income elasticity of real money demand,etay",
  "etai|interest-rate elasticity of real money demand|any||interest elasticity,interest rate elasticity,interest rate elasticity of money demand,interest elasticity of money demand,etai",
  "gM|growth rate of money|rate||money growth,growth of the money supply,money supply growth,growth rate of money,growth rate of the money supply,rate of money growth,growth of money",
  "gP|inflation (growth of P)|rate||domestic inflation,inflation,inflation rate,rate of inflation,price growth,growth of prices,change in the price level,percentage change in the price level,price level change",
  "gY|growth of real income|rate||real income growth,income growth,output growth,real growth,real gdp growth,gdp growth,growth of real gdp,growth of real income,growth of output,growth rate of output,growth rate of real income",
  "gi|growth of the nominal interest rate (di/i)|rate||growth of the interest rate,growth rate of the interest rate,percentage change in the nominal interest rate,percent change in the nominal interest rate,interest rate growth",
  "gV|growth of velocity|rate||change in velocity,velocity growth,growth of velocity,percentage change in velocity,percent change in velocity",
  "gL|growth of real money demand|rate||growth of real money demand",
  "M0|money supply before|nn||",
  "M1|money supply after|nn||",
  "P0|price level before|pos||",
  "P1|price level after|pos||",
  "Y0|real income before|pos||",
  "Y1|real income after|pos||",
  "i0|nominal interest before|rate||",
  "i1|nominal interest after|rate||",
  "r0|real interest before|rate||",
  "r1|real interest after|rate||",
})
ENG.R("d1", "mdem", "Fisher: nominal rate", "i = r + pie")
ENG.R("d2", "mdem", "Real demand function", "L = L0 + LY * Y - Li * i")
ENG.R("d3", "mdem", "Nominal money demand", "Md = P * L")
ENG.R("d4", "mdem", "Equilibrium: demand = supply", "M = Md", { soft = true, fallback = true })
ENG.R("d5", "mdem", "Velocity", "V = P * Y / M")
ENG.R("d6", "mdem", "Quantity theory k", "k = 1 / V")
ENG.R("d7", "mdem", "Growth of real money demand", "gL = etaY * gY + etai * gi")
ENG.R("d7b", "mdem", "Growth of real money demand if the interest rate is constant (assumed)", "gL = etaY * gY", { fallback = true, soft = true })
ENG.R("d8", "mdem", "Money growth, inflation (M = P L)", "gM = gP + gL")
ENG.R("d9", "mdem", "Growth of velocity", "gV = gP + gY - gM")
ENG.R("d10", "mdem", "Money growth from levels", "gM = M1 / M0 - 1")
ENG.R("d11", "mdem", "Inflation from price levels", "gP = P1 / P0 - 1")
ENG.R("d12", "mdem", "Income growth from levels", "gY = Y1 / Y0 - 1")
ENG.R("d13", "mdem", "Interest growth from levels", "gi = i1 / i0 - 1")
ENG.R("d14", "mdem", "Fisher before", "i0 = r0 + pie")
ENG.R("d15", "mdem", "Fisher after", "i1 = r1 + pie")
ENG.R("d17", "mdem", "Long run: expected inflation equals actual inflation (assumed)", "pie = gP", { fallback = true, soft = true })
ENG.R("d16", "mdem", "Long run: the nominal interest rate is constant (assumed)", "gi = 0", { fallback = true, soft = true })

-- Money.pptx 13-14, 21-22, Chapter10 10.4 and exercise 2-3 ------------------------------------
ENG.defDomain("cash", "Cash holding & velocity (payment frequency)", {
  "Sp|spending needs per month|pos||spending,spending needs,monthly spending",
  "n|bank trips per month|pos||trips,trips to the bank,withdrawals,visits to the bank,times per month,times a month,times each month,times per year,times a year,trips per month,bank trips,times,go to the bank,goes to the bank",
  "W|withdrawal per trip|nn||withdrawal,withdrawal per trip,amount withdrawn",
  "AH|average cash holding (W/2)|nn||average cash holding,average cash,average money holding,average holding",
  "Wg|each payment (wage)|pos||paid,is paid,are paid,wage payment,payment,paycheck,wage",
  "np|payments per year|pos||payments per year,paychecks per year,payments a year,paychecks a year,pay periods per year,payments each year",
  "Inc|annual income|pos||annual income,income,nominal gdp",
  "Vc|velocity = income / stock of cash|pos||velocity,velocity of money",
})
ENG.R("c1", "cash", "Withdrawal per trip", "W = Sp / n")
ENG.R("c2", "cash", "Average holding", "AH = W / 2")
ENG.R("c3", "cash", "Income from payments", "Inc = Wg * np")
ENG.R("c4", "cash", "Velocity (stock of cash = one payment)", "Vc = Inc / Wg")

-- ExchangeRateMarket1 4-14, 19; Chapter11 11.1; PS6 Q1; Chapter12 ex 9 -------------------------------
ENG.defDomain("fxm", "Foreign-currency market (spot) & peg", {
  "Da|demand intercept (Qd = Da - Db e)|any||demand intercept",
  "Db|demand slope|nn||demand slope",
  "Sa|supply intercept (Qs = Sa + Sb e)|any||supply intercept",
  "Sb|supply slope|any||supply slope",
  "e|exchange rate (price of the base currency)|pos||exchange rate,nominal exchange rate,price of the currency,e",
  "Q|equilibrium quantity of base currency|nn||quantity traded,quantity of the base currency,equilibrium quantity,quantity of pounds traded,quantity of currency traded",
  "Val|value traded in the other currency (e Q)|nn||value traded,quantity of dollars traded,quantity of the other currency,amount of the other currency traded",
  "einv|exchange rate with the other currency as base (1/e)|pos||inverse exchange rate,reciprocal exchange rate",
  "ep|pegged exchange rate|pos||peg,pegged rate,pegged exchange rate,target exchange rate,fixed exchange rate",
  "Qdp|quantity demanded at the peg|nn||demand at the peg",
  "Qsp|quantity supplied at the peg|nn||supply at the peg",
  "XS|excess supply of base currency at the peg (Qs - Qd)|any||excess supply at the peg",
  "IV|central bank PURCHASE of base currency (negative = sale)|any||intervention,central bank purchase of the base currency,amount the central bank must buy",
  "IVo|... in the other currency (IV x ep)|any||intervention in the other currency",
})
ENG.R("f1", "fxm", "Demand = quantity traded", "Q = Da - Db * e")
ENG.R("f2", "fxm", "Supply = quantity traded", "Q = Sa + Sb * e")
ENG.R("f3", "fxm", "Value traded", "Val = e * Q")
ENG.R("f4", "fxm", "Inverse rate", "einv = 1 / e")
ENG.R("f5", "fxm", "Demand at the peg", "Qdp = Da - Db * ep")
ENG.R("f6", "fxm", "Supply at the peg", "Qsp = Sa + Sb * ep")
ENG.R("f7", "fxm", "Excess supply at the peg", "XS = Qsp - Qdp")
ENG.R("f8", "fxm", "Central bank purchase", "IV = XS")
ENG.R("f9", "fxm", "Intervention in the other currency", "IVo = IV * ep")

-- ExchangeRateMarket1 22-31, Chapter11 11.3, PS6 Q2-Q3 ---------------------------------------------
ENG.defDomain("ppp", "Real exchange rate & PPP", {
  "e|nominal rate e_nom: foreign currency per 1 domestic|pos||nominal exchange rate,exchange rate,spot rate,enom,e",
  "P|domestic price (domestic currency)|pos||domestic price,price in the domestic country,domestic price level,price at home,home price,price of the domestic good,price in the united states,us price,price in the us",
  "Pf|foreign price (foreign currency)|pos||foreign price,foreign price level,foreign prices,foreign,price abroad,price of the foreign good,price in the foreign country,pfor",
  "RER|real exchange rate e P / Pf|pos||real exchange rate,rer",
  "ov|overvaluation (+) / undervaluation (-) = RER - 1|any||overvaluation,undervaluation,over valuation,under valuation,valuation",
  "eppp|exchange rate implied by PPP (Pf / P)|pos||ppp exchange rate,exchange rate implied by ppp,ppp rate",
  "ge|% change in e_nom (domestic currency appreciation)|rate||exchange rate change,change of the exchange rate,rate of change of the exchange rate,percentage change in the exchange rate,percent change in the exchange rate,appreciation rate,change in the nominal exchange rate,percentage change in the nominal exchange rate,nominal appreciation,change in e",
  "pi|domestic inflation|rate||domestic inflation,domestic inflation rate,inflation at home,inflation in the domestic country,home inflation",
  "pif|foreign inflation|rate||foreign inflation,foreign inflation rate,inflation abroad,inflation in the foreign country",
  "gR|% change in the real exchange rate (+ = real appreciation)|rate||real appreciation,change in the real exchange rate,percentage change in the real exchange rate",
})
ENG.R("p1", "ppp", "Real exchange rate", "RER = e * P / Pf")
ENG.R("p2", "ppp", "PPP exchange rate", "eppp = Pf / P")
ENG.R("p3", "ppp", "Valuation", "ov = RER - 1")
ENG.R("p4", "ppp", "Change in the RER", "gR = ge + pi - pif")
ENG.R("p5", "ppp", "PPP: the real exchange rate does not change", "gR = 0", { soft = true })

-- ExchangeRateMarket2 4-5, Chapter12 12.1 (eq. 12.1) -------------------------------------------------
ENG.defDomain("nex", "Net exports & J-curve", {
  "QEX|quantity exported|nn||quantity exported,exports quantity",
  "QIM|quantity imported|nn||quantity imported,imports quantity",
  "P|price of exports (domestic currency)|pos||domestic price,price of exports,price of domestic goods",
  "Pf|price of imports (foreign currency)|pos||foreign price,price of imports,price of foreign goods,pfor",
  "e|e_nom: foreign currency per 1 domestic|pos||nominal exchange rate,exchange rate,enom,e",
  "EXV|value of exports (domestic currency)|nn||value of exports",
  "IMV|value of imports (domestic currency)|nn||value of imports",
  "NEX|net exports (trade balance)|any||net exports,trade balance",
})
ENG.R("x1", "nex", "Value of exports", "EXV = QEX * P")
ENG.R("x2", "nex", "Value of imports", "IMV = QIM * Pf / e")
ENG.R("x3", "nex", "Net exports (12.1)", "NEX = EXV - IMV")

-- Chapter11 11.1-11.2 (arbitrage, hedging, speculation) -------------------------------------------------
ENG.defDomain("fwd", "Arbitrage, forward & speculation", {
  "e1|price of the currency in market 1 (buy here)|pos||price in london,price in the first market,rate in london",
  "e2|price of the currency in market 2 (sell here)|pos||price in new york,price in the second market,rate in new york",
  "Qa|units bought and resold|pos||units traded,quantity",
  "parb|arbitrage profit per unit|any||profit per unit",
  "profA|arbitrage profit|any||arbitrage profit,profit",
  "F|forward rate|pos||forward rate,forward exchange rate",
  "Se|expected future spot rate|pos||expected spot rate,expected future spot rate,predicted spot rate,expected spot rate next year,spot rate next year,expect the spot rate next year to be,expect that the spot rate next year will be,spot rate next year will be,expected spot rate later,expect the spot rate in one year to be,expect that the spot rate in one year will be,spot rate in one year will be,spot rate in one year to be,expect the spot exchange rate in one year to be,future spot rate,spot rate in one year,spot rate one year from now,expect the spot rate,spot exchange rate will be,spot rate will be,spot rate to be,expected spot exchange rate",
  "Qf|units bought forward|pos||units,quantity forward",
  "pu|profit per unit from buying forward (Se - F)|any||speculative profit per unit",
  "prof|speculative profit if the forecast is right|any||speculative profit",
})
ENG.R("w1", "fwd", "Arbitrage margin", "parb = e2 - e1")
ENG.R("w2", "fwd", "Arbitrage profit", "profA = parb * Qa")
ENG.R("w3", "fwd", "Forward profit per unit", "pu = Se - F")
ENG.R("w4", "fwd", "Speculative profit", "prof = pu * Qf")

-- BusinessCycle.pptx 15-32, Chapter9 9.2, 9.4, 9.5; PS5 Q2 -----------------------------------------------
ENG.defDomain("ad", "AD, SRAS & price level", {
  "a|AD intercept|any||ad intercept",
  "b|AD slope on P (AD = a - b P)|nn|0|ad slope",
  "c|AD coefficient on real money (c M/P)|nn|0|coefficient on real money,real money coefficient",
  "M|money supply|nn|0|money supply,quantity of money",
  "P|price level (period t)|pos||price level,price,prices,nominal price,p",
  "AD|aggregate demand|any||aggregate demand,ad,demand",
  "Y|output|any||output,production,equilibrium output,y",
  "Yb|full-employment output (Ybar)|pos||full employment output,full-employment output,natural output,potential output,ybar",
  "gap|output gap Y - Ybar|any||output gap,gap",
  "lr|long-run switch: 1 = output is at full employment|sw|0|",
  "lam|price adjustment speed (Pt+1 = Pt + lam (Yt - Ybar))|nn||adjustment speed,lambda,price adjustment",
  "Pn|price next period|pos||price next period,next period price,next price",
  "Pe|expected price|pos||expected price,expected price level",
  "bs|SRAS slope (Y = Ybar + bs (P - Pe))|nn||sras slope,supply slope",
})
ENG.dom.ad.dropDef = { M = { "c" } }
ENG.R("a1", "ad", "Aggregate demand", "AD = a - b * P + c * M / P")
ENG.R("a2", "ad", "Production = demand (short run)", "Y = AD")
ENG.R("a2b", "ad", "Production = demand (substituted)", "Y = a - b * P + c * M / P")
ENG.R("a3", "ad", "Long run: output at full employment", "lr * (Y - Yb) = 0", { soft = true })
ENG.R("a4", "ad", "Output gap", "gap = Y - Yb")
ENG.R("a5", "ad", "Price adjustment (SRAS)", "Pn = P + lam * (Y - Yb)")
ENG.R("a6", "ad", "SRAS with expected price", "Y = Yb + bs * (P - Pe)")

-- PS5 Q1 -------------------------------------------------------------------------------------------------
ENG.defDomain("labm", "Labor market & productivity", {
  "A|productivity|pos||productivity,tfp,a",
  "a1|production: coefficient on N (Y = A(a1 N - a2 N^2))|pos||",
  "a2|production: coefficient on N^2|pos||",
  "Sa|labor supply intercept (N = Sa + Sb w)|any||labor supply intercept",
  "Sb|labor supply slope|nn||labor supply slope",
  "N|hours worked / employment|pos||hours worked,hours,employment,labor,n",
  "w|wage rate|pos||wage rate,wage,w",
  "MPN|marginal product of labor A(a1 - 2 a2 N)|any||marginal product of labor,mpn",
  "Y|output|nn||output,equilibrium output,y",
})
ENG.R("l1", "labm", "Marginal product of labor", "MPN = A * (a1 - 2 * a2 * N)")
ENG.R("l2", "labm", "Labor demand: w = MPN", "w = MPN")
ENG.R("l3", "labm", "Labor supply = hours", "N = Sa + Sb * w")
ENG.R("l5", "labm", "Labor demand (w = MPN substituted)", "w = A * (a1 - 2 * a2 * N)")
ENG.R("l4", "labm", "Production function", "Y = A * (a1 * N - a2 * N ^ 2)")

-- PS6 Q5-Q6, Chapter 9 (goods market), Chapter 10 (money market) -----------------------------------------------
ENG.defDomain("gmk", "Goods & money markets (open economy)", {
  "c0|C intercept|any|0|consumption intercept",
  "cY|C slope on Y|nn|0|marginal propensity to consume,mpc",
  "cr|C response to r (C = ... - cr r)|nn|0|",
  "i0|I intercept|any|0|investment intercept",
  "ir|I response to r (I = i0 - ir r)|nn|0|",
  "G|government purchases|nn|0|government purchases,government spending,government expenditure",
  "x0|NX intercept|any|0|net exports intercept",
  "xY|NX slope on Y (NX = ... - xY Y)|nn|0|",
  "xr|NX response to r|nn|0|",
  "xR|NX response to the real exchange rate R|nn|0|",
  "R0|real exchange rate intercept (R = R0 + Rr r)|any|0|",
  "Rr|real exchange rate response to r|nn|0|",
  "m0|real money demand intercept|any|0|",
  "mY|real money demand slope on Y|nn|0|",
  "mr|real money demand response to r|nn|0|",
  "M|money supply|nn||money supply",
  "P|price level|pos||price level,price,prices,nominal price,p",
  "Yb|full-employment output (Ybar)|pos||full employment output,full-employment output,ybar",
  "Y|output|pos||output,real output,income,equilibrium output,y",
  "r|real interest rate|any||real interest rate,interest rate,r",
  "C|consumption|any||consumption",
  "I|investment|any||investment",
  "NX|net exports|any||net exports",
  "R|real exchange rate|any||real exchange rate",
  "L|real money demand|any||real money demand",
})
ENG.R("g1", "gmk", "Consumption", "C = c0 + cY * Y - cr * r")
ENG.R("g2", "gmk", "Investment", "I = i0 - ir * r")
ENG.R("g3", "gmk", "Real exchange rate", "R = R0 + Rr * r")
ENG.R("g4", "gmk", "Net exports", "NX = x0 - xY * Y - xr * r - xR * R")
ENG.R("g5", "gmk", "Goods market (C, I, NX substituted)",
  "Y = c0 + cY * Y - cr * r + i0 - ir * r + G + x0 - xY * Y - xr * r - xR * (R0 + Rr * r)")
ENG.R("g6", "gmk", "Goods market: Y = C + I + G + NX", "Y = C + I + G + NX")
ENG.R("g7", "gmk", "Real money demand", "L = m0 + mY * Y - mr * r")
ENG.R("g8", "gmk", "Money market M/P = L(Y,r) (substituted)", "M = P * (m0 + mY * Y - mr * r)")
ENG.R("g8b", "gmk", "Money market: M/P = L", "M = P * L")
ENG.R("g9", "gmk", "Long run: Y = Ybar", "lrg * (Y - Yb) = 0", { soft = true })

-- Chapter9 9.5-9.6, Chapter10 10.9 ----------------------------------------------------------------------------------
ENG.defDomain("phil", "Phillips curve, Okun & Taylor rule", {
  "pi|actual inflation|rate||actual inflation,inflation,inflation rate",
  "pie|expected inflation|rate||expected inflation,expected inflation rate",
  "h|Phillips curve slope|nn||phillips curve slope,slope",
  "u|unemployment rate|rate||unemployment rate,unemployment,actual unemployment rate,actual unemployment",
  "un|natural rate of unemployment|rate||natural rate of unemployment,natural rate,natural unemployment,ubar,u bar,natural rate of unemployment u",
  "Y|output|pos||output,real output",
  "Yb|full-employment output|pos||full employment output,full-employment output,ybar,potential output",
  "gapY|output gap (Y - Ybar)/Ybar|rate||output gap,percentage deviation of output,deviation of output from full employment,gap",
  "ok|Okun coefficient (text: 2)|nn|2|okun coefficient",
  "i|policy rate (Taylor rule)|rate||policy rate,nominal interest rate,interest rate,federal funds rate,target rate",
  "tc|Taylor intercept (text: 0.01)|rate|0.01|",
  "ty|Taylor weight on activity (text: 0.5)|any|0.5|",
  "tp|Taylor weight on inflation (text: 1.5)|any|1.5|",
  "yg|activity (GDP growth)|rate||gdp growth,output growth,economic activity,growth of gdp",
})
ENG.R("h1", "phil", "Augmented Phillips curve", "pi = pie - h * (u - un)")
ENG.R("h2", "phil", "Output gap", "gapY = (Y - Yb) / Yb")
ENG.R("h3", "phil", "Okun's law", "gapY = -ok * (u - un)")
ENG.R("h5", "phil", "Phillips curve in terms of the output gap (Okun substituted)", "pi = pie + h * gapY / ok")
ENG.R("h4", "phil", "Taylor rule", "i = tc + ty * yg + tp * pi")
ENG.R("h4b", "phil", "Taylor rule with the output gap as the activity measure (assumed)", "yg = gapY", { fallback = true, soft = true })

-- switch variables never show in the "assumed" or "also found" lists
ENG.dom.gmk.vars[#ENG.dom.gmk.vars + 1] = { name = "lrg", desc = "long-run switch: 1 = Y is at Ybar", kind = "sw", def = 0, aliases = {} }
ENG.dom.gmk.by.lrg = ENG.dom.gmk.vars[#ENG.dom.gmk.vars]

-- Shared: domains in the order shown on the Solvers list -----------------------------------------------
ENG.order = { "money", "mdem", "cash", "fxm", "ppp", "nex", "fwd", "ad", "labm", "gmk", "phil" }

----------------------------------------------------------------------
-- 5b. LABS: step-by-step solvers where a table or a sequence is the natural answer
--     (sheets are the main solver; labs cover dynamics, pegs, and shock sequences)
--     entry convention: numbers are typed as plain numbers; fractions like 1/3 are fine
----------------------------------------------------------------------
local ADM = {}   -- AD-AS model helpers (shared by the labs and by Ask)

-- price level at which AD(P) = Y   with   AD = a - b P + c M/P   (positive root)
function ADM.priceFor(a, b, c, M, Y)
  b, c, M = b or 0, c or 0, M or 0
  local k = a - Y
  if c * M == 0 then
    if b == 0 then return nil end
    return k / b
  end
  if b == 0 then
    if Y - a == 0 then return nil end
    local p = c * M / (Y - a)
    return p > 0 and p or nil
  end
  -- b P^2 - k P - c M = 0
  local disc = k * k + 4 * b * c * M
  if disc < 0 then return nil end
  return (k + math.sqrt(disc)) / (2 * b)
end

function ADM.demand(a, b, c, M, P) return a - (b or 0) * P + (c or 0) * (M or 0) / P end

-- text-model SRAS: Y = Yb + bs (P - Pe), AD = a + c M/P  -> positive root P
function ADM.expPrice(a, c, M, Yb, bs, Pe)
  local B = Yb - a - bs * Pe
  local disc = B * B + 4 * bs * c * M
  if disc < 0 then return nil end
  return (-B + math.sqrt(disc)) / (2 * bs)
end

local function dirWord(x, up, down, same)
  if x > 1e-9 then return up elseif x < -1e-9 then return down else return same or "no change" end
end

-- ============ AD-AS DYNAMIC PATH ==========================================================
local function adPathPS5(v, R)
  local N = math.floor((v.N or 5) + 0.5)
  if N < 1 or N > 60 then return "Periods must be 1 to 60.", "N" end
  local M0, M1 = v.M, v.M1 or v.M
  if v.lam < 0 then return "lambda cannot be negative.", "lam" end
  R.card("SETUP (BusinessCycle / PS5 Q2)")
  R.f("AD:  Yt = a + b (Mt / Pt)")
  R.f("SRAS:  Pt+1 = Pt + lambda (Yt - Ybar)")
  R.p("a=" .. nm(v.a) .. "  b=" .. nm(v.b) .. "  Ybar=" .. nm(v.Yb) .. "  lambda=" .. nm(v.lam) .. "  M=" .. nm(M0) .. (v.M1 and ("  ->  M=" .. nm(M1) .. " from t") or "") .. "  P0=" .. nm(v.P0))
  local plr = (v.Yb - v.a) ~= 0 and (v.b * M1 / (v.Yb - v.a)) or nil
  R.card("PATH")
  R.t({ "t", "M", "P(t)", "Y(t)", "P(t+1)" }, true)
  local P = v.P0
  local rows = {}
  for t = 0, N do
    local Y = v.a + v.b * M1 / P
    local Pn = P + v.lam * (Y - v.Yb)
    rows[t] = { P = P, Y = Y, Pn = Pn }
    R.t({ tostring(t), nm(M1), nm(P), nm(Y), nm(Pn) })
    P = Pn
  end
  if plr then
    R.p("Long-run price (Y = Ybar): P* = b M / (Ybar - a) = " .. nm(v.b) .. " x " .. nm(M1) .. " / (" .. nm(v.Yb) .. " - " .. nm(v.a) .. ") = " .. nm(plr))
  end
  local y0 = rows[0].Y
  if y0 > v.Yb + 1e-9 then R.a("Output starts above Ybar, so the price rises and Y falls back toward " .. nm(v.Yb))
  elseif y0 < v.Yb - 1e-9 then R.a("Output starts below Ybar, so the price falls and Y rises back toward " .. nm(v.Yb))
  else R.a("Output starts at Ybar: the price does not move and Y stays at " .. nm(v.Yb)) end
  R.k("Short run: P is fixed within the period (Pt is given), so output is whatever AD says. The price moves next period.")
  return nil
end

local function adPathExp(v, R)
  local N = math.floor((v.N or 5) + 0.5)
  if N < 1 or N > 60 then return "Periods must be 1 to 60.", "N" end
  local M0, M1 = v.M, v.M1 or v.M
  local plr0 = (v.Yb - v.a) ~= 0 and (v.c * M0 / (v.Yb - v.a)) or nil
  if not plr0 then return "Ybar must differ from a.", "Yb" end
  R.card("SETUP (Chapter 9, augmented Phillips curve)")
  R.f("AD:  Y = a + c (M / P)")
  R.f("SRAS:  Y = Ybar + bs (P - Pe)       next period: Pe = last period's P")
  local Pe = (v.Pe0 or plr0)
  R.p("a=" .. nm(v.a) .. "  c=" .. nm(v.c) .. "  Ybar=" .. nm(v.Yb) .. "  bs=" .. nm(v.bs) .. "  M: " .. nm(M0) .. " -> " .. nm(M1) .. "  first expected price Pe=" .. nm(Pe) .. (v.Pe0 and "" or " (the old long-run price)"))
  R.card("PATH")
  R.t({ "period", "Pe", "P", "Y" }, true)
  local P0 = Pe
  for t = 1, N do
    local P = ADM.expPrice(v.a, v.c, M1, v.Yb, v.bs, Pe)
    if not P then return "No positive price solves that period.", "bs" end
    local Y = v.Yb + v.bs * (P - Pe)
    R.t({ tostring(t), nm(Pe), nm(P), nm(Y) })
    Pe = P
  end
  local plr = v.c * M1 / (v.Yb - v.a)
  R.p("Long run: Y = Ybar and P = c M / (Ybar - a) = " .. nm(plr))
  R.a("A surprise change in M moves output away from Ybar only until expectations catch up; the lasting effect is on the price (" .. nm(P0) .. " -> " .. nm(plr) .. ")")
  return nil
end

SOLVERS[#SOLVERS + 1] = {
  id = "adpath", cat = "LAB", title = "AD-SRAS path over time", sub = "P and Y period by period (PS5 model or expectations model)",
  modes = {
    { name = "PS5: Pt+1 = Pt + lambda (Yt - Ybar)", help = "AD Yt = a + b M/Pt. Optional M1 = new money supply (price starts at P0).",
      fields = { { k = "a", l = "a  (AD intercept)" }, { k = "b", l = "b  (coefficient on M/P)", pos = true }, { k = "M", l = "M  money supply", nn = true },
                 { k = "M1", l = "M1  new money (optional)", opt = true, nn = true, hint = "same as M" }, { k = "Yb", l = "Ybar  full-employment output", pos = true },
                 { k = "lam", l = "lambda  adjustment speed", nn = true }, { k = "P0", l = "P0  price at t", pos = true }, { k = "N", l = "Periods", pos = true, def = "4" } },
      examples = { { title = "PS5 Q2(a): M=40, P=6", a = "300", b = "30", M = "40", M1 = "", Yb = "500", lam = "0.02", P0 = "6", N = "2" },
                   { title = "PS5 Q2(b): M rises to 50", a = "300", b = "30", M = "40", M1 = "50", Yb = "500", lam = "0.02", P0 = "6", N = "2" },
                   { title = "PS5 Q2(c): M falls to 30", a = "300", b = "30", M = "40", M1 = "30", Yb = "500", lam = "0.02", P0 = "6", N = "2" } },
      compute = adPathPS5 },
    { name = "Text: Y = Ybar + bs (P - Pe)", help = "AD Y = a + c M/P. M1 = new (surprise) money supply. First Pe = old long-run price.",
      fields = { { k = "a", l = "a  (AD intercept)" }, { k = "c", l = "c  (coefficient on M/P)", pos = true }, { k = "M", l = "M  old money supply", pos = true },
                 { k = "M1", l = "M1  new money (optional)", opt = true, pos = true, hint = "same as M" }, { k = "Yb", l = "Ybar", pos = true },
                 { k = "bs", l = "bs  SRAS slope", pos = true }, { k = "Pe0", l = "Pe first period (optional)", opt = true, pos = true, hint = "old LR price" },
                 { k = "N", l = "Periods", pos = true, def = "3" } },
      examples = { { title = "Ch 9 Q8-Q10: M 1000 -> 1200", a = "20", c = "2", M = "1000", M1 = "1200", Yb = "100", bs = "2", Pe0 = "", N = "3" } },
      compute = adPathExp },
  },
}

-- ============ AD-AS SHOCK: short run then long run =======================================================
local function adShock(v, R)
  local a, b, c, M, Yb = v.a, v.b or 0, v.c or 0, v.M or 0, v.Yb
  if b == 0 and c == 0 then return "Give a slope b (AD = a - bP) or a money coefficient c (AD = a + cM/P).", "b" end
  if c ~= 0 and (v.M == nil) then return "M is needed when c is given.", "M" end
  local P0 = ADM.priceFor(a, b, c, M, Yb)
  if not P0 then return "No positive long-run price solves AD = Ybar for these numbers.", "a" end
  local a1, M1, Yb1 = v.a1 or a, v.M1 or M, v.Yb1 or Yb
  R.card("SETUP")
  R.f("AD = a" .. (b ~= 0 and " - b P" or "") .. (c ~= 0 and " + c (M/P)" or "") .. "     LRAS: Y = Ybar     SRAS: P fixed")
  R.p("Start: a=" .. nm(a) .. (b ~= 0 and ("  b=" .. nm(b)) or "") .. (c ~= 0 and ("  c=" .. nm(c) .. "  M=" .. nm(M)) or "") .. "  Ybar=" .. nm(Yb))
  local ch = {}
  if a1 ~= a then ch[#ch + 1] = "a: " .. nm(a) .. " -> " .. nm(a1) end
  if M1 ~= M then ch[#ch + 1] = "M: " .. nm(M) .. " -> " .. nm(M1) end
  if Yb1 ~= Yb then ch[#ch + 1] = "Ybar: " .. nm(Yb) .. " -> " .. nm(Yb1) end
  if #ch == 0 then return "Enter at least one change: a1, M1 or Yb1.", "a1" end
  R.p("Change: " .. table.concat(ch, ",  "))
  R.card("1. BEFORE THE SHOCK (long run)")
  R.p("AD(P) = Ybar gives P = " .. nm(P0) .. ",  Y = " .. nm(Yb))
  local Ysr = ADM.demand(a1, b, c, M1, P0)
  R.card("2. SHORT RUN (price stays at " .. nm(P0) .. ")")
  R.p("Y = AD1(" .. nm(P0) .. ") = " .. nm(a1) .. (b ~= 0 and (" - " .. nm(b) .. " x " .. nm(P0)) or "") .. (c ~= 0 and (" + " .. nm(c) .. " x " .. nm(M1) .. " / " .. nm(P0)) or "") .. " = " .. nm(Ysr))
  local P1 = ADM.priceFor(a1, b, c, M1, Yb1)
  R.card("3. LONG RUN")
  if not P1 then
    R.w("No positive long-run price solves AD1 = Ybar1.")
  else
    R.p("AD1(P) = Ybar1 gives P = " .. nm(P1) .. ",  Y = " .. nm(Yb1))
  end
  R.card("SUMMARY")
  R.t({ "", "price P", "output Y" }, true)
  R.t({ "before", nm(P0), nm(Yb) })
  R.t({ "short run", nm(P0), nm(Ysr) })
  R.t({ "long run", P1 and nm(P1) or "-", nm(Yb1) })
  local what = {}
  if a1 ~= a or M1 ~= M then
    local up = (Ysr - ADM.demand(a, b, c, M, P0)) > 0
    what[#what + 1] = (up and "positive" or "negative") .. " demand shock"
  end
  if Yb1 ~= Yb then what[#what + 1] = ((Yb1 > Yb) and "positive" or "negative") .. " supply shock (Ybar " .. ((Yb1 > Yb) and "up" or "down") .. ")" end
  R.a(table.concat(what, " + ") .. ": short-run Y = " .. nm(Ysr) .. ", long-run P = " .. (P1 and nm(P1) or "-") .. ", long-run Y = " .. nm(Yb1))
  if Yb1 == Yb then R.k("Demand shocks move output only in the short run; in the long run only the price level changes.") end
  if (a1 == a and M1 == M) and Yb1 ~= Yb then R.k("With price fixed in the short run a supply shock does not move Y at once: the economy keeps producing what is demanded (" .. nm(Ysr) .. ") until prices adjust.") end
  return nil
end

SOLVERS[#SOLVERS + 1] = {
  id = "adshock", cat = "LAB", title = "AD-AS shock: short run, then long run", sub = "demand, money or supply shock from full employment",
  modes = { { name = "AD = a - bP + cM/P", help = "Start at the long-run equilibrium. Fill what changes: a1, M1 or Yb1 (blank = unchanged).",
    fields = { { k = "a", l = "a  AD intercept" }, { k = "b", l = "b  price slope (AD = a - bP)", opt = true, nn = true, hint = "0 if absent" },
               { k = "c", l = "c  coefficient on M/P", opt = true, nn = true, hint = "0 if absent" }, { k = "M", l = "M  money supply", opt = true, nn = true },
               { k = "Yb", l = "Ybar  full employment", pos = true },
               { k = "a1", l = "a1  new AD intercept", opt = true }, { k = "M1", l = "M1  new money supply", opt = true, nn = true }, { k = "Yb1", l = "Yb1  new Ybar", opt = true, pos = true } },
    examples = { { title = "Ch 9 Q4-Q5: AD = 200 - 2P, a falls to 180", a = "200", b = "2", c = "", M = "", Yb = "100", a1 = "180", M1 = "", Yb1 = "" },
                 { title = "Ch 9 Q6: Ybar falls to 90", a = "200", b = "2", c = "", M = "", Yb = "100", a1 = "", M1 = "", Yb1 = "90" },
                 { title = "Money: AD = 20 + 2M/P, M 1000 -> 1200", a = "20", b = "", c = "2", M = "1000", Yb = "100", a1 = "", M1 = "1200", Yb1 = "" } },
    compute = adShock } },
}

-- ============ GOODS + MONEY MARKET SHOCK (PS6 Q5) ==========================================================
local GM_KEYS = { "c0", "cY", "cr", "i0", "ir", "G", "x0", "xY", "xr", "xR", "R0", "Rr", "m0", "mY", "mr" }

local function gmBase(v)
  local g = {}
  for _, k in ipairs(GM_KEYS) do if v[k] ~= nil then g[k] = v[k] end end
  return g
end

local function gmShow(R, label, res, extra)
  local k = res.known
  R.t({ label, extra or "", k.Y and nm(k.Y) or "-", k.r and pd(k.r) or "-", k.C and nm(k.C) or "-", k.I and nm(k.I) or "-", k.NX and nm(k.NX) or "-", k.P and nm(k.P) or "-" })
end

local function gmShock(v, R)
  local base = gmBase(v)
  if v.M == nil then return "M is needed for the price level.", "M" end
  local lr = {}
  for k, x in pairs(base) do lr[k] = x end
  lr.Y = v.Yb; lr.lrg = 1; lr.M = v.M
  local r0 = ENG.run("gmk", lr)
  if r0.known.r == nil or r0.known.P == nil then return "These numbers do not give a long-run equilibrium (check the signs).", "Yb" end
  local ch = {}
  local new = {}
  for k, x in pairs(base) do new[k] = x end
  local map = { G1 = "G", x01 = "x0", i01 = "i0", c01 = "c0", M1 = "M" }
  local order = { "G1", "x01", "i01", "c01", "M1" }
  for _, k in ipairs(order) do
    if v[k] ~= nil then
      local tgt = map[k]
      local old = (tgt == "M") and v.M or base[tgt]
      ch[#ch + 1] = tgt .. ": " .. nm(old or 0) .. " -> " .. nm(v[k])
      new[tgt] = v[k]
    end
  end
  if #ch == 0 then return "Enter a change: G1, x01, i01, c01 or M1.", "G1" end
  new.M = new.M or v.M
  local sr = {}
  for k, x in pairs(new) do sr[k] = x end
  sr.P = r0.known.P
  local r1 = ENG.run("gmk", sr)
  R.card("SETUP")
  R.f("Y = C + I + G + NX   (goods)    M/P = L(Y,r)   (money)")
  R.p("Change: " .. table.concat(ch, ",  "))
  R.card("1. LONG RUN BEFORE (Y = Ybar = " .. nm(v.Yb) .. ")")
  R.p("Goods market gives r = " .. pd(r0.known.r) .. ", then the money market gives P = " .. nm(r0.known.P))
  R.card("2. SHORT RUN (P stays at " .. nm(r0.known.P) .. ")")
  if r1.known.Y == nil then
    R.w("The short-run system has no solution for these numbers.")
  else
    R.p("Goods and money market solved together: Y = " .. nm(r1.known.Y) .. ", r = " .. pd(r1.known.r))
  end
  local lr1 = {}
  for k, x in pairs(new) do lr1[k] = x end
  lr1.Y = v.Yb; lr1.lrg = 1
  local r2 = ENG.run("gmk", lr1)
  R.card("3. LONG RUN AFTER")
  if r2.known.r and r2.known.P then R.p("With Y = Ybar: r = " .. pd(r2.known.r) .. ", P = " .. nm(r2.known.P)) end
  R.card("SUMMARY")
  R.t({ "", "", "Y", "r", "C", "I", "NX", "P" }, true)
  gmShow(R, "LR before", r0)
  gmShow(R, "SR after", r1)
  gmShow(R, "LR after", r2)
  if r1.known.Y then
    R.a("Short run: Y = " .. nm(r1.known.Y) .. ", r = " .. pd(r1.known.r) .. ", C = " .. nm(r1.known.C) .. ", I = " .. nm(r1.known.I) .. ", NX = " .. nm(r1.known.NX))
    local dY = r1.known.Y - v.Yb
    R.k("Output is " .. (dY > 0 and "above" or "below") .. " Ybar by " .. nm(math.abs(dY)) .. ", so the price level will " .. (dY > 0 and "rise" or "fall") .. " over time until Y = Ybar.")
  end
  return nil
end

SOLVERS[#SOLVERS + 1] = {
  id = "gmshock", cat = "LAB", title = "Goods + money market: shock from full employment", sub = "PS6 Q5: long run, then short run with P fixed",
  modes = { { name = "Y = C+I+G+NX,  M/P = L", help = "Terms you do not have = leave blank (treated as 0). Fill the new value of whatever changes.",
    fields = { { grp = "Consumption, investment, G" }, { k = "c0", l = "C: intercept", opt = true }, { k = "cY", l = "C: slope on Y", opt = true, nn = true }, { k = "cr", l = "C: minus per r", opt = true, nn = true },
               { k = "i0", l = "I: intercept", opt = true }, { k = "ir", l = "I: minus per r", opt = true, nn = true }, { k = "G", l = "G", opt = true, nn = true },
               { grp = "Net exports" }, { k = "x0", l = "NX: intercept", opt = true }, { k = "xY", l = "NX: minus per Y", opt = true, nn = true }, { k = "xr", l = "NX: minus per r", opt = true, nn = true },
               { grp = "Money" }, { k = "mY", l = "L: per Y", opt = true, nn = true }, { k = "mr", l = "L: minus per r", opt = true, nn = true }, { k = "M", l = "M  money supply", pos = true },
               { k = "Yb", l = "Ybar", pos = true },
               { grp = "What changes (blank = same)" }, { k = "G1", l = "new G", opt = true }, { k = "x01", l = "new NX intercept", opt = true }, { k = "i01", l = "new I intercept", opt = true }, { k = "c01", l = "new C intercept", opt = true }, { k = "M1", l = "new M", opt = true } },
    examples = { { title = "PS6 Q5(b): G 152 -> 214", c0 = "188", cY = "0.48", cr = "200", i0 = "300", ir = "300", G = "152", x0 = "150", xY = "0.08", xr = "500", mY = "0.5", mr = "200", M = "924", Yb = "1000", G1 = "214", x01 = "", i01 = "", c01 = "", M1 = "" },
                 { title = "PS6 Q5(c): NX intercept 150 -> 250", c0 = "188", cY = "0.48", cr = "200", i0 = "300", ir = "300", G = "152", x0 = "150", xY = "0.08", xr = "500", mY = "0.5", mr = "200", M = "924", Yb = "1000", G1 = "", x01 = "250", i01 = "", c01 = "", M1 = "" } },
    compute = gmShock } },
}

-- ============ FX PEG / BAND / CONTROLS ====================================================================
local function fxPeg(v, R)
  local Da, Db, Sa, Sb = v.Da, v.Db, v.Sa, v.Sb
  if Db + Sb == 0 then return "Slopes Db and Sb cannot both be 0.", "Db" end
  local e0 = (Da - Sa) / (Db + Sb)
  local Q0 = Da - Db * e0
  local Da1, Db1, Sa1, Sb1 = v.Da1 or Da, v.Db1 or Db, v.Sa1 or Sa, v.Sb1 or Sb
  if Db1 + Sb1 == 0 then return "New slopes cannot both be 0.", "Db1" end
  local e1 = (Da1 - Sa1) / (Db1 + Sb1)
  local Q1 = Da1 - Db1 * e1
  R.card("MARKET")
  R.f("Qd = Da - Db e      Qs = Sa + Sb e      (quantities of the BASE currency, e = price of 1 unit of base)")
  R.p("Original: Qd = " .. nm(Da) .. " - " .. nm(Db) .. "e,  Qs = " .. nm(Sa) .. " + " .. nm(Sb) .. "e  ->  e = " .. nm(e0) .. ",  Q = " .. nm(Q0) .. ",  value traded = " .. nm(e0 * Q0) .. " (other currency)")
  local changed = (Da1 ~= Da) or (Db1 ~= Db) or (Sa1 ~= Sa) or (Sb1 ~= Sb)
  if changed then
    R.p("New curves: Qd = " .. nm(Da1) .. " - " .. nm(Db1) .. "e,  Qs = " .. nm(Sa1) .. " + " .. nm(Sb1) .. "e  ->  e = " .. nm(e1) .. ",  Q = " .. nm(Q1))
    R.p("Without intervention the base currency " .. (e1 > e0 and "APPRECIATES" or (e1 < e0 and "DEPRECIATES" or "does not move")) .. " (" .. nm(e0) .. " -> " .. nm(e1) .. ").")
  end
  local ep = v.ep or e0
  local function atRate(rate, label)
    local qd, qs = Da1 - Db1 * rate, Sa1 + Sb1 * rate
    local xs = qs - qd
    R.card("INTERVENTION TO HOLD e = " .. nm(rate) .. label)
    R.p("Demand at " .. nm(rate) .. ": " .. nm(Da1) .. " - " .. nm(Db1) .. " x " .. nm(rate) .. " = " .. nm(qd))
    R.p("Supply at " .. nm(rate) .. ": " .. nm(Sa1) .. " + " .. nm(Sb1) .. " x " .. nm(rate) .. " = " .. nm(qs))
    if math.abs(xs) < 1e-9 then
      R.a("No intervention: demand = supply at that rate.")
    elseif xs > 0 then
      R.a("Excess SUPPLY of the base currency = " .. nm(xs) .. ": the central bank must BUY " .. nm(xs) .. " units of the base currency (" .. nm(xs * rate) .. " of the other currency, which it sells).")
      R.k("Buying base currency raises foreign reserves and the money supply.")
    else
      R.a("Excess DEMAND for the base currency = " .. nm(-xs) .. ": the central bank must SELL " .. nm(-xs) .. " units of the base currency (it buys " .. nm(-xs * rate) .. " of the other currency).")
      R.k("Selling base currency lowers foreign reserves and the money supply. Reserves can run out.")
    end
  end
  if v.eL or v.eU then
    local lo, hi = v.eL, v.eU
    if lo and hi and lo > hi then return "The lower band edge must be below the upper edge.", "eL" end
    R.card("BAND " .. (lo and nm(lo) or "-") .. " to " .. (hi and nm(hi) or "-"))
    if hi and e1 > hi + 1e-12 then
      R.p("Market rate " .. nm(e1) .. " is above the band.")
      atRate(hi, " (upper edge)")
    elseif lo and e1 < lo - 1e-12 then
      R.p("Market rate " .. nm(e1) .. " is below the band.")
      atRate(lo, " (lower edge)")
    else
      R.a("No intervention: the market rate " .. nm(e1) .. " is inside the band.")
    end
  elseif changed or v.ep then
    atRate(ep, v.ep and " (the peg)" or " (the old rate)")
  end
  if v.Qlim then
    local el = (v.Qlim - Sa1) / Sb1
    R.card("EXCHANGE CONTROL: demand capped at " .. nm(v.Qlim))
    if Sb1 == 0 then R.w("Needs a non-zero supply slope.")
    else
      R.p("Capped demand meets supply where " .. nm(v.Qlim) .. " = " .. nm(Sa1) .. " + " .. nm(Sb1) .. "e")
      R.a("e = " .. nm(el) .. "   (uncontrolled e = " .. nm(e1) .. ")")
    end
  end
  return nil
end

SOLVERS[#SOLVERS + 1] = {
  id = "fxpeg", cat = "LAB", title = "Exchange rate: shift, peg or band, controls", sub = "buy or sell how much? PS6 Q1, Ch 12 Q9",
  modes = { { name = "Qd = Da - Db e,  Qs = Sa + Sb e", help = "Quantities are of the BASE currency (the one whose price is e). New curve fields are optional.",
    fields = { { k = "Da", l = "Da  demand intercept" }, { k = "Db", l = "Db  demand slope", nn = true }, { k = "Sa", l = "Sa  supply intercept" }, { k = "Sb", l = "Sb  supply slope" },
               { grp = "After a shift (blank = unchanged)" }, { k = "Da1", l = "new Da", opt = true }, { k = "Db1", l = "new Db", opt = true, nn = true }, { k = "Sa1", l = "new Sa", opt = true }, { k = "Sb1", l = "new Sb", opt = true },
               { grp = "Policy" }, { k = "ep", l = "peg  (blank = old e)", opt = true, pos = true }, { k = "eL", l = "band: lower edge", opt = true, pos = true }, { k = "eU", l = "band: upper edge", opt = true, pos = true },
               { k = "Qlim", l = "control: max demand", opt = true, nn = true } },
    examples = { { title = "PS6 Q1(b): supply Sb 10 -> 5, hold old rate", Da = "75", Db = "10", Sa = "45", Sb = "10", Da1 = "", Db1 = "", Sa1 = "", Sb1 = "5", ep = "", eL = "", eU = "", Qlim = "" },
                 { title = "Ch 12 Q9: peg at 25", Da = "210", Db = "5", Sa = "10", Sb = "5", Da1 = "", Db1 = "", Sa1 = "", Sb1 = "", ep = "25", eL = "", eU = "", Qlim = "" },
                 { title = "Band 22-26 after demand falls", Da = "100", Db = "2", Sa = "20", Sb = "2", Da1 = "60", Db1 = "", Sa1 = "", Sb1 = "", ep = "", eL = "22", eU = "26", Qlim = "" } },
    compute = fxPeg } },
}

-- ============ BIG MAC / PPP VALUATION ======================================================================
local function bigMac(v, R)
  R.card("PPP valuation against " .. nm(v.base) .. " (the benchmark price, same currency)")
  R.f("RER = (price in that country, in the benchmark currency) / (benchmark price)")
  R.t({ "country", "price", "RER", "value" }, true)
  local any = false
  for i = 1, 4 do
    local p = v["p" .. i]
    if p then
      any = true
      local rer = p / v.base
      local ov = rer - 1
      R.t({ "#" .. i, nm(p), nm(rer), (ov > 0 and "over" or "under") .. "valued " .. U.fmt(math.abs(ov) * 100, 1) .. "%" })
    end
  end
  if not any then return "Enter at least one other price.", "p1" end
  R.a("RER > 1: goods cost more than in the benchmark country (currency OVERvalued, PPP predicts a DEPRECIATION). RER < 1: UNDERvalued, PPP predicts an APPRECIATION.")
  R.k("Prices must already be in one currency (use the spot rate first).")
  return nil
end

SOLVERS[#SOLVERS + 1] = {
  id = "bigmac", cat = "LAB", title = "Big Mac / PPP valuation table", sub = "over- or undervalued currencies (PS6 Q2)",
  modes = { { name = "prices in one currency", help = "Enter the benchmark price, then up to four other countries' prices in the SAME currency.",
    fields = { { k = "base", l = "Benchmark price (e.g. US)", pos = true }, { k = "p1", l = "Country 1 price", opt = true, pos = true }, { k = "p2", l = "Country 2 price", opt = true, pos = true },
               { k = "p3", l = "Country 3 price", opt = true, pos = true }, { k = "p4", l = "Country 4 price", opt = true, pos = true } },
    examples = { { title = "PS6 Q2: US 2.90, Euro 3.28, Japan 2.33", base = "2.90", p1 = "3.28", p2 = "2.33", p3 = "", p4 = "" } },
    compute = bigMac } },
}

----------------------------------------------------------------------
-- 5c. SHEETS: "fill in what you know, mark what you want (T), solve"
--     Column A = base case, column B = what-if (blank = same as A)
----------------------------------------------------------------------
local SHEET = {}
SHEET.ex = {}

-- percent rule: for rate-type variables a typed value of 1 or more is read as percent
function SHEET.read(D, name, txt)
  if txt:sub(-1) == "%" then
    local y, e = U.parse(txt:sub(1, -2))
    if y == nil then return nil, e end
    return y / 100
  end
  local x, err = U.parse(txt)
  if x == nil then return nil, err end
  local vi = D.by[name]
  if vi and (vi.kind == "unit" or vi.kind == "ratio" or vi.kind == "rate") and math.abs(x) >= 1 then x = x / 100 end
  return x
end

function SHEET.new(domId)
  return { dom = domId, sel = 1, top = 1, col = 1, A = {}, B = {}, T = {}, ex = 0, note = nil, err = nil }
end

function SHEET.parseCol(D, col, label)
  local out = {}
  for _, v in ipairs(D.vars) do
    local txt = col[v.name]
    if txt and txt ~= "" then
      local x, e = SHEET.read(D, v.name, txt)
      if x == nil then return nil, label .. " " .. v.name .. " " .. (e or "is not valid") .. ".", v.name end
      if not ENG.okKind(v.kind, x) then
        return nil, label .. " " .. v.name .. " = " .. U.num(x) .. " is outside its allowed range (" .. v.kind .. ").", v.name
      end
      out[v.name] = x
    end
  end
  return out
end

local function changedList(D, ra, rb, skipTargets)
  local rows = {}
  for _, v in ipairs(D.vars) do
    local a, b = ra.known[v.name], rb.known[v.name]
    if a ~= nil or b ~= nil then
      local same = (a ~= nil and b ~= nil and math.abs(a - b) <= 1e-9 * math.max(1, math.abs(a)))
      if not same then rows[#rows + 1] = { v = v, a = a, b = b } end
    end
  end
  return rows
end

local function fmtV(v, x)
  if x == nil then return "-" end
  if v.kind == "unit" or v.kind == "ratio" or v.kind == "rate" then return U.pd(x) end
  return U.num(x)
end

function SHEET.targets(D, st)
  local tg = {}
  for _, v in ipairs(D.vars) do if st.T[v.name] then tg[#tg + 1] = v.name end end
  return tg
end

local function whyNot(R, D, domId, given, tg)
  local sug = ENG.suggest(domId, given, tg)
  R.card("CANNOT FIND " .. tg .. " YET")
  if #sug > 0 then
    local show = {}
    for i = 1, math.min(10, #sug) do show[i] = sug[i] end
    R.p("Give me ANY ONE of: " .. table.concat(show, ", "))
  else
    R.p("More than one more input is needed. Equations that contain " .. tg .. ":")
    local n = 0
    for _, r in ipairs(ENG.relsFor(domId)) do
      for _, vname in ipairs(r.vars) do
        if vname == tg and n < 4 then
          n = n + 1
          local miss = {}
          for _, w in ipairs(r.vars) do if given[w] == nil and w ~= tg and not (D.by[w] and D.by[w].def ~= nil) then miss[#miss + 1] = w end end
          R.f(r.name .. ":  " .. r.eq)
          if #miss > 0 then R.p("still unknown there: " .. table.concat(miss, ", ")) end
          break
        end
      end
    end
  end
end

-- build the result items. returns err
function SHEET.solve(st, R)
  local D = ENG.dom[st.dom]
  local A, e, k = SHEET.parseCol(D, st.A, "Column A:")
  if not A then return e, k end
  local B, e2, k2 = SHEET.parseCol(D, st.B, "Column B:")
  if not B then return e2, k2 end
  local hasB = next(B) ~= nil
  local tg = SHEET.targets(D, st)
  local res = ENG.run(st.dom, A)
  if not st.quiet then R.card(D.title:upper()) end
  local parts, assumed = {}, {}
  for _, v in ipairs(D.vars) do
    local h = res.how[v.name]
    if h and h.given then parts[#parts + 1] = v.name .. "=" .. fmtV(v, A[v.name]) end
    if h and h.default then assumed[#assumed + 1] = v.name .. "=" .. fmtV(v, res.known[v.name]) end
  end
  if not st.quiet then R.p("Given: " .. ((#parts > 0) and table.concat(parts, ", ") or "nothing")) end
  if #assumed > 0 then
    local nz, zs = {}, {}
    for _, v in ipairs(D.vars) do
      local h = res.how[v.name]
      if h and h.default and v.kind ~= "sw" then
        if res.known[v.name] == 0 then zs[#zs + 1] = v.name else nz[#nz + 1] = v.name .. "=" .. fmtV(v, res.known[v.name]) end
      end
    end
    if #nz > 0 then R.p("Assumed (changeable): " .. table.concat(nz, ", ")) end
    if #zs > 0 then R.p("Terms left out (taken as 0): " .. table.concat(zs, ", ")) end
  end
  for _, stp in ipairs(res.steps) do
    if stp.assumed then R.w("Assumption used: " .. stp.rel.name .. " (" .. stp.rel.eq .. ").") end
  end
  for _, w in ipairs(res.warn) do R.w(w) end
  if #tg == 0 then
    local n = 0
    for _, v in ipairs(D.vars) do if res.how[v.name] and res.how[v.name].step then n = n + 1 end end
    if n == 0 then
      R.w("Nothing can be worked out from these inputs. Mark a target with T and I will tell you what is missing.")
    else
      R.p("No target marked, so here is everything that follows. (Press T on a row to get the full derivation.)")
      ENG.summary(R, st.dom, res)
    end
  else
    local anyOk = false
    for _, t in ipairs(tg) do
      if res.known[t] ~= nil then anyOk = true else whyNot(R, D, st.dom, A, t) end
    end
    if anyOk then
      local ok = {}
      for _, t in ipairs(tg) do if res.known[t] ~= nil then ok[#ok + 1] = t end end
      ENG.report(R, st.dom, A, res, ok)
      local skip = {}
      for _, t in ipairs(tg) do skip[t] = true end
      ENG.summary(R, st.dom, res, skip)
    end
  end
  if hasB then
    local G2 = {}
    for kk, x in pairs(A) do G2[kk] = x end
    for kk, x in pairs(B) do G2[kk] = x end
    local resB = ENG.run(st.dom, G2)
    for _, w in ipairs(resB.warn) do R.w("What-if: " .. w) end
    R.card("WHAT-IF: A (before)  vs  B (after)")
    local bs = {}
    for _, v in ipairs(D.vars) do if B[v.name] ~= nil then bs[#bs + 1] = v.name .. " " .. fmtV(v, A[v.name] ~= nil and A[v.name] or res.known[v.name]) .. " -> " .. fmtV(v, B[v.name]) end end
    R.p("You changed: " .. table.concat(bs, ", "))
    local rows = changedList(D, res, resB)
    R.t({ "var", "before", "after", "move" }, true)
    local tgset = {}
    for _, t in ipairs(tg) do tgset[t] = true end
    for _, r in ipairs(rows) do
      local mv = "-"
      if r.a ~= nil and r.b ~= nil then mv = sgn(r.b - r.a) end
      R.t({ r.v.name, fmtV(r.v, r.a), fmtV(r.v, r.b), mv })
    end
    if #rows == 0 then R.p("Nothing changed.") end
    for _, t in ipairs(tg) do
      local a, b = res.known[t], resB.known[t]
      if a ~= nil and b ~= nil then
        local d = b - a
        local vi = D.by[t]
        R.a(t .. " goes " .. sgn(d) .. ": " .. fmtV(vi, a) .. " -> " .. fmtV(vi, b) .. ((a > 1e-12 and b >= 0) and ("  (" .. chg(a, b) .. ")") or ""))
      end
    end
  end
  return nil
end

----------------------------------------------------------------------
-- worked examples (A column, optional B column, targets): all from the unit's slides, chapters, PS5, PS6
----------------------------------------------------------------------
SHEET.ex.money = {
  { title = "Money.pptx 53-56: BASE 5 tn, cu .12, res .14", a = { BASE = "5", cu = "0.12", res = "0.14" }, t = { "mm", "M", "DEP", "CU", "RES" } },
  { title = "Ch 10 Q7-Q10: BASE 2.4, cu .15, res .18", a = { BASE = "2.4", cu = "0.15", res = "0.18" }, t = { "M", "DEP", "CU", "RES" } },
  { title = "PS5 Q3: M 6m, CU 2m, res .25", a = { M = "6000000", CU = "2000000", res = "0.25" }, t = { "DEP", "RES", "BASE", "mm" } },
  { title = "PS5 Q4: vault cash, deposits at the Fed", a = { VAULT = "1000000", DDI = "4000000", BASE = "10000000", DEP = "20000000" }, t = { "RES", "cu", "res", "mm", "M" } },
  { title = "What if the Fed buys securities (BASE +0.5)?", a = { BASE = "5", cu = "0.12", res = "0.14" }, b = { BASE = "5.5" }, t = { "M" } },
  { title = "What if banks hold more reserves (res .20)?", a = { BASE = "5", cu = "0.12", res = "0.14" }, b = { res = "0.20" }, t = { "mm", "M" } },
}
SHEET.ex.mdem = {
  { title = "PS5 Q5(a): Md/P = 500 + .2Y - 1000i", a = { P = "100", Y = "1000", i = "0.1", L0 = "500", LY = "0.2", Li = "1000" }, t = { "L", "Md", "V" } },
  { title = "PS5 Q5(b): price level doubles", a = { P = "100", Y = "1000", i = "0.1", L0 = "500", LY = "0.2", Li = "1000" }, b = { P = "200" }, t = { "Md", "V" } },
  { title = "PS5 Q6(a): gM 0, Y up 6%, etaY .5", a = { gM = "0", gY = "0.06", gi = "0", etaY = "0.5", etai = "-0.1" }, t = { "gP" } },
  { title = "PS5 Q7: etaY 2/3, gY 4.5%, zero inflation", a = { etaY = "2/3", etai = "-0.1", gY = "0.045", gP = "0", gi = "0" }, t = { "gM", "gV" } },
  { title = "Ch 10 Q5: money +8%, Y +4%, etaY .6", a = { gM = "0.08", gY = "0.04", etaY = "0.6", etai = "0" }, t = { "gP" } },
  { title = "Ch 10 Q6: solve the growth of i", a = { gM = "0.03", gY = "0.02", gP = "0.02", etaY = "0.6", etai = "-0.01" }, t = { "gi" } },
  { title = "Velocity growth: P +3%, Y +2%, M +4%", a = { gP = "0.03", gY = "0.02", gM = "0.04" }, t = { "gV" } },
  { title = "Fisher: r 5%, expected inflation 5.6%", a = { r = "0.05", pie = "0.056" }, t = { "i" } },
}
SHEET.ex.cash = {
  { title = "Ch 10 Q2: $2000/month, 4 trips", a = { Sp = "2000", n = "4" }, t = { "W", "AH" } },
  { title = "Ch 10 Q2: 8 trips", a = { Sp = "2000", n = "8" }, t = { "W", "AH" } },
  { title = "Ch 10 Q3: $10,000 every two weeks", a = { Wg = "10000", np = "24" }, t = { "Inc", "Vc" } },
}
SHEET.ex.fxm = {
  { title = "Slide 19: D = 1100 - 500e, S = 140 + 300e", a = { Da = "1100", Db = "500", Sa = "140", Sb = "300" }, t = { "e", "Q", "Val" } },
  { title = "Slide 19: demand shifts to 1020", a = { Da = "1100", Db = "500", Sa = "140", Sb = "300" }, b = { Da = "1020" }, t = { "e", "Q" } },
  { title = "Slide 19: supply shifts to 60 + 300e", a = { Da = "1100", Db = "500", Sa = "140", Sb = "300" }, b = { Sa = "60" }, t = { "e", "Q" } },
  { title = "PS6 Q1(a): Qd = 75 - 10e, Qs = 45 + 10e", a = { Da = "75", Db = "10", Sa = "45", Sb = "10" }, t = { "e", "Q", "Val" } },
  { title = "PS6 Q1(b): supply 45 + 5e, peg 1.5", a = { Da = "75", Db = "10", Sa = "45", Sb = "5", ep = "1.5" }, t = { "Qdp", "Qsp", "IV", "IVo" } },
  { title = "Ch 12 Q9: peg at 25 Pesos", a = { Da = "210", Db = "5", Sa = "10", Sb = "5", ep = "25" }, t = { "e", "IV" } },
}
SHEET.ex.ppp = {
  { title = "Audi A4: 40,000 EUR vs 50,000 USD at .9", a = { e = "0.9", P = "50000", Pf = "40000" }, t = { "RER", "ov" } },
  { title = "PS6 Q3(c): Canada vs Switzerland, 1985 -> 1995", a = { e = "1.5", P = "110", Pf = "110" }, b = { e = "1.3", P = "160", Pf = "130" }, t = { "RER" } },
  { title = "Slide 31: inflation 20% vs 50%", a = { pi = "0.2", pif = "0.5" }, t = { "ge" } },
  { title = "Slide 31 (3): e rises 10% a year", a = { pi = "0.2", pif = "0.5", ge = "0.1" }, t = { "gR" } },
  { title = "Ch 11 Q10: Turkey 15%, US 0.6%", a = { pi = "0.15", pif = "0.006" }, t = { "ge" } },
  { title = "Ch 11 Q8: Big Mac 500 yen vs 5 euro, e = 1/120", a = { e = "1/120", P = "500", Pf = "5" }, t = { "RER", "ov" } },
}
SHEET.ex.nex = {
  { title = "Before: 100 exported, 100 imported, all prices 1", a = { QEX = "100", QIM = "100", P = "1", Pf = "1", e = "1" }, t = { "EXV", "IMV", "NEX" } },
  { title = "J-curve, short run: e falls 1 -> 0.9, quantities same", a = { QEX = "100", QIM = "100", P = "1", Pf = "1", e = "1" }, b = { e = "0.9" }, t = { "NEX" } },
  { title = "J-curve, long run: quantities adjust", a = { QEX = "100", QIM = "100", P = "1", Pf = "1", e = "1" }, b = { e = "0.9", QEX = "112", QIM = "88" }, t = { "NEX" } },
}
SHEET.ex.fwd = {
  { title = "Ch 11: forward 1.24, expect 1.25", a = { F = "1.24", Se = "1.25", Qf = "1000000" }, t = { "pu", "prof" } },
  { title = "Slide 16-18: 1.5 in London, 1.7 in New York", a = { e1 = "1.5", e2 = "1.7", Qa = "1000" }, t = { "parb", "profA" } },
}
SHEET.ex.ad = {
  { title = "Ch 9 Q4: AD = 200 - 2P, Ybar 100 (long run)", a = { a = "200", b = "2", Yb = "100", lr = "1" }, t = { "P", "Y" } },
  { title = "Ch 9 Q5: a falls to 180, price fixed at 50", a = { a = "180", b = "2", P = "50", Yb = "100" }, t = { "Y", "gap" } },
  { title = "Ch 9 Q7: AD = 20 + 2M/P, M 1000 (long run)", a = { a = "20", c = "2", M = "1000", Yb = "100", lr = "1" }, t = { "P" } },
  { title = "PS5 Q2(a): t period, P 6", a = { a = "300", c = "30", M = "40", P = "6", Yb = "500", lam = "0.02" }, t = { "Y", "Pn" } },
  { title = "PS5 Q2(b): M 50 at P 6", a = { a = "300", c = "30", M = "50", P = "6", Yb = "500", lam = "0.02" }, t = { "Y", "Pn" } },
  { title = "Ch 9 Q8: surprise M 1200 (Pe 25)", a = { a = "20", c = "2", M = "1200", Yb = "100", Pe = "25", bs = "2" }, t = { "P", "Y" } },
}
SHEET.ex.labm = {
  { title = "PS5 Q1(a): Ns = 45 + .1w, A 1 then 1.1", a = { A = "1", a1 = "100", a2 = "0.5", Sa = "45", Sb = "0.1" }, b = { A = "1.1" }, t = { "N", "w", "Y" } },
  { title = "PS5 Q1(b): Ns = 10 + .8w, A 1 then 1.1", a = { A = "1", a1 = "100", a2 = "0.5", Sa = "10", Sb = "0.8" }, b = { A = "1.1" }, t = { "N", "w", "Y" } },
}
SHEET.ex.gmk = {
  { title = "PS6 Q5(a): long run (Y = 1000)", a = { c0 = "188", cY = "0.48", cr = "200", i0 = "300", ir = "300", G = "152", x0 = "150", xY = "0.08", xr = "500", mY = "0.5", mr = "200", M = "924", Y = "1000", lrg = "1" }, t = { "r", "C", "I", "NX", "P" } },
  { title = "PS6 Q5(b): G 214, P fixed at 2", a = { c0 = "188", cY = "0.48", cr = "200", i0 = "300", ir = "300", G = "214", x0 = "150", xY = "0.08", xr = "500", mY = "0.5", mr = "200", M = "924", P = "2" }, t = { "Y", "r", "C", "I", "NX" } },
  { title = "PS6 Q5(c): NX intercept 250, P fixed at 2", a = { c0 = "188", cY = "0.48", cr = "200", i0 = "300", ir = "300", G = "152", x0 = "250", xY = "0.08", xr = "500", mY = "0.5", mr = "200", M = "924", P = "2" }, t = { "Y", "r", "C", "I", "NX" } },
  { title = "PS6 Q6(a): R = 20 + 600r, Y = 900", a = { c0 = "300", cY = "0.5", cr = "200", i0 = "200", ir = "300", G = "100", x0 = "150", xY = "0.1", xR = "0.5", R0 = "20", Rr = "600", Y = "900" }, t = { "r", "R", "C", "I", "NX" } },
  { title = "PS6 Q6(b): Ybar rises to 940", a = { c0 = "300", cY = "0.5", cr = "200", i0 = "200", ir = "300", G = "100", x0 = "150", xY = "0.1", xR = "0.5", R0 = "20", Rr = "600", Y = "900" }, b = { Y = "940" }, t = { "r", "R", "C", "I", "NX" } },
  { title = "PS6 Q6(c): G rises to 132 at Y = 940", a = { c0 = "300", cY = "0.5", cr = "200", i0 = "200", ir = "300", G = "100", x0 = "150", xY = "0.1", xR = "0.5", R0 = "20", Rr = "600", Y = "940" }, b = { G = "132" }, t = { "r", "R", "C", "I", "NX" } },
}
SHEET.ex.phil = {
  { title = "Ch 9 Q11: u 3%, natural 5%, pie 3%", a = { pie = "0.03", h = "2", u = "0.03", un = "0.05" }, t = { "pi" } },
  { title = "Ch 9 Q12: pi 7%, pie 10%", a = { pi = "0.07", pie = "0.1", h = "2", un = "0.05" }, t = { "u" } },
  { title = "Ch 9 Q13: Okun, u 6%, natural 4%", a = { u = "0.06", un = "0.04" }, t = { "gapY" } },
  { title = "Taylor rule: inflation 2%, growth 3%", a = { pi = "0.02", yg = "0.03" }, t = { "i" } },
}

function SHEET.loadExample(st)
  local list = SHEET.ex[st.dom]
  if not list or #list == 0 then st.note = "No example stored." return end
  st.ex = (st.ex % #list) + 1
  local ex = list[st.ex]
  st.A, st.B, st.T = {}, {}, {}
  for kk, x in pairs(ex.a) do st.A[kk] = x end
  for kk, x in pairs(ex.b or {}) do st.B[kk] = x end
  for _, t in ipairs(ex.t or {}) do st.T[t] = true end
  st.err = nil
  st.note = "Example " .. st.ex .. "/" .. #list .. ": " .. ex.title
  st.col = (ex.b and 2 or 1)
end

function SHEET.clear(st)
  st.A, st.B, st.T = {}, {}, {}
  st.err, st.note, st.ex = nil, "Cleared.", 0
end

-- sheet entries appear at the top of the SOLVERS list (sheets are the main solver)
local function sheetEntry(dom, title, sub)
  SOLVERS[#SOLVERS + 1] = { id = "sh_" .. dom, cat = "SHEET", title = title, sub = sub, sheet = dom }
end
SHEET.entries = {
  { "money", "Money supply & multiplier sheet", "BASE, M, CU, DEP, RES, cu, res, multiplier" },
  { "mdem", "Money demand & velocity sheet", "Md, L(Y,i), V, growth form: money, inflation" },
  { "cash", "Cash holding & velocity sheet", "average cash, payment frequency, V" },
  { "fxm", "Foreign-currency market sheet", "e, Q, shifts, central bank buy or sell at a peg" },
  { "ppp", "PPP & real exchange rate sheet", "RER, over/undervalued, inflation and e" },
  { "nex", "Net exports & J-curve sheet", "value of X and M after a change in e" },
  { "fwd", "Arbitrage & forward sheet", "profit from price gaps and forecasts" },
  { "ad", "AD-SRAS sheet", "P, Y, long run, next-period price, expectations" },
  { "labm", "Labor market & productivity sheet", "N, w, Y with A and labor supply (PS5 Q1)" },
  { "gmk", "Goods + money market sheet", "Y, r, C, I, NX, R, P (PS6 Q5-Q6)" },
  { "phil", "Phillips, Okun & Taylor sheet", "pi, u, output gap, policy rate" },
}
for _, e in ipairs(SHEET.entries) do sheetEntry(e[1], e[2], e[3]) end

-- load givens from Ask into a sheet: given = {name = number}, tg = list of names
function SHEET.fill(st, given, given2, tg)
  local D = ENG.dom[st.dom]
  st.A, st.B, st.T = {}, {}, {}
  local function txt(vn, x)
    local vi = D.by[vn]
    if vi and (vi.kind == "unit" or vi.kind == "ratio" or vi.kind == "rate") then return U.pd(x) end
    return U.num(x)
  end
  for k, x in pairs(given or {}) do if D.by[k] then st.A[k] = txt(k, x) end end
  for k, x in pairs(given2 or {}) do if D.by[k] then st.B[k] = txt(k, x) end end
  for _, t in ipairs(tg or {}) do if D.by[t] then st.T[t] = true end end
  st.err, st.note, st.col = nil, "Loaded from your question. ENTER solves.", 1
end
----------------------------------------------------------------------
-- 5b. SHARED VOCABULARY.  One table connects, for every concept or variable:
--     canonical id -> ordinary phrases -> quick aliases -> equation symbols (case matters) -> unit convention -> definition.
--     Numeric extraction (expand), conceptual questions (meaning), topic choice, autocomplete and follow-ups all read this table.
--
--     Quick aliases are case-insensitive and never replace an established symbol:
--       cu / res (ratios) and CU / RES (amounts) stay exactly as written; cr / rr / cur / rsv are the quick forms.
--     Compact unit convention (shown to the user in the interpretation preview):
--       ratio aliases (cr rr gm ir ...) : a bare number is a PERCENT   rr10 = 10% = 0.10
--                                         a leading point or 0. is a decimal rr.1 = rr0.1 = 0.10;  an explicit % is always honored
--       amount aliases (mb ms cur dep rsv ...) : the number is taken as typed  mb100 = 100;  tn / bn / mn / million after it scale it
----------------------------------------------------------------------

local CONCEPT
local MEAN -- shared reviewed causal knowledge
local VOC = { list = {}, by = {}, short = {}, sym = {}, first = {}, built = false }

local function vstem(w)
  if #w > 3 and w:sub(-1) == "s" and w:sub(-2) ~= "ss" and w:sub(-2) ~= "us" and w:sub(-2) ~= "is" then return w:sub(1, -2) end
  return w
end
VOC.stem = vstem

-- e = { id, name, phr = {...}, short = {...}, dom, var, unit = "pct"|"amt", def, src, doc, key, crole = {single-letter aliases valid only next to a direction word} }
function VOC.add(e)
  e.phr = e.phr or {}
  e.short = e.short or {}
  VOC.list[#VOC.list + 1] = e
  VOC.by[e.id] = e
  VOC.built = false
  return e
end

-- core concepts of the unit ---------------------------------------------------------------------------------------------
local Ms, E1, E2, BCs = "Money.pptx", "ExchangeRateMarket1.pptx", "ExchangeRateMarket2.pptx", "BusinessCycle.pptx"

VOC.add{ id = "mb", name = "monetary base", dom = "money", var = "BASE", unit = "amt", short = { "mb" },
  phr = { "monetary base", "base money", "high powered money", "high power money", "central bank money" },
  def = "The monetary base is currency held by the public plus bank reserves (BASE = CU + RES). The central bank controls it directly, and the money supply is M = mm x BASE.",
  src = Ms .. " 37-57", doc = "ch10", key = "multiplier" }
VOC.add{ id = "ms", name = "money supply", dom = "money", var = "M", unit = "amt", short = { "ms" },
  phr = { "money supply", "supply of money", "quantity of money", "money stock", "stock of money", "nominal money supply", "money", "money in circulation", "amount of money", "quantity of money in circulation" },
  def = "The money supply is currency held by the public plus bank deposits (M = CU + DEP). It is set by three players: the central bank (the base), banks (reserves and loans) and the public (currency versus deposits). M = mm x BASE.",
  src = Ms .. " 36-57", doc = "ch10", key = "multiplier" }
VOC.add{ id = "mm", name = "money multiplier", dom = "money", var = "mm", unit = "amt", short = { "mm" },
  phr = { "money multiplier", "multiplier", "deposit multiplier" },
  def = "The money multiplier is the money supply per unit of monetary base: mm = M / BASE = (cu + 1) / (cu + res), where cu is the currency-deposit ratio and res the reserve-deposit ratio. Higher cu or res lowers it.",
  src = Ms .. " 53-57; Chapter 10 10.7", doc = "ch10", key = "multiplier" }
VOC.add{ id = "cr", name = "currency ratio", dom = "money", var = "cu", unit = "pct", short = { "cr" },
  phr = { "currency ratio", "currency deposit ratio", "currency to deposit ratio", "currency-deposit ratio", "cu ratio", "cu", "cash relative to deposits", "currency relative to deposits", "hold more cash", "hold more currency", "hold less cash", "hold less currency", "cash holdings relative to deposits" },
  def = "The currency-deposit ratio cu = CU / DEP is the public's choice of how much cash to hold per unit of bank deposits. A higher cu leaves less for banks to lend, so the money multiplier falls.",
  src = Ms .. " 53-57", doc = "ch10", key = "multiplier" }
VOC.add{ id = "rr", name = "reserve ratio", dom = "money", var = "res", unit = "pct", short = { "rr" },
  phr = { "reserve ratio", "reserve deposit ratio", "reserve to deposit ratio", "reserve-deposit ratio", "reserve requirement", "required reserve ratio", "required reserves", "res" },
  def = "The reserve-deposit ratio res = RES / DEP is the fraction of deposits banks keep as reserves (set by regulation and by bank choice). A higher res means banks lend less, so the money multiplier falls.",
  src = Ms .. " 53-57", doc = "ch10", key = "multiplier" }
VOC.add{ id = "cuh", name = "currency held by the public", dom = "money", var = "CU", unit = "amt", short = { "cur" },
  phr = { "currency held by the public", "currency in circulation", "cash held by the public", "public holds currency" } }
VOC.add{ id = "dep", name = "bank deposits", dom = "money", var = "DEP", unit = "amt", short = { "dep" },
  phr = { "bank deposits", "checking deposits", "deposits" } }
VOC.add{ id = "rsv", name = "bank reserves", dom = "money", var = "RES", unit = "amt", short = { "rsv" },
  phr = { "bank reserves", "reserves", "total reserves" } }
VOC.add{ id = "vc", name = "vault cash", dom = "money", var = "VAULT", unit = "amt", short = { "vc" }, phr = { "vault cash" } }

-- money demand, velocity, inflation ---------------------------------------------------------------------------------------------
VOC.add{ id = "md", name = "money demand", dom = "mdem", var = "Md", unit = "amt", short = { "md" },
  phr = { "money demand", "demand for money", "nominal money demand", "nominal demand for money" },
  def = "Money demand is how much money people want to hold. Nominal demand Md = P x L(Y, i): it rises in proportion to the price level, rises with real income (less than one for one), and falls when the interest rate rises (holding money costs more).",
  src = Ms .. " 10-12, 19; Chapter 10 ex. 1", doc = "ch10", key = "mdemand" }
VOC.add{ id = "pl", name = "price level", dom = "mdem", var = "P", unit = "amt", short = { "pl" }, crole = { "p" },
  phr = { "price level", "prices", "nominal price", "general price level" },
  def = "The price level P is the average price of goods in terms of money. Inflation is its growth rate.",
  src = Ms .. " 10; Chapter 9", doc = "ch9", key = "adas" }
VOC.add{ id = "y", name = "real income (output)", dom = "mdem", var = "Y", unit = "amt", short = {}, crole = { "y" },
  phr = { "real income", "income", "real output", "output", "real gdp", "gdp", "domestic income", "domestic output", "production" },
  def = "Real income (output) Y is the quantity of goods and services produced and earned, measured at constant prices. It is in the model Y = C + I + G + NX.",
  src = "Chapter 9", doc = "ch9", key = "adas" }
VOC.add{ id = "ir", name = "interest rate", dom = "mdem", var = "i", unit = "pct", short = { "ir" }, crole = { "i" },
  phr = { "interest rate", "nominal interest rate", "nominal rate", "interest rates" },
  def = "The nominal interest rate i is the cost of holding money instead of an interest-bearing asset. Fisher: i = r + expected inflation, where r is the real interest rate.",
  src = Ms .. " 12, 30-32; Chapter 10 ex. 5", doc = "ch10", key = "growth" }
VOC.add{ id = "rir", name = "real interest rate", dom = "mdem", var = "r", unit = "pct", short = { "rir" }, crole = { "r" },
  phr = { "real interest rate", "real rate", "domestic real interest rate", "domestic interest rate" },
  def = "The real interest rate r = i - expected inflation is the return on saving adjusted for inflation. In the open economy a higher domestic r attracts foreign buyers of our assets.",
  src = Ms .. " 30-32; " .. E2 .. " 7-8", doc = "ch10", key = "growth" }
VOC.add{ id = "pie", name = "expected inflation", dom = "mdem", var = "pie", unit = "pct", short = { "ei" },
  phr = { "expected inflation", "anticipated inflation", "inflation expectations", "expected rate of inflation", "pie" },
  def = "Expected inflation (pie) is the inflation rate people expect. It enters the Fisher equation i = r + pie and the Phillips curve pi = pie - h (u - ubar).",
  src = Ms .. " 30-32; Chapter 9 9.6", doc = "ch10", key = "growth" }
VOC.add{ id = "infl", name = "inflation", dom = "mdem", var = "pi", unit = "pct", short = { "infl" },
  phr = { "inflation", "inflation rate", "domestic inflation", "pi" },
  def = "Inflation is the growth rate of the price level, pi = (P' - P) / P. Under the quantity relation M = P L(Y, i), money growth = inflation + etaY x income growth + etai x growth of i.",
  src = Ms .. " 25-29; Chapter 10 10.5", doc = "ch10", key = "growth" }
VOC.add{ id = "gm", name = "money growth", dom = "mdem", var = "gM", unit = "pct", short = { "gm" },
  phr = { "money growth", "growth of the money supply", "money supply growth", "growth rate of money", "rate of money growth", "growth rate of the money supply" },
  def = "Money growth gM is the growth rate of the money supply. Holding income and interest rates fixed, inflation equals money growth minus etaY x income growth.",
  src = Ms .. " 25-29; Chapter 10 10.5", doc = "ch10", key = "growth" }
VOC.add{ id = "vel", name = "velocity of money", dom = "mdem", var = "V", unit = "amt", short = { "vel" },
  phr = { "velocity of money", "velocity", "money velocity" },
  def = "Velocity V = P Y / M is how many times a unit of money is used per year. Holding cash for less time (paid more often, more bank trips) means higher velocity. Growth: gV = gP + gY - gM.",
  src = Ms .. " 20-24; Chapter 10 ex. 3-4", doc = "ch10", key = "velocity" }

-- AD / AS, Phillips, Okun ---------------------------------------------------------------------------------------------------------
VOC.add{ id = "ad", name = "aggregate demand", dom = "ad", var = "AD", unit = "amt", short = { "ad" },
  phr = { "aggregate demand", "demand shock", "ad curve", "total demand" },
  def = "Aggregate demand slopes down in P and equals C + I + G + NX. In the extended model AD = a - b P + c M / P, so more money shifts it right.",
  src = BCs .. " 15-28; Chapter 9 9.4", doc = "ch9", key = "adas" }
VOC.add{ id = "yb", name = "full-employment output", dom = "ad", var = "Yb", unit = "amt", short = { "ybar" },
  phr = { "full employment output", "potential output", "natural output", "supply shock", "productivity shock", "productivity" },
  def = "Full-employment output Ybar is what the economy produces when labor and capital are fully used. It sets the vertical long-run supply curve and moves with productivity.",
  src = BCs .. " 15-34; Chapter 9 9.4", doc = "ch9", key = "adas" }
VOC.add{ id = "un", name = "unemployment rate", dom = "phil", var = "u", unit = "pct", short = { "ur" },
  phr = { "unemployment rate", "unemployment" },
  def = "The unemployment rate u is the fraction of the labor force without a job. Phillips: pi = pie - h (u - ubar). Okun: (Y - Ybar)/Ybar = -2 (u - ubar).",
  src = "Chapter 9 9.6, ex. 11-14", doc = "ch9", key = "phillips" }

-- exchange rates and net exports -----------------------------------------------------------------------------------------------
VOC.add{ id = "er", name = "exchange rate", dom = "fxm", var = "e", unit = "amt", short = { "er" }, ambig = true,
  phr = { "exchange rate", "nominal exchange rate", "exchange rates" },
  def = "The exchange rate e is the price of one currency in terms of another. In the FX market it is the price of the BASE currency (the amount of the other currency per unit of base). A higher e means the base currency appreciates.",
  src = E1 .. "; Chapter 11 11.1", doc = "ch11", key = "fxmarket" }
VOC.add{ id = "rer", name = "real exchange rate", dom = "ppp", var = "RER", unit = "amt", short = { "rer" },
  phr = { "real exchange rate", "real exchange rates" },
  def = "The real exchange rate RER = e x P / Pf compares the price of domestic goods with foreign goods in a common currency (e = foreign currency per unit of domestic currency). RER above 1: domestic goods are dearer (overvalued); below 1: cheaper. PPP says RER stays at 1.",
  src = E2 .. " 13; Chapter 11 ex. 7-8", doc = "ch11", key = "ppp" }
VOC.add{ id = "fxv", name = "domestic currency", short = {},
  phr = { "domestic currency", "value of the currency", "value of the domestic currency", "currency value", "home currency", "our currency", "currency" },
  }
VOC.add{ id = "nx", name = "net exports", dom = "gmk", var = "NX", unit = "amt", short = { "nx" },
  phr = { "net exports", "trade balance", "trade deficit" },
  def = "Net exports NX = exports - imports. After a nominal depreciation NX usually falls first and rises later (the J-curve); a weaker currency in REAL terms raises NX in the long run.",
  src = E2 .. " 3-5; Chapter 12 ex. 1-3", doc = "ch12", key = "nex" }
VOC.add{ id = "yf", name = "foreign income", short = {}, phr = { "foreign income", "foreign output", "foreign gdp" },
  def = "Foreign income raises foreign demand for our goods, so net exports rise and the domestic currency appreciates.", src = E2 .. " 8", doc = "ch12", key = "nex" }
VOC.add{ id = "rf", name = "foreign real interest rate", short = {}, phr = { "foreign real interest rate", "foreign interest rate", "foreign interest rates", "foreign real rate" },
  def = "A higher foreign real interest rate pulls funds abroad: the domestic currency depreciates and net exports rise.", src = E2 .. " 8", doc = "ch12", key = "nex" }
VOC.add{ id = "fxp", name = "central bank foreign currency purchases", short = {},
  phr = { "foreign currency purchases", "purchase of foreign currency", "purchases of foreign currency", "central bank buys foreign currency", "central bank foreign currency purchases", "foreign reserves", "international reserves", "foreign exchange reserves", "foreign assets", "assets denominated in foreign currencies", "assets denominated in foreign currency", "foreign currency", "foreign currencies" },
  def = "When the central bank buys foreign currency it pays with domestic currency, so money in circulation (and the base) rises; selling foreign currency withdraws it.",
  src = E2 .. " 42-44; Chapter 12 ex. 12", doc = "ch12", key = "crisis" }

VOC.add{ id = "omo", name = "central bank bond buying (open market purchases)", short = {},
  phr = { "open market purchase", "open market purchases", "open market operation", "open market operations", "bonds", "government bonds", "treasury bonds", "securities" },
  def = "In an open market purchase the central bank buys bonds and pays with new reserves, so the monetary base and the money supply rise; an open market sale does the reverse.",
  src = Ms .. " 37-52", doc = "ch10", key = "multiplier" }

-- topics with a notes definition only (used for define / autocomplete / topic choice) ---------------------------------------------
VOC.add{ id = "gov", name = "government purchases", dom = "gmk", var = "G", unit = "amt", short = { "gp" }, phr = { "government purchases", "government spending" } }

-- horizon markers (not concepts) ------------------------------------------------------------------------------------------------
VOC.HORIZON = { sr = { "short run", "short-run", "short term", "immediately", "on impact" }, lr = { "long run", "long-run", "long term", "eventually" } }

-- every domain variable joins the table (so a symbol that exists in ENG always resolves) ----------------------------------------
function VOC.build()
  if VOC.built then return end
  VOC.short, VOC.sym, VOC.first = {}, {}, {}
  for _, e in ipairs(VOC.list) do
    for _, s in ipairs(e.short) do VOC.short[s] = e end
  end
  for _, D in ipairs(ENG.domList) do
    for _, v in ipairs(D.vars) do
      VOC.sym[v.name] = VOC.sym[v.name] or {}
      VOC.sym[v.name][D.id] = v
    end
  end
  -- phrase index: first stemmed word -> list of { words, e } longest first
  local idx = {}
  for _, e in ipairs(VOC.list) do
    local function addp(p)
      local ws = {}
      for w in p:lower():gsub("%-", " "):gmatch("%a+") do ws[#ws + 1] = vstem(w) end
      if #ws > 0 then
        local f = ws[1]
        idx[f] = idx[f] or {}
        idx[f][#idx[f] + 1] = { words = ws, e = e, n = #ws }
      end
    end
    for _, p in ipairs(e.phr) do addp(p) end
    addp(e.name)
  end
  for f, l in pairs(idx) do
    table.sort(l, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.e.id < b.e.id end)
  end
  VOC.first = idx
  VOC.built = true
end

-- concept mentions in a list of lowercase words (punctuation tokens allowed, they never match) ----------------------------------
function VOC.find(words)
  VOC.build()
  local out, i, n = {}, 1, #words
  while i <= n do
    local w = words[i]
    local cands = w and VOC.first[vstem(w)]
    local hit
    if cands then
      for _, c in ipairs(cands) do
        local ok = true
        for q = 1, c.n do
          local x = words[i + q - 1]
          if not x or vstem(x) ~= c.words[q] then ok = false; break end
        end
        if ok then hit = c; break end
      end
    end
    if hit then
      out[#out + 1] = { a = i, b = i + hit.n - 1, id = hit.e.id, e = hit.e }
      i = i + hit.n
    else
      i = i + 1
    end
  end
  return out
end

-- the one ambiguity that depends on the sentence: "dep" is deposits next to money words, depreciation next to currency words ----
VOC.SENSE = {
  dep = { { phr = "bank deposits", ctx = { "money", "bank", "reserve", "multiplier", "currency ratio", "deposit", "base", "mb", "cr", "rr", "cu", "res" } },
          { phr = "depreciation", ctx = { "currency", "exchange", "fx", "peso", "dollar", "yen", "pound", "euro", "nominal", "real", "ppp", "appreciat" } } },
}
function VOC.senseOf(alias, low)
  local s = VOC.SENSE[alias]
  if not s then return nil end
  local best, bs = nil, 0
  for _, c in ipairs(s) do
    local sc = 0
    for _, w in ipairs(c.ctx) do if low:find(w, 1, true) then sc = sc + 1 end end
    if sc > bs then best, bs = c.phr, sc end
  end
  return best
end

-- abbreviations that stand for ordinary phrases (concept role) ------------------------------------------------------------------
VOC.ABBR = {
  sr = "short run", lr = "long run", ur = "unemployment rate", pc = "per capita",
  cb = "central bank", mm = "money multiplier", ms = "money supply", md = "money demand",
  infl = "inflation", unemp = "unemployment", app = "appreciation",
  fe = "full employment", ypot = "full employment output", ntl = "natural rate of unemployment",
  fwd = "forward rate", rer = "real exchange rate", nx = "net exports", gp = "government purchases",
  bc = "business cycle", fx = "foreign exchange", er = "exchange rate", ir = "interest rate",
  mb = "monetary base", cr = "currency ratio", rr = "reserve ratio", ei = "expected inflation", gm = "money growth",
  vel = "velocity of money", rir = "real interest rate", ad = "aggregate demand", pl = "price level", vc = "vault cash",
  cur = "currency held by the public", rsv = "bank reserves", ofe = "output",
}


-- Reviewed causal relationships; no inferred cross-model bridges.
MEAN = { REL = {}, FROM = {}, intents = {} }

-- relations ---------------------------------------------------------------------------------------------------------------------
-- rel(cause, effect, sign, why, ckTitle, opts)   sign = +1 / -1 / 0, or nil with opts.h = { sr = s, lr = s }
--   opts.usek : print the course rule's own sentence for the direction;  opts.pop : how typical the cause is (autocomplete rank)
local function rel(c, e, s, why, ck, o)
  o = o or {}
  local r = { c = c, e = e, s = s, h = o.h, why = why, ck = ck, usek = o.usek, pop = o.pop or 1, note = o.note,
    model = o.model or ((c=="rr" or c=="cr" or c=="mb" or c=="mm") and "money" or nil), assumptions=o.assumptions }
  MEAN.REL[c] = MEAN.REL[c] or {}
  MEAN.REL[c][e] = r
  MEAN.FROM[e] = MEAN.FROM[e] or {}
  MEAN.FROM[e][#MEAN.FROM[e] + 1] = r
end
MEAN.rel = rel

local K_MS = "Money multiplier and the ratios"
rel("rr", "mm", -1, "mm = (cu + 1) / (cu + res): the reserve ratio is in the denominator, so banks that keep more reserves lend less and each unit of base supports less money.", K_MS, { usek = true, pop = 5 })
rel("cr", "mm", -1, "mm = (cu + 1) / (cu + res): with the reserve ratio below 100%, a higher currency ratio lowers the multiplier; at a 100% reserve ratio the multiplier is 1 regardless of the currency ratio.", K_MS, { usek = true, pop = 4 })
rel("rr", "ms", -1, "M = mm x BASE and mm = (cu + 1) / (cu + res): a higher reserve ratio lowers the multiplier, so M falls for a given base.", K_MS, { usek = true, pop = 5 })
rel("cr", "ms", -1, "M = mm x BASE and mm = (cu + 1) / (cu + res): with the reserve ratio below 100%, a higher currency ratio lowers the multiplier, so M falls for a given base (at 100% reserves, M is unchanged).", K_MS, { usek = true, pop = 4 })
rel("mm", "ms", 1, "M = mm x BASE: for a given base, a larger multiplier means more money.", "Who determines the money supply", { pop = 3 })
rel("mb", "ms", 1, "M = mm x BASE: for a given multiplier, more base means proportionally more money.", "Open market operations", { pop = 5 })
rel("mb", "mm", 0, "mm = (cu + 1) / (cu + res) does not contain BASE, so the base does not change the multiplier.", "Who determines the money supply", { pop = 1 })
rel("omo", "mb", 1, "The central bank pays for the bonds with new reserves, so the monetary base rises (selling bonds drains reserves).", "Open market operations", { usek = true, pop = 3 })
rel("omo", "ms", 1, "Buying bonds raises the base, and M = mm x BASE, so the money supply rises (selling bonds lowers it).", "Open market operations", { usek = true, pop = 3 })
rel("fxp", "mb", 1, "The central bank pays for foreign currency with domestic currency, so the base rises (selling foreign currency withdraws it).", "Foreign currency purchases and money", { pop = 2 })
rel("fxp", "ms", 1, "The central bank pays for foreign currency with domestic currency, so money in circulation rises (selling foreign currency withdraws it).", "Foreign currency purchases and money", { usek = true, pop = 2 })
rel("omo", "ir", -1, "Buying securities injects liquidity (reserves), which pushes down the interbank rate and so the federal funds rate (selling securities pushes it up). Chapter 10 10.8.", "Open market operations", { usek = true, pop = 2 })
rel("ms", "rir", 0, "Money is neutral in the long run: the real interest rate and real output are set by real factors, so more money only raises prices (and, with faster money growth, the nominal rate).", "Money neutrality", { pop = 1 })
rel("ms", "ad", 1, "AD = a - b P + c M / P with c > 0: more money shifts aggregate demand right.", "Short run vs long run response to demand", { pop = 3 })
rel("mb", "ad", 1, "More base raises M, and more M shifts aggregate demand right.", "Short run vs long run response to demand", { pop = 1 })
rel("ad", "y", nil, "Short run the price is fixed, so output follows demand. Long run prices adjust and output returns to Ybar.", "Short run vs long run response to demand", { h = { sr = 1, lr = 0 }, usek = true, pop = 3 })
rel("ad", "pl", nil, "Short run the price is fixed. Long run it adjusts: higher demand means a higher price level, output unchanged.", "Short run vs long run response to demand", { h = { sr = 0, lr = 1 }, usek = true, pop = 3 })
rel("ms", "y", nil, "More money shifts AD right: output rises in the short run (price fixed) and returns to Ybar in the long run (money is neutral).", "Money neutrality", { h = { sr = 1, lr = 0 }, pop = 4 })
rel("ms", "pl", nil, "More money shifts AD right: the price level is fixed in the short run and rises in proportion in the long run (money is neutral).", "Money neutrality", { h = { sr = 0, lr = 1 }, pop = 4 })
rel("yb", "y", nil, "A higher Ybar shifts the vertical LRAS right. Short run, output follows demand and does not change; long run Y = new Ybar.", "Supply (productivity) shock", { h = { sr = 0, lr = 1 }, usek = true, pop = 3 })
rel("yb", "pl", nil, "A higher Ybar shifts LRAS right. Short run the price is fixed; long run the price level falls (a negative supply shock raises it).", "Supply (productivity) shock", { h = { sr = 0, lr = -1 }, pop = 3 })
rel("pl", "md", 1, "Md = P x L(Y, i): nominal money demand rises in proportion to the price level.", "Money demand and the price level", { usek = true, pop = 4 })
rel("y", "md", 1, "Md = P x L(Y, i): higher real income raises money demand (less than one for one).", "Money demand and real income", { usek = true, pop = 5 })
rel("ir", "md", -1, "Md = P x L(Y, i): a higher interest rate raises the cost of holding money, so money demand falls.", "Money demand and the interest rate", { usek = true, pop = 5 })
rel("rir", "md", -1, "A higher real interest rate raises the opportunity cost of holding money, so money demand falls.", "Money demand and the interest rate", { usek = true, pop = 3 })
rel("pie", "md", -1, "Higher expected inflation raises the nominal rate i = r + expected inflation, so holding money costs more and money demand falls.", "Money demand and the interest rate", { usek = true, pop = 3 })
rel("ir", "vel", 1, "V = PY/Md = Y / L(Y, i): a higher nominal interest rate lowers real money demand L, so velocity RISES (PS5 Q5c).", "Velocity and money demand", { usek = true, pop = 3 })
rel("y", "vel", 1, "V = Y / L(Y, i) with L = L0 + LY Y - Li i and LY < 1: Y rises more than L does, so velocity RISES (PS5 Q5c).", "Velocity and money demand", { usek = true, pop = 3 })
rel("pl", "vel", 0, "V = PY/Md and Md = P L(Y, i): P cancels, so a change in the price level leaves velocity UNCHANGED (PS5 Q5c).", "Velocity and money demand", { usek = true, pop = 3 })
rel("pie", "ir", 1, "Fisher: i = r + expected inflation, so for a given real rate the nominal rate rises one for one.", "Fisher: nominal rate, inflation", { pop = 3 })
rel("gm", "infl", 1, "Money growth = inflation + etaY x income growth + etai x growth of i: with Y and i fixed, faster money growth means higher inflation.", "Money growth and inflation", { usek = false, pop = 5 })
rel("pie", "infl", 1, "Phillips curve pi = pie - h (u - ubar): higher expected inflation raises actual inflation at a given u.", "Augmented Phillips curve", { pop = 2 })
rel("un", "infl", -1, "Phillips curve pi = pie - h (u - ubar): higher unemployment lowers inflation below expected inflation.", "Augmented Phillips curve", { pop = 3 })
rel("y", "un", -1, "Okun's law: output above full employment goes with unemployment below its natural rate (twice the output gap).", "Okun's law", { pop = 2 })
rel("rir", "fxv", 1, "A higher domestic real interest rate attracts foreign buyers of our assets, raising demand for our currency: it appreciates.", "Domestic real interest rate", { usek = true, pop = 4 })
rel("ir", "fxv", 1, "A higher domestic (real) interest rate attracts foreign buyers of our assets, raising demand for our currency: it appreciates.", "Domestic real interest rate", { usek = true, pop = 2, note = "the interest rate is read as the real rate" })
rel("rir", "nx", -1, "A higher domestic real rate appreciates the currency, so exports fall, imports rise and net exports fall.", "Domestic real interest rate", { pop = 2 })
rel("y", "nx", -1, "Higher domestic income raises imports, so net exports fall.", "Domestic income", { pop = 4 })
rel("y", "fxv", -1, "Higher domestic income raises imports: people sell domestic currency to buy foreign, so it depreciates.", "Domestic income", { usek = true, pop = 2 })
rel("yf", "nx", 1, "Higher foreign income raises foreign demand for our goods, so net exports rise.", "Foreign income", { usek = true, pop = 3 })
rel("yf", "fxv", 1, "Higher foreign income raises demand for our goods and so for our currency: it appreciates.", "Foreign income", { pop = 2 })
rel("rf", "fxv", -1, "A higher foreign real interest rate pulls funds abroad: the domestic currency depreciates.", "Foreign real interest rate", { usek = true, pop = 3 })
rel("rf", "nx", 1, "A higher foreign real rate depreciates our currency, so net exports rise.", "Foreign real interest rate", { pop = 2 })
rel("infl", "fxv", -1, "Under PPP, higher domestic inflation than abroad makes the domestic currency depreciate by about the inflation difference.", "Inflation and the exchange rate", { usek = true, pop = 4 })
rel("fxv", "nx", nil, "J-curve: quantities adjust slowly. A stronger currency makes our goods dearer abroad: the trade balance can RISE first, then in the long run exports fall, imports rise and net exports FALL. A weaker currency does the reverse: net exports FALL first, then RISE in the long run.", "J-curve", { h = { sr = 1, lr = -1 }, pop = 3 })
rel("rer", "nx", nil, "A higher real exchange rate (real appreciation) makes our goods dearer relative to foreign goods: the trade balance can rise briefly (J-curve), but in the long run exports fall, imports rise and net exports FALL.", "J-curve", { h = { sr = 1, lr = -1 }, pop = 2 })
rel("er", "nx", nil, "A higher e (a stronger domestic currency) makes our goods dearer abroad: net exports rise first (J-curve) and fall in the long run.", "J-curve", { h = { sr = 1, lr = -1 }, pop = 1 })


MEAN.CHAINS = {
    {"rr", "mm", "ms"}, {"cr", "mm", "ms"}, {"fxp", "mb", "ms"},
    {"mm", "ms", "ad"}, {"mm", "ms", "y"}, {"mm", "ms", "pl"}, {"mb", "ms", "ad"}, {"rr", "ms", "ad"}, {"cr", "ms", "ad"},
    {"mb", "ms", "y"}, {"mb", "ms", "pl"}, {"rr", "ms", "y"},
    {"rr", "ms", "pl"}, {"cr", "ms", "y"}, {"cr", "ms", "pl"}
  }

-- Source-tagged conceptual content.
CONCEPT = { list = {}, groups = {}, order = {} }
local function CK(r)
  CONCEPT.list[#CONCEPT.list + 1] = r
  if not CONCEPT.groups[r.g] then CONCEPT.groups[r.g] = {}; CONCEPT.order[#CONCEPT.order + 1] = r.g end
  local gl = CONCEPT.groups[r.g]
  gl[#gl + 1] = r
end

-- ===== BUSINESS CYCLE (BusinessCycle.pptx, Chapter 9) ============================================================
local BCs = "BusinessCycle.pptx"
CK{ g = "Business cycle", t = "What a business cycle is", cues = { { "business cycle", "what" }, { "business cycle", "feature*" }, { "business cycle", "defin*" }, { "business cycle", "properties" } },
    a = "Fluctuations in aggregate economic activity with three features: (1) expansions and contractions, (2) macro variables comove, (3) the fluctuations recur and persist.",
    src = BCs .. " 2, 11; Chapter 9 9.1", doc = "ch9", key = "bc" }
CK{ g = "Business cycle", t = "Peak, trough, expansion, contraction", cues = { { "peak" }, { "trough" }, { "through" }, { "recession" }, { "expansion*" }, { "contraction*" }, { "depression" },
      { "business cycle", "peak", "what" }, { "business cycle", "trough", "what" }, { "business cycle", "through", "what" }, { "business cycle", "recession", "what" },
      { "business cycle", "expansion*", "what" }, { "business cycle", "contraction*", "what" }, { "business cycle", "peak" }, { "business cycle", "trough" } },
    a = "Peak = highest point of an expansion (activity stops rising). Trough = lowest point of a contraction. Expansion = trough to peak. Contraction (recession) = peak to trough; a very large recession is a depression. One cycle = peak to peak (or trough to trough).",
    src = BCs .. " 3-4; Chapter 9 ex. 1", doc = "ch9", key = "bc" }
CK{ g = "Business cycle", t = "Procyclical / countercyclical / acyclical", cues = { { "procyclical" }, { "countercyclical" }, { "acyclical" } },
    a = "Procyclical: moves in the same direction as overall activity. Countercyclical: opposite direction. Acyclical: no clear pattern.",
    src = BCs .. " 6; Chapter 9 ex. 2", doc = "ch9", key = "comove" }
CK{ g = "Business cycle", t = "Leading / coincident / lagging", cues = { { "leading" }, { "lagging" }, { "coincident" }, { "lagging", "indicator*" } },
    a = "Leading: moves before overall activity (predicts peaks and troughs). Coincident: moves at the same time. Lagging: moves after.",
    src = BCs .. " 6, 9; Chapter 9 ex. 3", doc = "ch9", key = "comove" }
CK{ g = "Business cycle", t = "Seasonal cycle vs business cycle", cues = { { "seasonal" } },
    a = "A seasonal cycle follows the calendar (production is low in Q1, high in Q4). Business-cycle expansions and contractions are not tied to the calendar. Data are often seasonally adjusted to remove the seasonal part.",
    src = BCs .. " 12", doc = "ch9", key = "bc" }
CK{ g = "Business cycle", t = "Classical vs Keynesian", cues = { { "classical" }, { "keynesian" } },
    a = "Classical: prices adjust quickly, recessions are short, no need for government intervention. Keynesian: prices and wages adjust slowly, recessions can be long, intervention may be desirable.",
    src = BCs .. " 14, 33", doc = "ch9", key = "adas" }
CK{ g = "Business cycle", t = "Why shocks and a model", cues = { { "business cycle", "theory" }, { "business cycle", "explain*" }, { "what explains", "business cycle" }, { "cause*", "business cycle*" }, { "cause*", "recession*" }, { "cause*", "fluctuation*" }, { "source*", "business cycle*" } },
    a = "Business cycles are caused by SHOCKS that change the economy's fundamental conditions: aggregate DEMAND shocks (money, government purchases, confidence) and aggregate SUPPLY shocks (productivity, oil prices). A MODEL (AD with short-run and long-run supply) shows how the economy responds. Classical view: mainly supply shocks, prices adjust fast. Keynesian view: demand shocks matter because prices are sticky.",
    src = BCs .. " 14", doc = "ch9", key = "adas" }
CK{ g = "Aggregate demand and supply", t = "The three curves", cues = { { "aggregate demand", "aggregate supply" }, { "sras", "lras" }, { "short run", "long run", "supply", "curve*" } },
    a = "AD slopes down (higher P, lower Y) and = C + I + G + NX. Short-run supply is horizontal at the sticky price (firms produce whatever is demanded). Long-run supply is vertical at full-employment output Ybar. SR equilibrium: AD meets SRAS. LR equilibrium: AD meets LRAS (and SRAS).",
    src = BCs .. " 15-28; Chapter 9 9.4", doc = "ch9", key = "adas" }
CK{ g = "Aggregate demand and supply", t = "Short run vs long run response to demand", cues = { { "short run", "demand", "output", "price" }, { "demand shock*" }, { "aggregate demand", "shift*" } },
    up = "POSITIVE demand shock (AD up): short run, P is fixed so output RISES above Ybar. Then P rises over time (SRAS shifts up) and output returns to Ybar. Long run: P HIGHER, Y unchanged. (Y > Ybar means prices rise.)",
    dn = "NEGATIVE demand shock (AD down): short run, P is fixed so output FALLS below Ybar. Then P falls over time and output returns to Ybar. Long run: P LOWER, Y unchanged.",
    ca = { "demand", "money", "government purchases", "consumption", "optimis*", "pessimis*" }, src = BCs .. " 20, 34-41; Chapter 9 ex. 5", doc = "ch9", key = "shocks" }
CK{ g = "Aggregate demand and supply", t = "Supply (productivity) shock", cues = { { "supply shock*" }, { "productivity shock*" }, { "full employment output", "shock*" }, { "ybar", "shock*" }, { "productivity", "ai" } },
    up = "POSITIVE supply shock (Ybar up): the LRAS shifts right. Short run, P is fixed so output follows demand and does not change. Long run: Y = new higher Ybar and P FALLS.",
    dn = "NEGATIVE supply shock (Ybar down): the LRAS shifts left. Short run, P is fixed so output follows demand (no change). Long run: Y = new lower Ybar and P RISES (Ch 9 ex. 6: P 50 to 55).",
    ca = { "productivity", "supply", "ybar", "full employment output" }, src = BCs .. " 34; Chapter 9 ex. 6", doc = "ch9", key = "shocks" }
CK{ g = "Aggregate demand and supply", t = "How the economy returns to the long run", cues = { { "price*", "adjust*", "full employment" }, { "output", "above", "full employment" }, { "output", "below", "full employment" } },
    a = "If Y is below Ybar, P declines (SRAS shifts down) and Y rises toward Ybar. If Y is above Ybar, P rises and Y falls toward Ybar. Long run: P is fully flexible and Y = Ybar.",
    src = BCs .. " 19, 29-32", doc = "ch9", key = "adas" }
CK{ g = "Aggregate demand and supply", t = "Money supply change with expectations", cues = { { "unanticipated", "money" }, { "unexpected", "money" }, { "surprise", "money" }, { "expected price", "money" } },
    a = "Extended model: SRAS is Y = Ybar + b(P - Pe). An UNANTICIPATED rise in M raises P and Y in the first period (Pe is still the old price). Next period Pe catches up to last period's P, so Y falls back toward Ybar. Long run: Y = Ybar, P higher in proportion (money is neutral).",
    src = "Chapter 9 ex. 7-10", doc = "ch9", key = "expect" }
CK{ g = "Aggregate demand and supply", t = "Money neutrality", cues = { { "neutral*", "money" }, { "money", "long run", "output" }, { "increase*", "money", "long run" } },
    a = "In the long run an increase in the money supply only raises the nominal price level; real output stays at full employment. Short run effects on output come from sticky prices / unexpected changes.",
    src = "Chapter 9 ex. 10", doc = "ch9", key = "expect" }
CK{ g = "Phillips curve and Okun", t = "Augmented Phillips curve", cues = { { "phillips" } },
    a = "pi = pie - h (u - ubar): actual inflation equals expected inflation minus h times the gap between unemployment and its natural rate. u below ubar means inflation ABOVE expected (u above ubar: below). Stagflation = high inflation with high unemployment.",
    src = "Chapter 9 9.6, ex. 11-12", doc = "ch9", key = "phillips" }
CK{ g = "Phillips curve and Okun", t = "Okun's law", cues = { { "okun" } },
    a = "(Y - Ybar)/Ybar = -2 (u - ubar) in the text: unemployment above the natural rate goes with output BELOW full employment, by twice the unemployment gap.",
    src = "Chapter 9 ex. 13-14", doc = "ch9", key = "phillips" }
CK{ g = "Phillips curve and Okun", t = "Stagflation / natural rate", cues = { { "stagflation" }, { "natural rate", "unemployment", "inflation" } },
    a = "Using inflation to push unemployment below its natural rate does not last: once expectations catch up (pie rises), unemployment returns to ubar and inflation stays high. The 1970s result was stagflation: high inflation with high unemployment.",
    src = "Chapter 9 9.6", doc = "ch9", key = "phillips" }

-- ===== MONEY (Money.pptx, Chapter 10) ============================================================================
local Ms = "Money.pptx"
CK{ g = "Money demand and inflation", t = "What money is, its functions", cues = { { "functions of money" }, { "what is money" }, { "medium of exchange" }, { "unit of account" }, { "store of value" } },
    a = "Money = any asset widely used and accepted as payment. Functions: medium of exchange, unit of account, store of value. Money supply = cash plus bank deposits (banks matter for the supply).",
    src = Ms .. " 2-5, 36", doc = "ch10", key = "moneydef" }
CK{ g = "Money demand and inflation", t = "Money demand and the price level", cues = { { "money demand", "price level" }, { "demand", "money", "nominal price" }, { "md", "price" } },
    up = "A HIGHER price level raises nominal money demand PROPORTIONALLY (Md = P L(Y,i); price elasticity close to 1).",
    dn = "A LOWER price level lowers nominal money demand proportionally.",
    ca = { "price level", "nominal price", "prices" }, src = Ms .. " 10, 19; Chapter 10 ex. 1", doc = "ch10", key = "mdemand" }
CK{ g = "Money demand and inflation", t = "Money demand and real income", cues = { { "money demand", "real income" }, { "money demand", "income" }, { "demand", "money", "output" } },
    up = "HIGHER real income raises money demand, but LESS than one-for-one (income elasticity positive, below 1).",
    dn = "LOWER real income lowers money demand, but less than one-for-one.",
    ca = { "real income", "income", "output" }, src = Ms .. " 11, 19; Chapter 10 ex. 1", doc = "ch10", key = "mdemand" }
CK{ g = "Money demand and inflation", t = "Money demand and the interest rate", cues = { { "money demand", "interest rate" }, { "demand", "money", "interest" }, { "opportunity cost", "money" } },
    up = "A HIGHER interest rate (real rate, or expected inflation, which raises the nominal rate) LOWERS money demand: holding money costs more (interest elasticity negative and small).",
    dn = "A LOWER interest rate RAISES money demand: the opportunity cost of holding money falls.",
    ca = { "interest", "expected inflation", "real interest" }, src = Ms .. " 12, 19; Chapter 10 ex. 1", doc = "ch10", key = "mdemand" }
CK{ g = "Money demand and inflation", t = "Velocity of money", cues = { { "velocity" } },
    a = "V = PY/M: the number of times a unit of money is used per year. Fewer cash holdings for the same income (e.g. paid every two weeks, or more bank trips) means HIGHER velocity. Change in V (%): gV = gP + gY - gM.",
    src = Ms .. " 20-24; Chapter 10 ex. 3-4", doc = "ch10", key = "velocity" }
CK{ g = "Money demand and inflation", t = "Cash management (bank trips)", cues = { { "trips", "cash" }, { "bank", "average cash" }, { "average cash", "holding*" } },
    a = "With n trips per period you withdraw spending/n each time and spend it evenly, so average cash holding = spending/(2n). More trips means a LOWER average cash holding (and higher velocity).",
    src = Ms .. " 13-14; Chapter 10 ex. 2", doc = "ch10", key = "cash" }
CK{ g = "Money demand and inflation", t = "Money growth and inflation", cues = { { "money growth", "inflation" }, { "quantity theory" }, { "money supply", "inflation", "grow*" } },
    a = "Money market equilibrium M = P L(Y,i) in growth rates: money growth = inflation + etaY x income growth + etai x growth of i. Holding Y and i fixed, inflation equals money growth minus etaY x gY. Faster money growth means higher inflation.",
    src = Ms .. " 25-29; Chapter 10 10.5", doc = "ch10", key = "growth" }
CK{ g = "Money demand and inflation", t = "Fisher: nominal rate, inflation", cues = { { "fisher" }, { "nominal interest rate", "expected inflation" }, { "real interest rate", "inflation", "nominal" } },
    a = "i = r + expected inflation. For a given real rate r, higher expected inflation (from higher expected money growth) raises the NOMINAL interest rate one-for-one. Real rate = nominal rate - inflation.",
    src = Ms .. " 30-32; Chapter 10 ex. 5", doc = "ch10", key = "growth" }
CK{ g = "Money supply", t = "Who determines the money supply", cues = { { "determinants", "money supply" }, { "money supply", "central bank", "banks", "public" } },
    a = "Three players: the central bank (controls the monetary base), banks (hold reserves, make loans), the public (decides currency vs deposits). M = multiplier x BASE, mm = (cu+1)/(cu+res).",
    src = Ms .. " 37-57", doc = "ch10", key = "multiplier" }
CK{ g = "Money supply", t = "Money multiplier and the ratios", cues = { { "currency ratio", "money supply" }, { "reserve ratio", "money supply" }, { "reserve requirement", "money supply" }, { "currency ratio", "multiplier" }, { "money multiplier", "reserve ratio" }, { "money multiplier", "currency ratio" }, { "multiplier", "reserve*" }, { "multiplier", "currency" }, { "bank", "hold*", "more reserves" } },
    up = "A HIGHER reserve ratio (banks keep more reserves) or higher currency ratio (public holds more cash) LOWERS the money multiplier, so the money supply falls for a given base. (mm = (cu+1)/(cu+res).)",
    dn = "A LOWER reserve ratio or currency ratio RAISES the money multiplier and the money supply for a given base.",
    ca = { "reserve ratio", "reserve requirement", "currency ratio", "reserve*", "currency" }, src = Ms .. " 53-57, 65; Chapter 10 10.7", doc = "ch10", key = "multiplier" }
CK{ g = "Money supply", t = "Open market operations", cues = { { "open market" }, { "central bank", "buys", "securities" }, { "central bank", "sells", "securities" }, { "fed", "purchase*", "securities" } },
    up = "OPEN MARKET PURCHASE: the central bank prints money and buys securities, so the monetary base rises and the money supply rises (by the multiplier).",
    dn = "OPEN MARKET SALE: the central bank sells securities for money, so the base and the money supply fall.",
    ca = { "purchase*", "buys", "buy" }, src = Ms .. " 41-45; ExchangeRateMarket2 15", doc = "ch10", key = "tools" }
CK{ g = "Money supply", t = "Other monetary policy tools", cues = { { "discount rate" }, { "discount window" }, { "reserve requirement*" }, { "interest", "paid", "reserves" }, { "monetary policy tools" } },
    a = "Tools: open market operations; discount window lending (the discount rate); reserve requirements (fraction of deposits banks must hold); interest paid on bank reserves (affects the multiplier); foreign currency operations.",
    src = "ExchangeRateMarket2.pptx 15; Money.pptx 41-52", doc = "ch10", key = "tools" }
CK{ g = "Money supply", t = "Foreign currency purchases and money", cues = { { "intervene*", "money supply" }, { "central bank", "foreign currenc*", "money" }, { "purchase*", "foreign currenc*" }, { "international reserves", "money" } },
    up = "When the central bank BUYS foreign currency (international reserves) it pays with domestic currency, so money in circulation (and reserves) RISE.",
    dn = "When the central bank SELLS foreign currency it takes in domestic currency, so money in circulation and foreign reserves FALL.",
    ca = { "purchase*", "buys", "buy" }, src = "ExchangeRateMarket2.pptx 15, 27; Chapter 12 ex. 6", doc = "ch12", key = "intervene" }
CK{ g = "Money supply", t = "Taylor rule", cues = { { "taylor" } },
    a = "The Taylor rule links the central bank's target interest rate (e.g. the federal funds rate) to two policy targets: inflation and an indicator of activity (e.g. GDP growth). Higher inflation or activity calls for a higher rate.",
    src = "Chapter 10 ex. 11", doc = "ch10", key = "taylor" }

-- ===== EXCHANGE RATE MARKET (ExchangeRateMarket1/2, Chapter 11) ====================================================
local E1, E2 = "ExchangeRateMarket1.pptx", "ExchangeRateMarket2.pptx"
CK{ g = "Exchange rate market", t = "Spot vs forward rate", cues = { { "spot", "forward" }, { "forward rate" }, { "forward market" } },
    a = "Spot rate = price for immediate delivery; forward rate = price agreed today for delivery (and payment) in the future. Forwards let you hedge a known future payment or speculate on an expected spot rate.",
    src = E1 .. " 14-18; Chapter 11 ex. 1", doc = "ch11", key = "forward" }
CK{ g = "Exchange rate market", t = "Hedging with a forward", cues = { { "hedge" }, { "hedging" } },
    a = "To hedge a payment in foreign currency due later, buy that currency in the forward market today: the forward rate is known now, so the dollar cost of the future payment is fixed (e.g. 20,000 pesos in six months: buy pesos six months forward).",
    src = "Chapter 11 ex. 5", doc = "ch11", key = "forward" }
CK{ g = "Exchange rate market", t = "Speculating with a forward", cues = { { "speculat*" } },
    a = "If you expect the future spot price of a currency to be HIGHER than today's forward price, buy it forward and resell at the spot price (profit = expected spot - forward per unit). If you expect it to be lower, sell forward. The prediction may be wrong, so there is a risk of loss.",
    src = "Chapter 11 ex. 6", doc = "ch11", key = "forward" }
CK{ g = "Exchange rate market", t = "Arbitrage", cues = { { "arbitrage" } },
    a = "Buy the currency where it is cheap and sell it where it is expensive. Buying raises the low price and selling lowers the high price, so the two prices become equal. (Frankfurt 0.9 vs Zurich 0.91 euros per franc: buy francs in Frankfurt, sell in Zurich.)",
    src = E1 .. " 16-18; Chapter 11 ex. 4", doc = "ch11", key = "forward" }
CK{ g = "Exchange-rate policy", t = "Peg: supply of the pegged-to currency moves", cues = { { "peg*", "supply", "shift*" }, { "peg*", "supply", "dollar*", "central bank" }, { "peg*", "supply", "dollar*", "shift*" }, { "peg*", "supply", "left" }, { "peg*", "supply", "right" }, { "fixed", "supply", "shift*", "central bank" } },
    up = "SUPPLY of the base currency (dollars) shifts RIGHT: at the peg there is excess SUPPLY, so the e would fall; the central bank must BUY the base currency (it sells its own).",
    dn = "SUPPLY of the base currency (dollars) shifts LEFT: at the peg there is excess DEMAND for the base currency, so e would rise; the central bank must SELL the base currency (dollars) to keep the peg.",
    ca = { "supply" }, src = "Chapter 12 ex. 9; ExchangeRateMarket2.pptx (fixed rates)", doc = "ch12", key = "intervene" }
CK{ g = "Exchange-rate policy", t = "Peg: demand for the pegged-to currency moves", cues = { { "peg*", "demand", "shift*" }, { "peg*", "demand", "dollar*", "shift*" }, { "peg*", "demand", "dollar*", "central bank" }, { "peg*", "demand", "left" }, { "peg*", "demand", "right" }, { "fixed", "demand", "shift*", "central bank" } },
    up = "DEMAND for the base currency (dollars) shifts RIGHT: at the peg there is excess DEMAND, so e would rise; the central bank must SELL the base currency to keep the peg.",
    dn = "DEMAND for the base currency (dollars) shifts LEFT: at the peg there is excess SUPPLY; the central bank must BUY the base currency to keep the peg.",
    ca = { "demand" }, src = "Chapter 12 ex. 9; ExchangeRateMarket2.pptx (fixed rates)", doc = "ch12", key = "intervene" }
CK{ g = "Exchange rate market", t = "Base currency, supply and demand", cues = { { "base currency" }, { "demand", "supply", "currenc*", "market" } },
    a = "Choose a base currency; its price e is the amount of the other currency needed to buy one unit of it. Demand for the base currency falls on the demand curve as e rises. A LOWER demand for the OTHER currency equals a LOWER SUPPLY of the base currency (people sell less base currency to buy it).",
    src = E1 .. "; Chapter 11 11.1", doc = "ch11", key = "fxmarket" }
CK{ g = "Exchange rate market", t = "Demand shift for the base currency", cues = { { "demand", "yen*" }, { "demand", "pound*" }, { "demand", "euro*" }, { "demand", "dollar*", "shift*" }, { "demand", "currenc*", "shift*" }, { "demand", "decrease*", "currenc*" }, { "demand", "increase*", "currenc*" }, { "negative news", "demand" } },
    up = "Demand for the base currency shifts RIGHT: its price e RISES (it appreciates) and the quantity traded RISES.",
    dn = "Demand for the base currency shifts LEFT (e.g. bad news about that economy): e FALLS (it depreciates) and the quantity traded FALLS.",
    ca = { "demand" }, src = "Chapter 11 ex. 2", doc = "ch11", key = "fxmarket" }
CK{ g = "Exchange rate market", t = "Supply shift of the base currency", cues = { { "supply", "yen*", "shift*" }, { "supply", "currenc*", "shift*" }, { "demand for dollars" }, { "demand for pesos" }, { "demand for francs" } },
    up = "Supply of the base currency shifts RIGHT: its price e FALLS (depreciates) and the quantity traded RISES.",
    dn = "Supply of the base currency shifts LEFT (e.g. lower demand for the other currency): e RISES (the base appreciates) and the quantity traded FALLS.",
    ca = { "supply" }, src = "Chapter 11 ex. 3", doc = "ch11", key = "fxmarket" }
CK{ g = "Real exchange rate and PPP", t = "Real exchange rate", cues = { { "real exchange rate" }, { "real exchange rates" }, { "nominal", "real", "exchange rate*" }, { "rer" } },
    a = "RER = e x P / Pf (e = foreign currency per unit of domestic currency). RER above 1: domestic goods are MORE expensive than foreign goods (domestic currency overvalued; real appreciation if RER rises). RER below 1: cheaper (undervalued).",
    src = E2 .. " 13; Chapter 11 ex. 7-8", doc = "ch11", key = "ppp" }
CK{ g = "Real exchange rate and PPP", t = "Purchasing power parity", cues = { { "purchasing power" }, { "ppp" } },
    a = "PPP: e x P / Pf = 1, so the real exchange rate is constant. In growth rates: %change in e = Pf inflation - P inflation. A country with HIGHER inflation should see its currency DEPRECIATE by about the inflation difference. It holds roughly in the long run, not the short run (the RER deviates from 1 a lot).",
    src = E2 .. " 13; Chapter 11 ex. 10-11", doc = "ch11", key = "ppp" }
CK{ g = "Real exchange rate and PPP", t = "Big Mac index", cues = { { "big mac" } },
    a = "Compare the dollar price of a Big Mac abroad to the US price. Cheaper abroad: that currency is undervalued and PPP predicts it should APPRECIATE. Dearer abroad: overvalued, so it should DEPRECIATE.",
    src = "Chapter 11 ex. 8-9; PS6 Q2", doc = "ch11", key = "ppp" }
CK{ g = "Real exchange rate and PPP", t = "Inflation and the exchange rate", cues = { { "inflation", "exchange rate", "currency" }, { "low inflation", "currency" }, { "high inflation", "currency" }, { "inflation", "apprec*" }, { "inflation", "deprec*" } },
    up = "HIGHER domestic inflation (than abroad) makes the domestic currency DEPRECIATE (by about the inflation difference under PPP). Monetary discipline therefore matters for a fixed rate.",
    dn = "LOWER domestic inflation (than abroad) makes the domestic currency APPRECIATE under PPP (the real exchange rate stays constant).",
    ca = { "inflation" }, src = E2 .. " 13, 37", doc = "ch11", key = "ppp" }

-- ===== NET EXPORTS AND THE EXCHANGE RATE (ExchangeRateMarket2, Chapter 12) =======================================
CK{ g = "Net exports and exchange rate", t = "J-curve", cues = { { "j curve" }, { "j-curve" }, { "trade balance", "short run", "depreciat*" } },
    a = "After a nominal DEPRECIATION the trade balance FALLS in the short run (quantities are slow to change, imports now cost more) and RISES in the long run (exports up, imports down). After an appreciation it is the reverse.",
    src = E2 .. " 4-5; Chapter 12 ex. 1-3", doc = "ch12", key = "nex" }
CK{ g = "Net exports and exchange rate", t = "Real depreciation / appreciation and net exports", cues = { { "net exports", "weak*" }, { "net exports", "stronger" }, { "net exports", "real", "depreciat*" }, { "net exports", "real", "apprec*" }, { "weaker", "currency" } },
    up = "A STRONGER domestic currency (real terms) lowers exports and raises imports: net exports FALL in the long run (in the short run the trade balance can rise first).",
    dn = "A WEAKER domestic currency (real terms) raises exports and lowers imports: net exports RISE in the long run (in the short run the trade balance can fall first: J-curve).",
    ca = { "stronger", "apprec*", "weaker", "deprec*" }, src = E2 .. " 3-5; Chapter 12 ex. 1-2", doc = "ch12", key = "nex" }
CK{ g = "Net exports and exchange rate", t = "Domestic income", cues = { { "domestic", "income", "exchange rate" }, { "domestic", "output", "net exports" }, { "income", "net exports" }, { "output", "exchange rate", "trade balance" } },
    up = "HIGHER domestic income/output raises imports, so net exports FALL and the domestic currency DEPRECIATES (people sell domestic currency to buy foreign).",
    dn = "LOWER domestic income/output lowers imports, so net exports RISE and the domestic currency APPRECIATES.",
    ca = { "income", "output" }, src = E2 .. " 7-8; Chapter 12 ex. 4", doc = "ch12", key = "nex" }
CK{ g = "Net exports and exchange rate", t = "Foreign income", cues = { { "foreign", "income", "exchange rate" }, { "foreign", "output", "net exports" }, { "foreign income" } },
    up = "HIGHER foreign income raises foreign demand for our goods: net exports RISE and the domestic currency APPRECIATES.",
    dn = "LOWER foreign income lowers foreign demand: net exports FALL and the domestic currency DEPRECIATES.",
    ca = { "foreign" }, src = E2 .. " 8", doc = "ch12", key = "nex" }
CK{ g = "Net exports and exchange rate", t = "Domestic real interest rate", cues = { { "real interest rate", "exchange rate" }, { "real interest rate", "net exports" }, { "interest rate", "currency", "apprec*" }, { "domestic", "real interest" } },
    up = "A HIGHER domestic real interest rate attracts foreign buyers of our assets, raising the demand for our currency: it APPRECIATES, and net exports FALL.",
    dn = "A LOWER domestic real interest rate reduces demand for our assets and currency: it DEPRECIATES, and net exports RISE.",
    ca = { "interest" }, src = E2 .. " 7-8; Chapter 12 ex. 5", doc = "ch12", key = "nex" }
CK{ g = "Net exports and exchange rate", t = "Foreign real interest rate", cues = { { "foreign", "real interest" }, { "foreign", "interest rate", "currency" } },
    up = "A HIGHER foreign real interest rate pulls funds abroad: the domestic currency DEPRECIATES and net exports RISE.",
    dn = "A LOWER foreign real interest rate: the domestic currency APPRECIATES and net exports FALL.",
    ca = { "foreign" }, src = E2 .. " 8", doc = "ch12", key = "nex" }

-- ===== EXCHANGE-RATE POLICY (ExchangeRateMarket2, Chapter 12) ======================================================
CK{ g = "Exchange-rate policy", t = "Fixed rates and monetary independence", v = "FALSE",
    cues = { { "fixed", "monetary", "independen*" }, { "peg*", "monetary", "independen*" }, { "fixed", "monetary policy", "stabiliz*" } },
    a = "With a fixed exchange rate the central bank must buy or sell foreign currency to hold the peg, so it gives up monetary policy as a stabilization tool (and the interest rate is tied to the anchor country's). A flexible rate keeps monetary independence.",
    src = "ExchangeRateMarket2.pptx (fixed vs flexible); Chapter 12", doc = "ch12", key = "prosandcons" }
CK{ g = "Exchange-rate policy", t = "Floating vs fixed", cues = { { "flexible", "fixed" }, { "floating", "fixed" }, { "clean float" }, { "managed float" }, { "extreme peg" }, { "exchange rate", "regime*" } },
    a = "Floating/flexible: authorities do not systematically intervene (clean float, or managed float). Fixed: authorities stand ready to buy or sell foreign currency to balance demand and supply at the target rate: an extreme peg (one rate) or a peg within a band.",
    src = E2 .. " 18; Chapter 12 ex. 7", doc = "ch12", key = "regimes" }
CK{ g = "Exchange-rate policy", t = "Why intervene", cues = { { "rational*", "polic*", "exchange rate" }, { "why", "central bank", "intervene*" }, { "why", "intervene*", "exchange rate" } },
    a = "To reduce speculative fluctuations; to prevent an appreciation (protect exports); to prevent a depreciation (keep import prices low).",
    src = E2 .. " 17", doc = "ch12", key = "regimes" }
CK{ g = "Exchange-rate policy", t = "Defend a peg: which way to trade", cues = { { "defend*", "deprec*" }, { "defend*", "apprec*" }, { "peg*", "deprec*" }, { "peg*", "apprec*" }, { "peg*", "buy", "sell" }, { "keep*", "exchange rate", "buy", "sell" } },
    a = "Compare the market rate with the peg. If the foreign currency (the one pegged to, e.g. dollars) would APPRECIATE (the domestic currency would DEPRECIATE) the central bank must SELL foreign currency: it loses reserves and the money supply falls. If the domestic currency would APPRECIATE (foreign currency depreciates) it must BUY foreign currency: reserves and the money supply rise. Amount = excess demand (sell) or excess supply (buy) of foreign currency at the peg.",
    src = E2 .. " 20-21, 25-26; Chapter 12 ex. 8-9", doc = "ch12", key = "intervene" }
CK{ g = "Exchange-rate policy", t = "Source of foreign currency", cues = { { "where", "foreign currency", "intervene*" }, { "foreign reserves" } },
    a = "The central bank uses its stock of foreign reserves. If short, it can borrow from other countries or international institutions (IMF). Currency bought is added to reserves or used to repay foreign debt.",
    src = E2 .. " 22-27", doc = "ch12", key = "intervene" }
CK{ g = "Exchange-rate policy", t = "Exchange controls", cues = { { "exchange control*" }, { "capital control*" } },
    a = "Direct controls restrict private demand or supply of currency (e.g. all foreign proceeds go to the monetary authority; China limits residents to $50,000 a year, capping the demand for dollars at 8 billion). Another tool: change the domestic interest rate to move short-term capital flows.",
    src = E2 .. " 19, 32-33", doc = "ch12", key = "intervene" }
CK{ g = "Exchange-rate policy", t = "Fixed vs flexible: pros and cons", cues = { { "pros", "cons", "fixed" }, { "advantage*", "fixed", "exchange" }, { "arguments", "fixed" }, { "monetary discipline" }, { "fixed exchange rate", "favor*" } },
    a = "Micro: fixed rates remove exchange-rate risk and encourage trade (favors FIXED). Macro: with a fixed rate the country loses the exchange rate and monetary independence for stabilization (favors FLEXIBLE). Monetary discipline: a peg limits money creation, which helps high-inflation countries (favors FIXED).",
    src = E2 .. " 34-37; Chapter 12 ex. 10", doc = "ch12", key = "prosandcons" }
CK{ g = "Exchange-rate policy", t = "Currency crisis: causes", cues = { { "currency crisis", "cause*" }, { "currency crisis", "force*" }, { "what", "lead*", "currency crisis" }, { "currency crisis" } },
    a = "Main forces: waves of over-borrowing; negative international shocks; foreign-currency denominated external debt (exposure to exchange-rate risk); excessive short-term foreign borrowing (volatile short-term lending); global contagion.",
    src = E2 .. " 41; Chapter 12 ex. 11", doc = "ch12", key = "crisis" }
CK{ g = "Exchange-rate policy", t = "Currency crisis: prevention and resolution", cues = { { "prevent*", "currency crisis" }, { "resolve", "currency crisis" }, { "imf" }, { "bailout" } },
    a = "Prevent: policies that avoid over-borrowing; avoid short-term borrowing in foreign currency; better bank regulation and supervision; (controversial) avoid fixed rates, impose capital controls, no IMF bailouts. Resolve: rescue package (IMF, World Bank, governments) and debt restructuring.",
    src = E2 .. " 42-44; Chapter 12 ex. 12", doc = "ch12", key = "crisis" }

-- ===== GOODS + MONEY MARKET (Chapter 12, PS6 Q5-Q6) =====================================================================
CK{ g = "Goods and money market", t = "Crowding out", cues = { { "government purchases", "interest rate" }, { "crowd*" }, { "government purchases", "long run" }, { "g", "increase*", "full employment", "interest" } },
    up = "Long run (Y = Ybar): HIGHER government purchases raise the real interest rate, which lowers C, I and NX (crowding out) by the same total as the rise in G; the real exchange rate R also rises (PS6 Q6c). Short run (P fixed): Y and r both rise.",
    dn = "Long run (Y = Ybar): LOWER government purchases lower r, raising C, I, NX. Short run (P fixed): Y and r both fall.",
    ca = { "government purchases", "g" }, src = "PS6 Q5(b), Q6(c)", doc = "ch12", key = "goodsmoney" }
CK{ g = "Goods and money market", t = "How to solve the goods + money system", cues = { { "goods market", "money market" } },
    a = "Goods market: Y = C + I + G + NX with the given C, I, NX. Money market: M/P = L(Y, r). LONG RUN: set Y = Ybar, solve r from the goods market, then P from the money market. SHORT RUN: P is fixed (use the earlier long-run P), solve Y and r together from both equations. If output is always at Ybar and there is no money market, just solve r from Y = Ybar.",
    src = "PS6 Q5-Q6", doc = "ch12", key = "goodsmoney" }


-- true / false statements from PS6 Q3 (verdict in v)
CK{ g = "Real exchange rate and PPP", t = "PPP and a constant real exchange rate", v = "TRUE",
    cues = { { "purchasing power", "real exchange rate", "constant" }, { "ppp", "real exchange rate", "constant" }, { "purchasing power parity", "rer", "constant" } },
    a = "If PPP holds over time the nominal rate changes to exactly offset the inflation difference, so RER = e x P / Pf stays constant (e P / Pf = 1).",
    src = "PS6 Q3(b); ExchangeRateMarket2.pptx 13", doc = "ch11", key = "ppp" }
CK{ g = "Real exchange rate and PPP", t = "Low inflation and appreciation", v = "TRUE",
    cues = { { "low*", "inflation", "apprec*", "ppp" }, { "relatively low", "inflation", "currency" }, { "low*", "inflation", "apprec*", "purchasing power" } },
    a = "RER = e x P/Pf must stay constant. If domestic P grows less than Pf, e must RISE: more foreign currency per unit of domestic currency, so the domestic currency APPRECIATES.",
    src = "PS6 Q3(d)", doc = "ch11", key = "ppp" }


----------------------------------------------------------------------
-- 6. ASK, STAGE 1: normalize -> tokens -> sentences -> parts
--    (no economics in this file: only text, numbers and structure)
----------------------------------------------------------------------
local ASK = {}
local TX = {}
local SV = {}          -- solvers (e64)

-- characters that arrive from pasted text -> plain ASCII ----------------------------------
TX.SUBS = {
  { "\226\136\146", "-" }, { "\226\128\147", "-" }, { "\226\128\148", "-" }, { "\195\151", "*" }, { "\195\183", "/" },
  { "\226\128\153", "'" }, { "\226\128\152", "'" }, { "\226\128\156", '"' }, { "\226\128\157", '"' },
  { "\226\137\136", "~" }, { "\226\137\164", "<=" }, { "\226\137\165", ">=" }, { "\194\160", " " },
  { "\206\183", "eta" }, { "\207\128", "pi" }, { "\206\187", "lambda" }, { "\206\177", "alpha" }, { "\206\148", "d" }, { "\206\148", "d" },
  { "\194\178", "^2" }, { "\226\130\172", "" }, { "\194\163", "" }, { "\194\165", "" },
  { "\226\134\146", " to " }, { "\226\128\166", "..." },
}
-- Y-bar written with a combining macron, or as Ybar / Y-bar / Y*  -> "Ybar"
function TX.clean(s)
  for _, p in ipairs(TX.SUBS) do s = s:gsub(p[1], p[2]) end
  s = s:gsub("Y\204\132", "Ybar"):gsub("\200\178", "Ybar")
  s = s:gsub("[\128-\255]", " ")
  s = s:gsub("[Yy]%-bar", "Ybar"):gsub("Y%*", "Ybar")
  s = s:gsub("(%a)%^d%f[%W]", "%1d"):gsub("(%a)%^s%f[%W]", "%1s")
  s = s:gsub("%f[%a](A[DS]%d?)%s+to%s+(%-?%.?%d)", "%1 = %2")
  s = s:gsub("%$/", " "):gsub("e%$", "e"):gsub("%$%s*(%.?%d)", "%1")
  s = s:gsub("\r", "\n"):gsub("[ \t]+", " ")
  return s
end

-- number words and scale words -----------------------------------------------------------------
TX.WNUM = { one = 1, two = 2, three = 3, four = 4, five = 5, six = 6, seven = 7, eight = 8, nine = 9, ten = 10,
            eleven = 11, twelve = 12, fifteen = 15, twenty = 20, thirty = 30, fifty = 50, hundred = 100 }
TX.SCALE = { thousand = 1e3, million = 1e6, billion = 1e9, trillion = 1e12, tn = 1e12, bn = 1e9, mn = 1e6 }
TX.COUNTW = { times = true, trips = true, visits = true, withdrawals = true, payments = true, paychecks = true, workers = true }
TX.PCTW = { percent = true, percentage = true, pct = true, pp = true, ppt = true, ppts = true }

local function isAlpha(c) return c ~= "" and c:match("[%a_]") ~= nil end

-- tokenizer: returns list of tokens
--  {k="num", v, raw, pct=bool, pp=bool, sc=scale, neg=bool, s, e}
--  {k="w", t=lowercase word, raw}           words, identifiers (letters, digits, _ allowed after first letter)
--  {k="op", t="=" "+" "-" "*" "/" "^" "(" ")" "," ";" "." "?" "!" ":" "<" ">" "%"}
function TX.tokens(s)
  local toks, i, n = {}, 1, #s
  local function last() return toks[#toks] end
  while i <= n do
    local c = s:sub(i, i)
    if c == " " or c == "\n" and false then
      i = i + 1
    elseif c == "\n" then
      toks[#toks + 1] = { k = "op", t = "\n", s = i, e = i }; i = i + 1
    elseif c:match("%d") or (c == "." and s:sub(i + 1, i + 1):match("%d")) then
      local num = s:match("^%d%d?%d?,%d%d%d[%d,]*%.?%d*", i)
      if num and num:match(",%d%d%d%d") then num = nil end
      if not num then num = s:match("^%d*%.%d+", i) or s:match("^%d+", i) end
      local sci=s:match("^%d*%.?%d+[eE][%+%-]?%d+",i)
      if sci then num=sci end
      local val = tonumber((num:gsub(",", "")))
      local j = i + #num
      local tk = { k = "num", raw = num, s = i, e = j - 1 }
      -- fraction a/b written without spaces
      local fr = s:match("^/(%d+%.?%d*)", j)
      if fr and not s:sub(j + 1 + #fr, j + 1 + #fr):match("[%a%d]") and not num:find(",", 1, true) then
        local d = tonumber(fr)
        if d and d ~= 0 then val = val / d; j = j + 1 + #fr; tk.frac = true end
      end
      tk.v = val
      -- percent / pp / scale directly after
      local rest = s:sub(j)
      local sp, word = rest:match("^(%s*)(%a+)")
      if rest:sub(1, 1) == "%" then
        tk.pct = true; j = j + 1
        if s:sub(j, j) == "%" then j = j + 1 end
      elseif word then
        local lw = word:lower()
        if TX.PCTW[lw] then
          tk.pct = true
          if lw == "pp" or lw == "ppt" or lw == "ppts" then tk.pp = true end
          j = j + #sp + #word
          if lw == "percentage" then
            local sp2, w2 = s:sub(j):match("^(%s*)(%a+)")
            if w2 and (w2:lower() == "point" or w2:lower() == "points") then tk.pp = true; j = j + #sp2 + #w2 end
          end
        elseif lw == "per" then
          local sp2, w2 = s:sub(j + #sp + #word):match("^(%s*)(%a+)")
          if w2 and w2:lower() == "cent" then tk.pct = true; j = j + #sp + #word + #sp2 + #w2 end
        elseif TX.SCALE[lw] then
          tk.sc = TX.SCALE[lw]; tk.scw = lw; j = j + #sp + #word
        end
      end
      tk.e = j - 1
      -- sign
      local p = last()
      if p and p.k == "op" and p.t == "-" then
        local pp2 = toks[#toks - 1]
        local before = s:sub(p.s - 1, p.s - 1)
        local attach = (not pp2) or (pp2.k == "op" and pp2.t ~= ")") or (pp2.k == "w" and (pp2.t == "is" or pp2.t == "are" or pp2.t == "was" or pp2.t == "to" or pp2.t == "by" or pp2.t == "at" or pp2.t == "of" or pp2.t == "equals" or pp2.t == "be" or pp2.t == "than" or pp2.t == "elasticity"))
        if attach and tk.s == p.e + 1 then
          toks[#toks] = nil
          tk.v = -tk.v; tk.neg = true; tk.s = p.s
        end
      end
      toks[#toks + 1] = tk
      i = j
    elseif isAlpha(c) then
      local w = s:match("^[%a_][%w_]*", i)
      -- identifiers followed by a trailing digit-lets: keep whole (e.g. Pt, Y1, cu, etaY)
      toks[#toks + 1] = { k = "w", t = w:lower(), raw = w, s = i, e = i + #w - 1 }
      i = i + #w
    else
      toks[#toks + 1] = { k = "op", t = c, s = i, e = i }
      i = i + 1
    end
  end
  return toks
end

-- minus word before a number: "minus 0.1" / "negative 0.1" ----------------------------------------------------------
function TX.fixWords(toks)
  local out = {}
  local i = 1
  local NEGPREV = { is = 1, of = 1, equals = 1, elasticity = 1, to = 1, at = 1 }
  while i <= #toks do
    local t = toks[i]
    local nx = toks[i + 1]
    local done = false
    if t.k == "w" and (t.t == "negative" or t.t == "minus") and nx and nx.k == "num" and i > 1 then
      local pv = out[#out]
      if pv and ((pv.k == "op" and (pv.t == "=" or pv.t == ":")) or (pv.k == "w" and NEGPREV[pv.t])) then
        nx.v = -nx.v; nx.neg = true
        out[#out + 1] = nx
        i = i + 2
        done = true
      end
    end
    if not done and t.k == "w" and TX.WNUM[t.t] and nx and ((nx.k == "w" and TX.PCTW[nx.t]) or (nx.k == "op" and nx.t == "%")) then
      local tk = { k = "num", v = TX.WNUM[t.t], raw = t.raw, pct = true, s = t.s, e = nx.e }
      out[#out + 1] = tk
      i = i + 2
      if nx.t == "percentage" and toks[i] and toks[i].k == "w" and (toks[i].t == "point" or toks[i].t == "points") then tk.pp = true; i = i + 1 end
      done = true
    end
    -- counts written as words: "four times", "eight trips", "twice a week"
    if not done and t.k == "w" and nx and nx.k == "w" and TX.WNUM[t.t] and TX.COUNTW[nx.t] then
      out[#out + 1] = { k = "num", v = TX.WNUM[t.t], raw = t.raw, s = t.s, e = t.e }
      i = i + 1
      done = true
    end
    if not done and t.k == "w" and (t.t == "twice" or t.t == "once") then
      out[#out + 1] = { k = "num", v = (t.t == "twice") and 2 or 1, raw = t.raw, s = t.s, e = t.e }
      out[#out + 1] = { k = "w", t = "times", raw = "times", s = t.s, e = t.e }
      i = i + 1
      done = true
    end
    if not done then
      out[#out + 1] = t
      i = i + 1
    end
  end
  return out
end


-- assignment boundaries: "BASE=100 cu=.2 res=.1" -> "BASE=100, cu=.2, res=.1"  (a value, then a name followed by "=", starts a new assignment)
function TX.boundaries(toks)
  local out = {}
  local seenEq = false
  for i, t in ipairs(toks) do
    if t.k == "op" and (t.t == "\n" or t.t == "." or t.t == "?" or t.t == ";" or t.t == ",") then seenEq = false end
    if t.k == "op" and t.t == "=" then
      local nm, pv = toks[i - 1], toks[i - 2]
      if seenEq and nm and nm.k == "w" and pv and (pv.k == "num" or (pv.k == "op" and pv.t == ")")) and #out >= 1 and out[#out] == nm then
        table.insert(out, #out, { k = "op", t = ",", s = nm.s, e = nm.s, synth = true })
      end
      seenEq = true
    end
    out[#out + 1] = t
  end
  return out
end

----------------------------------------------------------------------
-- 6b. ASK, STAGE 2: structure (sentences, subparts) and equations
----------------------------------------------------------------------
-- split token list into sentences on . ? ! ; newline (decimal points never reach here: numbers are one token)
function TX.sentences(toks)
  local out, cur = {}, {}
  for i, t in ipairs(toks) do
    local brk = false
    if t.k == "op" and (t.t == "." or t.t == "?" or t.t == "!" or t.t == "\n" or t.t == ";") then
      -- a "." that ends an abbreviation or a list label ("a." "1.") is not a sentence end
      if t.t == "." then
        local p = toks[i - 1]
        local n = toks[i + 1]
        if p and p.k == "w" and #p.t == 1 and (#cur == 1) then brk = false
        elseif p and p.k == "w" and (p.t == "e" or p.t == "i") and n and n.k == "w" and #n.t == 1 and toks[i + 2] and toks[i + 2].k == "op" and toks[i + 2].t == "." then brk = false
        elseif p and p.k == "w" and (p.t == "eg" or p.t == "ie" or p.t == "vs" or p.t == "approx" or p.t == "etc") and n and n.k == "w" and n.raw:match("^%l") then brk = false
        elseif p and p.k == "num" and #cur == 1 and n and n.k ~= "op" then brk = false
        else brk = true end
      else
        brk = true
      end
      if t.t == "?" then cur[#cur + 1] = t end
    end
    if brk then
      if #cur > 0 then out[#out + 1] = { toks = cur, q = (t.t == "?"), semi = (t.t == ";") } end
      cur = {}
    else
      cur[#cur + 1] = t
    end
  end
  if #cur > 0 then out[#out + 1] = { toks = cur } end
  return out
end

-- subpart labels at the start of a line or sentence: (a) a) a. (i) i. 1. (1) 1)
local ROMAN = { i = 1, ii = 2, iii = 3, iv = 4, v = 5, vi = 6 }
function TX.partLabel(toks, i)
  local t1, t2, t3 = toks[i], toks[i + 1], toks[i + 2]
  if not t1 then return nil end
  if t1.k == "op" and t1.t == "(" and t2 and (t2.k == "w" or t2.k == "num") and t3 and t3.k == "op" and t3.t == ")" then
    local lab = t2.k == "w" and t2.t or tostring(t2.v)
    if #lab <= 4 then return lab, 3 end
  end
  if t1.k == "w" and (#t1.t == 1 or ROMAN[t1.t]) and t2 and t2.k == "op" and (t2.t == ")" or t2.t == ".") then
    return t1.t, 2
  end
  if t1.k == "num" and t1.v == math.floor(t1.v) and t1.v < 20 and t2 and t2.k == "op" and (t2.t == ")" or t2.t == ".") and not t1.pct then
    return tostring(math.floor(t1.v)), 2
  end
  return nil
end

-- text -> { shared = tokens, parts = { {label=, toks=} } }
-- labels: (a) a) a. (i) 1.  Inline labels are accepted when they continue a sequence (a, b, c ...)
local NEXTL = { a = "b", b = "c", c = "d", d = "e", e = "f", f = "g", ["1"] = "2", ["2"] = "3", ["3"] = "4", ["4"] = "5", ["5"] = "6", ["6"] = "7",
                i = "ii", ii = "iii", iii = "iv", iv = "v", v = "vi" }
function TX.blocks(text)
  local s = TX.clean(text)
  local toks = TX.boundaries(TX.fixWords(TX.tokens(s)))
  local parts, shared = {}, {}
  local cur = shared
  local i = 1
  local last = nil
  local skipTok = nil
  while i <= #toks do
    local t = toks[i]
    local prev = toks[i - 1]
    local atStart = (i == 1) or (prev.k == "op" and (prev.t == "\n" or prev.t == "." or prev.t == "?" or prev.t == ";"))
    local lab, len = TX.partLabel(toks, i)
    if lab then
      local paren = (t.k == "op" and t.t == "(")
      local ok = false
      if paren then
        ok = (last == nil and (lab == "a" or lab == "1" or lab == "i")) or (last ~= nil and NEXTL[last] == lab)
        if not ok and atStart then ok = true end
      else
        local follow = toks[i + len]
        if follow and not (follow.k == "op" and follow.t == ")") then
          if last == nil then
            ok = atStart and (lab == "a" or lab == "1" or lab == "i")
            if not ok and (lab == "a") then
              -- inline "a)" only when a "b)" follows later
              for q = i + len, #toks - 1 do
                if toks[q].k == "w" and toks[q].t == "b" and toks[q + 1].k == "op" and toks[q + 1].t == ")" then ok = true; break end
              end
            end
          else
            ok = (NEXTL[last] == lab) and (toks[i + 1].t == ")" or atStart)
          end
        end
      end
      if ok then
        last = lab
        cur = {}
        parts[#parts + 1] = { label = lab, toks = cur }
        i = i + len
        skipTok = true
      end
    end
    if skipTok then
      skipTok = nil
    else
      cur[#cur + 1] = t
      i = i + 1
    end
  end
  if #parts == 1 then
    for _, t in ipairs(parts[1].toks) do shared[#shared + 1] = t end
    parts = {}
  end
  return { shared = shared, parts = parts, clean = s, all = toks }
end

----------------------------------------------------------------------
-- equations as expressions: polynomial in symbols (lowercase identifiers)
-- poly = { [monoKey] = coef }, monoKey = "" (constant) or "m p^-1" (sorted vars with exponents)
----------------------------------------------------------------------
local PL = {}
TX.PL = PL
local function monoParse(k)
  local m = {}
  for v, e in k:gmatch("(%S+)") do
    local nm, ex = v:match("^(.-)%^(%-?%d+)$")
    if nm then m[nm] = tonumber(ex) else m[v] = 1 end
  end
  return m
end
local function monoKey(m)
  local names = {}
  for v, e in pairs(m) do if e ~= 0 then names[#names + 1] = v end end
  table.sort(names)
  local out = {}
  for _, v in ipairs(names) do out[#out + 1] = (m[v] == 1) and v or (v .. "^" .. m[v]) end
  return table.concat(out, " ")
end
function PL.const(c) return { [""] = c } end
function PL.sym(s) return { [s] = 1 } end
function PL.add(a, b, sg)
  local r = {}
  for k, c in pairs(a) do r[k] = c end
  for k, c in pairs(b) do r[k] = (r[k] or 0) + (sg or 1) * c end
  for k, c in pairs(r) do if math.abs(c) < 1e-13 then r[k] = nil end end
  return r
end
function PL.mul(a, b)
  local r = {}
  for ka, ca in pairs(a) do
    for kb, cb in pairs(b) do
      local m = monoParse(ka)
      for v, e in pairs(monoParse(kb)) do m[v] = (m[v] or 0) + e end
      local k = monoKey(m)
      r[k] = (r[k] or 0) + ca * cb
    end
  end
  for k, c in pairs(r) do if math.abs(c) < 1e-13 then r[k] = nil end end
  return r
end
function PL.div(a, b)
  local n, k0 = 0, nil
  for k, c in pairs(b) do n = n + 1; k0 = k end
  if n ~= 1 then return nil end
  local inv = {}
  local m = monoParse(k0)
  local m2 = {}
  for v, e in pairs(m) do m2[v] = -e end
  inv[monoKey(m2)] = 1 / b[k0]
  return PL.mul(a, inv)
end
function PL.pow(a, n)
  if n ~= math.floor(n) or n < 0 or n > 6 then return nil end
  local r = PL.const(1)
  for _ = 1, n do r = PL.mul(r, a) end
  return r
end
function PL.isConst(a)
  for k in pairs(a) do if k ~= "" then return false end end
  return true
end
function PL.get(a, k) return a[k] or 0 end

local EXPR_STOP = { ["="] = 1, [":"] = 1, [","] = 1, [";"] = 1, ["?"] = 1, ["\n"] = 1, ["<"] = 1, [">"] = 1 }
-- parse tokens[i..j] -> poly or nil
function TX.expr(toks, i, j)
  local pos = i
  local parseSum
  local function peek() return pos <= j and toks[pos] or nil end
  local function atom()
    local t = peek()
    if not t then return nil end
    if t.k == "num" then
      pos = pos + 1
      local v = t.v
      if t.pct then v = v / 100 end
      return PL.const(v * (t.sc or 1))
    elseif t.k == "w" then
      pos = pos + 1
      local nm = t.t
      if t.raw == "R" then nm = "rx" end      -- real exchange rate R vs real interest rate r
      return PL.sym(nm)
    elseif t.k == "op" and t.t == "(" then
      pos = pos + 1
      local e = parseSum()
      local c = peek()
      if not e or not c or c.t ~= ")" then return nil end
      pos = pos + 1
      return e
    elseif t.k == "op" and t.t == "-" then
      pos = pos + 1
      local a = atom()
      if not a then return nil end
      return PL.mul(a, PL.const(-1))
    elseif t.k == "op" and t.t == "+" then
      pos = pos + 1
      return atom()
    end
    return nil
  end
  local function power()
    local a = atom()
    if not a then return nil end
    local t = peek()
    if t and t.k == "op" and t.t == "^" then
      pos = pos + 1
      local n = peek()
      local neg = false
      if n and n.k == "op" and n.t == "-" then neg = true; pos = pos + 1; n = peek() end
      if not n or n.k ~= "num" then return nil end
      pos = pos + 1
      local e = neg and -n.v or n.v
      if e < 0 then
        local p = PL.pow(a, -e)
        return p and PL.div(PL.const(1), p)
      end
      return PL.pow(a, e)
    end
    return a
  end
  local function term()
    local a = power()
    if not a then return nil end
    while true do
      local t = peek()
      if not t then break end
      if t.k == "op" and t.t == "*" then
        pos = pos + 1
        local b = power()
        if not b then return nil end
        a = PL.mul(a, b)
      elseif t.k == "op" and t.t == "/" then
        pos = pos + 1
        local b = power()
        if not b then return nil end
        a = PL.div(a, b)
        if not a then return nil end
      elseif t.k == "num" or t.k == "w" or (t.k == "op" and t.t == "(") then
        -- implicit multiplication (2P, 2(M/P), a(b+c)); a following word must be a symbol
        local b = power()
        if not b then return nil end
        a = PL.mul(a, b)
      else
        break
      end
    end
    return a
  end
  function parseSum()
    local a = term()
    if not a then return nil end
    while true do
      local t = peek()
      if t and t.k == "op" and (t.t == "+" or t.t == "-") then
        pos = pos + 1
        local b = term()
        if not b then return nil end
        a = PL.add(a, b, t.t == "-" and -1 or 1)
      else
        break
      end
    end
    return a
  end
  local r = parseSum()
  if pos <= j then return nil end
  return r
end

-- fold "bar"/"hat" style suffix words and subscript tokens into identifiers:  Y bar -> ybar,  P e -> pe (only when written "P^e")
function TX.foldSyms(toks)
  local out = {}
  local i = 1
  while i <= #toks do
    local t = toks[i]
    local n = toks[i + 1]
    if t.k == "w" and n and n.k == "op" and n.t == "^" and toks[i + 2] and toks[i + 2].k == "w" and #toks[i + 2].t <= 2 and toks[i + 2].t:match("^[edsf]$") then
      local c = { k = "w", t = t.t .. toks[i + 2].t, raw = t.raw .. toks[i + 2].raw, s = t.s, e = toks[i + 2].e }
      out[#out + 1] = c
      i = i + 3
    elseif t.k == "w" and n and n.k == "w" and (n.t == "bar" or n.t == "star") and not (i > 1 and false) then
      out[#out + 1] = { k = "w", t = t.t .. "bar", raw = t.raw .. "bar", s = t.s, e = n.e }
      i = i + 2
    elseif t.k == "w" and (t.t == "pt" or t.t == "p") and n and n.k == "op" and n.t == "+" and toks[i + 2] and toks[i + 2].k == "num" and toks[i + 2].v == 1
           and toks[i + 3] and toks[i + 3].k == "op" and toks[i + 3].t == "=" then
      out[#out + 1] = { k = "w", t = "pn", raw = "Pn", s = t.s, e = toks[i + 2].e }
      i = i + 3
    elseif t.k == "w" and (t.t == "yt" or t.t == "mt" or t.t == "pt") then
      out[#out + 1] = { k = "w", t = t.t:sub(1, 1), raw = t.raw:sub(1, 1):upper(), s = t.s, e = t.e }
      i = i + 1
    elseif t.k == "w" and n and n.k == "w" and t.t == "p" and n.t == "e" then
      out[#out + 1] = { k = "w", t = "pe", raw = "Pe", s = t.s, e = n.e }
      i = i + 2
    elseif t.k == "w" and n and n.k == "w" and t.t == "pi" and n.t == "e" then
      out[#out + 1] = { k = "w", t = "pie", raw = "pie", s = t.s, e = n.e }
      i = i + 2
    else
      out[#out + 1] = t
      i = i + 1
    end
  end
  return out
end

-- find equations in a sentence: returns list of { lhs=poly, rhs=poly, diff=poly(lhs-rhs), name=lhs symbol if single, s=, e= }
function TX.equations(toks)
  local eqs = {}
  local n = #toks
  for i = 1, n do
    local t = toks[i]
    if t.k == "op" and t.t == "=" then
      -- extend left to the start of the expression
      local a = i - 1
      local lo = a
      local depth = 0
      while lo >= 1 do
        local x = toks[lo]
        if x.k == "op" and x.t == ")" then depth = depth + 1 end
        if x.k == "op" and x.t == "(" then
          if depth == 0 then break end
          depth = depth - 1
        end
        if depth == 0 and x.k == "op" and EXPR_STOP[x.t] then break end
        if depth == 0 and x.k == "w" and lo < a and not (toks[lo + 1].k == "op" or toks[lo + 1].k == "num") and not (x.t == "m" or x.t == "p") then
          -- two adjacent words with no operator: stop (prose), but allow implicit product like "a b"
          if toks[lo + 1].k == "w" then break end
        end
        lo = lo - 1
      end
      lo = lo + 1
      -- stop left side at words that are prose connectors
      local STOPW = {}
      for w in ("the is are was that if suppose and with where of to by at when assume takes form function equation curve demand supply then now becomes changes so but while remains remain stays stay increases decreases rises falls as for in on since because which whereas though although otherwise how what find calculate calc compute solve determine get show give tell hence therefore derive evaluate estimate"):gmatch("%S+") do STOPW[w] = 1 end
      local lo2 = lo
      for q = a, lo, -1 do
        local x = toks[q]
        if x.k == "w" and STOPW[x.t] then lo2 = q + 1; break end
      end
      lo = lo2
      local hi = i + 1
      local depth2 = 0
      local last = i
      while hi <= n do
        local x = toks[hi]
        if x.k == "op" and x.t == "(" then depth2 = depth2 + 1 end
        if x.k == "op" and x.t == ")" then
          if depth2 == 0 then break end
          depth2 = depth2 - 1
        end
        if depth2 == 0 and x.k == "op" and (EXPR_STOP[x.t] or x.t == ":") then break end
        if x.k == "w" and depth2 == 0 and STOPW[x.t] and hi > i + 1 then break end
        if x.k == "w" and hi > i + 1 and toks[hi - 1].k == "w" and not (toks[hi - 1].t == "bar") then break end
        last = hi
        hi = hi + 1
      end
      -- trim trailing words that are not part of math (e.g. "and", "for")
      local lhs = (lo <= a) and TX.expr(toks, lo, a) or nil
      local rhs = (last >= i + 1) and TX.expr(toks, i + 1, last) or nil
      -- trailing junk: retry shorter
      local lastTry = last
      while not rhs and lastTry > i + 1 do
        lastTry = lastTry - 1
        rhs = TX.expr(toks, i + 1, lastTry)
      end
      if lhs and rhs and not PL.isConst(lhs) or (lhs and rhs and PL.isConst(lhs) and not PL.isConst(rhs)) then
        local name = nil
        local cnt = 0
        for k, c in pairs(lhs) do cnt = cnt + 1; name = k end
        if cnt ~= 1 or lhs[name] ~= 1 or name == "" or name:find(" ") then name = nil end
        eqs[#eqs + 1] = { lhs = lhs, rhs = rhs, diff = PL.add(lhs, rhs, -1), name = name, i = lo, j = lastTry }
      end
    end
  end
  return eqs
end

----------------------------------------------------------------------
-- 6c. ASK, STAGE 3: variable mentions, number binding, givens / targets / conditions
--     Works on one candidate domain at a time; knows nothing about what a "right answer" is.
----------------------------------------------------------------------
local PX = { lexCache = {} }

local function wset(s)
  local t = {}
  for w in s:gmatch("%S+") do t[w] = true end
  return t
end

PX.LINK = wset("is are was were be been being of at to by from as equals equal the a an about around approximately roughly only just now currently initially originally " ..
  "increase increases increased increasing rise rises rose rising raised raise grow grows grew growing up fall falls fell falling decline declines declined " ..
  "decrease decreases decreased drop drops dropped reduce reduces reduced cut cuts shrinks goes go going jumps jump changes change changed becomes become " ..
  "reaches reach set fixed remains remain stays stay held with equal new rate level value than over under unchanged constant per annual annually yearly will would should could has have had that")
PX.STRONG = wset("is are was were equals equal to by from at becomes become reaches reach rises rise rose falls fall fell increases increase increased decreases decrease decreased grows grow grew drops drop dropped declines decline declined reduce reduces reduced raised raise cut set remains stays held")
PX.INC = wset("increase increases increased increasing rise rises rose rising raised raise grow grows grew growing up jump jumps higher appreciate appreciates appreciated expand expands expanded tighter")
PX.DEC = wset("decrease decreases decreased decreasing fall falls fell falling decline declines declined drop drops dropped reduce reduces reduced cut cuts shrink shrinks down lower depreciate depreciates depreciated contract contracts")
PX.TOW = wset("to becomes become reaches reach")
PX.FILL = wset("percent percentage point points pp annual annually yearly monthly per a an the of in on for year month domestic foreign increase decrease rise fall growth drop decline cut reduction jump change expected real nominal")
PX.LABELW = wset("question problem part chapter slide slides page figure ps q exercise no number step example eq equation equations table section ch pset")
PX.TIMEW = wset("year period quarter month week day time t round stage")
PX.QCUE = wset("find calculate compute determine what how derive solve evaluate estimate obtain give tell compute")
PX.CUT = wset("if when given assuming assume suppose where provided starting knowing using whether while because since after")

-- regime / scenario words (single or multi-word, matched in the lowercase sentence text) ----------------------
PX.REG = {
  lr = { "long run", "long-run", "long term", "in the long term", "full employment", "full-employment", "eventually", "steady state", "once prices adjust", "after prices adjust" },
  sr = { "short run", "short-run", "first period", "period in which", "immediately", "on impact", "right away", "prices are fixed", "price is fixed", "price level does not change", "price does not change", "price level is fixed", "sticky" },
}
PX.SEQ = { "then", "further", "next", "additionally", "in addition", "after that", "following", "on top of", "also" }
PX.SCEN = { "suppose", "now", "instead", "new", "after", "what if", "becomes", "changes to", "shifts to", "assume now", "if ", "when ", "unexpected", "unanticipated", "shock" }
PX.UNIT_PER = { "per" }

local function lowerText(toks)
  local t = {}
  for _, x in ipairs(toks) do
    if x.k == "w" then t[#t + 1] = x.t elseif x.k == "num" then t[#t + 1] = "#" else t[#t + 1] = x.t end
  end
  return " " .. table.concat(t, " ") .. " "
end
PX.lowerText = lowerText

function PX.hasAny(txt, list)
  for _, p in ipairs(list) do
    local q = p:gsub("%-", " ")
    if txt:find(" " .. q .. " ", 1, true) or txt:find(" " .. p .. " ", 1, true) or txt:find(q, 1, true) then return true end
  end
  return false
end

local function stem(w)
  if #w > 3 and w:sub(-1) == "s" and w:sub(-2) ~= "ss" then return w:sub(1, -2) end
  return w
end

-- lexicon of a domain: list of {words = {...}, var = name}, longest first ---------------------------------------
function PX.lex(domId)
  local L = PX.lexCache[domId]
  if L then return L end
  local D = ENG.dom[domId]
  L = { phrases = {}, exact = {}, byLower = {} }
  local seen = {}
  for _, v in ipairs(D.vars) do
    L.exact[v.name] = v.name
    local lk = v.name:lower()
    if L.byLower[lk] == nil then L.byLower[lk] = v.name elseif L.byLower[lk] ~= v.name then L.byLower[lk] = false end
    for _, al in ipairs(v.aliases or {}) do
      local toks = TX.tokens(al)
      local ws = {}
      for _, t in ipairs(toks) do if t.k == "w" then ws[#ws + 1] = stem(t.t) end end
      if #ws >= 2 or (#ws == 1 and #ws[1] >= 3) then
        local key = table.concat(ws, " ")
        if not seen[key] then
          seen[key] = true
          L.phrases[#L.phrases + 1] = { words = ws, var = v.name, n = #ws }
        end
      end
    end
  end
  table.sort(L.phrases, function(a, b)
    if a.n ~= b.n then return a.n > b.n end
    return a.var < b.var
  end)
  PX.lexCache[domId] = L
  return L
end

-- mentions of variables in a sentence (list of tokens) ---------------------------------------------------------
-- a hyphen inside a word (full-employment, long-run) is transparent
local SYM_NEXT = wset("at is to of equals from falls rises becomes remains remain stays stay increases increase decreases decrease falls rises rise fall grows grew drops goes jumps was are")
function PX.mentions(toks0, domId)
  local L = PX.lex(domId)
  local toks, map = {}, {}
  for i, t in ipairs(toks0) do
    local pv, nx = toks0[i - 1], toks0[i + 1]
    if t.k == "op" and t.t == "-" and pv and nx and pv.k == "w" and nx.k == "w" and pv.e + 1 == t.s and t.e + 1 == nx.s then
      -- skip
    else
      toks[#toks + 1] = t; map[#toks] = i
    end
  end
  local out = {}
  local n = #toks
  local i = 1
  local inTarget = false
  while i <= n do
    local t = toks[i]
    if t.k=="w" and PX.QCUE[t.t] then inTarget=true end
    local hit
    -- an exact upper-case symbol (RES, CU, DEP) wins over a one-word phrase for its lower-case twin (res, cu)
    if t.k == "w" and t.raw and t.raw:match("%u") and L.exact[t.raw] and L.exact[t.raw] == t.raw then
      local ph1 = false
      local x2 = toks[i + 1]
      for _, ph in ipairs(L.phrases) do
        if ph.n >= 2 and stem(t.t) == ph.words[1] and x2 and x2.k == "w" and stem(x2.t) == ph.words[2] then ph1 = true break end
      end
      if not ph1 then hit = { a = i, b = i, var = t.raw, how = "symbol" } end
    end
    if t.k == "w" and not hit then
      for _, ph in ipairs(L.phrases) do
        local ok = true
        for q = 1, ph.n do
          local x = toks[i + q - 1]
          if not x or x.k ~= "w" or stem(x.t) ~= ph.words[q] then ok = false; break end
        end
        if ok then hit = { a = i, b = i + ph.n - 1, var = ph.var, how = "phrase" }; break end
      end
      if not hit then
        local raw = t.raw
        local ex = L.exact[raw]
        local nx, pv = toks[i + 1], toks[i - 1]
        local linked = (nx and nx.k == "op" and (nx.t == "=" or nx.t == ":")) or (pv and pv.k == "op" and pv.t == "=")
        if not linked and nx and nx.k == "w" and SYM_NEXT[nx.t] then
          local n2 = toks[i + 2]
          if n2 and n2.k == "num" then linked = true end
        end
        if ex then
          if #raw >= 2 or raw:match("%u") or linked or inTarget then hit = { a = i, b = i, var = ex, how = "symbol" } end
        else
          local lo = L.byLower[t.t]
          if lo and (#t.t >= 2 or linked or inTarget) then hit = { a = i, b = i, var = lo, how = "symbol" } end
        end
      end
    end
    if hit then
      out[#out + 1] = { a = map[hit.a], b = map[hit.b], var = hit.var, how = hit.how }
      i = hit.b + 1
    else
      i = i + 1
    end
  end
  return out
end

-- number tokens that are labels / time indices rather than values -------------------------------------------
local function isLabelNum(toks, p)
  local t = toks[p]
  local pv = toks[p - 1]
  if t.pct or t.sc or t.neg or t.frac then return false end
  if pv and pv.k == "w" and PX.LABELW[pv.t] then return true end
  if pv and pv.k == "op" and pv.t == "." and toks[p - 2] and toks[p - 2].k == "w" and PX.LABELW[toks[p - 2].t] then return true end
  if pv and pv.k == "w" and PX.TIMEW[pv.t] and t.v == math.floor(t.v) and t.v <= 60 then return "time" end
  if pv and pv.k == "w" and #pv.t == 1 and pv.t == "t" and t.v == math.floor(t.v) then return "time" end
  if t.v == math.floor(t.v) and t.v >= 1900 and t.v <= 2100 then
    if pv and pv.k == "w" and (pv.t == "in" or pv.t == "since" or pv.t == "during" or pv.t == "year" or pv.t == "of" or pv.t == "by" or pv.t == "from" or pv.t == "to") then return "time" end
  end
  local nx = toks[p + 1]
  if nx and nx.k == "w" and (PX.TIMEW[nx.t] or nx.t == "years" or nx.t == "months" or nx.t == "periods" or nx.t == "quarters") and not nx.t:find("^month") and false then return "time" end
  return false
end

-- classify the words between a mention and its number -----------------------------------------------------------
local function relationOf(toks, a, b, mention, numTok, rightBound)
  local r = { dir = 0, by = false, to = false, from = false, link = false }
  local lo = a
  if mention and not rightBound then lo = math.max(a, mention.b + 1) end
  for q = lo, b do
    local x = toks[q]
    if x and x.k == "w" then
      if PX.INC[x.t] then r.dir = 1 end
      if PX.DEC[x.t] then r.dir = -1 end
      if x.t == "by" then r.by = true end
      if x.t == "from" then r.from = true end
      if PX.TOW[x.t] then r.to = true end
      if PX.STRONG[x.t] then r.link = true end
    elseif x and x.k == "op" and (x.t == "=" or x.t == ":") then
      r.link = true; r.eq = true
    end
  end
  -- direction word just before the mention ("increase in M", "a fall in P of ...")
  if mention then
    local preTo = false
    for q = mention.a - 1, math.max(1, mention.a - 4), -1 do
      local x = toks[q]
      if not x or x.k == "num" or (x.k == "op" and x.t ~= "-") then break end
      if x.k == "w" then
        if x.t == "with" or x.t == "and" or x.t == "while" or x.t == "but" or x.t == "if" or x.t == "when" then break end
        if PX.TOW[x.t] then preTo = true end
        if PX.INC[x.t] and r.dir == 0 then r.dir = 1; r.pre = true end
        if PX.DEC[x.t] and r.dir == 0 then r.dir = -1; r.pre = true end
      end
    end
    if preTo and r.pre and not r.from then r.to = true end
  end
  return r
end

-- bind numbers of one sentence to variable mentions -----------------------------------------------------------------
-- returns items = { {var=, val=, kind="level"|"to"|"by"|"from", dir=, pct=, pp=, tok=, scaleNote=} }, rest = list of unbound numbers
function PX.bind(toks, mentions, domId, ctx)
  local D = ENG.dom[domId]
  local items, unbound = {}, {}
  local usedEq = ctx and ctx.eqRange or {}
  local n = #toks
  local mAt = {}
  for _, m in ipairs(mentions) do for q = m.a, m.b do mAt[q] = m end end
  for p = 1, n do
    local t = toks[p]
    if t.k == "num" and not usedEq[p] then
      local lab = isLabelNum(toks, p)
      if lab then
        if lab == "time" and ctx then ctx.times[#ctx.times + 1] = t.v end
      else
        -- left candidate
        local left
        for q = p - 1, math.max(1, p - 7), -1 do
          local x = toks[q]
          if mAt[q] and mAt[q].b == q then left = mAt[q]; break end
          if x.k == "num" then break end
          if x.k == "w" and not PX.LINK[x.t] and not PX.FILL[x.t] and not PX.INC[x.t] and not PX.DEC[x.t] then break end
          if x.k == "op" and not (x.t == "=" or x.t == ":" or x.t == "(" or x.t == ")" or x.t == "," or x.t == "-" or x.t == "~") then break end
        end
        local leftRel = left and relationOf(toks, left.b + 1, p - 1, left, t, false)
        -- right candidate: number, fillers, then a mention
        local right
        for q = p + 1, math.min(n, p + 5) do
          local x = toks[q]
          if mAt[q] and mAt[q].a == q then right = mAt[q]; break end
          if x.k == "num" then break end
          if x.k == "w" and not PX.FILL[x.t] and not PX.INC[x.t] and not PX.DEC[x.t] and x.t ~= "of" and x.t ~= "in" then break end
          if x.k == "op" and x.t ~= "%" and x.t ~= "-" then break end
        end
        local pick, side
        local pt = toks[p - 1]
        local fromItem
        if pt and pt.k == "w" and pt.t == "to" then
          for _, pi in ipairs(items) do if pi.tok == p - 2 then fromItem = pi end end
        end
        if fromItem then pick, side = fromItem.m, "T"
        elseif left and (left.b == p - 1 or leftRel.link or not right) then pick, side = left, "L"
        elseif right then pick, side = right, "R"
        elseif left then pick, side = left, "L" end
        -- a mention already claimed by a closer number on its left side keeps that number; the right one then goes to its own mention
        if pick then
          local rel
          if side == "L" then rel = leftRel elseif side == "T" then rel = { dir = 0, by = false, to = true, from = false, link = true }
          else rel = relationOf(toks, p + 1, pick.a - 1, pick, t, true) end
          local kind = "level"
          if rel.by and rel.dir ~= 0 then kind = "by"
          elseif rel.to and (rel.dir ~= 0 or rel.pre) and not rel.from then kind = "to"
          elseif rel.dir ~= 0 and not rel.eq and not rel.to then kind = "by"
          elseif rel.to and not rel.from and not rel.eq then kind = "to" end
          if side == "R" and rel.dir ~= 0 then kind = "by" end
          if side == "T" then kind = "to" end
          local sgn1 = 1
          if kind == "by" and rel.dir < 0 then sgn1 = -1 end
          items[#items + 1] = { var = pick.var, tok = p, num = t, raw = t.v, kind = kind, dir = rel.dir, side = side, from = rel.from,
                                pct = t.pct and true or false, pp = t.pp and true or false, sgn = sgn1, m = pick, i = p }
        else
          unbound[#unbound + 1] = { tok = p, num = t }
        end
      end
    end
  end
  -- "from X to Y": the two numbers of one mention become baseline and new value
  for a = 1, #items do
    local x = items[a]
    if x.from then
      for b2 = a + 1, #items do
        local y = items[b2]
        if y.var == x.var and y.kind == "to" then x.kind = "base"; y.kind = "to"; break end
      end
      if x.kind ~= "base" then x.kind = "level" end
    end
  end
  return items, unbound
end

-- value of an item for a variable: returns value, relativeFlag, note -------------------------------------------------
function PX.value(D, it)
  local vi = D.by[it.var]
  local x = it.raw
  local note
  if it.num.sc then x = x * it.num.sc end
  local isRate = vi and (vi.kind == "unit" or vi.kind == "ratio" or vi.kind == "rate")
  if it.kind == "by" and it.pct and not it.pp then
    return x / 100 * it.sgn, true, nil
  end
  if it.pct then
    if isRate or (vi and vi.kind == "any" and it.pp) then x = x / 100 end
  elseif isRate and math.abs(x) >= 1 and it.kind ~= "by" then
    x = x / 100; note = "read " .. U.num(it.raw) .. " as " .. U.num(it.raw) .. "%"
  elseif isRate and it.kind == "by" and math.abs(x) >= 1 then
    x = x / 100; note = "read " .. U.num(it.raw) .. " as " .. U.num(it.raw) .. "%"
  end
  if it.kind == "by" then x = x * it.sgn end
  return x, false, note
end

-- question clause detection -----------------------------------------------------------------------------------------------
function PX.questionClause(toks, isQ)
  -- returns first,last token indexes of the part of the sentence that names what is wanted, or nil
  local n = #toks
  local cue
  for i = 1, n do
    local x = toks[i]
    if x.k == "w" and PX.QCUE[x.t] then cue = i; break end
  end
  if not cue and not isQ then return nil end
  local lo = cue or 1
  local hi = n
  for i = lo + 1, n do
    local x = toks[i]
    if x.k == "w" and PX.CUT[x.t] then hi = i - 1; break end
    if x.k == "op" and (x.t == "=" ) then hi = i - 1; break end
  end
  return lo, hi, (cue ~= nil)
end

function PX.countNums(toks)
  local c = 0
  for _, t in ipairs(toks) do if t.k == "num" then c = c + 1 end end
  return c
end

local unpack = unpack or table.unpack
----------------------------------------------------------------------
-- 6d. ASK, STAGE 4: frames = givens (A), changes (B), targets, conditions, plus equation templates
--     A frame is the shared problem representation every solver reads.
----------------------------------------------------------------------
local FR = {}

function FR.new(dom)
  return { dom = dom, A = {}, B = {}, T = {}, Tset = {}, chg = {}, notes = {}, assume = {}, unparsed = {}, conflicts = {}, used = {}, times = {},
           mentioned = {}, srcRead = {}, unNums = {}, wantSR = false, wantLR = false, srFlag = false, lrFlag = false, qual = false, neg = false, seq = false,
           eqsA = {}, eqsB = {}, eqsOther = {}, nsent = 0, nnum = 0, boundNum = 0, scen = false, text = "" }
end

function FR.copy(F)
  local G = {}
  for k, v in pairs(F) do
    if type(v) == "table" then
      local c = {}
      for a, b in pairs(v) do c[a] = b end
      G[k] = c
    else
      G[k] = v
    end
  end
  -- arrays of arrays are shared read-only; frames only append to them, so copy the array level
  return G
end

function FR.addNote(list, s)
  for _, x in ipairs(list) do if x == s then return end end
  list[#list + 1] = s
end

function FR.addT(F, v)
  if not F.Tset[v] then F.Tset[v] = true; F.T[#F.T + 1] = v end
end

-- scenario words (a sentence that moves away from the base case) -------------------------------------------------------------
local SCEN_WORDS = { "now", "instead", "becomes", "changes to", "change to", "shifts to", "moves to", "what if", "what happens if", "unexpected", "unanticipated",
                     "shock", "suppose that the", "starting from", "new ", "after the", "switches", "were to", "would rise", "would fall", "doubles", "halves" }
local NEG_WORDS = { " not ", " no ", "n't", " never ", " without ", " neither ", " nor ", " cannot " }
local SEQ_WORDS = { " then ", " further ", " additionally ", " in addition ", " after that ", " on top of ", " keeping ", " still " }

-- equation templates: each returns true when the equation was understood -------------------------------------------------------
-- eq = { lhs, rhs, diff, name }; F = frame; into = F.A or F.B
local EQT = {}
FR.EQT = EQT
local function cf(p, k) return (p and p[k]) or 0 end
local function onlyMonos(p, allowed)
  for k in pairs(p) do if not allowed[k] then return false end end
  return true
end
local function setv(into, F, k, v) into[k] = v; F.used[k] = true end
local function words(toks, a, b)
  local t = {}
  for q = math.max(1, a), b do if toks[q] and toks[q].k == "w" then t[#t + 1] = toks[q].t end end
  return t
end
local function hasWord(list, w) for _, x in ipairs(list) do if x == w then return true end end return false end

-- exchange-rate market:  Qd = Da - Db e ,  Qs = Sa + Sb e
EQT.fxm = function(F, eq, into, ctx)
  local r = eq.rhs
  if not eq.name then return false end
  local nm = eq.name
  local e
  for k in pairs(r) do if k ~= "" then e = k end end
  if e and (r[""] ~= nil or true) then
    local ok = true
    for k in pairs(r) do if k ~= "" and k ~= e then ok = false end end
    if not ok or e:find(" ") then return false end
  end
  local role
  if nm:match("^qd") or nm == "d" or nm:match("^dem") or nm == "dd" then role = "d"
  elseif nm:match("^qs") or nm == "s" or nm:match("^sup") or nm == "ss" then role = "s" end
  if not role then
    local w = ctx.before
    if hasWord(w, "demand") and not hasWord(w, "supply") then role = "d" elseif hasWord(w, "supply") and not hasWord(w, "demand") then role = "s" end
  end
  if not role or not e then return false end
  if role == "d" then
    setv(into, F, "Da", cf(r, "")); setv(into, F, "Db", -cf(r, e))
  else
    setv(into, F, "Sa", cf(r, "")); setv(into, F, "Sb", cf(r, e))
  end
  F.xsym = e
  return true
end

-- aggregate demand / short-run supply
EQT.ad = function(F, eq, into, ctx)
  local r, nm = eq.rhs, eq.name
  if not nm then return false end
  -- PS5 price adjustment: Pn = P + lam (Y - Ybar), Ybar possibly written as a number
  if nm == "pn" then
    local okm = { [""] = 1, p = 1, y = 1, ybar = 1 }
    if onlyMonos(r, okm) and math.abs(cf(r, "p") - 1) < 1e-9 and cf(r, "y") > 0 then
      local lam = cf(r, "y")
      F.lam = lam
      setv(into, F, "lam", lam)
      if not r.ybar and math.abs(cf(r, "")) > 1e-12 then setv(into, F, "Yb", -cf(r, "") / lam) end
      return true
    end
    return false
  end
  local isY = (nm == "ad" or nm == "y" or nm == "yd" or nm:match("^ad%d?$") or nm:match("^y%d$") or nm == "ys" or nm == "sras" or nm == "as")
  if not isY then return false end
  local hasInvP = r["p^-1"] or r["m p^-1"]
  local mP = r["m p^-1"]
  local allowedAD = { [""] = 1, p = 1, ["p^-1"] = 1, ["m p^-1"] = 1 }
  if onlyMonos(r, allowedAD) and (hasInvP or (cf(r, "p") < 0)) and not r.ybar and not r.pe then
    setv(into, F, "a", cf(r, ""))
    if cf(r, "p") ~= 0 then setv(into, F, "b", -cf(r, "p")) end
    if mP then
      setv(into, F, "c", mP)
      if into[ "M" ] == nil and F.A.M == nil then F.mUnit = true end
    elseif r["p^-1"] then
      setv(into, F, "c", r["p^-1"])
      F.mUnit = true      -- M is already inside the number: c * M = coefficient
      into.M = 1
      FR.addNote(F.assume, "AD has the money term written as a number over P, so c*M is that number (M = 1, c = " .. U.num(r["p^-1"]) .. ")")
    end
    F.hasAD = true
    return true
  end
  -- short-run supply: Y = Ybar + bs (P - Pe)  or  Y = K + bs P
  local allowedS = { [""] = 1, p = 1, pe = 1, ybar = 1 }
  if onlyMonos(r, allowedS) and cf(r, "p") > 0 then
    local bs = cf(r, "p")
    setv(into, F, "bs", bs)
    if r.ybar and r.pe then
      F.sras = { kind = "sym", bs = bs }
    elseif r.ybar then
      F.sras = { kind = "ybar", bs = bs }
    elseif r.pe then
      F.sras = { kind = "pe", bs = bs, K = cf(r, "") }
    else
      -- Y = K + bs P (numbers substituted): K = Ybar - bs Pe
      F.sras = { kind = "num", bs = bs, K = cf(r, "") }
    end
    if F.sras.kind == "num" and (nm == "y" or nm == "ys" or nm == "sras" or nm == "as") then
      -- Y = K + bs*P is the substituted short-run supply: record Pe once Ybar is known
      F.sras.numK = cf(r, "")
    end
    return true
  end
  return false
end

-- labor market: Y = A(a1 N - a2 N^2) ,  Ns = Sa + Sb w
EQT.labm = function(F, eq, into, ctx)
  local r, nm = eq.rhs, eq.name
  if not nm then return false end
  -- marginal product written directly: MPN = A(100 - N) or MPN = 100 - N  (labor demand w = MPN)
  if nm == "mpn" or nm == "nd" or nm == "w" then
    local okm = { [""] = 1, n = 1, a = 1, ["a n"] = 1 }
    if onlyMonos(r, okm) and (r.n or r["a n"]) and not (nm == "w" and r.w) then
      local hasA = r.a or r["a n"]
      local c0 = hasA and (r.a or 0) or (r[""] or 0)
      local c1 = hasA and (r["a n"] or 0) or (r.n or 0)
      if c1 < 0 and c0 > 0 then
        setv(into, F, "a1", c0); setv(into, F, "a2", -c1 / 2)
        if not hasA then into.A = into.A or 1; FR.addNote(F.assume, "A is not written in the marginal product, so A = 1") end
        return true
      end
    end
  end
  if nm == "y" or nm == "output" then
    local okm = { ["n"] = 1, ["n^2"] = 1, ["a n"] = 1, ["a n^2"] = 1 }
    if onlyMonos(r, okm) and (r["n"] or r["a n"]) and (r["n^2"] or r["a n^2"]) then
      local a1 = r["a n"] or r["n"]
      local a2 = -(r["a n^2"] or r["n^2"])
      setv(into, F, "a1", a1); setv(into, F, "a2", a2)
      if not (r["a n"]) then FR.addNote(F.assume, "A is not written in the production function, so A = 1") ; into.A = into.A or 1 end
      return true
    end
    return false
  end
  if nm == "ns" or nm == "ls" or nm == "n" or nm == "supply" then
    local okm = { [""] = 1, w = 1 }
    if onlyMonos(r, okm) and r.w then
      setv(into, F, "Sa", cf(r, "")); setv(into, F, "Sb", r.w)
      return true
    end
  end
  return false
end

-- goods market + money market + real exchange rate (PS6)
EQT.gmk = function(F, eq, into, ctx)
  local r, nm = eq.rhs, eq.name
  if not nm then return false end
  local function take(monos)
    return onlyMonos(r, monos)
  end
  if (nm == "c" or nm == "cd") and take({ [""] = 1, y = 1, r = 1 }) then
    setv(into, F, "c0", cf(r, ""))
    if r.y then setv(into, F, "cY", r.y) end
    if r.r then setv(into, F, "cr", -r.r) end
    return true
  elseif (nm == "i" or nm == "id") and take({ [""] = 1, r = 1 }) then
    setv(into, F, "i0", cf(r, ""))
    if r.r then setv(into, F, "ir", -r.r) end
    return true
  elseif (nm == "nx") and take({ [""] = 1, y = 1, r = 1, rx = 1 }) then
    setv(into, F, "x0", cf(r, ""))
    if r.y then setv(into, F, "xY", -r.y) end
    if r.r then setv(into, F, "xr", -r.r) end
    if r.rx then setv(into, F, "xR", -r.rx) end
    return true
  elseif (nm == "l" or nm == "md") and take({ [""] = 1, y = 1, r = 1 }) then
    if r[""] then setv(into, F, "m0", r[""]) end
    if r.y then setv(into, F, "mY", r.y) end
    if r.r then setv(into, F, "mr", -r.r) end
    return true
  elseif nm == "rx" and take({ [""] = 1, r = 1 }) then
    setv(into, F, "R0", cf(r, "")); setv(into, F, "Rr", cf(r, "r")); return true
  end
  return false
end

-- real money demand  Md/P = L0 + LY Y - Li i
EQT.mdem = function(F, eq, into, ctx)
  local l, r = eq.lhs, eq.rhs
  local isL = false
  if eq.name == "l" then isL = true end
  if l["md p^-1"] or l["m p^-1"] or l["p^-1 md"] then isL = true end
  if not isL then return false end
  local okm = { [""] = 1, y = 1, i = 1 }
  if not onlyMonos(r, okm) then return false end
  setv(into, F, "L0", r[""] or 0)
  if r.y then setv(into, F, "LY", r.y) end
  if r.i then setv(into, F, "Li", -r.i) end
  return true
end
-- nominal form  Md = P (L0 + LY Y - Li i)
local EQT_mdemL = EQT.mdem
EQT.mdem = function(F, eq, into, ctx)
  if EQT_mdemL(F, eq, into, ctx) then return true end
  if eq.name ~= "md" then return false end
  local r = eq.rhs
  local okm = { p = 1, ["p y"] = 1, ["y p"] = 1, ["i p"] = 1, ["p i"] = 1 }
  if not onlyMonos(r, okm) then return false end
  local LY = r["p y"] or r["y p"]
  local Li = r["i p"] or r["p i"]
  if not (LY or Li) then return false end
  setv(into, F, "L0", r.p or 0)
  if LY then setv(into, F, "LY", LY) end
  if Li then setv(into, F, "Li", -Li) end
  FR.addNote(F.assume, "Md = P x L(Y, i): the real demand L is the bracket")
  return true
end

-- Phillips curve  pi = pie - h (u - un)     Okun  (Y - Ybar)/Ybar = -ok (u - un)
EQT.phil = function(F, eq, into, ctx)
  local r, nm = eq.rhs, eq.name
  if nm == "pi" and r.pie and r.u and (r.ubar or r.un) then
    setv(into, F, "h", -r.u)
    return true
  end
  if nm == "pi" and r.pie and r.u and r[""] then
    setv(into, F, "h", -r.u)
    -- pi = pie - h(u - 0.05): the natural rate is written as a number
    if into.un == nil and F.A.un == nil and r.u < 0 then setv(into, F, "un", r[""] / (-r.u)) end
    return true
  end
  local l = eq.lhs
  if (l["y ybar^-1"] or l["ybar^-1 y"]) and r.u then
    setv(into, F, "ok", -r.u)
    if not (r.ubar or r.un) and r[""] and into.un == nil and F.A.un == nil and r.u < 0 then setv(into, F, "un", r[""] / (-r.u)) end
    return true
  end
  -- Taylor rule with explicit weights: i = tc + ty * gap + tp * pi
  if (nm == "i" or nm == "ff" or nm == "r") and r.pi then
    setv(into, F, "tp", r.pi)
    setv(into, F, "tc", r[""] or 0)
    local wy = r.yg or r.gapy or r.gap or r["y ybar^-1"]
    if wy then setv(into, F, "ty", wy) end
    -- (Y - Ybar)/Ybar expands to Y/Ybar - 1: put the -1 x weight back into the intercept
    if r["y ybar^-1"] then setv(into, F, "tc", (r[""] or 0) + r["y ybar^-1"]) end
    F.taylor = true
    return true
  end
  return false
end

----------------------------------------------------------------------
-- extraction of one block of sentences into a frame
----------------------------------------------------------------------
-- a sentence that lists several assignments with commas ("Ybar = 100, AD = 200 - 2P, M = 1000 to 1200, unanticipated")
-- is cut into one clause per assignment so that a scenario word only affects its own clause
function FR.splitClauses(sens)
  local out = {}
  for _, sen in ipairs(sens) do
    local toks = sen.toks
    local neq = 0
    for _, t in ipairs(toks) do if t.k == "op" and t.t == "=" then neq = neq + 1 end end
    if neq < 2 then
      out[#out + 1] = sen
    else
      local cur, depth = {}, 0
      local pieces = {}
      for i, t in ipairs(toks) do
        if t.k == "op" and t.t == "(" then depth = depth + 1 end
        if t.k == "op" and t.t == ")" then depth = depth - 1 end
        local cut = false
        if depth == 0 and t.k == "op" and t.t == "," then
          local hasEq = false
          for q = i + 1, #toks do
            local x = toks[q]
            if x.k == "op" and x.t == "," and depth == 0 then break end
            if x.k == "op" and x.t == "=" then hasEq = true; break end
          end
          cut = hasEq
        end
        if cut then pieces[#pieces + 1] = cur; cur = {} else cur[#cur + 1] = t end
      end
      pieces[#pieces + 1] = cur
      for pi, p in ipairs(pieces) do
        if #p > 0 then out[#out + 1] = { toks = p, q = (pi == #pieces) and sen.q or false, semi = sen.semi } end
      end
    end
  end
  return out
end

function FR.extract(F, sens, opt)
  opt = opt or {}
  local dom = F.dom
  local D = ENG.dom[dom]
  sens = FR.splitClauses(sens)
  for si, sen in ipairs(sens) do
    local toks = sen.toks
    local txt = PX.lowerText(toks)
    F.nsent = F.nsent + 1
    F.text = F.text .. txt
    local scen = PX.hasAny(txt, SCEN_WORDS) or opt.scen
    local neg = false
    for _, w in ipairs(NEG_WORDS) do if txt:find(w, 1, true) then neg = true end end
    if PX.hasAny(txt, SEQ_WORDS) then F.seq = true end
    -- regime words
    if PX.hasAny(txt, PX.REG.sr) then F.srFlag = true end
    if PX.hasAny(txt, PX.REG.lr) then F.lrFlag = true end
    -- equations --------------------------------------------------------------
    local eqs = TX.equations(toks)
    local eqRange = {}
    local ctx = { eqRange = eqRange, times = F.times }
    for _, eq in ipairs(eqs) do
      local nonConst = not PL.isConst(eq.rhs) or not eq.name
      if nonConst then
        for q = eq.i, eq.j do eqRange[q] = true end
        local into = (scen or (eq.name and eq.name:match("%d$") and eq.name:match("^[a-z]+1$"))) and F.B or F.A
        local role = (into == F.B) and "B" or "A"
        ctx.before = words(toks, 1, eq.i - 1)
        local fn = EQT[dom]
        local ok
        if fn and into == F.A then
          -- read into a scratch table first: a second version of an equation already given (a new AD curve, a new NX)
          -- is the changed case, not an overwrite of the first one
          local tmp = setmetatable({}, { __index = F.A })
          ok = fn(F, eq, tmp, ctx)
          if ok then
            local moved = false
            for k, v in pairs(tmp) do
              local old = F.A[k]
              if old ~= nil and type(v) == "number" and math.abs(old - v) > 1e-9 * math.max(1, math.abs(v)) and F.B[k] == nil then
                F.B[k] = v; moved = true
              else
                F.A[k] = v
              end
            end
            if moved then FR.addNote(F.assume, "a second version of an equation was read as the new (changed) case") end
          end
        else
          ok = fn and fn(F, eq, into, ctx)
        end
        if not ok and into == F.B then
          ok = fn and fn(F, eq, F.A, ctx)    -- no base version yet
        end
        if ok then
          F.nEq = (F.nEq or 0) + 1
        else
          F.eqsOther[#F.eqsOther + 1] = eq
        end
      end
    end
    -- mentions and numbers -------------------------------------------------------
    local ments = PX.mentions(toks, dom)
    for _, m in ipairs(ments) do F.mentioned[m.var] = true end
    local items, unb = PX.bind(toks, ments, dom, ctx)
    for _, t in ipairs(toks) do if t.k == "num" then F.nnum = F.nnum + 1 end end
    for _, it in ipairs(items) do
      local var = it.var
      local val, rel, note = PX.value(D, it)
      local vinfo = D.by[var]
      local isRateV = vinfo and (vinfo.kind == "unit" or vinfo.kind == "ratio" or vinfo.kind == "rate")
      if it.pct and it.kind == "level" and not isRateV and not it.pp and vinfo and vinfo.kind ~= "any" then
        F.unparsed[#F.unparsed + 1] = U.num(it.raw) .. "% next to " .. var .. " (a percent of what?)"
        it.skip = true
      end
      if not it.skip then
      F.used[var] = true
      F.boundNum = F.boundNum + 1
      if note then FR.addNote(F.assume, var .. ": " .. note) end
      if it.kind == "by" then
        F.chg[var] = { val = val, rel = rel, pp = it.pp, pct = it.pct }
      elseif it.kind == "to" then
        F.B[var] = val
      elseif it.kind == "base" then
        F.A[var] = val
      else
        if F.A[var] ~= nil and (scen or opt.scen) then
          F.B[var] = val
        elseif F.A[var] ~= nil and math.abs(F.A[var] - val) > 1e-12 * math.max(1, math.abs(val)) then
          if F.B[var] == nil and #F.times >= 1 then
            F.B[var] = val
            FR.addNote(F.assume, "the two dates/periods in the question are treated as before (first) and after (second)")
          elseif F.B[var] == nil then
            F.alts = F.alts or {}
            F.alts[var] = F.alts[var] or { F.A[var] }
            F.alts[var][#F.alts[var] + 1] = val
            FR.addNote(F.assume, var .. " is given as " .. U.num(F.A[var]) .. " and as " .. U.num(val) .. " with no change wording, so I treat them as separate cases")
          end
        else
          F.A[var] = val
        end
      end
      end
    end
    for _, u in ipairs(unb) do
      F.unparsed[#F.unparsed + 1] = U.num(u.num.v) .. (u.num.pct and "%" or "") .. " (not tied to a variable)"
      F.unNums[#F.unNums + 1] = { v = u.num.v, pct = u.num.pct }
    end
    -- "X is constant / unchanged / fixed": a growth variable equal to zero ---------------------
    do
      local gm = SV and SV.GROWTH and SV.GROWTH[dom]
      local mStart = {}
      for _, m in ipairs(ments) do mStart[m.a] = true end
      for _, m in ipairs(ments) do
        local pre = toks[m.a - 1]
        local pre2 = toks[m.a - 2]
        -- "zero inflation", "no inflation", "inflation has been zero", "expected inflation is zero": the variable itself is 0
        local vk = D.by[m.var] and D.by[m.var].kind
        if vk == "rate" or vk == "unit" or vk == "ratio" or vk == "any" then
          local zero = pre and pre.k == "w" and (pre.t == "zero" or (pre.t == "no" and vk == "rate"))
          if not zero then
            for q = m.b + 1, math.min(#toks, m.b + 4) do
              local x = toks[q]
              if x.k ~= "w" then break end
              if x.t == "zero" then zero = true break end
              if not (x.t == "is" or x.t == "has" or x.t == "been" or x.t == "was" or x.t == "be" or x.t == "will" or x.t == "equal" or x.t == "equals" or x.t == "to" or x.t == "remains" or x.t == "stays" or x.t == "at") then break end
            end
          end
          if zero and F.A[m.var] == nil then
            F.A[m.var] = 0; F.used[m.var] = true; F.boundNum = F.boundNum + 1
            FR.addNote(F.assume, m.var .. " is zero")
          end
        end
        local preConst = (pre and pre.k == "w" and (pre.t == "constant" or pre.t == "fixed")) or (pre2 and pre2.k == "w" and (pre2.t == "constant" or pre2.t == "fixed"))
        if preConst then
          local g = gm and gm[m.var]
          if g and F.A[g] == nil then
            F.A[g] = 0; F.used[g] = true
            FR.addNote(F.assume, m.var .. " is constant, so " .. g .. " = 0")
          end
        end
        for q = m.b + 1, math.min(#toks, m.b + 5) do
          local x = toks[q]
          if x.k == "num" then break end
          if mStart[q] then break end      -- "Y keeps P constant": the word belongs to P
          if x.k == "w" and (x.t == "constant" or x.t == "unchanged" or x.t == "fixed" or x.t == "stays" or x.t == "same" or x.t == "remain" or x.t == "remains" or x.t == "stay") then
            local g = gm and gm[m.var]
            if g and F.A[g] == nil then
              F.A[g] = 0; F.used[g] = true
              FR.addNote(F.assume, m.var .. " is constant, so " .. g .. " = 0")
            elseif D.by[m.var] and m.var:sub(1, 1) == "g" and F.A[m.var] == nil then
              F.A[m.var] = 0
            end
            break
          end
        end
      end
    end
    -- targets: question clause, mentions that are not given a value in this sentence ---------
    local lo, hi, cue = PX.questionClause(toks, sen.q)
    if lo then
      local given = {}
      for _, it in ipairs(items) do given[it.m] = true end
      for _, m in ipairs(ments) do
        if m.a >= lo and m.b <= hi and not given[m] and not eqRange[m.a] then
          F.qual = F.qual
          FR.addT(F, m.var)
          F.qMention = true
        end
      end
      -- regime clauses inside the question
      local qtxt = PX.lowerText({ unpack(toks, lo, hi) })
      if PX.hasAny(qtxt, PX.REG.sr) then F.wantSR = true end
      if PX.hasAny(qtxt, PX.REG.lr) then F.wantLR = true end
    end
    if neg then F.neg = true end
    if scen then F.scen = true end
  end
  return F
end

----------------------------------------------------------------------
-- 6e. ASK, STAGE 5: validate + solve.  One generic sheet solver and a few scenario solvers,
--     all reading the same frame.  Every solver fills a result record S:
--       S.ans   = { "e = 1.5", ... }     direct answers
--       S.work  = { {k="f"|"p"|"b", s=}, ... }   formula / substitution lines
--       S.assume, S.notes, S.warn        text lists
--       S.need  = "what is missing" (string) when nothing could be computed
--       S.table = { rows } optional
----------------------------------------------------------------------

SV.GROWTH = {
  mdem = { M = "gM", P = "gP", Y = "gY", V = "gV", i = "gi", L = "gL" },
  ppp = { e = "ge", P = "pi", Pf = "pif" },
}
SV.DT = {   -- what to show when the question does not name a target
  money = { "mm", "M", "BASE", "DEP", "CU", "RES" },
  mdem = { "gP", "V", "Md", "L" },
  cash = { "AH", "W", "Inc", "Vc" },
  fxm = { "e", "Q", "Val" },
  ppp = { "RER", "ov", "ge", "gR" },
  nex = { "NEX" },
  fwd = { "pu", "prof", "parb", "profA" },
  ad = { "P", "Y" },
  labm = { "N", "w", "Y" },
  gmk = { "Y", "r", "C", "I", "NX", "P" },
  phil = { "pi", "u", "gapY" },
}
SV.SRC = {
  money = "Money.pptx 36-65, Chapter 10 (10.7-10.8), PS5 Q3-Q4",
  mdem = "Money.pptx 7-35, Chapter 10 (10.3-10.5), PS5 Q5-Q7",
  cash = "Chapter 10 exercises 2-3 (cash management)",
  fxm = "ExchangeRateMarket1.pptx, ExchangeRateMarket2.pptx, Chapter 11-12, PS6 Q1, Q4",
  ppp = "ExchangeRateMarket2.pptx (PPP), Chapter 11, PS6 Q2-Q3",
  nex = "Chapter 12 (net exports, J-curve)",
  fwd = "ExchangeRateMarket1.pptx 16-18, Chapter 11 (forward, arbitrage)",
  ad = "BusinessCycle.pptx, Chapter 9 (9.4-9.5, exercises 4-10), PS5 Q2",
  labm = "Chapter 9 labor model, PS5 Q1",
  gmk = "Chapter 12 goods + money market, PS6 Q5-Q6",
  phil = "Chapter 9 (9.6, exercises 11-14), Chapter 10 (Taylor rule)",
}

local function merge(A, B)
  local G = {}
  for k, v in pairs(A or {}) do G[k] = v end
  for k, v in pairs(B or {}) do G[k] = v end
  return G
end
SV.merge = merge

local function isRateVar(D, name)
  local vi = D.by[name]
  return vi and (vi.kind == "unit" or vi.kind == "ratio" or vi.kind == "rate")
end

-- value text with the unit convention of the sheets (rates in percent)
function SV.fv(D, name, x)
  if x == nil then return "?" end
  if isRateVar(D, name) then return U.pd(x) end
  local ax = math.abs(x)
  if ax >= 1e12 then return U.num(x / 1e12) .. " trillion" end
  if ax >= 1e9 then return U.num(x / 1e9) .. " billion" end
  return U.num(x)
end

-- meaning of a move, for the answer line
SV.MEAN = {
  ppp = { RER = { "real appreciation of the domestic currency", "real depreciation of the domestic currency" }, e = { "the domestic currency appreciates", "the domestic currency depreciates" },
          ge = { "the domestic currency appreciates faster", "the domestic currency depreciates faster" } },
  fxm = { e = { "the base currency appreciates", "the base currency depreciates" } },
}

-- plain-words meaning added to some answer lines
local function sgnTxt(x, up, dn, zero) if x > 1e-12 then return up elseif x < -1e-12 then return dn else return zero end end
SV.ANSNOTE = {
  ppp = {
    ge = function(x) return sgnTxt(x, "(domestic currency APPRECIATES by " .. U.pd(x) .. ")", "(domestic currency DEPRECIATES by " .. U.pd(-x) .. ")", "(no change)") end,
    ov = function(x) return sgnTxt(x, "(domestic currency OVERVALUED by " .. U.pd(x) .. ": expect it to depreciate)", "(domestic currency UNDERVALUED by " .. U.pd(-x) .. ": expect it to appreciate)", "(PPP holds)") end,
    RER = function(x) return sgnTxt(x - 1, "(> 1: domestic goods dearer, currency overvalued)", "(< 1: domestic goods cheaper, currency undervalued)", "(= 1: PPP holds)") end,
    gR = function(x) return sgnTxt(x, "(real appreciation)", "(real depreciation)", nil) end,
  },
  fxm = {
    IV = function(x) return sgnTxt(x, "(central bank BUYS the base currency)", "(central bank SELLS the base currency)", "(no intervention)") end,
  },
  fwd = {
    pu = function(x) return sgnTxt(x, "(BUY the currency forward, then sell it spot when the contract settles)", "(SELL the currency forward, then buy it spot to deliver)", "(no profit)") end,
    parb = function(x) return sgnTxt(x, "(buy in market 1, sell in market 2)", "(buy in market 2, sell in market 1)", "(no arbitrage)") end,
  },
  phil = {
    gapY = function(x) return sgnTxt(x, "(output ABOVE full employment)", "(output BELOW full employment)", "(at full employment)") end,
  },
  mdem = {
    gV = function(x) return sgnTxt(x, "(velocity rises)", "(velocity falls)", "(velocity unchanged)") end,
  },
}

local function dirWord(a, b)
  local d = b - a
  if math.abs(d) <= 1e-9 * math.max(1, math.abs(a)) then return "no change" end
  return d > 0 and "UP" or "DOWN"
end
SV.dirWord = dirWord

-- turn "changes" (by x% / by x points) into new values, or into growth variables when no baseline exists --------
function SV.resolve(F)
  local D = ENG.dom[F.dom]
  local need = {}
  local gm = SV.GROWTH[F.dom] or {}
  for var, c in pairs(F.chg) do
    local base = F.A[var]
    if base ~= nil then
      if c.rel then F.B[var] = base * (1 + c.val) else F.B[var] = base + c.val end
    elseif gm[var] and (c.rel or c.pct) then
      local g = gm[var]
      if F.A[g] == nil then
        F.A[g] = c.val
        FR.addNote(F.assume, var .. " changes by " .. U.pd(c.val) .. ", which is the growth variable " .. g .. " = " .. U.pd(c.val))
      end
    elseif D.by[var] and (D.by[var].kind == "unit" or D.by[var].kind == "rate" or D.by[var].kind == "any") and not c.rel then
      -- an additive change with no starting value: only the size of the move is known
      need[#need + 1] = var
      F.needBase = F.needBase or {}
      F.needBase[var] = c
    else
      need[#need + 1] = var
      F.needBase = F.needBase or {}
      F.needBase[var] = c
    end
  end
  return need
end

local function label(D, v)
  local vi = D.by[v]
  if not vi or vi.desc == "" then return v end
  local d = (vi.desc:match("^([^%(]*)") or ""):gsub("%s+$", ""):gsub("%s+%S*[/=]%S*$", "")
  if d == "" or #d > 40 then return v end
  return v .. " (" .. d .. ")"
end

-- split an ENG.report into answers and calculation lines ----------------------------------------------------------
local function takeReport(S, dom, given, res, targets, full)
  local R2 = newR()
  ENG.report(R2, dom, given, res, targets)
  S.seen = S.seen or {}
  for _, it in ipairs(R2.items) do
    if it.k == "f" or it.k == "p" or it.k == "b" then
      local key = it.k .. "|" .. it.s
      if (full or not (it.k == "p" and it.s:sub(1, 5) == "Uses:")) and not S.seen[key] then
        S.seen[key] = true
        S.work[#S.work + 1] = { k = it.k, s = it.s }
      end
    elseif it.k == "w" then
      S.warn[#S.warn + 1] = it.s:gsub("^CHECK: ", "")
    elseif it.k == "ans" then
      -- the last line of a derivation: keep it in the work too, so the steps end with the number
      local key = "b|" .. it.s
      if not S.seen[key] then S.seen[key] = true; S.work[#S.work + 1] = { k = "b", s = it.s } end
    end
  end
end

local function newS()
  return { ans = {}, work = {}, assume = {}, notes = {}, warn = {}, tables = {}, topics = {} }
end
SV.newS = newS

local function assumedFrom(S, D, res, A)
  local nz, zs = {}, {}
  local wt = {}
  for _, w in ipairs(S.work) do wt[#wt + 1] = w.s end
  local wtext = " " .. table.concat(wt, " \n ") .. " "
  local function used(v)
    if #wt == 0 then return true end
    return wtext:find("%f[%w_]" .. v .. "%f[^%w_]") ~= nil
  end
  for _, v in ipairs(D.vars) do
    local h = res.how[v.name]
    if h and h.default and v.kind ~= "sw" and used(v.name) then
      if res.known[v.name] == 0 then zs[#zs + 1] = v.name else nz[#nz + 1] = v.name .. " = " .. SV.fv(D, v.name, res.known[v.name]) end
    end
  end
  if #nz > 0 then S.assume[#S.assume + 1] = "assumed " .. table.concat(nz, ", ") end
  if #zs > 0 then S.assume[#S.assume + 1] = "terms not mentioned taken as 0: " .. table.concat(zs, ", ") end
  for _, stp in ipairs(res.steps or {}) do
    if stp.assumed and used(stp.var) then S.assume[#S.assume + 1] = stp.rel.name .. " (" .. stp.rel.eq .. ")" end
  end
end

-- missing-input text -------------------------------------------------------------------------------------------------
local function whyMissing(S, dom, given, tg)
  local D = ENG.dom[dom]
  local sug = ENG.suggest(dom, given, tg)
  if #sug > 0 then
    local show = {}
    for i = 1, math.min(8, #sug) do show[i] = sug[i] end
    return "to find " .. tg .. " I need ONE of: " .. table.concat(show, ", ")
  end
  local best
  for _, r in ipairs(ENG.relsFor(dom)) do
    for _, vname in ipairs(r.vars) do
      if vname == tg then
        local miss = {}
        for _, w in ipairs(r.vars) do if given[w] == nil and w ~= tg and not (D.by[w] and D.by[w].def ~= nil) then miss[#miss + 1] = w end end
        if not best or #miss < #best.miss then best = { r = r, miss = miss } end
      end
    end
  end
  if best and #best.miss > 0 then
    return "to find " .. tg .. " I still need: " .. table.concat(best.miss, ", ") .. "  (from " .. best.r.eq .. ")"
  end
  return "not enough information to find " .. tg
end
SV.whyMissing = whyMissing

----------------------------------------------------------------------
-- generic sheet solver (money, money demand, cash, PPP, net exports, forwards, Phillips, labor, FX market)
----------------------------------------------------------------------
function SV.sheet(F, S)
  local dom = F.dom
  local D = ENG.dom[dom]
  local needBase = SV.resolve(F)
  local A, B = F.A, F.B
  -- a "new" value with no starting value is just another given (e.g. coefficients read after "initially A = 1")
  if next(B) ~= nil then
    local keep = false
    for k in pairs(B) do if A[k] ~= nil then keep = true end end
    if keep then
      for k, v in pairs(B) do if A[k] == nil and not (F.chg and F.chg[k]) then A[k] = v; B[k] = nil end end
    end
  end
  local hasB = next(B) ~= nil
  local G2 = hasB and merge(A, B) or A
  local resA = ENG.run(dom, A)
  local resB = hasB and ENG.run(dom, G2) or resA
  for _, w in ipairs(resB.warn) do S.warn[#S.warn + 1] = w end
  -- levels before / after -> growth rates (money demand): gY, gi, gM, gP, gV from the two runs
  local allKnown = #F.T > 0
  -- a target reached only through an assumed (fallback) step does not count as known
  local function viaAssumed(res, v)
    local st, gv0 = {}, {}
    ENG.need(res, v, st, gv0)
    for _, k in ipairs(st) do if res.steps[k] and res.steps[k].assumed then return true end end
    return false
  end
  local growthy = A.etaY ~= nil or A.etai ~= nil or PX.hasAny(F.text or "", { "percent", "percentage", "growth", "elasticity", "grow" })
  for _, t in ipairs(F.T) do
    if t:sub(1, 1) == "g" and D.by[t] and D.by[t].kind == "rate" then growthy = true end
  end
  for _, t in ipairs(F.T) do
    if resB.known[t] == nil then allKnown = false
    elseif dom == "mdem" and hasB and growthy and viaAssumed(resB, t) then allKnown = false end
  end
  if dom == "mdem" and hasB and not allKnown then
    local gm = SV.GROWTH.mdem
    local gv = merge(A, {})
    local did = false
    for lv, g in pairs(gm) do
      local a0, a1 = resA.known[lv], resB.known[lv]
      if a0 ~= nil and a1 ~= nil and a0 ~= 0 and B[lv] ~= nil and (gv[g] == nil or gv[g] == 0) then
        gv[g] = a1 / a0 - 1; did = true
        FR.addNote(F.assume, g .. " = " .. lv .. " after / " .. lv .. " before - 1 = " .. U.pd(gv[g]))
      end
    end
    -- i changes when r changes (pie fixed)
    if B.r ~= nil and resA.known.i and resB.known.i and resA.known.i ~= 0 and (gv.gi == nil or gv.gi == 0) then
      gv.gi = resB.known.i / resA.known.i - 1; did = true
      FR.addNote(F.assume, "gi = i after / i before - 1 = " .. U.pd(gv.gi))
    end
    -- the interest rate is given and nothing moves it: gi = 0
    if did and (gv.gi == nil) and (A.r ~= nil or A.i ~= nil) and B.r == nil and B.i == nil and B.pie == nil then
      gv.gi = 0
      FR.addNote(F.assume, "the interest rate does not change, so gi = 0")
    end
    if did then
      F.growthRun = gv
      for _, k in ipairs({ "Y", "i", "M", "P", "V", "r", "L" }) do gv[k] = nil end
      -- the level givens are replaced by their growth rates
      local rg = ENG.run(dom, gv)
      resA = rg; resB = rg; hasB = false; G2 = gv; B = {}
    end
  end
  local T = {}
  do
    -- a level target in a growth problem ("percentage increase in the nominal interest rate") means its growth variable
    local gmT = SV.GROWTH[dom]
    local growthRun = false
    if gmT then for _, g in pairs(gmT) do if A[g] ~= nil or G2[g] ~= nil then growthRun = true end end end
    for _, t in ipairs(F.T) do
      local g = gmT and gmT[t]
      if g and F.growthRun and A[t] ~= nil and resB.known[t] == nil and G2[g] == nil then
        -- a level target after a growth run: new level = old level x (1 + growth)
        T[#T + 1] = g
        F.levelFromGrowth = F.levelFromGrowth or {}
        F.levelFromGrowth[g] = { v = t, base = A[t] }
      elseif g and F.growthRun and G2[g] ~= nil and A[t] ~= nil then
        -- the level is held fixed by the question (its growth is given): nothing to find
      elseif g and growthRun and A[t] == nil and B[t] == nil and resB.known[t] == nil then
        T[#T + 1] = g
        FR.addNote(F.assume, "asked for the % change in " .. t .. ", so the target is " .. g)
      else
        T[#T + 1] = t
      end
    end
  end
  local auto = false
  if #T == 0 then
    auto = true
    local cand = SV.DT[dom] or {}
    for _, v in ipairs(cand) do
      local h = resB.how[v]
      if resB.known[v] ~= nil and h and h.step then T[#T + 1] = v end
    end
    if #T == 0 then
      for _, v in ipairs(D.vars) do
        local h = resB.how[v.name]
        if h and h.step and v.kind ~= "sw" and #T < 6 then T[#T + 1] = v.name end
      end
    end
    if hasB then
      -- show what moved
      local moved = {}
      for _, v in ipairs(D.vars) do
        local a, b = resA.known[v.name], resB.known[v.name]
        if a ~= nil and b ~= nil and v.kind ~= "sw" and math.abs(b - a) > 1e-9 * math.max(1, math.abs(a)) and B[v.name] == nil then moved[#moved + 1] = v.name end
      end
      if #moved > 0 then T = moved end
    end
  end
  local solved, unsolved = {}, {}
  for _, t in ipairs(T) do
    if resB.known[t] ~= nil then solved[#solved + 1] = t else unsolved[#unsolved + 1] = t end
  end
  S.autoTarget = auto
  for _, t in ipairs(solved) do
    local after = resB.known[t]
    local line = label(D, t) .. " = " .. SV.fv(D, t, after)
    local before = resA.known[t]
    if hasB and before ~= nil and not (B[t] ~= nil) then
      local bl = "before"
      if F.times and #F.times >= 2 then
        local y1, y2 = F.times[1], F.times[#F.times]
        if y1 > y2 then y1, y2 = y2, y1 end
        bl = tostring(math.floor(y1))
        line = line .. "   (" .. bl .. ": " .. SV.fv(D, t, before) .. ", " .. dirWord(before, after)
      else
        line = line .. "   (before " .. SV.fv(D, t, before) .. ": " .. dirWord(before, after)
      end
      local mm = SV.MEAN[dom] and SV.MEAN[dom][t]
      local dw = dirWord(before, after)
      if mm and dw ~= "no change" then line = line .. " - " .. (dw == "UP" and mm[1] or mm[2]) end
      line = line .. ")"
    end
    local an = SV.ANSNOTE[dom] and SV.ANSNOTE[dom][t]
    if an then local extra = an(after, resB.known); if extra then line = line .. "  " .. extra end end
    S.ans[#S.ans + 1] = line
    local lg = F.levelFromGrowth and F.levelFromGrowth[t]
    if lg then
      local nv = lg.base * (1 + after)
      S.ans[#S.ans + 1] = lg.v .. " = " .. SV.fv(D, lg.v, lg.base) .. " x (1 + " .. U.pd(after) .. ") = " .. SV.fv(D, lg.v, nv)
    end
    if hasB and before ~= nil and not (B[t] ~= nil) and math.abs(after - before) > 1e-12 and PX.hasAny(F.text or "", { "by how much", "how much does", "how much will", "how much do", "change in", "changes by", "what is the change", "how much has" }) then
      local d = after - before
      if isRateVar(D, t) then
        S.ans[#S.ans + 1] = "Change in " .. t .. ": " .. (d > 0 and "+" or "") .. U.num(d * 100) .. " percentage points (" .. SV.fv(D, t, before) .. " to " .. SV.fv(D, t, after) .. ")"
      else
        S.ans[#S.ans + 1] = "Change in " .. t .. ": " .. (d > 0 and "+" or "") .. U.num(d) .. (before ~= 0 and ("  (" .. U.pd(d / before) .. ")") or "")
      end
    end
  end
  if #solved > 0 then
    if hasB then
      local list = {}
      for kk, x in pairs(B) do list[#list + 1] = kk .. ": " .. SV.fv(D, kk, A[kk] ~= nil and A[kk] or (resA.known[kk] or 0)) .. " -> " .. SV.fv(D, kk, x) end
      table.sort(list)
      S.work[#S.work + 1] = { k = "p", s = "After the change (" .. table.concat(list, ", ") .. "):" }
    end
    takeReport(S, dom, G2, resB, solved, false)
    assumedFrom(S, D, resB, G2)
  end
  for _, t in ipairs(unsolved) do
    S.need = (S.need and (S.need .. "; ") or "") .. whyMissing(S, dom, G2, t)
  end
  for _, v in ipairs(needBase) do
    local c = F.needBase[v]
    S.need = (S.need and (S.need .. "; ") or "") .. "you gave a change in " .. v .. " (" .. (c.rel and U.pd(c.val) or U.num(c.val)) .. ") but not its starting value"
  end
  S.solved, S.unsolved = solved, unsolved
  S.resA, S.resB, S.G2 = resA, resB, G2
  return #solved > 0
end

----------------------------------------------------------------------
-- AD-AS family:  AD = a - bP + cM/P ; fixed price in the short run ; expectations ; PS5 adjustment path
----------------------------------------------------------------------
local function adFmt(p, Pv)
  local pv = Pv and ("(" .. U.num(Pv) .. ")") or "P"
  local s = U.num(p.a)
  if p.b ~= 0 then s = s .. " - " .. U.num(p.b) .. (Pv and pv or "P") end
  if p.c ~= 0 then s = s .. " + " .. U.num(p.c * p.M) .. "/" .. (Pv and U.num(Pv) or "P") end
  return s
end
local function adExpPrice(a, b, c, M, Yb, bs, Pe)
  -- a - bP + cM/P = Yb + bs (P - Pe)   ->   (b + bs) P^2 + (Yb - a - bs Pe) P - cM = 0
  local qa, qb, qc = b + bs, Yb - a - bs * Pe, -c * M
  if qa == 0 then return nil end
  local disc = qb * qb - 4 * qa * qc
  if disc < 0 then return nil end
  return (-qb + math.sqrt(disc)) / (2 * qa)
end

function SV.ad(F, S)
  local A, B = F.A, F.B
  local D = ENG.dom.ad
  local pA = { a = A.a, b = A.b or 0, c = A.c or 0, M = A.M or 0, Yb = A.Yb }
  local pB = merge(pA, {})
  for _, k in ipairs({ "a", "b", "c", "M", "Yb" }) do if B[k] ~= nil then pB[k] = B[k] end end
  local changed = false
  for _, k in ipairs({ "a", "b", "c", "M", "Yb" }) do if B[k] ~= nil and B[k] ~= pA[k] then changed = true end end
  if pA.a == nil and pB.a ~= nil then pA.a = pB.a end
  local txt = F.text
  local lam = F.lam
  -- PS5 price adjustment path  P(t+1) = P(t) + lam (Y(t) - Ybar)
  if lam then
    if pB.a == nil or pB.Yb == nil or A.P == nil then
      S.need = "the price-adjustment path needs a, the M/P coefficient, Ybar and the current price P"
      return false
    end
    local N = F.nper or 2
    local M = pB.M
    -- AD in the money form Y = a + c M/P (PS5), or the linear form Y = a - b P (Chapter 9)
    local c, bb = pB.c, pB.b
    if (M or 0) ~= 0 and c == 0 then c, bb = pB.b, 0 end
    if (M or 0) == 0 then c = 0 end
    local P = A.P
    S.work[#S.work + 1] = { k = "f", s = (c ~= 0 and "Y(t) = a + c M / P(t)" or "Y(t) = a - b P(t)") .. "        P(t+1) = P(t) + lambda (Y(t) - Ybar)" }
    local rows = {}
    for t = 0, N do
      local Y = pB.a - bb * P + c * M / P
      local Pn = P + lam * (Y - pB.Yb)
      rows[#rows + 1] = { t, P, Y, Pn }
      local yTxt = (c ~= 0) and (U.num(pB.a) .. " + " .. U.num(c) .. " x " .. U.num(M) .. " / " .. U.num(P)) or (U.num(pB.a) .. " - " .. U.num(bb) .. " x " .. U.num(P))
      S.work[#S.work + 1] = { k = "p", s = "t+" .. t .. ":  Y = " .. yTxt .. " = " .. U.num(Y) .. ";   P(t+" .. (t + 1) .. ") = " .. U.num(P) .. " + " .. U.num(lam) .. " x (" .. U.num(Y) .. " - " .. U.num(pB.Yb) .. ") = " .. U.num(Pn) }
      local lab = (t == 0) and "t" or ("t+" .. t)
      S.ans[#S.ans + 1] = "Period " .. lab .. ":  P = " .. U.num(P) .. ",  Y = " .. U.num(Y) .. ((Y > pB.Yb + 1e-9) and "  (above Ybar)" or ((Y < pB.Yb - 1e-9) and "  (below Ybar)" or "  (at Ybar)"))
      if t == N then S.ans[#S.ans + 1] = "Next price P(t+" .. (t + 1) .. ") = " .. U.num(Pn) .. ";  long run: P -> " .. U.num(ADM.priceFor(pB.a, pB.b, pB.c, pB.M, pB.Yb) or 0) .. ", Y -> " .. U.num(pB.Yb) end
      P = Pn
    end
    S.notes[#S.notes + 1] = "Price is fixed within the period, so output is whatever AD says; the price adjusts for the next period."
    return true
  end
  if pA.a == nil or pA.Yb == nil then
    -- maybe only the new curve was written (a scenario sentence came first)
    S.need = "I need the AD curve (a, and b or c with M) and full-employment output Ybar"
    return false
  end
  local exp = F.sras or PX.hasAny(txt, { "unanticipated", "unexpected", "expected price", "price expected", "surprise", "pe " }) and F.sras ~= nil
  if F.sras or (F.hasAD and PX.hasAny(txt, { "unanticipated", "unexpected", "surprise" }) and A.bs) then
    local bs = A.bs or (F.sras and F.sras.bs)
    if not bs then S.need = "I need the slope of short-run supply (the number multiplying P - Pe)"; return false end
    local old = ADM.priceFor(pA.a, pA.b, pA.c, pA.M, pA.Yb)
    local Pe0 = A.Pe
    if Pe0 == nil and F.sras and F.sras.kind == "num" then Pe0 = (pA.Yb - F.sras.K) / bs end
    if Pe0 == nil and F.sras and F.sras.kind == "pe" then Pe0 = (pA.Yb - F.sras.K) / bs; end
    if Pe0 == nil then Pe0 = old end
    if Pe0 == nil then S.need = "I need the expected price Pe (or enough to find the old long-run price)"; return false end
    if not changed then
      S.ans[#S.ans + 1] = "With no change in demand the long-run price is P = " .. U.num(old) .. " and Y = " .. U.num(pA.Yb)
      return true
    end
    local nper = F.nper or 1
    local want = F.nper
    local Pe = Pe0
    S.work[#S.work + 1] = { k = "f", s = "AD:  Y = a - b P + c M / P      SRAS:  Y = Ybar + bs (P - Pe)" }
    S.work[#S.work + 1] = { k = "p", s = "The change is unanticipated, so the first expected price is the old long-run price: Pe = " .. U.num(Pe0) }
    local lastP, lastY
    for t = 1, math.max(nper, 1) do
      local P = adExpPrice(pB.a, pB.b, pB.c, pB.M, pB.Yb, bs, Pe)
      if not P then S.need = "no positive price solves that period"; return false end
      local Y = pB.Yb + bs * (P - Pe)
      S.work[#S.work + 1] = { k = "p", s = "Period " .. t .. ": " .. adFmt(pB) .. " = " .. U.num(pB.Yb) .. " + " .. U.num(bs) .. "(P - " .. U.num(Pe) .. ")  gives  P = " .. U.num(P) .. ",  Y = " .. U.num(Y) }
      if (not want and t == 1) or (want and t == nper) then
        S.ans[#S.ans + 1] = "Period " .. t .. ": P = " .. U.num(P) .. ", Y = " .. U.num(Y)
      end
      Pe = P
      lastP, lastY = P, Y
    end
    local PL = ADM.priceFor(pB.a, pB.b, pB.c, pB.M, pB.Yb)
    if F.wantLR or F.lrFlag or not F.nper then
      S.ans[#S.ans + 1] = "Long run: P = " .. U.num(PL) .. ", Y = " .. U.num(pB.Yb)
      S.work[#S.work + 1] = { k = "p", s = "Long run: Y = Ybar, so " .. adFmt(pB) .. " = " .. U.num(pB.Yb) .. "  gives  P = " .. U.num(PL) }
    end
    S.notes[#S.notes + 1] = "Unanticipated change: Pe stays at the old price in the first period, then catches up to last period's price."
    return true
  end
  -- fixed-price short run and long run
  local P0 = A.P
  local fixedGiven = P0 ~= nil
  if P0 == nil then P0 = ADM.priceFor(pA.a, pA.b, pA.c, pA.M, pA.Yb) end
  if P0 == nil then S.need = "I cannot find the starting price from this AD curve; give P"; return false end
  local function adStr(p)
    local s = U.num(p.a)
    if p.b ~= 0 then s = s .. " - " .. U.num(p.b) .. "P" end
    if p.c ~= 0 then s = s .. " + " .. U.num(p.c) .. "(" .. U.num(p.M) .. ")/P" end
    return s
  end
  S.work[#S.work + 1] = { k = "f", s = "AD(P) = a - bP + cM/P      long run: AD(P) = Ybar" }
  if not changed and not fixedGiven then
    S.work[#S.work + 1] = { k = "p", s = adFmt(pA) .. " = " .. U.num(pA.Yb) .. "  gives  P = " .. U.num(P0) }
    S.ans[#S.ans + 1] = "P = " .. U.num(P0) .. ",  Y = " .. U.num(pA.Yb) .. "  (long run)"
    return true
  end
  if not changed and fixedGiven then
    local Y = ADM.demand(pA.a, pA.b, pA.c, pA.M, P0)
    S.work[#S.work + 1] = { k = "p", s = "Y = AD(" .. U.num(P0) .. ") = " .. U.num(Y) }
    S.ans[#S.ans + 1] = "Y = " .. U.num(Y) .. "  (" .. (Y > pA.Yb + 1e-9 and "above" or (Y < pA.Yb - 1e-9 and "below" or "at")) .. " Ybar = " .. U.num(pA.Yb) .. ")"
    return true
  end
  -- shock from the old equilibrium
  local wantSR = F.wantSR or F.srFlag
  local wantLR = F.wantLR or F.lrFlag
  if not wantSR and not wantLR then wantSR, wantLR = true, true end
  local Ysr = ADM.demand(pB.a, pB.b, pB.c, pB.M, P0)
  local Plr = ADM.priceFor(pB.a, pB.b, pB.c, pB.M, pB.Yb)
  if wantSR then
    S.work[#S.work + 1] = { k = "p", s = "Short run: the price stays at " .. U.num(P0) .. (fixedGiven and "" or " (old long-run price)") .. ". Y = AD(" .. U.num(P0) .. ") = " .. adFmt(pB, P0) .. " = " .. U.num(Ysr) }
    S.ans[#S.ans + 1] = "Short run: P = " .. U.num(P0) .. ",  Y = " .. U.num(Ysr)
  end
  if wantLR then
    if Plr == nil then S.warn[#S.warn + 1] = "no positive long-run price for the new curve" else
      S.work[#S.work + 1] = { k = "p", s = "Long run: " .. adFmt(pB) .. " = " .. U.num(pB.Yb) .. "  gives  P = " .. U.num(Plr) }
      S.ans[#S.ans + 1] = "Long run: P = " .. U.num(Plr) .. ",  Y = " .. U.num(pB.Yb)
    end
  end
  return true
end

----------------------------------------------------------------------
-- goods market + money market (PS6 Q5-Q6): long run (Y = Ybar), short run (P fixed), or "Y always at full employment"
----------------------------------------------------------------------
function SV.gmk(F, S)
  local D = ENG.dom.gmk
  local A, B = F.A, F.B
  local txt = F.text
  local hasM = (A.M ~= nil) or (B.M ~= nil)
  local wantSR = F.wantSR or F.srFlag
  local wantLR = F.wantLR or F.lrFlag
  local alwaysFE = PX.hasAny(txt, { "always at the full employment", "always at full employment", "output is always", "y = ybar", "continues to be equal to full" })
  local hasB = next(B) ~= nil
  -- no money market in the problem (PS6 Q6): output is pinned at full employment, shocks or not
  if not hasM and A.mY == nil and A.mr == nil and A.P == nil and B.P == nil and A.L == nil and not wantSR then
    if not alwaysFE then FR.addNote(F.assume, "no money market is given, so output stays at full employment (Y = Ybar)") end
    alwaysFE = true
  end
  local function run(given, T)
    local r = ENG.run("gmk", given)
    return r
  end
  local function show(tag, r, given, T)
    local tg = {}
    for _, t in ipairs(T) do if r.known[t] ~= nil then tg[#tg + 1] = t end end
    local parts = {}
    for _, t in ipairs(T) do
      if r.known[t] ~= nil then parts[#parts + 1] = t .. " = " .. SV.fv(D, t, r.known[t]) end
    end
    return table.concat(parts, ", "), tg
  end
  local T = {}
  for _, t in ipairs(F.T) do T[#T + 1] = t end
  local auto = #T == 0
  if auto then T = { "Y", "r", "C", "I", "NX" }; if hasM then T[#T + 1] = "P" end end
  if A.Yb == nil and B.Yb == nil and (wantLR or alwaysFE) then S.need = "I need full-employment output Ybar"; return false end
  -- regime of the base case
  local base = merge(A, {})
  local anyShock = hasB
  local function lrGiven(g)
    local x = merge(g, {})
    x.Y = nil
    x.lrg = 1
    return x
  end
  -- case 1: no shock
  if not anyShock then
    local g
    if alwaysFE or wantLR or A.P == nil then
      g = lrGiven(base)
      if base.Y ~= nil then g.Y = base.Y; g.lrg = nil end
      local r = run(g, T)
      for _, w in ipairs(r.warn) do S.warn[#S.warn + 1] = w end
      local line, tg = show("", r, g, T)
      if #tg == 0 then
        S.need = "not enough to solve the goods market (need the C, I, NX equations, G and Ybar)"
        return false
      end
      S.ans[#S.ans + 1] = (alwaysFE or wantLR or true) and ("Full employment (Y = Ybar): " .. line) or line
      takeReport(S, "gmk", g, r, tg, false)
      assumedFrom(S, D, r, g)
      return true
    end
    -- short run with P given
    local r = run(base, T)
    local line, tg = show("", r, base, T)
    S.ans[#S.ans + 1] = "Short run (P = " .. U.num(A.P) .. "): " .. line
    takeReport(S, "gmk", base, r, tg, false)
    assumedFrom(S, D, r, base)
    return #tg > 0
  end
  -- case 2: shock. Base case is the full-employment equilibrium (LR) unless Y was handed to us.
  local g0 = lrGiven(base)
  if alwaysFE then
    local g1 = lrGiven(merge(base, B))
    if B.Yb ~= nil then g1.Yb = B.Yb end
    local r1 = run(g1, T)
    local line, tg = show("", r1, g1, T)
    if #tg == 0 then S.need = "not enough to solve (check the C, I, NX, G equations)"; return false end
    S.ans[#S.ans + 1] = "Output stays at full employment: " .. line
    takeReport(S, "gmk", g1, r1, tg, false)
    assumedFrom(S, D, r1, g1)
    return true
  end
  local r0 = run(g0, T)
  local P0 = A.P or r0.known.P
  if (wantSR or not wantLR) then
    if P0 == nil then S.need = "the short run holds P fixed; I need M (to get the starting price) or P itself"; return false end
    local g1 = merge(merge(base, B), {})
    g1.Y = nil; g1.lrg = nil; g1.P = P0
    if B.Yb ~= nil then g1.Yb = B.Yb end
    local r1 = run(g1, T)
    for _, w in ipairs(r1.warn) do S.warn[#S.warn + 1] = w end
    local line, tg = show("", r1, g1, T)
    if #tg > 0 then
      S.ans[#S.ans + 1] = "Short run (P fixed at " .. SV.fv(D, "P", P0) .. "): " .. line
      S.work[#S.work + 1] = { k = "p", s = "Start: full employment with the old settings gives P = " .. SV.fv(D, "P", P0) .. "; the short run keeps that price and solves Y and r from both markets together." }
      takeReport(S, "gmk", g1, r1, tg, false)
      assumedFrom(S, D, r1, g1)
    else
      S.need = "not enough to solve the short run"
      return false
    end
  end
  if wantLR then
    local g2 = lrGiven(merge(base, B))
    if B.Yb ~= nil then g2.Yb = B.Yb end
    local r2 = run(g2, T)
    local line, tg = show("", r2, g2, T)
    if #tg > 0 then
      S.ans[#S.ans + 1] = "Long run (Y = Ybar): " .. line
      if not wantSR then takeReport(S, "gmk", g2, r2, tg, false) end
    end
  end
  return #S.ans > 0
end

----------------------------------------------------------------------
-- exchange-rate market: equilibrium, shifts, pegs, bands.  Reads fxm sheet; adds central-bank action.
----------------------------------------------------------------------
function SV.fxm(F, S)
  local D = ENG.dom.fxm
  local A, B = F.A, F.B
  local txt = F.text
  local pegWords = PX.hasAny(txt, { "keep", "peg", "fixed exchange", "constant nominal", "defend", "commit", "maintain", "hold the exchange", "constant exchange" })
  local bandWords = F.eL ~= nil or PX.hasAny(txt, { "band" })
  local hasB = next(B) ~= nil
  -- equilibrium before / after
  local gA = {}
  for _, k in ipairs({ "Da", "Db", "Sa", "Sb" }) do gA[k] = A[k] end
  local gB = merge(gA, B)
  local have = (gA.Da and gA.Db and gA.Sa and gA.Sb) ~= nil
  if not have and hasB then
    -- only the new curves were written; treat them as the market
    gA = merge(gB, {})
  end
  local rA = ENG.run("fxm", gA)
  local rB = hasB and ENG.run("fxm", gB) or rA
  local ep = A.ep or (pegWords and A.e) or nil
  if A.e ~= nil and (gA.Da ~= nil) and not pegWords and A.ep == nil then
    -- an exchange rate given next to the curves with no peg words: treat as the rate being defended
    ep = A.e
  end
  if ep == nil and pegWords and rA.known.e ~= nil then
    ep = rA.known.e
    FR.addNote(S.assume, "the rate to defend is the equilibrium rate before the change, e = " .. U.num(ep))
  end
  local T = F.T
  local wantIV = false
  for _, t in ipairs(T) do if t == "IV" or t == "IVo" or t == "XS" then wantIV = true end end
  if PX.hasAny(txt, { "buy or sell", "buy/sell", "central bank", "bank of", "intervene", "intervention", "reserves", "has to do", "needs to do" }) and (ep ~= nil or bandWords) then wantIV = true end
  local eqLine = function(r, tag)
    return tag .. "e = " .. U.num(r.known.e) .. ",  Q = " .. U.num(r.known.Q) .. ",  value traded = " .. U.num(r.known.Val)
  end
  if not wantIV then
    -- plain equilibrium (and shift)
    local tg = {}
    for _, t in ipairs(T) do tg[#tg + 1] = t end
    if #tg == 0 then tg = { "e", "Q", "Val" } end
    if rB.known.e == nil then
      S.need = "I need the demand and supply curves (Qd = Da - Db e, Qs = Sa + Sb e)"
      return false
    end
    S.ans[#S.ans + 1] = (hasB and "After: " or "") .. eqLine(rB, "")
    takeReport(S, "fxm", hasB and gB or gA, rB, { "e", "Q", "Val" }, false)
    if hasB and rA.known.e ~= nil then
      S.ans[#S.ans + 1] = "Before: " .. eqLine(rA, "")
      local d = rB.known.e - rA.known.e
      S.ans[#S.ans + 1] = "The price of the base currency goes " .. dirWord(rA.known.e, rB.known.e) .. " (e: " .. U.num(rA.known.e) .. " -> " .. U.num(rB.known.e) .. "): " ..
        (d > 1e-9 and "the base currency appreciates" or (d < -1e-9 and "the base currency depreciates" or "no change"))
    end
    return rB.known.e ~= nil
  end
  -- intervention at ep (or band edge)
  if rB.known.e == nil then S.need = "I need the demand and supply curves to find the market rate"; return false end
  local eMkt = rB.known.e
  local target = ep
  if bandWords and F.eL and F.eU then
    if eMkt < F.eL then target = F.eL elseif eMkt > F.eU then target = F.eU else target = nil end
    if target == nil then
      S.ans[#S.ans + 1] = "No intervention needed: the market rate e = " .. U.num(eMkt) .. " is inside the band [" .. U.num(F.eL) .. ", " .. U.num(F.eU) .. "]."
      return true
    end
  end
  if target == nil then S.need = "I need the exchange rate to defend (the peg or band edge)"; return false end
  local g = merge(gB, { ep = target })
  local r = ENG.run("fxm", g)
  if r.known.IV == nil then S.need = "I need the demand and supply curves to find the quantities at the pegged rate"; return false end
  local iv = r.known.IV
  local ivo = r.known.IVo
  if math.abs(iv) < 1e-9 then
    S.ans[#S.ans + 1] = "No intervention: demand = supply at e = " .. U.num(target)
  elseif iv < 0 then
    S.ans[#S.ans + 1] = "The central bank must SELL " .. U.num(-iv) .. " units of the base currency (and buy " .. U.num(-ivo) .. " units of the other currency)."
  else
    S.ans[#S.ans + 1] = "The central bank must BUY " .. U.num(iv) .. " units of the base currency (and sell " .. U.num(ivo) .. " units of the other currency)."
  end
  takeReport(S, "fxm", g, r, { "Qdp", "Qsp", "IV", "IVo" }, false)
  S.notes[#S.notes + 1] = "Excess demand for the base currency at the pegged rate means the bank must sell it; excess supply means it must buy it."
  assumedFrom(S, D, r, g)
  return true
end

----------------------------------------------------------------------
-- Big Mac / price-index valuation
----------------------------------------------------------------------
function SV.bigmac(toks, S)
  local items = {}
  local n = #toks
  for i = 1, n do
    local t = toks[i]
    if t.k == "num" and not t.pct then
      local lab
      local nx = toks[i + 1]
      local j = i + 1
      if nx and nx.k == "w" and (nx.t == "in" or nx.t == "for" or nx.t == "at") then
        j = i + 2
        if toks[j] and toks[j].k == "w" and (toks[j].t == "the" or toks[j].t == "a") then j = j + 1 end
      end
      local ws = {}
      for q = j, math.min(n, j + 3) do
        local x = toks[q]
        if x.k == "w" and not ({ ["and"] = 1, ["the"] = 1, ["a"] = 1, ["costs"] = 1, ["cost"] = 1, ["is"] = 1, ["was"] = 1, ["while"] = 1, ["but"] = 1 })[x.t] then ws[#ws + 1] = x.raw else break end
      end
      if #ws > 0 then lab = table.concat(ws, " ") end
      if not lab then
        local pv = toks[i - 1]
        local k = i - 1
        local back = {}
        while k >= 1 and #back < 2 and toks[k].k == "w" and not ({ ["is"] = 1, ["costs"] = 1, ["cost"] = 1, ["and"] = 1, ["was"] = 1, ["a"] = 1 })[toks[k].t] do table.insert(back, 1, toks[k].raw); k = k - 1 end
        if #back > 0 then lab = table.concat(back, " ") end
      end
      if lab and not lab:lower():find("^big") and not lab:lower():find("mac") then items[#items + 1] = { lab = lab, p = t.v } end
    end
  end
  if #items < 2 then return false end
  local base = items[1]
  for _, it in ipairs(items) do
    local l = it.lab:lower()
    if l:find("us") or l:find("united states") or l:find("america") or l:find("dollar") then base = it; break end
  end
  S.work[#S.work + 1] = { k = "f", s = "RER = price abroad (in home currency) / home price ;  RER > 1 overvalued, RER < 1 undervalued" }
  for _, it in ipairs(items) do
    if it ~= base then
      local ratio = it.p / base.p
      local pct = (ratio - 1) * 100
      S.work[#S.work + 1] = { k = "p", s = it.lab .. ": " .. U.num(it.p) .. " / " .. U.num(base.p) .. " = " .. U.num(ratio) }
      S.ans[#S.ans + 1] = it.lab .. ": " .. (pct > 0 and "OVERvalued by " or "UNDERvalued by ") .. U.num(math.abs(pct)) .. "%; PPP predicts a " .. (pct > 0 and "depreciation" or "appreciation") .. " against " .. base.lab
    end
  end
  S.notes[#S.notes + 1] = "Prices must all be in one currency (current spot rates)."
  return true
end
-- real exchange rate from country price levels / burger prices and a quoted rate ---------------------------------------------
local ENTS = {
  { id = "Canada", w = "canada canadian" },
  { id = "Switzerland", w = "switzerland swiss sfr sfrs franc francs" },
  { id = "Japan", w = "japan japanese yen yens" },
  { id = "Euro area", w = "euro euros eurozone france french germany german" },
  { id = "Mexico", w = "mexico mexican peso pesos" },
  { id = "UK", w = "uk britain british pound pounds england" },
  { id = "Turkey", w = "turkey turkish lira" },
  { id = "China", w = "china chinese yuan" },
  { id = "India", w = "india indian rupee rupees" },
  { id = "Argentina", w = "argentina argentine argentinian" },
  { id = "Brazil", w = "brazil brazilian reals" },
  { id = "Russia", w = "russia russian ruble rubles rouble" },
  { id = "Korea", w = "korea korean" },
  { id = "Australia", w = "australia australian aud" },
  { id = "Sweden", w = "sweden swedish krona kronor" },
  { id = "Norway", w = "norway norwegian krone" },
  { id = "Chile", w = "chile chilean" },
  { id = "Venezuela", w = "venezuela venezuelan bolivar" },
  { id = "Zimbabwe", w = "zimbabwe" },
  { id = "Hong Kong", w = "hong kong hkd" },
  { id = "Italy", w = "italy italian" },
  { id = "Spain", w = "spain spanish" },
  { id = "USA", w = "us usa u.s. america american united dollar dollars" },
}
local ENTW = {}
for _, e in ipairs(ENTS) do for w in e.w:gmatch("%S+") do ENTW[w] = e.id end end

local function entOf(word) return ENTW[word] end

function SV.countryRER(text, S)
  local low = text:lower():gsub("[,;]", " ")
  if not (low:find("real exchange rate", 1, true) or low:find("real appreciation", 1, true) or low:find("real depreciation", 1, true) or (" " .. low .. " "):find("%Wrer%W")) then return false end
  -- sentences with a year
  local sens = {}
  if not low:match("[%.%?!]%s*$") then low = low .. "." end
  for s in (low .. " "):gmatch("(.-[%.%?!])%s") do sens[#sens + 1] = s end
  if #sens == 0 then sens[1] = low end
  -- one long sentence with several dates (PS6 Q3c): each clause belongs to the year that closes it
  do
    local out = {}
    for _, s in ipairs(sens) do
      local ys = {}
      for y in s:gmatch("%f[%d](1[89]%d%d)%f[%D]") do ys[y] = true end
      for y in s:gmatch("%f[%d](20%d%d)%f[%D]") do ys[y] = true end
      local n = 0
      for _ in pairs(ys) do n = n + 1 end
      if n >= 2 then
        local pos = 1
        while true do
          local a, b = s:find("%f[%d][12][089]%d%d%f[%D]", pos)
          if not a then break end
          local y = s:sub(a, b)
          if (y:match("^1[89]") or y:match("^20")) then
            out[#out + 1] = s:sub(pos, b) .. "."
            pos = b + 1
          else
            -- not a year: keep scanning past it
            local piece = s:sub(pos, b)
            pos = b + 1
            out[#out + 1] = piece
          end
        end
        if pos <= #s then out[#out + 1] = s:sub(pos) end
      else
        out[#out + 1] = s
      end
    end
    sens = out
  end
  local periods, order = {}, {}
  local cur = "now"
  local domHint
  for _, s in ipairs(sens) do
    local yr = s:match("%f[%d](1[89]%d%d)%f[%D]") or s:match("%f[%d](20%d%d)%f[%D]")
    if yr then cur = yr end
    if not periods[cur] then periods[cur] = { prices = {} }; order[#order + 1] = cur end
    local P = periods[cur]
    -- rate "1.5 sfr per canadian dollar" / "120 yens needed to buy 1 euro"
    local num, nw, d1, d2 = s:match("([%d%.]+)%s+([a-z]+)%s+per%s+([a-z]+)%s*([a-z]*)")
    if num then
      local den = entOf(d1) or entOf(d2)
      if d1 == "canadian" or d1 == "swiss" then den = entOf(d1) end
      if entOf(nw) and den then P.rate = { v = tonumber(num), num = entOf(nw), den = den } end
    else
      local n2, w2, w3 = s:match("([%d%.]+)%s+([a-z]+)%s+needed%s+to%s+%a+%s+1%s+([a-z]+)")
      if not n2 then n2, w2, w3 = s:match("([%d%.]+)%s+([a-z]+)%s+to%s+%a+%s+1%s+([a-z]+)") end
      if n2 and entOf(w2) and entOf(w3) then P.rate = { v = tonumber(n2), num = entOf(w2), den = entOf(w3) } end
    end
    -- price levels: "the canadian price level rose to 160"
    for a, b in s:gmatch("()price levels?()") do
      local before = s:sub(math.max(1, a - 30), a - 1)
      local adj = before:match("([a-z%.]+)%s+$")
      local nm = s:sub(b, b + 60):match("^%s*[a-z]*%s*[a-z]*%s*[a-z]*%s*([%d%.]+)")
      local plural = s:sub(a, b - 1):find("levels", 1, true)
      if plural then
        local seg = s:sub(b, b + 70)
        local ents = {}
        for w in seg:gmatch("[a-z%.]+") do
          if entOf(w) then ents[#ents + 1] = entOf(w) end
          if #ents >= 2 then break end
        end
        local v = seg:match("([%d%.]+)")
        if v and #ents >= 1 then for _, e in ipairs(ents) do P.prices[e] = tonumber(v) end end
      elseif adj and entOf(adj) then
        local seg = s:sub(b, b + 40)
        local v = seg:match("^%s*[a-z]*%s*[a-z]*%s*[a-z]*%s*([%d%.]+)")
        if v then P.prices[entOf(adj)] = tonumber(v) end
      end
    end
    -- burger / good prices: "500 yens in japan", "5 euro in france"
    for pos, v, w in s:gmatch("()([%d%.]+)%s+([a-z]+)") do
      local prevw = s:sub(1, pos - 1):match("([a-z]+)%s*$")
      if entOf(w) and not (prevw == "buy" or prevw == "purchase" or prevw == "get" or prevw == "per") and (low:find("big mac", 1, true) or low:find("bigmac", 1, true) or low:find("price of a", 1, true) or low:find("cost", 1, true) or low:find("sells for", 1, true) or low:find("priced at", 1, true)) then
        if not s:find(v .. " " .. w .. " needed", 1, true) and not s:find(v .. " " .. w .. " per", 1, true) and not s:find(v .. " " .. w .. " to ", 1, true) then
          P.prices[entOf(w)] = tonumber(v)
        end
      end
    end
    local dm = s:match("([a-z]+)%s+is%s+the%s+domestic")
    if dm and entOf(dm) then domHint = entOf(dm) end
    local a1 = s:match("real exchange rate of the ([a-z]+)") or s:match("rer of the ([a-z]+)") or s:match("real exchange rate of ([a-z]+)") or s:match("rer of ([a-z]+)")
    if a1 and entOf(a1) then domHint = domHint or entOf(a1) end
  end
  -- need at least one period with a rate and two prices
  local good = {}
  for _, y in ipairs(order) do
    local P = periods[y]
    local n = 0
    for _ in pairs(P.prices) do n = n + 1 end
    if P.rate and n >= 2 then good[#good + 1] = y end
  end
  if #good == 0 then return false end
  local first = periods[good[1]].rate
  local Dm = domHint or first.den
  local Fm
  if first.den == Dm then Fm = first.num elseif first.num == Dm then Fm = first.den else return false end
  S.work[#S.work + 1] = { k = "f", s = "RER = e x P / Pf   (e = " .. Fm .. " currency per 1 " .. Dm .. " currency, P = " .. Dm .. " price, Pf = " .. Fm .. " price)" }
  local rers = {}
  for _, y in ipairs(good) do
    local P = periods[y]
    local r = P.rate
    local e
    if r.den == Dm then e = r.v elseif r.num == Dm then e = 1 / r.v else return false end
    local p, pf = P.prices[Dm], P.prices[Fm]
    if not p or not pf then return false end
    local rer = e * p / pf
    rers[#rers + 1] = { y = y, rer = rer }
    local lab = (y ~= "now") and (y .. ": ") or ""
    S.work[#S.work + 1] = { k = "p", s = lab .. "e = " .. U.num(e) .. ", P = " .. U.num(p) .. ", Pf = " .. U.num(pf) .. "  ->  RER = " .. U.num(e) .. " x " .. U.num(p) .. " / " .. U.num(pf) .. " = " .. U.num(rer) }
  end
  local tfq = low:find("true", 1, true) or low:find("false", 1, true) or low:find("uncertain", 1, true)
  if #rers >= 2 then
    local a, b = rers[1], rers[#rers]
    local up = b.rer > a.rer + 1e-9
    local dn = b.rer < a.rer - 1e-9
    local what = up and ("a REAL APPRECIATION of the " .. Dm .. " currency") or (dn and ("a REAL DEPRECIATION of the " .. Dm .. " currency") or "no change in the real exchange rate")
    local claim
    if tfq then
      if low:find("real appreciation", 1, true) then claim = up and "TRUE" or "FALSE"
      elseif low:find("real depreciation", 1, true) then claim = dn and "TRUE" or "FALSE" end
    end
    S.ans[#S.ans + 1] = (claim and (claim .. ": ") or "") .. "RER goes from " .. U.num(a.rer) .. " (" .. a.y .. ") to " .. U.num(b.rer) .. " (" .. b.y .. "): " .. what .. "."
  else
    local r = rers[1]
    S.ans[#S.ans + 1] = "RER = " .. U.num(r.rer) .. "  (" .. (r.rer > 1 and ("the " .. Dm .. " currency is overvalued by " .. U.num((r.rer - 1) * 100) .. "%") or (r.rer < 1 and ("the " .. Dm .. " currency is undervalued by " .. U.num((1 - r.rer) * 100) .. "%") or "PPP holds")) .. ")"
  end
  S.notes[#S.notes + 1] = "RER > 1: domestic goods are expensive relative to foreign goods (domestic currency overvalued, real appreciation when it rises)."
  S.src = "ExchangeRateMarket2.pptx slides on RER; PS6 Q3(c)"
  return true
end

-- arbitrage: the same currency quoted in two places -> buy where cheap, sell where dear -------------------------------------------
function SV.arbitrage(text, S)
  local low = text:lower()
  if not low:match("[%.%?!]%s*$") then low = low .. "." end
  local quotes = {}
  for sen in low:gmatch("([^%.%?!;]*%d[^%.%?!;]*)") do end
  -- sentences may contain decimals: split on ". " / "? " / "; " only
  local parts = {}
  local buf = low:gsub("(%d)%.(%d)", "%1<dot>%2")
  for sen in buf:gmatch("([^%.%?!;]+)") do parts[#parts + 1] = sen:gsub("<dot>", ".") end
  for _, sen in ipairs(parts) do
    local place = sen:match("^%s*([a-z]+)%s*:") or sen:match("%f[%a]in%s+([a-z]+)") or sen:match("%f[%a]at%s+([a-z]+)")
    local last
    for n in sen:gmatch("(%d*%.?%d+)") do last = n end
    if place and last and place ~= "the" and place ~= "a" and place ~= "exchange" then
      quotes[#quotes + 1] = { p = place, v = tonumber(last) }
    end
  end
  if #quotes < 2 or quotes[1].p == quotes[2].p or not quotes[1].v or not quotes[2].v then return false end
  local a, b = quotes[1], quotes[2]
  local cheap, dear = a, b
  if b.v < a.v then cheap, dear = b, a end
  local cap = function(w) return w:sub(1, 1):upper() .. w:sub(2) end
  S.work[#S.work + 1] = { k = "f", s = "Arbitrage: buy where the currency is cheap, sell where it is dear; profit per unit = high price - low price" }
  S.work[#S.work + 1] = { k = "p", s = cap(a.p) .. ": " .. U.num(a.v) .. "    " .. cap(b.p) .. ": " .. U.num(b.v) }
  if math.abs(a.v - b.v) < 1e-12 then
    S.ans[#S.ans + 1] = "Same price in both places: no arbitrage profit."
  else
    S.ans[#S.ans + 1] = "BUY in " .. cap(cheap.p) .. " at " .. U.num(cheap.v) .. ", SELL in " .. cap(dear.p) .. " at " .. U.num(dear.v) .. ": profit " .. U.num(dear.v - cheap.v) .. " per unit."
    S.ans[#S.ans + 1] = "Result of arbitrage: the price RISES in " .. cap(cheap.p) .. " (more buying) and FALLS in " .. cap(dear.p) .. " (more selling) until the two are equal."
  end
  S.src = "ExchangeRateMarket1.pptx (arbitrage); Chapter 11 ex. 4"
  return true
end

-- PPP: inflation in two named countries -> change of the nominal exchange rate ---------------------------------------------------
-- Big Mac with one price in each of two currencies and a quoted rate:
-- "Big Mac costs 4 dollars in the US and 400 yen in Japan, 110 yen per dollar"
local CURN = { USA = "dollar", Japan = "yen", Mexico = "peso", UK = "pound", ["Euro area"] = "euro", Switzerland = "franc", Canada = "Canadian dollar",
  China = "yuan", India = "rupee", Turkey = "lira", Russia = "ruble", Sweden = "krona", Norway = "krone", Brazil = "real" }
function SV.bigmac2(text, S)
  local low = " " .. text:lower():gsub("[,;:]", " ") .. " "
  local v, w1, w2 = low:match("([%d]*%.?[%d]+)%s+(%a+)%s+per%s+(%a+)")
  if not v then return false end
  local numE, denE = entOf(w1), entOf(w2)
  if not numE or not denE or numE == denE then return false end
  v = tonumber(v)
  local a0, b0 = low:find("[%d]*%.?[%d]+%s+%a+%s+per%s+%a+")
  local rest = low:sub(1, a0 - 1) .. " " .. low:sub(b0 + 1)
  local price = {}
  for x in rest:gmatch("%$%s*([%d]*%.?[%d]+)") do if not price.USA then price.USA = tonumber(x) end end
  rest = rest:gsub("%$%s*[%d]*%.?[%d]+", " ")
  local CURW = {}
  for w in ("dollar dollars usd yen yens peso pesos pound pounds euro euros franc francs sfr sfrs yuan rupee rupees lira ruble rubles rouble krona kronor krone reals"):gmatch("%S+") do CURW[w] = true end
  for x, w in rest:gmatch("([%d]*%.?[%d]+)%s+([%a%.]+)") do
    local e = entOf(w)
    if e and CURW[w] and not price[e] then price[e] = tonumber(x) end
  end
  -- "US 5", "UK 4 pounds": a country name right before the price
  for w, x in rest:gmatch("([%a%.]+)%s+([%d]*%.?[%d]+)") do
    local e = entOf(w)
    if e and not CURW[w] and not price[e] then price[e] = tonumber(x) end
  end
  local Pn, Pd = price[numE], price[denE]
  if not Pn or not Pd or Pn <= 0 or Pd <= 0 then return false end
  local cn, cd = CURN[numE] or (numE .. " currency"), CURN[denE] or (denE .. " currency")
  local eppp = Pn / Pd
  local RER = v * Pd / Pn
  local function pc(x) return U.num(math.floor(x * 1000 + 0.5) / 10) .. "%" end
  S.ans[#S.ans + 1] = "RER of the " .. cd .. " = " .. U.num(RER)
  if math.abs(RER - 1) < 1e-9 then
    S.ans[#S.ans + 1] = "PPP holds: neither currency is over- or undervalued."
  elseif RER > 1 then
    S.ans[#S.ans + 1] = "The " .. cd .. " is overvalued by " .. pc(RER - 1) .. " and the " .. cn .. " is undervalued by " .. pc(1 - 1 / RER) .. ". PPP predicts the " .. cd .. " depreciates."
  else
    S.ans[#S.ans + 1] = "The " .. cd .. " is undervalued by " .. pc(1 - RER) .. " and the " .. cn .. " is overvalued by " .. pc(1 / RER - 1) .. ". PPP predicts the " .. cd .. " appreciates."
  end
  S.work[#S.work + 1] = { k = "f", s = "RER = e x P / Pf   (e in " .. cn .. " per " .. cd .. ")" }
  S.work[#S.work + 1] = { k = "p", s = "RER = " .. U.num(v) .. " x " .. U.num(Pd) .. " / " .. U.num(Pn) .. " = " .. U.num(RER) }
  S.work[#S.work + 1] = { k = "f", s = "PPP rate = Pf / P" }
  S.work[#S.work + 1] = { k = "p", s = "PPP rate = " .. U.num(Pn) .. " / " .. U.num(Pd) .. " = " .. U.num(eppp) .. " " .. cn .. " per " .. cd .. "  (market rate " .. U.num(v) .. ")" }
  S.notes[#S.notes + 1] = "Over/undervaluation is measured by RER - 1 for the " .. cd .. "; the other currency's figure is 1 - 1/RER (or 1/RER - 1)."
  return true
end

function SV.countryInfl(text, S)
  local low = text:lower():gsub(";", " ")
  if not low:find("inflation", 1, true) then return false end
  if not (low:find("ppp", 1, true) or low:find("purchasing power", 1, true)) then return false end
  local inf = {}
  -- each country word takes the nearest percentage: just before it ("15% in turkey") or just after it ("in turkey was 15%")
  local words = {}
  for pos, w in low:gmatch("()(%a+)") do words[#words + 1] = { p = pos, w = w } end
  for _, wd in ipairs(words) do
    local e = entOf(wd.w)
    if e and wd.w ~= "dollar" and wd.w ~= "dollars" and not inf[e] then
      local before = low:sub(math.max(1, wd.p - 24), wd.p - 1)
      local after = low:sub(wd.p + #wd.w, wd.p + #wd.w + 40)
      local b0 = math.max(1, wd.p - 24)
      while b0 > 1 and low:sub(b0 - 1, b0 - 1):match("[%d%.%-]") do b0 = b0 - 1 end
      before = low:sub(b0, wd.p - 1)
      local vb, tb = before:match("([%d%.]+)%s*%%([%s%a]*)$")
      if not vb then vb, tb = before:match("([%d%.]+)%s*percent([%s%a]*)$") end
      for w2, p2 in after:gmatch("(%a+)()") do
        if entOf(w2) and w2 ~= "dollar" and w2 ~= "dollars" then after = after:sub(1, p2 - #w2 - 1); break end
      end
      local pa, va = after:match("()([%d%.]+)%s*%%")
      if not va then pa, va = after:match("()([%d%.]+)%s*percent") end
      local v = vb or va
      -- both sides hold a number: take the closer one ("in the us was 0.6%" after "15% and inflation in the")
      if vb and va then
        local db = #(tb or "")
        if tb and (tb:find("and") or tb:find("while") or tb:find("but")) then db = db + 100 end
        if pa - 1 < db then v = va end
      end
      if v then inf[e] = tonumber(v) end
    end
  end
  local list = {}
  for e, v in pairs(inf) do list[#list + 1] = { e = e, v = v } end
  if #list ~= 2 then return false end
  -- the currency whose value is asked is the domestic one
  local dom
  local w1 = low:match("value of the ([a-z]+)") or low:match("value of ([a-z]+)") or low:match("of the ([a-z]+) %a+ in terms")
  if w1 and entOf(w1) then dom = entOf(w1) end
  if not dom then
    local a1 = low:match("([a-z]+)%s+%a+%s+in terms of") or low:match("([a-z]+)%s+in terms of")
    if a1 and entOf(a1) then dom = entOf(a1) end
  end
  if not dom then
    local qs = low:match("([^%.]*%?)%s*$") or low
    for w in qs:gmatch("%a+") do
      if entOf(w) and w ~= "dollar" and w ~= "dollars" or (w == "dollar" and false) then dom = entOf(w); break end
    end
    if not dom then for w in qs:gmatch("%a+") do if entOf(w) then dom = entOf(w); break end end end
  end
  -- the asked currency word may belong to another country (peso: Mexico or Argentina): use the named country that is not the US
  local inList = false
  for _, x in ipairs(list) do if x.e == dom then inList = true end end
  if not inList then
    local other = {}
    for _, x in ipairs(list) do if x.e ~= "USA" then other[#other + 1] = x.e end end
    if #other == 1 then dom = other[1] else dom = nil end
  end
  if not dom then return false end
  local pd, pf, fe
  for _, x in ipairs(list) do if x.e == dom then pd = x.v else pf = x.v; fe = x.e end end
  if not pd or not pf then return false end
  local ge = pf - pd
  S.work[#S.work + 1] = { k = "f", s = "PPP keeps RER = e P / Pf constant:  %change in e = foreign inflation - domestic inflation" }
  S.work[#S.work + 1] = { k = "p", s = "%change in e = " .. U.num(pf) .. "% - " .. U.num(pd) .. "% = " .. U.num(ge) .. "%   (e = " .. fe .. " currency per 1 " .. dom .. " currency)" }
  S.ans[#S.ans + 1] = "The " .. dom .. " currency should change by " .. U.num(ge) .. "% against the " .. fe .. " currency (" .. (ge < 0 and "it DEPRECIATES" or "it APPRECIATES") .. ")."
  S.src = "ExchangeRateMarket2.pptx (PPP); Chapter 11 exercise"
  return true
end

----------------------------------------------------------------------
-- 6g. ASK, STAGE 7: CONCEPT ENGINE.  Qualitative rules (definitions, cause > effect, true/false) tagged with their source.
--     The same table prints the "Exam Facts" notes, so the notes and the answers cannot disagree.
--     A rule: g = group, t = title, cues = { {all of these phrases}, {or all of these} }, a = answer text, or up/dn = answers by direction,
--             ca = phrases naming the cause (to read the direction), src, doc/key = notes to open.  A "*" ends a prefix cue.
----------------------------------------------------------------------
-- ===== matching =================================================================================================================
local function cnorm(s)
  s = s:lower():gsub("%-", " "):gsub("%s+", " ")
  return s
end
CONCEPT.UPW = { "high", "increase*", "rise*", "rising", "higher", "grow*", "up", "expand*", "raise*", "improv*", "positive", "strength*", "stronger", "appreciat*", "purchase*", "buy", "buys", "more", "greater", "right" }
CONCEPT.DNW = { "low", "decrease*", "fall*", "lower", "drop*", "declin*", "reduc*", "cut*", "negative", "weaken*", "weaker", "shrink*", "contract*", "depreciat*", "sell*", "sells", "less", "left", "smaller" }

local function has(txt, cue)
  local c = cnorm(cue)
  if c:sub(-1) == "*" then
    c = c:sub(1, -2)
    return txt:find(" " .. c, 1, true) ~= nil
  end
  return txt:find(" " .. c .. " ", 1, true) ~= nil
end
CONCEPT.has = has

local function firstPos(txt, list)
  local best
  for _, c in ipairs(list) do
    local cc = cnorm(c)
    local star = cc:sub(-1) == "*"
    if star then cc = cc:sub(1, -2) end
    local p = txt:find(" " .. cc .. (star and "" or " "), 1, true)
    if p and (not best or p < best) then best = p end
  end
  return best
end

local function dirNear(txt, ca, rule)
  local pc = ca and firstPos(txt, ca) or nil
  local bestD, bestV
  local function scan(list, v)
    for _, c in ipairs(list) do
      local cc = cnorm(c)
      local star = cc:sub(-1) == "*"
      if star then cc = cc:sub(1, -2) end
      local from = 1
      while true do
        local p = txt:find(" " .. cc .. (star and "" or " "), from, true)
        if not p then break end
        local d = pc and (p >= pc and (p - pc) or (pc - p) * 1.5) or p
        if not bestD or d < bestD then bestD, bestV = d, v end
        from = p + 1
      end
    end
  end
  scan(CONCEPT.UPW, 1)
  scan(CONCEPT.DNW, -1)
  return bestV
end

function CONCEPT.try(txt0, folded, blocks)
  local txt = " " .. cnorm(txt0) .. " "
  local best, bestSc
  for _, r in ipairs(CONCEPT.list) do
    for _, grp in ipairs(r.cues) do
      local ok = true
      local sc = 0
      for _, c in ipairs(grp) do
        if has(txt, c) then sc = sc + #cnorm(c):gsub("%*", "") / 4 + 1 else ok = false; break end
      end
      if ok and (not bestSc or sc > bestSc) then best, bestSc = r, sc end
    end
  end
  if not best then return nil end
  local qual = false
  -- qualitative if the text has no equation and few numbers, or explicit words
  local nn, neq = 0, 0
  for _, t in ipairs(folded) do
    if t.k == "num" then nn = nn + 1 elseif t.k == "op" and t.t == "=" then neq = neq + 1 end
  end
  local wordsQ = has(txt, "what happens") or has(txt, "explain*") or has(txt, "true") or has(txt, "false") or has(txt, "uncertain") or has(txt, "define") or has(txt, "what is") or
                 has(txt, "what are") or has(txt, "why") or has(txt, "describe") or has(txt, "difference") or has(txt, "how would you") or has(txt, "how does") or has(txt, "does the") or has(txt, "will the")
  local strong = (neq == 0 and nn <= 1 and wordsQ) or (neq == 0 and nn == 0)
  return { rule = best, score = bestSc, strong = strong, txt = txt, tf = (has(txt, "true") and has(txt, "false")) or has(txt, "true or false") }
end

function CONCEPT.render(R, hit, openers, style)
  local r = hit.rule
  R.card(r.t:upper())
  local ans = r.a
  if not ans then
    local d = dirNear(hit.txt, r.ca, r)
    if d == -1 then ans = r.dn elseif d == 1 then ans = r.up end
    if not ans then
      R.a("It depends on the direction of the change.")
      R.p("If it rises: " .. r.up)
      R.p("If it falls: " .. r.dn)
    end
  end
  if ans and hit.tf and r.v then ans = r.v .. ".  " .. ans end
  if ans then R.a(ans) end
  if style ~= "brief" then
    R.k("This is a rule from the course notes, not a calculation. Give numbers and ask for a value to get a calculation.")
  end
  R.items[#R.items + 1] = { k = "card", s = "SOURCE", det = true }
  R.items[#R.items + 1] = { k = "p", s = r.src, det = true }
  if hit.rule.doc then openers[#openers + 1] = { doc = r.doc, key = r.key } end
  R.items[#R.items + 1] = { k = "k", s = "NOTE: press D for the source.", det = false }
end

----------------------------------------------------------------------
-- 6f. ASK, STAGE 6: ONE routing system.  normalize -> candidate topics -> frames -> solve -> pick -> render
----------------------------------------------------------------------
local RT = {}

RT.CUE = {
  money = { "money multiplier", "multiplier", "monetary base", "currency ratio", "currency-deposit", "reserve ratio", "reserve-deposit", "reserves", "deposits", "vault cash",
            "nonbank public", "banks", "fed ", "open market", "bank reserves", "base money", "high powered" },
  mdem = { "velocity", "quantity theory", "money demand", "demand for money", "inflation", "income elasticity", "interest elasticity", "elasticity", "fisher", "nominal interest",
           "real interest", "money growth", "money supply grow", "expected inflation", "real money", "price level" },
  cash = { "trips", "bank trips", "average cash", "cash holdings", "cash management", "paycheck", "per month", "every two weeks", "withdraw" },
  fxm = { "demand for", "supply of", "exchange rate", "pounds", "currency", "qd", "qs", "central bank", "peg", "band", "intervene", "intervention", "buy or sell", "buy/sell", "equilibrium exchange",
          "nominal exchange rate", "reserves of", "capital controls", "exchange control" },
  ppp = { "ppp", "purchasing power", "big mac", "bigmac", "real exchange rate", "overvalued", "undervalued", "inflation differential", "law of one price", "relative price", "appreciat", "depreciat" },
  nex = { "net exports", "j-curve", "j curve", "marshall", "trade balance", "exports", "imports", "trade deficit", "marshall-lerner" },
  fwd = { "forward", "arbitrage", "spot", "expected exchange rate", "speculat", "futures", "forward rate", "covered" },
  ad = { "aggregate demand", "short-run supply", "short run supply", "sras", "lras", "full-employment output", "full employment output", "ybar", "unanticipated", "expected price",
         "demand shock", "supply shock", "productivity shock", "ad curve", "ad =", "ad1", "long run", "short run", "pe" },
  labm = { "labor supply", "labor demand", "marginal product of labor", "mpn", "production function", "productivity", "hours worked", "wage", "ns =" },
  gmk = { "goods market", "money market", "consumption", "investment", "government purchases", "net exports", "real interest rate", "desired consumption", "desired investment", "money demand",
          "full employment output", "real exchange rate" },
  phil = { "phillips", "okun", "unemployment", "natural rate", "taylor", "output gap", "actual inflation", "expected inflation" },
}
RT.DOCMAP = {
  money = { doc = "ch10", key = "multiplier" }, mdem = { doc = "ch10", key = "mdemand" }, cash = { doc = "ch10", key = "cash" },
  fxm = { doc = "ch11", key = "fxmarket" }, ppp = { doc = "ch11", key = "ppp" }, nex = { doc = "ch12", key = "nex" }, fwd = { doc = "ch11", key = "forward" },
  ad = { doc = "ch9", key = "adas" }, labm = { doc = "ch9", key = "labor" }, gmk = { doc = "ch12", key = "goodsmoney" }, phil = { doc = "ch9", key = "phillips" },
}

-- topic score: cue words + variable mentions + equations that fit a template -------------------------------------
function RT.score(allToks, txt, dom)
  local sc = 0
  for _, cue in ipairs(RT.CUE[dom] or {}) do
    if txt:find(cue, 1, true) then sc = sc + 3 end
  end
  local seen = {}
  for _, m in ipairs(PX.mentions(allToks, dom)) do
    if not seen[m.var] then seen[m.var] = true; sc = sc + ((m.how == "phrase") and 2 or 1.2) end
  end
  -- PPP wording belongs to the exchange-rate topic, not to money demand or the Phillips curve
  local pppW = txt:find("ppp", 1, true) or txt:find("purchasing power", 1, true) or txt:find("foreign inflation", 1, true) or txt:find("inflation abroad", 1, true)
  if pppW and (dom == "mdem" or dom == "phil") then sc = sc - 6 end
  if pppW and dom == "ppp" then sc = sc + 4 end
  -- the goods + money market needs goods-market content (C, I, NX, G), not just Y, i and P
  if dom == "gmk" then
    local goods = txt:find("consumption", 1, true) or txt:find("investment", 1, true) or txt:find("net export", 1, true) or txt:find("goods market", 1, true)
      or txt:find("government", 1, true) or txt:find("%f[%w]cd%s*=") or txt:find("%f[%w]c%s*=") or txt:find("%f[%w]id%s*=") or txt:find("%f[%w]nx%s*=") or txt:find("%f[%w]g%s*=")
    if not goods then sc = sc - 8 end
  end
  return sc, seen
end

-- parse detail pieces that need the raw token list --------------------------------------------------------------------
function RT.extras(F, toks, txt)
  -- PS5 price-adjustment speed  P(t+1) = P(t) + 0.02 (Y(t) - Ybar)
  for i = 1, #toks - 3 do
    local t = toks[i]
    if t.k == "w" and t.t == "pn" and toks[i + 1].t == "=" then
      -- handled by template below
    end
  end
  local lam
  for i = 1, #toks - 4 do
    if toks[i].k == "num" and toks[i + 1].k == "op" and toks[i + 1].t == "(" then
      local w1 = toks[i + 2]
      local w2 = toks[i + 3]
      if w1 and w1.k == "w" and (w1.t == "y" or w1.t == "yt") and w2 and w2.t == "-" then lam = toks[i].v end
    end
  end
  if PX.hasAny(txt, { "pn =", "pt+1", "p t+1", "p(t+1)" }) or txt:find(" pn ", 1, true) then
    if lam then F.lam = lam end
  end
  -- period counters
  if txt:find("short%W+and%W+long") or txt:find("short%W+run%W+and%W+long") or txt:find("short%W+term%W+and%W+long") or PX.hasAny(txt, { "both runs", "both the short" }) then
    F.wantSR, F.wantLR = true, true
  end
  local nper
  if PX.hasAny(txt, { "second period" }) then nper = 2 end
  if PX.hasAny(txt, { "third period" }) then nper = 3 end
  if PX.hasAny(txt, { "first period", "period in which" }) and not nper then nper = 1 end
  if nper then F.nper = nper end
  do
    local NUMV = { one = 1, two = 2, three = 3, four = 4, five = 5, six = 6, seven = 7, eight = 8, nine = 9, ten = 10, eleven = 11, twelve = 12 }
    local np = txt:match("(%d+)%s+periods")
    if not np then local w = txt:match("(%a+)%s+periods"); np = w and NUMV[w] end
    if np then F.nperCount = tonumber(np) end
  end
  if F.lam and not F.nper then
    F.nper = 2
    if F.nperCount then F.nper = math.max(1, math.min(12, F.nperCount - 1)) end
  end
  -- band edges "between 140 and 160", "band of 140 and 160", "24-26"
  for i = 1, #toks - 2 do
    local t = toks[i]
    if t.k == "w" and (t.t == "between" or t.t == "band") then
      local j = i + 1
      if toks[j] and toks[j].k == "w" and toks[j].t == "of" then j = j + 1 end
      local a, b = toks[j], toks[j + 2]
      if a and b and a.k == "num" and b.k == "num" and toks[j + 1] and (toks[j + 1].t == "and" or toks[j + 1].t == "-" or toks[j + 1].t == "to") then
        F.eL, F.eU = math.min(a.v, b.v), math.max(a.v, b.v)
      end
    end
  end
  -- "pegs the Peso to 25 Pesos per Dollar", "keeps the rate at 25": the number after the peg word is the pegged rate
  if F.dom == "fxm" and F.A.ep == nil then
    for i = 1, #toks do
      local t = toks[i]
      if t.k == "w" and (t.t:sub(1, 3) == "peg" or t.t == "fix" or t.t == "fixes" or t.t == "fixed" or t.t == "keep" or t.t == "keeps" or t.t == "maintain" or t.t == "maintains" or t.t == "hold" or t.t == "holds") then
        for q = i + 1, math.min(#toks, i + 8) do
          local x = toks[q]
          if x.k == "num" and not x.pct then
            local prev = toks[q - 1]
            if prev and prev.k == "w" and (prev.t == "to" or prev.t == "at" or prev.t == "rate" or prev.t == "of" or prev.t == "peso" or prev.t == "pesos" or true) then
              F.A.ep = x.v; F.used.ep = true
              local key = U.num(x.v) .. " (not tied to a variable)"
              for k2, s2 in ipairs(F.unparsed) do if s2 == key then table.remove(F.unparsed, k2); break end end
              FR.addNote(F.assume, "the number after the peg word (" .. U.num(x.v) .. ") is the pegged exchange rate")
            end
            break
          end
        end
        if F.A.ep then break end
      end
    end
  end
  -- output above / below full employment:  "2% above full-employment output"
  for i = 1, #toks - 2 do
    local t = toks[i]
    if t.k == "num" and t.pct then
      for q = i + 1, math.min(#toks, i + 4) do
        local x = toks[q]
        if x.k == "w" and (x.t == "above" or x.t == "below" or x.t == "higher" or x.t == "lower") then
          local rest = PX.lowerText({ unpack(toks, q + 1, math.min(#toks, q + 6)) })
          if rest:find("full") or rest:find("potential") then
            local sgn1 = (x.t == "above" or x.t == "higher") and 1 or -1
            if ENG.dom[F.dom].by.gapY then F.A.gapY = sgn1 * t.v / 100; F.used.gapY = true end
          end
          break
        end
        if x.k == "num" then break end
      end
    end
  end
end

-- style from the wording -------------------------------------------------------------------------------------------------
function RT.style(txt)
  if PX.hasAny(txt, { "just the answer", "only the answer", "answer only", "final answer", "no work", "no steps", "quick answer", "just give", "just tell" }) then return "brief" end
  if PX.hasAny(txt, { "step by step", "step-by-step", "show the work", "show work", "show your work", "walk me through", "explain", "derive", "show the steps", "in detail" }) then return "full" end
  return "normal"
end

-- build, solve and judge one candidate domain for a text block ------------------------------------------------------------
function RT.solveFrame(G, label)
    local dom = G.dom
    local S = SV.newS()
    S.label = label
    S.F = G
    for _,values in ipairs({G.A,G.B}) do
      for k,v in pairs(values) do
        local vi=ENG.dom[dom].by[k]
        if vi and not ENG.okKind(vi.kind,v) then
          S.need="Correct "..k..": "..U.num(v).." is outside the economic domain ("..vi.kind..")."
          return S
        end
      end
    end
    if #G.eqsOther>0 then S.notes[#S.notes+1]="Some supplied equations are unsupported; see Details." end
    local ok, res
    local run = function()
      if dom == "ad" then return SV.ad(G, S)
      elseif dom == "gmk" then return SV.gmk(G, S)
      elseif dom == "fxm" then return SV.fxm(G, S)
      else return SV.sheet(G, S) end
    end
    ok, res = pcall(run)
    if not ok then S.err = tostring(res); res = false end
    S.solved = res and true or false
    return S
  end

function RT.attempt(dom, blocks, partIdx)
  local F = FR.new(dom)
  local shared = TX.sentences(TX.foldSyms(blocks.shared))
  FR.extract(F, shared)
  local txtAll = PX.lowerText(blocks.all)
  RT.extras(F, TX.foldSyms(blocks.shared), PX.lowerText(blocks.shared))
  local Fs = F
  local results = {}
  local parts = blocks.parts
  -- several variables each given twice ("e 1.5 P 110 Pf 110 ... e 1.3 P 160 Pf 130"): a before/after pair, not separate cases
  if #parts == 0 and Fs.alts then
    local nv, all2 = 0, true
    for _, list in pairs(Fs.alts) do nv = nv + 1; if #list ~= 2 then all2 = false end end
    if nv >= 2 and all2 then
      local G = FR.copy(Fs)
      local names = {}
      for k, list in pairs(Fs.alts) do G.A[k] = list[1]; G.B[k] = list[2]; names[#names + 1] = k end
      G.alts = nil
      table.sort(names)
      G.assume = G.assume or {}
      for i = #G.assume, 1, -1 do
        local a = G.assume[i]
        if type(a) == "string" and a:find("separate cases", 1, true) then table.remove(G.assume, i) end
      end
      FR.addNote(G.assume, "each of " .. table.concat(names, ", ") .. " is given twice, so I read the first values as before and the second as after")
      Fs.alts = nil
      local S1 = RT.solveFrame(G, nil)
      return { S1 }, Fs
    end
  end
  if #parts == 0 and Fs.alts and next(Fs.alts) then
    local var, list
    for k, v in pairs(Fs.alts) do var, list = k, v; break end
    for _, val in ipairs(list) do
      local G = FR.copy(Fs)
      G.alts = nil
      G.A[var] = val
      G.B[var] = nil
      results[#results + 1] = RT.solveFrame(G, "(" .. var .. " = " .. U.num(val) .. ")")
    end
  elseif #parts == 0 then
    local S = RT.solveFrame(Fs, nil)
    results[1] = S
  else
    local prev
    for pi, p in ipairs(parts) do
      local G = FR.copy(Fs)
      -- a part inherits the shared givens; it is independent of earlier parts unless it says "then/further"
      local sens = TX.sentences(TX.foldSyms(p.toks))
      local ptxt = PX.lowerText(p.toks)
      if prev and PX.hasAny(ptxt, { "then", "further", "in addition", "additionally", "after that", "keeping", "still" }) and PX.hasAny(ptxt, { "also", "then", "further", "additionally", "keeping" }) then
        for k, v in pairs(prev.F.B) do if G.B[k] == nil then G.B[k] = v end end
        G.A = merge(G.A, {})
      end
      G.T, G.Tset = {}, {}
      for _, t in ipairs(Fs.T) do FR.addT(G, t) end
      if #parts > 0 then G.T, G.Tset = {}, {} end
      G.wantSR, G.wantLR = false, false
      G.srFlag, G.lrFlag = false, false
      FR.extract(G, sens, { scen = false })
      RT.extras(G, TX.foldSyms(p.toks), ptxt)
      -- values given in an earlier part carry into later parts unless this part restates them
      -- (PS5 Q5(b): "the price level doubles" keeps Y and i from part (a))
      G.partA = {}
      if prev and prev.F and prev.F.partA then
        local carried = {}
        for k, v in pairs(prev.F.partA) do
          if G.A[k] == nil and G.B[k] == nil and not (G.chg and G.chg[k]) then G.A[k] = v; carried[#carried + 1] = k end
        end
        if #carried > 0 then table.sort(carried); FR.addNote(G.assume, "kept from the previous part: " .. table.concat(carried, ", ")) end
      end
      for k, v in pairs(G.A) do if Fs.A[k] == nil then G.partA[k] = v end end
      G.text = Fs.text .. G.text
      local S = RT.solveFrame(G, "(" .. p.label .. ")")
      results[#results + 1] = S
      prev = S
    end
  end
  return results, Fs
end

-- fit of a candidate: how many answers, how much of the text was used ----------------------------------------------------
function RT.fit(results, F)
  local ans, need, unp = 0, 0, 0
  for _, S in ipairs(results) do
    ans = ans + #S.ans
    if S.need then need = need + 1 end
    if S.err then need = need + 2 end
    unp = unp + #S.F.unparsed
  end
  local used = F.boundNum + (F.nEq or 0) * 2
  local tbonus, auto = 0, 0
  for _, S in ipairs(results) do
    if #S.F.T > 0 and #S.ans > 0 and not S.need then tbonus = tbonus + 6 end
    if S.autoTarget and #S.ans > 0 then auto = auto + 5 end
  end
  -- reading one variable as several separate cases is a weak interpretation
  local altPen = 0
  if F.alts then for _ in pairs(F.alts) do altPen = altPen + 4 end end
  return ans * 4 + used + tbonus - auto - unp * 1.5 - need * 2 - altPen
end

-- main entry ----------------------------------------------------------------------------------------------------------------------
function ASK.answer(text, forced, responseStyle)
  ASK.trace = nil
  local R = newR()
  local openers = {}
  local blocks = TX.blocks(text)
  local style = responseStyle or RT.style(PX.lowerText(blocks.all))
  local folded = TX.foldSyms(blocks.all)
  local txt = PX.lowerText(folded)
  if #folded == 0 then R.w("Type a question or some numbers."); return R, openers end
  -- meaning route: directions, claims, definitions (no equations, at most one number)
  local mPartial
  if MEAN and #blocks.parts == 0 and (not forced or not txt:find("#", 1, true)) then
    local okm, r1, r2 = pcall(MEAN.try, text, folded, blocks, style)
    if okm and r1 then ASK.trace = MEAN.trace; return r1, r2 end
    if okm then mPartial = r2 end
    if not okm then mPartial = { why = "error", err = tostring(r1) } end
  end
  -- concept route first when it is clearly a qualitative / true-false question
  local conceptHit
  if CONCEPT then conceptHit = CONCEPT.try(txt, folded, blocks) end
  -- real exchange rate from two countries' prices and a quoted rate
  if not forced then
    local S = SV.newS()
    local okc, hit = pcall(SV.countryRER, TX.clean(text), S)
    if okc and hit then
      RT.render(R, { S }, "ppp", { "ppp" }, style, nil, blocks, openers)
      return R, openers
    end
    local S2 = SV.newS()
    local oki, hit2 = pcall(SV.countryInfl, TX.clean(text), S2)
    if oki and hit2 then
      RT.render(R, { S2 }, "ppp", { "ppp" }, style, nil, blocks, openers)
      return R, openers
    end
  end
  -- arbitrage between two named markets (Ch 11 ex. 4)
  if not forced and PX.hasAny(txt, { "arbitrage" }) then
    local S = SV.newS()
    if SV.arbitrage(TX.clean(text), S) then
      RT.render(R, { S }, "fwd", { "fwd" }, style, nil, blocks, openers)
      return R, openers
    end
  end
  -- Big Mac style tables
  if PX.hasAny(txt, { "big mac", "bigmac", "burger" }) and not forced then
    local S0 = SV.newS()
    local okb, hb = pcall(SV.bigmac2, TX.clean(text), S0)
    if okb and hb then
      RT.render(R, { S0 }, "ppp", { "ppp" }, style, nil, blocks, openers)
      return R, openers
    end
    local S = SV.newS()
    if SV.bigmac(folded, S) then
      RT.render(R, { S }, "ppp", { "ppp" }, style, nil, blocks, openers)
      return R, openers
    end
  end
  -- topics from the previous exam unit are not part of this study set
  if not forced and PX.hasAny(txt, { "solow", "steady state", "golden rule", "capital per worker", "saving rate", "savings rate", "capital accumulation", "capital stock", "k star", "depreciation rate", "cobb douglas", "consumption smoothing", "permanent income", "life cycle" }) and not (conceptHit and conceptHit.score >= 6) then
    R.card("OUTSIDE THIS UNIT")
    R.w("Could not answer: growth, Solow, saving and consumption-smoothing questions belong to the previous exam unit. This tool covers Chapters 9-12, PS5 and PS6 (business cycles, AD/SRAS, money, FX, PPP, goods + money markets).")
    return R, openers
  end
  -- candidate domains
  local cands = {}
  local list = forced and { forced } or ENG.order
  for _, dom in ipairs(list) do
    local sc, seen = RT.score(folded, txt, dom)
    cands[#cands + 1] = { dom = dom, score = sc, seen = seen }
  end
  table.sort(cands, function(a, b) return a.score > b.score end)
  local best, bestFit, tried = nil, -1e9, {}
  local nTry = 0
  for _, c in ipairs(cands) do
    if (c.score >= 2.4 or forced) and nTry < 4 then
      nTry = nTry + 1
      local ok, results, F = pcall(RT.attempt, c.dom, blocks)
      if ok then
        local fit = RT.fit(results, F) + c.score * 0.3
        tried[#tried + 1] = { dom = c.dom, fit = fit, score = c.score }
        if fit > bestFit then best, bestFit = { dom = c.dom, results = results, F = F, fit = fit }, fit end
      else
        tried[#tried + 1] = { dom = c.dom, fit = -99, err = tostring(results) }
      end
    end
  end
  local answered = best and (function() for _, S in ipairs(best.results) do if #S.ans > 0 then return true end end return false end)()
  local numericWins = answered or (best and best.F.boundNum >= 2 and #best.F.T > 0)
  if conceptHit and (not numericWins or conceptHit.strong) then
    CONCEPT.render(R, conceptHit, openers, style)
    return R, openers
  end
  if best and (answered or best.F.nnum > 0 or #best.F.T > 0) then
    ASK.trace = { kind = "num", dom = best.dom, F = best.F, results = best.results }
    RT.render(R, best.results, best.dom, tried, style, best.F, blocks, openers)
    return R, openers
  end
  if mPartial and mPartial.why == "no relation" then
    R.card("NOT LINKED IN THIS UNIT")
    R.w("I read the cause" .. (mPartial.cause and (" (" .. (mPartial.cause.e and mPartial.cause.e.name or "") .. ")") or "") .. (mPartial.tname and (" and the effect on " .. mPartial.tname) or "") .. ", but the course notes give no rule linking them. Try naming a different effect (money supply, money demand, output, price level, inflation, net exports, the currency), or use a Solver sheet for numbers.")
    return R, openers
  elseif mPartial and mPartial.why == "no direction" then
    R.card("ONE THING TO CHECK")
    R.w("I found the topic but not a direction. Does it rise or fall? (for example: 'what happens to money supply if the reserve ratio rises')")
    return R, openers
  end
  RT.related(R, cands, txt, openers)
  return R, openers
end

-- nothing could be solved: say so and point at related notes ---------------------------------------------------------------------
function RT.related(R, cands, txt, openers)
  R.card("NO ANSWER YET")
  R.w("I could not turn that into a problem I can solve from this unit (Ch 9-12, PS5, PS6).")
  local shown = 0
  if cands[1] and cands[1].score > 0 then
    R.p("Related notes only (not an answer):")
    for _, c in ipairs(cands) do
      if c.score > 0 and shown < 3 then
        shown = shown + 1
        local dm = RT.DOCMAP[c.dom]
        R.b(ENG.dom[c.dom].title)
        if dm then openers[#openers + 1] = { doc = dm.doc, key = dm.key } end
        openers[#openers + 1] = { tool = { sheet = c.dom } }
      end
    end
    if shown > 0 then R.k("Open the notes or the sheet for these topics with the number keys below.") end
  end
  R.p("Try: say what you know with numbers, then what you want, e.g.  money base 5 cu .12 res .14 find M   or paste the equations (Qd = 75 - 10e ...).")
end

-- true / false verdict for numeric statements (PPP) ---------------------------------------------------------------------
function RT.verdict(S, results, tfFlag)
  local G = S and S.F
  if not G or not G.text then return nil end
  local txt = G.text
  local tf = PX.hasAny(txt, { "true false", "true or false", "true , false", "uncertain" })
  if not tf then return nil end
  local res = S.resB
  if not res or G.dom ~= "ppp" then return nil end
  if PX.hasAny(txt, { "real appreciation" }) and res.known.RER and S.resA and S.resA.known.RER then
    local up = res.known.RER > S.resA.known.RER + 1e-9
    return (up and "TRUE" or "FALSE") .. ": RER goes from " .. U.num(S.resA.known.RER) .. " to " .. U.num(res.known.RER) .. " (" .. (up and "a real appreciation" or "not a real appreciation") .. ")."
  end
  if PX.hasAny(txt, { "real depreciation" }) and res.known.RER and S.resA and S.resA.known.RER then
    local dn = res.known.RER < S.resA.known.RER - 1e-9
    return (dn and "TRUE" or "FALSE") .. ": RER goes from " .. U.num(S.resA.known.RER) .. " to " .. U.num(res.known.RER) .. "."
  end
  if res.known.ge ~= nil and #G.unNums > 0 then
    local claim = G.unNums[#G.unNums]
    local c = claim.v
    local actual = math.abs(res.known.ge) * 100
    local ok = math.abs(actual - c) < 0.5
    return (ok and "TRUE" or "FALSE") .. ": PPP implies a change of " .. U.num(actual) .. "% (the inflation DIFFERENCE), the statement says " .. U.num(c) .. "%."
  end
  return nil
end

-- render -------------------------------------------------------------------------------------------------------------------------------------
function RT.render(R, results, dom, tried, style, F, blocks, openers)
  local D = ENG.dom[dom]
  if not F then F = FR.new(dom) end
  local multi = #results > 1
  local anyAns = false
  local det = {}
  for si, S in ipairs(results) do
    if multi then R.card(S.label .. "  " .. D.title) elseif si == 1 then R.card(D.title:upper()) end
    if #S.ans > 0 then
      anyAns = true
      local vd = RT.verdict(S, results, tried and tried.tf)
      if vd then R.a(vd) end
      for _, a in ipairs(S.ans) do R.a(a) end
      if style ~= "brief" then
        for _, w in ipairs(S.work) do
          if w.k == "f" then R.f(w.s) elseif w.k == "b" then R.b(w.s) else R.p(w.s) end
        end
      end
      if #S.assume > 0 and style ~= "brief" then R.p("Assumed: " .. table.concat(S.assume, "; ")) end
      for _, w in ipairs(S.warn) do R.w(w) end
      if style == "full" then for _, n in ipairs(S.notes) do R.k(n) end end
    end
    if S.need then
      if #S.ans > 0 then R.w("Not found: " .. S.need) else
        R.card("ONE THING IS MISSING")
        R.p(S.need)
      end
    end
    if S.err then R.w("Internal problem on this part: " .. S.err) end
    local G = S.F or F
    if #G.conflicts > 0 then for _, c in ipairs(G.conflicts) do R.w(c) end end
    if #G.unparsed > 0 then R.w("Not used: " .. table.concat(G.unparsed, "; ")) end
    -- details
    det[#det + 1] = { S = S, G = G }
  end
  -- details block (hidden until D is pressed)
  local function addDet(k, s) R.items[#R.items + 1] = { k = k, s = s, det = true } end
  addDet("card", "HOW I READ THIS")
  for _, d in ipairs(det) do
    local G = d.G
    local pre = d.S.label and (d.S.label .. " ") or ""
    local g = {}
    for _, v in ipairs(D.vars) do
      if G.A[v.name] ~= nil then g[#g + 1] = v.name .. "=" .. SV.fv(D, v.name, G.A[v.name]) end
    end
    addDet("p", pre .. "Given: " .. ((#g > 0) and table.concat(g, ", ") or "(none by name)"))
    local b = {}
    for _, v in ipairs(D.vars) do if G.B[v.name] ~= nil then b[#b + 1] = v.name .. "=" .. SV.fv(D, v.name, G.B[v.name]) end end
    if #b > 0 then addDet("p", pre .. "Changed to: " .. table.concat(b, ", ")) end
    if #G.T > 0 then addDet("p", pre .. "Asked for: " .. table.concat(G.T, ", ")) elseif d.S.autoTarget then addDet("p", pre .. "No target named, so I showed the main results.") end
    if #G.eqsOther > 0 then addDet("p", pre .. #G.eqsOther .. " equation(s) in the text did not match this topic's templates and were not used.") end
    if #d.S.assume > 0 then addDet("p", pre .. "Assumed: " .. table.concat(d.S.assume, "; ")) end
    for _, a in ipairs(G.assume) do addDet("p", pre .. "Note: " .. a) end
    if G.srFlag or G.lrFlag then addDet("p", pre .. "Horizon words seen: " .. (G.srFlag and "short run " or "") .. (G.lrFlag and "long run" or "")) end
  end
  if tried and #tried > 1 then
    local o = {}
    for _, t in ipairs(tried) do o[#o + 1] = ENG.dom[t.dom].title .. " (" .. U.num(t.fit) .. ")" end
    addDet("p", "Topics considered: " .. table.concat(o, "; "))
  end
  addDet("p", "Source: " .. (SV.SRC[dom] or ""))
  -- openers: sheet prefilled, notes
  local S1 = results[1]
  local G1 = S1 and S1.F
  if G1 then
    local op = { tool = { sheet = dom }, given = G1.A, given2 = G1.B, tg = G1.T }
    openers[#openers + 1] = op
  end
  local dm = RT.DOCMAP[dom]
  if dm then openers[#openers + 1] = { doc = dm.doc, key = dm.key } end
  if anyAns and #R.items > 0 then
    R.items[#R.items + 1] = { k = "note", s = "D = how I read it (givens, targets, source)" }
  end
end
----------------------------------------------------------------------
-- 6h. ASK, STAGE 8: MEANING.  Questions about direction, claims, definitions and horizons.
--     Reads the shared vocabulary (e56), attaches each direction word to ITS OWN cause, keeps negation scope,
--     evaluates every cause separately against one table of signed relations, then combines them.
--     No numbers are solved here: a question with equations or several values goes to the numeric solvers.
----------------------------------------------------------------------
-- expose a lookup of the course rule behind a relation -------------------------------------------------------------------------
local ckBy
local function ckRule(title)
  if not CONCEPT or not title then return nil end
  if not ckBy then
    ckBy = {}
    for _, r in ipairs(CONCEPT.list) do ckBy[r.t] = r end
  end
  return ckBy[title]
end
MEAN.ckRule = ckRule

-- direction vocabulary ---------------------------------------------------------------------------------------------------------------
local function wset(s) local t = {} for w in s:gmatch("%S+") do t[w] = true end return t end
local UPW = wset("increase increases increased increasing rise rises rose risen rising raise raises raised raising higher grow grows grew growing growth up upward expand expands expanded boost boosts boosted jump jumps climb climbs more greater bigger larger larger strengthen strengthens strengthened appreciate appreciates appreciated appreciation positive double doubles doubled improve improves improved buy buys bought buying purchase purchases purchased purchasing accumulate accumulates")
local DNW = wset("decrease decreases decreased decreasing fall falls fell fallen falling lower lowers lowered lowering drop drops dropped decline declines declined reduce reduces reduced reducing cut cuts shrink shrinks shrank down dn downward depreciate depreciates depreciated depreciation weaken weakens weakened less smaller negative contract contracts contracted halve halves halved decrease sell sells sold selling worsen worsens worsened deteriorate deteriorates deteriorated")
local ADJW = wset("higher lower more less greater smaller bigger larger positive negative rising falling growing declining increasing decreasing stronger weaker")
local ZW = wset("unchanged constant fixed same steady")
local UNKW = wset("change changes changed changing shift shifts shifted move moves moved vary varies")
local NEGW = wset("not no never without neither nor cannot cant wont isnt doesnt dont arent didnt")
local FILL = wset("a an the in of to for by its their our is are was were be been being has have had do does did will would should may might can could also then still keep keeps kept continue continues continued")
local DELIM = wset("and but while whereas although though however yet since because ; , .")
local CONDW = wset("if when whenever suppose supposing assuming given after following")
MEAN.UPW, MEAN.DNW = UPW, DNW
-- transitive verbs take the concept AFTER them ("more money RAISES output"), not the one before
MEAN.TRANS = wset("raise raises raised lower lowers lowered reduce reduces reduced boost boosts boosted improve improves improved worsen worsens worsened cut cuts hurt hurts strengthen strengthens strengthened weaken weakens weakened cause causes caused lead leads")

local function words(toks)
  local w = {}
  for _, t in ipairs(toks) do
    if t.k == "w" then w[#w + 1] = t.t
    elseif t.k == "num" then w[#w + 1] = "#"
    elseif t.k == "op" then
      if t.t == "," or t.t == ";" or t.t == "." then w[#w + 1] = ","       -- clause break
      elseif t.t == "?" then w[#w + 1] = "?"
      elseif t.t == "-" or t.t == "'" or t.t == '"' or t.t == "(" or t.t == ")" or t.t == ":" or t.t == "\n" or t.t == "%" then w[#w + 1] = "~"
      else w[#w + 1] = "~" end
    end
  end
  return w
end

-- intent ---------------------------------------------------------------------------------------------------------------------------------
local function hasp(txt, p) return txt:find(" " .. p .. " ", 1, true) ~= nil end
function MEAN.intent(txt, nEvents, nNums, nEq)
  local r = { kind = "predict", tf = false, why = false, compare = false }
  r.tf = hasp(txt, "true or false") or hasp(txt, "true false") or hasp(txt, "true") and hasp(txt, "false") or hasp(txt, "t f") or hasp(txt, "right or wrong") or hasp(txt, "is it true") or hasp(txt, "true or untrue") or hasp(txt, "correct or incorrect")
  r.why = hasp(txt, "why") or hasp(txt, "how come") or hasp(txt, "explain why") or hasp(txt, "reason")
  r.compare = hasp(txt, "compare") or hasp(txt, "vs") or hasp(txt, "versus") or hasp(txt, "difference between") or hasp(txt, "differences between") or hasp(txt, "contrast")
  local defp = hasp(txt, "define") or hasp(txt, "definition of") or hasp(txt, "meaning of") or hasp(txt, "what does") and hasp(txt, "mean") or hasp(txt, "what is") or hasp(txt, "what s") or hasp(txt, "what are") or hasp(txt, "describe") or hasp(txt, "tell me about") or hasp(txt, "explain what")
  local cond = hasp(txt, "if") or hasp(txt, "when") or hasp(txt, "suppose") or hasp(txt, "given") or hasp(txt, "assuming") or hasp(txt, "whenever") or hasp(txt, "after")
  if r.tf then r.kind = "evaluate"
  elseif r.compare then r.kind = "compare"
  elseif r.why then r.kind = "explain"
  elseif nEvents == 0 and defp and nNums == 0 and nEq == 0 and not cond then r.kind = "define" end
  return r
end

-- directions: attach each direction word to its own concept ---------------------------------------------------------------------------------
-- elements: { t = "m"|"d"|"z"|"u"|"n"|"x", ... } in text order
function MEAN.elements(w, ments)
  local at = {}
  for _, m in ipairs(ments) do at[m.a] = m end
  local els, i = {}, 1
  while i <= #w do
    local m = at[i]
    local x = w[i]
    if m then
      els[#els + 1] = { t = "m", m = m, wa = m.a, wb = m.b }
      i = m.b + 1
    else
      local e
      if x == "positive" or x == "negative" then
        -- only a direction when it describes a shock / change; otherwise leave to the pairing step
        e = { t = "d", dir = (x == "positive") and 1 or -1, adj = true, w = x }
      elseif UPW[x] then e = { t = "d", dir = 1, adj = ADJW[x] or false, w = x }
      elseif DNW[x] then e = { t = "d", dir = -1, adj = ADJW[x] or false, w = x }
      elseif UNKW[x] then e = { t = "u", w = x }
      elseif ZW[x] then e = { t = "z", w = x }
      elseif NEGW[x] then e = { t = "n", w = x }
      elseif DELIM[x] or x == "?" then e = { t = "x", w = x }
      elseif CONDW[x] then e = { t = "c", w = x }
      elseif FILL[x] then e = { t = "f", w = x }
      else e = { t = "o", w = x } end
      e.wa, e.wb = i, i
      -- appreciation / depreciation name their own concept
      if (x == "appreciation" or x == "depreciation" or x == "appreciates" or x == "depreciates" or x == "appreciate" or x == "depreciate" or x == "appreciated" or x == "depreciated") then
        local fx = VOC.by.fxv
        els[#els + 1] = { t = "m", m = { a = i, b = i, id = "fxv", e = fx }, wa = i, wb = i, synth = true }
        e.synth = true
      end
      els[#els + 1] = e
      i = i + 1
    end
  end
  return els
end

local function isFillerEl(e) return e.t == "f" or e.t == "n" and false end

-- pair direction elements with concept elements; returns events sorted by text position
function MEAN.pair(els)
  local cands = {}
  local n = #els
  for p, e in ipairs(els) do
    if e.t == "d" or e.t == "z" or e.t == "u" then
      -- mention AFTER (adjective / transitive verb / noun "a rise in X")
      local g, q = 0, p + 1
      while q <= n and els[q].t == "f" do q = q + 1; g = g + 1 end
      if q <= n and els[q].t == "m" and not els[q].synth then
        cands[#cands + 1] = { d = p, m = q, sc = 3 - 0.5 * g + ((e.adj and e.t == "d") and 1.5 or 0) + ((e.t == "d" and MEAN.TRANS[e.w or ""]) and 2 or 0), side = "pre" }
      end
      -- mention BEFORE (X rises / X does not increase / holding X constant)
      g, q = 0, p - 1
      while q >= 1 and (els[q].t == "f" or els[q].t == "n") do q = q - 1; g = g + 1 end
      if q >= 1 and els[q].t == "m" then
        local sc = 3 - 0.5 * g + ((e.adj and e.t == "d") and -1 or 1)
        if els[q].synth and els[q].wa == e.wa then sc = 9 end
        cands[#cands + 1] = { d = p, m = q, sc = sc, side = "post" }
      end
    end
  end
  table.sort(cands, function(a, b) if a.sc ~= b.sc then return a.sc > b.sc end return a.d < b.d end)
  local usedD, usedM, pairs_ = {}, {}, {}
  for _, c in ipairs(cands) do
    if not usedD[c.d] and not usedM[c.m] then
      -- no clause break between them
      local lo, hi = math.min(c.d, c.m), math.max(c.d, c.m)
      local brk = false
      for q = lo + 1, hi - 1 do if els[q].t == "x" or els[q].t == "c" then brk = true end end
      if not brk then
        usedD[c.d], usedM[c.m] = true, true
        pairs_[#pairs_ + 1] = c
      end
    end
  end
  local events = {}
  for _, c in ipairs(pairs_) do
    local d, m = els[c.d], els[c.m]
    -- negation: "not", "no", "never", "without" shortly before the direction word (same clause)
    local neg = false
    local lo = math.max(1, c.d - 4)
    for q = c.d - 1, lo, -1 do
      local x = els[q]
      if x.t == "x" or x.t == "c" then break end
      if x.t == "n" then neg = true; break end
      if x.t == "m" and q ~= c.m and x.m then if q < c.d then break end end
    end
    -- "fails to rise" / "unable to increase" / "stops rising"
    for q = c.d - 1, math.max(1, c.d - 3), -1 do
      local x = els[q]
      if x.t == "o" and (x.w == "fails" or x.w == "fail" or x.w == "failed" or x.w == "unable" or x.w == "stops" or x.w == "stopped") then neg = true end
    end
    local dir = (d.t == "d") and d.dir or (d.t == "z" and 0 or nil)
    events[#events + 1] = { id = m.m.id, e = m.m.e, dir = dir, neg = neg, unknown = (d.t == "u"), pos = m.wa, dw = d.w, mel = c.m, del = c.d, synth = m.synth }
  end
  local ev = {}
  local mentioned = {}
  for _, x in ipairs(events) do mentioned[x.mel] = true end
  table.sort(events, function(a, b) return a.pos < b.pos end)
  local bare = {}
  for p, e in ipairs(els) do
    if e.t == "m" and not mentioned[p] and not e.synth then bare[#bare + 1] = { id = e.m.id, e = e.m.e, pos = e.wa, el = p } end
  end
  return events, bare
end

-- effect of one cause on one target: path search (at most 3 steps), signs by horizon ---------------------------------------------------------
local function relSign(r, k)
  if r.h then return r.h[k] or 0 end
  return r.s or 0
end
function MEAN.path(cause, target)
  if cause == target then return nil end
  local direct = MEAN.REL[cause] and MEAN.REL[cause][target]
  if direct then return { direct } end
  local best

  for _, ids in ipairs(MEAN.CHAINS) do
    if ids[1] == cause and ids[#ids] == target then
      local path = {}
      for i = 1, #ids-1 do path[#path+1] = MEAN.REL[ids[i]][ids[i+1]] end
      best = path; break
    end
  end
  return best
end

function MEAN.signs(path)
  local s = { sr = 1, lr = 1 }
  local hz = false
  for _, r in ipairs(path) do
    if r.h then hz = true end
    s.sr = s.sr * relSign(r, "sr")
    s.lr = s.lr * relSign(r, "lr")
  end
  return s, hz
end

-- sets of possible signs (a set is { [-1]=bool, [0]=bool, [1]=bool })
local function setOf(dir, neg)
  if dir == nil then return nil end
  if dir == 0 then return neg and { [-1] = true, [1] = true } or { [0] = true } end
  if neg then return { [0] = true, [-dir] = true } end
  return { [dir] = true }
end
local function scale(set, s)
  local r = {}
  for k in pairs(set) do r[k * s] = true end
  return r
end
local function combine(sets)
  local pos, neg, zero = false, false, true
  local allZero = true
  for _, st in ipairs(sets) do
    if st[1] then pos = true end
    if st[-1] then neg = true end
    if not st[0] then zero = false end
  end
  local out = {}
  if pos then out[1] = true end
  if neg then out[-1] = true end
  if zero then out[0] = true end
  -- every contribution forced non-zero and both signs possible: opposing forces, size unknown
  local forcedPos, forcedNeg = false, false
  for _, st in ipairs(sets) do
    if st[1] and not st[0] and not st[-1] then forcedPos = true end
    if st[-1] and not st[0] and not st[1] then forcedNeg = true end
  end
  if pos and neg then out[0] = true end
  return out, (forcedPos and forcedNeg)
end
MEAN.combine = combine

local function verdictOf(set)
  local p, z, n = set[1], set[0], set[-1]
  if p and n then return "indeterminate" end
  if p and z then return "nofall" end
  if n and z then return "norise" end
  if p then return "up" end
  if n then return "down" end
  if z then return "none" end
  return "indeterminate"
end

local function nameOf(e) return e and e.name or "?" end
local function adjFor(id, dir)
  if id == "fxv" then return dir > 0 and "stronger" or "weaker" end
  return dir > 0 and "higher" or "lower"
end
local function verbOf(dir) return dir > 0 and "RISES" or "FALLS" end
local function cap(s) return s:sub(1, 1):upper() .. s:sub(2) end
local function cause_phrase(ev)
  local e = ev.e
  if ev.id == "fxp" then return (ev.dir or 0) >= 0 and "central bank purchases of foreign currency rise" or "central bank sales of foreign currency rise" end
  if ev.id == "ad" or ev.id == "yb" then
    local nm = (ev.id == "ad") and "aggregate demand" or "full-employment output (Ybar)"
    if ev.neg then return "no rise in " .. nm .. ((ev.dir or 1) < 0 and " (it does not fall)" or "") end
    return nm .. " " .. (ev.dir > 0 and "rises" or "falls")
  end
  local nm = e.name
  if ev.unknown then return nm .. " changes (direction not stated)" end
  if ev.neg then
    if ev.dir == 0 then return nm .. " is not held fixed" end
    return nm .. " does not " .. (ev.dir > 0 and "increase" or "decrease")
  end
  if ev.dir == 0 then return nm .. " is unchanged" end
  return "a " .. adjFor(ev.id, ev.dir) .. " " .. nm
end

local HZ = { sr = "short run", lr = "long run" }

-- rendering of the pieces -----------------------------------------------------------------------------------------------------------------------
local function outcomeText(set, name)
  local v = verdictOf(set)
  if v == "up" then return name .. " RISES" end
  if v == "down" then return name .. " FALLS" end
  if v == "none" then return name .. " does not change" end
  if v == "nofall" then return name .. " does not fall: it stays the same or rises" end
  if v == "norise" then return name .. " does not rise: it stays the same or falls" end
  return name .. ": the net effect is INDETERMINATE"
end

-- a structured record of what was understood (kept as the "previous problem" for follow-ups)
function MEAN.mkTrace(it, causes, tlist, wantSR, wantLR)
  local T = { kind = "qual", intent = it.kind, tf = it.tf, why = it.why, causes = {}, targets = {}, sr = wantSR and true or false, lr = wantLR and true or false }
  for _, c in ipairs(causes) do T.causes[#T.causes + 1] = { id = c.id, dir = c.dir, neg = c.neg, unknown = c.unknown } end
  for _, t in ipairs(tlist) do
    T.targets[#T.targets + 1] = { id = t.claim and t.claim.id or t.id, claim = t.claim and { dir = t.claim.dir, neg = t.claim.neg } or nil }
  end
  return T
end

-- one English sentence for a record (used by follow-ups, so the same pipeline answers it)
function MEAN.sentence(T)
  local parts = {}
  for _, c in ipairs(T.causes) do
    local e = VOC.by[c.id]
    local nm = e and e.name or c.id
    local verb
    if c.id == "fxv" then verb = (c.dir or 1) > 0 and "appreciates" or "depreciates"
    elseif c.neg then verb = "does not " .. ((c.dir or 1) > 0 and "increase" or "decrease")
    elseif c.dir == 0 then verb = "is unchanged"
    else verb = (c.dir or 1) > 0 and "increases" or "decreases" end
    parts[#parts + 1] = "the " .. nm .. " " .. verb
  end
  local tg = {}
  for _, t in ipairs(T.targets) do
    local e = VOC.by[t.id]
    tg[#tg + 1] = e and e.name or t.id
  end
  local hz = (T.sr and T.lr) and " in the short run and the long run" or T.sr and " in the short run" or T.lr and " in the long run" or ""
  local lead
  if #tg > 0 then lead = "what happens to " .. table.concat(tg, " and ") .. " if "
  else lead = "what happens if " end
  return lead .. table.concat(parts, " and ") .. hz .. "?"
end

-- main --------------------------------------------------------------------------------------------------------------------------------------
-- returns R, openers  or nil, partial
-- "what does the central bank do to defend a peg": an action question goes to the matching notes card
local function actionConcept(txt, folded, blocks, style)
  if not CONCEPT or txt:find("what happens", 1, true) or txt:find("%d") then return nil end
  txt = txt:gsub("^%s+", "")
  local q = txt:find("^what%s+does%s") or txt:find("^what%s+should%s") or txt:find("^what%s+must%s") or txt:find("^what%s+do%s")
    or txt:find("^what%s+can%s") or txt:find("^how%s+can%s") or txt:find("^how%s+should%s")
    or txt:find("^how%s+do%s+central") or txt:find("^how%s+does%s+the%s+central%s+bank") or txt:find("^how%s+does%s+a%s+central%s+bank")
  if not q then return nil end
  local ch = CONCEPT.try(txt, folded, blocks)
  if ch and (ch.score or 0) >= 4 then
    local R, openers = newR(), {}
    CONCEPT.render(R, ch, openers, style)
    return R, openers
  end
  return nil
end

function MEAN.try(text, folded, blocks, style)
  do
    local okA, rA, oA = pcall(actionConcept, PX.lowerText(folded), folded, blocks, style)
    if okA and rA then return rA, oA end
  end
  local w = words(folded)
  local txt = " " .. table.concat(w, " ") .. " "
  txt = txt:gsub(" ~ ", " "):gsub("%s+", " ")
  local nNums, nEq = 0, 0
  for _, t in ipairs(folded) do
    if t.k == "num" then nNums = nNums + 1 elseif t.k == "op" and t.t == "=" then nEq = nEq + 1 end
  end
  local clean = {}
  for _, x in ipairs(w) do if x ~= "~" then clean[#clean + 1] = x end end
  w = clean
  local ments = VOC.find(w)
  if #ments == 0 then return nil end
  local els = MEAN.elements(w, ments)
  local events, bare = MEAN.pair(els)
  local it = MEAN.intent(txt, #events, nNums, nEq)
  if nEq > 0 or nNums >= 2 then return nil end
  local R = newR()
  local openers = {}
  local function det(k, s) R.items[#R.items + 1] = { k = k, s = s, det = true } end

  -- DEFINITIONS --------------------------------------------------------------------------------------------------------------------------
  if it.kind == "define" then
    local shown, seen = 0, {}
    for _, b in ipairs(bare) do
      local tailOk = true
      for q = b.el and els[b.el].wb + 1 or #w + 1, #w do
        local x = w[q]
        if not (FILL[x] or x == "," or x == "?" or x == "mean" or x == "means" or x == "and" or x == "exactly" or x == "again") and not (VOC.find({ x })[1]) then tailOk = false end
      end
      if not seen[b.id] and b.e.def and shown < 2 and tailOk then
        seen[b.id] = true
        shown = shown + 1
        R.card(b.e.name:upper())
        R.a(b.e.def)
        if style ~= "brief" and b.e.dom and ENG.dom[b.e.dom] then
          local vv = ENG.dom[b.e.dom].by[b.e.var]
          if vv then R.p("In the sheets: " .. b.e.var .. " = " .. (vv.desc or vv.label or vv.title or "")) end
        end
        R.k("A definition, not a calculation. Give values and say what to find (for example  mb100 cr20 rr10 find ms ) to calculate it.")
        det("card", "SOURCE")
        det("p", b.e.src or "")
        if b.e.doc then openers[#openers + 1] = { doc = b.e.doc, key = b.e.key } end
        if b.e.dom and ENG.dom[b.e.dom] then openers[#openers + 1] = { tool = { sheet = b.e.dom } } end
      end
    end
    if shown > 0 then
      det("card", "HOW I READ THIS")
      det("p", "Intent: define (no values or equation given, so no calculation is requested).")
      return R, openers
    end
    return nil
  end

  -- CONDITION / HEAD split -----------------------------------------------------------------------------------------------------------------
  local condAt
  for p, e in ipairs(els) do if e.t == "c" then condAt = p; break end end
  local condEvents, headEvents, headBare = {}, {}, {}
  local condFirst = false
  local headFrom = 1
  if condAt then
    -- a condition that opens the sentence ("if X rises, what happens to Y") ends at the comma / "then" / a question word
    local before = 0
    for q = 1, condAt - 1 do if els[q].t ~= "f" and els[q].t ~= "o" then before = before + 1 end end
    condFirst = (condAt <= 2)
  end
  local function inCond(pos)
    if not condAt then return false end
    local ca, cb = els[condAt].wa, #w
    if condFirst then
      cb = #w
      for q = condAt + 1, #els do
        local e = els[q]
        if e.t == "x" and (e.w == "," ) then cb = e.wa - 1; break end
        if e.t == "o" and (e.w == "then" or e.w == "what" or e.w == "how" or e.w == "why") then cb = e.wa - 1; break end
      end
    end
    return pos > ca and pos <= cb
  end
  for _, ev in ipairs(events) do
    if condAt and inCond(ev.pos) then condEvents[#condEvents + 1] = ev
    elseif ev.unknown and condAt then headBare[#headBare + 1] = { id = ev.id, e = ev.e, pos = ev.pos }
    else headEvents[#headEvents + 1] = ev end
  end
  for _, b in ipairs(bare) do
    if not (condAt and inCond(b.pos)) then headBare[#headBare + 1] = b end
  end

  local causes, claims = {}, {}
  local targets = {}
  if condAt then
    causes = condEvents
    claims = headEvents
    for _, b in ipairs(headBare) do targets[#targets + 1] = b end
  else
    -- one clause: first directed concept is the cause, a second one is the claimed effect
    if #headEvents >= 2 then
      causes = { headEvents[1] }
      for q = 2, #headEvents do claims[#claims + 1] = headEvents[q] end
    elseif #headEvents == 1 then
      causes = { headEvents[1] }
      for _, b in ipairs(headBare) do targets[#targets + 1] = b end
    end
  end
  -- a bare concept inside the condition shares the direction of a directed one in the same list ("income and output rise")
  local live = {}
  for _, c in ipairs(causes) do if c.dir ~= 0 or c.neg or c.unknown then live[#live + 1] = c end end
  if #live == 0 then
    if #causes == 0 and #bare > 0 and #headEvents == 0 and condAt then return nil, { why = "no direction", ments = ments } end
    return nil, { why = "no direction", ments = ments }
  end
  causes = live
  -- targets can only be concepts other than the causes
  local tg = {}
  for _, t in ipairs(targets) do
    local dup = false
    for _, c in ipairs(causes) do if c.id == t.id then dup = true end end
    if not dup then tg[#tg + 1] = t end
  end
  targets = tg
  for _, c in ipairs(claims) do
    for _, c2 in ipairs(causes) do
      if c.id == c2.id and c.dir == c2.dir and #claims == 1 and #causes == 1 then return nil, { why = "same concept" } end
    end
  end

  -- mapping of concept ids used only for the exchange rate e: read as the price of the domestic currency ----------------------------
  local assume = {}
  local function mapId(id)
    if id == "er" then
      local s = "the exchange rate e is the price of the domestic currency (foreign currency per unit), so a higher e is an appreciation; reverse the direction if you quote the other way"
      local have = false
      for _, a in ipairs(assume) do if a == s then have = true end end
      if not have then assume[#assume + 1] = s end
      return "fxv"
    end
    return id
  end

  -- the target list: explicit targets, claimed effects --------------------------------------------------------------------------------------
  local tlist = {}
  for _, t in ipairs(claims) do tlist[#tlist + 1] = { id = mapId(t.id), e = t.e, claim = t } end
  for _, t in ipairs(targets) do tlist[#tlist + 1] = { id = mapId(t.id), e = t.e } end

  -- expand unknown-direction causes into both directions -------------------------------------------------------------------------------
  local unknownCount=0
  for _,c in ipairs(causes) do if c.unknown then unknownCount=unknownCount+1 end end
  if unknownCount>3 then
    R.card("DIRECTIONS NEEDED")
    R.w("Name increase or decrease for at least some changes. At most eight conditional cases are evaluated at once.")
    return R,openers
  end
  local variants = { causes }
  for ci, c in ipairs(causes) do
    if c.unknown then
      local nv = {}
      for _, v in ipairs(variants) do
        for _, d in ipairs({ 1, -1 }) do
          local copy = {}
          for k, x in ipairs(v) do copy[k] = x end
          local cc = {}
          for k2, v2 in pairs(c) do cc[k2] = v2 end
          cc.dir, cc.unknown = d, false
          copy[ci] = cc
          nv[#nv + 1] = copy
        end
      end
      variants = nv
    end
  end

  -- horizon asked for ----------------------------------------------------------------------------------------------------------------------------------
  local wantSR = hasp(txt, "short run") or hasp(txt, "short term") or hasp(txt, "immediately") or hasp(txt, "on impact") or hasp(txt, "sr")
  local wantLR = hasp(txt, "long run") or hasp(txt, "long term") or hasp(txt, "eventually") or hasp(txt, "lr")
  local both = wantSR and wantLR or it.kind == "compare"
  if it.kind == "compare" and not (wantSR or wantLR) then both = true end
  if it.kind == "compare" and (wantSR ~= wantLR) then both = false end

  local function causeLine(c) return cause_phrase(c) end
  local mainCause = causes[1]

  -- no target stated: list what the cause moves ----------------------------------------------------------------------------------------------------
  if #tlist == 0 then
    -- "what happens to <something I do not know>": say so instead of listing unrelated effects
    for p = 1, #w - 1 do
      local isAsk = (w[p] == "to" and (w[p - 1] == "happens" or w[p - 1] == "happen")) or ((w[p] == "on") and (w[p - 1] == "effect" or w[p - 1] == "effects" or w[p - 1] == "impact"))
      if isAsk then
        local q, tn = p + 1, {}
        while q <= #w and #tn < 5 and not CONDW[w[q]] and w[q] ~= "," and w[q] ~= "?" and not DELIM[w[q]] do
          if not FILL[w[q]] then tn[#tn + 1] = w[q] end
          q = q + 1
        end
        if #tn > 0 then return nil, { why = "no relation", cause = { e = mainCause.e }, tname = table.concat(tn, " ") } end
      end
    end
    local cid = mapId(mainCause.id)
    local rows = {}
    for target, r in pairs(MEAN.REL[cid] or {}) do rows[#rows + 1] = { id = target, r = r } end
    if #rows == 0 then return nil, { why = "no effects known", cause = cid } end
    table.sort(rows, function(a, b) if a.r.pop ~= b.r.pop then return a.r.pop > b.r.pop end return a.id < b.id end)
    local dir = mainCause.dir or 1
    local ev = mainCause
    R.card("EFFECTS OF " .. cause_phrase(ev):upper())
    local shown = 0
    for _, row in ipairs(rows) do
      local pth = MEAN.path(cid, row.id)
      local te = VOC.by[row.id]
      if pth and te and shown < 6 then
        local sg, hz = MEAN.signs(pth)
        local base = setOf(dir, mainCause.neg)
        if base then
          local function txtFor(k)
            local set = scale(base, sg[k])
            return outcomeText(set, te.name)
          end
          shown = shown + 1
          if hz and (both or (not wantSR and not wantLR)) then
            R.a(cap(te.name) .. ":  short run " .. (verdictOf(scale(base, sg.sr)) == "up" and "rises" or verdictOf(scale(base, sg.sr)) == "down" and "falls" or "unchanged") ..
                "; long run " .. (verdictOf(scale(base, sg.lr)) == "up" and "rises" or verdictOf(scale(base, sg.lr)) == "down" and "falls" or "unchanged") .. ".")
          elseif hz then
            local k = wantLR and "lr" or "sr"
            R.a(txtFor(k) .. " in the " .. HZ[k] .. ".")
          else
            R.a(txtFor("sr") .. ".")
          end
          if style ~= "brief" then
            local r1 = pth[#pth]
            R.p(r1.why)
          end
          local rule = ckRule(pth[#pth].ck)
          if rule and rule.doc then openers[#openers + 1] = { doc = rule.doc, key = rule.key } end
        end
      end
    end
    if style ~= "brief" then R.p("Assumed: other determinants unchanged; only the direction is predicted (no values were needed).") end
    det("card", "HOW I READ THIS")
    det("p", "Intent: " .. it.kind .. ". Cause: " .. cause_phrase(mainCause) .. ". No target named, so direct effects in the selected model are listed.")
    MEAN.trace = MEAN.mkTrace(it, causes, {}, wantSR, wantLR)
    return R, openers
  end

  -- targets known: evaluate every cause separately, then combine --------------------------------------------------------------------------------------
  local anyOut = false
  local detLines = {}
  for ti, tgt in ipairs(tlist) do
    local te = VOC.by[tgt.id]
    local tname = te and te.name or tgt.id
    for vi, causeList in ipairs(variants) do
      local per, sets = {}, { sr = {}, lr = {} }
      local unlinked = {}
      local anyHz = false
      local mediated={}
      for ci,c in ipairs(causeList) do
        for di,d in ipairs(causeList) do
          if ci~=di and c.id~=d.id and MEAN.path(c.id,d.id) and MEAN.path(d.id,tgt.id) then mediated[ci]=true end
        end
      end
      for ci, c in ipairs(causeList) do
        local cid = mapId(c.id)
        local pth = not mediated[ci] and MEAN.path(cid, tgt.id) or nil
        if not pth then
          if not mediated[ci] then unlinked[#unlinked + 1] = c end
        else
          local sg, hz = MEAN.signs(pth)
          if hz then anyHz = true end
          local base = setOf(c.dir, c.neg)
          if base then
            per[#per + 1] = { c = c, path = pth, sg = sg, hz = hz, base = base }
            sets.sr[#sets.sr + 1] = scale(base, sg.sr)
            sets.lr[#sets.lr + 1] = scale(base, sg.lr)
          end
        end
      end
      if #per > 0 then
        anyOut = true
        local title
        if tgt.claim then title = "CHECKING: " .. tname:upper() else title = "WHAT HAPPENS TO " .. tname:upper() end
        if #variants > 1 then
          title = title .. "  (if " .. causeLine(causeList[1]) .. ")"
        end
        R.card(title)
        local sr, oppSR = combine(sets.sr)
        local lr, oppLR = combine(sets.lr)
        local ks = {}
        if anyHz and (both or (not wantSR and not wantLR)) then ks = { "sr", "lr" } else ks = { wantLR and not wantSR and "lr" or "sr" } end
        local sameBoth = verdictOf(sr) == verdictOf(lr)
        -- the claim (true / false / why) -------------------------------------------------------------------------------------------------------------
        local claim = tgt.claim
        if #unlinked > 0 then
          R.a("INDETERMINATE: at least one stated change has no reviewed relationship to " .. tname .. " in this model. The total effect cannot be established.")
        elseif claim and (it.tf or it.why or it.kind == "evaluate" or it.kind == "explain" or true) then
          local actual = (ks[1] == "lr") and lr or sr
          local claimSet = setOf(claim.dir, claim.neg)
          local ok = true
          if claimSet then
            local all, any = true, false
            for k in pairs(actual) do if claimSet[k] then any = true else all = false end end
            if all then ok = true elseif not any then ok = false else ok = nil end
          end
          local stated = cap(cause_phrase(causeList[1])) .. " " .. (claim.neg and "does not " or "") .. (claim.dir and claim.dir > 0 and (claim.neg and "raise" or "raises") or claim.dir and claim.dir < 0 and (claim.neg and "lower" or "lowers") or "affect") .. " " .. tname
          local right = outcomeText(actual, tname)
          if ok == true then
            if it.tf then R.a("TRUE: " .. stated .. ".") elseif it.why then R.a("Yes, " .. stated:sub(1, 1):lower() .. stated:sub(2) .. ".") else R.a("Yes. " .. right .. ".") end
          elseif ok == false then
            if it.tf then R.a("FALSE: " .. stated .. " is wrong. " .. right .. ".")
            else R.a("FALSE PREMISE: " .. stated .. " is wrong. " .. right .. " when " .. causeLine(causeList[1]) .. ".") end
          else
            R.a("CANNOT DETERMINE the claim: " .. right .. ".")
          end
        else
          -- the prediction ---------------------------------------------------------------------------------------------------------------------------
          if #per >= 2 then
            local v = verdictOf(sr)
            local all = {}
            for _, p in ipairs(per) do all[#all + 1] = (verdictOf(scale(p.base, p.sg.sr))) end
            if v == "indeterminate" then
              R.a(cap(tname) .. ": the net effect is INDETERMINATE. The causes pull in opposite directions and no sizes are given.")
            else
              local line = outcomeText(sr, cap(tname)) .. "."
              local reinforce = true
              for _, x in ipairs(all) do if x ~= all[1] then reinforce = false end end
              if reinforce and (all[1] == "up" or all[1] == "down") then line = line .. " The causes reinforce each other." end
              R.a(line)
            end
          end
          for _, k in ipairs(ks) do
            local set = (k == "lr") and lr or sr
            local lab = ""
            if #ks == 2 or anyHz and (wantSR or wantLR) then lab = HZ[k] .. ": " end
            if #per == 1 or #ks == 2 or (#per >= 2 and anyHz) then
              R.a(lab .. outcomeText(set, cap(tname)) .. ((#per == 1 and not anyHz) and "." or ""))
            end
          end
        end
        if next(mediated) then R.k("A stated intermediate variable is treated as its total change. Its upstream cause is not counted again; other determinants must reconcile both statements.") end
        if style ~= "brief" then
          for _, p in ipairs(per) do
            local last = p.path[#p.path]
            local dirw = p.c.neg and "not " or ""
            local rule = ckRule(p.path[1].ck)
            local line = cause_phrase(p.c) .. ": "
            local sg1 = p.sg.sr
            local parts = {}
            for _, r in ipairs(p.path) do parts[#parts + 1] = r.why end
            line = line .. table.concat(parts, " ")
            R.b(line)
            if p.path[1].note then R.p("Note: " .. p.path[1].note .. ".") end
          end
          for _, c in ipairs(unlinked) do
            R.p("Not linked in this unit: " .. cause_phrase(c) .. " has no reviewed path to " .. tname .. ". An unknown effect is not assumed to be zero.")
          end
          local held = {}
          local usedIds = {}
          for _, p in ipairs(per) do usedIds[p.path[1].c] = true end
          for _, r in ipairs(MEAN.FROM[tgt.id] or {}) do
            if not usedIds[r.c] and not (function() for id in pairs(usedIds) do if MEAN.path(id, r.c) then return true end end return false end)() and VOC.by[r.c] and #held < 3 and r.pop >= 3 then held[#held + 1] = VOC.by[r.c].name end
          end
          local hold = "other determinants of " .. tname .. " unchanged"
          if #held > 0 then hold = table.concat(held, ", ") .. " (and other determinants) unchanged" end
          R.p("Assumed: " .. hold .. ". Only the direction is predicted, so no values are needed." .. ((anyHz and not (wantSR or wantLR) and not both) and "" or ""))
          for _, a in ipairs(assume) do R.p("Assumed: " .. a .. ".") end
          local anyNeg = false
          for _, p in ipairs(per) do if p.c.neg then anyNeg = true end end
          if anyNeg then R.k("'Does not increase' means no rise: it allows no change or a fall, so I do not assume a fall.") end
          if nNums == 1 then R.p("Note: the number in your question is a size; direction does not depend on it.") end
        end
        for _, p in ipairs(per) do
          local rule = ckRule(p.path[1].ck)
          if rule and rule.doc then
            local dupe = false
            for _, o in ipairs(openers) do if o.doc == rule.doc and o.key == rule.key then dupe = true end end
            if not dupe then openers[#openers + 1] = { doc = rule.doc, key = rule.key } end
          end
          detLines[#detLines + 1] = "Cause " .. cause_phrase(p.c) .. " -> " .. tname .. ": " .. (p.path[1].ck or "course model") .. (rule and (" [" .. rule.src .. "]") or "")
        end
      end
      if #per == 0 and #unlinked > 0 and ti == 1 and vi == 1 then
        local c = unlinked[1]
        return nil, { why = "no relation", cause = c, target = tgt, tname = tname }
      end
    end
  end
  if not anyOut then return nil, { why = "no relation" } end

  det("card", "HOW I READ THIS")
  det("p", "Intent: " .. it.kind .. (it.tf and " (true/false)" or "") .. ".")
  for _, c in ipairs(causes) do
    det("p", "Cause: " .. cause_phrase(c) .. (c.neg and "  [negation scope: the direction word only]" or ""))
  end
  for _, t in ipairs(tlist) do
    det("p", (t.claim and "Claim about: " or "Target: ") .. (VOC.by[t.id] and VOC.by[t.id].name or t.id) .. (t.claim and (" (" .. (t.claim.neg and "not " or "") .. ((t.claim.dir or 0) > 0 and "up" or (t.claim.dir or 0) < 0 and "down" or "same") .. ")") or ""))
  end
  det("p", "Horizon: " .. ((wantSR and wantLR) and "short run and long run" or wantSR and "short run" or wantLR and "long run" or "not stated (both shown where they differ)"))
  for _, l in ipairs(detLines) do det("p", l) end
  MEAN.trace = MEAN.mkTrace(it, causes, tlist, wantSR, wantLR)
  return R, openers
end

----------------------------------------------------------------------
-- 6c. INPUT AIDS: compact input (quick aliases), direction shorthand, structured follow-ups, re-run with a change, cheat sheet
--     All vocabulary comes from the shared table VOC (e56).  Suggestions live in e57b.
----------------------------------------------------------------------
do
  ASK.ABBR = VOC.ABBR

  local TARGETW = { find = 1, calc = 1, calculate = 1, compute = 1, solve = 1, get = 1, show = 1, give = 1, determine = 1 }
  local DIRSET = {}
  for w in ("up down dn inc dec incr decr higher lower rises rise falls fall increases decreases increase decrease grows drops raises lowers"):gmatch("%S+") do DIRSET[w] = true end
  local PCTWORD = { percent = 1, pct = 1, percentage = 1, pp = 1, ppt = 1 }
  -- aliases that must not be glued to a number: they are real symbols with subscripts (AD1, mm2 ...)
  local NOGLUE = { ad = true, mm = true }

  local function isNum(w) return w ~= nil and w:match("^%-?%.?%d") ~= nil end

  -- format a value for an alias with a unit convention
  local function fmtVal(unit, numStr, suf, nextWord)
    if suf:find("%%") then return numStr .. "%" end
    if unit == "pct" then
      if numStr:match("^%-?0?%.") then return numStr .. suf end
      if nextWord and PCTWORD[nextWord:lower()] then return numStr .. suf end
      return numStr .. "%" .. suf
    end
    return numStr .. suf
  end
  local function shownVal(unit, val)
    -- "10%" -> "10% (0.10)",  ".1" -> "0.1 (10%)"
    local n = val:match("^(%-?[%d%.]+)%%$")
    if n and tonumber(n) then return val .. " (" .. string.format("%.4g", tonumber(n) / 100) .. ")" end
    if unit == "pct" and tonumber(val) and math.abs(tonumber(val)) < 1 then return val .. " (" .. string.format("%.4g", tonumber(val) * 100) .. "%)" end
    return val
  end

  -- compact causal / definition forms -> ordinary questions ------------------------------------------------------------
  local function rewriteCompact(s, info)
    local lo = s:lower():gsub("^%s+", ""):gsub("%s+$", "")
    local function done(new, why)
      info.rewrites[#info.rewrites + 1] = why or "compact form"
      return new
    end
    local rest = lo:match("^define%s+(.+)$") or lo:match("^def%s+(.+)$") or lo:match("^definition%s+of%s+(.+)$")
    if rest then return done("what is " .. rest, "define") end
    if not lo:find("[=%d]") then
      -- full questions about an effect: "what is the impact of X on Y", "how does X affect Y"
      local q = lo:gsub("[%?%.!]+$", "")
      local x, y = q:match("^what i?s? ?w?o?u?l?d? ?b?e? ?the%s+%a*%s*[ie][mf][pf]%a*%s+of%s+(.-)%s+on%s+(.+)$")
      if not x then x, y = q:match("^what%s+%a+%s+the%s+effects?%s+of%s+(.-)%s+on%s+(.+)$") end
      if not x then x, y = q:match("^what%s+%a+%s+the%s+impacts?%s+of%s+(.-)%s+on%s+(.+)$") end
      if not x then x, y = q:match("^how%s+does%s+(.-)%s+affects?%s+(.+)$") end
      if not x then x, y = q:match("^how%s+do%s+(.-)%s+affect%s+(.+)$") end
      if not x then x, y = q:match("^describe%s+how%s+(.-)%s+affects?%s+(.+)$") end
      if x and y and x ~= "" and y ~= "" then return done("what happens to " .. y .. " if " .. x, "effect of") end
    end
    -- compact forms only: a full question keeps its own wording
    local fullQ = lo:match("^what%s") or lo:match("^how%s") or lo:match("^why%s") or lo:match("^describe%s") or lo:match("^explain%s") or lo:match("^true") or lo:match("^is%s") or lo:match("^does%s") or lo:match("^suppose%s") or lo:match("^if%s")
    if not lo:find("[=%d]") and not fullQ then
      local c, t = lo:match("^(.-)%s*[%-=]+>%s*(.+)$")
      if c and c ~= "" then return done("what happens to " .. t .. " if " .. c, "->") end
      local c1, t1 = lo:match("^(.-)%s+effects?%s+on%s+(.+)$")
      if c1 and c1 ~= "" then return done("what happens to " .. t1 .. " if " .. c1, "effect on") end
      local c2, t2 = lo:match("^(.-)%s+effects?%s+(.+)$")
      if c2 and c2 ~= "" then return done("what happens to " .. t2:gsub("^on%s+", ""):gsub("^of%s+", "") .. " if " .. c2, "effect") end
      local c3, t3 = lo:match("^(.-)%s+impact%s+(.+)$")
      if c3 and c3 ~= "" then return done("what happens to " .. t3:gsub("^on%s+", "") .. " if " .. c3, "impact") end
      local a4, b4 = lo:match("^effects?%s+of%s+(.-)%s+on%s+(.+)$")
      if a4 then return done("what happens to " .. b4 .. " if " .. a4, "effect of") end
      local a5, b5 = lo:match("^effects?%s+on%s+(.-)%s+of%s+(.+)$")
      if a5 then return done("what happens to " .. a5 .. " if " .. b5, "effect on") end
    end
    s = s:gsub("%f[%a][Ss][Rr]%s*/%s*[Ll][Rr]%f[%A]", "short run vs long run"):gsub("%f[%a][Ll][Rr]%s*/%s*[Ss][Rr]%f[%A]", "long run vs short run")
    return s
  end


  -- an alias that is also an established symbol somewhere (cr, ir, mm ...): decide by the sentence, not globally
  local function symWins(tok, low)
    local e = VOC.short[tok]
    if not e then return true end
    VOC.build()
    local syms = {}
    local any = false
    for name, doms in pairs(VOC.sym) do
      if name:lower() == tok then for d in pairs(doms) do syms[d] = true; any = true end end
    end
    if not any then return false end
    if e.dom and syms[e.dom] then return true end
    local function score(d)
      local sc = 0
      for _, cue in ipairs(RT.CUE[d] or {}) do if low:find(cue, 1, true) then sc = sc + 1 end end
      for a, en in pairs(VOC.short) do
        if a ~= tok and en.dom == d and low:find("%f[%a]" .. a .. "%f[%A]") then sc = sc + 2 end
      end
      local D = ENG.dom[d]
      if D then
        for _, v in ipairs(D.vars) do
          if v.name:lower() ~= tok and #v.name >= 2 and low:find("%f[%w]" .. v.name:lower() .. "%f[%W]") then sc = sc + 1 end
        end
      end
      return sc
    end
    local best = score(e.dom or "money")
    for d in pairs(syms) do if score(d) > best then return true end end
    return false
  end

  -- conservative spelling repair: words of 5+ letters, one edit away from exactly one vocabulary word
  local vocabW
  local function buildWords()
    if vocabW then return vocabW end
    vocabW = {}
    local function addText(s)
      for w in s:lower():gmatch("%a+") do if #w >= 3 then vocabW[w] = true; vocabW[VOC.stem(w)] = true end end
    end
    for _, e in ipairs(VOC.list) do addText(e.name); for _, p in ipairs(e.phr) do addText(p) end end
    for _, D in ipairs(ENG.domList) do
      for _, v in ipairs(D.vars) do
        addText(v.name)
        for _, a in ipairs(v.aliases or {}) do addText(a) end
        if v.desc then addText(v.desc) end
      end
    end
    for _, g in ipairs(GL) do addText(g.t); if g.d then addText(g.d) end end
    for _, r in ipairs(CONCEPT.list) do
      addText(r.t)
      for _, f in ipairs({ "a", "up", "dn" }) do if r[f] then addText(r[f]) end end
    end
    addText("what happens to effect impact increases decreases rises falls higher lower because whether suppose assume assuming if when then and but while with without does doesn not true false why how the of in on is are will would should could can unchanged constant fixed stays remains compare difference between versus explain define show work answer just find calculate compute solve determine given long short run term period change changes changed result results question problem answer value values rate ratio price prices level output income demand supply money interest inflation exchange currency reserve reserves deposit deposits monetary base multiplier velocity real nominal")
    return vocabW
  end
  local function dist1(a, b)
    -- true when a and b differ by one insertion, deletion, substitution or adjacent swap
    local la, lb = #a, #b
    if math.abs(la - lb) > 1 then return false end
    if la == lb then
      local d, first = 0, nil
      for i = 1, la do
        if a:sub(i, i) ~= b:sub(i, i) then d = d + 1; first = first or i; if d > 2 then return false end end
      end
      if d == 1 then return true end
      if d == 2 then
        local i = first
        return a:sub(i, i) == b:sub(i + 1, i + 1) and a:sub(i + 1, i + 1) == b:sub(i, i) and a:sub(i + 2) == b:sub(i + 2)
      end
      return false
    end
    local s, l = a, b
    if la > lb then s, l = b, a end
    for i = 1, #l do
      if l:sub(1, i - 1) .. l:sub(i + 1) == s then return true end
    end
    return false
  end
  function ASK.fixTypos(s, info)
    local W = buildWords()
    local fixed = {}
    local function fix(pre, w, post)
      local lw = w:lower()
      if #w < 5 or w:find("%u", 2) or W[lw] or W[VOC.stem(lw)] then return nil end
      if post:match("^%s*[=%d]") or pre:match("[=%d%.]%s*$") or pre:match("%d$") then return nil end
      local cand, n = nil, 0
      for vw in pairs(W) do
        if #vw >= 5 and vw:sub(1, 1) == lw:sub(1, 1) and dist1(lw, vw) then
          if vw ~= cand then n = n + 1; cand = vw end
        end
      end
      if n == 1 then
        fixed[#fixed + 1] = w .. " -> " .. cand
        if w:match("^%u") then cand = cand:sub(1, 1):upper() .. cand:sub(2) end
        return cand
      end
      return nil
    end
    local out, pos = {}, 1
    while pos <= #s do
      local a, b = s:find("%a+", pos)
      if not a then out[#out + 1] = s:sub(pos); break end
      out[#out + 1] = s:sub(pos, a - 1)
      local w = s:sub(a, b)
      local nxt = s:sub(b + 1, b + 3)
      local prv = s:sub(math.max(1, a - 2), a - 1)
      out[#out + 1] = fix(prv, w, nxt) or w
      pos = b + 1
    end
    if #fixed > 0 then info.typos = fixed; info.changed = true end
    return table.concat(out)
  end

  -- the main normalizer ------------------------------------------------------------------------------------------------------
  -- "gM=5% gY=3% etaY=.5 gP": a lone number assigned to a name, then a space and another word, ends that given.
  -- Without this the parser reads "5% gY" as a product. Unit and scale words and single-letter factors ("2 P") are left alone.
  local UNITW = {}
  for w in ("percent percentage pp points point trillion billion million thousand tn bn mn dollars dollar euros euro yen pesos peso pounds pound francs franc units unit per a an times hours hour each"):gmatch("%S+") do UNITW[w] = true end
  local function splitRuns(s)
    local out, pos = {}, 1
    while true do
      local a, b, lhs, num, nxt = s:find("([%a_][%w_]*)%s*[=:]%s*(%-?%d*%.?%d+%%?)%s+([%a_][%w_]*)", pos)
      if not a then break end
      local prev = a > 1 and s:sub(a - 1, a - 1) or " "
      local ok = not prev:match("[%w_%)%.]")
      local lowN = nxt:lower()
      if ok and UNITW[lowN] then ok = false end
      if ok and #nxt == 1 then
        local after = s:sub(b + 1):match("^%s*(.)") or ""
        if after:match("[%+%-%*/%^%(]") then ok = false end
      end
      local numEnd = b - #nxt
      while s:sub(numEnd, numEnd):match("%s") do numEnd = numEnd - 1 end
      if ok then
        out[#out + 1] = s:sub(pos, numEnd) .. ","
        pos = numEnd + 1
      else
        out[#out + 1] = s:sub(pos, numEnd)
        pos = numEnd + 1
      end
    end
    out[#out + 1] = s:sub(pos)
    return table.concat(out)
  end
  ASK.splitRuns = splitRuns

  -- "AD = 300 - 5P Ybar = 200": a second "name =" in the same clause starts a new given
  function ASK.commaGivens(s)
    local function known(w)
      for _, D in ipairs(ENG.domList) do
        if D.by[w] then return true end
        if #w >= 3 and D.alias[w:lower()] then return true end
      end
      return false
    end
    local o2, p2 = {}, 1
    while true do
      local a, b, nm = s:find("%s+([%a_][%w_]*)%s*=", p2)
      if not a then break end
      local clause = (table.concat(o2) .. s:sub(p2, a - 1)):match("[^,;]*$") or ""
      clause = clause:gsub("%.%s", ";"):match("[^;]*$") or ""
      local lastTok = s:sub(1, a - 1):match("(%S+)$") or ""
      local exprEnd = lastTok:match("[%d%)%%]$") or lastTok:match("%d%a$")
      if clause:find("=", 1, true) and exprEnd and known(nm) and not s:sub(b + 1, b + 1):match("=") then
        o2[#o2 + 1] = s:sub(p2, a - 1) .. "," .. s:sub(a, b)
        p2 = b + 1
      else
        o2[#o2 + 1] = s:sub(p2, b)
        p2 = b + 1
      end
    end
    o2[#o2 + 1] = s:sub(p2)
    return table.concat(o2)
  end

  function ASK.expand(text)
    local info = { rewrites = {}, aliases = {}, changed = false }
    local s = text:gsub("\226\128\153", "'"):gsub("\226\128\152", "'")
    -- an equation typed without "=":  "AD 200-2P", "Qd 75-10e", "Ns 45+.1w"
    do
      local EQN = { ad = 1, ad1 = 1, qd = 1, qs = 1, ns = 1, nd = 1, mpn = 1, l = 1, cd = 1, id = 1, nx = 1, c = 1, i = 1, sras = 1, md = 1 }
      s = s:gsub("%f[%w]([%a][%w]*)(%s+)(%-?%d*%.?%d+%a*%s*[%+%-]%s*%d*%.?%d*%s*%(?%a)", function(nm, sp, rest)
        if EQN[nm:lower()] then return nm .. " = " .. rest end
      end)
    end
    -- "etai -0.1": a symbol followed by a signed number is an assignment
    do
      local out, pos = {}, 1
      while true do
        local a, b, nm, num = s:find("%f[%w]([%a][%w_]*)%s+%-%s*(%d*%.?%d+)", pos)
        if not a then break end
        local nextc = s:sub(b + 1, b + 1)
        local clause = s:sub(1, a - 1):match("[^,;]*$") or ""
        clause = clause:gsub("%d%.%d", "")
        clause = clause:match("[^%.]*$") or clause
        local isSym = false
        for _, D in ipairs(ENG.domList) do if D.by[nm] and #nm >= 2 then isSym = true end end
        if isSym and not nextc:match("[%(%*/%a%^%.%d]") and not clause:find("=", 1, true) then
          out[#out + 1] = s:sub(pos, a - 1) .. nm .. " = -" .. num
        else
          out[#out + 1] = s:sub(pos, b)
        end
        pos = b + 1
      end
      out[#out + 1] = s:sub(pos)
      s = table.concat(out)
    end
    -- horizon phrases carry no value ("the spot rate in one year", "six months from now")
    s = s:gsub("[Ii]n one year", "next year"):gsub("[Oo]ne year from now", "next year"):gsub("[Ii]n 1 year", "next year")
      :gsub("[Ii]n six months", "later"):gsub("[Ss]ix months from now", "later"):gsub("[Ii]n 6 months", "later")
    -- "inflation 18% at home, 9% abroad"
    if s:lower():find("inflation", 1, true) then
      s = s:gsub("(%d*%.?%d+%s*%%)%s+at%s+home", "home inflation %1"):gsub("(%d*%.?%d+%s*%%)%s+abroad", "foreign inflation %1")
    end
    -- "from P = 100 to P = 200" is a before/after pair:  "P from 100 to 200"
    s = s:gsub("from%s+([%a_][%w_]*)%s*=%s*(%-?%d[%d%.,]*%%?)%s+to%s+([%a_][%w_]*)%s*=%s*(%-?%d[%d%.,]*%%?)", function(a, x, b, y)
      if a == b then return a .. " from " .. x .. " to " .. y end
    end)
    -- time subscripts (PS5 Q2 style): "Pt+1 =", "P(t+1) =", "P_{t+1} =" are next period's price Pn;
    -- elsewhere "Yt+1", "P(t+2)", "Y(t)" are just Y and P (the path solver prints every period)
    do
      local maxK = 0
      for k in s:gmatch("[%a][_{(]?%s*t%s*%+%s*(%d)") do if tonumber(k) > maxK then maxK = tonumber(k) end end
      s = s:gsub("([Pp])_?[{(]?%s*t%s*%+%s*1%s*[})]?%s*=", "Pn =")
      s = s:gsub("([%a])_?[{(]%s*t%s*%+%s*%d%s*[})]", "%1")
      s = s:gsub("%f[%a]([YyPpMm])_?t%s*%+%s*%d%f[^%d%.]", "%1")
      s = s:gsub("%f[%a]([YyPpMm])[_]?[{(]t[})]", "%1")
      s = s:gsub("%f[%a]([YyPpMm])_t%f[^%w]", "%1")
      local NUMW = { "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve" }
      -- "for 3 periods" must not become P = 3: spell the count
      s = s:gsub("(%d+)(%s+periods)", function(n, w) n = tonumber(n); return (n and NUMW[n] or tostring(n)) .. w end)
      if maxK >= 2 and not s:lower():find("periods") then s = s .. " (path " .. (NUMW[maxK + 1] or "three") .. " periods)" end
    end
    -- "u 7%", "Ybar 200": a known symbol right before a lone number is an assignment
    do
      VOC.build()
      local SKIP = { a = 1, b = 1, c = 1, h = 1, k = 1, lr = 1, sr = 1, I = 1 }
      local function known(w)
        for _, D in ipairs(ENG.domList) do
          if D.by[w] then return true end
          if w:lower():find("bar$") and D.alias[w:lower()] then return true end
        end
        return false
      end
      local out, pos = {}, 1
      while true do
        local a, b, nm, num = s:find("([%a_][%w_]*)%s+(%-?%d*%.?%d+%%?)", pos)
        if not a then break end
        local prev = a > 1 and s:sub(a - 1, a - 1) or " "
        local after = s:sub(b + 1)
        local nx = after:match("^%s*(%S?)") or ""
        local ok = not prev:match("[%w_%.]") and not SKIP[nm] and known(nm)
          and not after:match("^%w") and not after:match("^%.%d") and not nx:match("^[%+%-%*/%^%(=]")
        if ok and after:match("^%s+%a") then
          local w = after:match("^%s+(%a+)"):lower()
          if UNITW[w] or after:match("^%s+[%a_]+%s*[%(%*%^]") then ok = false end
        end
        if ok then
          out[#out + 1] = s:sub(pos, a - 1) .. nm .. " = " .. num .. ((nx ~= "" and not nx:match("[,;%.]")) and "," or "")
        else
          out[#out + 1] = s:sub(pos, b)
        end
        pos = b + 1
      end
      out[#out + 1] = s:sub(pos)
      s = table.concat(out)
      s = ASK.commaGivens(s)
    end
    s = splitRuns(s)
    -- trailing bare symbols after the givens are targets:  "cu=.2 res=.1 mm"  ->  "cu=.2, res=.1, find mm"
    -- multiword names count too:  "real rate 2% expected inflation 3% nominal rate"
    do
      local pre, tail = s:match("^(.-[%d%%])[,;%s]+([%a_][%w_]*[%a_%w%s,]*)%s*%??$")
      local nNum = 0
      if pre then for _ in pre:gmatch("%d+%.?%d*") do nNum = nNum + 1 end end
      if pre and (pre:find("=", 1, true) or nNum >= 2) and not tail:find("%d") and not tail:lower():find("^find") then
        local syms, allSym = {}, true
        local ws = {}
        for w in tail:gmatch("[%a_][%w_]*") do ws[#ws + 1] = w end
        local i = 1
        while i <= #ws do
          local nm, used = nil, 1
          for len = math.min(4, #ws - i + 1), 2, -1 do
            local ph = table.concat(ws, " ", i, i + len - 1):lower()
            for _, D in ipairs(ENG.domList) do
              local al = D.alias[ph]
              if al then nm = al; used = len break end
            end
            if nm then break end
          end
          if not nm then
            local w = ws[i]
            for _, D in ipairs(ENG.domList) do
              if D.by[w] then nm = w break end
              local al = D.alias[w:lower()]
              if al and #w >= 2 and not nm then nm = al end
            end
          end
          if nm then syms[#syms + 1] = nm else allSym = false end
          i = i + used
        end
        if allSym and #syms > 0 and #syms <= 6 then s = pre .. ", find " .. table.concat(syms, ", ") end
      end
    end
    -- "people hold more cash (relative to deposits)" / "banks hold more excess reserves": a ratio change
    do
      local lo = s:lower()
      local function ratio(pat, nm)
        local a, b, dir = lo:find(pat)
        if a then
          local tail = lo:sub(b + 1):match("^%s*relative%s+to%s+deposits") or lo:sub(b + 1):match("^%s*per%s+dollar%s+of%s+deposits") or ""
          local word = (dir == "less" or dir == "fewer") and " falls" or " rises"
          s = s:sub(1, a - 1) .. "the " .. nm .. word .. s:sub(b + #tail + 1)
          lo = s:lower()
        end
      end
      ratio("%f[%a]%a*%s*holds?%s+(%a+)%s+cash", "currency ratio")
      ratio("%f[%a]%a*%s*holds?%s+(%a+)%s+currency", "currency ratio")
      ratio("%f[%a]%a*%s*holds?%s+(%a+)%s+excess%s+reserves", "reserve ratio")
      ratio("%f[%a]%a*%s*holds?%s+(%a+)%s+reserves", "reserve ratio")
    end
    s = s:gsub("[Ww]on't", "will not"):gsub("[Cc]an't", "cannot"):gsub("n't", " not")
    local s1 = rewriteCompact(s, info)
    if s1 ~= s then info.changed = true; s = s1 end
    s = ASK.fixTypos(s, info)
    local low = s:lower()
    local ws = {}
    for w in s:gmatch("%S+") do ws[#ws + 1] = w end
    local out = {}
    local lastCore = ""
    local i = 1
    local function emit(x) out[#out + 1] = x end
    while i <= #ws do
      local w = ws[i]
      local lead = w:match("^[%(%[\"']*")
      local rest = w:sub(#lead + 1)
      local trail = rest:match("[%)%]\"'%.,;:?!]*$")
      local core = rest:sub(1, #rest - #trail)
      local lc = core:lower()
      local nextW = ws[i + 1]
      local nextCore = nextW and nextW:gsub("^[%(%[\"']*", ""):gsub("[%)%]\"'%.,;:?!]*$", "") or nil
      local handled = false
      local short = VOC.short[lc]
      VOC.build()
      short = VOC.short[lc]
      local exactSym = VOC.sym[core]
      if core ~= "" then
        -- 1. glued alias + value:  mb100  rr10  cr.2  mb2.4tn
        local a, num, suf = core:match("^(%a+)(%.?%d[%d%.]*)(%%?%a*)$")
        if a and #a >= 2 and not NOGLUE[a:lower()] and VOC.short[a:lower()] and not symWins(a:lower(), low) and not (nextCore == "=" or (nextW and nextW:sub(1, 1) == "=")) then
          local e = VOC.short[a:lower()]
          if e.var and not suf:match("^%a%a%a") or (suf == "tn" or suf == "bn" or suf == "mn") then
            local val = fmtVal(e.unit, num, suf, nil)
            emit(lead .. e.var .. " = " .. val .. (trail ~= "" and trail or ","))
            info.aliases[#info.aliases + 1] = a .. " = " .. e.var .. " = " .. shownVal(e.unit, val)
            info.changed = true
            handled = true
          end
        end
        -- 2. alias=value  (also name:value)
        if not handled then
          local a2, v2 = core:match("^(%a+)[=:](%-?%.?%d[%d%.]*%%?%a*)$")
          if a2 and VOC.short[a2:lower()] and not symWins(a2:lower(), low) and not (VOC.sym[a2] and a2 == a2:lower() and VOC.short[a2:lower()].var == a2) then
            local e = VOC.short[a2:lower()]
            local num, suf = v2:match("^(%-?%.?%d[%d%.]*)(%%?%a*)$")
            if e.var and num then
              local val = fmtVal(e.unit, num, suf, nil)
              emit(lead .. e.var .. " = " .. val .. (trail ~= "" and trail or ","))
              info.aliases[#info.aliases + 1] = a2 .. " = " .. e.var .. " = " .. shownVal(e.unit, val)
              info.changed = true
              handled = true
            end
          end
        end
        -- 3. alias followed by a separate number:  rr 10   rr 10%   mb 2.4 trillion
        if not handled and short and isNum(nextCore) and trail == "" and not NOGLUE[lc] and short.var and not symWins(lc, low) then
          local num, suf = nextCore:match("^(%-?%.?%d[%d%.]*)(%%?%a*)$")
          local after = ws[i + 2] and ws[i + 2]:gsub("[%)%]\"'%.,;:?!]*$", "") or nil
          if num and (suf == "" or suf == "%" or suf == "tn" or suf == "bn" or suf == "mn") then
            local val = fmtVal(short.unit, num, suf, after)
            local nt = nextW:match("[%)%]\"'%.,;:?!]*$")
            local more = (after and (SCALEW or true)) and "" or ""
            emit(lead .. short.var .. " = " .. val .. (nt ~= "" and nt or ""))
            info.aliases[#info.aliases + 1] = lc .. " = " .. short.var .. " = " .. shownVal(short.unit, val)
            info.changed = true
            i = i + 1
            handled = true
          end
        end
        -- 4. alias in target position:  find ms   calc rr
        if not handled and short and TARGETW[lastCore] and short.var and not (core ~= lc and (exactSym or (function() for _, D in ipairs(ENG.domList) do if D.by[core] then return true end end end)())) then
          emit(lead .. short.var .. trail)
          info.aliases[#info.aliases + 1] = "find " .. lc .. " = find " .. short.var
          info.changed = true
          handled = true
        end
        -- 5. direction suffix  name+  name-  name+200  (name may be an alias)
        if not handled then
          local nm, sg, num = core:match("^([%a][%a_]*)([%+%-%^])(%d*%.?%d*%%?)$")
          if nm and not core:find("=", 1, true) and (num == "" or num:match("^%d")) then
            local ph = VOC.ABBR[nm:lower()]
            if nm:lower() == "dep" then ph = VOC.senseOf("dep", low) or "depreciation" end
            emit(lead .. (ph or nm))
            emit((sg == "-") and "down" or "up")
            if num ~= "" then emit(num) end
            if ph then info.changed = true end
            handled = true
          end
        end
        -- 6. one-letter concept next to a direction word:  y up   i down   p up
        if not handled and #lc == 1 and DIRSET[(nextCore or ""):lower()] then
          for _, e in ipairs(VOC.list) do
            if e.crole then
              for _, c in ipairs(e.crole) do
                if c == lc then
                  emit(lead .. e.name .. trail)
                  info.aliases[#info.aliases + 1] = lc .. " = " .. e.name
                  info.changed = true
                  handled = true
                  break
                end
              end
            end
            if handled then break end
          end
        end
        -- 7. ordinary abbreviation (concept role).  A symbol that is being assigned (next token is "=") is never touched.
        if not handled then
          local assigning = (nextCore == "=") or (nextW and (nextW:sub(1, 1) == "=" or nextW:sub(1, 1) == ":")) or (trail == ":" and false)
          local ph = VOC.ABBR[lc]
          if lc == "dep" then ph = VOC.senseOf("dep", low) or "depreciation" end
          if ph and not assigning and not (exactSym and core ~= lc) then
            local tr = trail
            emit(lead .. ph .. tr)
            if lc ~= ph then info.aliases[#info.aliases + 1] = lc .. " = " .. ph end
            info.changed = true
            handled = true
          end
        end
      end
      if not handled then emit(w) end
      lastCore = lc
      i = i + 1
    end
    -- "rr up" and similar need nothing more: the meaning stage reads the words
    local res = ASK.commaGivens(table.concat(out, " "))
    if res:sub(-1) == "," then res = res:sub(1, -2) end
    info.text = res
    if info.typos then for _, t in ipairs(info.typos) do info.aliases[#info.aliases + 1] = t end end
    if #info.aliases > 0 or #info.rewrites > 0 then
      local parts = {}
      for _, r in ipairs(info.rewrites) do parts[#parts + 1] = "(" .. r .. ")" end
      for _, a in ipairs(info.aliases) do parts[#parts + 1] = a end
      info.preview = "Read as: " .. table.concat(parts, " | ")
      if #info.rewrites > 0 then info.preview = info.preview .. "  ->  " .. res end
    end
    return res, info
  end

  
  -- Multiple choice is evaluation of the same model, not a separate answer bank.
  -- Require an explicit choice question; ordinary (a)/(b) tasks stay multipart.
  function ASK.choices(text,force,style)
    local lo=text:lower()
    if not (lo:find("which",1,true) or lo:find("multiple choice",1,true) or lo:find("choose",1,true) or lo:find("select",1,true)) then return nil end
    local markers={}
    local at=1
    while at<=#text do
      local a,b,label=text:find("%f[%a]([A-F])[%.%)]%s*",at)
      if not a then break end
      if a>1 and text:sub(a-1,a-1)=="(" then a=a-1 end
      markers[#markers+1]={a=a,b=b,label=label}
      at=b+1
    end
    if #markers<2 then return nil end
    local head=text:sub(1,markers[1].a-1)
    local options={}
    for i,m in ipairs(markers) do
      options[i]={label=m.label,text=text:sub(m.b+1,(markers[i+1] and markers[i+1].a-1 or #text)):gsub("%s+$","")}
    end
    local R,op=newR(),{}
    ASK.trace=nil
    local expanded=ASK.expand(head)
    local base,baseOp=ASK._base(expanded,force,style)
    local trace=ASK.trace
    local truth,unknown={},false
    if trace and trace.kind=="num" and #trace.results==1 then
      local S=trace.results[1]
      local F=S.F
      local target=F and #F.T==1 and F.T[1]
      local result=S.resB or (F and ENG.run(trace.dom,F.A))
      local expected=target and result and result.known[target]
      if expected~=nil then
        for i,o in ipairs(options) do
          local ts=TX.tokens(TX.clean(o.text))
          local nums={}
          for _,t in ipairs(ts) do if t.k=="num" then nums[#nums+1]=t end end
          if #nums~=1 then unknown=true else
            local n=nums[1];local value=n.v*(n.sc or 1)
            if n.pct then value=value/100 end
            truth[i]=math.abs(value-expected)<=math.max(1e-6,math.abs(expected)*.0001)
          end
        end
        op=baseOp
      else unknown=true end
    else
      local condition=head:match("[Ii][Ff]%s+(.+)")
      if condition then condition=condition:gsub("[%?%.]%s*$","") end
      for i,o in ipairs(options) do
        local q="true or false "..o.text..(condition and (" if "..condition) or "")
        local expandedOption=ASK.expand(q)
        local sub=ASK._base(expandedOption,force,"normal")
        local decided
        for _,item in ipairs(sub.items) do
          if item.k=="ans" then
            if item.s:find("TRUE:",1,true) then decided=true
            elseif item.s:find("FALSE:",1,true) or item.s:find("FALSE PREMISE:",1,true) then decided=false end
          end
        end
        if decided==nil then unknown=true else truth[i]=decided end
        options[i].evidence=sub
      end
      ASK.trace=nil
    end
    local chosen={}
    for i=1,#options do if truth[i] then chosen[#chosen+1]=i end end
    R.card("MULTIPLE CHOICE")
    if #chosen==1 and not unknown then
      local o=options[chosen[1]]
      R.a(o.label..". "..o.text)
      if style~="brief" then
        if trace and trace.kind=="num" then
          for _,item in ipairs(base.items) do if not item.det then R.items[#R.items+1]=item end end
        else
          for _,item in ipairs(o.evidence.items) do if item.k=="b" or item.k=="p" then R.items[#R.items+1]=item end end
        end
      end
    elseif #chosen>1 then R.w("More than one supplied option is supported. A single answer cannot be selected.")
    elseif unknown then R.w("I cannot evaluate every option from the supplied information and reviewed models. Please clarify the unsupported option or missing input.")
    else R.w("None of the supplied options matches the model's answer.") end
    for i,o in ipairs(options) do R.items[#R.items+1]={k="p",s=o.label..": "..(truth[i]==true and "supported" or truth[i]==false and "not supported" or "unresolved"),det=true} end
    return R,op
  end

-- Comparative statics for an explicitly supplied linear real-money-demand
-- function. Independent shocks are evaluated separately, not combined.
function ASK.velocityRender(F,requests,style)
  local R=newR();local A=F.A
  R.card("VELOCITY / MONEY DEMAND")
  R.f("Md = P L(Y,i); V = PY/Md = Y/L(Y,i)")
  R.p("Money holdings equal money demand; each listed change is considered separately, with the other real arguments fixed.")
  local a,b,c=A.L0,A.LY,A.Li
  if a==nil or b==nil or c==nil then
    ASK.session.pending={kind="velocity_model"}
    R.w("The money demand function from Part (a) is missing. Enter L=500+.2Y-1000i, or supply your actual function. Earlier Part (a) values are not guessed.")
    return R,{}
  end
  local form=U.num(a)..(b<0 and " - " or " + ")..U.num(math.abs(b)).."Y"..(c<0 and " + " or " - ")..U.num(math.abs(c)).."i"
  R.f("L = "..form);R.f("V = Y / ("..form..")")
  local Y,i=A.Y,A.i
  local L=Y and i and (a+b*Y-c*i)
  if Y and Y<=0 or L and L<=0 then
    R.w("This starting point is outside the economic domain: Y and real money demand must be positive.")
    return R,{}
  end
  if L then R.p("Starting L = "..U.num(L).."; V = "..U.num(Y/L)) end
  local function effect(sign,dir)
    if sign==0 then return "UNCHANGED" end
    return sign*dir>0 and "INCREASES" or "DECREASES"
  end
  for _,req in ipairs(requests) do
    local key,dir=req.key,req.dir
    R.card((dir>0 and "Increase in " or "Decrease in ")..({Y="real income",i="nominal interest rate",P="price level"})[key])
    if key=="Y" then
      local intercept=i and (a-c*i) or (c==0 and a or nil)
      if intercept~=nil then R.a("Velocity "..effect(intercept,dir))
      else
        R.a("Income effect depends on the starting nominal interest rate")
        ASK.session.pending={kind="missing",field="i"}
        if c>0 then R.p("For an income increase: V rises if i < "..U.pd(a/c)..", is unchanged at that rate, and falls above it (where L remains positive).")
        else R.p("For an income increase: V rises if L0 - Li*i > 0, is unchanged if it equals zero, and falls if it is negative.") end
      end
      if style~="brief" then
        R.f("dV/dY = (L0 - Li*i) / L^2")
        R.p("Compare percentage changes: V rises when money demand grows proportionally less than income. A coefficient below 1 alone does not establish this.")
      end
    elseif key=="i" then
      R.a("Velocity "..effect(c,dir))
      if style~="brief" then R.f("dV/di = Li*Y / L^2");R.p("With positive Li, higher i lowers real money demand while Y is fixed, so velocity rises.") end
    else
      R.a("Velocity UNCHANGED")
      if style~="brief" then R.p("P cancels from PY/[P L(Y,i)]. Nominal money demand changes proportionally with P; Y and i stay fixed. This is not a fixed-money-supply experiment.") end
    end
  end
  R.p("Valid while Y > 0 and L > 0. Source: supplied money-demand function; quotient rule applied to the existing velocity identity.")
  return R,{{doc="ch10",key="velocity"},{tool={sheet="mdem"},given=ASK.copy and ASK.copy(A) or A,tg={"V"}}}
end

function ASK.velocityTry(text,previous,style)
  local lo=text:lower():gsub("%s+"," "):gsub("in the ","in ")
  if not (lo:find("velocity",1,true) or lo:find(" vel ",1,true)) then return nil end
  if not (lo:find("increase",1,true) or lo:find("decrease",1,true) or lo:find("rises",1,true) or lo:find("falls",1,true) or lo:find("up",1,true) or lo:find("down",1,true)) then return nil end
  if lo:find("money supply fixed",1,true) or lo:find("fixed money supply",1,true) or lo:find("m fixed",1,true) or lo:find("hold m constant",1,true) then return nil end
  -- Require the money-demand context: fixed M questions retain v9 handling.
  if not (lo:find("money demand",1,true) or lo:find("l=",1,true) or lo:find("l =",1,true) or lo:find("md/p",1,true)
    or previous and previous.kind=="num" and previous.frame.dom=="mdem") then return nil end
  local requests={}
  local specs={{key="Y",patterns={"real income","income","output"}},{key="i",patterns={"nominal interest rate","interest rate"}},{key="P",patterns={"price level","nominal price"}}}
  for _,spec in ipairs(specs) do
    local found,dir=false,1
    for _,name in ipairs(spec.patterns) do
      if lo:find("increase in "..name,1,true) or lo:find(name.." increases",1,true) or lo:find(name.." rises",1,true) or lo:find(name.." up",1,true) then found=true end
      if lo:find("decrease in "..name,1,true) or lo:find(name.." decreases",1,true) or lo:find(name.." falls",1,true) or lo:find(name.." down",1,true) then found=true;dir=-1 end
    end
    if found then requests[#requests+1]={key=spec.key,dir=dir} end
  end
  if #requests==0 then return nil end
  local F=FR.new("mdem");local blocks=TX.blocks(text)
  FR.extract(F,TX.sentences(TX.foldSyms(blocks.all)))
  RT.extras(F,TX.foldSyms(blocks.all),PX.lowerText(blocks.all))
  -- OCR/pasted solutions often lose Md/P but retain the full linear RHS.
  -- Recover only the explicit affine expression, never numerical prose.
  if F.A.L0==nil or F.A.LY==nil or F.A.Li==nil then
    local a,b,c,tail=lo:match("([%d%.]+)%s*%+%s*([%d%.]+)%s*%*?%s*y%s*%-%s*([%d%.]+)%s*%*?%s*i(.*)")
    if a and not tail:match("^[%w_]") and not tail:match("^%s*[%^%*/%+%-]") then
      F.A.L0,F.A.LY,F.A.Li=tonumber(a),tonumber(b),tonumber(c)
    end
  end
  local usePrevious=lo:find("same",1,true) or lo:find("part (a)",1,true) or lo:find("part a",1,true)
  if usePrevious and previous and previous.kind=="num" and previous.frame.dom=="mdem" then
    for k,v in pairs(previous.frame.A) do if F.A[k]==nil then F.A[k]=v end end
  end
  -- Coefficients and starting arguments only; pasted result claims never
  -- become givens, and an unspecified starting rate remains unspecified.
  local A={};for _,k in ipairs({"L0","LY","Li","Y","i","P"}) do A[k]=F.A[k] end
  F.A,F.B,F.chg,F.T,F.Tset=A,{},{},{"V"},{V=true}
  local R,op=ASK.velocityRender(F,requests,style)
  return R,op,{kind="num",frame=F,velocity=requests,source=text,scenario=false}
end

  --------------------------------------------------------------------
  -- Shared conversation controller. Frames are immutable between turns;
  -- edits apply to a copy. The solver always receives a fresh copy.
  --------------------------------------------------------------------
  ASK._base = ASK.answer
  ASK.session = { active = nil, baseline = nil, history = {}, style = "normal", pending = nil, turn = 0 }
  local CS = ASK.session
  local function copy(x, seen)
    if type(x) ~= "table" then return x end
    seen = seen or {}
    if seen[x] then return seen[x] end
    local y = {}; seen[x] = y
    for k,v in pairs(x) do y[copy(k,seen)] = copy(v,seen) end
    return y
  end
  ASK.copy = copy
  local function response(title, text)
    local R = newR(); R.card(title); R.p(text); return R, {}
  end
  local function trim(t) return t:gsub("^%s+", ""):gsub("%s+$", "") end
  local function checkpoint()
    CS.history[#CS.history+1] = copy({ active=CS.active, baseline=CS.baseline, style=CS.style, pending=CS.pending })
    if #CS.history > 8 then table.remove(CS.history,1) end
  end
  local function summary(P)
    if not P then return "no active problem" end
    if P.kind == "qual" then return MEAN.sentence(P.mean) end
    if P.kind == "num" then
      local out, D = {}, ENG.dom[P.frame.dom]
      for _,v in ipairs(D.vars) do
        local x=P.frame.A[v.name]
        if x ~= nil then out[#out+1]=v.name.."="..SV.fv(D,v.name,x) end
      end
      return table.concat(out,", ") .. (#P.frame.T>0 and ("; find "..table.concat(P.frame.T,", ")) or "")
    end
    return P.source or "definition"
  end
  ASK.lastSummary = function() return CS.active and ((CS.active.scenario and "Scenario: " or "Baseline: ")..summary(CS.active)) end
  ASK.baselineSummary = function() return CS.baseline and summary(CS.baseline) end
  ASK.contextLabel = function() return CS.active and (CS.active.scenario and "Scenario" or "Baseline") or "New" end

  local function diagnose(P, results)
    if P.kind ~= "num" then return end
    local S = results and results[1]
    if not S or not S.need then return end
    local D, F = ENG.dom[P.frame.dom], P.frame
    local want = F.T[1]
    local suggestions = want and ENG.suggest(F.dom,F.A,want) or {}
    local preferred = F.dom=="money" and {"BASE","cu","res"} or suggestions
    for _,v in ipairs(preferred) do
      local useful=false
      for _,suggested in ipairs(suggestions) do if suggested==v then useful=true end end
      if useful and F.A[v]==nil and D.by[v] then
        CS.pending={kind="missing", field=v}; return
      end
    end
    CS.pending={kind="missing"}
  end

  function ASK.renderProblem(P, style)
    style=style or CS.style
    if not P then return response("NEW PROBLEM", "Type a question or numbers. No earlier values are carried into the next problem.") end
    if P.kind=="num" and P.velocity then
      return ASK.velocityRender(P.frame,P.velocity,style)
    elseif P.kind=="num" then
      local G=copy(P.frame)
      local R,op=newR(),{}
      local S=RT.solveFrame(G)
      RT.render(R,{S},G.dom,{},style,G,nil,op)
      diagnose(P,{S})
      return R,op
    elseif P.kind=="qual" then
      local text=MEAN.sentence(P.mean)
      local blocks=TX.blocks(text)
      local R,op=MEAN.try(text,TX.foldSyms(blocks.all),blocks,style)
      if R then return R,op end
      return response("MODEL LIMIT", "No reviewed relationship connects these changes to that target. Open the topic sheet or name another target.")
    end
    return ASK._base(P.source)
  end

  -- put an item right after the first card and its answer lines (or at the top when there is no answer)
  function ASK.afterAnswers(R,item)
    local pos=1
    for i,it in ipairs(R.items) do
      if it.k=="card" and i==pos then pos=i+1
      elseif it.k=="ans" and i==pos then pos=i+1
      else break end
    end
    table.insert(R.items,pos,item)
  end
  local function decorate(R,P)
    if P then
      local dom=P.kind=="num" and P.frame.dom or nil
      if P.kind=="qual" then
        local c=P.mean.targets[1] or P.mean.causes[1]
        dom=c and VOC.by[c.id] and VOC.by[c.id].dom
      end
      -- context line goes with the details (D), so the answer is the first thing on screen
      R.items[#R.items+1]={k="p",s="Context: "..(P.scenario and "scenario" or "baseline").." | "..(dom and ENG.dom[dom].title or "Course concepts").." | style "..CS.style,det=true}
    end
    return R
  end
  local function stateFromTrace(text)
    local tr=ASK.trace
    if not tr then return nil end
    if tr.kind=="qual" then return {kind="qual",mean=copy(tr),source=text,scenario=false} end
    if tr.kind=="num" and tr.F then
      -- Parts and alternatives have their own contexts. Never silently retain
      -- only the shared fragment as though it represented the chosen part.
      if #tr.results~=1 or tr.F.alts then return nil end
      local F=copy(tr.results[1].F or tr.F)
      SV.resolve(F)
      local origin
      if next(F.B) then
        local original=copy(F); original.B,original.chg,original.needBase={},{},nil
        origin={kind="num",frame=original,source=text,scenario=false}
      end
      for k,v in pairs(F.B) do F.A[k]=v end
      F.B,F.chg,F.needBase={},{},nil
      return {kind="num",frame=F,source=text,scenario=origin~=nil},origin
    end
  end
  local function parseDelta(text,dom)
    local expanded=ASK.expand(text)
    local G=FR.new(dom)
    local b=TX.blocks(expanded)
    FR.extract(G,TX.sentences(TX.foldSyms(b.all)))
    RT.extras(G,TX.foldSyms(b.all),PX.lowerText(b.all))
    return G,expanded
  end
  local function qualitative(text)
    text=text:gsub("%f[%a]base%f[%A]","monetary base")
    local expanded=ASK.expand(text)
    local w={}
    for x in expanded:lower():gmatch("[%a]+") do w[#w+1]=x end
    local mentions=VOC.find(w)
    local events,bare=MEAN.pair(MEAN.elements(w,mentions))
    return events,bare,expanded
  end
  local function fields(P)
    local r={}
    if P.kind=="num" then
      for _,v in ipairs(ENG.dom[P.frame.dom].vars) do
        if P.frame.A[v.name]~=nil then r[#r+1]=v.name end
      end
    else for _,c in ipairs(P.mean.causes) do r[#r+1]=c.id end end
    return r
  end
  local function change(P,text,mode)
    local Q=copy(P)
    if Q.kind=="num" then
      local G,expanded=parseDelta(text,Q.frame.dom)
      local isTarget=mode=="target"
      if isTarget then
        G=parseDelta("find "..text,Q.frame.dom)
        if #G.T==0 then return nil,"Name a target from the current topic, such as deposits or money supply." end
        Q.frame.T,Q.frame.Tset=copy(G.T),copy(G.Tset)
        if not G.Tset.V then Q.velocity=nil end
      else
        if #G.unparsed>0 then return nil,"I could not bind part of this change: "..table.concat(G.unparsed,", ") end
        local changed={}
        for k,v in pairs(G.A) do Q.frame.A[k]=v; changed[#changed+1]=k end
        for k,v in pairs(G.B) do Q.frame.A[k]=v; changed[#changed+1]=k end
        for k,c in pairs(G.chg) do
          local vi=ENG.dom[Q.frame.dom].by[k]
          if vi and (vi.kind=="unit" or vi.kind=="rate" or vi.kind=="ratio") and not c.pct and not c.pp then
            return nil,"Is this a relative percent change or a change in percentage points? Reply percent or pp.",{kind="change_units",text=text}
          end
          local base=P.frame.A[k]
          if base==nil then
            local res=ENG.run(Q.frame.dom,P.frame.A); base=res.known[k]
          end
          if base==nil then return nil,"What is the starting value of "..k.."?" end
          Q.frame.A[k]=c.rel and base*(1+c.val) or base+c.val
          changed[#changed+1]=k
        end
        if #changed==0 and #G.T==0 then return nil,"Name the value to change (for example rr15), the target, or the time horizon." end
        if #G.T>0 then
          Q.frame.T,Q.frame.Tset=copy(G.T),copy(G.Tset)
          if not G.Tset.V then Q.velocity=nil end
        end
        Q.lastChanged=#changed==1 and changed[1] or nil
        Q.frame.assume,Q.frame.conflicts,Q.frame.unparsed={},{},{}
      end
    elseif Q.kind=="qual" then
      local ev,bare,expanded=qualitative(text)
      if mode=="target" then
        local targets={}
        for _,b in ipairs(bare) do targets[#targets+1]={id=b.id} end
        for _,e in ipairs(ev) do targets[#targets+1]={id=e.id} end
        if #targets==0 then return nil,"Name the effect you want, such as money supply, output or inflation." end
        Q.mean.targets=targets
      else
        if #ev==0 then return nil,"Does that variable increase, decrease, or stay fixed?" end
        for _,e in ipairs(ev) do
          local found=false
          for _,c in ipairs(Q.mean.causes) do
            if c.id==e.id then c.dir,c.neg,c.unknown=e.dir,e.neg,e.unknown; found=true end
          end
          if not found then Q.mean.causes[#Q.mean.causes+1]={id=e.id,dir=e.dir,neg=e.neg,unknown=e.unknown} end
        end
        Q.lastChanged=#ev==1 and ev[1].id or nil
        Q.mean.intent,Q.mean.tf,Q.mean.why="predict",false,false
        for _,t in ipairs(Q.mean.targets) do t.claim=nil end
      end
    else return nil,"Start a numerical or directional problem before changing values." end
    Q.scenario=mode~="add" or P.scenario
    return Q
  end

  local function compare(before,after)
    local R,op=newR(),{}
    if not before or not after then return response("NOTHING TO COMPARE", "Start a problem, then use same or what if to create a scenario.") end
    R.card("BASELINE / ACTIVE SCENARIO")
    if before.kind=="num" and after.kind=="num" and before.frame.dom==after.frame.dom then
      local a=RT.solveFrame(copy(before.frame)); local b=RT.solveFrame(copy(after.frame))
      local D=ENG.dom[after.frame.dom]
      local ka=a.resB and a.resB.known; local kb=b.resB and b.resB.known
      if ka and kb then
        local targets=after.frame.T
        for _,k in ipairs(targets) do
          if ka[k]~=nil and kb[k]~=nil then
            R.a(k..": "..SV.fv(D,k,ka[k]).." -> "..SV.fv(D,k,kb[k]).."; change "..SV.fv(D,k,kb[k]-ka[k]))
            if ka[k]~=0 then R.p("Relative change: "..U.pd(kb[k]/ka[k]-1)) end
          else R.w("Cannot compare "..k.." until it is solved in both cases.") end
        end
        R.p("Baseline: "..summary(before)); R.p("Active: "..summary(after))
        return R,op
      end
    end
    for i,P in ipairs({before,after}) do
      R.card(i==1 and "BEFORE" or "ACTIVE")
      local sub=ASK.renderProblem(P,"brief")
      for _,item in ipairs(sub.items) do if item.k=="ans" then R.items[#R.items+1]=item end end
      R.p(summary(P))
    end
    return R,op
  end

  function ASK.followup(text)
    local lo=trim(text:lower()):gsub("[%?%.!]+$","")
    if lo=="why" or lo=="explain" or lo=="explain that" or lo=="why is that" or lo=="how come" then return {k="style",style="full"} end
    if lo=="show work" or lo=="show the work" or lo=="show steps" or lo=="steps" or lo=="step by step" or lo=="full" then return {k="style",style="full"} end
    if lo=="just answer" or lo=="just the answer" or lo=="answer only" or lo=="brief" or lo=="no work" then return {k="style",style="brief"} end
    if lo=="normal" or lo=="normal answer" then return {k="style",style="normal"} end
    if lo=="long run" or lo=="long run instead" or lo=="lr instead" or lo=="now long run" then return {k="hz",hz="lr"} end
    if lo=="short run" or lo=="short run instead" or lo=="sr instead" or lo=="now short run" then return {k="hz",hz="sr"} end
    local rest=lo:match("^same%s+(.+)$") or lo:match("^reuse%s+(.+)$")
    if rest then return {k="change",rest=rest} end
    -- "what if"/"suppose" only continue the last problem when the text is a short change, not a whole new problem
    rest=lo:match("^what if%s+(.+)$") or lo:match("^suppose%s+(.+)$")
    if rest and CS.active and #lo <= 70 and not lo:find("=",1,true) and select(2,lo:gsub("%d+%.?%d*",""))<=2 then return {k="change",rest=rest} end
    rest=lo:match("^now%s+find%s+(.+)$") or lo:match("^also%s+find%s+(.+)$") or lo:match("^now%s+effect%s+on%s+(.+)$") or lo:match("^now%s+effect%s+(.+)$") or lo:match("^now%s+get%s+(.+)$") or lo:match("^also%s+calculate%s+(.+)$")
    if rest then return {k="target",rest=rest} end
    rest=lo:match("^i meant%s+(.+)$") or lo:match("^correction%s+(.+)$") or lo:match("^actually%s+(.+)$")
    if rest then return {k="correct",rest=rest} end
    if lo:sub(1,1)=="," then return {k="change",rest=lo:sub(2)} end
    if lo:match("%s+too$") or lo:match("%s+also$") then return {k="change",rest=lo:gsub("%s+too$",""):gsub("%s+also$","")} end
    if lo=="what stays unchanged" or lo=="what remains unchanged" then return {k="unchanged"} end
  end

  function ASK.applyFollowup(fu,force)
    local P=fu.fromBaseline and CS.baseline or CS.active
    if not P and fu.k=="style" then
      CS.style=fu.style
      return response("RESPONSE STYLE", "Using "..fu.style.." answers for subsequent questions.")
    end
    if not P then return response("NO ACTIVE PROBLEM", "Type a problem first, then use same, why, show work, or now find deposits.") end
    if fu.k=="unchanged" then
      local R=newR(); R.card("HELD FIXED IN THIS SCENARIO")
      if P.kind=="num" and CS.baseline and CS.baseline.kind=="num" then
        for _,v in ipairs(ENG.dom[P.frame.dom].vars) do
          local a,b=CS.baseline.frame.A[v.name],P.frame.A[v.name]
          if a~=nil and a==b then R.p(v.name.." = "..SV.fv(ENG.dom[P.frame.dom],v.name,a)) end
        end
        R.k("These are unchanged inputs. Derived quantities are recalculated.")
      elseif P.kind=="qual" then
        R.p("Only the named causes change. Intermediate quantities and the target can change as a result.")
        local sub=ASK.renderProblem(P,"normal")
        for _,it in ipairs(sub.items) do if it.s:find("Assumed:",1,true) then R.items[#R.items+1]=it end end
      end
      return R,{}
    end
    if fu.k=="style" then
      checkpoint(); CS.style=fu.style; CS.pending=nil
      local R,op=ASK.renderProblem(P); return decorate(R,P),op
    end
    local Q=copy(P)
    if fu.k=="hz" then
      if Q.kind=="num" then Q.frame.wantSR,Q.frame.wantLR=fu.hz=="sr",fu.hz=="lr" end
      if Q.kind=="qual" then Q.mean.sr,Q.mean.lr=fu.hz=="sr",fu.hz=="lr" end
      Q.scenario=true
    else
      local text=fu.rest
      if fu.k=="correct" and not text:find("%a+%s*=") then
        local n=text:match("^(%-?[%d%.]+)%s*%%?%s*percent?$") or text:match("^(%-?[%d%.]+)%%?$")
        if n then
          local field=P.lastChanged
          if not field then
            local list=fields(P)
            if #list==1 then field=list[1] end
          end
          if not field then
            CS.pending={kind="correction",value=text}
            return response("WHICH VALUE?", "Which input did you mean? Name it, for example reserve ratio or rr.")
          end
          local symbol=P.kind=="num" and field or (VOC.by[field] and VOC.by[field].var)
          text=symbol.."="..text
        end
      end
      local err,needed
      Q,err,needed=change(P,text,fu.k=="target" and "target" or fu.k=="add" and "add" or "change")
      if not Q then CS.pending=needed; return response("ONE THING TO CHECK",err) end
    end
    checkpoint(); CS.active=Q; CS.pending=nil; CS.turn=CS.turn+1
    if fu.k=="add" and not P.scenario then CS.baseline=copy(Q) end
    local R,op=ASK.renderProblem(Q)
    return decorate(R,Q),op
  end

  function ASK.answer(text,force)
    local t=trim(text); local lo=t:lower():gsub("[%?%.!]+$","")
    if t=="?" or lo=="help" or lo=="cheat" or lo=="keys" then local R=newR(); ASK.cheat(R); return R,{} end
    if lo=="new problem" or lo=="reset" then
      checkpoint(); CS.active,CS.baseline,CS.pending=nil,nil,nil; ASK.trace=nil
      CS.inputMode="new"
      return response("NEW PROBLEM", "Context cleared. Type a new question; your response style is retained.")
    end
    if lo=="undo" then
      local old=table.remove(CS.history)
      if not old then return response("NOTHING TO UNDO","There are no earlier conversation states.") end
      CS.active,CS.baseline,CS.style,CS.pending=old.active,old.baseline,old.style,old.pending
      local R,op=ASK.renderProblem(CS.active); return decorate(R,CS.active),op
    end
    if lo=="baseline" or lo=="return to baseline" or lo=="back to baseline" or lo=="original" then
      if not CS.baseline then return response("NO BASELINE","Start a problem first.") end
      checkpoint(); CS.active=copy(CS.baseline); CS.pending=nil
      local R,op=ASK.renderProblem(CS.active); return decorate(R,CS.active),op
    end
    if lo=="compare with before" or lo=="compare with baseline" or lo=="compare" then
      CS.pending=nil; return compare(CS.baseline,CS.active)
    end
    local pending=CS.pending
    if pending and pending.kind=="change_units" and (lo=="percent" or lo=="%" or lo=="pp" or lo=="percentage points") then
      CS.pending=nil
      return ASK.applyFollowup({k="change",rest=pending.text.." "..((lo=="pp" or lo=="percentage points") and "percentage points" or "percent")},force)
    end
    if pending and pending.kind=="reuse" and (lo=="yes" or lo=="reuse" or lo=="same" or lo=="no") then
      CS.pending=nil
      if lo=="no" then
        -- Bypass all previous missing/reuse paths for this declined turn.
        return ASK.answer(pending.text.." new standalone",force)
      end
      return ASK.applyFollowup({k="change",rest=pending.text},force)
    end
    if lo=="same" or lo=="reuse" then
      if not CS.active then return response("NO ACTIVE PROBLEM","Enter the original problem first.") end
      CS.inputMode="baseline"
      local R,op=ASK.renderProblem(CS.active)
      table.insert(R.items,1,{k="k",s="Reusing current inputs. Type the values that change, or now find followed by a target."})
      return decorate(R,CS.active),op
    end
    if lo=="yes" or lo=="no" then
      return response(pending and "VALUE STILL NEEDED" or "NO CONFIRMATION PENDING",
        pending and "Reply with the requested number or a named input. Type new problem to start over." or "Use same before a change, or type a new question. No values were changed.")
    end
    if pending and pending.kind=="correction" then
      local _,bare=qualitative(t)
      if #bare==1 and VOC.by[bare[1].id].var and #t<35 and not lo:find("define",1,true) and not lo:find("what",1,true) then
        CS.pending=nil
        return ASK.applyFollowup({k="correct",rest=VOC.by[bare[1].id].var.."="..pending.value},force)
      end
    end
    if ASK.velocityTry then
      local oldPending=CS.pending
      local R,op,P=ASK.velocityTry(ASK.expand(t),CS.active,CS.style)
      if R then
        local nextPending=CS.pending;CS.pending=oldPending;checkpoint()
        CS.active,CS.baseline,CS.pending=P,copy(P),nextPending;CS.turn=CS.turn+1
        return decorate(R,P),op
      end
    end
    local fu=ASK.followup(t)
    if fu then return ASK.applyFollowup(fu,force) end
    if pending and pending.kind=="velocity_model" and CS.active and CS.active.velocity then
      local G=parseDelta(t,"mdem")
      if G.A.L0~=nil or G.A.LY~=nil or G.A.Li~=nil then return ASK.applyFollowup({k="add",rest=t},force) end
    end
    if CS.active and CS.active.kind=="num" and not lo:find("new standalone",1,true) then
      if pending and pending.kind=="missing" then
        local n=t:match("^%-?[%d%.]+%%?$")
        if n and pending.field then return ASK.applyFollowup({k="add",rest=pending.field.."="..t},force) end
        local G=parseDelta(t,CS.active.frame.dom)
        if (next(G.A) or next(G.B)) and #G.T==0 and not lo:find("%f[%a]find%f[%A]") and not lo:find("%f[%a]what%f[%A]") then
          return ASK.applyFollowup({k="add",rest=t},force)
        end
      elseif not lo:find("find") and not lo:find("what") and not lo:find("define") and not lo:find("new standalone",1,true) then
        local G=parseDelta(t,CS.active.frame.dom)
        if (next(G.A) or next(G.B)) and #G.T==0 then
          CS.pending={kind="reuse",text=t}
          return response("REUSE CURRENT PROBLEM?", "Use these inputs with the active problem? Reply yes or no. Or type same before a change.")
        end
      end
    end
    checkpoint(); CS.pending=nil; ASK.trace=nil; MEAN.trace=nil
    local expanded,info=ASK.expand(t:gsub(" new standalone$",""))
    local explicitStyle=RT.style(" "..expanded:lower().." ")
    if explicitStyle~="normal" then CS.style=explicitStyle end
    local P;local R,op=ASK.choices(expanded,force,CS.style)
    if not R then R,op=ASK._base(expanded,force,CS.style) end
    local origin;P,origin=stateFromTrace(expanded)
    -- Definitions and unrelated/unsupported questions deliberately replace old context.
    if not P and (lo:match("^define ") or lo:match("^what is ")) then P={kind="definition",source=expanded} end
    CS.active,CS.baseline=P,copy(origin or P); CS.turn=CS.turn+1
    if P and P.kind=="num" then diagnose(P,ASK.trace.results) end
    if info.preview then ASK.afterAnswers(R,{k="note",s=info.preview}) end
    return decorate(R,P),op
  end

  -- The editor defaults to independent problems. Explicit follow-ups and
  -- pending answers retain their meaning in either input mode.
  CS.inputMode="new"
  function ASK.uiAnswer(text,force)
    if trim(text)=="?" then return ASK.answer("help",force) end
    local lo=trim(text:lower()):gsub("[%?%.!]+$","")
    if CS.pending or ASK.followup(text) or lo=="?" or lo=="help" or lo=="keys" or lo=="cheat" or lo=="same" or lo=="reuse" or lo=="yes" or lo=="no"
      or lo=="baseline" or lo=="new problem" or lo=="reset" or lo=="undo" or lo:find("compare",1,true) then
      return ASK.answer(text,force)
    end
    if CS.inputMode=="baseline" and CS.active and CS.active.kind=="num" then
      local G=parseDelta(text,CS.active.frame.dom)
      if next(G.A) or next(G.B) or next(G.chg) or #G.T>0 then
        return ASK.applyFollowup({k="change",rest=text,fromBaseline=true},force)
      end
    end
    -- a short reply with only values ("rr15", "G=214") that cannot be solved on its own changes the last problem
    local snap = CS.active and CS.active.kind=="num" and { active=CS.active, baseline=CS.baseline }
    local R,op = ASK.answer(text.." new standalone",force)
    if snap and #trim(text) <= 40 and not lo:find("find",1,true) and not lo:find("what",1,true) and not lo:find("define",1,true) then
      local answered=false
      for _,it in ipairs(R.items) do if it.k=="ans" then answered=true break end end
      if not answered then
        local okd,G=pcall(parseDelta,text,snap.active.frame.dom)
        if okd and G and (next(G.A) or next(G.B) or next(G.chg)) and #G.T==0 then
          CS.active,CS.baseline,CS.pending=snap.active,snap.baseline,nil
          local R2,op2=ASK.applyFollowup({k="change",rest=text},force)
          table.insert(R2.items,2,{k="k",s="Applied to your last problem. Type new problem to start fresh."})
          return R2,op2
        end
      end
    end
    return R,op
  end

  -- cheat sheet ------------------------------------------------------------------------------------------------------------------------
  function ASK.cheat(R)
    R.card("FASTEST INPUT (v11)")
    R.b("Just list values and end with what you want, no = or commas needed:  M 1000 P 2 Y 500 velocity   |   ubar 4% u 6% gap   |   real rate 2% expected inflation 3% nominal rate")
    R.b("Equations without =:  AD 300-5P Ybar 200.  Ybar falls to 180. short run and long run.   Price paths:  Pt+1 = Pt + .5(Yt - 100) ... for 3 periods")
    R.b("A short reply with only values (u 7%) is applied to your last problem when it cannot be solved alone. Type new problem to start fresh.")
    R.b("Action questions (what does the central bank do to defend a peg) open the matching notes card. On an answer, D shows how it was read (givens, targets, source).")
    R.card("V10 / V9 INTERFACE")
    R.b("New problem is the default. Shift-TAB in the editor opens mode confirmation. On an Ask answer, N chooses New and L chooses Baseline; Enter confirms and ESC cancels. Your draft is kept.")
    R.b("Baseline mode applies plain changes to the original inputs. Explicit same or reuse before a change continues the active scenario. Bare same/reuse keeps current inputs; yes/no answers pending reuse prompts.")
    R.b("Velocity with linear real money demand: L=500+.2Y-1000i. Ask how income, nominal interest rate and price level affect velocity. Supply the Part (a) interest rate for an unconditional income result.")
    R.card("COMPACT INPUT (quick aliases, any capitalization)")
    R.b("Amounts: mb=monetary base  ms=money supply  mm=multiplier  cur=currency held  dep=deposits  rsv=reserves  vc=vault cash  md=money demand  nx=net exports")
    R.b("Ratios and rates: cr=currency ratio  rr=reserve ratio  ir=interest rate  rir=real rate  ei=expected inflation  gm=money growth  infl=inflation")
    R.b("UNIT RULE for ratios and rates: a bare number is a PERCENT  (rr10 = 10% = 0.10).  A leading point or 0. is a decimal  (rr.1 = rr0.1 = 10%).  % always works.")
    R.b("Amounts are taken as typed: mb100 = 100.  mb2.4tn = 2.4 trillion.  No spaces, = or commas are needed:  mb100 cr20 rr10 find ms")
    R.b("Established symbols still work and keep their case: BASE=100, cu=.2, res=.1 ; CU and RES (amounts) are not cu and res (ratios).")
    R.card("COMPACT QUESTIONS")
    R.b("rr up effect ms  =  what happens to the money supply if the reserve ratio rises   (also:  rr up -> ms ,  effect of rr up on ms )")
    R.b("define mm  =  what is the money multiplier")
    R.b("ms up sr vs lr  =  compare short-run and long-run effects of a rise in the money supply")
    R.b("Directions: up dn down inc dec higher lower, or rr+ rr- ;  'does not increase' keeps its own meaning (no rise, not a fall)")
    R.card("FOLLOW-UPS (they change the LAST problem)")
    R.b("same rr15   same mb200 cr10   same find ms   same long run      now find dep      long run instead      short run instead")
    R.b("why   (explain the last answer)    show work    just answer")
    R.b("A new question does not inherit old values. Missing-input replies fill the pending field; ambiguous bare updates ask whether to reuse context.  ,res=.25  still re-runs the last text with a changed value.")
    R.b("base rises too / what if base rises: adds a cause. I meant 15 percent: corrects the last changed input, or asks which input. Missing-input replies can be as short as rr10.")
    R.b("baseline: original problem. compare with baseline: both results. undo: restore up to eight states. new problem: clear context. Scenarios are sequential from the active state; baseline returns to the original.")
    R.b("Actions menu: work, brief, normal, comparison, baseline, undo. On an Ask answer: W work, B brief, C compare, U undo. Your unsent draft is retained while using Actions.")
    R.card("OTHER SHORTHAND")
    R.b("Values: name=value, % optional ->  BASE=2.4tn cu=.15 res=.18 find M.  Equations as typed: Qd = 75 - 10e   AD = 20 + 2(M/P)   pi = pie - 2(u - ubar)")
    R.b("Scale words: 2.4 trillion, 2.4tn, 800bn, 5 million.  Percent: 8%, 8 percent, 8 pp (percentage points).")
    R.b("'increases BY 3%' is a change; 'increases TO 3%' is a new level; 'from 8% to 10%' is before and after.")
    R.b("Several parts: (a) ... (b) ... after shared givens; each part is answered separately.")
    R.card("EDITING (Ask screen)")
    R.b("LEFT/RIGHT move the cursor.  DEL deletes before it.  CLR empties the box (the cleared text stays in History).  ENTER answers and never inserts a suggestion.")
    R.b("TAB accepts the highlighted suggestion (the one marked TAB>) at the cursor; with no suggestion it does nothing and never changes the topic.")
    R.b("DOWN moves into the 3-line suggestion panel (first press picks #1), UP/DOWN choose, TAB accepts, ENTER still answers, ESC returns to the text. Typing always continues normally.")
    R.b("UP on the first text line goes to the menu bar: LEFT/RIGHT pick History, Examples, Saved, Topic or Actions, ENTER opens it, ESC closes it. Your unsent draft is kept and appears first in History.")
    R.b("Saved: pick '+ save' to keep the question being typed (DEL removes a saved one). Topic: Automatic or a fixed unit topic.")
    R.card("ABBREVIATIONS (expanded for you when used as words)")
    local t = {}
    for a, b in pairs(VOC.ABBR) do t[#t + 1] = a .. "=" .. b end
    table.sort(t)
    R.p(table.concat(t, "   "))
    R.card("QUESTIONS IT UNDERSTANDS")
    R.b("Numbers: money multiplier and ratios, money demand and velocity, growth versions (elasticities), FX market and pegs, PPP and the real exchange rate, Big Mac tables, AD-AS, Phillips/Okun, labor market, goods + money markets (PS6).")
    R.b("Words: definitions ('what is the money multiplier'), directions ('what happens to ... if ...' with several causes), true/false and 'why' with false premises, short run versus long run.")
    R.k("It never invents inputs: if something is missing it says what it needs. Related notes are labelled as notes, not answers.")
  end

end

----------------------------------------------------------------------
-- 6c-2. TEXT EDITING HELPERS AND RANKED SUGGESTIONS FOR THE ASK BOX
--   * safe insertion / deletion at a cursor (ASCII text; multi-byte input is converted or dropped, never split)
--   * about three ranked suggestions: term completion, phrase continuation, next input / target
--   * ranking: current words and topic, question intent, givens already typed, missing inputs and targets, recent use, presses saved
--   * indexes are built once; each keystroke only scans a short bucket
----------------------------------------------------------------------
do
  -- text safety ---------------------------------------------------------------------------------------------------------------
  local SUBS = { { "\226\136\146", "-" }, { "\226\128\147", "-" }, { "\226\128\148", "-" }, { "\195\151", "*" }, { "\195\183", "/" },
    { "\226\128\153", "'" }, { "\226\128\152", "'" }, { "\226\128\156", '"' }, { "\226\128\157", '"' }, { "\194\160", " " },
    { "\206\177", "alpha" }, { "\206\180", "d" }, { "\206\187", "lam" }, { "\207\128", "pi" }, { "\206\183", "eta" }, { "\226\137\164", "<=" }, { "\226\137\165", ">=" },
    { "\226\134\146", " to " } }
  -- any string a key press may deliver (one or several characters) -> printable ASCII
  function ASK.sanitize(ch)
    if type(ch) ~= "string" or ch == "" then return "" end
    for _, p in ipairs(SUBS) do ch = ch:gsub(p[1], p[2]) end
    ch = ch:gsub("[\r\n\t]", " ")
    ch = ch:gsub("[^\32-\126]", "")
    return ch
  end
  -- cursor steps never land inside a multi-byte character (text is kept ASCII, but pasted history may not be)
  local function isCont(s, i) local b = s:byte(i); return b ~= nil and b >= 128 and b < 192 end
  function ASK.stepL(s, cur)
    if cur <= 0 then return 0 end
    cur = cur - 1
    while cur > 0 and isCont(s, cur + 1) do cur = cur - 1 end
    return cur
  end
  function ASK.stepR(s, cur)
    if cur >= #s then return #s end
    cur = cur + 1
    while cur < #s and isCont(s, cur + 1) do cur = cur + 1 end
    return cur
  end
  function ASK.insertAt(s, cur, ins, cap)
    if cap and #s + #ins > cap then ins = ins:sub(1, math.max(0, cap - #s)) end
    return s:sub(1, cur) .. ins .. s:sub(cur + 1), cur + #ins
  end
  function ASK.deleteBefore(s, cur)
    if cur <= 0 then return s, 0 end
    local nc = ASK.stepL(s, cur)
    return s:sub(1, nc) .. s:sub(cur + 1), nc
  end

  -- vocabulary index (built once) -----------------------------------------------------------------------------------------------
  local IDX
  local function build()
    if IDX then return IDX end
    VOC.build()
    IDX = { terms = {}, by2 = {}, seen = {} }
    local function add(t, w, dom, kind)
      t = t:lower():gsub("[^%a%s%-']", ""):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
      if #t < 3 or IDX.seen[t] then return end
      IDX.seen[t] = true
      local e = { t = t, w = w or 1, dom = dom, kind = kind or "term" }
      IDX.terms[#IDX.terms + 1] = e
      local k = t:sub(1, 2)
      IDX.by2[k] = IDX.by2[k] or {}
      table.insert(IDX.by2[k], e)
    end
    for _, e in ipairs(VOC.list) do
      add(e.name, 3, e.dom)
      for _, p in ipairs(e.phr) do add(p, 2.5, e.dom) end
    end
    for _, D in ipairs(ENG.domList) do
      for _, v in ipairs(D.vars) do
        for _, a in ipairs(v.aliases or {}) do if #a >= 4 then add(a, 1.5, D.id) end end
      end
    end
    for _, g in ipairs(GL) do add((g.t:gsub("%b()", "")), 1, nil, "gloss") end
    for _, w in ipairs({ "short run", "long run", "the short run", "the long run", "step by step", "just the answer", "does not increase", "does not decrease",
      "percentage points", "true or false", "effect of", "effect on", "impact on", "what happens to", "what happens if", "what is", "why does", "compare", "difference between", "find", "calculate", "per cent", "trillion", "billion", "million" }) do add(w, 1.2, nil, "phrase") end
    return IDX
  end

  -- usage memory ("recent usage"): accepted completions and words of earlier questions ---------------------------------------------------------
  ASK.use = {}
  ASK.tick = 0
  function ASK.noteUse(s)
    s = s:lower():gsub("%s+$", "")
    if s == "" then return end
    ASK.tick = ASK.tick + 1
    ASK.use[s] = ASK.tick
    local n = 0
    for _ in pairs(ASK.use) do n = n + 1 end
    if n > 120 then
      local oldest, ok = nil, 1e12
      for k, v in pairs(ASK.use) do if v < ok then oldest, ok = k, v end end
      if oldest then ASK.use[oldest] = nil end
    end
  end
  function ASK.noteText(text)
    for w in text:lower():gmatch("%a%a%a+") do ASK.noteUse(w) end
  end
  local function recency(t)
    local u = ASK.use[t]
    if not u then return 0 end
    return 0.5 + 2 * (u / math.max(1, ASK.tick))
  end

  -- context of the text before the cursor -----------------------------------------------------------------------------------------------------
  local STARTERS = { "what happens to ", "what is ", "true or false: ", "why does ", "define ", "compare " }
  local STARTW = { ["what happens to "] = 5.5, ["what is "] = 5.2, ["true or false: "] = 4.8, ["why does "] = 4.5, ["define "] = 4.1, ["compare "] = 3.8 }
  local function tailWords(low)
    local ws = {}
    for w in low:gmatch("[%a][%a'%-]*") do ws[#ws + 1] = w end
    return ws
  end

  local function domainGuess(low, full)
    local score = {}
    local function bump(d, n) if d then score[d] = (score[d] or 0) + n end end
    local words = {}
    for w in full:gmatch("[%a][%a]*") do words[#words + 1] = w end
    for _, m in ipairs(VOC.find(words)) do bump(m.e.dom, 2) end
    for _, w in ipairs(words) do
      local e = VOC.short[w]
      if e then bump(e.dom, 2) end
    end
    for _, D in ipairs(ENG.domList) do
      for _, cue in ipairs(RT.CUE[D.id] or {}) do if low:find(cue, 1, true) then bump(D.id, 1) end end
    end
    local best, bs = nil, 0
    for d, s in pairs(score) do if s > bs then best, bs = d, s end end
    return best, score
  end

  -- last mention information: is the cursor right after a concept with no direction yet?
  local function lastState(words)
    local ments = VOC.find(words)
    local els = MEAN.elements(words, ments)
    local events, bare = MEAN.pair(els)
    return ments, events, bare, els
  end

  local CAP = 3
  local function pushCand(list, c)
    for _, x in ipairs(list) do if x.ins == c.ins then if c.sc > x.sc then x.sc = c.sc; x.from = c.from end return end end
    list[#list + 1] = c
  end

  -- the suggestions ---------------------------------------------------------------------------------------------------------------------------------
  ASK.sugCache = { key = nil, val = nil }
  function ASK.suggestions(text, cur, opt)
    opt = opt or {}
    cur = cur or #text
    local key = text .. "\1" .. cur .. "\1" .. tostring(opt.dom)
    if ASK.sugCache.key == key then return ASK.sugCache.val end
    local out = ASK.suggestComputed(text, cur, opt)
    local suffix=text:sub(cur+1):match("^[%a'%-]+") or ""
    for _,c in ipairs(out) do c.to=cur+#suffix end
    ASK.sugCache.key, ASK.sugCache.val = key, out
    return out
  end

  function ASK.suggestComputed(text, cur, opt)
    local I = build()
    local tail = text:sub(1, cur)
    local low = tail:lower()
    -- only suggest at the end of a word or after a space (mid-word cursor = no panel)
    local nextCh = text:sub(cur + 1, cur + 1)
    -- Mid-word completions replace the remainder of that word, too.
    local partial = low:match("[%a][%a'%-]*$") or ""
    local afterSpace = (low == "" or low:match("[%s,;:]$") ~= nil)
    if low:match("%d$") or low:match("[=%+%*/%^]$") then return {} end
    local words = tailWords(low)
    local fullLow = text:lower()
    local cands = {}
    local dom = opt.dom or domainGuess(low, fullLow)
    local hasNum = fullLow:find("%d") ~= nil
    local startOfPart = partial ~= "" and (cur - #partial)

    -- intent of the sentence so far
    local qWords = words
    local predict = low:find("what happens") or low:find("effect") or low:find("what if") or low:find("how does")
    local ments, events, bare, els = lastState(qWords)

    -- A. nothing typed yet, or a short first word: starters
    if #words <= 1 and not hasNum then
      for _, s in ipairs(STARTERS) do
        if partial == "" and low == "" or (partial ~= "" and s:sub(1, #partial) == partial and #partial < #s) then
          local sc = (STARTW[s] or 4) + recency((s:gsub("%s+$", ""))) - (#partial == 0 and 1 or 0)
          pushCand(cands, { label = s:gsub("%s+$", ""), ins = s, from = (partial ~= "") and (cur - #partial + 1) or (cur + 1), sc = sc, kind = "starter" })
        end
      end
    end

    -- B. after "what happens to" / "effect on": effects (targets) followed by "if"
    do
      local pw = partial
      local head = low:sub(1, #low - #pw)
      local isTo = head:match("happens to%s+$") or head:match("effects? on%s+$") or head:match("impact on%s+$") or head:match("what happens to the%s+$") or head:match("effects? of .- on%s+$")
      if isTo then
        local weights = {}
        for e, list in pairs(MEAN.FROM) do
          local w = 0
          for _, r in ipairs(list) do w = w + r.pop end
          weights[e] = w
        end
        for id, w in pairs(weights) do
          local e = VOC.by[id]
          if e and id ~= "fxv" or id == "fxv" then
            e = VOC.by[id]
            local nm = e.name
            if pw == "" or nm:sub(1, #pw) == pw or (nm:find(" " .. pw, 1, true)) then
              local sc = 5 + math.min(4, w / 3) + recency(nm) + ((dom and e.dom == dom) and 2 or 0)
              pushCand(cands, { label = nm .. " if", ins = nm .. " if ", from = (pw ~= "") and (cur - #pw + 1) or (cur + 1), sc = sc, kind = "target" })
            end
          end
        end
      end
    end

    -- C. inside a condition ("... if" / "... and"): causes of the target, with a direction
    do
      local condAt
      for p, e in ipairs(els) do if e.t == "c" then condAt = p end end
      local atClauseStart = false
      local lastEl = els[#els]
      if partial ~= "" then lastEl = els[#els - 1] end
      -- the word before the (partial) word decides whether a NEW cause may start here
      local prevWord = words[#words - ((partial ~= "") and 1 or 0)]
      if prevWord and (CONDW[prevWord] or prevWord == "and" or prevWord == "while" or prevWord == "but" or prevWord == "if" or prevWord == "when") then atClauseStart = true end
      if afterSpace and #words > 0 and (CONDW[words[#words]] or words[#words] == "and" or words[#words] == "while") then atClauseStart = true end
      if condAt and atClauseStart then
        local target
        for _, b in ipairs(bare) do if b.el < condAt then target = b.id end end
        if target then
          local used = {}
          for _, ev in ipairs(events) do used[ev.id] = true end
          local rels = MEAN.FROM[target] or {}
          for _, r in ipairs(rels) do
            local ce = VOC.by[r.c]
            if ce and not used[r.c] then
              local nm = ce.name
              for _, d in ipairs({ { "increases", 0 }, { "decreases", -1.2 } }) do
                local phrase = "the " .. nm .. " " .. d[1]
                local pw = partial
                local ok = (pw == "") or phrase:sub(1, #pw) == pw or phrase:sub(5, 4 + #pw) == pw
                if ok then
                  local sc = 6 + r.pop * 0.9 + d[2] + recency(nm) + ((dom and ce.dom == dom) and 1 or 0)
                  local from = (pw ~= "") and (cur - #pw + 1) or (cur + 1)
                  pushCand(cands, { label = phrase, ins = phrase, from = from, sc = sc, kind = "cause" })
                end
              end
            end
          end
        end
      end
    end

    -- D. after a concept with no direction yet: direction phrases
    local expectDir = false
    do
      local lastM, lastD
      if #els > 0 then
        local idx = #els
        if partial ~= "" then idx = idx - 1 end
        while idx >= 1 and (els[idx].t == "f") do idx = idx - 1 end
        if idx >= 1 and els[idx].t == "m" then
          local mel = idx
          local hasDir = false
          for _, ev in ipairs(events) do if ev.mel == mel then hasDir = true end end
          if not hasDir and (low:find("if") or low:find("when") or low:find("suppose") or low:find("true") or low:find("why")) then
            expectDir = true
            for _, d in ipairs({ { "increases", 0 }, { "decreases", -0.6 }, { "does not increase", -1.5 }, { "rises", -1.2 }, { "falls", -1.8 } }) do
              local pw = partial
              if pw == "" or d[1]:sub(1, #pw) == pw then
                local sc = 5.5 + d[2] + recency(d[1])
                pushCand(cands, { label = d[1], ins = d[1], from = (pw ~= "") and (cur - #pw + 1) or (cur + 1), sc = sc, kind = "dir" })
              end
            end
          end
        end
      end
    end

    -- E. compact input: targets and missing inputs
    do
      local compact = hasNum and (fullLow:find("%f[%a]mb") or fullLow:find("%f[%a]cr") or fullLow:find("%f[%a]rr") or fullLow:find("=")) and true or false
      local addFind = false
      local pw = partial
      local prevW = words[#words - ((pw ~= "") and 1 or 0)]
      if dom and (compact or hasNum) and (afterSpace or pw ~= "") then
        local D = ENG.dom[dom]
        local given = {}
        local before = low:sub(1, #low - #pw)
        for w in before:gmatch("[%a][%w_]*") do
          local en = VOC.short[w:gsub("%d+.*$", "")]
          if en and en.var then given[en.var] = true end
          local hit = w:lower()
          for _, v in ipairs(D.vars) do if v.name:lower() == hit then given[v.name] = true end end
        end
        local hasFind = fullLow:find("%f[%a]find%f[%A]") or fullLow:find("%f[%a]calc") or fullLow:find("%f[%a]compute")
        if prevW == "find" or prevW == "calculate" or prevW == "compute" or prevW == "calc" then
          -- targets: variables not yet given, quick alias first
          local n = 0
          for _, v in ipairs(D.vars) do
            if not given[v.name] and n < 6 then
              n = n + 1
              local en
              for _, e in ipairs(VOC.list) do if e.dom == dom and e.var == v.name then en = e end end
              local alias = en and en.short and en.short[1] or v.name
              if pw == "" or alias:sub(1, #pw) == pw then
                local sc = 4.2 - n * 0.35 + ((en and 1.2) or 0) + recency(alias)
                pushCand(cands, { label = alias .. (en and (" (" .. en.name .. ")") or ""), ins = alias, from = (pw ~= "") and (cur - #pw + 1) or (cur + 1), sc = sc, kind = "find" })
              end
            end
          end
        elseif afterSpace and not hasFind then
          -- missing inputs of this topic (quick aliases), then "find"
          local MISS = { money = { "mb", "cr", "rr" } }
          local list = MISS[dom]
          if list then
            for k, a in ipairs(list) do
              local en = VOC.short[a]
              if en and not given[en.var] then
                pushCand(cands, { label = a .. " (" .. en.name .. ")", ins = a, from = cur + 1, sc = 5 - k * 0.4 + recency(a), kind = "input" })
              end
            end
          end
          pushCand(cands, { label = "find", ins = "find ", from = cur + 1, sc = 3.4 + (dom == "money" and 0 or 0), kind = "find" })
        end
      end
    end

    -- F. word / phrase completion (any position)
    if #partial >= 2 or (#partial >= 1 and #words >= 2) then
      local span = math.min(3, #words)
      local foundK = false
      for k = span, 1, -1 do
        if foundK then break end
        local pref = table.concat(words, " ", #words - k + 1, #words)
        local bucket = I.by2[pref:sub(1, 2)]
        if #pref == 1 then
          bucket = I.by1 and I.by1[pref]
          if not bucket then
            I.by1 = I.by1 or {}
            bucket = {}
            for key, list in pairs(I.by2) do
              if key:sub(1, 1) == pref then for _, e in ipairs(list) do bucket[#bucket + 1] = e end end
            end
            I.by1[pref] = bucket
          end
        end
        if bucket then
          local from = cur - #pref + 1
          -- the start of the k-th last word in the real text
          local pos = #tail
          local cnt = 0
          local p = #tail - #partial
          local wstart = #tail - #partial + 1
          local sofar = 1
          while sofar < k do
            local before = tail:sub(1, wstart - 1):gsub("%s+$", "")
            local s2 = before:match("[%a][%a'%-]*$")
            if not s2 then break end
            wstart = #before - #s2 + 1
            sofar = sofar + 1
          end
          if sofar == k then
            for _, e in ipairs(bucket) do
              if #e.t > #pref and e.t:sub(1, #pref) == pref then
                local rest = #e.t - #pref
                local sc = 3 + e.w + k * 0.9 - rest * 0.04 + recency(e.t) + ((dom and e.dom == dom) and 2 or 0) + ((e.kind == "gloss") and -0.8 or 0)
                if predict and e.dom == nil then sc = sc - 0.2 end
                if expectDir then sc = sc - 4 end
                foundK = true
                pushCand(cands, { label = e.t, ins = e.t .. " ", from = wstart, sc = sc, kind = "term" })
              end
            end
          end
        end
      end
    end

    -- rank: score minus a small cost for the presses needed to reach the candidate
    table.sort(cands, function(a, b) if a.sc ~= b.sc then return a.sc > b.sc end return a.ins < b.ins end)
    local out = {}
    for i, c in ipairs(cands) do
      if #out < CAP then
        local inserted = #c.ins - (cur - c.from + 1)
        c.saved = inserted - 1 - #out          -- chars typed avoided, minus TAB and the DOWN presses to reach it
        -- do not offer something that saves nothing and is not a phrase
        if c.saved >= 1 or c.kind == "dir" or c.kind == "cause" or c.kind == "target" or c.kind == "input" or c.kind == "find" then
          out[#out + 1] = c
        end
      end
    end
    return out
  end

  -- accept: replace only the relevant span ------------------------------------------------------------------------------------------------------------
  function ASK.acceptSug(text, cur, s)
    local from = math.max(1, s.from)
    local new = text:sub(1, from - 1) .. s.ins .. text:sub((s.to or cur) + 1)
    ASK.noteUse((s.label:gsub(" %(.*$", "")))
    ASK.sugCache.key = nil
    return new, from - 1 + #s.ins
  end
end
ASK.examples = {
  "mb100 cr20 rr10 find ms",
  "rr up effect ms",
  "define mm",
  "ms up sr vs lr",
  "BASE = 2.4 trillion, cu = 0.15, res = 0.18. Find M, deposits and currency",
  "M = 6000000, CU = 2000000, res = 0.25. Find deposits, reserves, base and the multiplier",
  "Md/P = 500 + 0.2Y - 1000i, P = 100, Y = 1000, i = 0.1. Find real and nominal money demand and velocity",
  "income elasticity 0.6, interest elasticity 0, M grows 8%, Y grows 4%. Find inflation",
  "P rises 5%, Y rises 3%, M falls 1%. Percentage change in velocity?",
  "Qd = 75 - 10e, Qs = 45 + 10e. Find e and quantity. What if Qs = 45 + 5e?",
  "Qd = 210 - 5e, Qs = 10 + 5e, peg at 25. Buy or sell?",
  "inflation 15% in Turkey and 0.6% in the US. PPP change of the lira in dollars?",
  "Big Mac: 500 yen in Japan, 5 euro in France, 120 yen per euro. RER of the yen?",
  "Ybar = 100, AD = 200 - 2P, AD1 = 180 - 2P. Short and long run?",
  "Ybar = 100, AD = 20 + 2(M/P), Y = Ybar + 2(P - Pe), M = 1000 to 1200, unanticipated. First period?",
  "pi = pie - 2(u - ubar), ubar = .05, pie = .03, u = .03. Find pi",
  "C = 188 + .48Y - 200r, I = 300 - 300r, G = 152, NX = 150 - .08Y - 500r, L = .5Y - 200r, M = 924, Ybar = 1000. Long run?",
  "AD Y = 300 + 30M/P, Pt+1 = Pt + 0.02(Yt - Ybar), Ybar = 500, P = 6, M rises from 40 to 50. Path for 3 periods",
  "Y = A(100N - 0.5N^2), MPN = A(100 - N), Ns = 45 + 0.1w, A rises from 1 to 1.1. Find Y, N, w",
  "Cd = 300 + .5Y - 200r, Id = 200 - 300r, G = 100, NX = 150 - .1Y - .5R, R = 20 + 600r, Ybar = 900. Find r, R, C, I, NX",
  "etaY 0.5, etai -0.1, Y = 100, r = 0.1, M constant. r rises to 0.11. What Y keeps P constant?",
  "Spending 2000 a month, 4 bank trips a month. Average cash holding?",
  "Frankfurt: 1 franc = 0.9 euros. Zurich: 1 franc = 0.91 euros. How to arbitrage?",
  "forward rate 5 reals per dollar, expected spot rate in one year 5.1. How to speculate?",
  "gM=5% gY=3% etaY=.5 gP",
  "what happens to net exports if domestic income rises?",
  "what happens to velocity if the interest rate rises?",
  "true or false: an increase in the money supply raises output in the long run",
  "true or false: PPP implies a constant real exchange rate",
  "what is the J-curve?",
  "?",
}


----------------------------------------------------------------------
-- 7. APPLICATION STATE, NAVIGATION, FORMS
----------------------------------------------------------------------
local ASKX = {}
local PAINT = {}
local APP = {
  scr = "home", stack = {},
  homeSel = 1,
  doc = nil, tocSel = 1, tocTop = 1,
  docView = newView(), resView = newView(), glView = newView(),
  listKind = "solve", listSel = { solve = 1, graph = 1 }, listTop = { solve = 1, graph = 1 },
  tool = nil, forms = {}, plot = nil, sheets = {}, sheet = nil,
  glSel = 1, glTop = 1,
  ask = { text = "", cur = 0, top = 1, dom = nil, exi = 0, hist = {}, hpos = 0, focus = "edit", sug = {}, sel = 1, bar = 1,
          menu = nil, saved = {}, draft = nil, cleared = nil, msg = nil },
  openers = nil, resFoot = nil, errmsg = nil,
}

local HOME = {
  { key = "A", badge = "ASK", title = "Ask / Solve anything", sub = "type a question or numbers", color = "solve", go = "@ask" },
  { key = "1", badge = "SOLVE", title = "Solvers", sub = "sheets for every topic + labs", color = "solve", go = "@solve" },
  { key = "2", badge = "GRAPH", title = "Graphs", sub = "AD-AS, FX, goods + money", color = "graph", go = "@graph" },
  { key = "3", badge = "NOTES", title = "All course notes", sub = "Ch 9-12, facts, definitions", color = "ch1", go = "allnotes" },
  { key = "4", badge = "FIND", title = "Search notes", sub = "find words, browse every match", color = "ch2", go = "@notesfind" },
  { key = "8", badge = "GUIDE", title = "Problem Guide", sub = "which tool, which steps", color = "guide", go = "guide" },
  { key = "9", badge = "A-Z", title = "Glossary", sub = "terms linked to notes", color = "gloss", go = "@gloss" },
  { key = "F", badge = "FIND", title = "Which solver?", sub = "list variables, get the tool", color = "solve", go = "@find" },
  { key = "Q", badge = "REF", title = "Mix-ups", sub = "rules, causes, wording", color = "ref", go = "qc" },
  { key = "R", badge = "SRC", title = "Sources and log", sub = "what is incorporated", color = "ref", go = "sources" },
  { key = "C", badge = "CHART", title = "Chart guide", sub = "how to read each graph", color = "graph", go = "charts" },
}

local NAV = {}

function NAV.push(scr)
  APP.stack[#APP.stack + 1] = APP.scr
  APP.scr = scr
end
function NAV.root(scr)
  APP.stack = { "home" }
  APP.scr = scr
end
function NAV.home()
  APP.stack = {}
  APP.scr = "home"
end
function NAV.back()
  local n = #APP.stack
  if n == 0 then APP.scr = "home" return end
  APP.scr = APP.stack[n]
  APP.stack[n] = nil
end

function NAV.openDoc(id, key, asRoot, toToc, item)
  local d = DOCBY[id]
  if not d then return end
  if APP.doc ~= d then
    APP.doc = d
    APP.tocSel, APP.tocTop = 1, 1
    local v = APP.docView
    v.items, v.rows, v.top = d.items, nil, 1
  end
  if asRoot then APP.stack = { "home" } else APP.stack[#APP.stack + 1] = APP.scr end
  if toToc then
    APP.scr = "toc"
  else
    if asRoot then APP.stack[#APP.stack + 1] = "toc" end
    APP.scr = "doc"
    if item then APP.docView.pend = item
    elseif key and d.keys[key] then APP.docView.pend = d.keys[key] end
  end
end

function NAV.go(target)
  if target == "@solve" or target == "@graph" then
    APP.listKind = (target == "@solve") and "solve" or "graph"
    NAV.root("list")
  elseif target == "@gloss" then
    NAV.root("gloss")
  elseif target == "@ask" then
    if APP.ask.finder then ASKX.setText("") end
    APP.ask.finder = false
    APP.ask.focus = "edit"; APP.ask.menu = nil; ASKX.refresh()
    NAV.root("ask")
  elseif target == "@find" then
    if not APP.ask.finder then ASKX.setText("") end
    APP.ask.finder = true
    APP.ask.focus = "edit"; APP.ask.menu = nil; ASKX.refresh()
    NAV.root("ask")
  else
    NAV.openDoc(target, nil, true, true)
  end
end

-- forms (labs and graphs) --------------------------------------------------
local FORM = {}

function FORM.state(tool)
  local st = APP.forms[tool.id]
  if not st then
    st = { mode = 1, focus = 1, vals = {}, ex = 0, err = nil, errKey = nil, top = 1, note = nil }
    APP.forms[tool.id] = st
    FORM.defaults(tool, st)
  end
  return st
end

function FORM.defaults(tool, st)
  for m = 1, #tool.modes do
    local fs = tool.modes[m].fields
    for i = 1, #fs do
      if fs[i].k and st.vals[fs[i].k] == nil then st.vals[fs[i].k] = fs[i].def or "" end
    end
  end
end

function FORM.focusables(mode)
  local t = {}
  for i = 1, #mode.fields do if mode.fields[i].k then t[#t + 1] = i end end
  return t
end

function FORM.move(tool, st, d)
  local fo = FORM.focusables(tool.modes[st.mode])
  st.focus = ((st.focus - 1 + d) % #fo) + 1
end

function FORM.setMode(tool, st, d)
  local n = #tool.modes
  if n < 2 then return end
  st.mode = ((st.mode - 1 + d) % n) + 1
  st.focus, st.top, st.err, st.errKey, st.note = 1, 1, nil, nil, nil
end

function FORM.focusKey(tool, st, key)
  for m = 1, #tool.modes do
    local fo = FORM.focusables(tool.modes[m])
    for j = 1, #fo do
      if tool.modes[m].fields[fo[j]].k == key then
        if m ~= st.mode then st.mode = m; st.top = 1 end
        st.focus = j
        return
      end
    end
  end
end

function FORM.loadExample(tool, st)
  local mode = tool.modes[st.mode]
  local exs = tool.examples or mode.examples
  if not exs or #exs == 0 then st.note = "No worked example stored for this mode." return end
  st.ex = (st.ex % #exs) + 1
  local ex = exs[st.ex]
  for k, val in pairs(ex) do if k ~= "title" then st.vals[k] = val end end
  st.err, st.errKey = nil, nil
  st.note = "Example " .. st.ex .. "/" .. #exs .. ": " .. ex.title
end

function FORM.reset(tool, st)
  st.vals = {}
  FORM.defaults(tool, st)
  st.focus, st.top, st.err, st.errKey, st.ex = 1, 1, nil, nil, 0
  st.note = "Form cleared."
end

function FORM.collect(tool, st)
  local v = {}
  local mode = tool.modes[st.mode]
  local fs = mode.fields
  for i = 1, #fs do
    local fd = fs[i]
    if fd.k then
      local x, perr = U.parse(st.vals[fd.k])
      if perr then return nil, "'" .. fd.l .. "' " .. perr .. ".", fd.k end
      if x == nil and not fd.opt then return nil, "'" .. fd.l .. "' is required.", fd.k end
      if x ~= nil then
        if fd.pos and x <= 0 then return nil, "'" .. fd.l .. "' must be greater than 0.", fd.k end
        if fd.nn and x < 0 then return nil, "'" .. fd.l .. "' cannot be negative.", fd.k end
      end
      v[fd.k] = x
    end
  end
  return v
end

function FORM.submit(tool, st)
  st.err, st.errKey, st.note = nil, nil, nil
  local v, msg, key = FORM.collect(tool, st)
  if not v then
    st.err, st.errKey = msg, key
    FORM.focusKey(tool, st, key)
    return
  end
  local mode = tool.modes[st.mode]
  if mode.prep then
    local m, e, ek = mode.prep(v)
    if not m then st.err, st.errKey = e, ek; if ek then FORM.focusKey(tool, st, ek) end return end
    APP.plot = m
    NAV.push("plot")
    return
  end
  local R = newR()
  local fn = tool.compute or mode.compute
  local e, ek = fn(v, R)
  if e then
    st.err, st.errKey = e, ek
    if ek then FORM.focusKey(tool, st, ek) end
    return
  end
  local rv = APP.resView
  rv.items, rv.rows, rv.top = R.items, nil, 1
  APP.openers, APP.resFoot, APP.resHasDet = nil, nil, false
  NAV.push("result")
end

-- sheets ---------------------------------------------------------------------
local SHX = {}

function SHX.state(domId)
  local st = APP.sheets[domId]
  if not st then st = SHEET.new(domId); APP.sheets[domId] = st end
  return st
end

function SHX.cell(st)
  local D = ENG.dom[st.dom]
  local v = D.vars[st.sel]
  return (st.col == 1) and st.A or st.B, v
end

function SHX.submit(st)
  st.err, st.note = nil, nil
  local R = newR()
  local e, key = SHEET.solve(st, R)
  if e then
    st.err = e
    if key then
      local D = ENG.dom[st.dom]
      for i, v in ipairs(D.vars) do if v.name == key then st.sel = i end end
    end
    return
  end
  local rv = APP.resView
  rv.items, rv.rows, rv.top = R.items, nil, 1
  APP.openers, APP.resFoot, APP.resHasDet = nil, nil, false
  APP.tool = { title = ENG.dom[st.dom].title }
  NAV.push("result")
end

-- ask ---------------------------------------------------------------------------
local FIND = {}

function ASKX.setItems(all)
  local rv = APP.resView
  local hasDet = false
  for _, it in ipairs(all) do if it.det then hasDet = true end end
  APP.resAll, APP.resHasDet, APP.resShowDet = all, hasDet, false
  local shown = {}
  for _, it in ipairs(all) do if not it.det then shown[#shown + 1] = it end end
  rv.items, rv.rows, rv.top = shown, nil, 1
end

function ASKX.toggleDet()
  if not APP.resHasDet then return end
  APP.resShowDet = not APP.resShowDet
  local rv = APP.resView
  local shown = {}
  for _, it in ipairs(APP.resAll) do
    if APP.resShowDet or not it.det then shown[#shown + 1] = it end
  end
  rv.items, rv.rows = shown, nil
  if APP.resShowDet then
    for i, it in ipairs(shown) do if it.det then rv.pend = i break end end
  else
    rv.top = 1
  end
end

function ASKX.footer2(openers, finder)
  local parts = {}
  if openers then
    for i, op in ipairs(openers) do
      if i <= 9 then parts[#parts + 1] = i .. " " .. (op.tool and "sheet" or "notes") end
    end
  end
  local s = table.concat(parts, "  ")
  if not finder and APP.resHasDet then s = s .. (s ~= "" and " | " or "") .. "D how read" end
  return (s ~= "" and (s .. " | ") or "") .. (finder and "ESC edit" or "N new L base | W work B brief C cmp U undo | ESC")
end

-- the editor: text + cursor + suggestion panel + menu bar -----------------------------------------------------------------------
ASKX.CAP = 1500
local BARITEMS = { "History", "Examples", "Saved", "Topic", "Actions" }
function ASKX.barItems()
  if APP.ask.finder then return { "History", "Examples" } end
  return BARITEMS
end

function ASKX.refresh()
  local a = APP.ask
  if a.cur > #a.text then a.cur = #a.text end
  if a.cur < 0 then a.cur = 0 end
  a.msg = nil
  if a.finder then a.sug = {} else a.sug = ASK.suggestions(a.text, a.cur, { dom = a.dom }) end
  if a.sel > #a.sug then a.sel = 1 end
  if #a.sug == 0 and a.focus == "sug" then a.focus = "edit" end
end

function ASKX.setText(s, cur)
  local a = APP.ask
  s = ASK.sanitize(s)
  a.text = s
  a.cur = math.min(cur or #s, #s)
  a.focus = "edit"
  a.sel = 1
  a.lay = nil
  ASKX.refresh()
end

function ASKX.insert(str)
  local a = APP.ask
  str = ASK.sanitize(str)
  if str == "" then return end
  if a.focus ~= "edit" then a.focus = "edit" end
  local s, c = ASK.insertAt(a.text, a.cur, str, ASKX.CAP)
  a.text, a.cur, a.sel, a.lay = s, c, 1, nil
  ASKX.refresh()
end

function ASKX.backspace()
  local a = APP.ask
  if a.focus ~= "edit" then a.focus = "edit" end
  local s, c = ASK.deleteBefore(a.text, a.cur)
  a.text, a.cur, a.sel, a.lay = s, c, 1, nil
  ASKX.refresh()
end

function ASKX.clear()
  local a = APP.ask
  if a.text ~= "" then a.cleared = a.text end
  a.text, a.cur, a.sel, a.lay, a.focus = "", 0, 1, nil, "edit"
  ASKX.refresh()
end

function ASKX.move(dir)
  local a = APP.ask
  a.focus = "edit"
  if dir < 0 then a.cur = ASK.stepL(a.text, a.cur) else a.cur = ASK.stepR(a.text, a.cur) end
  ASKX.refresh()
end

-- wrapped lines: break after a space when one is near the end of the row (lines stay contiguous so cursor maths is exact)
function ASKX.wrap(gc, s, maxW)
  local lines = {}
  local n = #s
  if n == 0 then lines[1] = { a = 1, b = 0 } return lines end
  local a = 1
  local guess = 20
  while a <= n do
    local b = math.min(n, a + guess - 1)
    if U.tw(gc, s:sub(a, b)) > maxW then
      while b > a and U.tw(gc, s:sub(a, b)) > maxW do b = b - 1 end
    else
      while b < n and U.tw(gc, s:sub(a, b + 1)) <= maxW do b = b + 1 end
    end
    if b < n then
      local k = b
      while k > a and k > b - 14 and s:sub(k, k) ~= " " do k = k - 1 end
      if k > a and s:sub(k, k) == " " then b = k end
    end
    if b < a then b = a end
    lines[#lines + 1] = { a = a, b = b }
    guess = math.max(8, b - a + 1)
    a = b + 1
  end
  return lines
end

-- which wrapped line holds the cursor (the caret sits before character cur+1)
function ASKX.cursorLine(lines, cur)
  local pos = cur + 1
  for i, l in ipairs(lines) do
    local nxt = lines[i + 1]
    if pos >= l.a and (pos <= l.b or (pos == l.b + 1 and not nxt)) then return i end
    if pos == l.b + 1 and nxt and nxt.a == pos then return i + 1 end
  end
  return #lines
end

-- UP / DOWN inside the text: returns false when the cursor is already on the first / last line
function ASKX.vmove(dir)
  local a = APP.ask
  local lines = a.lay
  if not lines or #lines == 0 then
    lines = {}
    local n, p = #a.text, 1
    while p <= n do lines[#lines + 1] = { a = p, b = math.min(n, p + 41) }; p = p + 42 end
    if #lines == 0 then lines[1] = { a = 1, b = 0 } end
  end
  local li = ASKX.cursorLine(lines, a.cur)
  local col = a.cur - (lines[li].a - 1)
  local ti = li + dir
  if ti < 1 or ti > #lines then return false end
  local t = lines[ti]
  a.cur = math.min(t.b, t.a - 1 + col)
  if ti == #lines and a.cur < t.a - 1 then a.cur = t.a - 1 end
  ASKX.refresh()
  return true
end

function ASKX.accept()
  local a = APP.ask
  local s = a.sug[a.sel]
  if not s then a.msg = "no suggestion here"; return false end
  local t, c = ASK.acceptSug(a.text, a.cur, s)
  if #t > ASKX.CAP then return false end
  a.text, a.cur, a.sel, a.lay, a.focus = t, c, 1, nil, "edit"
  ASKX.refresh()
  return true
end

-- DOWN from the text: move the highlight into the panel (the first DOWN already moves to the second choice)
function ASKX.sugDown()
  local a = APP.ask
  if #a.sug == 0 then return false end
  if a.focus ~= "sug" then
    a.focus = "sug"
    a.sel = 1
  elseif a.sel < #a.sug then a.sel = a.sel + 1 end
  return true
end
function ASKX.sugUp()
  local a = APP.ask
  if a.sel > 1 then a.sel = a.sel - 1
  else a.focus = "edit" end
end

-- menu: history, examples, saved questions, topic -------------------------------------------------------------------------------
function ASKX.openMenu(kind)
  local a = APP.ask
  local items = {}
  if a.text:find("%S") and not a.browsing then a.draft, a.draftCur = a.text, a.cur end       -- the unsent draft survives every menu
  if kind == "History" then
    if a.draft and a.draft ~= a.text then items[#items + 1] = { label = "[draft] " .. a.draft, text = a.draft, cur = a.draftCur } end
    for i = #a.hist, 1, -1 do items[#items + 1] = { label = a.hist[i], text = a.hist[i] } end
    if a.cleared and a.cleared ~= a.text then items[#items + 1] = { label = "[cleared] " .. a.cleared, text = a.cleared } end
  elseif kind == "Examples" then
    local ex = a.finder and FIND.examples or ASK.examples
    for _, e in ipairs(ex) do items[#items + 1] = { label = e, text = e } end
  elseif kind == "Saved" then
    if a.text:find("%S") then items[#items + 1] = { label = "+ save the question being typed", save = true } end
    for i, q in ipairs(a.saved) do items[#items + 1] = { label = q, text = q, savedIdx = i } end
  elseif kind == "Actions" then
    for _,cmd in ipairs({"why", "show work", "just answer", "normal", "compare with baseline", "baseline", "undo", "what stays unchanged", "new problem"}) do
      items[#items+1]={label=cmd, action=cmd}
    end
  elseif kind == "Topic" then
    items[#items + 1] = { label = "Automatic topic", dom = false }
    for _, D in ipairs(ENG.domList) do items[#items + 1] = { label = D.title, dom = D.id } end
  end
  if #items == 0 then
    items[1] = { label = (kind == "Saved") and "(nothing saved yet - type a question, then Saved > save)" or "(empty)", none = true }
  end
  a.menu = { kind = kind, items = items, sel = 1, top = 1 }
  if kind == "Topic" then
    for i, it in ipairs(items) do if (it.dom or nil) == a.dom and not (it.dom == false and a.dom) then a.menu.sel = i end end
  end
  a.focus = "menu"
end

function ASKX.closeMenu()
  local a = APP.ask
  a.menu = nil
  a.focus = "edit"
end

function ASKX.menuMove(d)
  local m = APP.ask.menu
  m.sel = U.clamp(m.sel + d, 1, #m.items)
end

function ASKX.persist()
  if not (var and var.store) then return end
  pcall(function() var.store("econ352q", table.concat(APP.ask.saved, "\n")) end)
end
function ASKX.load()
  if not (var and var.recall) then return end
  pcall(function()
    local s = var.recall("econ352q")
    if type(s) == "string" then
      for line in (s .. "\n"):gmatch("([^\n]*)\n") do
        if line:find("%S") and #APP.ask.saved < 20 then APP.ask.saved[#APP.ask.saved + 1] = line end
      end
    end
  end)
end

function ASKX.menuChoose()
  local a = APP.ask
  local m = a.menu
  local it = m.items[m.sel]
  if not it or it.none then ASKX.closeMenu() return end
  if it.action then
    ASKX.closeMenu()
    ASKX.runAction(it.action)
    return
  end
  if it.save then
    if #a.saved < 20 then
      local dup = false
      for _, q in ipairs(a.saved) do if q == a.text then dup = true end end
      if not dup then a.saved[#a.saved + 1] = a.text; ASKX.persist() end
    end
    a.msg = "saved"
    ASKX.closeMenu()
    return
  end
  if it.dom ~= nil then
    a.dom = it.dom or nil
    ASKX.closeMenu()
    ASKX.refresh()
    return
  end
  if it.text then
    ASKX.closeMenu()
    ASKX.setText(it.text, it.cur)
    a.browsing = true
  end
end

function ASKX.menuDelete()
  local a = APP.ask
  local m = a.menu
  if not m or m.kind ~= "Saved" then return end
  local it = m.items[m.sel]
  if it and it.savedIdx then
    table.remove(a.saved, it.savedIdx)
    ASKX.persist()
    ASKX.openMenu("Saved")
  end
end

function ASKX.footer()
  local a = APP.ask
  if a.focus == "menu" then return "UP/DN choose | ENTER pick | ESC close" .. ((a.menu and a.menu.kind == "Saved") and " | DEL remove" or "") end
  if a.focus == "bar" then return "LEFT/RIGHT choose | ENTER open | DOWN text | ESC back" end
  if a.focus == "sug" then return "UP/DN pick | TAB accept | ENTER answer | ESC text" end
  if a.finder then return "ENTER rank | </> cursor | DEL | UP menu | ESC" end
  if #a.sug > 0 then return "Shift-TAB mode | TAB accept | DOWN list | ENTER answer | UP menu" end
  return "Shift-TAB mode | ENTER answer | </> cursor | UP menu | ? help"
end

function ASKX.requestMode(mode)
  APP.modeChoice=mode
  NAV.push("askmode")
end

function PAINT.askmode(gc)
  U.setc(gc,COL.paper);gc:fillRect(0,0,SW,SH)
  local mode=APP.modeChoice or "new"
  local y=U.header(gc,"ASK","Confirm input mode","",COL.solve)+8
  U.font(gc,"b",10);U.setc(gc,COL.ink)
  U.text(gc,mode=="new" and "New problem" or "Use original baseline",8,y);y=y+MET.hh+6
  U.font(gc,"r",9)
  local text
  if mode=="new" then text="Your next fresh question uses only its own inputs. Explicit same / why follow-ups still work."
  elseif not ASK.session.baseline then text="No baseline is available yet. Solve an original problem first."
  else text="Changes will reuse the original baseline inputs. Your draft is kept. "..(ASK.baselineSummary() or "") end
  local lines={};U.wrap(gc,text,SW-20,lines)
  for i=1,math.min(#lines,math.floor((SH-y-MET.hs-25)/MET.hb)) do U.text(gc,lines[i],8,y+(i-1)*MET.hb) end
  U.setc(gc,COL.solve);U.font(gc,"r",7)
  U.text(gc,"Enter confirm | Left/Right switch | Esc cancel",8,SH-MET.hs-8)
end

function ASKX.runAction(cmd)
  if cmd=="new problem" or cmd=="baseline" then ASKX.requestMode(cmd=="baseline" and "baseline" or "new");return end
  local R,op=ASK.answer(cmd,APP.ask.dom)
  ASKX.setItems(R.items)
  APP.openers=op
  APP.resFoot=ASKX.footer2(op,false)
  APP.tool={title="Answer"}
  if APP.scr~="result" then NAV.push("result") end
end

function ASKX.submit()
  local a = APP.ask
  if a.text:gsub("%s", "") == "" then return end
  if a.hist[#a.hist] ~= a.text then a.hist[#a.hist + 1] = a.text; if #a.hist > 12 then table.remove(a.hist, 1) end end
  a.hpos = 0
  a.draft, a.browsing = nil, nil
  ASK.noteText(a.text)
  local R, openers
  if a.finder then R, openers = FIND.rank(a.text) else R, openers = ASK.uiAnswer(a.text, a.dom) end
  ASKX.setItems(R.items)
  APP.openers = openers
  APP.resFoot = ASKX.footer2(openers, a.finder)
  APP.tool = { title = a.finder and "Which solver?" or "Answer" }
  NAV.push("result")
end

-- glossary navigation
local GLX = { letters = {}, first = {} }
function GLX.init()
  GLX.letters, GLX.first = {}, {}
  for i = 1, #GL do
    local c = GL[i].t:sub(1, 1):upper()
    if not GLX.first[c] then GLX.first[c] = i; GLX.letters[#GLX.letters + 1] = c end
  end
end

function GLX.jumpLetter(dir)
  local cur = GL[APP.glSel].t:sub(1, 1):upper()
  local idx = 1
  for i = 1, #GLX.letters do if GLX.letters[i] == cur then idx = i end end
  idx = U.clamp(idx + dir, 1, #GLX.letters)
  APP.glSel = GLX.first[GLX.letters[idx]]
end

function GLX.openCard()
  local g = GL[APP.glSel]
  local d = DOCBY[g.doc]
  local where = d.title
  local idx = d.keys[g.key]
  if idx then where = where .. " > " .. d.items[idx].s end
  local items = {
    { k = "card", s = g.t },
    { k = "p", s = d.badge .. ": " .. d.title },
    { k = "ans", s = g.d },
    { k = "p", s = "Related: " .. g.r },
    { k = "k", s = "ENTER opens the full explanation: " .. where },
  }
  local v = APP.glView
  v.items, v.rows, v.top = items, nil, 1
  NAV.push("gcard")
end
----------------------------------------------------------------------
-- 6d. FINDER: list the variables you have + the one you want -> ranked solvers
----------------------------------------------------------------------
FIND.examples = {
  "BASE cu res  find M",
  "Y P i L0 LY Li  find Md",
  "gM gY etaY  find gP",
  "Da Db Sa Sb  find e",
  "Da Db Sa Sb ep  find IV",
  "e P Pf  find RER",
  "pi pif  find ge",
  "Ybar a b  find P",
  "pie u ubar  find pi",
  "c0 cY cr i0 ir G M Ybar  find r",
}

local function words(s)
  local out = {}
  for w in s:gmatch("[%w_%.]+") do out[#out + 1] = w end
  return out
end

function FIND.rank(text)
  local R = newR()
  local op = {}
  local low = text:gsub("find", " | "):gsub("%?", " ")
  local gp, tp = low:match("^(.-)|(.*)$")
  gp = gp or low
  tp = tp or ""
  local gw, tw = words(gp), words(tp)
  local cands = {}
  for _, D in ipairs(ENG.domList) do
    local gset, tset, hit, thit = {}, {}, 0, 0
    for _, w in ipairs(gw) do
      local nmv = D.alias[w:lower()] or (D.by[w] and w)
      if nmv then gset[nmv] = 1; hit = hit + 1 end
    end
    for _, w in ipairs(tw) do
      local nmv = D.alias[w:lower()] or (D.by[w] and w)
      if nmv then tset[nmv] = 1; thit = thit + 1 end
    end
    if hit + thit > 0 then
      local sc = hit * 2 + thit * 3
      local need
      for tg in pairs(tset) do
        local sug = ENG.suggest(D.id, gset, tg)
        if #sug > 0 then need = { target = tg, list = sug } end
      end
      if need then sc = sc - 1 end
      cands[#cands + 1] = { D = D, sc = sc, gset = gset, tset = tset, need = need, hit = hit, thit = thit }
    end
  end
  table.sort(cands, function(a, b) return a.sc > b.sc end)
  R.card("WHICH SOLVER?")
  local shown = 0
  for _, c in ipairs(cands) do
    if shown < 4 then
      shown = shown + 1
      R.b(c.D.title .. "  (" .. c.hit .. " of your variables, " .. c.thit .. " target)")
      if c.need then
        R.p("To get " .. c.need.target .. " it also needs one of: " .. table.concat(c.need.list, ", "))
      elseif c.thit > 0 then
        R.p("It can reach your target with these inputs.")
      end
      op[#op + 1] = { tool = { sheet = c.D.id } }
    end
  end
  if shown == 0 then R.w("No sheet matched those names. Use names such as BASE cu res, gM gY etaY, Da Db Sa Sb, e P Pf, or type the problem into Ask.") end
  R.k("Or type the whole problem into Ask: it picks the topic itself.")
  return R, op
end

----------------------------------------------------------------------
-- 6b. GRAPHS: diagrams you can push around with the arrow keys
--     each GR[kind] has spec(pm) -> plot description, key(pm, key), hint
----------------------------------------------------------------------
local GR = {}

-- plot description:  { i1, i2, xl, yl, x0,x1,y0,y1, curves={ {f=function(t) return x,y end, t0,t1, col, dash, lab} },
--                      segs={ {x1,y1,x2,y2,col,dash} }, pts={ {x,y,col,lab} } }
local function cy(fn, a, b, col, dash, lab)      -- y = fn(x)
  return { f = function(t) return t, fn(t) end, t0 = a, t1 = b, col = col, dash = dash, lab = lab }
end
local function cx(fn, a, b, col, dash, lab)      -- x = fn(y), y runs a..b
  return { f = function(t) return fn(t), t end, t0 = a, t1 = b, col = col, dash = dash, lab = lab }
end
local function pcnt(x) return x / 100 end

-- ---------- 1. AD - SRAS - LRAS (P on the vertical axis, Y on the horizontal) ----------------------------
-- AD: Y = a - b P (+ c M / P is not drawn; use the fixed-money form)   LRAS: Y = Ybar   SRAS: P fixed
GR.adas = {
  hint = "</> shift AD | UP/DN shift full-employment output (dashed = original)",
  spec = function(pm)
    local AD = function(P) return pm.a - pm.b * P end
    local Plr = (pm.a - pm.Yb) / pm.b
    local P0 = pm.P0
    local Ysr = AD(P0)
    local pmax = math.max(pm.a0 / pm.b, pm.a / pm.b, P0 * 1.6, Plr * 1.6) * 0.75
    local ymax = math.max(pm.a, pm.a0, pm.Yb * 1.5) * 1.02
    pmax = math.max(pmax, 1e-6)
    local sp = { xl = "Y", yl = "P", x0 = 0, x1 = ymax, y0 = 0, y1 = pmax, curves = {}, segs = {}, pts = {} }
    if pm.a ~= pm.a0 then sp.curves[#sp.curves + 1] = cy(function(Y) return (pm.a0 - Y) / pm.b end, 0, pm.a0, COL.faint, true) end
    if pm.Yb ~= pm.Yb0 then sp.segs[#sp.segs + 1] = { pm.Yb0, 0, pm.Yb0, pmax, COL.faint, true } end
    sp.curves[#sp.curves + 1] = cy(function(Y) return (pm.a - Y) / pm.b end, 0, pm.a, COL.ch1, false, "AD")
    sp.segs[#sp.segs + 1] = { pm.Yb, 0, pm.Yb, pmax, COL.ch3, false }
    sp.segs[#sp.segs + 1] = { 0, P0, ymax, P0, COL.ch2, false }
    sp.pts[#sp.pts + 1] = { x = Ysr, y = P0, col = COL.err, lab = "SR" }
    sp.pts[#sp.pts + 1] = { x = pm.Yb, y = Plr, col = COL.ink, lab = "LR" }
    sp.i1 = "SR (price fixed at " .. nm(P0) .. "): Y = " .. nm(Ysr) .. " (" .. (Ysr > pm.Yb + 1e-9 and "above" or (Ysr < pm.Yb - 1e-9 and "below" or "at")) .. " Ybar = " .. nm(pm.Yb) .. ")"
    sp.i2 = "LR: Y = " .. nm(pm.Yb) .. ", P = " .. nm(Plr) .. "   (AD: Y = " .. nm(pm.a) .. " - " .. nm(pm.b) .. "P)"
    return sp
  end,
  key = function(pm, key)
    local st = 0.04 * pm.Yb
    if key == "left" then pm.a = pm.a - st elseif key == "right" then pm.a = pm.a + st
    elseif key == "up" then pm.Yb = pm.Yb + st * 0.5 else pm.Yb = math.max(1, pm.Yb - st * 0.5) end
  end,
}

-- ---------- 2. foreign-currency market with an optional peg ----------------------------------------------
GR.fx = {
  hint = "</> shift demand | UP/DN shift supply (dashed = original)",
  spec = function(pm)
    local Dm = function(e) return pm.Da - pm.Db * e end
    local Sp = function(e) return pm.Sa + pm.Sb * e end
    local e = (pm.Da - pm.Sa) / (pm.Db + pm.Sb)
    local e0 = (pm.Da0 - pm.Sa0) / (pm.Db + pm.Sb)
    local emax = math.max(e, e0, pm.ep or 0, 0.1) * 2.0
    local qmax = math.max(Dm(0), Sp(emax), pm.Da0, 1) * 1.05
    local sp = { xl = "Q", yl = "e", x0 = 0, x1 = qmax, y0 = 0, y1 = emax, curves = {}, segs = {}, pts = {} }
    if pm.Da ~= pm.Da0 or pm.Sa ~= pm.Sa0 then
      sp.curves[#sp.curves + 1] = cx(function(ee) return pm.Da0 - pm.Db * ee end, 0, emax, COL.faint, true)
      sp.curves[#sp.curves + 1] = cx(function(ee) return pm.Sa0 + pm.Sb * ee end, 0, emax, COL.faint, true)
    end
    sp.curves[#sp.curves + 1] = cx(Dm, 0, emax, COL.ch1, false, "D")
    sp.curves[#sp.curves + 1] = cx(Sp, 0, emax, COL.ch3, false, "S")
    sp.pts[#sp.pts + 1] = { x = Dm(e), y = e, col = COL.err, lab = "eq" }
    sp.i1 = "e = " .. nm(e) .. "   Q = " .. nm(Dm(e)) .. ((pm.Da ~= pm.Da0 or pm.Sa ~= pm.Sa0) and (" (was e = " .. nm(e0) .. ")") or "")
    sp.i2 = "D: Q = " .. nm(pm.Da) .. " - " .. nm(pm.Db) .. "e    S: Q = " .. nm(pm.Sa) .. " + " .. nm(pm.Sb) .. "e"
    if pm.ep then
      local qd, qs = Dm(pm.ep), Sp(pm.ep)
      sp.segs[#sp.segs + 1] = { 0, pm.ep, qmax, pm.ep, COL.guide, false }
      sp.segs[#sp.segs + 1] = { math.min(qd, qs), pm.ep, math.max(qd, qs), pm.ep, COL.err, false }
      local xs = qs - qd
      sp.i2 = "peg e = " .. nm(pm.ep) .. ":  Qd = " .. nm(qd) .. ", Qs = " .. nm(qs) .. "  ->  central bank " ..
              (xs > 1e-9 and ("BUYS " .. nm(xs)) or (xs < -1e-9 and ("SELLS " .. nm(-xs)) or "does nothing")) .. " of the base currency"
    end
    return sp
  end,
  key = function(pm, key)
    local st = 0.03 * math.max(pm.Da0, 1)
    if key == "left" then pm.Da = pm.Da - st elseif key == "right" then pm.Da = pm.Da + st
    elseif key == "up" then pm.Sa = pm.Sa + st else pm.Sa = pm.Sa - st end
  end,
}

-- ---------- 3. goods market (IS) and money market (LM) in the (Y, r) plane -----------------------------------
GR.gml = {
  hint = "</> shift G | UP/DN shift M (dashed = original)",
  spec = function(pm)
    -- goods: Y = c0 + cY Y - cr r + i0 - ir r + G + x0 - xY Y - xr r   ->  r = (A + (cY - xY - 1) Y) / (cr + ir + xr)
    local den = pm.cr + pm.ir + pm.xr
    local function IS(Y, G) return (pm.c0 + pm.i0 + G + pm.x0 + (pm.cY - pm.xY - 1) * Y) / den end
    -- money: M/P = L0 + LY Y - Lr r  ->  r = (L0 + LY Y - M/P) / Lr
    local function LM(Y, M) return (pm.L0 + pm.LY * Y - M / pm.P) / pm.Lr end
    -- intersection of IS and LM
    local function eq(G, M)
      local a1, b1 = (pm.c0 + pm.i0 + G + pm.x0) / den, (pm.cY - pm.xY - 1) / den
      local a2, b2 = (pm.L0 - M / pm.P) / pm.Lr, pm.LY / pm.Lr
      local Y = (a2 - a1) / (b1 - b2)
      return Y, a1 + b1 * Y
    end
    local Y1, r1 = eq(pm.G, pm.M)
    local Y0, r0 = eq(pm.G0, pm.M0)
    local ymax = math.max(Y1, Y0, pm.Yb or 0, 1) * 1.5
    local rmin, rmax = 0, 0
    for _, Y in ipairs({ 0, ymax }) do
      for _, v in ipairs({ IS(Y, pm.G), LM(Y, pm.M), IS(Y, pm.G0), LM(Y, pm.M0) }) do
        if v > rmax then rmax = v end
        if v < rmin then rmin = v end
      end
    end
    rmax = math.max(rmax, r1 * 1.3, 0.05)
    local sp = { xl = "Y", yl = "r", x0 = 0, x1 = ymax, y0 = math.min(rmin, -0.0), y1 = rmax, curves = {}, segs = {}, pts = {} }
    if pm.G ~= pm.G0 then sp.curves[#sp.curves + 1] = cy(function(Y) return IS(Y, pm.G0) end, 0, ymax, COL.faint, true) end
    if pm.M ~= pm.M0 then sp.curves[#sp.curves + 1] = cy(function(Y) return LM(Y, pm.M0) end, 0, ymax, COL.faint, true) end
    sp.curves[#sp.curves + 1] = cy(function(Y) return IS(Y, pm.G) end, 0, ymax, COL.ch1, false, "goods")
    sp.curves[#sp.curves + 1] = cy(function(Y) return LM(Y, pm.M) end, 0, ymax, COL.ch3, false, "money")
    if pm.Yb then sp.segs[#sp.segs + 1] = { pm.Yb, sp.y0, pm.Yb, rmax, COL.guide, true } end
    sp.pts[#sp.pts + 1] = { x = Y1, y = r1, col = COL.err, lab = "eq" }
    sp.i1 = "price fixed at " .. nm(pm.P) .. ":  Y = " .. nm(Y1) .. "   r = " .. pd(r1)
    if pm.G ~= pm.G0 or pm.M ~= pm.M0 then
      sp.i2 = "was Y = " .. nm(Y0) .. ", r = " .. pd(r0) .. "  ->  Y " .. sgn(Y1 - Y0) .. ", r " .. sgn(r1 - r0)
    else
      sp.i2 = "goods market: r falls as Y rises; money market: r rises as Y rises" .. (pm.Yb and ("   (dashed vertical = Ybar " .. nm(pm.Yb) .. ")") or "")
    end
    return sp
  end,
  key = function(pm, key)
    local sG, sM = 0.04 * math.max(math.abs(pm.G0), 10), 0.04 * math.max(math.abs(pm.M0), 10)
    if key == "left" then pm.G = pm.G - sG elseif key == "right" then pm.G = pm.G + sG
    elseif key == "up" then pm.M = pm.M + sM else pm.M = math.max(1, pm.M - sM) end
  end,
}

-- ---------- 4. adjustment path: P(t+1) = P(t) + lam (Y(t) - Ybar),  Y(t) = A + c M / P(t) ------------------------
GR.path = {
  hint = "</> horizon | UP/DN money supply after the shock (dashed = Ybar)",
  spec = function(pm)
    local n = pm.N
    local P, Yv, Pv = pm.P0, {}, {}
    local ymin, ymax = pm.Yb, pm.Yb
    for t = 0, n do
      local Y = pm.A + pm.c * pm.M2 / P
      Pv[t], Yv[t] = P, Y
      if Y < ymin then ymin = Y end
      if Y > ymax then ymax = Y end
      P = P + pm.lam * (Y - pm.Yb)
    end
    local pad = (ymax - ymin) * 0.15 + 1e-9
    local sp = { xl = "t", yl = "Y", x0 = 0, x1 = n, y0 = ymin - pad, y1 = ymax + pad, curves = {}, segs = {}, pts = {} }
    sp.curves[#sp.curves + 1] = { f = function(t) local i = math.floor(t + 0.5); return i, Yv[math.max(0, math.min(n, i))] end, t0 = 0, t1 = n, col = COL.ch1, dash = false, lab = "Y(t)" }
    sp.segs[#sp.segs + 1] = { 0, pm.Yb, n, pm.Yb, COL.ch3, true }
    sp.i1 = "M: " .. nm(pm.M1) .. " -> " .. nm(pm.M2) .. " at t = 0 (P(0) = " .. nm(pm.P0) .. "):  Y(0) = " .. nm(Yv[0]) .. ",  P(1) = " .. nm(Pv[1])
    local last = {}
    for t = 0, math.min(4, n) do last[#last + 1] = "P" .. t .. "=" .. nm(Pv[t]) end
    sp.i2 = table.concat(last, "  ") .. "   ->  P(" .. n .. ") = " .. nm(Pv[n])
    return sp
  end,
  key = function(pm, key)
    if key == "left" then pm.N = math.max(3, pm.N - 2) elseif key == "right" then pm.N = math.min(200, pm.N + 2)
    elseif key == "up" then pm.M2 = pm.M2 + 0.02 * math.max(pm.M1, 1) else pm.M2 = math.max(0.01, pm.M2 - 0.02 * math.max(pm.M1, 1)) end
  end,
}

-- ---------- menu entries -------------------------------------------------------------------------------------
GRAPHS[#GRAPHS + 1] = {
  id = "gadas", cat = "GRAPH", title = "AD - SRAS - LRAS diagram", sub = "demand shocks, supply shocks, SR vs LR",
  modes = { { name = "AD: Y = a - bP,  LRAS at Ybar, SRAS fixed price", help = "ENTER draws. LEFT/RIGHT shifts AD. UP/DOWN shifts full-employment output. Dashed = original.",
    fields = { { k = "a", l = "a  (AD intercept)", pos = true, def = "200" }, { k = "b", l = "b  (AD slope)", pos = true, def = "2" },
               { k = "Yb", l = "Ybar", pos = true, def = "100" }, { k = "P0", l = "P  (SR price)", opt = true, hint = "old LR price if blank" } },
    examples = { { title = "Ch 9 Q4-Q6: AD = 200 - 2P, Ybar = 100", a = "200", b = "2", Yb = "100", P0 = "" },
                 { title = "After the shock: AD = 180 - 2P, P fixed at 50", a = "180", b = "2", Yb = "100", P0 = "50" } },
    prep = function(v)
      local P0 = v.P0 or (v.a - v.Yb) / v.b
      return { kind = "adas", a = v.a, a0 = v.a, b = v.b, Yb = v.Yb, Yb0 = v.Yb, P0 = P0 }
    end } } }

GRAPHS[#GRAPHS + 1] = {
  id = "gfx", cat = "GRAPH", title = "Foreign-currency market (and peg)", sub = "D and S for the base currency, shifts, central bank",
  modes = { { name = "Qd = Da - Db e,  Qs = Sa + Sb e,  optional peg", help = "LEFT/RIGHT shifts demand. UP/DOWN shifts supply. With a peg the red segment is the central bank trade.",
    fields = { { k = "Da", l = "Da  (demand intercept)" }, { k = "Db", l = "Db  (demand slope)", pos = true }, { k = "Sa", l = "Sa  (supply intercept)" },
               { k = "Sb", l = "Sb  (supply slope)", nn = true }, { k = "ep", l = "peg e  (optional)", opt = true, pos = true } },
    examples = { { title = "PS6 Q1: Qd = 75 - 10e, Qs = 45 + 10e", Da = "75", Db = "10", Sa = "45", Sb = "10", ep = "" },
                 { title = "Ch 12 Q9: peg at 25", Da = "210", Db = "5", Sa = "10", Sb = "5", ep = "25" } },
    prep = function(v)
      if v.Db + v.Sb <= 0 then return nil, "Db + Sb must be positive.", "Db" end
      local e = (v.Da - v.Sa) / (v.Db + v.Sb)
      if e <= 0 then return nil, "These curves give a non-positive equilibrium rate.", "Da" end
      return { kind = "fx", Da = v.Da, Da0 = v.Da, Db = v.Db, Sa = v.Sa, Sa0 = v.Sa, Sb = v.Sb, ep = v.ep }
    end } } }

GRAPHS[#GRAPHS + 1] = {
  id = "ggm", cat = "GRAPH", title = "Goods and money markets (Y, r)", sub = "PS6: IS-type and money curves, shift G or M",
  modes = { { name = "C, I, NX linear;  L = L0 + LY Y - Lr r", help = "LEFT/RIGHT shifts government purchases. UP/DOWN shifts the money supply. Dashed = original.",
    fields = { { grp = "Goods market (C = c0 + cY Y - cr r, I = i0 - ir r, NX = x0 - xY Y - xr r)" },
               { k = "c0", l = "c0" }, { k = "cY", l = "cY", nn = true }, { k = "cr", l = "cr", nn = true }, { k = "i0", l = "i0" }, { k = "ir", l = "ir", nn = true },
               { k = "G", l = "G" }, { k = "x0", l = "x0", def = "0" }, { k = "xY", l = "xY", nn = true, def = "0" }, { k = "xr", l = "xr", nn = true, def = "0" },
               { grp = "Money market (M/P = L)" },
               { k = "L0", l = "L0", def = "0" }, { k = "LY", l = "LY", nn = true }, { k = "Lr", l = "Lr", pos = true }, { k = "M", l = "M", pos = true }, { k = "P", l = "P", pos = true, def = "1" },
               { k = "Yb", l = "Ybar (optional)", opt = true, pos = true } },
    examples = { { title = "PS6 Q5 (R and NX = 150 - .08Y - 500r)", c0 = "188", cY = "0.48", cr = "200", i0 = "300", ir = "300", G = "152", x0 = "150", xY = "0.08", xr = "500",
                   L0 = "0", LY = "0.5", Lr = "200", M = "924", P = "2", Yb = "1000" } },
    prep = function(v)
      local den = v.cr + v.ir + v.xr
      if den <= 0 then return nil, "cr + ir + xr must be positive.", "cr" end
      return { kind = "gml", c0 = v.c0, cY = v.cY, cr = v.cr, i0 = v.i0, ir = v.ir, G = v.G, G0 = v.G, x0 = v.x0, xY = v.xY, xr = v.xr,
               L0 = v.L0, LY = v.LY, Lr = v.Lr, M = v.M, M0 = v.M, P = v.P, Yb = v.Yb }
    end } } }

GRAPHS[#GRAPHS + 1] = {
  id = "gpath", cat = "GRAPH", title = "Price adjustment path (PS5 Q2)", sub = "P(t+1) = P(t) + lam (Y - Ybar), money shock at t = 0",
  modes = { { name = "Y(t) = A + c M / P(t)", help = "LEFT/RIGHT changes the horizon. UP/DOWN changes the money supply after the shock.",
    fields = { { k = "A", l = "A  (AD intercept)", def = "300" }, { k = "c", l = "c  (coefficient on M/P)", pos = true, def = "30" },
               { k = "Yb", l = "Ybar", pos = true, def = "500" }, { k = "lam", l = "lam  (price adjustment)", pos = true, def = "0.02" },
               { k = "M1", l = "M before", pos = true, def = "40" }, { k = "M2", l = "M after the shock", pos = true, def = "50" },
               { k = "P0", l = "P(0)", pos = true, def = "6" }, { k = "N", l = "periods", pos = true, def = "30" } },
    examples = { { title = "PS5 Q2: M 40 -> 50", A = "300", c = "30", Yb = "500", lam = "0.02", M1 = "40", M2 = "50", P0 = "6", N = "30" } },
    prep = function(v)
      return { kind = "path", A = v.A, c = v.c, Yb = v.Yb, lam = v.lam, M1 = v.M1, M2 = v.M2, P0 = v.P0, N = math.max(3, math.min(200, math.floor(v.N + 0.5))) }
    end } } }

----------------------------------------------------------------------
-- 8. PAINTERS
----------------------------------------------------------------------
function PAINT.home(gc)
  U.setc(gc, COL.navy); gc:fillRect(0, 0, SW, SH)
  local top = U.header(gc, "ECON 352", "Macro for Business: Ch 9-12", "H = help", COL.navy2)
  local fh = U.footer(gc, "ARROWS move | ENTER open | 3 notes 4 search | A ask | H keys")
  local gap = 3
  local rowsN = math.ceil(#HOME / 2)
  local th = math.floor((SH - top - fh - gap * (rowsN + 1)) / rowsN)
  local tw = math.floor((SW - gap * 3) / 2)
  for i = 1, #HOME do
    local it = HOME[i]
    local cx = (i - 1) % 2
    local cy2 = math.floor((i - 1) / 2)
    local x = gap + cx * (tw + gap)
    local y = top + gap + cy2 * (th + gap)
    local sel = (i == APP.homeSel)
    U.setc(gc, sel and COL.selBg or COL.paper); gc:fillRect(x, y, tw, th)
    U.setc(gc, COL[it.color]); gc:fillRect(x, y, 5, th)
    if sel then
      U.setc(gc, COL.ink); gc:drawRect(x, y, tw - 1, th - 1); gc:drawRect(x + 1, y + 1, tw - 3, th - 3)
    end
    U.font(gc, "b", 9); U.setc(gc, COL.ink)
    local label = it.key .. "  " .. it.title
    if sel then label = "> " .. label end
    U.text(gc, U.fit(gc, label, tw - 12), x + 9, y)
    if th >= MET.hb + MET.hs - 2 then
      U.font(gc, "r", 7); U.setc(gc, COL.mute)
      U.text(gc, U.fit(gc, it.sub, tw - 12), x + 9, y + MET.hb - 2)
    end
  end
  if APP.errmsg then
    U.setc(gc, COL.errBg); gc:fillRect(0, SH - fh - MET.hs - 2, SW, MET.hs + 2)
    U.setc(gc, COL.err); U.font(gc, "r", 7); U.text(gc, U.fit(gc, "error: " .. APP.errmsg, SW - 6), 3, SH - fh - MET.hs - 1)
  end
end

function PAINT.listRows(gc, rows, sel, topIdx, y0, y1, color, twoLine)
  local rh = twoLine and (MET.hb + MET.hs + 3) or (MET.hb + 3)
  local vis = math.max(1, math.floor((y1 - y0) / rh))
  if sel < topIdx then topIdx = sel end
  if sel > topIdx + vis - 1 then topIdx = sel - vis + 1 end
  topIdx = U.clamp(topIdx, 1, math.max(1, #rows - vis + 1))
  for i = 0, vis - 1 do
    local r = rows[topIdx + i]
    if not r then break end
    local y = y0 + i * rh
    local isSel = (topIdx + i == sel)
    if isSel then
      U.setc(gc, COL.selBg); gc:fillRect(2, y, SW - 9, rh - 1)
      U.setc(gc, COL.ink); gc:drawRect(2, y, SW - 10, rh - 2)
    end
    U.setc(gc, color); gc:fillRect(2, y, 3, rh - 1)
    local x = 8
    U.font(gc, "b", 9); U.setc(gc, COL.ink)
    if isSel then U.text(gc, ">", x, y) end
    x = x + 9
    local rightW = 0
    if r.badge then
      U.font(gc, "b", 7); rightW = U.tw(gc, r.badge) + 10
      U.chip(gc, r.badge, SW - 8 - rightW + 4, y + 2, COL.mute, COL.white)
    end
    U.font(gc, "b", 9); U.setc(gc, COL.ink)
    U.text(gc, U.fit(gc, r.title, SW - 10 - x - rightW), x, y)
    if twoLine and r.sub then
      U.font(gc, "r", 7); U.setc(gc, COL.mute)
      U.text(gc, U.fit(gc, r.sub, SW - 12 - x), x, y + MET.hb)
    end
  end
  U.scrollbar(gc, y0, y1 - y0, topIdx, vis, #rows)
  return topIdx, vis
end

function PAINT.toc(gc)
  local d = APP.doc
  U.setc(gc, COL.paper); gc:fillRect(0, 0, SW, SH)
  local top = U.header(gc, d.badge, d.title .. " - contents", APP.tocSel .. "/" .. #d.secs, d.color)
  local fh = U.footer(gc, "UP/DOWN select | ENTER read | ESC back | M home")
  local rows = {}
  for i = 1, #d.secs do rows[i] = { title = d.secs[i].title } end
  APP.tocTop, APP.tocVis = PAINT.listRows(gc, rows, APP.tocSel, APP.tocTop, top + 2, SH - fh - 1, d.color, false)
end

function PAINT.doc(gc)
  local d, v = APP.doc, APP.docView
  U.setc(gc, COL.paper); gc:fillRect(0, 0, SW, SH)
  viewLayout(gc, v)
  local top = MET.hh + 4
  local fh = MET.hs + 3
  viewPaint(gc, v, top + 1, SH - fh - 1, d.color)
  U.header(gc, d.badge, viewSection(v, d), viewPct(v), d.color)
  U.footer(gc, "UP/DN scroll | </> page | TAB next head | ENTER list | ESC")
end

function PAINT.list(gc)
  local kind = APP.listKind
  local src = (kind == "solve") and SOLVERS or GRAPHS
  local color = (kind == "solve") and COL.solve or COL.graph
  U.setc(gc, COL.panel); gc:fillRect(0, 0, SW, SH)
  local sel = APP.listSel[kind]
  local top = U.header(gc, (kind == "solve") and "SOLVE" or "GRAPH", (kind == "solve") and "Solvers" or "Graphs", sel .. "/" .. #src, color)
  local fh = U.footer(gc, "UP/DOWN select | ENTER open | ESC back | M home")
  local rows = {}
  for i = 1, #src do rows[i] = { title = src[i].title, sub = src[i].sub, badge = src[i].cat } end
  APP.listTop[kind], APP.listVis = PAINT.listRows(gc, rows, sel, APP.listTop[kind], top + 2, SH - fh - 1, color, true)
end

function PAINT.form(gc)
  local tool = APP.tool
  local st = FORM.state(tool)
  local mode = tool.modes[st.mode]
  local isGraph = (mode.prep ~= nil)
  local color = isGraph and COL.graph or COL.solve
  U.setc(gc, COL.panel); gc:fillRect(0, 0, SW, SH)
  local fo = FORM.focusables(mode)
  local y = U.header(gc, isGraph and "GRAPH" or "LAB", tool.title, "field " .. st.focus .. "/" .. #fo, color)
  local fh = U.footer(gc, (isGraph and "ENTER draw" or "ENTER solve") .. " | UP/DN field | </> mode | X example | R reset | ESC")

  U.setc(gc, COL.navy2); gc:fillRect(0, y, SW, MET.hb + 1)
  U.font(gc, "b", 9); U.setc(gc, COL.white)
  local ms = mode.name
  if #tool.modes > 1 then ms = "<  " .. st.mode .. "/" .. #tool.modes .. "  " .. mode.name .. "  >" end
  U.text(gc, U.fit(gc, ms, SW - 8), 4, y)
  y = y + MET.hb + 2

  U.font(gc, "r", 7); U.setc(gc, COL.mute)
  local lines = {}
  U.wrap(gc, st.note or mode.help or "", SW - 10, lines)
  for i = 1, math.min(2, #lines) do U.text(gc, lines[i], 5, y); y = y + MET.hs end
  y = y + 1

  local yBot = SH - fh - 1
  if st.err then
    U.font(gc, "r", 9)
    local el = {}
    U.wrap(gc, "! " .. st.err, SW - 14, el)
    local n = math.min(3, #el)
    local eh = n * MET.hb + 3
    U.setc(gc, COL.errBg); gc:fillRect(2, yBot - eh, SW - 4, eh)
    U.setc(gc, COL.err); gc:drawRect(2, yBot - eh, SW - 5, eh - 1)
    for i = 1, n do U.text(gc, el[i], 6, yBot - eh + 1 + (i - 1) * MET.hb) end
    yBot = yBot - eh - 2
  end

  local rh = MET.hb + 5
  local vis = math.max(1, math.floor((yBot - y) / rh))
  local focusRow = fo[st.focus]
  local want = focusRow
  if focusRow > 1 and mode.fields[focusRow - 1].grp then want = focusRow - 1 end
  if want < st.top then st.top = want end
  if focusRow > st.top + vis - 1 then st.top = focusRow - vis + 1 end
  st.top = U.clamp(st.top, 1, math.max(1, #mode.fields - vis + 1))
  local bx = math.floor(SW * 0.62)
  local bw = SW - 8 - bx
  for i = 0, vis - 1 do
    local fd = mode.fields[st.top + i]
    if not fd then break end
    local ry = y + i * rh
    if fd.grp then
      U.font(gc, "b", 7); U.setc(gc, COL.mute)
      U.text(gc, U.fit(gc, fd.grp:upper(), SW - 14), 5, ry + 4)
      U.setc(gc, COL.line); gc:fillRect(5, ry + rh - 2, SW - 14, 1)
    else
      local active = (st.top + i == focusRow)
      local val = st.vals[fd.k] or ""
      U.font(gc, active and "b" or "r", 9); U.setc(gc, COL.ink)
      if active then U.text(gc, ">", 3, ry + 2) end
      U.text(gc, U.fit(gc, fd.l, bx - 16), 12, ry + 2)
      U.setc(gc, active and COL.selBg or COL.white); gc:fillRect(bx, ry + 1, bw, rh - 3)
      if active then
        U.setc(gc, COL.ink); gc:drawRect(bx, ry + 1, bw - 1, rh - 4); gc:drawRect(bx - 1, ry, bw + 1, rh - 2)
      else
        U.setc(gc, COL.faint); gc:drawRect(bx, ry + 1, bw - 1, rh - 4)
      end
      if st.errKey == fd.k then
        U.setc(gc, COL.err); U.font(gc, "b", 9); U.text(gc, "!", bx - 8, ry + 2)
      end
      U.font(gc, "r", 9)
      if val == "" and not active then
        U.setc(gc, COL.faint); U.font(gc, "r", 7)
        U.text(gc, U.fit(gc, fd.hint or (fd.opt and "optional" or "required"), bw - 6), bx + 3, ry + 4)
      else
        U.setc(gc, COL.ink)
        local shown = val
        if active then shown = val .. "_" end
        while #shown > 1 and U.tw(gc, shown) > bw - 6 do shown = shown:sub(2) end
        U.text(gc, shown, bx + 3, ry + 2)
      end
    end
  end
  U.scrollbar(gc, y, yBot - y, st.top, vis, #mode.fields)
end

function PAINT.sheet(gc)
  local st = APP.sheet
  local D = ENG.dom[st.dom]
  U.setc(gc, COL.panel); gc:fillRect(0, 0, SW, SH)
  local y = U.header(gc, "SHEET", D.title, st.sel .. "/" .. #D.vars, COL.solve)
  local fh = U.footer(gc, "type value | T target | </> A/B | ENTER solve | X ex | C clear")
  -- column header
  local nx = 22
  local cw = math.floor((SW - nx - 82 - 10) / 2)
  local ax = SW - 8 - 2 * cw - 2
  local bx = ax + cw + 2
  U.setc(gc, COL.navy2); gc:fillRect(0, y, SW, MET.hs + 3)
  U.font(gc, "b", 7); U.setc(gc, COL.white)
  U.text(gc, "T  variable", 4, y + 1)
  U.text(gc, (st.col == 1 and "> " or "") .. "A  base", ax + 2, y + 1)
  U.text(gc, (st.col == 2 and "> " or "") .. "B  what-if", bx + 2, y + 1)
  y = y + MET.hs + 4
  -- bottom info + error
  local yBot = SH - fh - 1
  local v = D.vars[st.sel]
  local info = v.name .. ": " .. v.desc
  local cellT = (st.col == 1) and st.A[v.name] or st.B[v.name]
  if cellT and cellT ~= "" and (v.kind == "unit" or v.kind == "ratio" or v.kind == "rate") then
    local x = SHEET.read(D, v.name, cellT)
    if x then info = info .. "   [read as " .. U.pd(x) .. "]" end
  elseif v.def ~= nil then
    info = info .. "   [assumed " .. U.num(v.def) .. " if blank]"
  end
  local lines = {}
  U.font(gc, "r", 7)
  local msg = st.err and ("! " .. st.err) or (st.note or info)
  U.wrap(gc, msg, SW - 10, lines)
  local nl = math.min(2, #lines)
  local ih = nl * MET.hs + 3
  U.setc(gc, st.err and COL.errBg or COL.white); gc:fillRect(2, yBot - ih, SW - 4, ih)
  U.setc(gc, st.err and COL.err or COL.faint); gc:drawRect(2, yBot - ih, SW - 5, ih - 1)
  U.setc(gc, st.err and COL.err or COL.ink)
  for i = 1, nl do U.text(gc, lines[i], 5, yBot - ih + 1 + (i - 1) * MET.hs) end
  yBot = yBot - ih - 2
  -- rows
  local rh = MET.hb + 3
  local vis = math.max(1, math.floor((yBot - y) / rh))
  if st.sel < st.top then st.top = st.sel end
  if st.sel > st.top + vis - 1 then st.top = st.sel - vis + 1 end
  st.top = U.clamp(st.top, 1, math.max(1, #D.vars - vis + 1))
  for i = 0, vis - 1 do
    local vv = D.vars[st.top + i]
    if not vv then break end
    local ry = y + i * rh
    local isSel = (st.top + i == st.sel)
    if isSel then U.setc(gc, COL.selBg); gc:fillRect(1, ry, SW - 7, rh - 1) end
    U.font(gc, "b", 9)
    if st.T[vv.name] then
      U.setc(gc, COL.ansBar); gc:fillRect(3, ry + 1, 10, rh - 3)
      U.setc(gc, COL.white); U.text(gc, "T", 5, ry)
    end
    U.setc(gc, COL.ink); U.font(gc, isSel and "b" or "r", 9)
    U.text(gc, U.fit(gc, vv.name, ax - 18), 16, ry)
    for c = 1, 2 do
      local x0 = (c == 1) and ax or bx
      local active = isSel and (st.col == c)
      local val = ((c == 1) and st.A or st.B)[vv.name] or ""
      U.setc(gc, active and COL.white or COL.paper); gc:fillRect(x0, ry, cw, rh - 1)
      U.setc(gc, active and COL.ink or COL.faint); gc:drawRect(x0, ry, cw - 1, rh - 2)
      U.font(gc, "r", 9); U.setc(gc, COL.ink)
      local shown = val
      if active then shown = val .. "_" end
      while #shown > 1 and U.tw(gc, shown) > cw - 4 do shown = shown:sub(2) end
      U.text(gc, shown, x0 + 2, ry)
    end
  end
  U.scrollbar(gc, y, yBot - y, st.top, vis, #D.vars)
end

function PAINT.ask(gc)
  local a = APP.ask
  U.setc(gc, COL.panel); gc:fillRect(0, 0, SW, SH)
  local y = U.header(gc, a.finder and "FIND" or "ASK", a.finder and "Which solver?" or "Ask / Solve anything",a.finder and "" or (ASK.session.inputMode=="baseline" and "Baseline" or "New problem"), COL.solve)
  local fh = U.footer(gc, ASKX.footer())
  local rowS = MET.hs + 3
  -- menu bar -------------------------------------------------------------------------
  local items = ASKX.barItems()
  U.setc(gc, COL.white); gc:fillRect(0, y, SW, rowS)
  local x = 4
  for i, nm in ipairs(items) do
    U.font(gc, (a.focus == "bar" and a.bar == i) and "b" or "r", 7)
    local w = U.tw(gc, nm) + 8
    if (a.focus == "bar" and a.bar == i) or (a.focus == "menu" and a.menu and a.menu.kind == nm) then
      U.setc(gc, COL.ink); gc:fillRect(x, y + 1, w, rowS - 2); U.setc(gc, COL.white)
    else U.setc(gc, COL.ink) end
    U.text(gc, nm, x + 4, y + 1)
    x = x + w + 3
  end
  U.font(gc, "r", 7); U.setc(gc, COL.mute)
  local dtxt = a.finder and "" or ("Mode: " .. (a.dom and ENG.dom[a.dom].title or ASK.contextLabel()))
  if dtxt ~= "" then U.textR(gc, U.fit(gc, dtxt, math.max(0, SW - x - 8)), SW - 4, y + 1) end
  U.setc(gc, COL.line); gc:fillRect(0, y + rowS - 1, SW, 1)
  y = y + rowS + 2
  -- suggestion panel ------------------------------------------------------------------
  local nS = (a.finder or a.focus == "menu") and 0 or 3
  local sugH = nS * (MET.hs + 2)
  local bh = SH - fh - y - 4 - sugH
  if bh < 24 then bh = 24 end
  -- text box ----------------------------------------------------------------------------
  U.setc(gc, COL.white); gc:fillRect(3, y, SW - 8, bh)
  U.setc(gc, (a.focus == "edit") and COL.ink or COL.mute); gc:drawRect(3, y, SW - 9, bh - 1)
  if a.focus == "edit" then gc:drawRect(2, y - 1, SW - 7, bh + 1) end
  U.font(gc, "r", 9)
  local rowH = MET.hb
  local maxL = math.max(1, math.floor((bh - 4) / rowH))
  local lines = ASKX.wrap(gc, a.text, SW - 24)
  a.lay = lines
  local li = ASKX.cursorLine(lines, a.cur)
  if li < a.top then a.top = li end
  if li > a.top + maxL - 1 then a.top = li - maxL + 1 end
  a.top = U.clamp(a.top, 1, math.max(1, #lines - maxL + 1))
  if a.focus == "menu" and a.menu then
    local m = a.menu
    U.font(gc, "r", 8)
    local rh = MET.hs + 3
    local vis = math.max(1, math.floor((bh - 4) / rh))
    if m.sel < m.top then m.top = m.sel end
    if m.sel > m.top + vis - 1 then m.top = m.sel - vis + 1 end
    for k = 0, vis - 1 do
      local it = m.items[m.top + k]
      if not it then break end
      local yy = y + 2 + k * rh
      if m.top + k == m.sel then
        U.setc(gc, COL.ink); gc:fillRect(5, yy, SW - 14, rh); U.setc(gc, COL.white)
      else U.setc(gc, COL.ink) end
      U.text(gc, U.fit(gc, it.label, SW - 22), 8, yy + 1)
    end
    return
  end
  if a.text == "" then
    U.setc(gc, COL.faint)
    local hl = {}
    U.font(gc, "r", 7)
    U.wrap(gc, a.finder and "List the variables, then  find  and the target, e.g.  BASE cu res find M.  UP opens the menu (examples)." or "Type a problem or question. Compact works: mb100 cr20 rr10 find ms  |  rr up effect ms  |  define mm  |  same rr15. Bare numbers on rates are percents. UP opens menus and Actions (work, brief, compare, undo). ? shows shorthand.", SW - 22, hl)
    for k = 1, math.min(#hl, maxL + 2) do U.text(gc, hl[k], 8, y + 2 + (k - 1) * MET.hs) end
  end
  U.setc(gc, COL.ink); U.font(gc, "r", 9)
  for k = a.top, math.min(#lines, a.top + maxL - 1) do
    local l = lines[k]
    U.text(gc, a.text:sub(l.a, l.b), 8, y + 2 + (k - a.top) * rowH)
  end
  -- caret
  do
    local l = lines[li]
    local before = (a.cur >= l.a) and a.text:sub(l.a, a.cur) or ""
    local cx = 8 + U.tw(gc, before)
    local cy = y + 2 + (li - a.top) * rowH
    U.setc(gc, (a.focus == "edit") and COL.ink or COL.mute)
    gc:fillRect(cx, cy, (a.focus == "edit") and 2 or 1, rowH - 1)
  end
  if #lines > maxL then
    U.font(gc, "r", 6); U.setc(gc, COL.mute)
    U.textR(gc, li .. "/" .. #lines, SW - 8, y + bh - MET.hs - 2)
  end
  -- suggestions ---------------------------------------------------------------------------
  if nS > 0 then
    local sy = y + bh + 2
    local rh = MET.hs + 2
    U.font(gc, "r", 7)
    for k = 1, nS do
      local sg = a.sug[k]
      local yy = sy + (k - 1) * rh
      if sg then
        local on = (k == a.sel)
        if on and a.focus == "sug" then U.setc(gc, COL.ink); gc:fillRect(3, yy, SW - 8, rh); U.setc(gc, COL.white)
        elseif on then U.setc(gc, COL.line); gc:fillRect(3, yy, SW - 8, rh); U.setc(gc, COL.ink)
        else U.setc(gc, COL.mute) end
        U.text(gc, U.fit(gc, (on and "TAB> " or "     ") .. sg.label, SW - 70), 6, yy)
        if sg.saved and sg.saved > 2 then U.textR(gc, sg.saved .. " keys saved", SW - 8, yy) end
      end
    end
    if a.msg then U.setc(gc, COL.mute); U.textR(gc, a.msg, SW - 8, sy - 1) end
  end
end

function PAINT.result(gc)
  local tool, v = APP.tool, APP.resView
  U.setc(gc, COL.white); gc:fillRect(0, 0, SW, SH)
  viewLayout(gc, v)
  local top = MET.hh + 4
  local fh = MET.hs + 3
  viewPaint(gc, v, top + 1, SH - fh - 1, COL.solve)
  U.header(gc, "RESULT", tool and tool.title or "", viewPct(v), COL.solve)
  U.footer(gc, APP.resFoot or "UP/DN scroll | </> page | TAB next panel | ESC inputs")
end

function PAINT.gloss(gc)
  U.setc(gc, COL.cream); gc:fillRect(0, 0, SW, SH)
  local top = U.header(gc, "A-Z", "Glossary", APP.glSel .. "/" .. #GL, COL.gloss)
  local fh = U.footer(gc, "type a LETTER | </> letter | UP/DN term | ENTER card | ESC home")
  local cur = GL[APP.glSel].t:sub(1, 1):upper()
  local cw = (SW - 8) / 26
  U.setc(gc, COL.white); gc:fillRect(0, top, SW, MET.hs + 3)
  for i = 0, 25 do
    local ch = string.char(65 + i)
    local x = 4 + i * cw
    if ch == cur then
      U.setc(gc, COL.ink); gc:fillRect(x - 1, top, cw, MET.hs + 2)
      U.font(gc, "b", 7); U.setc(gc, COL.white)
    elseif GLX.first[ch] then
      U.font(gc, "b", 7); U.setc(gc, COL.ink)
    else
      U.font(gc, "r", 7); U.setc(gc, COL.faint)
    end
    U.text(gc, ch, x + 1, top + 1)
  end
  U.setc(gc, COL.line); gc:fillRect(0, top + MET.hs + 3, SW, 1)
  local rows = {}
  for i = 1, #GL do rows[i] = { title = GL[i].t, badge = DOCBY[GL[i].doc] and DOCBY[GL[i].doc].badge or "" } end
  APP.glTop, APP.glVis = PAINT.listRows(gc, rows, APP.glSel, APP.glTop, top + MET.hs + 6, SH - fh - 1, COL.gloss, false)
end

function PAINT.gcard(gc)
  U.setc(gc, COL.cream); gc:fillRect(0, 0, SW, SH)
  local v = APP.glView
  viewLayout(gc, v)
  local top = MET.hh + 4
  local fh = MET.hs + 3
  viewPaint(gc, v, top + 1, SH - fh - 1, COL.gloss)
  U.header(gc, "TERM", "Glossary entry", APP.glSel .. "/" .. #GL, COL.gloss)
  U.footer(gc, "ENTER open in notes | </> prev/next term | ESC list | M home")
end

----------------------------------------------------------------------
-- 8. NOTES for the unit: business cycles, AD/AS, money, exchange rates, policy (Ch 9-12, PS5, PS6)
--    Every rule block comes from CONCEPT.list and keeps its source tag (file + slide/page/chapter).
----------------------------------------------------------------------
local function ruleBlock(docId, key)
  for _, r in ipairs(CONCEPT.list) do
    if r.doc == docId and r.key == key then
      S(r.t)
      if r.v then B("Verdict for this statement: " .. r.v) end
      if r.a then B(r.a) end
      if r.up then B("If it rises / shifts right: " .. r.up) end
      if r.dn then B("If it falls / shifts left: " .. r.dn) end
      P("Source: " .. (r.src or ""))
    end
  end
end

-- ============================ CHAPTER 9 ========================================================================
doc("ch9", "CH9", "Ch 9  Business cycles, AD-AS, Phillips", COL.ch1)

H("What a business cycle is", "bc")
B("Output fluctuates around its long-run trend: expansions (output rising toward a peak) and recessions (falling toward a trough).")
F("output gap = (Y - Ybar) / Ybar        Y = actual output, Ybar = full-employment (potential) output")
B("Positive gap = boom, negative gap = recession. The gap is a percentage deviation: 2% above Ybar means gap = 0.02.")
ruleBlock("ch9", "bc")

H("Co-movement and cyclicality", "comove")
B("Procyclical variable: moves in the SAME direction as output. Countercyclical: the OPPOSITE direction. Acyclical: no clear relation.")
B("Leading, coincident and lagging describe TIMING relative to output, not the sign. Do not mix the two.")
ruleBlock("ch9", "comove")

H("AD, SRAS and LRAS", "adas")
F("AD:  Y = a - b P      or      Y = a + c (M / P)")
F("LRAS:  Y = Ybar (vertical)        long-run price: the P where AD = Ybar")
F("SRAS (fixed price): P stays at its old value, Y moves along AD     Y = AD(P0)")
F("SRAS (expectations): Y = Ybar + bs (P - Pe)")
S("Fixed-price short run, then long run")
B("Short run: P stays at the old long-run price P0, output is read off the new AD: Y = AD(P0). Long run: Y = Ybar and P solves AD(P) = Ybar.")
E("Ch 9 Q4-Q5: Ybar = 100, AD = 200 - 2P, shock to AD1 = 180 - 2P")
B("Start: 200 - 2P = 100, so P = 50, Y = 100.")
B("Negative demand shock, short run: P stays 50, Y = 180 - 2(50) = 80.  Long run: 180 - 2P = 100, P = 40, Y = 100.")
EE()
E("Ch 9 Q6: productivity shock lowers Ybar from 100 to 90 (AD = 200 - 2P)")
B("Short run: P stays 50 and Y = AD(50) = 100 (output stays above the new Ybar).  Long run: 200 - 2P = 90, P = 55, Y = 90.")
EE()
ruleBlock("ch9", "adas")

H("Shocks and adjustment", "shocks")
C("negative demand shock > AD shifts left > SR: output falls below Ybar, price sticky > LR: price falls, output returns to Ybar.")
C("positive demand shock > AD shifts right > SR: output above Ybar > LR: price rises, output back at Ybar.")
C("negative supply (productivity) shock > Ybar falls > LR output is lower and the price level is higher.")
ruleBlock("ch9", "shocks")

H("Expectations and unanticipated money", "expect")
F("AD = a + c M / P        SRAS: Y = Ybar + bs (P - Pe)")
B("Long run: Y = Ybar and Pe = P. An UNANTICIPATED change leaves the first-period expected price at the old long-run price; the next period's Pe is last period's price.")
E("Ch 9 Q7-Q10: Ybar = 100, AD = 20 + 2(M/P), SRAS Y = Ybar + 2(P - Pe), M = 1000")
B("Long run: 20 + 2(1000)/P = 100 so P = 25.")
B("M rises to 1200, unanticipated. Period 1 (Pe = 25): 20 + 2400/P = 100 + 2(P - 25) gives P = 27.94, Y = 105.89.")
B("Period 2 (Pe = 27.94): P = 29.13, Y = 102.38.  Long run: 20 + 2400/P = 100 so P = 30, Y = 100.")
EE()
E("PS5 Q2: Yt = 300 + 30 (Mt / Pt),  P(t+1) = P(t) + 0.02 (Yt - Ybar),  Ybar = 500")
B("M = 40, Pt = 6: Yt = 300 + 30(40)/6 = 500 = Ybar, so P(t+1) = 6.")
B("M rises to 50, Pt still 6: Yt = 300 + 30(50)/6 = 550, P(t+1) = 6 + 0.02(50) = 7.")
EE()
ruleBlock("ch9", "expect")

H("Phillips curve, Okun's law", "phillips")
F("augmented Phillips curve:  pi = pie - h (u - ubar)")
F("Okun's law:  (Y - Ybar) / Ybar = -ok (u - ubar)")
F("Combined:  pi = pie + (h / ok) x output gap")
E("Ch 9 Q11-Q14")
B("Q11: ubar = 5%, pie = 3%, u = 3%, h = 2:  pi = 0.03 - 2(0.03 - 0.05) = 7%.")
B("Q12: pi = 7%, pie = 10%, ubar = 5%:  0.07 = 0.10 - 2(u - 0.05) gives u = 6.5%.")
B("Q13: ubar = 4%, u = 6%, Okun coefficient 2:  gap = -2(0.06 - 0.04) = -4%.")
B("Q14: output 2% above Ybar, pie = 2%, h = ok = 2: pi = 0.02 + (2/2)(0.02) = 4%.")
EE()
ruleBlock("ch9", "phillips")

H("Labor market and productivity (PS5 Q1)", "labor")
F("Y = A (100 N - 0.5 N^2)     MPN = A (100 - N)     labor demand: w = A (100 - N)")
F("labor supply Ns = 45 + 0.1 w     equilibrium: Ns = N")
E("PS5 Q1: A = 1.0, then a positive productivity shock A = 1.1")
B("A = 1.0: w = 100 - N and N = 45 + 0.1 (100 - N) give N = 50, w = 50, Y = 3750.")
B("A = 1.1: w = 1.1 (100 - N): N = 50.45, w = 54.50, Y = 4149.66. Employment, wage and output all rise.")
EE()

-- ============================ CHAPTER 10 =====================================================================
doc("ch10", "CH10", "Ch 10  Money, velocity, multiplier", COL.ch2)

H("What money is", "moneydef")
B("Money is whatever serves as a medium of exchange, a unit of account and a store of value.")
ruleBlock("ch10", "moneydef")

H("Money demand", "mdemand")
F("real money demand  L = L0 + LY Y - Li i        nominal  Md = P L        equilibrium  M = Md")
F("growth form:  gL = etaY gY + etai gi        (etai is negative, etaY positive)")
F("Fisher:  i = r + pie")
E("PS5 Q5: Md / P = 500 + 0.2 Y - 1000 i  with P = 100, Y = 1000, i = 0.1")
B("Real demand L = 500 + 200 - 100 = 600. Nominal Md = 100 x 600 = 60,000. Velocity V = PY / M = 100 x 1000 / 60,000 = 1.667.")
EE()
ruleBlock("ch10", "mdemand")

H("Velocity and the quantity theory", "velocity")
F("V = P Y / M        gV = gP + gY - gM")
E("Ch 10 Q4: P up 5%, Y up 3%, M down 1%")
B("gV = 5% + 3% - (-1%) = 9%.")
EE()
ruleBlock("ch10", "velocity")

H("Cash holdings and bank trips", "cash")
F("withdrawal W = spending / n        average cash holding = W / 2")
E("Ch 10 Q2: spending 2000 a month")
B("n = 4 trips: W = 500, average holding 250.  n = 8 trips: W = 250, average holding 125.")
EE()
ruleBlock("ch10", "cash")

H("Money growth, inflation, interest", "growth")
F("gM = gP + gL      long run: pie = gP      i = r + pie")
E("Ch 10 Q5-Q6 and PS5 Q6")
B("Q5: etaY = 0.6, etai = 0, gM = 8%, gY = 4%: gL = 2.4%, inflation = 8% - 2.4% = 5.6%. With i = 10.6%, r = 10.6% - 5.6% = 5%.")
B("Q6: etaY = 0.6, etai = -0.01, gM = 3%, gY = 2%, inflation 2%: gL = 1% = 0.6(2%) - 0.01 gi, so gi = 20% (the nominal rate rises 20 percent).")
B("PS5 Q6(a): M constant, Y 100 to 106, r constant, etaY = 0.5: gL = 3%, so gP = -3% (price level 3% lower).")
B("PS5 Q6(b): r 0.10 to 0.11 (i up 10%), etai = -0.1: gL = -1%, so gP = +1%.")
EE()
ruleBlock("ch10", "growth")

H("Money supply and the multiplier", "multiplier")
F("M = CU + DEP        BASE = CU + RES        cu = CU / DEP        res = RES / DEP")
F("mm = (cu + 1) / (cu + res)        M = mm x BASE        DEP = M / (1 + cu)        CU = cu DEP        RES = res DEP")
F("RES = vault cash + deposits of banks at the central bank")
E("Ch 10 Q7-Q10: BASE = 2.4 trillion, cu = 0.15, res = 0.18")
B("mm = 1.15 / 0.33 = 3.4848.  M = 8.3636 trillion.  DEP = 7.2727.  CU = 1.0909.  RES = 1.3091.")
EE()
E("PS5 Q3-Q4")
B("Q3: M = 6,000,000, CU = 2,000,000, res = 0.25: DEP = 4,000,000, RES = 1,000,000, BASE = 3,000,000, mm = 2.")
B("Q4: vault cash 1,000,000 + deposits at the central bank 4,000,000 = reserves 5,000,000. With BASE = 10,000,000 and DEP = 20,000,000: CU = 5,000,000, M = 25,000,000, mm = 2.5.")
EE()
ruleBlock("ch10", "multiplier")

H("Central bank tools", "tools")
ruleBlock("ch10", "tools")

H("Taylor rule", "taylor")
F("i = 0.01 + 0.5 y + 1.5 pi        i = targeted nominal rate, pi = inflation, y = activity (for example GDP growth)")
B("Chapter 10, 10.9: the central bank raises i when inflation rises and the economy is doing well, lowers it when inflation is low and the economy underperforms.")
E("Taylor rule: worked check (own example)")
B("pi = 2%, y = 3%:  i = 0.01 + 0.5(0.03) + 1.5(0.02) = 5.5%.")
EE()
ruleBlock("ch10", "taylor")

-- ============================ CHAPTER 11 =====================================================================
doc("ch11", "CH11", "Ch 11  FX market, forwards, PPP", COL.ch3)

H("Foreign-currency market: demand and supply", "fxmarket")
F("Choose a base currency. e = price of 1 unit of the base currency in the other currency.")
F("demand Qd = Da - Db e        supply Qs = Sa + Sb e        equilibrium e = (Da - Sa) / (Db + Sb)")
B("Lower demand for the OTHER currency = lower SUPPLY of the base currency. Higher e = base currency appreciates.")
E("PS6 Q1(a): Qd = 75 - 10e, Qs = 45 + 10e (pounds in Canadian dollars)")
B("e = 30/20 = 1.5 CAD per pound. Quantity of pounds = 75 - 15 = 60. Quantity of Canadian dollars = 1.5 x 60 = 90.")
EE()
ruleBlock("ch11", "fxmarket")

H("Spot, forward, arbitrage", "forward")
ruleBlock("ch11", "forward")

H("Real exchange rate and PPP", "ppp")
F("e = foreign currency per unit of domestic currency        RER = e P / Pf")
F("growth: gR = ge + pi - pif        PPP: RER constant, so ge = pif - pi")
F("RER > 1: domestic goods dearer (domestic currency overvalued).  RER < 1: cheaper (undervalued).")
E("Ch 11 Q8, Q10 and PS6 Q2, Q3")
B("Q8: Big Mac 500 yen in Japan, 5 euro in France, 120 yen per euro (domestic = Japan): e = 1/120 euro per yen, RER = (1/120)(500)/5 = 0.8333, the yen is undervalued by 16.7%.")
B("Q10: inflation Turkey 15%, US 0.6%: PPP says the lira changes by 0.6% - 15% = -14.4% (depreciates).")
B("PS6 Q3(a) FALSE: PPP needs the foreign currency to appreciate by 18% - 9% = 9%, not 2%.")
B("PS6 Q3(b) TRUE: PPP implies a constant real exchange rate.  Q3(d) TRUE: lower inflation means an appreciating currency.")
B("PS6 Q3(c) TRUE: 1985 RER = 1.5(110)/110 = 1.5; 1995 RER = 1.3(160)/130 = 1.6. Canada has a real appreciation.")
B("PS6 Q2 Big Mac: US $2.90, euro area $3.28, Japan $2.33: the euro is overvalued by 13.1%, the yen undervalued by 19.7% (PPP suggests the euro depreciates and the yen appreciates).")
EE()
ruleBlock("ch11", "ppp")

-- ============================ CHAPTER 12 =====================================================================
doc("ch12", "CH12", "Ch 12  Net exports, regimes, crises", COL.ch4)

H("Net exports and the J-curve", "nex")
F("value of exports = QEX x P        value of imports = QIM x Pf / e        NX = exports - imports")
ruleBlock("ch12", "nex")

H("Exchange-rate regimes", "regimes")
ruleBlock("ch12", "regimes")

H("Intervention, pegs and bands", "intervene")
F("at the peg ep:  excess supply XS = Qs(ep) - Qd(ep).  XS > 0: the central bank BUYS the base currency; XS < 0: it SELLS.")
E("PS6 Q1(b) and Ch 12 Q9")
B("PS6 Q1(b): peg at e = 1.5 after supply changes to Qs = 45 + 5e: Qd(1.5) = 60, Qs(1.5) = 52.5, excess demand 7.5: the central bank SELLS 7.5 pounds (receives 11.25 Canadian dollars).")
B("Ch 12 Q9: Qd = 210 - 5e, Qs = 10 + 5e, peg 25 pesos per dollar: Qd = 85, Qs = 135, excess supply 50: the bank BUYS 50 million dollars (pays 1250 million pesos).")
EE()
ruleBlock("ch12", "intervene")

H("Fixed versus flexible", "prosandcons")
ruleBlock("ch12", "prosandcons")

H("Currency crises", "crisis")
ruleBlock("ch12", "crisis")

H("Goods and money markets (PS6 Q5-Q6)", "goodsmoney")
F("Y = C + I + G + NX        money market: M / P = L        long run: Y = Ybar, P adjusts")
F("short run: P fixed at the old long-run value, Y and r solve both markets together")
E("PS6 Q5: C = 188 + 0.48Y - 200r, I = 300 - 300r, G = 152, NX = 150 - 0.08Y - 500r, L = 0.5Y - 200r, M = 924, Ybar = 1000")
B("(a) Long run: r = 0.19 (19%), C = 630, I = 243, NX = -25, and P = 2 (M/P = L = 462).")
B("(b) G rises to 214, P fixed at 2: Y = 1020, r = 24%, C = 629.6, I = 228, NX = -51.6 (crowding out of I and NX).")
EE()
E("PS6 Q6: C = 300 + 0.5Y - 200r, I = 200 - 300r, G = 100, NX = 150 - 0.1Y - 0.5R, R = 20 + 600r, Ybar = 900")
B("Y = Ybar: r = 25%, R = 170, C = 700, I = 125, NX = -25.")
EE()
ruleBlock("ch12", "goodsmoney")

----------------------------------------------------------------------
-- 8c. EXAM FACTS, PROBLEM GUIDE, MIX-UPS, HELP, CHARTS, SOURCES
----------------------------------------------------------------------
doc("facts", "EXAM", "Exam Facts: what moves what", COL.navy2)

local groupsSeen, groupOrder = {}, {}
for _, r in ipairs(CONCEPT.list) do
  if not groupsSeen[r.g] then groupsSeen[r.g] = {}; groupOrder[#groupOrder + 1] = r.g end
  local l = groupsSeen[r.g]
  l[#l + 1] = r
end
for _, g in ipairs(groupOrder) do
  H(g, "g_" .. g:lower():gsub("[^%a]", ""))
  for _, r in ipairs(groupsSeen[g]) do
    S(r.t)
    if r.v then B("Verdict: " .. r.v) end
    if r.a then B(r.a) end
    if r.up then B("UP / RIGHT: " .. r.up) end
    if r.dn then B("DOWN / LEFT: " .. r.dn) end
    P("Source: " .. (r.src or ""))
  end
end

H("Cyclicality at a glance", "ftcycle")
T({ "Idea", "Meaning" }, true)
T({ "procyclical", "same direction as output" })
T({ "countercyclical", "opposite direction" })
T({ "acyclical", "no clear relation" })
T({ "leading / coincident / lagging", "timing, not sign" })

H("Direction table: what a shock does", "ftshock")
T({ "Shock", "SR output", "SR price", "LR output", "LR price" }, true)
T({ "demand falls", "down", "fixed", "back to Ybar", "down" })
T({ "demand rises", "up", "fixed", "back to Ybar", "up" })
T({ "Ybar falls", "unchanged at first", "fixed", "down", "up" })
T({ "M up, unanticipated", "up", "up a little", "Ybar", "up (same % as M)" })

H("Exchange-rate direction table", "ftfx")
T({ "Event", "e (base)", "Quantity" }, true)
T({ "demand for base right", "up", "up" })
T({ "demand for base left", "down", "down" })
T({ "supply of base right", "down", "up" })
T({ "supply of base left", "up", "down" })

doc("guide", "GUIDE", "Problem Guide: how to solve", COL.guide)

H("Pick the tool", "tool")
B("Easiest first: type the whole problem into ASK. It reads the givens, solves with the same engine as the sheets and shows the work.")
B("SHEETS (Solve menu) are the most flexible tool: type the numbers you have in column A, mark the target with T, ENTER. Put changed values in column B for a what-if.")
B("Money multiplier, base, deposits, reserves: Money sheet.   Money demand, velocity, growth rates, inflation, Fisher: Money demand sheet.")
B("Bank trips and average cash: Cash sheet.   Demand and supply of a currency, peg and intervention: FX market sheet.")
B("RER, PPP, Big Mac: Real exchange rate sheet or the Big Mac lab.   J-curve numbers: Net exports sheet.")
B("AD-AS: AD-AS sheet or the AD path / AD shock labs.   Phillips curve, Okun: Phillips sheet.   Labor with productivity: Labor sheet.")
B("Goods + money markets (PS6 Q5-Q6): Goods and money sheet or the G shock lab.")
B("Labs give a fixed worked layout for the most common textbook problems; sheets are better when the problem is unusual.")

H("Steps for a numeric problem", "steps")
N(1, "List every number with its variable. Watch percent versus decimal and 'BY' versus 'TO'.")
N(2, "Decide level or growth: levels give mm, M, e, RER; growth rates give gP, gV, gL, gi.")
N(3, "Decide short run or long run. Short run: price (or Pe) fixed. Long run: Y = Ybar and pie = pi.")
N(4, "Say which variable the question wants. Variables only mentioned are not targets.")
N(5, "Solve, then check the sign and size: does the direction match the economics?")

H("Multi-part problems", "parts")
B("Shared givens come first. Each part (a), (b) ... is solved from those givens unless it says 'then' or 'further'.")
B("In ASK write 'Ybar = 100, AD = 200 - 2P. (a) long run (b) AD1 = 180 - 2P short run'.")

doc("qc", "REF", "Concepts and Mix-ups", COL.ref)

H("Mix-ups", "mix")
M("percent versus percentage point: 8% to 10% is +2 points but +25 percent.")
M("'increases BY 3%' is a change; 'increases TO 3%' is a new level; 'from 8% to 10%' is before and after.")
M("level versus growth: gV = gP + gY - gM uses growth rates, V = PY/M uses levels.")
M("e is foreign currency per unit of domestic (base) currency. Swapping the base currency flips every direction and the numbers (1/e).")
M("lower demand for the OTHER currency is a lower SUPPLY of the base currency.")
M("procyclical (sign) versus leading (timing).")
M("short run (price or expected price fixed) versus long run (Y = Ybar).")
M("anticipated versus unanticipated money: only the unanticipated change moves output in period 1.")
M("money supply M versus monetary base BASE: M = mm x BASE.")
M("reserves RES = vault cash + deposits at the central bank; they are not the same as the monetary base.")
M("money demand falls when the interest rate rises (etai is negative), but rises with income.")
M("nominal versus real interest rate: i = r + expected inflation.")
M("peg: excess SUPPLY of the base currency at the peg means the central bank BUYS it; excess DEMAND means it SELLS.")
M("RER = e P / Pf is not the same as e. PPP says RER is constant, not that e is constant.")

H("Wording that changes the setup", "wording")
B("'each', 'both', 'initially' set the starting state; 'now', 'suppose', 'shock' introduce the changed state.")
B("'constant' for a level variable means its growth rate is zero.")
B("A 'net' or 'per person' quantity is not the aggregate; check the denominator.")
B("A question that names a value but does not ask for it (for example 'given P = 100') does not make that variable a target.")

doc("help", "HELP", "How to use this", COL.ref)

H("Keys everywhere", "keys")
B("Arrows move or scroll. ENTER opens / solves. ESC goes back. M = home menu. H = this help.")
B("TAB / shift-TAB: next / previous field, row or sub-header.")
B("Shortcuts (not while typing in a sheet or form): S solvers, V graphs, G glossary, F which-solver finder, Q concepts, E exam facts, P problem guide, A ask.")
B("Home screen: press 1-9, A, F or Q to jump straight to a tile.")
B("Home 3 opens all course notes in chapter order; Home 4 searches every passage. Options 3-7 from the earlier version are consolidated into these notes.")
B("Inside All course notes or its contents, F opens Find. Type keywords for live matches. Tab cycles All words, Any word and Exact phrase. Down selects results; Enter opens a passage; Esc returns to the list. N/B in a matched passage moves to the next/previous result. Your query and selected result are kept.")
B("In a notes page ENTER shows the contents list; in the contents list ENTER opens the section.")

H("Sheets", "sheets")
B("Column A = base case. Column B = what-if (change a few values). LEFT / RIGHT switches column, UP / DOWN picks a row.")
B("Type numbers. Press T to mark the row you want (target). ENTER solves. X loads an example. C clears.")
B("Mark nothing and ENTER finds everything it can derive. If column B differs from A, results show A, B and the direction.")
B("Rates: type 5 or 0.05 for 5%. A value of 1 or more is read as percent. Fractions like 1/3 work.")

H("Labs and graphs", "labs")
B("LEFT / RIGHT changes the mode. UP / DOWN or TAB moves between fields. X loads an example, R resets. ENTER computes.")
B("Graphs: arrow keys move the curve or point. Dashed lines show the original curve.")

H("Ask", "askhelp")
B("Type the problem in plain words with its numbers. Type ? alone for the cheat sheet.")
B("The answer comes first, then a short calculation, then the assumptions. D on the answer screen shows how the question was read (givens, targets, ignored text) and where it comes from in the notes.")
B("Step by step: add 'step by step' or 'show work'. Just the number: add 'just the answer'.")
B("If something needed is missing it says what it needs instead of guessing. 'Related notes only' means no calculation was possible.")
B("Several parts (a), (b), (c) share the givens that come first. Alternatives written as 'with 4 trips ... and 8 trips' are answered one by one.")
B("A course-specific offline assistant: it interprets supported words, numbers and equations and uses reviewed economic relationships. D shows its interpretation and sources; sheets give direct control.")
B("Long questions are fine (up to about 1500 characters). LEFT / RIGHT moves the cursor, DEL deletes, CLEAR empties.")

B("UP from the first text line opens the menu bar. Actions gives work, brief, normal, compare, baseline, undo, and new problem. On an Ask answer: W work, B brief, C compare, U undo.")
B("Baseline and Scenario identify the active context. Same / what if makes a scenario. Baseline returns to the original; undo restores up to eight earlier states. Missing inputs can be supplied in the next reply.")
H("Limits", "limits")
B("Only this unit: business cycles, AD-AS, Phillips/Okun, money, FX and PPP, regimes and crises, goods + money markets (Ch 9-12, PS5, PS6).")
B("Growth, Solow, saving and consumption-smoothing questions belong to the previous exam and are answered with a clear 'outside this unit'.")
B("Always check units and signs.")

doc("charts", "CHART", "Chart reading guide", COL.graph)

H("Diagrams you can draw", "diagrams")
B("AD-SRAS-LRAS: horizontal axis Y, vertical axis P. AD slopes down, LRAS vertical at Ybar, SRAS flat at the old price in the short run.")
B("FX market: horizontal axis quantity of the base currency, vertical axis e. Demand slopes down, supply slopes up; a peg is a horizontal line and the gap is the central bank trade.")
B("Goods and money markets: horizontal axis Y, vertical axis r. Goods-market curve slopes down, money-market curve slopes up.")
B("Price path: Y(t) around Ybar after a money shock; price rises until Y returns to Ybar.")

doc("sources", "SRC", "Sources and update log", COL.ref)

H("Incorporated sources (initial upload set)", "inv")
T({ "File", "Kind", "Units", "Used for" }, true)
T({ "BusinessCycle.pptx", "slides", "72 slides", "Ch 9 business cycle, co-movement" })
T({ "Chapter9.pdf", "chapter", "30 pages", "Ch 9 AD-AS, Phillips, exercises 4-14" })
T({ "Money.pptx", "slides", "65 slides", "money, multiplier, demand, velocity" })
T({ "Chapter10.pdf", "chapter", "24 pages", "Ch 10 exercises 2-10" })
T({ "ExchangeRateMarket1.pptx", "slides", "38 slides", "FX market, spot, forward, arbitrage" })
T({ "ExchangeRateMarket2.pptx", "slides", "44 slides", "RER, PPP, regimes, intervention, crises" })
T({ "Chapter11.pdf", "chapter", "17 pages", "Ch 11 exercises (FX, PPP)" })
T({ "Chapter12.pdf", "chapter", "19 pages", "Ch 12 exercises (peg, J-curve, regimes)" })
T({ "PS5-solution.pdf", "solutions", "10 pages", "regression checks: money, labor, AD-AS" })
T({ "PS6-solution.pdf", "solutions", "8 pages", "regression checks: FX, PPP, goods + money" })

H("Update log", "log")
B("v9: structured conversation frames, bounded undo, baseline/scenario comparison, missing-input replies, corrections, Actions and answer style keys. Reasoning paths restricted to reviewed model chains; mediated variables are never held fixed.")
B("v7: first replacement of the previous exam content. All initial uploads incorporated. Rules carry the file and slide / page / chapter tag shown under each note.")
B("Source tags in a note read like 'ExchangeRateMarket2.pptx 13' (slide 13) or 'Chapter 10 ex. 5'.")

H("Flagged items", "flags")
B("Picture-only slides (FRED charts and photos) were not read as data: BusinessCycle slides 8 and 10; Money slides 24, 31, 64; ExchangeRateMarket2 chart slides 23, 38-40. Their written captions were used.")
B("Slide figures that are only images (for example the numeric charts on ExchangeRateMarket2 slides 38-40) are described in words, not recomputed.")
B("Where a slide and a chapter exercise gave the same quantity with different notation (e as pounds-per-dollar versus dollars-per-pound), the notes follow the exercise or solution notation and state the base currency.")
B("Remaining coverage gaps: numeric covered-interest-parity problems are only partly covered (forward and arbitrage are answered from the notes plus the Forward sheet); the Taylor rule uses the Chapter 10 coefficients unless you type others.")

H("Adding a new source", "addsrc")
B("Send the new file. It is read, its rules are added to the notes with the file name and slide / page tag, conflicts with older sources are listed here, and the regression set is extended with its examples.")

----------------------------------------------------------------------
-- 11. GLOSSARY (fills GL; each entry points at a spot in the notes)
----------------------------------------------------------------------
do
  local function g(t, d, doc, key, r, c)
    GL[#GL + 1] = { t = t, d = d, doc = doc, key = key, r = r or "-", c = c or "" }
  end
  g("Acyclical", "A variable with no clear relation to the business cycle.", "ch9", "comove", "procyclical, countercyclical")
  g("Aggregate demand (AD)", "Relation between the price level and the output demanded: Y = a - bP, or Y = a + cM/P. Slopes down in (Y, P).", "ch9", "adas", "SRAS, LRAS")
  g("Aggregate supply: short run (SRAS)", "Price sticky: fixed price (horizontal) or Y = Ybar + bs(P - Pe) with expectations.", "ch9", "adas", "AD, expectations")
  g("Aggregate supply: long run (LRAS)", "Vertical at full-employment output Ybar.", "ch9", "adas", "Ybar")
  g("Anticipated money change", "Expected price rises right away, so output stays at Ybar and the price jumps to its new long-run value.", "ch9", "expect", "unanticipated")
  g("Appreciation", "The currency buys more foreign currency: e rises. Opposite of depreciation.", "ch11", "fxmarket", "depreciation, e")
  g("Arbitrage", "Buy where the currency is cheap, sell where it is dear; risk-free profit that equalizes the prices.", "ch11", "forward", "forward, speculation")
  g("Banking multiplier", "mm = (cu + 1)/(cu + res): money per dollar of monetary base.", "ch10", "multiplier", "cu, res, BASE")
  g("Base currency", "The currency whose price e is being quoted: e is units of the other currency per 1 base unit.", "ch11", "fxmarket", "e, supply and demand")
  g("Big Mac index", "Price of the same burger converted at the spot rate: prices above the US price mean an overvalued currency.", "ch11", "ppp", "RER, PPP")
  g("Business cycle", "Fluctuations of output around its long-run trend: expansions and recessions.", "ch9", "bc", "output gap, procyclical")
  g("Cash management", "Average cash = spending / (2 n) for n bank trips; more trips lower average cash and raise velocity.", "ch10", "cash", "velocity")
  g("Central bank tools", "Open-market operations, reserve requirements and lending to banks change BASE or the multiplier.", "ch10", "tools", "BASE, mm")
  g("Countercyclical", "Moves opposite to output over the cycle.", "ch9", "comove", "procyclical")
  g("Crowding out", "Higher G raises the interest rate and lowers investment and net exports.", "ch12", "goodsmoney", "goods market")
  g("Currency crisis", "Sudden loss of confidence forces a devaluation or float; often after over-borrowing and large deficits.", "ch12", "crisis", "peg, reserves")
  g("Currency ratio (cu)", "cu = CU / DEP: currency held by the public per dollar of deposits.", "ch10", "multiplier", "res, mm")
  g("Depreciation", "The currency buys less foreign currency: e falls.", "ch11", "fxmarket", "appreciation, e")
  g("Devaluation", "A deliberate rise in the pegged price of foreign currency (domestic currency worth less).", "ch12", "regimes", "peg, revaluation")
  g("Exchange rate (e)", "Foreign currency per unit of domestic (base) currency; higher e = appreciation.", "ch11", "fxmarket", "RER, base currency")
  g("Expected inflation (pie)", "Inflation people expect; enters the Phillips curve and the Fisher equation.", "ch9", "phillips", "Fisher, Phillips")
  g("Fisher equation", "i = r + expected inflation.", "ch10", "growth", "nominal rate, real rate")
  g("Fixed exchange rate (peg)", "Central bank trades foreign currency to hold e: buys with excess supply, sells with excess demand.", "ch12", "intervene", "intervention, band")
  g("Flexible exchange rate", "e is set by demand and supply with no systematic intervention.", "ch12", "prosandcons", "fixed, managed float")
  g("Forward rate", "Rate agreed today for exchanging currency at a future date.", "ch11", "forward", "spot, arbitrage")
  g("Full-employment output (Ybar)", "Potential output; LRAS is vertical here.", "ch9", "adas", "output gap")
  g("Intervention", "Central bank buying or selling foreign currency to move or hold e.", "ch12", "intervene", "peg, reserves")
  g("J-curve", "After a depreciation the trade balance falls first and rises later.", "ch12", "nex", "net exports, elasticity")
  g("Leading / lagging variable", "Timing relative to output: leads before, lags after. Not the same as procyclical.", "ch9", "comove", "procyclical")
  g("Monetary base (BASE)", "BASE = currency in circulation + bank reserves (CU + RES).", "ch10", "multiplier", "M, RES")
  g("Money demand", "Md = P L(Y, i): rises with P and Y, falls with the interest rate.", "ch10", "mdemand", "velocity, Fisher")
  g("Money multiplier", "M = mm x BASE with mm = (cu + 1)/(cu + res).", "ch10", "multiplier", "cu, res")
  g("Money supply (M)", "M = CU + DEP.", "ch10", "multiplier", "BASE, mm")
  g("Natural rate of unemployment (ubar)", "Unemployment rate at full employment; Phillips curve and Okun use u - ubar.", "ch9", "phillips", "Okun, Phillips")
  g("Net exports", "Value of exports minus value of imports; depends on the exchange rate and income.", "ch12", "nex", "J-curve")
  g("Okun's law", "Output gap = -ok (u - ubar).", "ch9", "phillips", "Phillips, output gap")
  g("Open-market operation", "Central bank buys or sells securities; changes BASE and the money supply.", "ch10", "tools", "BASE")
  g("Output gap", "(Y - Ybar)/Ybar; positive in a boom.", "ch9", "bc", "Okun, Ybar")
  g("Phillips curve (augmented)", "pi = pie - h (u - ubar).", "ch9", "phillips", "Okun, expected inflation")
  g("Procyclical", "Moves in the same direction as output over the cycle.", "ch9", "comove", "countercyclical")
  g("Purchasing power parity (PPP)", "RER constant: e changes by foreign inflation minus domestic inflation.", "ch11", "ppp", "RER")
  g("Real exchange rate (RER)", "RER = e P / Pf; above 1 = domestic goods dear (overvalued).", "ch11", "ppp", "PPP, Big Mac")
  g("Reserve ratio (res)", "res = RES / DEP: reserves banks hold per dollar of deposits.", "ch10", "multiplier", "cu, mm")
  g("Spot rate", "Exchange rate for immediate delivery.", "ch11", "forward", "forward")
  g("Taylor rule", "i = 0.01 + 0.5y + 1.5 pi: policy rate rises with inflation and activity.", "ch10", "taylor", "central bank")
  g("Unanticipated money change", "Expected price stays at the old value, so output rises above Ybar in the first period.", "ch9", "expect", "anticipated")
  g("Velocity of money (V)", "V = PY/M; gV = gP + gY - gM.", "ch10", "velocity", "quantity theory")
  table.sort(GL, function(a, b) return a.t:lower() < b.t:lower() end)
end

----------------------------------------------------------------------
-- 9. EVENTS (every handler is protected so one bug never freezes the calculator)
----------------------------------------------------------------------
GLX.init()
local function redraw() platform.window:invalidate() end

local function listSource() return (APP.listKind == "solve") and SOLVERS or GRAPHS end

local function guard(name, fn)
  return function(...)
    local ok, err = pcall(fn, ...)
    if not ok then
      APP.errmsg = name .. ": " .. tostring(err):gsub("^.-:%d+: ", "")
      APP.scr, APP.stack = "home", {}
    end
    redraw()
  end
end

function on.paint(gc)
  local w, h = platform.window:width(), platform.window:height()
  if w and w > 0 then SW = w end
  if h and h > 0 then SH = h end
  U.measure(gc)
  local ok, err = pcall(function() (PAINT[APP.scr] or PAINT.home)(gc) end)
  if not ok then
    U.setc(gc, COL.white); gc:fillRect(0, 0, SW, SH)
    U.setc(gc, COL.err); U.font(gc, "b", 9); U.text(gc, "Screen error (press ESC)", 6, 6)
    U.font(gc, "r", 7); U.setc(gc, COL.ink)
    local ln = {}
    U.wrap(gc, tostring(err), SW - 12, ln)
    for i = 1, math.min(10, #ln) do U.text(gc, ln[i], 6, 22 + (i - 1) * 10) end
    APP.errmsg = tostring(err):sub(1, 70)
    APP.scr, APP.stack = "home", {}
  end
end

on.resize = guard("resize", function() end)

on.arrowKey = guard("arrow", function(key)
  local s = APP.scr
  if s=="askmode" then
    if key=="left" or key=="right" then APP.modeChoice=APP.modeChoice=="new" and "baseline" or "new" end
    return
  end
  if s == "home" then
    local i, n = APP.homeSel, #HOME
    if key == "up" and i > 2 then i = i - 2
    elseif key == "down" and i + 2 <= n then i = i + 2
    elseif key == "left" and i % 2 == 0 then i = i - 1
    elseif key == "right" and i % 2 == 1 and i < n then i = i + 1 end
    APP.homeSel = i
  elseif s == "toc" then
    local n, page = #APP.doc.secs, (APP.tocVis or 8)
    if key == "up" then APP.tocSel = APP.tocSel - 1 elseif key == "down" then APP.tocSel = APP.tocSel + 1
    elseif key == "left" then APP.tocSel = APP.tocSel - page else APP.tocSel = APP.tocSel + page end
    APP.tocSel = U.clamp(APP.tocSel, 1, n)
  elseif s == "list" then
    local k, n, page = APP.listKind, #listSource(), (APP.listVis or 5)
    local i = APP.listSel[k]
    if key == "up" then i = i - 1 elseif key == "down" then i = i + 1 elseif key == "left" then i = i - page else i = i + page end
    APP.listSel[k] = U.clamp(i, 1, n)
  elseif s == "doc" or s == "result" then
    local v = (s == "doc") and APP.docView or APP.resView
    if key == "up" then viewScroll(v, -2) elseif key == "down" then viewScroll(v, 2)
    elseif key == "left" then viewScroll(v, -(v.vis - 1)) else viewScroll(v, v.vis - 1) end
  elseif s == "form" then
    local st = FORM.state(APP.tool)
    if key == "up" then FORM.move(APP.tool, st, -1) elseif key == "down" then FORM.move(APP.tool, st, 1)
    elseif key == "left" then FORM.setMode(APP.tool, st, -1) else FORM.setMode(APP.tool, st, 1) end
  elseif s == "sheet" then
    local st, D = APP.sheet, ENG.dom[APP.sheet.dom]
    if key == "up" then st.sel = st.sel - 1 elseif key == "down" then st.sel = st.sel + 1
    elseif key == "left" then st.col = 1 else st.col = 2 end
    st.sel = U.clamp(st.sel, 1, #D.vars)
    st.err, st.note = nil, nil
  elseif s == "ask" then
    local a = APP.ask
    if a.focus == "menu" then
      if key == "up" then ASKX.menuMove(-1) elseif key == "down" then ASKX.menuMove(1) end
    elseif a.focus == "bar" then
      local n = #ASKX.barItems()
      if key == "left" then a.bar = (a.bar - 2) % n + 1
      elseif key == "right" then a.bar = a.bar % n + 1
      elseif key == "down" then a.focus = "edit" end
    elseif a.focus == "sug" then
      if key == "up" then ASKX.sugUp() elseif key == "down" then ASKX.sugDown()
      else ASKX.move(key == "left" and -1 or 1) end
    else
      if key == "left" then ASKX.move(-1)
      elseif key == "right" then ASKX.move(1)
      elseif key == "down" then
        if not ASKX.vmove(1) then ASKX.sugDown() end
      elseif key == "up" then
        if not ASKX.vmove(-1) then a.focus = "bar" end
      end
    end
  elseif s == "gloss" then
    if key == "up" then APP.glSel = APP.glSel - 1 elseif key == "down" then APP.glSel = APP.glSel + 1
    elseif key == "left" then GLX.jumpLetter(-1) else GLX.jumpLetter(1) end
    APP.glSel = U.clamp(APP.glSel, 1, #GL)
  elseif s == "gcard" then
    if key == "up" then viewScroll(APP.glView, -2) elseif key == "down" then viewScroll(APP.glView, 2)
    else
      APP.glSel = U.clamp(APP.glSel + ((key == "left") and -1 or 1), 1, #GL)
      NAV.back(); GLX.openCard()
    end
  elseif s == "plot" then
    GR[APP.plot.kind].key(APP.plot, key)
  end
end)

on.enterKey = guard("enter", function()
  local s = APP.scr
  if s=="askmode" then
    if APP.modeChoice=="baseline" and not ASK.session.baseline then return end
    if APP.modeChoice=="baseline" then ASK.answer("baseline") end
    ASK.session.inputMode=APP.modeChoice;ASK.session.pending=nil
    NAV.back()
    if APP.scr=="result" and APP.stack[#APP.stack]=="ask" then NAV.back() end
    APP.ask.focus="edit";ASKX.refresh();return
  end
  if s == "home" then NAV.go(HOME[APP.homeSel].go)
  elseif s == "toc" then
    local d = APP.doc
    APP.docView.pend = d.secs[APP.tocSel].item
    NAV.push("doc")
  elseif s == "doc" then
    local d, v = APP.doc, APP.docView
    if v.rows and v.rows[v.top] then
      local item = v.rows[v.top].item
      for i = 1, #d.secs do if d.secs[i].item <= item + 1 then APP.tocSel = i end end
    end
    if APP.stack[#APP.stack] == "toc" then NAV.back() else NAV.push("toc") end
  elseif s == "list" then
    local tool = listSource()[APP.listSel[APP.listKind]]
    if tool.doc then
      NAV.openDoc(tool.doc, nil, false, false)
    elseif tool.sheet then
      APP.sheet = SHX.state(tool.sheet)
      NAV.push("sheet")
    else
      APP.tool = tool
      FORM.state(APP.tool)
      NAV.push("form")
    end
  elseif s == "form" then FORM.submit(APP.tool, FORM.state(APP.tool))
  elseif s == "sheet" then SHX.submit(APP.sheet)
  elseif s == "ask" then
    local a = APP.ask
    if a.focus == "menu" then ASKX.menuChoose()
    elseif a.focus == "bar" then ASKX.openMenu(ASKX.barItems()[a.bar])
    else ASKX.submit() end
  elseif s == "result" or s == "plot" then NAV.back()
  elseif s == "gloss" then GLX.openCard()
  elseif s == "gcard" then
    local g = GL[APP.glSel]
    NAV.openDoc(g.doc, g.key, false, false)
  end
end)

on.escapeKey = guard("escape", function()
  APP.errmsg = nil
  if APP.scr == "ask" then
    local a = APP.ask
    if a.focus == "menu" then ASKX.closeMenu() return end
    if a.focus ~= "edit" then a.focus = "edit" return end
  end
  NAV.back()
end)

on.tabKey = guard("tab", function()
  local s = APP.scr
  if s == "form" then FORM.move(APP.tool, FORM.state(APP.tool), 1)
  elseif s == "sheet" then
    local st = APP.sheet
    st.sel = U.clamp(st.sel + 1, 1, #ENG.dom[st.dom].vars)
  elseif s == "ask" then
    if APP.ask.focus ~= "menu" and not APP.ask.finder then ASKX.accept() end
  elseif s == "doc" then viewJump(APP.docView, 1)
  elseif s == "result" then viewJump(APP.resView, 1) end
end)

on.backtabKey = guard("backtab", function()
  local s = APP.scr
  if s=="ask" and not APP.ask.finder then ASKX.requestMode(ASK.session.inputMode=="baseline" and "new" or "baseline")
  elseif s == "form" then FORM.move(APP.tool, FORM.state(APP.tool), -1)
  elseif s == "sheet" then
    local st = APP.sheet
    st.sel = U.clamp(st.sel - 1, 1, #ENG.dom[st.dom].vars)
  elseif s == "doc" then viewJump(APP.docView, -1)
  elseif s == "result" then viewJump(APP.resView, -1) end
end)

local function editField(fn)
  if APP.scr == "form" then
    local tool = APP.tool
    local st = FORM.state(tool)
    local mode = tool.modes[st.mode]
    local fd = mode.fields[FORM.focusables(mode)[st.focus]]
    st.vals[fd.k] = fn(st.vals[fd.k] or "")
    if st.errKey == fd.k then st.err, st.errKey = nil, nil end
  elseif APP.scr == "sheet" then
    local st = APP.sheet
    local col, v = SHX.cell(st)
    local nv = fn(col[v.name] or "")
    col[v.name] = (nv ~= "") and nv or nil
    st.err, st.note = nil, nil
  end
end

local function dropLast(s)
  -- remove one character (handles the 3-byte unicode minus if ever stored)
  return s:sub(1, -2)
end

local function askDel()
  local a = APP.ask
  if a.focus == "menu" then ASKX.menuDelete() else ASKX.backspace() end
end
on.backspaceKey = guard("backspace", function() if APP.scr == "ask" then askDel() else editField(dropLast) end end)
on.deleteKey = guard("delete", function() if APP.scr == "ask" then askDel() else editField(dropLast) end end)
on.clearKey = guard("clear", function() if APP.scr == "ask" then ASKX.clear() else editField(function() return "" end) end end)

local SHORTCUT = { g = "@gloss", f = "@find", q = "qc", s = "@solve", v = "@graph", p = "guide", a = "@ask", e = "facts", i = "sources", c = "charts" }

on.charIn = guard("char", function(ch)
  local s = APP.scr
  if s == "ask" then
    if APP.ask.focus == "menu" then return end
    ASKX.insert(ch)
    return
  end
  local isEntry = ch:match("^[%d%./%-]$") or ch == "\226\136\146"
  if (s == "form" or s == "sheet") and isEntry then
    editField(function(cur) return U.typeChar(cur, ch) end)
    return
  end
  local c = ch:lower()
  if s=="result" and APP.stack[#APP.stack]=="ask" and not APP.ask.finder and (c=="n" or c=="l") then
    ASKX.requestMode(c=="n" and "new" or "baseline");return
  end
  if s == "gloss" then
    if c:match("^%a$") then
      local up = c:upper()
      if GLX.first[up] then APP.glSel = GLX.first[up]
      else
        for i = 1, #GLX.letters do
          if GLX.letters[i] > up then APP.glSel = GLX.first[GLX.letters[i]] break end
        end
      end
    end
    return
  end
  if s == "form" then
    if c == "x" then FORM.loadExample(APP.tool, FORM.state(APP.tool)) return end
    if c == "r" then FORM.reset(APP.tool, FORM.state(APP.tool)) return end
  end
  if s == "sheet" then
    local st = APP.sheet
    if c == "t" then
      local v = ENG.dom[st.dom].vars[st.sel]
      st.T[v.name] = (not st.T[v.name]) or nil
      return
    elseif c == "x" then SHEET.loadExample(st) return
    elseif c == "c" then SHEET.clear(st) return end
  end
  if s == "result" and APP.stack[#APP.stack]=="ask" then
    local action={w="show work",b="just answer",c="compare with baseline",u="undo"}
    if action[c] then ASKX.runAction(action[c]); return end
  end
  if s == "result" and (c == "d") and APP.resHasDet then
    ASKX.toggleDet()
    return
  end
  if s == "result" and APP.openers and ch:match("^[1-9]$") then
    local op = APP.openers[tonumber(ch)]
    if op and op.tool then
      if op.tool.sheet then
        APP.sheet = SHX.state(op.tool.sheet)
        if op.given or op.given2 or op.tg then SHEET.fill(APP.sheet, op.given, op.given2, op.tg) end
        NAV.push("sheet")
      else
        APP.tool = op.tool
        FORM.state(APP.tool)
        NAV.push("form")
      end
    elseif op then NAV.openDoc(op.doc, op.key, false, false, op.item) end
    return
  end
  if s == "home" then
    local up = ch:upper()
    for i = 1, #HOME do
      if HOME[i].key == up then APP.homeSel = i; NAV.go(HOME[i].go) return end
    end
  end
  if c == "m" then NAV.home()
  elseif c == "h" then NAV.openDoc("help", nil, true, false)
  elseif SHORTCUT[c] and s ~= "form" and s ~= "sheet" then NAV.go(SHORTCUT[c])
  elseif SHORTCUT[c] and (c == "s" or c == "v" or c == "g" or c == "a") and (s == "form" or s == "sheet") then NAV.go(SHORTCUT[c])
  end
end)

-- Added study explanations, derived from the models already in this app.
-- These are study commentary, not verbatim passages from unseen course files.
local NOTES_SUPPLEMENT = {
ch9=[=[
## Reading a qualitative macroeconomics question
Start by identifying the experiment. What changes, what is held fixed, which variables are outcomes, and does the question concern the short run, the next period, or the long run? The same change in money can have different implications at different horizons. Write the initial equilibrium before describing the shock so you do not accidentally compare the new situation with a different starting point.
Distinguish a movement along a curve from a shift of the curve. A change in the variable on an axis ordinarily moves the economy along a fixed curve; a change in an underlying parameter shifts it. In an AD diagram, a new price level changes the quantity demanded along AD. A new nominal money supply changes real balances at every given price, shifting AD in this course model.
A statement such as output increases is incomplete unless the comparison is clear. It may mean output is higher than before the shock, higher than potential output, or growing faster than last period. Output can fall while remaining above potential. A positive output gap can shrink even though the level of output remains high.
## Business cycles, trends, and timing
A business cycle describes fluctuations around a longer-run trend rather than a requirement that the economy repeat a fixed schedule. An expansion raises economic activity; a recession lowers it. Potential output describes sustainable output at normal resource utilization, not the largest quantity physically possible in an emergency.
Procyclical and countercyclical describe the sign of co-movement with output. Leading, coincident, and lagging describe timing. A variable can be procyclical and leading, procyclical and lagging, or countercyclical and leading. An exam statement that substitutes one classification for the other changes the meaning of the question.
Unemployment is generally countercyclical in the course model: when output is below potential, firms use fewer workers and unemployment is above its natural rate. Employment and production generally move together. A particular measure can be noisy, so use the classifications specified in the course rather than assuming every series has the same timing.
## Price levels, inflation, and real quantities
The price level is a level such as P=100. Inflation is the percentage change in that level. A rise in P from 100 to 105 means five percent inflation over the interval; it does not mean inflation has risen by five percentage points unless the previous inflation rate was zero. Lower inflation still permits the price level to rise.
Nominal output is P times real output. Real output strips out the price level. If nominal output increases, real production need not increase: the change can come from prices, quantities, or both. Identify which output measure appears in a formula before interpreting it.
## Choosing the correct aggregate-supply model
The app contains several distinct short-run models. In the fixed-price exercise, P remains at its initial value within the short-run comparison, and output is read from AD. In the expectations model, output and price are solved jointly from AD and Y=Ybar+bs(P-Pe), while expected price is predetermined. In the dynamic PS5 model, current output is determined at the current price and the price adjusts next period.
Do not combine restrictions from different models unless the question explicitly does so. Setting both P fixed and an expectations-based SRAS equation can impose an extra restriction not intended by the problem. Likewise, imposing Y=Ybar in a short-run disequilibrium exercise eliminates the output gap the question asks you to calculate.
In the expectations model, actual price above expected price raises output relative to potential when bs is positive. If expected price rises while actual price is unchanged, output falls. This is a supply-side expectations effect, not a movement of the underlying potential-output level.
## Demand shocks: a complete verbal chain
With a fixed short-run price, higher nominal money raises real money balances M/P. In the course AD specification, the larger real-balance term raises demand and output. If potential output has not changed, output rises above Ybar. Subsequent price adjustment reduces real balances until demand again equals potential output.
In the long run, a permanent monetary expansion raises the price level rather than permanent real output under the maintained monetary-neutrality assumptions. The conclusion depends on potential output and the other AD parameters staying fixed. A productivity change or another simultaneous real shock can change the long-run output conclusion.
A negative demand shock reverses the sequence. Output falls at the initial price; the economy has a negative output gap; price adjustment supports real demand over time; and output returns to potential if no real supply parameter changed. The statement output returns to potential does not mean the original price returns.
## Supply and productivity shocks
A productivity improvement can raise potential output and shift labor demand. In the long-run AD-AS comparison, higher Ybar requires a lower price level along an unchanged downward-sloping AD curve. A negative productivity shock lowers potential output and generally raises the long-run price level in that setup.
The immediate response depends on the short-run assumptions. In a strictly fixed-price exercise, unchanged AD and unchanged current P imply unchanged current demand even when Ybar changes. The output gap changes because the benchmark changes. This differs from an exercise in which the short-run supply curve itself shifts and the price adjusts immediately.
## Price adjustment one period at a time
Use Yt=a+c Mt/Pt first. Then use Pt+1=Pt+lambda(Yt-Ybar). Only after obtaining Pt+1 should you compute Yt+1 using next period's money supply and price. In the path lab the coefficient on M/P is called b; in the AD sheet it is c. This is a naming difference between interfaces, not a different economic equation.
For a=300, c=30, Ybar=500, M=40 and P=6, output is 500 and the next price remains 6. If M rises to 50 while current P is still 6, current output becomes 550 and the next price is 7 when lambda=.02. If M remains 50, next-period output is 300+1500/7, approximately 514.286, not 550.
A positive gap raises the next price when lambda is positive; a negative gap lowers it. The current price is an input to the current period, not an unknown to be adjusted retroactively. A large adjustment coefficient can generate overshooting or instability in a discrete model, so convergence is not guaranteed by a directional story alone.
## Phillips curve, expected inflation, and the natural rate
The augmented Phillips curve relates inflation to expected inflation and the unemployment gap. When unemployment equals its natural rate, actual inflation equals expected inflation in this specification. Unemployment below the natural rate creates upward pressure on inflation relative to expectations; unemployment above it creates downward pressure.
Higher expected inflation shifts the relation: at the same unemployment rate, actual inflation is higher. A policymaker cannot maintain permanently low unemployment merely by repeating an anticipated inflation policy if expectations adjust and the natural rate is unchanged. Distinguish a surprise from a permanently revised expectation.
Okun's law connects the unemployment gap with the output gap. An unemployment gap of two percentage points is .02 when rates are decimals. With an Okun coefficient of two, the corresponding output gap is minus .04, or minus four percent. Do not multiply the unemployment level by the coefficient without first subtracting the natural rate.
## Labor demand, supply, and marginal product
For a competitive firm, the labor-demand condition equates the real wage with the marginal product of labor under the course assumptions. The real wage measures purchasing power; the nominal wage is the monetary payment. A change in the price level alone changes the real wage if the nominal wage is fixed.
In Y=A(a1 N-a2 N^2), marginal product is A(a1-2a2 N). Higher A raises marginal product at a given employment level, shifting labor demand. Solve that condition together with labor supply to determine the equilibrium employment and wage; productivity alone does not tell you employment without the supply response.
Substitute equilibrium employment into the production function after solving the labor market. Output is not marginal product times employment when marginal product varies with employment. The production function gives the total; its derivative gives the contribution of an additional unit of labor.
]=],
ch10=[=[
## Money is an asset held, not income earned
Money demand is a desired stock of liquid assets at a point in time. Income is a flow earned or produced over an interval. A person can have high income and low money holdings if money is received and spent frequently. Money demand is not a desire to be wealthy and is not the same as demand for a bank loan.
The three functions of money answer different definitional questions. Medium of exchange concerns paying for goods, unit of account concerns quoting and comparing prices, and store of value concerns transferring purchasing power over time. An asset can be an excellent store of value without being commonly accepted as a medium of exchange.
## Nominal versus real money balances
Nominal balances are measured in money units; real balances divide nominal holdings by the price level. If every price doubles, the same nominal balances buy half as much. To preserve a given real balance when P doubles, nominal holdings must double.
The relation Md=P L(Y,i) separates these concepts. L is real money demand, while Md is nominal money demand. Higher P raises Md proportionally with Y and i fixed, but it does not change L. An answer that says money demand rises should specify which measure is being discussed.
## Transactions and opportunity cost
Higher real income generally increases the volume of transactions, increasing desired real balances under the maintained demand function. The income elasticity measures the proportional response, not the absolute number of monetary units added. A coefficient such as .2 on income in a linear demand equation is a slope, not automatically an elasticity.
The nominal interest rate measures the return forgone by holding a non-interest-bearing balance rather than an interest-bearing asset in the simple model. Higher i therefore reduces desired balances when the interest coefficient has the usual sign. If the money asset itself earns interest, the relevant opportunity cost is a return differential; use the course's specified model.
Expected inflation can raise the nominal rate through the Fisher relation when the real rate is fixed. In that chain, expected inflation affects money demand through the opportunity cost of holding money. Do not count both the expected-inflation change and its induced nominal-rate change as two independent shocks unless the question specifies separate interventions.
## Solving a linear money-demand function
For L=500+.2Y-1000i, substitute the interest rate as a decimal. At Y=1000 and i=.1, real money demand is 600. If P=100, nominal demand is 60000. Under money-market equilibrium M=Md, velocity is 1000/600, approximately 1.667.
At the same Y and i, a higher price level changes nominal demand but leaves real demand unchanged. At the same P and i, higher Y changes both real and nominal demand. At the same P and Y, higher i lowers both. These statements assume the evaluated demand remains economically meaningful and nonnegative.
## Velocity: interpretation before arithmetic
Velocity V=PY/M is nominal spending or nominal output per unit of money over the chosen interval. Its units depend on the time interval. A value of two per year is not directly comparable with two per month. Changes in payment timing and desired liquidity can alter velocity even when real income is unchanged.
Use the right experiment. If M is held fixed, higher P or higher Y raises V by the identity. If holdings adjust to money demand M=P L(Y,i), substitute that relation first and obtain V=Y/L(Y,i). Then a price-level change alone cancels out. The different conclusions reflect different maintained restrictions.
## Velocity when real income changes
For L=L0+LY Y-Li i, the derivative is dV/dY=(L0-Li i)/L^2. With the interest rate fixed, an income increase raises velocity if L0-Li i is positive, leaves it unchanged if that term is zero, and lowers velocity if it is negative, provided Y and L are positive.
The economically useful comparison is proportional: d ln V/d ln Y=1-etaY, where etaY=LY Y/L for this linear demand function. Velocity rises if the income elasticity of money demand is below one. Merely observing that LY is below one is not enough, because a slope and an elasticity differ.
In the 500+.2Y-1000i example, L0-Li i=500-1000i. At i=.1 the expression is 400, so higher income raises velocity. At i=.5 the expression is zero. Above .5 the income effect reverses wherever real demand stays positive. A question referring to unseen Part (a) values requires the starting i before an unconditional answer is justified.
## Velocity when interest or prices change
For the same linear function, dV/di=Li Y/L^2. If Li is positive, higher nominal interest lowers the denominator while Y stays fixed, increasing velocity. A decrease in i reverses that result. This is a local comparative-static result within the domain where demand is positive.
Under M=P L(Y,i), P cancels exactly from velocity. A higher P increases nominal output and nominal money holdings proportionally, so their ratio stays constant. Neither Y nor L changes in that particular experiment. The cancellation does not imply prices never matter under a different monetary restriction.
## Growth rates, elasticities, and approximations
The additive growth relation gV=gP+gY-gM is exact for continuously compounded log changes and a first-order approximation for ordinary finite percentage changes. For ordinary gross growth factors the exact identity is 1+gV=(1+gP)(1+gY)/(1+gM). Use the additive relation when the course asks for its growth-rate approximation.
For example, prices up five percent, output up three percent, and money down one percent imply an approximate velocity increase of nine percent. The exact finite-change value is 1.05 times 1.03 divided by .99 minus one, approximately 9.242 percent. These differ because finite changes include interaction terms.
The real-demand growth approximation is gL=etaY gY+etai gi. Interest elasticity is generally negative. If i rises from .10 to .11, its relative increase is ten percent but its level rises by one percentage point. Substituting .01 for a ten-percent proportional change in gi changes the meaning of the equation.
## Fisher relation and expected inflation
The approximate Fisher relation is i=r+expected inflation. If r is fixed and expected inflation rises, i rises approximately one for one in percentage points. A change from expected inflation of two percent to four percent adds two percentage points to the nominal rate; it is also a doubling of the expected-inflation rate, a different proportional statement.
The exact gross-return relation is 1+i=(1+r)(1+expected inflation) in the deterministic version. The additive relation omits the product term. Keep expected inflation distinct from realized inflation when the question asks about ex ante and ex post real returns.
## Cash-management intuition
If spending is spread evenly between withdrawals, cash declines from the withdrawal amount to zero, so average holdings equal half the withdrawal. With n equally spaced trips, withdrawal size is spending/n and average holdings are spending/(2n). More trips reduce average cash holdings and raise turnover of the balances held.
This result depends on the timing assumptions. A sudden purchase immediately after withdrawing does not trace the same triangular cash path as smooth spending. Use the specified frequency and interval consistently: monthly spending with annual trips is a unit mismatch.
## The monetary base and the money supply
The public holds currency CU and bank deposits DEP; these add to money supply M. Bank reserves RES plus public currency CU add to the monetary base. A bank's reserves are not also counted as the public's currency in M. Deposits that banks hold at the central bank are reserves, not household checking deposits.
The currency ratio cu=CU/DEP and reserve ratio res=RES/DEP share deposits as a denominator. A currency ratio of .2 means currency is twenty percent of deposits, not twenty percent of the money supply. With cu=.2, currency is .2/1.2 of M, or about 16.667 percent.
Derive the multiplier by dividing M=(1+cu)DEP by BASE=(cu+res)DEP. The result mm=(1+cu)/(cu+res) does not require memorizing a separate formula for every component. Once deposits are known, currency and reserves follow by multiplying by their ratios.
## Multiplier comparative statics and assumptions
Holding the two ratios fixed, a larger monetary base raises the money supply proportionally. Holding BASE and cu fixed, a higher reserve ratio lowers the multiplier and M because each unit of deposits requires more reserves. This is a money-supply mechanism, not a money-demand shift.
The effect of a higher currency ratio depends on the reserve ratio. The derivative of mm with respect to cu is (res-1)/(cu+res)^2. For the usual case res<1, a public shift toward currency lowers the multiplier. At res=1 the multiplier is one regardless of cu. This qualification explains why assumptions matter in a qualitative sign claim.
Several changes can work in opposite directions. A higher base raises M while a higher reserve ratio lowers the multiplier. Without magnitudes, the net money-supply effect is not determined. Do not assume the first named cause dominates or add percentage effects without a valid approximation.
## Central bank tools and policy rules
In the simple balance-sheet description, central bank security purchases increase the monetary base, while sales decrease it. A change in the discount rate or reserve requirements works through incentives or constraints on bank behavior. Distinguish the policy instrument from the intermediate financial variable and the final economic outcome.
A Taylor rule is a policy reaction equation, not the money-demand function. Higher inflation or stronger activity leads to a higher targeted nominal interest rate under positive reaction coefficients. Use the exact activity measure named in the rule; output growth and the output gap are not interchangeable.
When inflation rises and policy raises the nominal rate by more than one for one in percentage points, the implied real rate rises if expectations move with inflation as assumed. Whether activity then falls requires the rest of the model. The policy rule alone describes the response of the instrument.
]=],
ch11=[=[
## Write the exchange-rate quote before answering
An exchange rate is a price with units. If e is Canadian dollars per pound, a higher e means one pound buys more Canadian dollars: the pound appreciates and the Canadian dollar depreciates. If the quote is inverted, the numerical direction reverses while the economic event is the same.
Reciprocal rates do not have opposite finite percentage changes of the same size. If e rises from two to 2.2, it rises ten percent. Its reciprocal falls from .5 to about .4545, a decline of about 9.091 percent. For small changes, opposite percentage changes are a useful approximation.
Before using a formula involving e, label domestic, foreign, base currency, and quote currency. The market diagram may call the traded currency the base currency, while a PPP question defines domestic from the perspective of a country. They coincide only if you choose them that way.
## Demand for a currency and supply of a currency
People demand a currency to buy goods or assets denominated in it; they supply another currency in the exchange. A lower demand for foreign currency can therefore mean a lower supply of the domestic currency. Identify which currency is traded in the diagram instead of automatically shifting its demand curve.
In Qd=Da-Db e with positive Db, a higher price of the base currency lowers quantity demanded along the demand curve. A rise in Da shifts demand right: at each exchange rate, buyers want more base currency. In Qs=Sa+Sb e with positive Sb, a higher exchange rate increases quantity supplied along supply.
With demand increasing and supply fixed, the base currency appreciates and equilibrium quantity rises. With supply increasing and demand fixed, the base currency depreciates and quantity rises. A leftward shift reverses the corresponding directions. These are flexible-price market outcomes, not the defended outcome under a peg.
## Quantity traded is not value traded
Setting Qd=Qs gives the equilibrium exchange rate. Substitute it into either curve to find the quantity of the base currency. Multiply that quantity by e to find how much quote currency changes hands. If millions are the quantity units, the product is millions of quote-currency units.
For Qd=75-10e and Qs=45+10e, equilibrium e is 1.5 and quantity is 60. When e is Canadian dollars per pound, this is 60 pounds and 90 Canadian dollars in the model's quantity units. Reporting 90 as the number of pounds confuses quantity with value.
## Spot transactions, forwards, and speculation
A spot exchange is a current exchange at the spot rate. A forward contract fixes a rate today for an exchange at a later date. The forward rate is a contract price; an expected future spot rate is a forecast. Equality between them is an additional hypothesis, not a definition.
With both rates quoted in the same units and for a long position buying one unit of the base currency forward, payoff at maturity in quote-currency units is the realized future spot rate minus the forward rate. Expected payoff substitutes the expected spot rate. A negative payoff means the position loses money; reversing the position reverses the sign.
An apparent rate difference across locations permits arbitrage only after matching quote conventions, timing, and transaction costs. Buy the currency where it is cheaper and sell where it is dearer. Comparing a quote with its reciprocal without converting units can create a fictional profit opportunity.
## The real exchange rate as a relative price
With e measured as foreign currency per domestic currency, eP converts the domestic basket's price into foreign currency. Divide by Pf to compare the baskets in the same units: RER=eP/Pf. A higher RER means domestic goods are relatively more expensive under this convention.
A nominal appreciation raises RER if domestic and foreign prices are fixed. Higher domestic prices also raise RER at a fixed nominal quote. Higher foreign prices lower RER when e and P are fixed. A real appreciation can occur even when the domestic currency depreciates nominally if domestic inflation is sufficiently greater.
The benchmark RER=1 requires comparable baskets or a one-good law-of-one-price interpretation. General price indices can use arbitrary base years, so an RER above one is not automatically evidence of overvaluation without the course's normalization or PPP benchmark. The Big Mac exercises explicitly supply a common-good comparison.
## Purchasing power parity in levels and changes
Absolute PPP in the one-basket model sets eP=Pf, so e_PPP=Pf/P. Relative PPP keeps the real exchange rate constant over time and relates exchange-rate changes to inflation differences. Constant does not necessarily mean numerically equal to one when indices or an initial benchmark are used.
Using the course convention, the approximate rate is ge=foreign inflation-domestic inflation. Higher domestic inflation therefore predicts domestic nominal depreciation. If the quote is domestic currency per foreign currency, the formula changes sign; the currency prediction does not.
The exact gross-change version under constant RER is e1/e0=(Pf1/Pf0)/(P1/P0). Inflation rates of fifteen percent domestically and .6 percent abroad imply an exact nominal change of 1.006/1.15-1, about minus 12.522 percent. The difference formula gives minus 14.4 percent as the course's approximation.
## Overvaluation, undervaluation, and percent denominators
For the normalized one-good comparison, RER-1 measures the relative domestic price premium using the foreign benchmark as the denominator. A value .131 means the domestic good costs 13.1 percent more at the market quote. It does not automatically mean the exchange rate must fall exactly 13.1 percent to eliminate the premium.
To reach PPP with prices fixed, e must move from its current value to Pf/P. The required proportional exchange-rate change is 1/RER-1. If RER=1.131, the required depreciation is about 11.583 percent. The premium and the corrective percentage have different denominators.
State which country is domestic before assigning the predicted appreciation. A cheap Japanese Big Mac relative to a comparable foreign one indicates yen undervaluation only after converting prices consistently. Inverting domestic and foreign inverts the relative-price ratio and changes the reported percentage.
## What PPP does and does not establish
PPP is a benchmark linking relative prices and nominal exchange rates. Transport costs, nontraded goods, product differences, market segmentation, and other frictions can prevent exact equality. Within an exercise that assumes PPP, use the restriction; outside it, do not treat every observed deviation as a guaranteed short-run arbitrage profit.
For a true/false statement, identify whether it claims nominal equality, real-rate constancy, a directional inflation prediction, or a numerical percentage. A correct directional prediction can accompany a wrong magnitude. Check both parts before accepting the whole statement.
]=],
ch12=[=[
## Exports, imports, and a consistent currency unit
Net exports are the value of exports minus the value of imports. If export price P is domestic currency and foreign import price Pf is foreign currency, convert the latter into domestic currency before subtracting. With e foreign per domestic, imports cost QIM Pf/e in domestic currency.
A nominal depreciation is a fall in e under this convention. At fixed foreign prices and quantities, each unit of imports costs more domestic currency because Pf/e rises. The immediate import bill can therefore rise even though the depreciation is eventually expected to make domestic goods more competitive.
Higher domestic income can raise import demand and reduce net exports when foreign demand and other variables are fixed. Higher foreign income can raise demand for domestic exports. The direction of a relative-price change and the income effect are distinct mechanisms and can offset each other.
## The J-curve separates prices from quantities
In the short run, contracts and slow substitution may keep import and export quantities nearly fixed. A depreciation then increases the domestic-currency import bill and can worsen the trade balance. Over time, buyers may switch toward relatively cheaper domestic goods, export volume can rise, and import volume can fall.
The J-curve describes an initial deterioration followed by improvement under those conditions; it is not an accounting identity or a guarantee for every economy. Whether the later volume response outweighs the price effect depends on the responsiveness of demand. An exam question may explicitly impose fixed quantities first and new quantities later.
For a numerical comparison, compute the export and import values separately in each case. Reusing the original exchange rate in the import conversion while changing the exchange rate elsewhere creates an inconsistent scenario. In a sheet, blank scenario cells inherit baseline inputs, so enter changed quantities as well as the new rate when the later case supplies them.
## Floating exchange rates versus pegs
With a floating exchange rate, market demand and supply determine e without a commitment to defend one specific rate. Under a peg, the central bank stands ready to trade at the announced rate. A market shock then creates excess demand or supply at that fixed price, and intervention absorbs the imbalance while the peg survives.
Market equilibrium without intervention and the defended exchange rate are different objects. Solve the uncontrolled rate to determine the direction of pressure, then evaluate quantities at the peg to calculate intervention. Substituting the uncontrolled rate into the intervention formula removes the very imbalance being measured.
An exchange-rate band permits movement within lower and upper bounds. If the uncontrolled equilibrium is inside the band, no defense is required in the simple exercise. If it lies outside, evaluate demand and supply at the relevant boundary; intervention holds the rate there rather than at the uncontrolled equilibrium.
## Which currency does the central bank buy?
Start with the currency being traded in the diagram. At the peg, Qs greater than Qd is excess supply of that base currency. Someone must absorb it to prevent the price from falling; the defending bank buys the base currency and supplies the quote currency. If Qd exceeds Qs, the bank sells base currency instead.
Currency names matter for reserves. If the base currency in the diagram is the foreign reserve currency, selling it reduces the central bank's foreign reserves. Buying it increases those reserves. If the diagram's base currency is domestic, reverse the mapping before describing reserves. The arithmetic sign alone does not name the asset.
In the example with dollars priced at 25 pesos and excess supply of 50 million dollars, the bank buys 50 million dollars and pays 1250 million pesos. In an example with excess demand for pounds, defending the quoted price requires selling pounds. The same buy-excess-supply rule works in both cases.
## Intervention, money creation, and sterilization
Buying foreign currency with newly issued domestic monetary liabilities can expand the monetary base. Selling foreign currency and receiving domestic money can contract it. This connects the exchange-rate defense to domestic monetary conditions in the simple balance-sheet model.
Sterilization uses an offsetting domestic-asset operation to counter the monetary-base effect of foreign-exchange intervention. A foreign-currency purchase paired with an offsetting security sale need not raise the base by the full intervention amount. Do not infer a money-supply change if the question explicitly says the operation is sterilized.
## Policy tradeoffs under fixed and flexible rates
A fixed rate can reduce exchange-rate uncertainty for transactions and serve as a nominal anchor, but defending it constrains policy and requires credibility and adequate resources. A flexible rate permits adjustment of the currency price and greater monetary-policy autonomy under the relevant capital-market assumptions, but exchange-rate movements introduce uncertainty.
The familiar policy trilemma concerns a fixed exchange rate, free capital mobility, and independent monetary policy: the three cannot all be maintained in their strongest forms simultaneously in the standard open-economy framework. State the capital-mobility assumption before applying the tradeoff to a particular exercise.
## Currency crises and expectations
A currency crisis involves pressure on a defended rate, a loss of confidence in the peg, or abandonment of the commitment. If people expect depreciation, holding domestic currency becomes less attractive relative to foreign assets, increasing pressure on the defense. Actual institutional details matter, but the course mechanism links expectations, asset demand, intervention, and reserves.
The ability to issue domestic money does not by itself create unlimited foreign reserves. A bank defending domestic currency against depreciation can run down the foreign assets it needs to sell. The opposite side of intervention can have different balance-sheet constraints; always identify the direction of pressure.
Distinguish devaluation from depreciation in terminology. Devaluation is an official reduction in a fixed or managed parity; depreciation is a fall in the market value of a currency. Revaluation and appreciation are the corresponding increases. The quote convention still determines whether the numerical exchange rate rises or falls.
## Goods-market equilibrium and interest rates
The national expenditure relation is Y=C+I+G+NX. Behavioral equations make consumption depend on income and possibly the interest rate, investment depend negatively on the interest rate, and net exports depend on income and relative prices or the course's exchange-rate variable. Substitute the supplied functions before collecting terms.
For C=c0+cY Y-cr r, I=i0-ir r, and NX=x0-xY Y-xr r, collecting terms gives (1-cY+xY)Y+(cr+ir+xr)r=c0+i0+G+x0. Each coefficient comes from a particular equation. The import-related income term xY adds to the leakage coefficient rather than subtracting from it.
The money market supplies a second equation: M/P=L0+LY Y-Lr r in the real-interest-rate specification. With P fixed, these two equations solve jointly for Y and r. Solving the goods market while holding r arbitrarily fixed generally misses the money-market adjustment.
## Fiscal expansion and crowding out
With the usual signs in the fixed-price goods-and-money model, higher G shifts goods demand outward. Higher income raises money demand. At the fixed real money supply, the equilibrium interest rate rises, reducing interest-sensitive spending. The final output increase is smaller than a calculation that ignores that response.
Investment falls when its interest coefficient is positive and r rises. Net exports can also fall through income and interest or exchange-rate channels built into the supplied equation. Consumption need not rise: the positive income effect can be offset by the direct negative interest effect when both appear in its function.
In the supplied PS6 example, increasing G from 152 to 214 raises Y from 1000 to 1020 and r from .19 to .24 in the fixed-price short run. Investment falls from 243 to 228 and NX from minus 25 to minus 51.6; consumption falls slightly from 630 to 629.6. This illustrates why a slogan such as higher income means higher consumption can fail when another argument also changes.
## Monetary expansion in the joint model
At a fixed price level, a higher M raises real money supply. In the usual linear model it lowers the equilibrium interest rate and raises output, stimulating interest-sensitive demand. This is a simultaneous-equilibrium result; the amount depends on both goods-market and money-demand coefficients.
In the long run with Y fixed at Ybar, use goods equilibrium to determine the compatible real interest rate, then use money equilibrium to find P. A proportional change in nominal money alone can produce a proportional long-run price change when the real equilibrium and real money demand stay unchanged. A fiscal or productivity shock can change the real equilibrium too.
## Answering a multi-part question without carrying the wrong case
Identify whether each part starts from Part (a) or from the result of the preceding part. Independent alternatives should reuse the original baseline. Sequential adjustments should use the latest scenario. In Ask Anything, Baseline mode supports original-value comparisons; explicit same applies a sequential edit.
In a sheet, A is the baseline and B overrides only changed inputs. Blank B means reuse A; it does not mean zero or automatically move to the next period. If a variable is an output in the new scenario, leave its input cell blank and mark the target rather than holding its old solved value fixed by accident.
End a qualitative answer with the full mechanism and the maintained assumptions: initial shock, relevant curve or equation, intermediate change, final target, and time horizon. If two independent effects oppose each other and no magnitudes are supplied, say the net effect is indeterminate rather than choosing a direction.
]=]
}

-- One chapter-ordered reader, an indexed passage finder, and reversible jumps.
local NOTES={chapterIds={"ch9","ch10","ch11","ch12"},map={},index={},
  state={query="",cur=0,mode=1,focus="edit",hits={},sel=1,top=1,vis=1,revision=0}}
;(function()
do
  local D={id="allnotes",badge="NOTES",title="All course notes: Chapters 9-12",color=COL.ch1,items={},secs={},keys={}}
  NOTES.doc=D;DOCBY.allnotes=D;DOCS[#DOCS+1]=D
  local chapter,section
  local function append(it)
    local z={};for k,v in pairs(it) do if k~="g" then z[k]=type(v)=="table" and ASK.copy(v) or v end end
    z.chapter=chapter
    D.items[#D.items+1]=z
    if z.k=="H" then D.secs[#D.secs+1]={title=chapter:sub(3).." / "..z.s,item=#D.items} end
    return #D.items
  end
  local function heading(s) section=s;return append({k="H",s=s}) end
  local function para(s) return append({k="p",s=s}) end
  local factsBy={ch9={},ch10={},ch11={},ch12={}}
  local groupChapter,titleChapter={},{}
  for _,r in ipairs(CONCEPT.list) do groupChapter[r.g]=groupChapter[r.g] or r.doc;titleChapter[r.t]=r.doc end
  local factChapter="ch9"
  for _,it in ipairs(DOCBY.facts.items) do
    if it.k=="H" then
      factChapter=groupChapter[it.s] or (it.s=="Exchange-rate direction table" and "ch11" or "ch9")
    elseif it.k=="S" then factChapter=titleChapter[it.s] or factChapter end
    if factsBy[factChapter] then factsBy[factChapter][#factsBy[factChapter]+1]=it end
  end
  local domains={ch9={"ad","labm"},ch10={"money","mdem","cash","phil"},ch11={"fxm","ppp","fwd"},ch12={"nex","gmk"}}
  local kindText={pos="Must be positive.",nn="Must be nonnegative.",unit="A share between 0 and 1; the sheet accepts percent notation.",ratio="Nonnegative ratio; may exceed 100%.",rate="Rate entered as a decimal or an explicit percent.",sw="Model switch: use the stated 0/1 convention.",any="Use the economic units specified by the question."}
  for _,id in ipairs(NOTES.chapterIds) do
    chapter=id;NOTES.map[id]={};local src=DOCBY[id]
    D.keys[id]=heading(src.title)
    para("Definitions, mechanisms, worked examples, exam facts and formula references are organized together below. F searches all four chapters. Use Enter for the contents and Tab to move between sections.")
    for i,it in ipairs(src.items) do NOTES.map[id][i]=append(it) end
    for key,i in pairs(src.keys) do D.keys[id..":"..key]=NOTES.map[id][i] end
    heading("Detailed explanations and reasoning")
    for line in NOTES_SUPPLEMENT[id]:gmatch("[^\r\n]+") do
      if line:sub(1,3)=="## " then heading(line:sub(4)) else para(line) end
    end
    heading("Exam facts and direction checks")
    for _,it in ipairs(factsBy[id]) do append(it) end
    heading("Definitions and related vocabulary")
    local seen={}
    for _,v in ipairs(VOC.list) do
      if v.doc==id and v.def then
        append({k="S",s=v.name});para(v.def)
        if #v.phr>0 then para("Also called: "..table.concat(v.phr,", ")) end
        if v.src then para("Source: "..v.src) end
        seen[v.name:lower()]=true
      end
    end
    for _,v in ipairs(GL) do
      if v.doc==id and not seen[v.t:lower()] then append({k="S",s=v.t});para(v.d or v.def or v.s or "See the related chapter discussion.") end
    end
    for _,domId in ipairs(domains[id]) do
      local model=ENG.dom[domId]
      heading("Equation and variable reference: "..model.title)
      para("Reference equations use this app's symbols. Match the model and quote convention before substituting. Defaults belong to the solver interface; they are not universal economic assumptions. Source: "..(SV.SRC[domId] or "Existing course models"))
      for _,rel in ipairs(ENG.relsFor(domId)) do append({k="S",s=rel.title or rel.name or rel.id});append({k="f",s=rel.eq}) end
      for _,v in ipairs(model.vars) do
        append({k="S",s=v.name.." - "..v.desc})
        para((kindText[v.kind] or kindText.any)..(v.def~=nil and (" Sheet default when blank: "..U.num(v.def)..".") or " No default input is assumed for this field."))
        if v.aliases and #v.aliases>0 then para("Input names: "..table.concat(v.aliases,", ")) end
      end
    end
  end
  -- Older links from answers/glossary still land at the corresponding passage.
  local openDoc=NAV.openDoc
  NAV.openDoc=function(id,key,asRoot,toToc,item)
    if NOTES.map[id] then
      local old=DOCBY[id]
      local at=item and NOTES.map[id][item] or key and D.keys[id..":"..key] or D.keys[id]
      return openDoc("allnotes",nil,asRoot,toToc,at)
    elseif id=="facts" then return openDoc("allnotes",nil,asRoot,toToc,D.keys.ch9) end
    return openDoc(id,key,asRoot,toToc,item)
  end
  local oldGo=NAV.go
  NAV.go=function(target)
    if target=="@notesfind" then NAV.home();NOTES.openFind();return end
    return oldGo(target)
  end
  local lastSection=""
  for i,it in ipairs(D.items) do
    if it.k=="H" or it.k=="S" then lastSection=it.s end
    local text=it.k=="t" and table.concat(it.cells," | ") or it.s or ""
    if text~="" then
      NOTES.index[#NOTES.index+1]={item=i,text=text,lower=text:lower(),chapter=it.chapter,section=lastSection}
    end
  end
  NOTES.words=0
  for _,r in ipairs(NOTES.index) do for _ in r.text:gmatch("%S+") do NOTES.words=NOTES.words+1 end end
end

do
  local S=NOTES.state
  local stop={}
  for w in ("a an the is are was were be been what why how does do did will would can could to of in on for from with and or if then that this it its when which explain define describe"):gmatch("%S+") do stop[w]=true end
  function NOTES.terms(query,mode)
    local q=query:lower():gsub("^%s+",""):gsub("%s+$",""):gsub("%s+"," ")
    if q=="" then return {} end
    if mode==3 then return {q} end
    local terms,seen={},{}
    for w in q:gmatch("[%w_]+") do
      if not stop[w] and not seen[w] then terms[#terms+1]=w;seen[w]=true end
    end
    if #terms==0 and not q:find("%w") then terms[1]=q end
    return terms
  end
  function NOTES.search(query,mode)
    local terms=NOTES.terms(query,mode);local hits={}
    if #terms==0 then return hits,terms end
    for _,r in ipairs(NOTES.index) do
      local count,at=0,nil
      for _,w in ipairs(terms) do local p=r.lower:find(w,1,true);if p then count=count+1;at=at and math.min(at,p) or p end end
      if count>0 and (mode==2 or count==#terms) then hits[#hits+1]={ref=r,at=at} end
    end
    return hits,terms
  end
  function NOTES.refresh()
    S.hits,S.terms=NOTES.search(S.query,S.mode);S.sel,S.top=1,1;S.revision=S.revision+1
    S.active=nil
  end
  function NOTES.openFind()
    if APP.scr=="notesfind" then return end
    for i=#APP.stack,1,-1 do
      if APP.stack[i]=="notesfind" then
        for j=#APP.stack,i,-1 do APP.stack[j]=nil end
        APP.scr="notesfind";S.focus="edit";return
      end
    end
    S.origin={doc=APP.doc,top=APP.docView.top,pend=APP.docView.pend,tocSel=APP.tocSel,tocTop=APP.tocTop}
    S.focus="edit";NAV.push("notesfind")
  end
  function NOTES.insert(ch)
    ch=ch:gsub("[\r\n\t]"," "):gsub("[^ -~]","")
    local room=180-#S.query;if room<=0 then return end;ch=ch:sub(1,room)
    S.query=S.query:sub(1,S.cur)..ch..S.query:sub(S.cur+1);S.cur=S.cur+#ch;S.focus="edit";NOTES.refresh()
  end
  function NOTES.delete()
    if S.cur>0 then S.query=S.query:sub(1,S.cur-1)..S.query:sub(S.cur+1);S.cur=S.cur-1;NOTES.refresh() end
  end
  function NOTES.openHit(index)
    local hit=S.hits[index or S.sel];if not hit then return end
    S.sel,S.active=index or S.sel,index or S.sel
    S.focus="results"
    if APP.scr~="doc" then NAV.openDoc("allnotes",nil,false,false,hit.ref.item)
    else APP.docView.pend=hit.ref.item end
  end
  function NOTES.nextHit(dir)
    if #S.hits==0 then return end
    NOTES.openHit(((S.active or S.sel)-1+dir)%#S.hits+1)
  end
  local function snippet(hit)
    local text=hit.ref.text;local first=math.max(1,(hit.at or 1)-22)
    return (first>1 and ".." or "")..text:sub(first)
  end
  function PAINT.notesfind(gc)
    U.setc(gc,COL.paper);gc:fillRect(0,0,SW,SH)
    local y=U.header(gc,"FIND","Search all notes",#S.hits.." passages",COL.solve)+4
    local fh=U.footer(gc,S.focus=="edit" and "Type words | Down results | Enter open | Tab mode | Esc" or "Arrows matches | Enter open | Tab mode | Esc edit")
    local ih=MET.hb+8
    U.setc(gc,COL.white);gc:fillRect(6,y,SW-15,ih)
    U.setc(gc,S.focus=="edit" and COL.solve or COL.line);gc:drawRect(6,y,SW-16,ih-1)
    U.font(gc,"r",9);local visible=S.query;local offset=0
    while S.cur-offset>0 and U.tw(gc,S.query:sub(offset+1,S.cur))>SW-35 do offset=offset+1 end
    visible=S.query:sub(offset+1);U.setc(gc,S.query=="" and COL.mute or COL.ink)
    U.text(gc,U.fit(gc,S.query=="" and "Find words or a phrase..." or visible,SW-32),12,y+3)
    if S.focus=="edit" then local cx=12+U.tw(gc,S.query:sub(offset+1,S.cur));U.setc(gc,COL.solve);gc:fillRect(cx,y+3,1,MET.hb-1) end
    y=y+ih+3;U.font(gc,"r",7);U.setc(gc,COL.mute)
    U.text(gc,({"All words","Any word","Exact phrase"})[S.mode].." | "..NOTES.words.." words | Ch 9-12",8,y);y=y+MET.hs+4
    local rh=MET.hb+MET.hs+6;S.vis=math.max(1,math.floor((SH-fh-y-2)/rh))
    if S.sel<S.top then S.top=S.sel end
    if S.sel>=S.top+S.vis then S.top=S.sel-S.vis+1 end
    if #S.hits==0 then
      U.font(gc,"r",9);U.setc(gc,COL.mute);local lines={}
      U.wrap(gc,S.query=="" and "Search definitions, formulas, explanations and exam facts. Try velocity, money demand, or currency depreciation." or "No matching passages. Try fewer keywords, use Any word, or check the spelling.",SW-24,lines)
      for i=1,math.min(#lines,math.floor((SH-fh-y)/MET.hb)) do U.text(gc,lines[i],10,y+(i-1)*MET.hb) end
    else
      for k=0,S.vis-1 do
        local hit=S.hits[S.top+k];if not hit then break end
        local yy=y+k*rh;local selected=S.top+k==S.sel
        if selected then U.setc(gc,COL.selBg);gc:fillRect(5,yy,SW-14,rh-2);if S.focus=="results" then U.setc(gc,COL.solve);gc:drawRect(5,yy,SW-15,rh-3) end end
        U.font(gc,"b",9);U.setc(gc,COL.ink)
        U.text(gc,U.fit(gc,hit.ref.chapter:sub(3).." / "..hit.ref.section,SW-30),11,yy+1)
        U.font(gc,"r",7);U.setc(gc,COL.mute);U.text(gc,U.fit(gc,snippet(hit),SW-30),11,yy+MET.hb+1)
      end
      U.scrollbar(gc,y,SH-fh-y,S.top,S.vis,#S.hits)
    end
  end
  local char,arrow,enter,escape,tab,backtab,backspace,delete,clear=on.charIn,on.arrowKey,on.enterKey,on.escapeKey,on.tabKey,on.backtabKey,on.backspaceKey,on.deleteKey,on.clearKey
  on.charIn=guard("notes char",function(ch)
    if APP.scr=="notesfind" then NOTES.insert(ch);return end
    if (APP.scr=="doc" or APP.scr=="toc") and APP.doc==NOTES.doc then
      local c=ch:lower()
      if c=="f" then NOTES.openFind();return end
      if APP.scr=="doc" and S.active and APP.stack[#APP.stack]=="notesfind" then
        if c=="n" or c=="b" then NOTES.nextHit(c=="n" and 1 or -1);return end
      end
    end
    return char(ch)
  end)
  on.arrowKey=guard("notes arrow",function(key)
    if APP.scr~="notesfind" then return arrow(key) end
    if S.focus=="edit" and (key=="left" or key=="right") then S.cur=U.clamp(S.cur+(key=="left" and -1 or 1),0,#S.query)
    elseif key=="down" or key=="up" then
      if S.focus=="edit" then if key=="down" and #S.hits>0 then S.focus="results" end
      elseif key=="up" and S.sel==1 then S.focus="edit"
      else S.sel=U.clamp(S.sel+(key=="down" and 1 or -1),1,math.max(1,#S.hits)) end
    elseif S.focus=="results" then S.sel=U.clamp(S.sel+(key=="right" and S.vis or -S.vis),1,math.max(1,#S.hits)) end
  end)
  on.enterKey=guard("notes enter",function() if APP.scr=="notesfind" then NOTES.openHit();return end;return enter() end)
  on.escapeKey=guard("notes escape",function()
    if APP.scr=="notesfind" then
      if S.focus=="results" then S.focus="edit";return end
      NAV.back();local origin=S.origin
      if origin and (APP.scr=="doc" or APP.scr=="toc") then
        APP.doc=origin.doc;APP.docView.top,APP.docView.pend=origin.top,origin.pend;APP.tocSel,APP.tocTop=origin.tocSel,origin.tocTop
      end
      return
    end
    return escape()
  end)
  local function cycleMode(dir) S.mode=(S.mode-1+dir)%3+1;NOTES.refresh() end
  on.tabKey=guard("notes tab",function() if APP.scr=="notesfind" then cycleMode(1);return end;return tab() end)
  on.backtabKey=guard("notes backtab",function() if APP.scr=="notesfind" then cycleMode(-1);return end;return backtab() end)
  on.backspaceKey=guard("notes backspace",function() if APP.scr=="notesfind" then NOTES.delete();return end;return backspace() end)
  on.deleteKey=guard("notes delete",function() if APP.scr=="notesfind" then NOTES.delete();return end;return delete() end)
  on.clearKey=guard("notes clear",function() if APP.scr=="notesfind" then S.query,S.cur="",0;S.focus="edit";NOTES.refresh();return end;return clear() end)
  local docPaint,tocPaint=PAINT.doc,PAINT.toc
  PAINT.doc=function(gc)
    docPaint(gc)
    if APP.doc==NOTES.doc then U.footer(gc,S.active and APP.stack[#APP.stack]=="notesfind" and ("F find | N/B match "..S.active.."/"..#S.hits.." | Arrows read | Esc list") or "F find words | Arrows read | Tab section | Enter contents") end
  end
  PAINT.toc=function(gc) tocPaint(gc);if APP.doc==NOTES.doc then U.footer(gc,"F search all notes | Arrows choose | Enter read | Esc") end end
  local rowPaint=LAY.drawRow
  LAY.drawRow=function(gc,r,y,rh,color)
    rowPaint(gc,r,y,rh,color)
    if APP.scr=="doc" and APP.doc==NOTES.doc and S.active and S.hits[S.active] and r.item==S.hits[S.active].ref.item then
      U.setc(gc,COL.keyBar);gc:fillRect(1,y,3,rh)
    end
    if APP.scr~="doc" or APP.doc~=NOTES.doc or not S.active or not r.s or r.k=="x" then return end
    local style=LAY.style[r.k] or LAY.style.p;U.font(gc,style.f,style.z)
    local low=r.s:lower();local ranges={}
    for _,term in ipairs(S.terms or {}) do
      local pos=1
      while pos<=#low do
        local a,b=low:find(term,pos,true);if not a then break end
        ranges[#ranges+1]={a,b};pos=b+1
      end
    end
    for _,range in ipairs(ranges) do
      local a,b=range[1],range[2];local x=(r.x or 7)+U.tw(gc,r.s:sub(1,a-1));local s=r.s:sub(a,b)
      U.setc(gc,COL.keyBg);gc:fillRect(x,y,U.tw(gc,s),rh-1);U.setc(gc,COL.ink);U.text(gc,s,x,y)
    end
  end
  NOTES.refresh()
end
end)()
