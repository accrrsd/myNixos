import { createState, createComputed, For } from "ags"
import { Astal, Gtk, Gdk } from "ags/gtk4"
import GLib from "gi://GLib"
import Gio from "gi://Gio"
import Mpris from "gi://AstalMpris"
import { execAsync } from "ags/process"
import style from "./style.scss"
import AttachedPanel, { windowAnchorForPanel } from "../../attachedPanel"
import { gaps, applyStyle } from "../../settingsParser"

const LOADING_FILE = `${GLib.get_home_dir()}/.cache/ags-yt/.loading`

function formatTime(seconds: number): string {
  if (!Number.isFinite(seconds) || seconds < 0) return "0:00"
  const total = Math.floor(seconds)
  const mins = Math.floor(total / 60)
  const secs = total % 60
  return `${mins}:${secs.toString().padStart(2, "0")}`
}

export default function MusicPlayer() {
  applyStyle(style)

  let win: Astal.Window
  let urlEntry: Gtk.Entry | null = null
  let pollTimer: number | null = null

  const mpris = Mpris.get_default()

  const [title, setTitle] = createState("Nothing playing")
  const [artist, setArtist] = createState("")
  const [album, setAlbum] = createState("")
  const [isPlaying, setIsPlaying] = createState(false)
  const [hasPlayer, setHasPlayer] = createState(false)
  const [position, setPosition] = createState(0)
  const [length, setLength] = createState(0)
  const [searchResults, setSearchResults] = createState<Array<{ title: string; url: string }>>([])
  const [isSearching, setIsSearching] = createState(false)
  const [loadingTitle, setLoadingTitle] = createState("")

  const checkLoading = () => {
    try {
      const f = Gio.File.new_for_path(LOADING_FILE)
      if (f.query_exists(null)) {
        const [, bytes] = GLib.file_get_contents(LOADING_FILE)
        setLoadingTitle(new TextDecoder().decode(bytes))
      } else {
        setLoadingTitle("")
      }
    } catch (_e) {
      setLoadingTitle("")
    }
  }

  const findPlayer = (): any | null => {
    try {
      const players: any[] = mpris.get_players ? mpris.get_players() : (mpris.players || [])
      if (!players || players.length === 0) return null
      const mpvPlayers = players.filter((p) => {
        const id = `${p.busName || ""} ${p.identity || ""} ${p.entry || ""}`.toLowerCase()
        return id.includes("mpv")
      })
      const playing = mpvPlayers.find((p) => p.playbackStatus === Mpris.PlaybackStatus.PLAYING)
      return playing ?? mpvPlayers[0] ?? players[players.length - 1]
    } catch (_e) {
      return null
    }
  }

  const syncPlayer = () => {
    const p = findPlayer()
    if (!p) {
      setHasPlayer(false)
      setTitle("Nothing playing")
      setArtist("")
      setAlbum("")
      setIsPlaying(false)
      setPosition(0)
      setLength(0)
      return
    }
    setHasPlayer(true)
    setTitle(p.title || "Untitled")
    setArtist(p.artist || "")
    setAlbum(p.album || "")
    const status = p.playbackStatus ?? p.playBackStatus
    setIsPlaying(status === Mpris.PlaybackStatus.PLAYING)
    setPosition(typeof p.position === "number" ? p.position : 0)
    setLength(typeof p.length === "number" && p.length > 0 ? p.length : 0)
  }

  const stopPolling = () => {
    if (pollTimer !== null) {
      GLib.source_remove(pollTimer)
      pollTimer = null
    }
  }

  const startPolling = () => {
    stopPolling()
    syncPlayer()
    pollTimer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 1000, () => {
      syncPlayer()
      checkLoading()
      return GLib.SOURCE_CONTINUE
    })
  }

  // YouTube URLs are routed through ags-yt-play: direct TCP/TLS to
  // googlevideo.com is blocked on this network, but HTTP/3 (QUIC — the
  // transport browsers use) works, so the audio is downloaded first and
  // played as a local file (full MPRIS metadata via mpv + mpris.so).
  const YT_URL_RE = /^https?:\/\/(www\.|music\.)?(youtube\.com|youtu\.be)\//i

  const playTarget = (target: string) => {
    const trimmed = target.trim()
    if (!trimmed) return
    const isYouTube = YT_URL_RE.test(trimmed)
    execAsync(
      isYouTube
        ? ["setsid", "-f", "ags-yt-play", trimmed]
        : [
            "setsid",
            "-f",
            "mpv",
            "--no-video",
            "--really-quiet",
            "--force-window=no",
            trimmed,
          ],
    ).catch((e) => {
      console.error("[MusicPlayer] Failed to launch playback:", e)
    })
    if (win) win.visible = true
    checkLoading()
    GLib.timeout_add(GLib.PRIORITY_DEFAULT, 600, () => {
      syncPlayer()
      return GLib.SOURCE_REMOVE
    })
  }

  const isDirectTarget = (val: string): boolean =>
    /^https?:\/\//i.test(val) || val.startsWith("/") || val.startsWith("~") || val.startsWith(".")

  const runSearch = (query: string) => {
    setIsSearching(true)
    execAsync(["yt-dlp", "--flat-playlist", "-J", `ytsearch5:${query}`])
      .then((out) => {
        try {
          const data = JSON.parse(out)
          const entries = Array.isArray(data?.entries) ? data.entries : []
          setSearchResults(
            entries
              .filter((e: any) => e && (e.title || e.id))
              .slice(0, 5)
              .map((e: any) => ({
                title: String(e.title || "(unknown)"),
                url: e.url || `https://www.youtube.com/watch?v=${e.id}`,
              })),
          )
        } catch (e) {
          console.error("[MusicPlayer] Failed to parse search results:", e)
          setSearchResults([])
        } finally {
          setIsSearching(false)
        }
      })
      .catch((e) => {
        console.error("[MusicPlayer] YouTube search failed:", e)
        setSearchResults([])
        setIsSearching(false)
      })
  }

  const handleSubmit = (val: string): boolean => {
    const trimmed = val.trim()
    if (!trimmed) return false
    if (isDirectTarget(trimmed)) {
      playTarget(trimmed)
      setSearchResults([])
      return true
    }
    runSearch(trimmed)
    return false
  }

  const onKey = (_e: Gtk.EventControllerKey, keyval: number) => {
    if (keyval === Gdk.KEY_Escape) {
      win.visible = false
      return true
    }
  }

  return (
    <window
      $={(ref) => {
        win = ref
        ;(win as any).playWith = (target: string) => {
          handleSubmit(target)
        }
      }}
      name="music-player"
      class="music-player-window"
      namespace="music-player"
      anchor={windowAnchorForPanel("top-left")}
      exclusivity={Astal.Exclusivity.IGNORE}
      layer={Astal.Layer.OVERLAY}
      keymode={Astal.Keymode.ON_DEMAND}
      onNotifyVisible={({ visible }) => {
        if (visible) {
          startPolling()
        } else {
          stopPolling()
          setSearchResults([])
        }
      }}
    >
      <Gtk.EventControllerKey onKeyPressed={onKey} />
      {/* Margins keep the top-left player away from screen edges/corners */}
      <AttachedPanel
        anchor="top-left"
        className="music-player-card"
        spacing={10}
        margins={{
          top: Math.max(gaps.top, 24),
          left: Math.max(gaps.left, 24),
        }}
        halign={Gtk.Align.START}
        valign={Gtk.Align.START}
      >
        <label label="MUSIC PLAYER" class="music-section-title" xalign={0} />
        <label label={title} class="music-title" xalign={0} ellipsize={3} />
        <label
          label={createComputed(() => (loadingTitle() ? `Loading: ${loadingTitle()}…` : ""))}
          class="music-loading-hint"
          xalign={0}
          ellipsize={3}
          visible={createComputed(() => loadingTitle().length > 0)}
        />
        <label
          label={artist}
          class="music-subtitle"
          xalign={0}
          ellipsize={3}
          visible={createComputed(() => artist().length > 0)}
        />
        <label
          label={album}
          class="music-subtitle"
          xalign={0}
          ellipsize={3}
          visible={createComputed(() => album().length > 0)}
        />

        <Gtk.ProgressBar
          class="music-progress"
          fraction={createComputed(() => {
            const len = length()
            if (len <= 0) return 0
            return Math.max(0, Math.min(1, position() / len))
          })}
        />
        <box orientation={Gtk.Orientation.HORIZONTAL} spacing={6}>
          <label
            label={createComputed(() => formatTime(position()))}
            class="music-time"
            xalign={0}
            hexpand
          />
          <label
            label={createComputed(() => formatTime(length()))}
            class="music-time"
            xalign={1}
          />
        </box>

        <box
          orientation={Gtk.Orientation.HORIZONTAL}
          spacing={8}
          halign={Gtk.Align.CENTER}
          sensitive={hasPlayer}
        >
          <button
            class="music-ctrl-btn"
            tooltipText="Previous"
            onClicked={() => {
              findPlayer()?.previous?.()
              syncPlayer()
            }}
          >
            <image iconName="media-skip-backward-symbolic" />
          </button>
          <button
            class="music-ctrl-btn music-ctrl-primary"
            tooltipText={createComputed(() => (isPlaying() ? "Pause" : "Play"))}
            onClicked={() => {
              findPlayer()?.play_pause?.()
              syncPlayer()
            }}
          >
            <image
              iconName={createComputed(() =>
                isPlaying() ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
              )}
            />
          </button>
          <button
            class="music-ctrl-btn"
            tooltipText="Stop"
            onClicked={() => {
              findPlayer()?.stop?.()
              syncPlayer()
            }}
          >
            <image iconName="media-playback-stop-symbolic" />
          </button>
          <button
            class="music-ctrl-btn"
            tooltipText="Next"
            onClicked={() => {
              findPlayer()?.next?.()
              syncPlayer()
            }}
          >
            <image iconName="media-skip-forward-symbolic" />
          </button>
        </box>

        <Gtk.Separator />

        <box orientation={Gtk.Orientation.HORIZONTAL} spacing={6}>
          <entry
            $={(ref) => (urlEntry = ref)}
            hexpand
            placeholderText="URL, path, or YouTube search..."
            onActivate={(self) => {
              const cleared = handleSubmit(self.get_text())
              if (cleared) self.set_text("")
            }}
          />
          <button
            class="music-ctrl-btn"
            onClicked={() => {
              const val = urlEntry?.get_text() || ""
              const cleared = handleSubmit(val)
              if (cleared) urlEntry?.set_text("")
            }}
          >
            <label label="Play" />
          </button>
        </box>

        <box
          orientation={Gtk.Orientation.VERTICAL}
          spacing={4}
          visible={createComputed(() => isSearching() || searchResults().length > 0)}
        >
          <label
            label={createComputed(() => (isSearching() ? "Searching YouTube..." : "Results"))}
            class="music-search-hint"
            xalign={0}
          />
          <For each={searchResults} id={(res) => res.url}>
            {(res) => (
              <button
                class="music-search-btn"
                hexpand
                onClicked={() => {
                  playTarget(res.url)
                  setSearchResults([])
                  urlEntry?.set_text("")
                }}
              >
                <label label={res.title} xalign={0} ellipsize={3} hexpand />
              </button>
            )}
          </For>
        </box>
      </AttachedPanel>
    </window>
  )
}
