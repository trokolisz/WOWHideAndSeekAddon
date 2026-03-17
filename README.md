# WoW Hide & Seek Addon

A World of Warcraft addon for organizing and running custom Hide & Seek games with friends or guildmates.

## Features

- Easy UI for scanning players, setting seeker, and running rounds
- Automatic timer and phase management (hide/seek/finished)
- Tracks found/unfound players and scores
- Invite queue for winners
- Scores and session naming
- Rules panel for game guidelines
- Addon-to-addon sync via custom chat channel (no group required)
- Solo testing loopback mode

## Usage

1. **Install**: Place the addon folder in your `Interface/AddOns` directory.
2. **Join the custom channel**: `/join hideandseek5676` (addon will auto-join, but you can chat here too)
3. **Open the UI**: `/has` or `/hideandseek`
4. **Scan players**: Use 'Scan Target' or 'Scan Group' to add hiders.
5. **Set seeker**: Use 'Set Target' or 'Set Me'.
6. **Start round**: Click 'Start Round'.
7. **Mark found**: Use 'Mark Target Found' or target a player during seek phase.
8. **View scores/rules**: Use the footer buttons.
9. **Solo test**: `/has loopback` to simulate hider sync locally.

## Rules (default)

- You have to hide in the designated area.
- You cannot hide in a spot that can't be reached without leaving the designated area.
- You cannot hide in a spot where you need to fly, use a mount, use an ability (or double jump).
- You cannot use toys.
- After seeking time starts, you cannot move, unless you hide as an NPC.
- If you hide as an NPC, you have to have a set route, and RP walk. You cannot change your route based on the seeker's path, or try to deliberately avoid the seeker.
- You cannot hide in a position that would make it impossible for the seeker to target you.
- If you are found, you can't become a hiding spot for other players. If there is someone hiding in your hitbox, you have to move.

## Advanced

- **Custom channel**: All sync is via `hideandseek5676` (addon auto-joins).
- **No group required**: Anyone in the channel with the addon will sync.
- **Loopback**: `/has loopback` for solo testing (organiser and hider in one client).

## Credits

- Addon by Trokolisz

(This is a vibecoded slop, to fullfill a simple purpose)

---
Enjoy your games! Suggestions and bug reports welcome.