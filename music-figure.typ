// music-figure.typ — what people do with a music file vs. an SFGA file

#import "@preview/cetz:0.3.4": canvas, draw

// ── colour palette (shared with the other figures) ───────────────────────────

#let _hub-fill    = rgb("#fef3c7")
#let _hub-stroke  = 1pt   + rgb("#f59e0b")
#let _act-fill    = rgb("#dbeafe")
#let _act-stroke  = 0.5pt + rgb("#60a5fa")
#let _arr-stroke  = 0.8pt + luma(110)

// ── layout ───────────────────────────────────────────────────────────────────

// Seven evenly spaced positions around the hub: top, upper left, upper right,
// left, right, lower left, lower right. Corresponding actions sit in the same
// position in both panels.
#let _step   = 360deg / 7
#let _angles = (0, 1, -1, 2, -2, 3, -3).map(k => 90deg + k * _step)
#let _ring   = 2.9   // distance from hub centre to action centre
#let _r-hub  = 1.12  // hub hexagon radius
#let _r-act  = 0.82  // action hexagon radius

#let _hexagon(c, r, f, s) = {
  import draw: *
  let pts = range(6).map(i => {
    let a = 30deg + i * 60deg
    (c.at(0) + r * calc.cos(a), c.at(1) + r * calc.sin(a))
  })
  line(..pts, close: true, fill: f, stroke: s)
}

#let _polar(a, d) = (d * calc.cos(a), d * calc.sin(a))

// A file icon (page with a folded corner and a "format" band), centred on the
// origin, labelled with the format name.
#let _file-icon(name) = {
  import draw: *
  let (w, h, f, band) = (1.1, 1.3, 0.28, 0.32)
  let (x0, x1, y0, y1) = (-w / 2, w / 2, -h / 2, h / 2)
  let ink = 0.9pt + luma(40)
  line((x0, y0), (x0, y1), (x1 - f, y1), (x1, y1 - f), (x1, y0),
    close: true, fill: white, stroke: ink)
  line((x1 - f, y1), (x1 - f, y1 - f), (x1, y1 - f),
    close: true, fill: luma(225), stroke: ink)
  rect((x0, y0), (x1, y0 + band), fill: luma(40), stroke: ink)
  content((0, 0.04), text(size: 9.5pt, weight: "bold", name))
  content((0, y0 + band / 2), text(size: 5.5pt, fill: white, weight: "bold")[Format])
}

// One hub-and-spoke panel: a file format in the middle, actions around it.
#let _panel(hub, actions) = canvas(length: 1cm, {
  import draw: *

  for (i, a) in _angles.enumerate() {
    // arrow from the hub's edge to the action's edge
    line(_polar(a, _r-hub + 0.05), _polar(a, _ring - _r-act - 0.05),
      stroke: _arr-stroke, mark: (end: ">", fill: luma(110), size: 0.18))
    let c = _polar(a, _ring)
    _hexagon(c, _r-act, _act-fill, _act-stroke)
    content(c, text(size: 7.5pt, actions.at(i)))
  }

  _hexagon((0, 0), _r-hub, _hub-fill, _hub-stroke)
  _file-icon(hub)
})

#let _caption(t) = text(size: 9pt, fill: luma(70), t)

// ── the figure ───────────────────────────────────────────────────────────────

#let music-figure = grid(
  columns: (1fr, 1fr),
  column-gutter: 8pt,
  row-gutter: 6pt,
  align: center,
  _panel(
    [MP3],
    ([Create], [Convert], [Aggregate], [Exchange], [Edit], [Promote], [Play]),
  ),
  _panel(
    [SFGA],
    ([Create], [Convert], [Aggregate], [Exchange], [Edit], [Disseminate], [View]),
  ),
  _caption[(A) Music file], _caption[(B) SFGA file],
)
