// flow-figure.typ — overall SFBorg data flow, stage by stage

#import "@preview/cetz:0.3.4": canvas, draw

// ── colour palette (shared with the other figures) ───────────────────────────

#let _step-fill   = rgb("#dbeafe")
#let _step-stroke = 0.5pt + rgb("#60a5fa")
#let _arr         = (end: ">", fill: luma(110), size: 0.18)
#let _arr-stroke  = 0.8pt + luma(110)

// ── stages: (verb, tools) ────────────────────────────────────────────────────

#let _stages = (
  ([Create \ *SFGA*],       ("sf", "harvester")),
  ([Edit],                 ("hive",)),
  ([Validate],             ("gsvalidator",)),
  ([Diff],                 ("sf",)),
  ([Export \ or load],     ("sf", "gndb")),
)

#let _w   = 2.45  // box width
#let _h   = 1.5   // box height
#let _gap = 0.65  // space between boxes, holds the arrow

#let _label(verb, tools) = {
  set par(leading: 0.4em)
  stack(
    dir: ttb,
    spacing: 0.55em,
    align(center, text(size: 9pt, weight: "bold", verb)),
    align(center, text(size: 7.5pt, tools.map(raw).join(" / "))),
  )
}

#let flow-figure = canvas(length: 1cm, {
  import draw: *

  for (i, (verb, tools)) in _stages.enumerate() {
    let x0 = i * (_w + _gap)
    rect((x0, 0), (x0 + _w, _h),
      fill: _step-fill, stroke: _step-stroke, radius: 0.12)
    content((x0 + _w / 2, _h / 2), _label(verb, tools))

    if i > 0 {
      line((x0 - _gap + 0.08, _h / 2), (x0 - 0.08, _h / 2),
        stroke: _arr-stroke, mark: _arr)
    }
  }
})
