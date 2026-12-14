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

# --- Interface colors (warm forest-charcoal & ivory, matched to board) ---
const BG_DEEP := Color("121712")
const SURFACE_CARD := Color("1b241c")
const SURFACE_ELEVATED := Color("243025")
const RAISED_BORDER := Color("2f3f30")
const TEXT_PRIMARY := Color("eef2e2")
const TEXT_MUTED := Color("9aa694")

# --- AI & action accents (harmonized with forest green & ivory board) ---
const AI_EMERALD := Color("84b854")
const TACTICAL_BLUE := Color("56a89c")
const GOLD_WARNING := Color("e8bd46")
const ENDGAME_VIOLET := Color("c98b5b")
const BLUNDER_RED := Color("d95b52")

# --- Arrow vectors ---
const ARROW_BEST_MOVE := Color("84b854")   # board leaf green
const ARROW_TACTICAL := Color("56a89c")    # forest teal
const ARROW_THREAT := Color("d95b52")      # warm crimson

static func with_alpha(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, a)
