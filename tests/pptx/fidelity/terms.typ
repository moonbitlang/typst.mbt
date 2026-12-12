// Term lists, horizontal gaps and links (docs/pptx-export-plan.md §3.4).
#set page(width: 16cm, height: 9cm, margin: 1cm)
#set text(font: "Aptos", size: 18pt)

/ Term: Its description.
/ Longer term: A description that is long enough to wrap onto a second line.
/ Last: The end.

#pagebreak()
Gaps:#h(1cm)one centimetre,#h(2em)two em, \
#h(1fr) pushed right \
left#h(1fr)middle#h(1fr)right

#pagebreak()
Links: #link("https://typst.app")[Typst's site], an address
#link("https://example.com/") and a link to #link(<end>)[the end].

#text(size: 12pt)[A small #link("https://typst.app")[link] in 12pt text.]

#pagebreak()
#text(size: 24pt)[The end.] <end>
