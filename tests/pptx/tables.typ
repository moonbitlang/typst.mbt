#set page(paper: "presentation-16-9")
#set text(size: 18pt)
== Tables
#table(
  columns: 3,
  fill: (x, y) => if y == 0 { gray.lighten(60%) },
  table.header[Name][Value][Note],
  [a], [1], table.cell(rowspan: 2)[spans two rows],
  [b], [2],
  table.cell(colspan: 2)[spans two columns], [c],
)
#grid(columns: 2, gutter: 8pt, rect[left], rect[right])
