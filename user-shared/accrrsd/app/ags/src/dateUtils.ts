import GLib from "gi://GLib"

export function formatDaysInMonth(date: GLib.DateTime): string {
  // `get_month()` is 1-based, so passing it as the month index with day 0
  // lands on the last day of that month (e.g. December -> 31).
  const days = new Date(date.get_year(), date.get_month(), 0).getDate()
  return `дней: ${days}`
}

export function getWeekOfMonth(date: GLib.DateTime): number {
  return Math.ceil(date.get_day_of_month() / 7)
}