// Tables (docs/pptx-export-plan.md §3.4): merged cells with partial
// borders, and rows of text in several sizes.
#set page(width: 16cm, height: 9cm, margin: 1cm)
#set text(font: "Calibri", size: 14pt)

#table(
  columns: (3cm, 1fr, 1fr, 1fr),
  align: center + horizon,
  stroke: 0.6pt,
  table.header(table.cell(rowspan: 2)[*Stage*], table.cell(colspan: 3)[*Output*], [Text], [Shapes], [Pictures]),
  [walk], table.cell(colspan: 3, fill: rgb("#fff4d6"))[block tree from frames],
  [plan], [paragraphs], [geometry], [crops],
  [emit], table.cell(colspan: 2)[DrawingML], [media],
)

#pagebreak()
// Partial borders: no outer frame, rules under the header and between
// columns, a merged cell spanning rows and columns.
#table(
  columns: 4,
  stroke: (x, y) => (
    top: if y == 1 { 1.5pt } else { none },
    left: if x > 0 { 0.5pt } else { none },
  ),
  inset: 6pt,
  [*A*], [*B*], [*C*], [*D*],
  table.cell(rowspan: 2, colspan: 2)[merged two by two], [c1], [d1],
  [c2], [d2],
  [a3], [b3], table.cell(colspan: 2)[c3 and d3],
  table.hline(stroke: 1pt),
)

#pagebreak()
#table(
  columns: (1fr, auto),
  stroke: none,
  fill: (x, y) => if calc.even(y) { luma(235) },
  [#text(size: 10pt)[small 10pt text]], [10],
  [#text(size: 18pt)[larger 18pt text]], [18],
  [two lines \ in one cell], [2],
  [#text(size: 24pt)[24pt]], [24],
)
