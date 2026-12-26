import { createState, createComputed, createEffect } from "ags"
import { Astal, Gtk } from "ags/gtk4"
import { subprocess } from "ags/process"
import GLib from "gi://GLib"
import Gio from "gi://Gio"
import AstalNotifd from "gi://AstalNotifd"
import Pango from "gi://Pango"
import style from "./style.scss"
import AttachedPanel, { PanelAnchor } from "../../attachedPanel"
import {
  gaps,
  eraserRadius,
  hyprRounding,
  createCornerWidget,
  getEffectiveOpacity,
  configState,
  applyStyle
} from "../../settingsParser"

// ---------------------------------------------------------------------------
// Notification sound
// ---------------------------------------------------------------------------

/**
 * Default notification sounds, checked in order when no custom
 * `notifications.sound_file` is configured (freedesktop sound theme).
 */
const DEFAULT_SOUND_PATHS = [
  "/run/current-system/sw/share/sounds/freedesktop/stereo/message.oga",
  "/usr/share/sounds/freedesktop/stereo/message.oga",
  `${GLib.get_home_dir()}/.local/share/sounds/freedesktop/stereo/message.oga`,
]

/** Audio players tried in order to play the notification sound file. */
const SOUND_PLAYERS = ["pw-play", "paplay"]

function resolveSoundFile(): string {
  const { sound_file } = configState.peek().notifications

  if (sound_file) {
    if (Gio.File.new_for_path(sound_file).query_exists(null)) {
      return sound_file
    }
    console.warn(`[Notifications] sound_file not found, falling back to default: ${sound_file}`)
  }

  return DEFAULT_SOUND_PATHS.find(p => Gio.File.new_for_path(p).query_exists(null)) ?? ""
}

function playNotificationSound() {
  try {
    const notifications = configState.peek().notifications
    if (!notifications.sound_enabled) return

    const soundFile = resolveSoundFile()
    if (!soundFile) return

    const player = SOUND_PLAYERS.find(p => GLib.find_program_in_path(p) !== null)
    if (!player) {
      console.warn("[Notifications] No audio player found (tried: " + SOUND_PLAYERS.join(", ") + ")")
      return
    }

    // `--volume` (0.0-1.0) is only supported by pw-play; paplay ignores it.
    const args = player === "pw-play"
      ? [player, "--volume", String(notifications.sound_volume), soundFile]
      : [player, soundFile]

    subprocess(args, () => {}, () => {})
  } catch (e) {
    console.error("[Notifications] Failed to play notification sound:", e)
  }
}

// ---------------------------------------------------------------------------
// Fillet helpers
// ---------------------------------------------------------------------------

/**
 * Creates a concave corner widget with the `notification-fillet` CSS class.
 * halign is applied after construction because createCornerWidget only accepts valign.
 */
function createNotificationFillet(
  cx: number,
  cy: number,
  valign?: Gtk.Align,
  halign?: Gtk.Align
) {
  const da = createCornerWidget(
    eraserRadius,
    eraserRadius,
    cx,
    cy,
    eraserRadius,
    "notification-fillet",
    valign,
    // Bind the fillet's cairo alpha to the effective surface opacity so the fillet
    // and the card/container share the exact same color+alpha (single-level
    // transparency — no opaque-fillet-vs-translucent-card seam at the corner).
    () => getEffectiveOpacity()
  )
  if (halign !== undefined) {
    da.halign = halign
  }
  return da
}

// ---------------------------------------------------------------------------
// Fillet helpers (depend only on corner, not reactive state)
// ---------------------------------------------------------------------------

/**
 * Wraps `contentWidget` with the appropriate concave corner fillets so that
 * the notification card visually "snaps into" the screen corner.
 */
