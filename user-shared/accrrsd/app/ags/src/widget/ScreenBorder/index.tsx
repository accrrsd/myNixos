import { createComputed } from "ags"
import { Astal, Gdk, Gtk } from "ags/gtk4"
import style from "./style.scss"
import { gaps, eraserRadius, createCornerWidget, getEffectiveBorderOpacity, applyStyle } from "../../settingsParser"

export default function ScreenBorder(monitor: Gdk.Monitor) {
  applyStyle(style)
  const { TOP, BOTTOM, LEFT, RIGHT } = Astal.WindowAnchor
  const borderOpacityCss = createComputed(() => {
    const op = getEffectiveBorderOpacity()
    return `.screen-border-line { background: alpha(@window_bg_color, ${op}); }`
  })

  function createSide(
    anchor: Astal.WindowAnchor,
    isHorizontal: boolean,
    currentSize: number,
    margins: { top?: number; bottom?: number; left?: number; right?: number } = {}
  ) {
    return (
      <window
        visible
        class={"screen-border-line"}
        name={`border-line-${anchor}-${monitor.get_description()}`}
        gdkmonitor={monitor}
        layer={Astal.Layer.OVERLAY}
        exclusivity={Astal.Exclusivity.IGNORE}
        anchor={anchor}
        widthRequest={isHorizontal ? undefined : currentSize}
        heightRequest={isHorizontal ? currentSize : undefined}
        marginTop={margins.top}
        marginBottom={margins.bottom}
        marginLeft={margins.left}
        marginRight={margins.right}
        css={borderOpacityCss}
      />
    )
  }

  const cornersConfig = {
    "top-left": {
      anchor: TOP | LEFT,
      w: eraserRadius + gaps.left,
      h: eraserRadius + gaps.top,
      cx: () => eraserRadius + gaps.left,
      cy: () => eraserRadius + gaps.top
    },
    "top-right": {
      anchor: TOP | RIGHT,
      w: eraserRadius + gaps.right,
      h: eraserRadius + gaps.top,
      cx: () => 0,
      cy: () => eraserRadius + gaps.top
    },
    "bottom-left": {
      anchor: BOTTOM | LEFT,
      w: eraserRadius + gaps.left,
      h: eraserRadius + gaps.bottom,
      cx: () => eraserRadius + gaps.left,
      cy: () => 0
    },
    "bottom-right": {
      anchor: BOTTOM | RIGHT,
      w: eraserRadius + gaps.right,
      h: eraserRadius + gaps.bottom,
      cx: () => 0,
      cy: () => 0
    }
  }

  const cornerElements = Object.entries(cornersConfig).map(([name, config]) => {
    const da = createCornerWidget(
      config.w,
      config.h,
      config.cx(),
      config.cy(),
      eraserRadius,
      "corner-canvas",
      undefined,
      () => getEffectiveBorderOpacity()
    )

    return (
      <window
        visible
        class={"screen-border-corner-window"}
        name={`border-corner-${name}-${monitor.get_description()}`}
        gdkmonitor={monitor}
        namespace={`corner-${name}`}
        anchor={config.anchor}
        exclusivity={Astal.Exclusivity.IGNORE}
        layer={Astal.Layer.OVERLAY}
        widthRequest={config.w}
        heightRequest={config.h}
      >
        {da}
      </window>
    )
  })

  return [
    createSide(TOP | LEFT | RIGHT, true, gaps.top, {
      left: eraserRadius + gaps.left,
      right: eraserRadius + gaps.right,
    }),
    createSide(BOTTOM | LEFT | RIGHT, true, gaps.bottom, {
      left: eraserRadius + gaps.left,
      right: eraserRadius + gaps.right,
    }),
    createSide(LEFT | TOP | BOTTOM, false, gaps.left, {
      top: eraserRadius + gaps.top,
      bottom: eraserRadius + gaps.bottom,
    }),
    createSide(RIGHT | TOP | BOTTOM, false, gaps.right, {
      top: eraserRadius + gaps.top,
      bottom: eraserRadius + gaps.bottom,
    }),
    ...cornerElements,
  ]
}