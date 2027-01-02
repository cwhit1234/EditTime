# EditTime

EditTime fills in the gaps in Blizzard's Edit Mode for WoW Forever. Every option lives inside Edit Mode itself:
select a frame and EditTime's settings appear in a panel attached to Blizzard's settings window, styled to match.
Settings are saved per Edit Mode layout, so each layout keeps its own setup.

## Features

### Automatic Layouts

Pick an Edit Mode layout for the open world, dungeons, raids and battlegrounds, and EditTime switches to it as you
enter each one, so you never have to change layouts by hand. The settings sit in a panel attached to the main Edit
Mode window and are saved per character. Choose Don't Change to leave a type of content alone. A dungeon you
enter with a raid group, such as Blackrock Spire for Upper Blackrock Spire, uses your raid layout, and so does a
dungeon group that converts to a raid inside.

A layout is only switched when you go somewhere new, so a layout you pick yourself stays until you leave. Switches
wait until combat ends, and while Edit Mode is open they wait until you close it.

### Shown Frames Per Layout

Blizzard's Edit Mode checkboxes that show frames while you edit, such as Party Frames, Raid Frames, Boss Frames
and Cast Bar, apply to every layout at once. EditTime remembers them for each layout instead, so a party layout
can show the party frames and a raid layout the raid frames, and switching layouts (by hand, with your spec or
with Automatic Layouts) brings each layout's checkboxes back. A layout starts with whatever was ticked the first
time you use it with EditTime, and keeps your changes from then on. The grid, snapping and advanced options
settings stay shared, as before.

If you switch layouts while Edit Mode is open, the checkboxes change right away, but Blizzard only shows or
hides the frames when Edit Mode opens. So when the frames on screen no longer match the checkboxes, a **Show
This Layout's Frames** button appears above the Edit Mode window. Click it and Edit Mode closes and reopens in
one go, with the right frames. It's a secure button, so the game itself does the closing and reopening, the
same as if you did it by hand. Blizzard still asks first if you have unsaved changes.

### Match Width and Match Height

Size a frame to the width or height of any other Edit Mode frame. For example, you can make an unlocked cast bar
exactly as wide as your Essential Cooldowns, or make a vertical micro menu as tall as the minimap. The match keeps
up as the other frame changes size, and anything that changes during combat is applied when combat ends. Matching the
Party or Raid Frames always uses a full group, a full party or a raid of the Raid Frames' View Raid Size, laid out
with your Edit Mode settings, so the match holds steady in and out of groups.

To follow the group you're in instead, pick **Current Party or Raid Frames**. The match then follows the Party
Frames in a party and the Raid Frames in a raid, sized to the member frames that are showing, so it grows and
shrinks as people join or leave, in combat too. While you're not in a group, the frame keeps its own size (for
the Cast Bar, its Bar Width). Edit Mode shows that too, until you click the Party Frames or the Raid Frames to
preview following them. The preview stays while you select the matched frame, and ends when you select anything
else or click away.

| Frame                     | Width | Height | Notes                                                   |
|---------------------------|:-----:|:------:|---------------------------------------------------------|
| Cast Bar                  | Yes   |        | Unlock it from the Player Frame and move it first       |
| Personal Resource Display | Yes   | Yes    | Width while horizontal, height while vertical           |
| Experience and Status bars| Yes   |        | Move the bar away from its default position first       |
| Swing Timer bars          | Yes   | Yes    | Move the bar away from its default position first       |
| Damage Meter              | Yes   | Yes    | Replaces its own width and height settings while matched|
| Chat Frame                | Yes   | Yes    | Replaces its own width and height settings while matched|
| Bags                      | Yes   | Yes    | Scales as a whole, so pick width or height              |
| Micro Menu                | Yes   | Yes    | Scales as a whole, so pick width or height              |

Blizzard only gives the Cast Bar a Bar Size setting, which scales the whole bar. Once the Cast Bar is unlocked
from the Player Frame and moved, EditTime adds a **Bar Width** slider so you can make it wider (or narrower)
without changing its height. Match Width takes over while it's set, except with Current Party or Raid Frames,
where Bar Width is the width used while you're not in a group.

