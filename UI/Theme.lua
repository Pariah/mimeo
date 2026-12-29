-- Mimeo's look: the Ledger theme from Xlibris in its own accent, ditto violet #A991F7 (set in the TOC), used only on the
-- logo, focus, the active page and the picked option. Media/ holds its own icons and logo (drawn by _dev/raster.py).
local ADDON, M = ...

local T = Xlibris.Theme(ADDON)
M.Theme = T

T.C.borderMenu = { 1, 1, 1, 0.16 }
