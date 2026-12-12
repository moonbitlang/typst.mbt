#set page(paper: "presentation-16-9")
== Shapes
#rect(fill: blue, width: 3cm, height: 1.5cm)
#rect(radius: 6pt, stroke: 2pt + red)[Text in a box]
#ellipse(fill: gradient.linear(red, blue), width: 3cm, height: 2cm)
#circle(radius: 1cm, stroke: (paint: green, thickness: 2pt, dash: "dashed"))
#polygon(fill: orange, (0pt, 0pt), (2cm, 0pt), (1cm, 1.5cm))
#line(length: 4cm, stroke: 3pt + purple)
#curve(stroke: black, curve.move((0pt, 0pt)), curve.cubic((1cm, -1cm), (2cm, 1cm), (3cm, 0pt)))
#place(top + right, dx: -1cm, dy: 1cm, square(size: 1cm, fill: teal))
