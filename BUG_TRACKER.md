# Bug tracker

## Open

| ID | Severity | Problem | Where |
|---|---|---|---|
| R-007 | Low | Changing the car while Traction or ABS is off is not covered by a test | `tests/suites` |

## Fixed on this branch

| ID | Problem |
|---|---|
| F-001 | A save with any number of cars other than five was rejected as damaged |
| F-002 | Physics step length varied with frame time |
| F-003 | Test, benchmark and render scripts skipped code in subfolders |
| F-004 | Rivals slid along a rail instead of driving |
| F-005 | Daytime roads and pavements were overexposed |
| F-006 | An endurance race emptied the driver's own saved tank |
| R-003 | Police steered without the car simulation and could look weightless |
| R-004 | Road queries were flat, so roads could not cross at different heights |
| R-005 | Civilian traffic only used 160 m streets and the ridge |
| R-006 | Radio and look directions could be bound but did nothing |
| F-007 | A damaged finish offered no repair, because wear was stored after the page was built |
| F-008 | Headlights were shadowed by the nose of their own car |
| F-009 | A cancelled radio song raised an engine error |
| F-010 | A taxi shift of three short trips could not reach gold |
| F-011 | Almost empty HUD bars raised an engine error |
