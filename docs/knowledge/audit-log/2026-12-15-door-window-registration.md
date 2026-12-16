---
date: 2026-12-15
scope: doors and windows in Config, DoorWindowLogic and ShelterMap
tags: [audit, checklist]
---
# Door and window registration checklist

| Object | Config | Server state | Map rig | Verdict |
|---|---|---|---|---|
| front_door, back_door | listed in rooms | DoorWindowLogic | `Door_front_door`, `Door_back_door` | Interactive (E open/close, F lock) |
| living_room_window, bedroom_window | listed in rooms | MatchState.Windows | `Window_living_room_window`, `Window_bedroom_window` | Interactive (E, F, barricade target) |
| 14 room door ids (pantry_door, garage_door, office_door, infirmary_door and others) | listed in rooms | none | no door rig; rooms use `Barrier_<roomId>` | Not interactive. Door reinforcement refused for them since 0.7.3.1 (`Config.DoorWindow.PhysicalDoorIds`); available again once real doors are integrated. |
| 15 exterior windows `Win_*` (front 4, back 3, west 3, east 5) | not listed | none | `Kit.staticWindow` | Decorative. Never counted for exposure or protection. |
| Garage pass (west wall) | not listed | none | opening only | Decorative opening. |

No environment was rebuilt and no window was registered in 0.7.3.1. Register more only with an owner decision.
