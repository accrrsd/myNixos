import { createComputed } from "ags"
import { Astal, Gtk } from "ags/gtk4"
import {
  eraserRadius,
  hyprRounding,
  createCornerWidget,
  getEffectiveOpacity,
  applyStyle,
} from "./settingsParser"

/**
 * The nine attachment states a panel can take.
 *
 * - 4 corners (two adjacent screen edges): the panel "grows out of" the screen
 *   corner. The corner touching the screen corner and the diagonally opposite
 *   corner are rounded; the two corners adjacent to the screen corner are square
 *   and blended into the screen edges with concave fillets (same geometry as
 *   the Notifications corner cards).
 * - 4 edges (one screen edge): the panel sits flush against one edge. The
 *   corners on the anchored edge are square, the free corners are rounded, and
 *   there are no fillets. The surface expands along the anchored edge.
 * - none: unattached / floating. All corners rounded, no fillets, no expansion.
 */
export type PanelAnchor =
  | "top-left" | "top-right" | "bottom-left" | "bottom-right"
  | "top" | "bottom" | "left" | "right"
  | "none"

/** Map a {@link PanelAnchor} to the matching Astal (layer-shell) window anchor. */
export function windowAnchorForPanel(anchor: PanelAnchor): Astal.WindowAnchor {
  const { TOP, BOTTOM, LEFT, RIGHT, NONE } = Astal.WindowAnchor
  switch (anchor) {
    case "top-left": return TOP | LEFT
    case "top-right": return TOP | RIGHT
    case "bottom-left": return BOTTOM | LEFT
    case "bottom-right": return BOTTOM | RIGHT
    case "top": return TOP
    case "bottom": return BOTTOM
    case "left": return LEFT
    case "right": return RIGHT
    default: return NONE
  }
}

// Base fillet style, applied exactly once. Colors (@window_bg_color etc.) come
// from the global matugen CSS provider registered by startMatugenCssWatcher()
// and refresh live on wallpaper change. A fillet is a cairo-drawn concave patch:
// its hue comes from this `color` and its transparency from the alpha handed to
// createCornerWidget(). That makes the fillet render with the exact same color +
// alpha as the surface's baked-alpha background — single-level transparency with
// no compounded-opacity ("Γ") seam at the corner.
let filletStyleApplied = false
function ensureFilletStyle() {
  if (filletStyleApplied) return
  filletStyleApplied = true
  applyStyle(`
.attached-panel-fillet {
  color: @window_bg_color;
  background: transparent;
}
`)
}

/** Per-state corner radii (CSS) for the panel surface.
 * In corner states, `screenCornerR` (defaults to `eraserRadius`) is used for
 * the corner touching the screen border so it aligns flush with ScreenBorder's
 * cleared arc without overlapping its filled corner region.
 */
function surfaceRadii(anchor: PanelAnchor, R: number, screenCornerR: number = R): string {
  switch (anchor) {
    case "top-left":
      return `border-top-left-radius: ${screenCornerR}px; border-bottom-right-radius: ${R}px; border-top-right-radius: 0px; border-bottom-left-radius: 0px;`
    case "top-right":
      return `border-top-right-radius: ${screenCornerR}px; border-bottom-left-radius: ${R}px; border-top-left-radius: 0px; border-bottom-right-radius: 0px;`
    case "bottom-left":
      return `border-bottom-left-radius: ${screenCornerR}px; border-top-right-radius: ${R}px; border-bottom-right-radius: 0px; border-top-left-radius: 0px;`
    case "bottom-right":
      return `border-bottom-right-radius: ${screenCornerR}px; border-top-left-radius: ${R}px; border-bottom-left-radius: 0px; border-top-right-radius: 0px;`
    case "top":
      return `border-top-left-radius: 0px; border-top-right-radius: 0px; border-bottom-left-radius: ${R}px; border-bottom-right-radius: ${R}px;`
    case "bottom":
      return `border-top-left-radius: ${R}px; border-top-right-radius: ${R}px; border-bottom-left-radius: 0px; border-bottom-right-radius: 0px;`
    case "left":
      return `border-top-left-radius: 0px; border-bottom-left-radius: 0px; border-top-right-radius: ${R}px; border-bottom-right-radius: ${R}px;`
    case "right":
      return `border-top-left-radius: ${R}px; border-bottom-left-radius: ${R}px; border-top-right-radius: 0px; border-bottom-right-radius: 0px;`
    default:
      return `border-radius: ${R}px;`
  }
}

export interface AttachedPanelOptions {
  /** Attachment state: drives window anchor, corner radii, fillets, expansion. */
  anchor: PanelAnchor
  /** Extra CSS class on the surface (e.g. for scss padding / min-width / color). */
  className?: string
  /** Spacing between surface children. */
  spacing?: number | (() => number)
  /** Surface transparency (0..1). Defaults to `appearance.opacity`. */
  opacity?: number | (() => number)
  /** Corner radius for rounded corners. Defaults to `hyprRounding`. */
  radius?: number
  /** Concave fillet size (corner states only). Defaults to `eraserRadius`. */
  filletRadius?: number
  /** Draw a 1px border tinted with @outline_variant at the surface opacity. */
  bordered?: boolean
  widthRequest?: number | (() => number)
  heightRequest?: number | (() => number)
  /** Outer margins (gap between the panel and the screen edges). */
  margins?: { top?: number; bottom?: number; left?: number; right?: number }
  halign?: Gtk.Align
  valign?: Gtk.Align
  children?: any
}