**Group Anchor** (Cast Bar) keeps the unlocked Cast Bar below, above, left or right of the Party or Raid Frames
your group is using, so a single layout works for both. Combine it with Match Width set to Current Party or Raid
Frames to make the bar exactly as wide as your group's frames. While you're not in a group, the bar sits at its
own Edit Mode position.

In Edit Mode the bar starts at that position: drag it to set where it goes while you're not in a group. Click
the Party Frames or the Raid Frames to see the bar follow them. Then select the bar and drag it, or use the arrow
keys, to set the gap; the X and Y Offset sliders set it too. Moving the bar during that preview never changes its
own position.

**Show Spell Icon** (Cast Bar) shows the icon of the spell you're casting beside the unlocked Cast Bar, in the
same spot Blizzard puts it while the bar is locked under the Player Frame. While the bar is locked, Blizzard
already shows the icon, so the option is greyed out.

**Show Spell Rank** (Cast Bar) adds the rank of the spell you're casting to the bar's text, so Healing Wave shows
as Healing Wave (Rank 2). Spells without ranks keep their plain name. Works whether the bar is locked to the Player
Frame or not.

Bags and the Micro Menu scale evenly so the buttons keep their shape. Since a single scale can only fit one
target, choosing a width match clears the height match and vice versa. Any Edit Mode frame can be the one you
match to, including Cooldown Viewer groups, action bars and unit frames.

### Personal Resource Display

**Orientation** (Personal Resource Display) can be Horizontal or Vertical. Vertical stands the bars up side by side,
health on the left, then power and the alternate power bar, each filling from the bottom, with your class resource
centered underneath. Blizzard's settings keep working on their side: Health Bar Height and Power Bar Height set how
thick each bar is, Bar Padding the gap between them, and Bar Width how tall they are. Match Height sets the height
instead, so the display can stand next to raid style party frames at exactly their height. Heal prediction, absorbs
and the cost of the spell you're casting turn with the bars.

**Click Casting** (Personal Resource Display) makes the display work with Blizzard's click casting, set up in the
spellbook's Click Casting panel, the same way the Player Frame does. Left click targets you and right click opens
your menu. Hovering the bars still shows their text, and the display shows and hides with Blizzard's Visibility
setting, in and out of combat.

### Cooldown Manager

**Hide Cooldown Swipe** (Essential Cooldowns, Utility Cooldowns and Tracked Buffs) removes the dark sweep across the
icons while a spell is on cooldown or a buff runs down. The countdown still shows.

**Center Icons** (Essential Cooldowns, Utility Cooldowns and Tracked Buffs) keeps the icons that are showing centered in the
element at all times, whether it is horizontal or vertical. Blizzard only arranges the icons when the whole element
refreshes, so an icon that hides or has nothing to show keeps its slot and leaves a gap. Tracked Buffs even keeps a
slot on purpose for every buff that isn't active. With Center Icons those
gaps close straight away, and a short last row or column sits in the middle too.

### Visibility

Choose Always, In Combat, Out of Combat or Hidden for the Minimap, Objective Tracker, Experience and Reputation
bars, Bags and Micro Menu. Everything shows while Edit Mode is open. In vehicles and pet battles the Micro Menu
moves onto Blizzard's vehicle bar and stays usable there.

### Party and Raid Frames

**Hide Own Frame** (Raid Frames and raid style Party Frames). Removes your own frame and closes the gap it leaves.
If Blizzard redraws the frames during combat, for example when someone leaves the group, your frame may come back
until combat ends. EditTime never hides or covers anyone else's frame.

**Hide Party Title** removes the "Party" label above the raid style Party Frames.

**Group Titles Beside Groups** (Raid Frames, with Groups set to Separate Groups (Horizontal)) moves each "Group 1",
"Group 2" label from above its row to beside it, and closes the rows up into the space the labels took. **Group
Title Side** puts the labels on the left or the right of the frames. Like Hide Own Frame, the frames are moved out of
combat; if Blizzard redraws them during combat, its own layout shows until combat ends.