function wrapWithFillets(
  contentWidget: any,
  corner: string,
  isCorner: boolean
): any {
  if (isCorner) {
    switch (corner) {
      case "top-left": {
        const topRightFillet = createNotificationFillet(eraserRadius, eraserRadius, Gtk.Align.START, Gtk.Align.END)
        const bottomLeftFillet = createNotificationFillet(eraserRadius, eraserRadius, Gtk.Align.START, Gtk.Align.START)
        return (
          <box orientation={Gtk.Orientation.VERTICAL}>
            <box orientation={Gtk.Orientation.HORIZONTAL}>
              {contentWidget}
              {topRightFillet}
            </box>
            <box orientation={Gtk.Orientation.HORIZONTAL} halign={Gtk.Align.START}>
              {bottomLeftFillet}
            </box>
          </box>
        )
      }
      case "top-right": {
        const topLeftFillet = createNotificationFillet(0, eraserRadius, Gtk.Align.START, Gtk.Align.START)
        const bottomRightFillet = createNotificationFillet(0, eraserRadius, Gtk.Align.START, Gtk.Align.END)
        return (
          <box orientation={Gtk.Orientation.VERTICAL}>
            <box orientation={Gtk.Orientation.HORIZONTAL}>
              {topLeftFillet}
              {contentWidget}
            </box>
            <box orientation={Gtk.Orientation.HORIZONTAL} halign={Gtk.Align.END}>
              {bottomRightFillet}
            </box>
          </box>
        )
      }
      case "bottom-left": {
        const topLeftFillet = createNotificationFillet(eraserRadius, 0, Gtk.Align.END, Gtk.Align.START)
        const bottomRightFillet = createNotificationFillet(0, 0, Gtk.Align.END, Gtk.Align.END)
        return (
          <box orientation={Gtk.Orientation.VERTICAL}>
            <box orientation={Gtk.Orientation.HORIZONTAL} halign={Gtk.Align.START}>
              {topLeftFillet}
            </box>
            <box orientation={Gtk.Orientation.HORIZONTAL}>
              {contentWidget}
              {bottomRightFillet}
            </box>
          </box>
        )
      }
      case "bottom-right": {
        const topRightFillet = createNotificationFillet(0, 0, Gtk.Align.END, Gtk.Align.END)
        const bottomLeftFillet = createNotificationFillet(eraserRadius, 0, Gtk.Align.END, Gtk.Align.START)
        return (
          <box orientation={Gtk.Orientation.VERTICAL}>
            <box orientation={Gtk.Orientation.HORIZONTAL} halign={Gtk.Align.END}>
              {topRightFillet}
            </box>
            <box orientation={Gtk.Orientation.HORIZONTAL}>
              {bottomLeftFillet}
              {contentWidget}
            </box>
          </box>
        )
      }
    }
  }

  // Side-only (subsequent cards in single mode)
  const isLeftBorder = corner === "top-left" || corner === "bottom-left"
  if (isLeftBorder) {
    const topLeftFillet = createNotificationFillet(eraserRadius, 0, Gtk.Align.END, Gtk.Align.START)
    const bottomLeftFillet = createNotificationFillet(eraserRadius, eraserRadius, Gtk.Align.START, Gtk.Align.START)
    return (
      <box orientation={Gtk.Orientation.VERTICAL}>
        <box orientation={Gtk.Orientation.HORIZONTAL} halign={Gtk.Align.START}>
          {topLeftFillet}
        </box>
        {contentWidget}
        <box orientation={Gtk.Orientation.HORIZONTAL} halign={Gtk.Align.START}>
          {bottomLeftFillet}
        </box>
      </box>
    )
  } else {
    const topRightFillet = createNotificationFillet(0, 0, Gtk.Align.END, Gtk.Align.END)
    const bottomRightFillet = createNotificationFillet(0, eraserRadius, Gtk.Align.START, Gtk.Align.END)
    return (
      <box orientation={Gtk.Orientation.VERTICAL}>
        <box orientation={Gtk.Orientation.HORIZONTAL} halign={Gtk.Align.END}>
          {topRightFillet}
        </box>
        {contentWidget}
        <box orientation={Gtk.Orientation.HORIZONTAL} halign={Gtk.Align.END}>
          {bottomRightFillet}
        </box>
      </box>
    )
  }

  // Fallback (should never reach here, but keeps TS happy)
  return contentWidget
}

// ---------------------------------------------------------------------------
// NotificationCard
// ---------------------------------------------------------------------------

interface NotificationCardProps {
  notification: AstalNotifd.Notification
  corner: string
  isCorner: boolean
  isNew?: boolean
  onExpandedChange: (expanded: boolean) => void
}

