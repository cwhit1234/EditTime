-- Only strings Blizzard does not already provide. Everything else uses Blizzard's localized global strings.
local _, ns = ...

local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

L.MATCH_WIDTH = "Match Width"
L.MATCH_HEIGHT = "Match Height"
L.MATCH_LOCKED_TOOLTIP = "Unavailable while locked to the Player Frame."
L.MATCH_DEFAULT_POSITION_TOOLTIP = "Move this frame out of its default position first."
L.MATCH_HEIGHT_VERTICAL_TOOLTIP = "Set the Orientation to Vertical first."
L.MATCH_WIDTH_HORIZONTAL_TOOLTIP = "Unavailable while the Orientation is Vertical. Health Bar Height and Power Bar Height set how thick the bars are."
L.BAR_WIDTH = "Bar Width"
L.BAR_WIDTH_MATCHED_TOOLTIP = "Unavailable while Match Width is set."
L.MATCH_CURRENT_GROUP = "Current Party or Raid Frames"
L.GROUP_ANCHOR = "Group Anchor"
L.GROUP_ANCHOR_BELOW = "Below Party or Raid Frames"
L.GROUP_ANCHOR_ABOVE = "Above Party or Raid Frames"
L.GROUP_ANCHOR_LEFT = "Left of Party or Raid Frames"
L.GROUP_ANCHOR_RIGHT = "Right of Party or Raid Frames"
L.GROUP_ANCHOR_X = "X Offset"
L.GROUP_ANCHOR_Y = "Y Offset"
L.SHOW_SPELL_ICON = "Show Spell Icon"
L.SHOW_SPELL_RANK = "Show Spell Rank"
L.FIVE_SECOND_RULE = "Show Five Second Rule"
L.ONLY_SHOW_HEALTH_BAR = "Only Show Health Bar"
-- Spell name, then its rank as the game words it ("Rank 2").
L.SPELL_WITH_RANK = "%s (%s)"
L.SPELL_ICON_LOCKED_TOOLTIP = "Blizzard already shows the spell icon while the cast bar is locked to the Player Frame."
L.VISIBILITY = "Visibility"

L.GROWTH_UP = "Up"
L.GROWTH_DOWN = "Down"

L.HIDE_OWN_FRAME = "Hide Own Frame"
L.HIDE_PARTY_TITLE = "Hide Party Title"
L.HIDE_DPS_ROLE_ICONS = "Hide DPS Role Icons"
L.TANK_HEALER_POWER_BARS = "Only Tank & Healer Power Bars"
L.HIDE_PORTRAIT_COMBAT_TEXT = "Hide Portrait Combat Text"
L.HIDE_PLAYER_NAME = "Hide Player Name"
L.LEVEL_SCALE = "Level Scale"
L.TOOLTIP_ANCHOR = "Anchor"
L.TOOLTIP_ANCHOR_DEFAULT = "Edit Mode Position"
L.TOOLTIP_ANCHOR_CURSOR = "Cursor"
L.TOOLTIP_OFFSET_X = "X Offset"
L.TOOLTIP_OFFSET_Y = "Y Offset"
L.HIDE_TOOLTIP_HEALTH_BAR = "Hide Health Bar"
L.TOOLTIP_INSTANT_FADE = "Instant Fade"
L.HEALTH_BAR_COLOR = "Health Bar Color"
L.HEALTH_COLOR_DEFAULT = "Default" -- fallback; Blizzard's DEFAULT is used when present
L.HEALTH_COLOR_CLASS = "Class / Reaction"
-- Fallbacks only; Blizzard's REPLACE_MY_PLAYER_PORTRAIT and REPLACE_OTHER_PLAYER_PORTRAITS are used when present.
L.CLASS_ICON_MY_PORTRAIT = "Show My Class Icon as Portrait"
L.CLASS_ICON_OTHER_PORTRAITS = "Show Other Players' Class Icons as Portraits"
-- Fallbacks only; Blizzard's STATUSTEXT_LABEL and STATUS_TEXT_* globals are used when present.
L.STATUS_TEXT = "Status Text"
L.STATUS_TEXT_VALUE = "Numeric Value"
L.STATUS_TEXT_PERCENT = "Percentage"
L.STATUS_TEXT_BOTH = "Both"
L.RAID_STYLE_ONLY_TOOLTIP = "Only available with Use Raid-Style Party Frames."