**Hide DPS Role Icons** removes the role icon from damage dealers.

**Only Tank and Healer Power Bars** removes the power bar from damage dealers and lets the health bar use the
space. Players without an assigned role keep their bar. Buff and debuff icons stay where they would sit above a
power bar, because that position is shared with Blizzard's protected private aura system.

### Unit Frames

**Health Bar Color** (Player, Target, Focus, Target of Target and Focus Target frames) can be Default or Class /
Reaction. With Class / Reaction, players show in their class color, and everyone else is red, yellow or green
depending on how they feel about you, or grey when they're tapped by someone else or offline. Each frame has its
own setting, so you can color your target by class and keep your own frame green.

**Only Show Health Bar** (Player Frame) removes the power bar and shows a single, taller health bar. The frame is
redrawn in bronze with one opening instead of two, so there's no line through the bar and missing health shows a
plain empty bar. The health bar, incoming heals, absorbs and the health loss flash fill the opening with Blizzard's
own textures, and the fill still matches your health percentage. The combat and resting glows are reshaped to fit
the frame, and your name centers on its bronze name plate. In a vehicle, or while Blizzard shows an extra power bar
under your frame, the frame keeps Blizzard's normal look.

**Show Five Second Rule** (Player Frame and Personal Resource Display) runs a spark along your mana bar for the
five seconds after you spend mana, while your spirit regeneration is paused. When it reaches the end, full regen
is back. It counts casts that actually took mana, so a free cast such as one with Clearcasting doesn't start it.
The Player Frame and the Personal Resource Display each have their own checkbox. On a vertical Personal Resource
Display the spark climbs from bottom to top. While Edit Mode is open it loops, so you can see where it shows. It
only appears while the bar shows mana, not in forms that use rage or energy.

**Hide Debuffs** (Target of Target and Focus Target frames) removes the small debuff icons Blizzard shows beside
each frame. The two frames are set separately.

### Buffs and Debuffs

**Stop Aura Flashing** (Buff Frame and Debuff Frame) stops the flashing Blizzard gives a buff or debuff once it has
less than 31 seconds left. Short auras start under that, which is why some of them flash as soon as they appear.
With the option on they stay fully visible, and the time left still shows below each one.

### Swing Timers

**Only While Attacking** (each Swing Timer bar) makes the bar work like the cast bar: it only shows while you're
attacking with that weapon, and until the swing in progress finishes. The Main Hand and Off Hand bars follow your
auto attack, and the Ranged bar follows Auto Shot, Shoot or Throw. It works together with Blizzard's own Visibility
setting, so with In Combat the bar shows in combat while you're attacking.

**Show Weapon Speed** (each Swing Timer bar) shows the weapon's current speed, haste included, between swings
instead of 0.0.

### Totem Timers

**Hide Totem Timer Swipe** (Player Frame) removes the dark sweep that drains across the round totem timers under
the Player Frame. The time left still shows below each one.

**Totem Range Warning** (Player Frame) puts an animated red glow around a totem timer's ring while you're too far
from that totem to get its effect: a flash as it starts, then a pulsing ring with sparks circling it. Out of combat EditTime watches the totem's buff on you: once the
buff from your own totem has been on you, losing it means you've left its range. Only the totems you have a timer
for are checked, and the same buff from another shaman's totem doesn't count. In combat the game hides those buffs
from addons, so EditTime switches to distance instead: it notes where you stood when the totem went down (or where
you cast Totemic Call) and takes the totem's range from its spell description, like "party members within 30
yards". Totems that neither give you a buff nor have such a range, such as Searing or Magma Totem, are never
marked. The distance check only runs in combat while a totem with a range is down, a few times a second, and costs
next to nothing. In places where the game also hides your position, the glow only works out of combat.

### Totem Bar

