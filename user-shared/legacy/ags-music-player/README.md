# legacy/ags-music-player

The AGS MusicPlayer widget + its YouTube playback helper script, moved out of
the active config on 2026-12-24 because the widget did not work reliably
(MPRIS/player desync, long silent downloads before playback).

## Contents
- `MusicPlayer/` — the AGS v3 widget (index.tsx + style.scss), exactly as it
  was when removed (includes the latest-wins kill sweep + loading-hint fixes).
- `ags-yt-play.nix` — standalone Home Manager module providing the
  `ags-yt-play` shell script (yt-dlp metadata + curl HTTP/3 download + mpv
  with mpv-mpris). Not imported anywhere.

## What stayed in the active config
`mpv`, `yt-dlp` and the `mpv-mpris` mpv.conf are still installed by
`user-shared/accrrsd/app/ags/default.nix` — they are general-purpose.

## How to restore
1. `mv legacy/ags-music-player/MusicPlayer user-shared/accrrsd/app/ags/src/widget/`
2. In `user-shared/accrrsd/app/ags/src/app.ts` re-add:
   - `import MusicPlayer from "./widget/MusicPlayer"` (next to the other widget imports)
   - `let musicPlayer: Gtk.Window` (next to the other window vars)
   - the factory:
     ```ts
     function ensureMusicPlayer(): Gtk.Window {
       if (!musicPlayer) {
         musicPlayer = createRoot(() => {
           const win = MusicPlayer() as Gtk.Window
           app.add_window(win)
           win.visible = false
           return win
         })
       }
       return musicPlayer
     }
     ```
   - the switch branch in `app.start({ requestHandler ... })`:
     ```ts
           case "music": {
             const player = ensureMusicPlayer()
             const target = request[1] ? decodeURIComponent(request[1]) : ""
             if (target) {
               ;(player as any).playWith?.(target)
               player.visible = true
             } else {
               player.visible = !player.visible
             }
             return res("ok")
           }
     ```
3. In `user-shared/accrrsd/app/ags/default.nix` add
   `imports = [ ../../../../legacy/ags-music-player/ags-yt-play.nix ];`
   (4 levels up: ags -> app -> accrrsd -> user-shared -> repo root), or paste
   the `ags-yt-play` writeShellApplication back into a `let` block and add it
   to `home.packages`.
4. Rebuild and restart AGS.
