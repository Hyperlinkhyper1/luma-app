Solve five independent optimisation problems. Every answer is checked by a
program: it must satisfy every constraint, report its own objective value
correctly and reach the true optimum.

P1 Delivery routes
Two identical vans start at the depot (0, 0) at time 0. Each carries at most
10 units, cannot reload and must be back at the depot by time 64. Travel time
equals the Manhattan distance |x1 - x2| + |y1 - y2|. A van may wait. Service
must start within the stop's inclusive window and lasts the service time;
the van leaves when service ends. Visit every stop exactly once and minimise
the total distance driven by both vans, including the drives back.

Stop  Position  Demand  Window   Service
A     (4, -4)   3       28–39    2
B     (-2, 1)   3       5–17     3
C     (4, 4)    3       27–38    1
D     (2, 2)    1       19–26    3
E     (4, 5)    1       8–16     1
F     (-2, 5)   1       4–15     1
G     (6, 0)    3       0–8      2
H     (2, -3)   2       23–33    3

Answer: {"routes": [[stop IDs in order for van 1], [... for van 2]],
"distance": total}. A van may be left unused with an empty route.

P2 Workshop schedule
Five jobs each pass through four machines in the order given (machine,
duration). An operation cannot be interrupted, a machine handles one
operation at a time and a job's next operation cannot start before its
previous one ends. Everything is available at time 0. Minimise the makespan,
the time the last operation ends.

J1: (M4, 1) (M2, 2) (M3, 3) (M1, 3)
J2: (M4, 5) (M1, 5) (M2, 5) (M3, 4)
J3: (M1, 2) (M3, 4) (M2, 5) (M4, 1)
J4: (M1, 5) (M4, 3) (M3, 3) (M2, 6)
J5: (M3, 5) (M1, 3) (M4, 6) (M2, 4)

Answer: {"starts": {"J1": [four integer start times in the job's order],
… "J5": [...]}, "makespan": value}.

P3 Project portfolio
Choose projects to maximise total value within a budget of 100.

Project  Cost  Value  Category
P01      24    40     research
P02       8    11     infra
P03      18    32     research
P04       9    17     research
P05      25    30     product
P06      19    31     research
P07      19    22     infra
P08      11    18     product
P09      14    20     research
P10      20    36     infra
P11      12    17     infra
P12       9     7     product

Rules: at most 2 infra, 3 product and 3 research projects. P04 requires P01,
P08 requires P04 and P11 requires P06. P02 and P03 exclude each other, as do
P05 and P09, and P07 and P12. Choosing both P06 and P10 adds a bonus of 14;
choosing both P01 and P08 adds a bonus of 10.

Answer: {"selected": [project IDs], "value": total value including bonuses}.

P4 Charging route
Drive from S to T along these two-way roads (minutes, toll in cents). The
route may not visit any place twice, must pass through a charger at C or F,
and may spend at most 400 cents on tolls. Minimise the total minutes.

S–A 17 min 150 · S–B 4 min 250 · S–G 13 min 0 · A–B 10 min 100
A–D 10 min 100 · A–E 22 min 100 · A–F 13 min 0 · A–G 18 min 150
A–T 14 min 250 · B–F 12 min 300 · C–F 17 min 50 · C–T 13 min 50
D–E 12 min 100 · E–F 21 min 0 · E–G 10 min 0 · F–T 21 min 50

Answer: {"path": ["S", …, "T"], "minutes": total}.

P5 Shift rota
Assign each worker exactly one of the six shifts so that every shift is
covered once. Costs are in the table; X means the worker is unavailable.
W3 and W5 may not both work night shifts (Tue-night, Wed-night). W1 must
work a weekend shift (Sat-early or Sun-early). Minimise the total cost.

      Mon-early  Mon-late  Tue-night  Wed-night  Sat-early  Sun-early
W1    5          19        15         3          9          8
W2    5          X         10         10         14         17
W3    7          11        4          19         X          7
W4    X          7         5          6          12         16
W5    X          16        17         8          X          14
W6    3          10        X          X          9          5

Answer: {"assignment": {"W1": shift name, … "W6": shift name}, "cost": total}.

Return keys P1 through P5 holding those answer objects. Under notes, explain
briefly why each answer is optimal.
Return one complete HTML document in this exact envelope, with your JSON
object in place of {}. Include no other markup, code or surrounding text.

<!DOCTYPE html><html><body><script type="application/json" id="benchmark-answer">{}</script></body></html>

Use strict JSON. Write any literal < within a JSON string as \u003c.