**Separate Call Bars** (Totem Bar, Shaman) adds two more totem bars, so Call of the Elements, Call of the Spirits
and Call of the Ancestors can all be on screen at once instead of switching between them. Blizzard's own bar stays
as bar 1. The new bars start on the second and third Call and work the same way as Blizzard's: hover the Call
button and click the arrow to choose which Call the bar shows, or hover a totem and click its arrow to pick a
different totem for that slot. Totem changes made on any bar show up on the others right away. Changing totems
works out of combat, as with Blizzard's bar. Move the bars in Edit Mode like any other frame, with grid and frame
snapping.

**Orientation** and **Flyout Direction** (Totem Bar and each Call bar) lay a bar out horizontally or vertically
and choose which way its flyouts open: up or down for a horizontal bar, right or left for a vertical one. Each bar
has its own settings. Blizzard's bar can only change its layout out of combat, so a change made during a fight
applies when combat ends.

### Stance Bar

**Current Stance Only** shrinks the Stance Bar to a single button showing the stance, form, aura or presence
you're in. Click it to open a flyout with all of them and click one to switch. The flyout works in combat and
closes once you pick. **Flyout Direction** chooses whether it opens up (the default), down, left or right. Your
stance keybinds keep working as before. While Edit Mode is open the full bar is shown so you can select and move
it.

### Minimap

**Square Minimap** turns the round minimap into a square with rounded corners, framed by the same bronze band as
Blizzard's ring, and grows the map to fill the space the ring sat in. The square starts below the addon
compartment button so it never covers it, and the day and night indicator moves into its top right corner. It
follows the minimap's Size setting and works with Rotate Minimap. Addons that place buttons around the minimap
are told it's square, and buttons made with LibDBIcon move out to the new edge right away.

**Addon Compartment Beside Calendar** moves the addon compartment button to the right of the calendar button,
at the end of the zone header, instead of under it (or over it, with the header below the map). With Square
Minimap on, this lets the square use the full height.

### Chat Frame

**Bronze Borders** gives the chat tabs, the box you type in and the chat buttons beside the chat the same bronze
borders as the unit frames, minimap and bag bar. It uses recolored copies of Blizzard's own chat art, so every
border keeps its exact shape and only changes color. Whisper windows and minimized windows get it too. While you
type, the edit box still glows in the color of the channel you're talking in, as Blizzard draws it.

### Tooltip

**Anchor** (HUD Tooltip) keeps tooltips at their Edit Mode position or attaches them to your cursor. With Cursor
selected, the X Offset and Y Offset sliders move the tooltip away from the cursor, and you can also type an exact
value into the box beside each slider. At 0, 0 the tooltip's bottom left corner sits right at the cursor. Only
tooltips that would normally appear at the Edit Mode position follow the cursor. Tooltips that a frame places
next to itself stay where they are.

**Hide Health Bar** (HUD Tooltip) removes the health bar that appears under the tooltip for players and NPCs.

**Instant Fade** (HUD Tooltip) makes the tooltip disappear the moment your mouse leaves a unit or object in the
world, or a unit frame, instead of slowly fading out.

### Text

**Hide Portrait Combat Text** (Player Frame) hides the damage, healing and miss numbers that flash over your
portrait. **Hide Player Name** removes your name from the Player Frame.

**Level Scale** (Player, Target and Focus Frames) makes the round level badge bigger or smaller, from 50% to
200%. It grows around its center, so it stays in place on the frame.

**Class icon portraits** bring Blizzard's two Interface options into Edit Mode. The Player Frame gets the one
that replaces your own portrait with your class icon. The Target, Focus, Target of Target and Focus Target frames
get the one for other players. Both are shared with Blizzard's options, so changing them in either place updates
the other.

**Status Text** (Player, Target and Focus Frames) is Blizzard's own Status Text option from the Interface
settings, available right in Edit Mode: Numeric Value, Percentage, Both or None. Like the original it applies to
every unit frame, and changing it in either place updates the other.

**Keybind Text** on every action bar can be Default, Short or Hidden. Short turns Shift + Mouse Button 4 into
`SM4`, Ctrl + Numpad 1 into `CN1` and Mouse Wheel Up into `WU`. Letters and function keys keep their normal names
with the modifier in front, like `SQ` or `CF1`. Gamepad bindings and the out of range dot are left alone.

