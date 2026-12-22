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

PART TWO — harder tasks

Six more optimisation problems, larger than before. A program checks each answer
against the proven optimum. An answer that breaks a constraint or reports a
wrong value for itself scores nothing; otherwise it earns one check for being
within 10% of the optimum, one for within 3% and one for the optimum itself.

P6 Delivery routes with three vans
Three identical vans start at the depot (0, 0) at time 0. Each carries at most
14 units, cannot reload and must be back by time 85. Travel time and distance are
the Manhattan distance. A van may wait. Service must start within the stop's
inclusive window and lasts the service time. Visit every stop exactly once and
minimise the total distance of all vans, including the drives back.

Stop  Position  Demand  Window  Service
K     (-2, 0)   4       3–15    2
L     (-6, 3)   5       42–62   2
M     (-4, -7)  1       7–28    1
N     (-1, 4)   4       6–16    3
O     (-6, -4)  4       14–30   2
P     (4, 1)    2       18–28   3
Q     (-4, -1)  2       14–33   1
R     (7, -1)   5       18–31   1
S     (-5, -8)  3       27–39   4
T     (3, 5)    4       35–47   4
U     (-3, 8)   2       43–60   4
V     (8, -5)   1       23–32   1

Answer: {"routes": [[stop IDs in order], [...], [...]], "distance": total}. A van
may stay unused with an empty route.

P7 Workshop schedule
Six jobs each pass through all five machines in the order given (machine,
duration). An operation cannot be interrupted, a machine handles one operation
at a time and a job's next operation cannot start before its previous one ends.
Everything is available at time 0. Minimise the makespan.

A: (M5, 2) (M4, 4) (M1, 8) (M2, 3) (M3, 4)
B: (M5, 9) (M2, 4) (M3, 7) (M1, 6) (M4, 9)
C: (M1, 2) (M2, 3) (M5, 9) (M3, 7) (M4, 8)
D: (M1, 5) (M2, 9) (M3, 2) (M5, 2) (M4, 3)
E: (M1, 6) (M2, 6) (M5, 3) (M3, 3) (M4, 4)
F: (M5, 9) (M1, 7) (M2, 9) (M4, 5) (M3, 7)

Answer: {"starts": {"A": [five integer start times in the job's order], … "F":
[...]}, "makespan": value}.

P8 Printing press
One press prints ten jobs, one after another, from time 0. Before a job it needs
a changeover from the previous job's colour to its own, also between two jobs of
one colour when the table says so; the press starts clean. A job that ends after
its due time costs its weight for every unit of time it is late. Find the order
with the lowest total cost.

Job  Colour  Duration  Due  Weight
a    black   8         55   5
b    black   3         65   6
c    green   6         81   6
d    red     5         41   1
e    red     6         85   6
f    blue    10        33   1
g    blue    12        47   4
h    black   4         78   5
i    red     10        57   5
j    blue    11        23   2

Changeover from  to red  to green  to blue  to black
clean            2       3         1        4
red              0       4         9        3
green            2       0         6        2
blue             7       4         0        2
black            7       7         8        0

Answer: {"order": [all ten job IDs], "cost": total}.

P9 Portfolio with two budgets
Choose items with a total cost of at most 130 and a total staff of at most 62.
Maximise the total value, plus the effect of every pair below that you choose
both items of. Pairs marked as excluded may not be chosen together.

Item  Cost  Staff  Value
N01   8     12     22
N02   21    12     33
N03   14    14     27
N04   9     9      21
N05   16    7      29
N06   14    7      24
N07   6     8      13
N08   16    13     30
N09   10    8      24
N10   20    6      32
N11   10    12     26
N12   20    5      28
N13   16    7      24
N14   8     10     22
N15   12    12     32
N16   22    11     39
N17   13    6      24
N18   8     14     29
N19   22    6      26
N20   16    8      32

Pair effects: N02+N06 +8, N02+N18 -6, N03+N19 +11, N04+N05 +9, N05+N11 -10, N07+N20 +7, N08+N13 +9, N12+N14 +14, N13+N17 +13, N14+N15 +5, N15+N17 -6, N16+N19 +13, N17+N18 +4, N17+N20 -8.
Excluded: N01/N20, N04/N11, N08/N09, N10/N14, N11/N19, N12/N19.

Answer: {"selected": [item IDs], "value": total with pair effects}.

P10 Crew assignment
Give each of thirteen tasks to one of four crews. The table shows cost/hours for
each pairing, and the last line the hours each crew has. T01 and T06, T03 and T10, T04 and T12, T07 and T08
may not go to the same crew; T02 and T09 must. Minimise the total cost.

Task   Ash    Birch  Cedar  Dogwood
T01    12/12  10/11  17/8   32/12
T02    12/7   31/6   32/6   11/13
T03    33/4   12/12  31/6   13/8
T04    12/6   40/10  35/4   38/12
T05    37/12  16/4   36/9   21/12
T06    13/4   12/9   31/4   15/11
T07    14/4   10/12  22/10  9/11
T08    37/5   11/12  34/11  38/10
T09    39/11  9/4    21/5   28/13
T10    24/12  9/12   18/6   28/7
T11    31/5   8/10   17/4   32/9
T12    8/12   22/9   34/12  36/6
T13    28/12  34/5   11/6   20/8
Hours  26     24     26     24

Answer: {"assignment": {"T01": crew name, … "T13": crew name}, "cost": total}.

P11 Floor plan
Place nine departments on nine sites, one on each. For every pair with traffic,
the cost is its trips times the Manhattan distance between the two sites.
Minimise the total cost.

Sites: 1 (0, 0), 2 (2, 0), 3 (5, 0), 4 (0, 2), 5 (3, 2), 6 (6, 3), 7 (1, 5), 8 (4, 5), 9 (7, 6).
Trips: D1–D2 2, D1–D6 4, D1–D7 4, D1–D8 5, D1–D9 2, D2–D5 4, D2–D6 3, D2–D7 8, D2–D8 8, D3–D4 7, D3–D5 7, D3–D6 9, D3–D7 9, D4–D5 1, D4–D6 5, D4–D7 2, D4–D8 5, D5–D6 8, D6–D8 3, D7–D8 9, D7–D9 8, D8–D9 9.

Answer: {"sites": {"D1": site number, … "D9": site number}, "cost": total}.

Return keys P6 through P11 holding those answer objects.
Return one complete HTML document in this exact envelope, with your JSON
object in place of {}. Include no other markup, code or surrounding text.

<!DOCTYPE html><html><body><script type="application/json" id="benchmark-answer">{}</script></body></html>

Use strict JSON. Write any literal < within a JSON string as \u003c.
