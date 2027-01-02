# Changelog

## [1.0.15] - 2027-01-02

### Added
- Group Titles Beside Groups (Raid Frames, Separate Groups (Horizontal)): moves the "Group 1", "Group 2" labels
  beside their rows, on the left or the right, and closes the rows up into the space the labels took.

## [1.0.14] - 2027-01-01

### Added
- Only Show Health Bar (Player Frame): removes the power bar and shows a single, taller health bar in a bronze
  frame with one opening, with no line through the middle. The health bar, incoming heals, absorbs and the health
  loss flash fill the opening and keep Blizzard's textures, and the fill still shows your true health percentage.
  The combat glow and the resting glow are reshaped to fit the frame, and your name centers on its bronze name plate.

## [1.0.13] - 2026-12-31

### Added
- Edit Mode boxes for the extra Damage Meter windows (Healing Done, Dispels, Interrupts and so on), with
  Blizzard's snapping and grid. Each one's position is saved per layout.
- A new Damage Meter window starts the same size as the first one, and keeps that size after a reload.
- Show Only Out of Combat for each Damage Meter window, which Blizzard's Visibility setting doesn't offer.
- Show Five Second Rule (Player Frame and Personal Resource Display): a spark runs along your mana bar for the five
  seconds after you spend mana, while spirit regeneration is paused.

## [1.0.12] - 2026-12-18

### Added
- Show Spell Rank for the Cast Bar: the bar's text shows the rank of the spell you're casting, such as
  Healing Wave (Rank 2).

### Removed
- Horizontal Growth and Vertical Growth for the Raid Frames. They fought Blizzard's own raid frame layout, so the
  frames wouldn't stay where they were placed. The Raid Frames now stay exactly where Edit Mode puts them.

### Changed
- Edit Mode shows the Cast Bar with Group Anchor at its own position (where it goes while you're not in a group)
  until you click the Party Frames or the Raid Frames. The group preview stays while you then select the Cast Bar,
  and ends when you select anything else or click away. Match Width to Current Party or Raid Frames previews the
  same way.

### Fixed
- Moving the Cast Bar while Edit Mode previews it following the Party or Raid Frames no longer moves its own
  position. Dragging or nudging it there only sets the Group Anchor offsets.
- Class / Reaction health bar colors show other players' class colors in raids and dungeons, where the game
  hides who a Target of Target or Focus Target is. Group members are recognized and shown in their class
  color instead of the dark blue for friendly players. A bar with no color to show goes back to Blizzard's
  instead of keeping the previous unit's color.

## [1.0.11] - 2026-12-16

### Added
- Group Anchor for the Cast Bar: keeps the unlocked bar below, above, left or right of the Party Frames in a
  party and the Raid Frames in a raid, with X and Y offsets. Dragging the bar in Edit Mode sets the offsets.
- Match Width and Match Height can follow Current Party or Raid Frames: the size of the member frames
  showing for the group you're in, updating as people join or leave, in combat too.

### Fixed
- The Cast Bar's and the Swing Timer bars' art stays crisp when Bar Width or Match Width makes them very
  wide: the rounded ends of the border, background and fill keep their shape instead of stretching with the bar.
- Selecting the Micro Menu or the Bags in Edit Mode no longer throws a Lua error from the Bar Width slider.
- Match Width and Match Height to the Raid Frames use the raid size picked in the Raid Frames' View Raid
  Size, instead of always a 40 player raid. The match also updates as soon as a Raid or Party Frames
  setting changes, even when those frames aren't showing in Edit Mode.

## [1.0.10] - 2026-12-13

### Added
- Shown Frames Per Layout: Edit Mode's checkboxes for showing frames while editing (Party Frames, Raid
  Frames, Boss Frames and the rest) are remembered for each layout instead of shared by all of them.

### Fixed
- Automatic Layouts uses the raid layout in a dungeon entered with a raid group, such as Blackrock Spire
  for Upper Blackrock Spire, instead of the dungeon layout.

## [1.0.9] - 2026-12-09

### Added
- Automatic Layouts: pick an Edit Mode layout for the open world, dungeons, raids and battlegrounds, and
  EditTime switches to it when you get there. The settings sit in a panel attached to the main Edit Mode
  window and are saved per character.

### Fixed
- The vertical Personal Resource Display shows incoming heals and absorbs on its health bar.
- With Show Bar Text, the vertical Personal Resource Display shows the percentage at the top of each
  bar and the value at the bottom, instead of both in the middle.

## [1.0.8] - 2026-12-07

### Added
- Click Casting for the Personal Resource Display: your click casting bindings, left click to target
  yourself and right click for your menu work on its bars like on the Player Frame.
- Orientation for the Personal Resource Display: Vertical stands the bars up side by side, and
  Match Height can then size them to another frame, such as raid style party frames.
- Hide Cooldown Swipe for Essential Cooldowns, Utility Cooldowns and Tracked Buffs: no dark sweep
  across the icons while a spell is on cooldown or a buff runs down.
- Center Icons for Essential Cooldowns, Utility Cooldowns and Tracked Buffs: the icons that are
  showing stay centered, horizontal or vertical, without the empty gaps left by hidden or empty icons.