function getNotificationIcon(notification: AstalNotifd.Notification, expanded: () => boolean): any {
  const isIconPath = (icon: string | null) =>
    icon && (icon.startsWith("/") || icon.startsWith("file://"))

  const iconFile = notification.image || (isIconPath(notification.app_icon) ? notification.app_icon : null)
  const valignBind = createComputed(() => expanded() ? Gtk.Align.START : Gtk.Align.CENTER)

  const getInnerImage = () => {
    if (iconFile) {
      return (
        <image
          file={iconFile}
          widthRequest={44}
          heightRequest={44}
          halign={Gtk.Align.CENTER}
          valign={Gtk.Align.CENTER}
          class="app-icon"
        />
      )
    }

    const appIcon = notification.app_icon
    if (appIcon && appIcon !== "dialog-information" && appIcon !== "dialog-information-symbolic" && appIcon.trim() !== "") {
      return (
        <image
          iconName={appIcon}
          pixelSize={44}
          halign={Gtk.Align.CENTER}
          valign={Gtk.Align.CENTER}
          class="app-icon"
        />
      )
    }

    // Fallback to custom SVG icon loaded via Gio.FileIcon
    try {
      let fallbackPath = `${GLib.get_home_dir()}/.config/ags/assets/info-icon-svgrepo-com-symbolic.svg`
      let file = Gio.File.new_for_path(fallbackPath)
      if (!file.query_exists(null)) {
        fallbackPath = `/nixos-config/user-shared/accrrsd/app/ags/src/assets/info-icon-svgrepo-com-symbolic.svg`
        file = Gio.File.new_for_path(fallbackPath)
      }

      if (file.query_exists(null)) {
        const gicon = Gio.FileIcon.new(file)
        return (
          <image
            gicon={gicon}
            pixelSize={44}
            halign={Gtk.Align.CENTER}
            valign={Gtk.Align.CENTER}
            class="app-icon"
          />
        )
      }
    } catch (e) {
      console.error("[Notifications] Failed to load custom fallback icon:", e)
    }

    return (
      <image
        iconName="dialog-information-symbolic"
        pixelSize={44}
        halign={Gtk.Align.CENTER}
        valign={Gtk.Align.CENTER}
        class="app-icon"
      />
    )
  }

  return (
    <box
      widthRequest={48}
      heightRequest={48}
      valign={valignBind}
      halign={Gtk.Align.CENTER}
      class="app-icon-container"
    >
      {getInnerImage()}
    </box>
  ) as any
}

