import { createState, createComputed } from "ags"
import { Astal, Gtk, Gdk } from "ags/gtk4"
import AstalApps from "gi://AstalApps"
import Graphene from "gi://Graphene"
import app from "ags/gtk4/app"
import { execAsync } from "ags/process"
import GLib from "gi://GLib"
import Gio from "gi://Gio"
import style from "./style.scss"
import {
  gaps,
  eraserRadius,
  hyprRounding,
  createCornerWidget,
  launcherFont,
  launcherIconSize,
  configState,
  getEffectiveOpacity,
  CommandConfig,
  heightMode,
  computeIconSize,
  computeGaps,
  fancySpeed,
  fancySettings,
  applyStyle
} from "../../settingsParser"
import { appLauncherPlugins } from "./appLauncherPlugins"
import SearchBar from "../../ui/SearchBar"

const { BOTTOM } = Astal.WindowAnchor

// AppImages and standalone executables in ~/AppImages have no .desktop
// entries, so AstalApps (the xdg desktop database) never lists them. We scan
// the directory directly and surface matching files as launcher items.
const APPLICATION_IMAGES_DIR = `${GLib.get_home_dir()}/AppImages`

// Plain executables in ~/AppImages are standalone console binaries (e.g.
// herdr, a terminal TUI). Host them in a terminal so their UI has a place
// to live; matches the hyprland `terminal` variable (kitty).
const TERMINAL = "kitty"

export interface LauncherItem {
  id: string
  name: string
  iconName: string
  action: () => void
}

interface HeightModeStrategy {
  updateList(
    targetItems: LauncherItem[],
    currentList: () => LauncherItem[],
    setList: (items: LauncherItem[]) => void,
    animationTimeoutIdRef: { value: number | null }
  ): void

  getContentHeight(cfg: any): number
}

const FullHeightStrategy: HeightModeStrategy = {
  updateList(targetItems, _, setList, animationTimeoutIdRef) {
    if (animationTimeoutIdRef.value !== null) {
      GLib.source_remove(animationTimeoutIdRef.value)
      animationTimeoutIdRef.value = null
    }
    setList(targetItems)
  },

  getContentHeight(cfg) {
    const iconSize = computeIconSize(cfg["launcher.font"], cfg["launcher.icon_size_multiplier"])
    return 8 * (iconSize + 16) + 94
  }
}

const FancyHeightStrategy: HeightModeStrategy = {
  updateList(targetItems, currentList, setList, animationTimeoutIdRef) {
    if (animationTimeoutIdRef.value !== null) {
      GLib.source_remove(animationTimeoutIdRef.value)
      animationTimeoutIdRef.value = null
    }

    const cfg = configState.peek().app_launcher
    const settings = cfg.fancy_settings || { speed: 0.05, fold_type: "simultaneous-debounce", transition_duration: null }
    const foldType = settings.fold_type || "simultaneous-debounce"
    const speed = settings.speed ?? 0.05

    if (targetItems.length === 0) {
      if (foldType === "simultaneous") {
        setList([])
        return
      } else if (foldType === "simultaneous-debounce") {
        const delayMs = Math.round(speed * 4 * 1000)
        animationTimeoutIdRef.value = GLib.timeout_add(GLib.PRIORITY_DEFAULT, delayMs, () => {
          setList([])
          animationTimeoutIdRef.value = null
          return GLib.SOURCE_REMOVE
        })
        return
      }
      // For "sequential", we do not return early, allowing it to fall through to the sequential loop below
    }

    const targetLength = targetItems.length

    function step() {
      const current = currentList()
      const currentLength = current.length
      const delayMs = Math.round(speed * 1000)

      if (currentLength < targetLength) {
        const nextItem = targetItems[currentLength]
        setList([...current, nextItem])
        animationTimeoutIdRef.value = GLib.timeout_add(GLib.PRIORITY_DEFAULT, delayMs, () => {
          step()
          return GLib.SOURCE_REMOVE
        })
      } else if (currentLength > targetLength) {
        setList(current.slice(0, -1))
        animationTimeoutIdRef.value = GLib.timeout_add(GLib.PRIORITY_DEFAULT, delayMs, () => {
          step()
          return GLib.SOURCE_REMOVE
        })
      } else {
        let contentChanged = false
        for (let i = 0; i < currentLength; i++) {
          if (current[i].id !== targetItems[i].id) {
            contentChanged = true
            break
          }
        }
        if (contentChanged) {
          setList(targetItems)
        }
        animationTimeoutIdRef.value = null
      }
    }

    const current = currentList()
    const minLen = Math.min(current.length, targetLength)
    let contentChanged = false
    for (let i = 0; i < minLen; i++) {
      if (current[i].id !== targetItems[i].id) {
        contentChanged = true
        break
      }
    }
    if (contentChanged) {
      const updated = [...targetItems.slice(0, minLen), ...current.slice(minLen)]
      setList(updated)
    }

    step()
  },

  getContentHeight() {
    return -1
  }
}

