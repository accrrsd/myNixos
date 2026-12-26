import { Gtk } from "ags/gtk4"
import { Accessor } from "ags"
import { applyStyle } from "../settingsParser"
import style from "./progress-bar.scss"

let progressBarStyled = false

export interface ProgressBarProps {
  fraction: number | Accessor<number>
  className?: string
  hexpand?: boolean
}

export default function ProgressBar(props: ProgressBarProps) {
  if (!progressBarStyled) {
    progressBarStyled = true
    applyStyle(style)
  }

  const cls = props.className ? `ui-progress-bar ${props.className}` : "ui-progress-bar"

  return (
    <Gtk.ProgressBar
      class={cls}
      fraction={props.fraction}
      hexpand={props.hexpand ?? true}
    />
  )
}
