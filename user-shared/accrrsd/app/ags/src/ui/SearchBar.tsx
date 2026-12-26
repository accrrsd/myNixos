import { Gtk } from "ags/gtk4"
import { applyStyle } from "../settingsParser"
import style from "./search-bar.scss"

let searchBarStyled = false

export interface SearchBarProps {
  placeholderText?: string
  className?: string
  hexpand?: boolean
  widthRequest?: number
  onRef?: (ref: Gtk.Entry) => void
  onTextChanged?: (text: string) => void
  onActivate?: () => void
}

export default function SearchBar(props: SearchBarProps) {
  if (!searchBarStyled) {
    searchBarStyled = true
    applyStyle(style)
  }

  const cls = props.className ? `ui-search-bar ${props.className}` : "ui-search-bar"

  return (
    <entry
      $={(ref) => props.onRef?.(ref)}
      class={cls}
      hexpand={props.hexpand ?? false}
      widthRequest={props.widthRequest}
      placeholderText={props.placeholderText ?? "Search..."}
      onNotifyText={({ text }) => props.onTextChanged?.(text)}
      onActivate={() => props.onActivate?.()}
    />
  )
}