function NotificationCard({ notification, corner, isCorner, onExpandedChange }: NotificationCardProps) {
  // `collapsed` is the user-pinned state (toggled by click, defaults to the
  // config value); `hovered` is a transient state — hovering expands the card
  // without changing the pinned state. The card shows expanded content while
  // either one keeps it open.
  const [collapsed, setCollapsed] = createState(configState.peek().notifications.collapsed_by_default ?? true)
  const [hovered, setHovered] = createState(false)
  const expandOnHover = configState.peek().notifications.expand_on_hover ?? true
  const expanded = createComputed(() => !collapsed() || (expandOnHover && hovered()))
  const collapsedVisible = createComputed(() => !expanded())

  // Notify parent of expanded state so the per-notification auto-dismiss
  // timer (owned by Notifications, keyed by notif.id) pauses while expanded
  // and resumes when collapsed. Owning the timer outside the card prevents
  // orphaned GLib timers when listBox rebuilds on list updates.
  createEffect(() => {
    onExpandedChange(expanded())
  })

  const summaryText = createComputed(() => {
    const raw = notification.summary || ""
    if (!expanded()) {
      const maxLen = configState().notifications.summary_max_length ?? 50
      if (raw.length > maxLen) {
        return raw.slice(0, maxLen).trim() + "..."
      }
    }
    return raw
  })

  const urgencyClass = (() => {
    switch (notification.urgency) {
      case AstalNotifd.Urgency.LOW: return "urgency-low"
      case AstalNotifd.Urgency.CRITICAL: return "urgency-critical"
      default: return "urgency-normal"
    }
  })()

  return (
    <box
      $={(self) => {
        // Click toggles the pinned (expanded/collapsed) state
        const click = new Gtk.GestureClick()
        click.connect("pressed", () => setCollapsed(!collapsed()))
        self.add_controller(click)

        // Hovering expands the card and pauses the auto-dismiss timer;
        // leaving the card restores the pinned state and resumes the timer.
        // enter/leave are event-driven (no continuous motion tracking).
        const motion = new Gtk.EventControllerMotion()
        motion.connect("enter", () => setHovered(true))
        motion.connect("leave", () => setHovered(false))
        self.add_controller(motion)
      }}
      class={createComputed(() => `notification-card ${urgencyClass} ${expanded() ? "expanded" : "collapsed"}`)}
      // Full-selector rule (contains braces) so gnim uses it verbatim instead of
      // wrapping it in `* { ... }` — a `*` rule here would cascade the background
      // and any opacity to every descendant, compounding the transparency.
      // Single mode: the card is its own surface, so transparency is baked into
      // the background (never CSS `opacity`). Monolithic mode: the AttachedPanel
      // surface already provides the transparency, so the card stays opaque and
      // takes its background from the scss `.notifications-monolithic-container
      // .notification-card` override — transparency applied exactly once.
      css={createComputed(() => {
        const op = getEffectiveOpacity()
        const isMonolithic = (configState().notifications.mode || "single") === "monolithic"
        const bg = isMonolithic ? "" : `background: alpha(@window_bg_color, ${op});`
        let radii = `border-radius: ${hyprRounding}px;`
        if (!isMonolithic && isCorner) {
          switch (corner) {
            case "top-left":
              radii = `border-top-left-radius: ${eraserRadius}px; border-bottom-right-radius: ${hyprRounding}px; border-top-right-radius: 0px; border-bottom-left-radius: 0px;`
              break
            case "top-right":
              radii = `border-top-right-radius: ${eraserRadius}px; border-bottom-left-radius: ${hyprRounding}px; border-top-left-radius: 0px; border-bottom-right-radius: 0px;`
              break
            case "bottom-left":
              radii = `border-bottom-left-radius: ${eraserRadius}px; border-top-right-radius: ${hyprRounding}px; border-bottom-right-radius: 0px; border-top-left-radius: 0px;`
              break
            case "bottom-right":
              radii = `border-bottom-right-radius: ${eraserRadius}px; border-top-left-radius: ${hyprRounding}px; border-bottom-left-radius: 0px; border-top-right-radius: 0px;`
              break
          }
        }
        return `.notification-card {
  ${radii}
  ${bg}
}`
      })}
      widthRequest={360}
    >
      <box orientation={Gtk.Orientation.HORIZONTAL} spacing={12} valign={Gtk.Align.START} hexpand>
        {/* Icon / avatar */}
        {getNotificationIcon(notification, expanded)}

        {/* Content */}
        <box orientation={Gtk.Orientation.VERTICAL} hexpand valign={Gtk.Align.CENTER}>
          <label
            label={notification.app_name || "Notification"}
            class="app-name"
            halign={Gtk.Align.START}
            visible={expanded}
          />

          {/* Summary collapsed (single line, ellipsized) */}
          <label
            label={summaryText}
            class="summary-text"
            halign={Gtk.Align.START}
            hexpand
            xalign={0}
            ellipsize={Pango.EllipsizeMode.END}
            visible={collapsedVisible}
          />

          {/* Summary expanded (multi-line, wrapped by word) */}
          <label
            label={notification.summary}
            class="summary-text"
            halign={Gtk.Align.START}
            hexpand
            xalign={0}
            wrap
            wrapMode={Pango.WrapMode.WORD}
            maxWidthChars={32}
            visible={expanded}
          />

          {/* Body expanded (multi-line, wrapped by word) */}
          <label
            label={notification.body}
            class="body-text"
            halign={Gtk.Align.START}
            hexpand
            xalign={0}
            wrap
            wrapMode={Pango.WrapMode.WORD}
            maxWidthChars={32}
            visible={createComputed(() => expanded() && !!notification.body)}
          />

          {notification.actions && notification.actions.length > 0 && (
            <box
              orientation={Gtk.Orientation.HORIZONTAL}
              class="actions-box"
              spacing={8}
              visible={expanded}
            >
              {notification.actions.map(action => (
                <button onClicked={() => notification.invoke(action.id)}>
                  <label label={action.label} />
                </button>
              ))}
            </box>
          )}
        </box>

        {/* Right controls (arrow and close button) */}
        <box
          orientation={Gtk.Orientation.HORIZONTAL}
          spacing={6}
          valign={createComputed(() => expanded() ? Gtk.Align.START : Gtk.Align.CENTER)}
          class="control-box"
        >
          <image
            iconName={createComputed(() => expanded() ? "pan-up-symbolic" : "pan-down-symbolic")}
            class="expand-arrow"
          />
          <button
            onClicked={() => notification.dismiss()}
            class="close-button"
          >
            <image iconName="window-close-symbolic" />
          </button>
        </box>
      </box>
    </box>
  )
}

