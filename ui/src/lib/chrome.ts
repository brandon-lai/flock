import type { MouseEvent } from "react"
import { call, native } from "@/lib/bridge"

const interactive = "button, a, input, textarea, select, [role=button], [role=menuitem], [role=tab], [contenteditable], [data-no-drag]"

/// The page sits under a transparent title bar, so chrome areas ask the window to move or zoom.
export function dragRegion() {
  return {
    onMouseDown(e: MouseEvent) {
      if (!native || e.button !== 0 || e.detail > 1) return
      if ((e.target as HTMLElement).closest(interactive)) return
      void call("drag")
    },
    onDoubleClick(e: MouseEvent) {
      if (!native || (e.target as HTMLElement).closest(interactive)) return
      void call("zoom")
    },
  }
}
