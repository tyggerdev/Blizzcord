-- Blizzcord Archive: the saved chat older than a day.
-- Blizzcord moves chat in at logout and reads it back here when the Archive is opened. Nothing
-- in either addon ever deletes it (Settings > Chat > "Clear saved chat when I log out" is the
-- one opt-in exception, off by default).
--
-- BlizzcordArchive = {
--   version = 1,
--   days    = { ["2026-12-12"] = { [conversation key] = "line\nline\n..." } },   -- lines as History.lua writes them
--   convs   = { [conversation key] = { label =, who =, battleTag =, idx = } },
--   batches = { [batch id] = lines },   -- what Blizzcord has added, so nothing is ever added twice
-- }
BlizzcordArchive = BlizzcordArchive or {}
local a = BlizzcordArchive
a.version = 1
if type(a.days) ~= "table" then a.days = {} end
if type(a.convs) ~= "table" then a.convs = {} end
if type(a.batches) ~= "table" then a.batches = {} end