**Experience Text** and **Reputation Text** can show Current / Max (the default), a percentage, or both. The
setting follows the bar type, whichever status bar slot it ends up in.

### More frames you can move

Some frames have no place in Blizzard's Edit Mode. EditTime gives them selection boxes that look and behave like
Blizzard's: click one to select it, drag it to move it, and use Reset To Default Position to put it back.

| Frame            | Notes                                                              |
|------------------|--------------------------------------------------------------------|
| Target of Target | Saved relative to the Target Frame, so it still follows it         |
| Focus Target     | Saved relative to the Focus Frame, so it still follows it          |
| Toasts           | Can grow up (the default) or down                                  |
| Loot Rolls       | Can grow up (the default) or down                                  |
| Damage Meter 2, 3| Extra Damage Meter windows (Healing Done, Interrupts and so on)    |

Blizzard's Damage Meter can show up to three windows, but only the first has an Edit Mode box. EditTime adds one
for each extra window, labelled with the meter type it shows, and saves its position per layout. A new window
starts the same size as the first one, and EditTime remembers that size. Moving or resizing an extra window by
hand outside Edit Mode updates the saved spot.

**Show Only Out of Combat** hides a Damage Meter window during combat, the one choice Blizzard's Visibility
setting doesn't have. Each window has its own checkbox: below the Damage Meter's settings for the first window,
and in the box settings of the others. Blizzard's Visibility setting still shows or hides the whole meter first,
so leave it on Always (or In Group) for an out of combat window to show.

With Edit Mode's Snap option turned on, these frames snap just like Blizzard's own: to the grid, the edges and
center of the screen, and the edges and corners of other frames, with the same red guide lines while you drag.
Blizzard's frames don't snap to them in return, and the arrow keys don't nudge them. Both would require changing
Edit Mode's internal data, which EditTime avoids.

## Installation

Copy the `EditTime` folder into:

```
World of Warcraft\_forever_\Interface\AddOns\
```

so that `EditTime.toc` sits at `...\Interface\AddOns\EditTime\EditTime.toc`.

## Compatibility

EditTime works with Blizzard's own Edit Mode and default frames. Addons that replace those frames entirely, or
that add their own options to the Edit Mode settings window, may overlap with what EditTime does.

## How EditTime stays safe

EditTime is built so it never causes "Interface action failed because of an AddOn" errors.

* It never replaces or edits Blizzard's code or Edit Mode's saved data. It only reacts after Blizzard has done
  its own work.
* Changes to protected frames, such as the party and raid frames, are only made out of combat.
* Frames that share a layout with the action bars are faded rather than hidden, so their layout stays untouched.
* Some unit information is hidden from addons in certain places. When EditTime can't be certain about something,
  it leaves the frame exactly as Blizzard drew it.

## License

MIT. See [LICENSE](LICENSE).

## Development

EditTime embeds no libraries. Releases are packaged by
[BigWigsMods/packager](https://github.com/BigWigsMods/packager) on tag push.

To work on it, link the repository into your AddOns folder:

```
mklink /J "<WoW folder>\_forever_\Interface\AddOns\EditTime" "<path to this repository>"
```

The addon list icon is built from `Gallery/EditTimeLogo.png` with `python tools/build_logo.py`.

The bronze chat textures in `Media/ChatBronze` are built with `python tools/build_chat_bronze.py` from the
client's art export (run `ExportInterfaceFiles art` in the console at the login screen, with the game started
with `-console`). The square minimap's border and mask in `Media/SquareMinimap` are drawn by
`python tools/build_square_minimap.py`, and the totem range glow in `Media/TotemGlow` by
`python tools/build_totem_glow.py`. The Player Frame art without the line between the bars, in
`Media/PlayerHealthOnly`, is built from the art export with `python tools/build_player_health_only.py`.

To check for taint, run `/console taintLog 1`, play for a while, then look for EditTime in `Logs\taint.log`.
