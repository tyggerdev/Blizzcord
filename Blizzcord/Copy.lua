-- Blizzcord / Copy
-- Addons cannot write to the clipboard, so the current view is put into a text
-- box, already selected: Ctrl+C copies it, or select just the part you want.

local _, ns = ...

local C = {}

local function Build()
  if C.frame then return end
  local f = CreateFrame("Frame", "BlizzcordCopy", UIParent)
  C.frame = f
  f:SetSize(520, 340)
  f:SetPoint("CENTER")
  f:SetFrameStrata("FULLSCREEN_DIALOG")      -- above the Archive window, which it can be opened from
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:Hide()

  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  ns.RegTex(bg, "solid")                         -- fully opaque, so nothing shows through
  ns.AddWash(f, 1, 0.85)
  for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
                       { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
    local t = f:CreateTexture(nil, "BORDER")
    t:SetPoint(e[1])
    t:SetPoint(e[2])
    if e[3] then t:SetHeight(1) else t:SetWidth(1) end
    ns.RegTex(t, "border")
  end

  local title = ns.FS(f, 13, "text", "")
  title:SetPoint("TOPLEFT", 12, -9)
  C.title = title
  local hint = ns.FS(f, 11, "dim", "")
  hint:SetPoint("LEFT", title, "RIGHT", 10, 0)
  hint:SetText("Press Ctrl+C, or drag to select part of it first")

  local close = ns.MiniButton(f, "x", 20, 18, function() f:Hide() end, "Close")
  close:SetPoint("TOPRIGHT", -4, -5)
  local all = ns.MiniButton(f, "Select all", 70, 18, function()
    C.box:SetFocus()
    C.box:HighlightText()
  end)
  all:SetPoint("RIGHT", close, "LEFT", -6, 0)

  local sf = CreateFrame("ScrollFrame", "BlizzcordCopyScroll", f, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", 10, -32)
  sf:SetPoint("BOTTOMRIGHT", -30, 10)
  C.scroll = sf

  local box = CreateFrame("EditBox", nil, sf)
  C.box = box
  box:SetMultiLine(true)
  box:SetAutoFocus(false)
  box:SetMaxLetters(0)
  box:SetFontObject(ChatFontNormal)
  box:SetWidth(470)
  box:SetScript("OnEscapePressed", function() f:Hide() end)
  box:SetScript("OnTextChanged", function(self, user)
    -- read only: put the text back if something is typed over it
    if user and C.text then
      self:SetText(C.text)
      self:HighlightText()
    end
  end)
  sf:SetScrollChild(box)

  if _G.UISpecialFrames then tinsert(UISpecialFrames, "BlizzcordCopy") end
  ns.ApplyColors()
end

-- Show some text, selected and ready for Ctrl+C.
function ns.ShowCopyText(heading, text)
  Build()
  C.title:SetText(heading)
  C.text = text
  C.box:SetText(C.text)
  C.frame:Show()
  C.box:SetFocus()
  C.box:HighlightText()
  C.scroll:SetVerticalScroll(0)
  ns.Wake()
end

function ns.ToggleCopy()
  Build()
  local f = C.frame
  if f:IsShown() then
    f:Hide()
    return
  end
  ns.ShowCopyText("Copy chat", ns.ViewText())
  -- start at the newest lines, once the box has measured itself
  C_Timer.After(0.05, function()
    if f:IsShown() then C.scroll:SetVerticalScroll(C.scroll:GetVerticalScrollRange()) end
  end)
end

function ns.CopyOpen()
  return C.frame ~= nil and C.frame:IsShown()
end
