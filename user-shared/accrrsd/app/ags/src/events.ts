import { createState } from "ags"

// Cross-widget trigger bus: widgets and launcher plugins can communicate
// without importing each other. Each `show*` helper bumps a counter so the
// observing widget re-triggers even on repeated activations.
const [timeOsdTrigger, setTimeOsdTrigger] = createState(0)

export const timeOsdTriggerState = timeOsdTrigger

export function showTimeOsd(): void {
  setTimeOsdTrigger((n) => n + 1)
}