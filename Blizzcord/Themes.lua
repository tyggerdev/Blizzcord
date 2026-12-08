-- Blizzcord / Themes
-- A theme is only a table of values.
-- Colours are hex "RRGGBB"; alpha-bearing colours are {r,g,b,a} in 0..1.
-- hk / rk / ck scale the background alpha for header / rail / composer.
-- Corner radius from the prototype is not used yet (needs a bundled 9-slice).

local _, ns = ...

ns.THEME_ORDER = { "dark", "glass", "midnight", "ember" }

ns.THEMES = {
  dark = {
    label = "Dark", icons = "modern", bga = 0.82,
    win = "22242A", head = "18191C", rail = "1B1C1F", hk = 1, rk = 1, ck = 1,
    border = { 0, 0, 0, 0.8 }, sep = { 0, 0, 0, 0.6 },
    hover = { 1, 1, 1, 0.07 }, activebg = { 1, 1, 1, 0.12 },
    accent = "FFFFFF", onAccent = "22242A", activebar = false, inbg = { 0, 0, 0, 0.4 },
    text = "E4E6EA", dim = "8D929A", faint = "62666D", gold = "FFD100", red = "E5484D",
  },
  glass = {
    label = "Glass", icons = "modern", bga = 0.50,
    win = "0E141E", head = "FFFFFF", rail = "FFFFFF", hk = 0.10, rk = 0.06, ck = 0.08,
    border = { 1, 1, 1, 0.16 }, sep = { 1, 1, 1, 0.09 },
    hover = { 1, 1, 1, 0.08 }, activebg = { 0.369, 0.902, 0.902, 0.16 },
    accent = "5EE6E6", onAccent = "FFFFFF", activebar = true, inbg = { 0, 0, 0, 0.25 },
    text = "EAF2F7", dim = "9FB0BD", faint = "6F8190", gold = "FFD36B", red = "FF5D73",
  },
  midnight = {
    label = "Midnight", icons = "midnight", bga = 0.94,
    win = "0A0B0F", head = "0A0B0F", rail = "0F1016", hk = 1, rk = 1, ck = 1,
    border = { 1, 1, 1, 0.07 }, sep = { 1, 1, 1, 0.05 },
    hover = { 1, 1, 1, 0.04 }, activebg = { 0.545, 0.486, 1, 0.14 },
    accent = "8B7CFF", onAccent = "FFFFFF", activebar = true, inbg = { 1, 1, 1, 0.04 },
    text = "D9DBE6", dim = "7D8196", faint = "4F5365", gold = "FFCF5C", red = "FF5A6A",
  },
  ember = {
    label = "Ember", icons = "modern", bga = 0.88,
    win = "1E1A18", head = "161210", rail = "191513", hk = 1, rk = 1, ck = 1,
    border = { 0.91, 0.69, 0.29, 0.38 }, sep = { 0.91, 0.69, 0.29, 0.18 },
    hover = { 0.91, 0.69, 0.29, 0.08 }, activebg = { 0.91, 0.69, 0.29, 0.16 },
    accent = "E8B04A", onAccent = "FFFFFF", activebar = true, inbg = { 0, 0, 0, 0.35 },
    text = "EFE6DC", dim = "A39484", faint = "6E6358", gold = "FFE08A", red = "E5484D",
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