export default function Applauncher() {
  applyStyle(style)
  let contentbox: Gtk.Box
  let searchentry: Gtk.Entry
  let win: Astal.Window
  const currentQueryIdRef = { value: 0 }

  const apps = new AstalApps.Apps()
  const [list, setList] = createState(new Array<LauncherItem>())
  const [selectedIndex, setSelectedIndex] = createState(0)

  const strategies = {
    full: FullHeightStrategy,
    fancy: FancyHeightStrategy,
  }

  const getStrategy = () => {
    const mode = configState.peek().app_launcher.height_mode
    return strategies[mode] || FullHeightStrategy
  }

  const animationTimeoutRef = { value: null as number | null }

  const transitionDuration = createComputed(() => {
    const cfg = configState().app_launcher
    const settings = cfg.fancy_settings || { speed: 0.05, fold_type: "simultaneous-debounce", transition_duration: null }
    if (typeof settings.transition_duration === "number" && settings.transition_duration > 0) {
      return settings.transition_duration
    }
    const speed = settings.speed ?? 0.05
    return Math.round(speed * 8 * 1000)
  })

  function updateList(targetItems: LauncherItem[]) {
    const strategy = getStrategy()
    strategy.updateList(targetItems, () => list.peek(), setList, animationTimeoutRef)
  }

  // Derived state for the current page items (8 items per page)
  const displayedList = createComputed(() => {
    const matches = list()
    const index = selectedIndex()
    const page = Math.floor(index / 8)
    return matches.slice(page * 8, (page + 1) * 8)
  })

  // Derived state for local selected index on the current page
  const localSelectedIndex = createComputed(() => {
    return selectedIndex() % 8
  })

  // Derived states for pagination indicator
  const totalPages = createComputed(() => {
    return Math.ceil(list().length / 8)
  })

  const currentPage = createComputed(() => {
    return Math.floor(selectedIndex() / 8) + 1
  })

  const showPageIndicator = createComputed(() => {
    return totalPages() > 1
  })

  // Left fillet (concave corner)
  const leftFillet = createCornerWidget(
    eraserRadius,
    eraserRadius,
    0,
    0,
    eraserRadius,
    "launcher-fillet-left",
    Gtk.Align.END,
    () => getEffectiveOpacity()
  )

  // Right fillet (concave corner)
  const rightFillet = createCornerWidget(
    eraserRadius,
    eraserRadius,
    eraserRadius,
    0,
    eraserRadius,
    "launcher-fillet-right",
    Gtk.Align.END,
    () => getEffectiveOpacity()
  )

  function appImageItems(query: string): LauncherItem[] {
    const q = query.toLowerCase()
    const items: LauncherItem[] = []

    // The directory may not exist (fresh profile) — never throw from here.
    try {
      const dir = Gio.File.new_for_path(APPLICATION_IMAGES_DIR)
      if (!dir.query_exists(null)) return items
      const enumerator = dir.enumerate_children(
        "standard::name,standard::type,access::can-execute",
        Gio.FileQueryInfoFlags.NONE,
        null
      )

      let info: Gio.FileInfo | null
      while ((info = enumerator.next_file(null)) !== null) {
        if (info.get_file_type() !== Gio.FileType.REGULAR) continue
        const name = info.get_name()
        const isAppImage = name.endsWith(".AppImage")
        // Also surface plain executable files (standalone console binaries,
        // e.g. "herdr-linux-x86_64") that carry no .AppImage suffix.
        const isExecutable = info.get_attribute_boolean("access::can-execute")
        if (!isAppImage && !isExecutable) continue

        // Display name: strip the .AppImage suffix, underscores -> spaces
        // (e.g. "Atomic.Chat_2.7.3_amd64.AppImage" -> "Atomic.Chat 2.7.3 amd64").
        const baseName = isAppImage ? name.slice(0, -".AppImage".length) : name
        const displayName = baseName.replace(/_/g, " ")
        if (!displayName.toLowerCase().includes(q) && !name.toLowerCase().includes(q)) continue

        const path = `${APPLICATION_IMAGES_DIR}/${name}`
        items.push({
          id: isAppImage ? `appimage-${name}` : `exec-${name}`,
          name: displayName,
          iconName: "application-x-executable",
          action: () => {
            win.visible = false
            // AppImages go through appimage-run (bubblewrap sandbox with the
            // required libraries; no executable bit needed). Plain executables
            // are standalone console binaries (e.g. herdr) — run them inside
            // the terminal so their TUI has a place to live; the kitty window
            // closes when the binary exits. setsid -f detaches from the
            // launcher session.
            //
            // An AppImage's stdout+stderr is appended to
            // ~/.local/state/ags-launcher/<name>.log. A detached GUI app's
            // crash output (Rust panic, glibc abort message, WebKit/GTK error)
            // would otherwise be lost: setsid -f throws the launcher's stdio
            // away with it, so a crashing app leaves no trace anywhere.
            const quote = (s: string) => `'${s.replace(/'/g, `'\\''`)}'`
            const onFail = (err: any) =>
              console.error(`[Launcher] Failed to launch ${name}:`, err)
            if (isAppImage) {
              const logDir = `${GLib.get_user_state_dir()}/ags-launcher`
              const logFile = `${logDir}/${baseName}.log`
              const sh =
                `mkdir -p ${quote(logDir)} && ` +
                `exec appimage-run ${quote(path)} >> ${quote(logFile)} 2>&1`
              execAsync(["setsid", "-f", "sh", "-c", sh]).catch(onFail)
            } else {
              execAsync(["setsid", "-f", TERMINAL, "-e", path]).catch(onFail)
            }
          }
        })
      }
      enumerator.close(null)
    } catch {
      return items
    }

    return items
  }

  function search(text: string) {
    if (text === "") {
      updateList([])
      setSelectedIndex(0)
      return
    }

    if (text.startsWith("=")) {
      // "=" starts a math expression directly: "=2+2" evaluates via qalc,
      // no command lookup involved. The result arrives asynchronously and
      // replaces the list; Enter copies it to the clipboard via wl-copy.
      const plugin = appLauncherPlugins.calc
      if (!plugin) {
        updateList([])
        setSelectedIndex(0)
        return
      }
      const queryId = ++currentQueryIdRef.value
      const cmd: CommandConfig = {
        type: "calc",
        name: "Calculator",
        icon: "accessories-calculator"
      }
      const items = plugin.execute(text.slice(1).trim(), cmd, {
        queryId,
        currentQueryIdRef,
        win,
        setList: updateList
      })
      updateList(items)
      setSelectedIndex(0)
      return
    }

    if (text.startsWith(">")) {
      const commandString = text.slice(1).trim()
      const parts = commandString.split(/\s+/)
      const commandKey = parts[0]
      const args = parts.slice(1).join(" ")

      const config = configState.peek().app_launcher
      const commands = (config.commands || {}) as Record<string, CommandConfig>

      if (commandKey === "") {
        // Just ">" - list all available custom commands
        const items = Object.entries(commands).map(([key, cmd]) => {
          return {
            id: `cmd-${key}`,
            name: `${cmd.name || key} (>${key})`,
            iconName: cmd.icon || "system-run",
            action: () => {
              searchentry.set_text(`>${key} `)
              searchentry.set_position(-1)
            }
          }
        })
        updateList(items)
        setSelectedIndex(0)
        return
      }

      const queryId = ++currentQueryIdRef.value
      const cmd = commands[commandKey]
      if (cmd) {
        const plugin = appLauncherPlugins[cmd.type]
        if (plugin) {
          const items = plugin.execute(args, cmd, {
            queryId,
            currentQueryIdRef,
            win,
            setList: updateList
          })
          updateList(items)
          setSelectedIndex(0)
        } else {
          updateList([])
          setSelectedIndex(0)
        }
      } else {
        const matchingCommands = Object.entries(commands).filter(([key]) => key.startsWith(commandKey))
        if (matchingCommands.length > 0) {
          const items = matchingCommands.map(([key, c]) => {
            return {
              id: `cmd-${key}`,
              name: `${c.name || key} (>${key})`,
              iconName: c.icon || "system-run",
              action: () => {
                searchentry.set_text(`>${key} `)
                searchentry.set_position(-1)
              }
            }
          })
          updateList(items)
          setSelectedIndex(0)
        } else {
          updateList([])
          setSelectedIndex(0)
        }
      }
    } else {
      const appResults = apps.fuzzy_query(text)
      const seen = new Set<string>()
      const uniqueItems: LauncherItem[] = []
      for (const app of appResults) {
        const key = app.entry || app.name
        if (!seen.has(key)) {
          seen.add(key)
          uniqueItems.push({
            id: key,
            name: app.name,
            iconName: app.iconName,
            action: () => {
              win.visible = false
              if (app.executable) {
                const cleanExec = app.executable.replace(/%[uUfFkicd]/g, "").trim()
                execAsync(["setsid", "-f", "sh", "-c", `exec ${cleanExec} >/dev/null 2>&1`]).catch(err => {
                  console.error(`[Launcher] Failed to launch via setsid for ${app.name}:`, err)
                  app.launch()
                })
              } else {
                app.launch()
              }
            }
          })
        }
      }
      // AppImages are not part of the xdg desktop database — scan ~/AppImages
      // directly so they show up in the same search results.
      for (const item of appImageItems(text)) {
        uniqueItems.push(item)
      }
      updateList(uniqueItems)
      setSelectedIndex(0)
    }
  }

  function launch(item?: LauncherItem) {
    if (item) {
      item.action()
    }
  }

  // close on ESC, navigate with arrows, launch with Enter, handle Alt+Number
  function onKey(
    _e: Gtk.EventControllerKey,
    keyval: number,
    _: number,
    mod: number,
  ) {
    if (keyval === Gdk.KEY_Escape) {
      win.visible = false
      return true
    }

    const currentList = list.peek()

    if (keyval === Gdk.KEY_Down) {
      if (currentList.length > 0) {
        setSelectedIndex((selectedIndex.peek() + 1) % currentList.length)
        return true
      }
    }

    if (keyval === Gdk.KEY_Up) {
      if (currentList.length > 0) {
        setSelectedIndex(
          (selectedIndex.peek() - 1 + currentList.length) % currentList.length,
        )
        return true
      }
    }

    if (keyval === Gdk.KEY_Return) {
      if (currentList.length > 0) {
        launch(currentList[selectedIndex.peek()])
        return true
      }
    }

    if (mod === Gdk.ModifierType.ALT_MASK) {
      const page = Math.floor(selectedIndex.peek() / 8)
      for (const i of [1, 2, 3, 4, 5, 6, 7, 8] as const) {
        if (keyval === Gdk[`KEY_${i}`]) {
          const targetIndex = page * 8 + (i - 1)
          if (targetIndex < currentList.length) {
            launch(currentList[targetIndex])
            return true
          }
        }
      }
    }
  }

  // close on clickaway
  function onClick(_e: Gtk.GestureClick, _: number, x: number, y: number) {
    const [, rect] = contentbox.compute_bounds(win)
    const position = new Graphene.Point({ x, y })

    if (!rect.contains_point(position)) {
      win.visible = false
      return true
    }
  }

  return (
    <window
      $={(ref) => {
        win = ref;
        (ref as any).openWithText = (text: string) => {
          ref.visible = true;
          searchentry.set_text(text);
          searchentry.set_position(-1);
          searchentry.grab_focus();
        };
      }}
      name="launcher"
      class="launcher-window"
      namespace="launcher"
      anchor={BOTTOM}
      exclusivity={Astal.Exclusivity.IGNORE}
      keymode={Astal.Keymode.EXCLUSIVE}
      heightRequest={createComputed(() => {
        const cfg = configState().app_launcher
        const iconSize = computeIconSize(cfg["launcher.font"], cfg["launcher.icon_size_multiplier"])
        const gapsOut = computeGaps(cfg.gaps_proportion)
        return 8 * (iconSize + 16) + 100 + gapsOut.bottom
      })}
      onNotifyVisible={({ visible }) => {
        if (visible) {
          searchentry.grab_focus()
          setSelectedIndex(0)
        } else {
          if (animationTimeoutRef.value !== null) {
            GLib.source_remove(animationTimeoutRef.value)
            animationTimeoutRef.value = null
          }
          setList([])
          searchentry.set_text("")
        }
      }}
    >
      <Gtk.EventControllerKey onKeyPressed={onKey} />
      <Gtk.GestureClick onPressed={onClick} />
      <box
        orientation={Gtk.Orientation.HORIZONTAL}
        marginBottom={gaps.bottom}
        valign={Gtk.Align.END}
        class="launcher-window-box"
        css={createComputed(() => `.launcher-window-box { font: ${launcherFont}; }`)}
      >
        {leftFillet}
        <box
          $={(ref) => (contentbox = ref)}
          name="launcher-content"
          orientation={Gtk.Orientation.VERTICAL}
          heightRequest={createComputed(() => {
            const cfg = configState().app_launcher
            const strategy = strategies[cfg.height_mode] || FullHeightStrategy
            return strategy.getContentHeight(cfg)
          })}
          css={createComputed(() => `box#launcher-content {
  background: alpha(@window_bg_color, ${getEffectiveOpacity()});
  border-top-left-radius: ${hyprRounding}px;
  border-top-right-radius: ${hyprRounding}px;
  border-bottom-left-radius: 0px;
  border-bottom-right-radius: 0px;
}`)}
        >
          <SearchBar
            className="launcher-search-bar"
            onRef={(ref) => (searchentry = ref)}
            onTextChanged={(text) => search(text)}
            onActivate={() => {
              const currentList = list.peek()
              if (currentList.length > 0) {
                launch(currentList[selectedIndex.peek()])
              }
            }}
            placeholderText="Start typing to search"
          />
          <Gtk.Separator visible={list((l) => l.length > 0)} />
          <box orientation={Gtk.Orientation.VERTICAL} spacing={4}>
            {Array.from({ length: 8 }).map((_, i) => {
              const item = createComputed(() => displayedList()[i] || null)
              const isActive = createComputed(() => localSelectedIndex() === i ? "suggested" : "")
              const hasItem = createComputed(() => item() !== null)

              let lastVisibleName = ""
              let lastVisibleIcon = ""

              const name = createComputed(() => {
                const currentItem = item()
                if (currentItem) {
                  lastVisibleName = currentItem.name
                }
                return lastVisibleName
              })

              const icon = createComputed(() => {
                const currentItem = item()
                if (currentItem) {
                  lastVisibleIcon = currentItem.iconName
                }
                return lastVisibleIcon
              })

              return (
                <Gtk.Revealer
                  revealChild={hasItem}
                  transitionType={Gtk.RevealerTransitionType.SLIDE_DOWN}
                  transitionDuration={transitionDuration}
                >
                  <button
                    onClicked={() => {
                      const currentItem = item()
                      if (currentItem) launch(currentItem)
                    }}
                    class={isActive}
                  >
                    <box spacing={24}>
                      <image iconName={icon} pixelSize={launcherIconSize} />
                      <label label={name} maxWidthChars={60} />
                    </box>
                  </button>
                </Gtk.Revealer>
              )
            })}
            <label
              class="launcher-page-indicator"
              visible={showPageIndicator}
              label={createComputed(() => `Page ${currentPage()} of ${totalPages()}`)}
              halign={Gtk.Align.CENTER}
            />
          </box>
        </box>
        {rightFillet}
      </box>
    </window>
  )
}