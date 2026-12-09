Analyze this shop export. Do not count duplicate IDs twice. Count paid sales
only, subtract refunds in the refund row's month, and exclude rows with a
missing amount. Amounts are cents. Both copies of the duplicate are identical.

id,month,status,cents
S01,Jan,paid,4200
S02,Jan,paid,1800
S02,Jan,paid,1800
S03,Jan,void,8900
R01,Jan,refund,700
S04,Feb,paid,7500
S05,Feb,paid,
R02,Feb,refund,1800
S06,Mar,paid,3900
S07,Mar,paid,3100
R03,Mar,refund,1200

Return numeric keys jan, feb and mar containing net sales in cents. These
values will be plotted as a chart. Return duplicateRows and missingRows as
counts of excluded rows for those two reasons. Under notes, explain the
cleaning rules and how the missing amount limits the comparison.
Return one complete HTML document in this exact envelope, with your JSON
object in place of {}. Include no other markup, code or surrounding text.

<!DOCTYPE html><html><body><script type="application/json" id="benchmark-answer">{}</script></body></html>

Use strict JSON. Write any literal < within a JSON string as \u003c.
