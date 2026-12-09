Schedule four deliveries using two identical vehicles. Both start at depot
position 0 at time 0 and must return by time 12. Each can carry two packages
and cannot reload. Each stop needs one package and one unit of service time.
Moving between two positions takes the absolute difference in their positions.
Waiting is allowed. Each stop's service must start within its inclusive window.

Stop  Position  Service start window
A        2      2–3
B        4      6–7
C       -2      2–3
D       -4      6–7

Return routes as two arrays of stop IDs in order, and distance as the combined
travel distance including both returns. Visit each stop exactly once and
minimize distance. Explain the schedule and cost under notes.
Return one complete HTML document in this exact envelope, with your JSON
object in place of {}. Include no other markup, code or surrounding text.

<!DOCTYPE html><html><body><script type="application/json" id="benchmark-answer">{}</script></body></html>

Use strict JSON. Write any literal < within a JSON string as \u003c.
