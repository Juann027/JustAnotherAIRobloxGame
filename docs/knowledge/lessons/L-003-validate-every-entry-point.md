---
id: L-003
from: [INC-2026-12-15-01, INC-2026-12-15-02, INC-2026-12-15-07, INC-2026-12-15-09]
tags: [lesson]
---
# Every way into a server action gets the same validation

Remotes, prompts and UI buttons are all entry points, and so are native engine events such as `Triggered`. When adding a rule (location, team, phase, ownership, host), list every entry point and route them through one validator.
