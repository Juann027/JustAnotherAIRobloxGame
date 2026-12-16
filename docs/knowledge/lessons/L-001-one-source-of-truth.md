---
id: L-001
from: [INC-2026-12-15-10, INC-2026-12-15-08]
tags: [lesson]
---
# One state record and one evaluation per gameplay object

When two modules each keep a copy of a state, or each decide "is this protected", they drift. Keep one record and one evaluation function, and make the HUD, threats and geometry call it. Before adding a definition, grep for an existing one.
