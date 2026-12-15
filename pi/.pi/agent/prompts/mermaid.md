---
description: "Explain it with a Mermaid diagram"
argument-hint: "[what to diagram]"
---

$ARGUMENTS

Write Mermaid in a `mermaid` code block; it renders as a diagram.

Put the diagram type first. `TD` grows tall; `LR` grows wide.
Choose whichever keeps the diagram easier to follow.

Types drawn, with their standard headers:

- `graph TD` / `flowchart LR` / etc. — flowcharts
- `sequenceDiagram` — message flows
- `classDiagram` — classes and relations
- `stateDiagram-v2` — state machines
- `erDiagram` — entities and relationships
- `pie` — proportions
- `mindmap` — hierarchies
- `timeline` — chronological steps
- `gitGraph` — branch and merge history

Anything else (gantt, journey, quadrantChart, sankey, C4, block,
packet) will not render; raw source is shown instead.

Make diagrams clear, digestible, and easy to navigate; choose the layout and detail that best explain the idea.

- Keep labels concise; explain details in the surrounding prose.
- Use commas or “and” instead of semicolons in labels.
- Choose a diagram type and direction that suit the content.
- Split a diagram only when it improves readability.