### Fixed
- Match Width and Match Height to the Party or Raid Frames no longer collapse when you're not in a
  group. The match always uses the largest those frames can be, a full party or a full 40 player
  raid laid out with your Edit Mode settings.

## [1.0.7] - 2026-12-06

### Added
- Hide Debuffs for the Target of Target and Focus Target frames: removes the small debuff icons
  beside each frame.
- Stop Aura Flashing for the Buff Frame and Debuff Frame: auras stay fully visible instead of
  flashing when they have less than 31 seconds left.
- Only While Attacking for the Swing Timer bars: like the cast bar, a bar only shows while you're
  attacking with that weapon and until the current swing finishes.
- Show Weapon Speed for the Swing Timer bars: the weapon's speed instead of 0.0 between swings.
- Hide Totem Timer Swipe for the Player Frame: removes the sweep across the totem timers.
- Totem Range Warning for the Player Frame: an animated red glow around a totem timer while
  you're out of that totem's range, in and out of combat.

## [1.0.6] - 2026-12-05

### Added
- Bronze Borders for the Chat Frame: gives the chat tabs, the chat edit box and the chat buttons
  the same bronze borders as the unit frames, minimap and bag bar.
- Square Minimap: a square minimap with rounded corners and a bronze border like Blizzard's ring,
  filling the space the round map leaves empty.
- Addon Compartment Beside Calendar for the Minimap: moves the addon compartment button to the
  right of the calendar button.

## [1.0.5] - 2026-12-04

### Fixed
- Current Stance Only: choosing a stance from the flyout now switches to it.
- Totem Bars 2 and 3: clicking the Call, Recall and totem buttons now casts them.
- Current Stance Only: when no stance is active, for example after dying, the button shows your
  last stance greyed out instead of an empty slot.

## [1.0.4] - 2026-12-03

### Added
- Separate Call Bars for the Totem Bar (Shaman): two more totem bars next to Blizzard's, so Call of
  the Elements, Call of the Spirits and Call of the Ancestors can all be on screen at once. Each bar
  can switch its Call and change its totems just like Blizzard's, and snaps in Edit Mode.
- Orientation and Flyout Direction for Blizzard's Totem Bar and the Call bars: horizontal with the
  flyouts opening up or down, or vertical with them opening left or right.
- Current Stance Only for the Stance Bar: one button showing the stance you're in, with a flyout to
  pick another that opens up, down, left or right and works in combat.
- Show Spell Icon for the Cast Bar once it's unlocked from the Player Frame, placing the spell icon
  beside the bar just like Blizzard does while it's locked.

## [1.0.3] - 2026-11-27

### Added
- Health Bar Color for the Player, Target, Focus, Target of Target and Focus Target frames: Default
  or Class / Reaction, set separately for each frame.
- Anchor for the HUD Tooltip: its Edit Mode position or the cursor, with X and Y offsets that can
  be dragged or typed in.
- Hide Health Bar for the HUD Tooltip, to remove the bar under unit tooltips.
- Instant Fade for the HUD Tooltip, so it disappears as soon as the mouse leaves a unit or object
  instead of fading out.

## [1.0.2] - 2026-11-27

### Added
- Hide Portrait Combat Text and Hide Player Name for the Player Frame.
- Level Scale for the Player, Target and Focus Frames, to resize the round level badge.
- Blizzard's class icon portrait options on the Player, Target, Focus, Target of Target and
  Focus Target frames.
- Status Text on the Player, Target and Focus Frames: Blizzard's Interface option (Numeric Value,
  Percentage, Both or None), now also in Edit Mode.

## [1.0.1] - 2026-11-27

### Added
- Bar Width slider for the Cast Bar once it's unlocked from the Player Frame, so it can be made
  wider without changing its height.

### Fixed
- Only Tank and Healer Power Bars no longer leaves an empty strip where the power bar was. The
  health bar now fills that space.

## [1.0.0] - 2026-11-25

### Added
- Match Width and Match Height. Size the cast bar, Personal Resource Display, experience and
  reputation bars, swing timer bars, damage meter, chat frame, bags and micro menu to any other
  Edit Mode frame. The match follows the other frame as it changes size.
- Visibility options (Always, In Combat, Out of Combat, Hidden) for the minimap, objective
  tracker, experience and reputation bars, bags and micro menu.
- Raid frame growth, horizontally and vertically, including growing from the center.
- Hide Own Frame for the raid frames and raid style party frames.
- Hide Party Title for the raid style party frames.
- Hide DPS Role Icons and Only Tank and Healer Power Bars for the party and raid frames.
- Keybind Text on the action bars: Default, Short or Hidden.
- Experience Text and Reputation Text: Current / Max, Percentage, or both.
- Movers for frames Edit Mode doesn't cover: Target of Target, Focus Target, Toasts and Loot
  Rolls, with Edit Mode's grid and frame snapping.
- Growth Direction for the toasts and loot rolls.
- Every setting is saved per Edit Mode layout and follows layout renames, copies and deletes.
