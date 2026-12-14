-- Blizzcord / Themes
-- A theme is only a table of values.
-- Colours are hex "RRGGBB"; alpha-bearing colours are {r,g,b,a} in 0..1.
-- hk / rk / ck scale the background alpha for header / rail / composer.
-- wash / wash2: deep colours that fade in from the top and the bottom of each window.
-- onFrost: the text colour on the frosted accent pills (the new-messages and jump buttons).
-- Corner radius from the prototype is not used yet (needs a bundled 9-slice).

local _, ns = ...

ns.THEME_ORDER = { "dark", "glass", "silver", "gold", "midnight", "ember", "alliance", "horde", "fel", "rose" }

ns.THEMES = {
  dark = {
    label = "Dark", icons = "modern", bga = 0.82, wash = "3B4252", wash2 = "000000",
    win = "22242A", head = "18191C", rail = "1B1C1F", hk = 1, rk = 1, ck = 1,
    border = { 0, 0, 0, 0.8 }, sep = { 0, 0, 0, 0.6 },
    hover = { 1, 1, 1, 0.07 }, activebg = { 1, 1, 1, 0.12 },
    accent = "FFFFFF", onAccent = "22242A", onFrost = "22242A", activebar = false, inbg = { 0, 0, 0, 0.4 },
    text = "E4E6EA", dim = "8D929A", faint = "62666D", gold = "FFD100", red = "E5484D",
  },
  glass = {
    label = "Glass", icons = "modern", bga = 0.50, wash = "1F7F8C", wash2 = "233A78",
    win = "0E141E", head = "FFFFFF", rail = "FFFFFF", hk = 0.10, rk = 0.06, ck = 0.08,
    border = { 1, 1, 1, 0.16 }, sep = { 1, 1, 1, 0.09 },
    hover = { 1, 1, 1, 0.08 }, activebg = { 0.369, 0.902, 0.902, 0.16 },
    accent = "5EE6E6", onAccent = "FFFFFF", onFrost = "0E141E", activebar = true, inbg = { 0, 0, 0, 0.25 },
    text = "EAF2F7", dim = "9FB0BD", faint = "6F8190", gold = "FFD36B", red = "FF5D73",
  },
  silver = {            -- dark brushed silver, as glass
    label = "Silver", icons = "modern", bga = 0.50, wash = "8E98AA", wash2 = "1B2231",
    win = "0F1218", head = "FFFFFF", rail = "FFFFFF", hk = 0.10, rk = 0.06, ck = 0.08,
    border = { 0.82, 0.86, 0.93, 0.24 }, sep = { 0.82, 0.86, 0.93, 0.11 },
    hover = { 0.82, 0.86, 0.93, 0.09 }, activebg = { 0.78, 0.83, 0.92, 0.17 },
    accent = "C7CEDB", onAccent = "0F1218", onFrost = "0F1218", activebar = true, inbg = { 0, 0, 0, 0.28 },
    text = "ECEFF4", dim = "A6AEBB", faint = "707887", gold = "F0D58A", red = "FF5D73",
  },
  gold = {              -- dark old gold, as glass
    label = "Gold", icons = "modern", bga = 0.50, wash = "B38A2E", wash2 = "3A2508",
    win = "16110A", head = "FFFFFF", rail = "FFFFFF", hk = 0.10, rk = 0.06, ck = 0.08,
    border = { 0.96, 0.78, 0.40, 0.28 }, sep = { 0.96, 0.78, 0.40, 0.12 },
    hover = { 0.96, 0.78, 0.40, 0.09 }, activebg = { 0.92, 0.73, 0.31, 0.19 },
    accent = "E6BA50", onAccent = "16110A", onFrost = "16110A", activebar = true, inbg = { 0, 0, 0, 0.28 },
    text = "F5EDDD", dim = "B5A78D", faint = "7C705B", gold = "FFD974", red = "FF5D73",
  },
  midnight = {
    label = "Midnight", icons = "midnight", bga = 0.94, wash = "3A2C86", wash2 = "101B45",
    win = "0A0B0F", head = "0A0B0F", rail = "0F1016", hk = 1, rk = 1, ck = 1,
    border = { 1, 1, 1, 0.07 }, sep = { 1, 1, 1, 0.05 },
    hover = { 1, 1, 1, 0.04 }, activebg = { 0.545, 0.486, 1, 0.14 },
    accent = "8B7CFF", onAccent = "FFFFFF", onFrost = "FFFFFF", activebar = true, inbg = { 1, 1, 1, 0.04 },
    text = "D9DBE6", dim = "7D8196", faint = "4F5365", gold = "FFCF5C", red = "FF5A6A",
  },
  ember = {
    label = "Ember", icons = "modern", bga = 0.88, wash = "8A4410", wash2 = "4A1606",
    win = "1E1A18", head = "161210", rail = "191513", hk = 1, rk = 1, ck = 1,
    border = { 0.91, 0.69, 0.29, 0.38 }, sep = { 0.91, 0.69, 0.29, 0.18 },
    hover = { 0.91, 0.69, 0.29, 0.08 }, activebg = { 0.91, 0.69, 0.29, 0.16 },
    accent = "E8B04A", onAccent = "FFFFFF", onFrost = "1E1A18", activebar = true, inbg = { 0, 0, 0, 0.35 },
    text = "EFE6DC", dim = "A39484", faint = "6E6358", gold = "FFE08A", red = "E5484D",
  },
  alliance = {          -- navy with gold trim
    label = "Alliance", icons = "modern", bga = 0.88, wash = "1E4FB0", wash2 = "6A4E12",
    win = "141E33", head = "0D1526", rail = "101A2D", hk = 1, rk = 1, ck = 1,
    border = { 0.93, 0.76, 0.33, 0.45 }, sep = { 0.93, 0.76, 0.33, 0.18 },
    hover = { 0.36, 0.60, 1, 0.10 }, activebg = { 0.31, 0.55, 1, 0.24 },
    accent = "4C8DFF", onAccent = "FFFFFF", onFrost = "FFFFFF", activebar = true, inbg = { 0, 0, 0, 0.35 },
    text = "E6ECF8", dim = "93A3C0", faint = "5F6E8C", gold = "FFD45A", red = "F0545C",
  },
  horde = {             -- oxblood and red
    label = "Horde", icons = "modern", bga = 0.90, wash = "96180F", wash2 = "3A060A",
    win = "241315", head = "190B0D", rail = "1E0E10", hk = 1, rk = 1, ck = 1,
    border = { 0.82, 0.20, 0.17, 0.55 }, sep = { 0.82, 0.20, 0.17, 0.26 },
    hover = { 1, 0.30, 0.25, 0.09 }, activebg = { 0.90, 0.22, 0.18, 0.24 },
    accent = "E0463C", onAccent = "FFFFFF", onFrost = "FFFFFF", activebar = true, inbg = { 0, 0, 0, 0.35 },
    text = "F1E4E1", dim = "B09491", faint = "76605F", gold = "FFCB4D", red = "FF5A4F",
  },
  fel = {               -- black-green with a fel glow
    label = "Fel", icons = "modern", bga = 0.90, wash = "237A12", wash2 = "0C2E12",
    win = "121B12", head = "0A110A", rail = "0E160E", hk = 1, rk = 1, ck = 1,
    border = { 0.49, 0.88, 0.25, 0.36 }, sep = { 0.49, 0.88, 0.25, 0.16 },
    hover = { 0.49, 0.88, 0.25, 0.08 }, activebg = { 0.49, 0.88, 0.25, 0.16 },
    accent = "7EE040", onAccent = "0A110A", onFrost = "0A110A", activebar = true, inbg = { 0, 0, 0, 0.35 },
    text = "E2EEDD", dim = "8EA489", faint = "5C6E59", gold = "FFD100", red = "F0545C",
  },
  rose = {              -- plum with rose pink
    label = "Rose", icons = "modern", bga = 0.88, wash = "93305F", wash2 = "361556",
    win = "261A27", head = "1B111C", rail = "201521", hk = 1, rk = 1, ck = 1,
    border = { 0.96, 0.55, 0.73, 0.36 }, sep = { 0.96, 0.55, 0.73, 0.17 },
    hover = { 0.96, 0.55, 0.73, 0.09 }, activebg = { 0.96, 0.55, 0.73, 0.19 },
    accent = "F48CBA", onAccent = "1B111C", onFrost = "1B111C", activebar = true, inbg = { 0, 0, 0, 0.35 },
    text = "F3E8EF", dim = "B198A8", faint = "756170", gold = "FFD66B", red = "F0545C",
  },
}

function ns.Theme()
  return ns.THEMES[ns.cfg.theme] or ns.THEMES.dark
end

-- Effective background alpha (slider overrides the theme value).
function ns.BgAlpha()
  local a = ns.cfg.bgAlpha
  if type(a) == "number" and a >= 0 then return a end
  return ns.Theme().bga
end