L.SEPARATE_CALL_BARS = "Separate Call Bars"
L.TOTEM_BAR_2 = "Totem Bar 2"
L.TOTEM_BAR_3 = "Totem Bar 3"
L.FLYOUT_DIRECTION = "Flyout Direction"
L.CURRENT_STANCE_ONLY = "Current Stance Only"
L.BRONZE_BORDERS = "Bronze Borders"
L.SQUARE_MINIMAP = "Square Minimap"
L.COMPARTMENT_BESIDE_CALENDAR = "Addon Compartment Beside Calendar"
L.HIDE_TOTEM_SWIPE = "Hide Totem Timer Swipe"
L.SWING_ONLY_WHILE_ATTACKING = "Only While Attacking"
L.SWING_SHOW_SPEED = "Show Weapon Speed"
L.STOP_AURA_FLASH = "Stop Aura Flashing"
L.HIDE_TOT_DEBUFFS = "Hide Debuffs"
L.CDM_HIDE_SWIPE = "Hide Cooldown Swipe"
L.CDM_CENTER_ICONS = "Center Icons"
-- Fallback; Blizzard's CLICK_CASTING is used when present.
L.CLICK_CASTING = "Click Casting"
L.TOTEM_RANGE_WARNING = "Totem Range Warning"
-- Totem buffs are named after the totem without this word ("Strength of Earth Totem" gives "Strength of Earth").
L.TOTEM_SUFFIX = " Totem"
-- Finds a totem's range in its spell description ("... party members within 30 yards"), used in combat.
L.TOTEM_RANGE_PATTERN = "members? within (%d+) yards?"
-- The spell that brings your totems back to you, matched by name.
L.TOTEMIC_CALL = "Totemic Call"
-- Fallbacks only; Blizzard's HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION* and _BAGS_DIRECTION_* are used when present.
L.ORIENTATION = "Orientation"
L.HORIZONTAL = "Horizontal"
L.VERTICAL = "Vertical"
L.DIRECTION_UP = "Up"
L.DIRECTION_DOWN = "Down"
L.DIRECTION_LEFT = "Left"
L.DIRECTION_RIGHT = "Right"

L.TARGET_OF_TARGET = "Target of Target"
L.FOCUS_TARGET = "Focus Target"
L.TOASTS = "Toasts"
L.LOOT_ROLLS = "Loot Rolls"
-- Fallback; the Damage Meter system's own name is used when present.
L.DAMAGE_METER = "Damage Meter"
-- Damage Meter name, window number, and the meter type it shows: "Damage Meter 2: Healing Done".
L.DAMAGE_METER_WINDOW = "%s %d"
L.DAMAGE_METER_WINDOW_TYPE = "%s %d: %s"
L.SHOW_OUT_OF_COMBAT_ONLY = "Show Only Out of Combat"
L.GROWTH_DIRECTION = "Growth Direction"

L.KEYBIND_TEXT = "Keybind Text"
L.KEYBIND_SHORT = "Short"
L.EXPERIENCE_TEXT = "Experience Text"
L.REPUTATION_TEXT = "Reputation Text"
L.TEXT_VALUES = "Current / Max"
L.TEXT_PERCENT = "Percentage"
L.TEXT_BOTH = "Current / Max (Percentage)"
L.XP_PERCENT = "XP: %s%%"
L.XP_BOTH = "XP: %s/%s (%s%%)"
L.REP_PERCENT = "%s %s%%"
L.REP_BOTH = "%s %d / %d (%s%%)"

L.AUTO_LAYOUTS = "Automatic Layouts"
L.AUTO_LAYOUT_DONT_CHANGE = "Don't Change"
L.AUTO_LAYOUT_OPEN_WORLD = "Open World"
-- Fallbacks; Blizzard's DUNGEONS, RAIDS and BATTLEGROUNDS are used when present.
L.AUTO_LAYOUT_DUNGEONS = "Dungeons"
L.AUTO_LAYOUT_RAIDS = "Raids"
L.AUTO_LAYOUT_BATTLEGROUNDS = "Battlegrounds"

L.SHOWN_FRAMES_UPDATE = "Show This Layout's Frames"
L.SHOWN_FRAMES_UPDATE_TOOLTIP = "Closes and reopens Edit Mode so the frames shown match this layout's checkboxes."
