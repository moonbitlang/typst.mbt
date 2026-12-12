// The marks presentation packages write (touying, polylux), by hand.
#let mark(n) = [#metadata((t: "NewSlide")) <pdfpc>#metadata((t: "LogicalSlide", v: n)) <pdfpc>]
#let note(text) = [#metadata((t: "Note", v: text)) <pdfpc>]
#set page(paper: "presentation-16-9", footer: context align(right, counter(page).display()))
#set text(size: 24pt)
#mark(1)
= Part one
#note("Speaker notes for the first slide.")
#pagebreak()
#mark(2)
== A slide
Some text.
#note("Two lines\nof notes.")
#pagebreak()
#mark(3)
= Part two
== Another slide
More text.
