extends RefCounted
class_name Palette

## Single source of truth for the design tokens in the AI Chess Coach style
## guide (v1.0). Every screen/control should pull colors from here rather
## than hardcoding hex literals, so a future palette revision is a one-file
## change.

# --- Primary board theme ---
const BOARD_LIGHT := Color("e8edd4")
const BOARD_DARK := Color("769656")
const BOARD_HIGHLIGHT := Color("a4d350")   # active focus / selected square
const MOVE_INDICATOR := Color("f7d046")    # last-move highlight, gold target

# --- Interface colors ---
const BG_DEEP := Color("090d16")
const SURFACE_CARD := Color("151e2e")
const RAISED_BORDER := Color("1d293e")
const TEXT_PRIMARY := Color("f8fafc")

# --- AI & action accents ---
const AI_EMERALD := Color("10b981")
const TACTICAL_BLUE := Color("3b82f6")
const GOLD_WARNING := Color("f59e0b")
const BLUNDER_RED := Color("ef4444")

# --- Arrow vectors ---
const ARROW_BEST_MOVE := Color("4ade80")   # neon green
const ARROW_TACTICAL := Color("3b82f6")    # electric blue
const ARROW_THREAT := Color("ef4444")      # coral red

static func with_alpha(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, a)