// ---------------------------------------------------------------------------
// NotificationItem — one item in the list (Revealer + fillets + card)
// ---------------------------------------------------------------------------

interface NotificationItemProps {
  notif: AstalNotifd.Notification
  revealed: boolean
  corner: string
  isCorner: boolean
  transitionType: Gtk.RevealerTransitionType
  halign: Gtk.Align
  isNew?: boolean
  onExpandedChange: (expanded: boolean) => void
}

function NotificationItem({ notif, revealed, corner, isCorner, transitionType, halign, isNew, onExpandedChange }: NotificationItemProps) {
  const card = (
    <NotificationCard
      notification={notif}
      corner={corner}
      isCorner={isCorner}
      isNew={isNew}
      onExpandedChange={onExpandedChange}
    />
  )
  return (
    <Gtk.Revealer
      revealChild={revealed}
      transitionType={transitionType}
      transitionDuration={250}
      halign={halign}
    >
      {wrapWithFillets(card, corner, isCorner)}
    </Gtk.Revealer>
  )
}

// ---------------------------------------------------------------------------
// Main Notifications widget
// ---------------------------------------------------------------------------

export default function Notifications() {
  applyStyle(style)

  const notifd = AstalNotifd.get_default()

  const corner = createComputed(() => configState().notifications.corner || "top-right")
  const mode = createComputed(() => configState().notifications.mode || "single")

  // Seed with already-active notifications
  const initialNotifs = notifd.get_notifications().map(n => ({ notif: n, revealed: true, isNew: false }))
  const [list, setList] = createState(initialNotifs)
  const hasRevealed = createComputed(() => list().some(item => item.revealed))

  // Per-notification auto-dismiss timers keyed by notif.id so rebuilding
  // listBox (e.g. revealed false -> true, or another notification arriving)
  // cannot leak orphaned GLib timers that dismiss an expanded card.
  const timers = new Map<number, number>()
  const expandedIds = new Set<number>()

  const getDismissPolicy = () => configState.peek().notifications.dismiss_policy ?? "all"

  const stopTimer = (id: number) => {
    const timerId = timers.get(id)
    if (timerId !== undefined) {
      GLib.source_remove(timerId)
      timers.delete(id)
    }
  }

  const stopAllTimers = () => {
    for (const timerId of timers.values()) {
      GLib.source_remove(timerId)
    }
    timers.clear()
  }

  const startTimer = (notification: AstalNotifd.Notification) => {
    const id = notification.id
    const policy = getDismissPolicy()
    if (policy === "one" && expandedIds.has(id)) return
    if (policy === "all" && expandedIds.size > 0) return
    const configTimeout = configState.peek().notifications.timeout ?? 10000
    if (configTimeout > 0 && notification.urgency !== AstalNotifd.Urgency.CRITICAL) {
      if (!timers.has(id)) {
        const timerId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, configTimeout, () => {
          timers.delete(id)
          notification.dismiss()
          return GLib.SOURCE_REMOVE
        })
        timers.set(id, timerId)
      }
    }
  }

  const restartPausedTimers = () => {
    for (const item of list.peek()) {
      if (item.isNew && !expandedIds.has(item.notif.id)) {
        startTimer(item.notif)
      }
    }
  }

  const handleExpandedChange = (notif: AstalNotifd.Notification, isNew: boolean | undefined, isExpanded: boolean) => {
    const policy = getDismissPolicy()
    if (isExpanded) {
      expandedIds.add(notif.id)
      if (policy === "all") {
        stopAllTimers()
      } else if (policy === "one") {
        stopTimer(notif.id)
      }
    } else {
      expandedIds.delete(notif.id)
      if (policy === "all") {
        if (expandedIds.size === 0) {
          restartPausedTimers()
        }
      } else if (isNew) {
        startTimer(notif)
      }
    }
  }

  // -------------------------------------------------------------------------
  // Incoming notification
  // -------------------------------------------------------------------------
  notifd.connect("notified", (_, id) => {
    const n = notifd.get_notification(id)
    if (!n) return

    const current = list.peek()
    const existingIndex = current.findIndex(item => item.notif.id === id)

    if (existingIndex !== -1) {
      // Update existing entry in-place (no sound for updates of known notifications)
      const updated = [...current]
      updated[existingIndex] = { notif: n, revealed: true, isNew: true }
      setList(updated)
    } else {
      playNotificationSound()

      // Insert with revealed=false, then flip to true on the next idle tick
      const isTop = corner.peek() === "top-left" || corner.peek() === "top-right"
      const next = isTop
        ? [{ notif: n, revealed: false, isNew: true }, ...current]
        : [...current, { notif: n, revealed: false, isNew: true }]
      setList(next)

      GLib.idle_add(GLib.PRIORITY_DEFAULT, () => {
        setList(list.peek().map(item =>
          item.notif.id === id ? { ...item, revealed: true, isNew: true } : item
        ))
        return GLib.SOURCE_REMOVE
      })
    }

    // Start (or keep, via the !timers.has(id) guard) the auto-dismiss timer
    // for this notification. Without this, notifications that are never
    // expanded would never get a timer and would never auto-dismiss.
    startTimer(n)
  })

  // -------------------------------------------------------------------------
  // Dismissed / resolved notification — remove immediately (single step)
  // -------------------------------------------------------------------------
  // The item is dropped from the list in the same pass that removes its
  // content, so the window (and with it the card background and fillets) is
  // unmapped together with the content — the same single-step hide the
  // VolumeOsd uses. A separate "collapse the revealer, then remove after the
  // transition" pass made the background outlive the content: the list
  // rebuild below recreates the revealer already collapsed (no exit
  // animation plays), while the shared monolithic background/fillets stayed
  // rendered until the delayed cleanup ran.
  notifd.connect("resolved", (_, id) => {
    stopTimer(id)
    const wasExpanded = expandedIds.delete(id)
    GLib.idle_add(GLib.PRIORITY_DEFAULT, () => {
      setList(list.peek().filter(item => item.notif.id !== id))
      if (wasExpanded && getDismissPolicy() === "all" && expandedIds.size === 0) {
        restartPausedTimers()
      }
      return GLib.SOURCE_REMOVE
    })
  })

  // -------------------------------------------------------------------------
  // Computed layout properties
  // -------------------------------------------------------------------------
  const alignProps = createComputed(() => {
    const c = corner()
    switch (c) {
      case "top-left":
        return { valign: Gtk.Align.START, halign: Gtk.Align.START, marginTop: gaps.top, marginBottom: 0, marginStart: gaps.left, marginEnd: 0 }
      case "top-right":
        return { valign: Gtk.Align.START, halign: Gtk.Align.END, marginTop: gaps.top, marginBottom: 0, marginStart: 0, marginEnd: gaps.right }
      case "bottom-left":
        return { valign: Gtk.Align.END, halign: Gtk.Align.START, marginTop: 0, marginBottom: gaps.bottom, marginStart: gaps.left, marginEnd: 0 }
      case "bottom-right":
        return { valign: Gtk.Align.END, halign: Gtk.Align.END, marginTop: 0, marginBottom: gaps.bottom, marginStart: 0, marginEnd: gaps.right }
      default:
        return { valign: Gtk.Align.START, halign: Gtk.Align.END, marginTop: gaps.top, marginBottom: 0, marginStart: 0, marginEnd: gaps.right }
    }
  })

  const windowAnchor = createComputed(() => {
    const { TOP, BOTTOM, LEFT, RIGHT } = Astal.WindowAnchor
    switch (corner()) {
      case "top-left": return TOP | LEFT
      case "top-right": return TOP | RIGHT
      case "bottom-left": return BOTTOM | LEFT
      case "bottom-right": return BOTTOM | RIGHT
      default: return TOP | RIGHT
    }
  })

  const transitionType = createComputed(() => {
    const c = corner()
    return c === "top-left" || c === "bottom-left"
      ? Gtk.RevealerTransitionType.SLIDE_RIGHT
      : Gtk.RevealerTransitionType.SLIDE_LEFT
  })

  // -------------------------------------------------------------------------
  // Reactive content: built dynamically inside createEffect and appended to listBox
  // This executes inside Gnim's active effect tracking context, allowing proper
  // signal cleanup and preventing the "out of tracking context" warning.
  // -------------------------------------------------------------------------
  const listBox = <box orientation={Gtk.Orientation.VERTICAL} spacing={8} /> as any

  createEffect(() => {
    const currentList = list()
    const activeCorner = corner()
    const activeMode = mode()
    const tt = transitionType()
    const hal = alignProps().halign

    // Clear existing children
    let child = listBox.get_first_child()
    while (child) {
      const next = child.get_next_sibling()
      listBox.remove(child)
      child = next
    }

    if (currentList.length === 0) {
      return
    }

    if (activeMode === "monolithic") {
      // The universal attached-panel container replaces the old monolithic
      // containerBox + wrapWithFillets: it bakes the surface transparency into
      // the background (single-level, no compounded opacity) and draws the
      // corner fillets with the same color+alpha. The window-level box already
      // provides alignment and edge margins, so no halign/valign/margins here.
      const panel = (
        <AttachedPanel
          anchor={activeCorner as PanelAnchor}
          className="notifications-monolithic-container"
          spacing={createComputed(() => configState().notifications.monolithic_spacing ?? 6)}
          widthRequest={360}
        >
          {currentList.map(({ notif, revealed, isNew }) => (
            <Gtk.Revealer
              revealChild={revealed}
              transitionType={Gtk.RevealerTransitionType.SLIDE_DOWN}
              transitionDuration={250}
            >
              <NotificationCard
                notification={notif}
                corner={activeCorner}
                isCorner={false}
                isNew={isNew}
                onExpandedChange={(isExpanded) => handleExpandedChange(notif, isNew, isExpanded)}
              />
            </Gtk.Revealer>
          ))}
        </AttachedPanel>
      )
      listBox.append(panel)
    } else {
      const isTop = activeCorner === "top-left" || activeCorner === "top-right"
      const singleBox = (
        <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
          {currentList.map(({ notif, revealed, isNew }, idx) => {
            const isCorner = isTop ? idx === 0 : idx === currentList.length - 1
            return (
              <NotificationItem
                notif={notif}
                revealed={revealed}
                corner={activeCorner}
                isCorner={isCorner}
                transitionType={tt}
                halign={hal}
                isNew={isNew}
                onExpandedChange={(isExpanded) => handleExpandedChange(notif, isNew, isExpanded)}
              />
            )
          })}
        </box>
      )
      listBox.append(singleBox)
    }
  })

  // -------------------------------------------------------------------------
  // Window
  // -------------------------------------------------------------------------
  return (
    <window
      visible={createComputed(() => list().length > 0)}
      name="notifications"
      class={createComputed(() => `notifications-window ${hasRevealed() ? "has-items" : "empty"}`)}
      namespace="notifications"
      anchor={windowAnchor}
      exclusivity={Astal.Exclusivity.IGNORE}
      layer={Astal.Layer.OVERLAY}
    >
      <box
        orientation={Gtk.Orientation.VERTICAL}
        valign={createComputed(() => alignProps().valign)}
        halign={createComputed(() => alignProps().halign)}
        marginTop={createComputed(() => alignProps().marginTop)}
        marginBottom={createComputed(() => alignProps().marginBottom)}
        marginStart={createComputed(() => alignProps().marginStart)}
        marginEnd={createComputed(() => alignProps().marginEnd)}
      >
        {listBox}
      </box>
    </window>
  )
}
