# Bug tracker

## Open

| ID | Severity | Problem | Where |
|---|---|---|---|
| R-001 | Medium | Daytime roads and pavements are overexposed; asphalt looks like snow at High | `climate.gd`, road shader |
| R-002 | Medium | Rivals follow a rail with rubber-banding instead of driving the car simulation | `events.gd` |
| R-003 | Medium | Police steer without the car simulation and can look weightless | `traffic.gd` |
| R-004 | Medium | Road queries are flat, so roads cannot cross at different heights | `roads.gd` |
| R-005 | Low | Civilian traffic only uses 160 m streets and the ridge | `traffic_lanes.gd` |
| R-006 | Low | Horn, signals, high beams, wipers, interact, radio and look directions can be bound but do nothing yet | phase 2 and 9 |
| R-007 | Low | Changing the car while Traction or ABS is off is not covered by a test | `tests/suites` |

## Fixed on this branch

| ID | Problem |
|---|---|
| F-001 | A save with any number of cars other than five was rejected as damaged |
| F-002 | Physics step length varied with frame time |
| F-003 | Test, benchmark and render scripts skipped code in subfolders |
