-- Blizzcord / Icons
-- Class icons for chat lines. For now these come from the client's own art:
--   1. atlas "classicon-<class>" if the client has it, else
--   2. the stock class sheet with CLASS_ICON_TCOORDS.
-- Our own original icons (Modern / Midnight)
-- are baked into media\modern.tga and media\midnight.tga: 256x256 sheets with one 42px
-- cell per class. The cell is small on purpose: chat draws icons at ~14px, and a 3x reduction
-- looks cleaner than a 9x one. If a sheet is missing the stock art is used instead
-- (set ns.SHEETS[style] = nil, or delete the file and /blizzcord icons ... to compare).

local _, ns = ...

ns.SHEETS = {           -- style -> texture path
  modern   = "Interface\\AddOns\\Blizzcord\\media\\modern.tga",
  midnight = "Interface\\AddOns\\Blizzcord\\media\\midnight.tga",
}
ns.SHEET_SIZE = 256
ns.SHEET_CELL = 42
ns.SHEET_CELLS = {      -- column,row of each class on the grid
  WARRIOR = { 0, 0 }, PALADIN = { 1, 0 }, HUNTER = { 2, 0 },
  ROGUE   = { 0, 1 }, PRIEST  = { 1, 1 }, SHAMAN = { 2, 1 },
  MAGE    = { 0, 2 }, WARLOCK = { 1, 2 }, DRUID  = { 2, 2 },
  DEATHKNIGHT = { 3, 0 }, MONK = { 3, 1 }, DEMONHUNTER = { 3, 2 }, EVOKER = { 4, 0 },
}

local cache = {}

local function StockIcon(class, size)
  local atlas = "classicon-" .. class:lower()
  if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
    return string.format("|A:%s:%d:%d|a", atlas, size, size)
  end
  local c = _G.CLASS_ICON_TCOORDS and _G.CLASS_ICON_TCOORDS[class]
  if c then
    return string.format("|TInterface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES:%d:%d:0:0:256:256:%d:%d:%d:%d|t",
      size, size, math.floor(c[1] * 256 + 0.5), math.floor(c[2] * 256 + 0.5),
      math.floor(c[3] * 256 + 0.5), math.floor(c[4] * 256 + 0.5))
  end
  return ""
end

local function OwnIcon(style, class, size)
  local sheet, cell = ns.SHEETS[style], ns.SHEET_CELLS[class]
  if not (sheet and cell) then return nil end
  local S, C = ns.SHEET_SIZE, ns.SHEET_CELL
  return string.format("|T%s:%d:%d:0:0:%d:%d:%d:%d:%d:%d|t", sheet, size, size, S, S,
    cell[1] * C, (cell[1] + 1) * C, cell[2] * C, (cell[2] + 1) * C)
end

-- Which of our two styles is active (theme default unless overridden).
-- `theme`: ask about another theme than the current one (the preview in Settings).
function ns.IconStyle(theme)
  local s = ns.cfg.iconStyle
  if s == "modern" or s == "midnight" or s == "stock" then return s end
  return (theme or ns.Theme()).icons or "modern"
end

function ns.ClassIcon(class, size, theme)
  if type(class) ~= "string" or class == "" then return "" end
  size = size or 14
  local style = ns.IconStyle(theme)
  local key = style .. ":" .. class .. ":" .. size
  local s = cache[key]
  if s == nil then
    s = OwnIcon(style, class, size) or StockIcon(class, size)
    cache[key] = s
  end
  return s
end

function ns.ClearIconCache()
  wipe(cache)
end

function ns.ClassHex(class)
  local c = class and _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[class]
  if c then return ns.RGB2Hex(c.r, c.g, c.b) end
  return nil
end