/**
 * A universal "attached panel" container.
 *
 * Renders a transparent root (for margins/alignment) around a surface box whose
 * background is a baked-alpha `@window_bg_color` (opacity applied exactly once —
 * never via CSS `opacity`, which would cascade to descendants and compound), plus
 * concave corner fillets where the anchor state calls for them.
 *
 * Transparency model: the surface uses `background: alpha(@window_bg_color, op)`
 * and the fillets use the same color with a cairo alpha of `op`, so surface and
 * fillets share an identical hue+alpha and the corner seam disappears.
 */
export default function AttachedPanel(props: AttachedPanelOptions) {
  ensureFilletStyle()

  const {
    anchor,
    className,
    spacing,
    opacity: opacityProp,
    radius = hyprRounding,
    filletRadius = eraserRadius,
    bordered = false,
    widthRequest,
    heightRequest,
    margins,
    halign,
    valign,
    children,
  } = props

  const getOpacity = (): number => {
    if (opacityProp === undefined) return getEffectiveOpacity()
    if (typeof opacityProp === "function") return opacityProp()
    return opacityProp
  }

  // A concave corner fillet. Mirrors Notifications' createNotificationFillet but
  // with the alpha bound to the surface opacity and a configurable fillet radius.
  const makeFillet = (cx: number, cy: number, fValign?: Gtk.Align, fHalign?: Gtk.Align) => {
    const da = createCornerWidget(
      filletRadius,
      filletRadius,
      cx,
      cy,
      filletRadius,
      "attached-panel-fillet",
      fValign,
      () => getOpacity()
    )
    if (fHalign !== undefined) da.halign = fHalign
    return da
  }

  const surface = (
    <box
      orientation={Gtk.Orientation.VERTICAL}
      class={className ? `attached-panel-surface ${className}` : "attached-panel-surface"}
      spacing={spacing}
      widthRequest={widthRequest}
      heightRequest={heightRequest}
      hexpand={anchor === "top" || anchor === "bottom"}
      vexpand={anchor === "left" || anchor === "right"}
      // Full-selector rule (contains braces) so gnim uses it verbatim instead of
      // wrapping it in `* { ... }` — a `*` rule on this context would cascade the
      // background/border to every descendant.
      css={createComputed(() => {
        const op = getOpacity()
        const border = bordered ? `border: 1px solid alpha(@outline_variant, ${op});` : ""
        return `.attached-panel-surface {
  background: alpha(@window_bg_color, ${op});
  ${surfaceRadii(anchor, radius, filletRadius)}
  ${border}
}`
      })}
    >
      {children}
    </box>
  )

  // Surface + fillets assembly per anchor state. Corner layouts are copied
  // verbatim from Notifications' wrapWithFillets so the "grows out of the corner"
  // geometry is identical.
  let content: any
  switch (anchor) {
    case "top-left": {
      const tr = makeFillet(filletRadius, filletRadius, Gtk.Align.START, Gtk.Align.END)
      const bl = makeFillet(filletRadius, filletRadius, Gtk.Align.START, Gtk.Align.START)
      content = (
        <box orientation={Gtk.Orientation.VERTICAL}>
          <box orientation={Gtk.Orientation.HORIZONTAL}>{surface}{tr}</box>
          <box orientation={Gtk.Orientation.HORIZONTAL} halign={Gtk.Align.START}>{bl}</box>
        </box>
      )
      break
    }
    case "top-right": {
      const tl = makeFillet(0, filletRadius, Gtk.Align.START, Gtk.Align.START)
      const br = makeFillet(0, filletRadius, Gtk.Align.START, Gtk.Align.END)
      content = (
        <box orientation={Gtk.Orientation.VERTICAL}>
          <box orientation={Gtk.Orientation.HORIZONTAL}>{tl}{surface}</box>
          <box orientation={Gtk.Orientation.HORIZONTAL} halign={Gtk.Align.END}>{br}</box>
        </box>
      )
      break
    }
    case "bottom-left": {
      const tl = makeFillet(filletRadius, 0, Gtk.Align.END, Gtk.Align.START)
      const br = makeFillet(0, 0, Gtk.Align.END, Gtk.Align.END)
      content = (
        <box orientation={Gtk.Orientation.VERTICAL}>
          <box orientation={Gtk.Orientation.HORIZONTAL} halign={Gtk.Align.START}>{tl}</box>
          <box orientation={Gtk.Orientation.HORIZONTAL}>{surface}{br}</box>
        </box>
      )
      break
    }
    case "bottom-right": {
      const tr = makeFillet(0, 0, Gtk.Align.END, Gtk.Align.END)
      const bl = makeFillet(0, 0, Gtk.Align.END, Gtk.Align.START)
      content = (
        <box orientation={Gtk.Orientation.VERTICAL}>
          <box orientation={Gtk.Orientation.HORIZONTAL} halign={Gtk.Align.END}>{tr}</box>
          <box orientation={Gtk.Orientation.HORIZONTAL}>{bl}{surface}</box>
        </box>
      )
      break
    }
    default:
      // Edge + unattached states: no fillets.
      content = surface
  }

  return (
    <box
      orientation={Gtk.Orientation.VERTICAL}
      halign={halign}
      valign={valign}
      marginTop={margins?.top}
      marginBottom={margins?.bottom}
      marginStart={margins?.left}
      marginEnd={margins?.right}
    >
      {content}
    </box>
  )
}