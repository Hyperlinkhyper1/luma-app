Analyse this fictional shop's first-quarter 2026 order export. Amounts are
integer cents in the row's currency. Apply these rules exactly.

1. Duplicates: IDs (and ref values) are case-insensitive and may carry
   surrounding spaces. When several rows share an ID, keep only the copy
   that appears last in the file; every other copy is a duplicate row.
2. Shop time is UTC+01:00 for every row. A row's month is its shop-time
   month. Rows whose shop-time date is not in January to March 2026 are out
   of range.
3. Rows whose customer is internal@shop are test rows.
4. Rows with an empty amount are missing-amount rows.
5. Rows with status pending or void are excluded.
6. Classify each excluded row by the first rule above that applies to it.
7. Every remaining paid row is a counted sale. A sale stays counted even if
   it is later refunded.
8. A remaining refund row is valid only if its ref names a counted sale;
   otherwise it is an invalid refund. A valid refund is subtracted in its own
   shop month and belongs to the customer of the sale it names.
9. Convert USD to EUR with the rate of the row's own shop month, given in
   basis points: January 9200, February 9000, March 9500. Each row's EUR
   cents are amount × rate / 10000, rounded half up, before any summing.
10. Net revenue for a month is its counted sales minus its valid refunds,
    in EUR cents.

id,ts_utc,customer,status,currency,amount,ref
S-1001,2025-12-31T23:40:00Z,ana,paid,EUR,4200,
S-1002,2026-01-03T10:15:00Z,ben,paid,USD,2500,
S-1003,2026-01-05T09:00:00Z,cara,paid,EUR,1899,
S-1004,2026-01-07T14:30:00Z,dev,void,EUR,8900,
S-1005,2026-01-09T08:45:00Z,ana,paid,EUR,,
S-1006,2026-01-12T19:20:00Z,eli,paid,USD,1375,
s-1006 ,2026-01-12T19:20:00Z,eli,paid,USD,1375,
S-1007,2026-01-15T11:00:00Z,internal@shop,paid,EUR,9999,
R-2001,2026-01-18T16:00:00Z,ben,refund,USD,500,S-1002
S-1008,2026-01-21T13:10:00Z,fay,pending,EUR,3100,
S-1009,2026-01-24T07:30:00Z,cara,paid,EUR,2650,
S-1010,2026-01-28T22:05:00Z,gus,paid,USD,4010,
R-2002,2026-01-29T09:40:00Z,dev,refund,EUR,8900,S-1004
S-1011,2026-01-31T23:15:00Z,ana,paid,EUR,1500,
S-1012,2026-02-02T12:00:00Z,ben,paid,EUR,3300,
S-1013,2026-02-04T15:45:00Z,hal,paid,USD,2210,
S-1014,2026-02-06T10:30:00Z,eli,paid,EUR,780,
S-1015,2026-02-09T18:00:00Z,cara,paid,EUR,5200,
S-1015,2026-02-09T18:00:00Z,cara,paid,EUR,5020,
R-2003,2026-02-11T08:20:00Z,eli,refund,USD,375,s-1006
S-1016,2026-02-13T09:10:00Z,ivy,paid,EUR,6400,
S-1017,2026-02-16T20:25:00Z,gus,void,USD,1200,
S-1018,2026-02-18T11:55:00Z,ana,paid,USD,1990,
R-2004,2026-02-20T14:00:00Z,ivy,refund,EUR,6400,S-1016
S-1019,2026-02-23T16:40:00Z,fay,paid,EUR,,
S-1020,2026-02-25T10:05:00Z,ben,paid,USD,3150,
S-1021,2026-02-28T23:30:00Z,hal,paid,EUR,2700,
R-2005,2026-03-02T09:00:00Z,gus,refund,USD,1200,S-1017
S-1022,2026-03-03T13:20:00Z,ivy,paid,EUR,1450,
S-1023,2026-03-05T17:35:00Z,cara,paid,USD,2880,
S-1024,2026-03-08T08:15:00Z,dev,paid,EUR,4999,
R-2006,2026-03-10T12:45:00Z,ana,refund,EUR,1500,S-1011
S-1025,2026-03-12T19:50:00Z,eli,paid,EUR,3600,
S-1026,2026-03-15T07:05:00Z,internal@shop,paid,USD,500,
R-2007,2026-03-17T15:30:00Z,ben,refund,EUR,1000,S-1099
S-1027,2026-03-19T10:40:00Z,gus,paid,EUR,2250,
S-1028,2026-03-22T21:15:00Z,fay,pending,USD,1800,
S-1029,2026-03-24T11:25:00Z,hal,paid,EUR,1325,
 S-1024,2026-03-08T08:15:00Z,dev,paid,EUR,4999,
R-2008,2026-03-27T16:10:00Z,cara,refund,USD,880,S-1023
S-1030,2026-03-29T09:55:00Z,ben,paid,EUR,2075,
S-1031,2026-03-31T23:20:00Z,ivy,paid,EUR,3900,
R-2009,2026-03-30T10:00:00Z,eli,refund,EUR,800,S-1007

Return these keys, all integers except topCustomer:
- jan, feb, mar: net revenue per month in EUR cents. These values are
  plotted as a chart.
- grossQ1: counted sales in EUR cents. refundsQ1: valid refunds in EUR cents.
- refundRateBp: refundsQ1 / grossQ1 in basis points, rounded half up.
- topCustomer: the customer with the highest net (their counted sales minus
  the valid refunds of those sales), and topCustomerNet: that net.
- aovMar: the mean of March's counted sales, rounded half up.
- medianFeb: the median of February's counted sales; for an even count, the
  mean of the two middle values rounded half up.
- repeatCustomers: customers with at least two counted sales.
- growthFebToMarBp: (mar - feb) / feb in basis points, rounded to the
  nearest integer with halves away from zero.
- duplicateRows, outOfRangeRows, testRows, missingAmountRows,
  pendingOrVoidRows, invalidRefunds: how many rows each rule excluded.
Under notes, explain the cleaning steps.

PART TWO — harder tasks

A second, separate export: the stock ledger of a fictional tool wholesaler with
sites AMS, NYC and SIN and the products BOLT, CLAMP and DRILL. Work out the
stock and the results by applying these rules exactly.

1. IDs and refs are case-insensitive and may carry surrounding spaces. When
   several rows share an ID, only the copy that appears last in the file
   counts; every other copy is a duplicate copy and has no effect.
2. local_time is the site's own time: AMS is UTC+01:00, NYC UTC-05:00 and SIN
   UTC+08:00, all quarter. A row's month is its UTC month. Rows take effect in
   order of UTC time, whatever their order in the file.
3. A VOID row cancels the row its ref names, which then never happened, even
   if the VOID comes later or other rows build on the cancelled row. A VOID can
   itself be cancelled by another VOID and then has no effect. VOID rows change
   nothing else.
4. Prices are per unit in cents of the row's currency. Convert each unit price
   to EUR cents with the rate of the row's month, in basis points, rounded half
   up, before multiplying: USD 9100 in January, 9250 in February, 8900 in
   March; SGD 6800, 6750 and 6900.
5. Stock consists of lots. A BUY creates a lot at its site with the BUY's UTC
   time as its lot date and its converted price as its unit cost. Whenever
   units leave a site, they leave from that site's lots of the product with the
   oldest lot date first.
6. SELL: qty units leave the site. When the site holds fewer, the whole row is
   rejected.
7. MOVE: qty units leave the site and arrive at the site in ref, keeping their
   lot date and unit cost. When the site holds fewer, the row is rejected.
8. RET: a customer returns qty units of the SELL in ref to the row's own site,
   which may be another site than the one that sold them. Of the units that
   sale took and that are still out, those it took last come back first, each
   with the lot date and unit cost it left with. The customer gets back the
   sale's converted unit price per unit. The row is rejected when its ref names
   no SELL that took effect earlier, or when more units would come back than
   are still out.
9. COUNT: qty is the number of units found at the site. When the books show
   more, the difference leaves the site as shrinkage at its unit cost. When
   they show fewer, the difference is added as a new lot dated at the COUNT,
   with the unit cost of the newest lot of that product at the site. When there
   is no such lot to copy from, the row is rejected.
10. A rejected row has no effect at all.

id,local_time,site,type,product,qty,unit_price,currency,ref
B101,2026-01-03 18:34,SIN,BUY,CLAMP,5,2143,SGD,
B102,2026-01-04 08:31,AMS,BUY,DRILL,7,5461,EUR,
B103,2026-01-05 18:24,AMS,BUY,BOLT,7,439,EUR,
B104,2026-01-07 08:02,AMS,BUY,DRILL,5,5517,EUR,
B105,2026-01-08 19:40,NYC,BUY,BOLT,7,402,EUR,
B106,2026-01-10 23:09,SIN,BUY,DRILL,6,8028,SGD,
B107,2026-01-12 16:30,SIN,BUY,BOLT,12,609,SGD,
B108,2026-01-13 02:09,AMS,BUY,CLAMP,13,1355,EUR,
S301,2026-01-14 07:50,SIN,SELL,CLAMP,5,3086,SGD,
S302,2026-01-15 19:27,SIN,SELL,BOLT,5,916,SGD,
B109,2026-01-16 23:52,SIN,BUY,CLAMP,13,1972,SGD,
S303,2026-01-17 15:57,SIN,SELL,DRILL,6,13982,SGD,
B110,2026-01-19 09:18,SIN,BUY,DRILL,9,6255,USD,
B111,2026-01-20 09:04,NYC,BUY,BOLT,10,397,USD,
M701,2026-01-21 20:56,AMS,MOVE,DRILL,2,,,NYC
S304,2026-01-22 19:21,NYC,SELL,BOLT,7,734,USD,
S305,2026-01-23 18:01,AMS,SELL,CLAMP,12,1960,EUR,
B112,2026-01-24 22:46,NYC,BUY,CLAMP,15,1533,USD,
B113,2026-01-25 17:25,NYC,BUY,DRILL,14,7060,USD,
b111,2026-01-20 09:04,NYC,BUY,BOLT,8,397,USD,
S307,2026-02-04 16:08,SIN,SELL,DRILL,5,14111,SGD,
R501,2026-01-27 03:53,NYC,RET,BOLT,6,,,S304
C801,2026-01-29 09:22,SIN,COUNT,BOLT,6,,,
S306,2026-01-30 14:51,AMS,SELL,BOLT,5,712,EUR,
B114,2026-01-31 23:54,NYC,BUY,CLAMP,11,1135,EUR,
B115,2026-02-02 17:15,NYC,BUY,CLAMP,15,1263,USD,
B116,2026-02-05 04:22,AMS,BUY,BOLT,13,410,EUR,
V901,2026-02-02 10:53,AMS,VOID,,,,,R501
V903,2026-02-12 10:22,AMS,VOID,,,,,b116
M702,2026-02-06 00:46,AMS,MOVE,DRILL,1,,,NYC
b115,2026-02-02 17:15,NYC,BUY,CLAMP,17,1263,USD,
S308,2026-02-07 22:32,SIN,SELL,BOLT,6,859,SGD,
B117,2026-02-08 09:03,AMS,BUY,DRILL,15,5236,EUR,
S309,2026-02-09 04:34,AMS,SELL,BOLT,3,597,EUR,
R504,2026-02-17 23:55,AMS,RET,BOLT,7,,,S302
R502,2026-02-10 13:25,SIN,RET,BOLT,5,,,S309
B119,2026-02-15 08:29,NYC,BUY,BOLT,9,496,USD,
B118,2026-02-12 05:20,SIN,BUY,BOLT,11,615,SGD,
R503,2026-02-12 21:08,SIN,RET,DRILL,1,,,S303
S310,2026-02-14 11:02,SIN,SELL,DRILL,5,10271,USD,
B120,2026-02-16 23:14,AMS,BUY,BOLT,8,443,EUR,
B121,2026-02-18 15:10,NYC,BUY,DRILL,13,5574,USD,
B122,2026-02-20 11:22,AMS,BUY,CLAMP,10,1484,EUR,
S311,2026-02-21 06:36,AMS,SELL,CLAMP,7,2039,EUR,
S312,2026-02-24 21:09,SIN,SELL,BOLT,1,1009,SGD,
V902,2026-02-16 00:02,AMS,VOID,,,,,S310
M703,2026-02-22 11:38,NYC,MOVE,DRILL,23,,,AMS
V905,2026-02-17 06:02,AMS,VOID,,,,,V902
B123,2026-02-24 01:03,SIN,BUY,DRILL,5,5759,USD,
B124,2026-02-25 23:51,SIN,BUY,DRILL,6,9269,SGD,
B125,2026-02-26 10:59,NYC,BUY,DRILL,8,6936,USD,
C802,2026-02-27 20:50,AMS,COUNT,DRILL,48,,,
M705,2026-03-09 06:56,SIN,MOVE,BOLT,13,,,AMS
S313,2026-03-01 00:13,SIN,SELL,BOLT,1,897,SGD,
R505,2026-03-02 04:00,NYC,RET,CLAMP,6,,,S305
M704,2026-03-03 16:45,NYC,MOVE,CLAMP,4,,,AMS
 S313,2026-03-01 00:13,SIN,SELL,BOLT,1,897,SGD,
S314,2026-03-04 14:33,AMS,SELL,DRILL,9,9163,EUR,
S315,2026-03-06 08:35,SIN,SELL,CLAMP,4,2279,EUR,
S316,2026-03-08 01:22,SIN,SELL,CLAMP,6,2675,SGD,
  S313,2026-03-01 00:13,SIN,SELL,BOLT,1,897,SGD,
B126,2026-03-10 00:38,AMS,BUY,BOLT,7,426,EUR,
B127,2026-03-11 22:41,SIN,BUY,BOLT,11,597,SGD,
B128,2026-03-12 08:05,NYC,BUY,CLAMP,14,1603,USD,
S317,2026-03-13 16:15,NYC,SELL,DRILL,1,9119,USD,
M706,2026-03-14 15:46,AMS,MOVE,DRILL,27,,,SIN
B129,2026-03-16 07:30,SIN,BUY,CLAMP,7,1329,EUR,
V904,2026-03-18 08:41,AMS,VOID,,,,,B127
C803,2026-03-17 20:50,SIN,COUNT,DRILL,35,,,
C804,2026-03-18 17:58,AMS,COUNT,CLAMP,7,,,
S318,2026-03-19 12:57,NYC,SELL,CLAMP,7,1880,EUR,
S319,2026-03-20 14:12,AMS,SELL,BOLT,2,741,USD,
S322,2026-03-25 13:29,SIN,SELL,CLAMP,9,3145,SGD,
B130,2026-03-21 13:27,AMS,BUY,CLAMP,15,1277,EUR,
S320,2026-03-23 04:54,SIN,SELL,BOLT,6,962,SGD,
S321,2026-03-24 05:12,AMS,SELL,DRILL,10,9774,EUR,
S323,2026-03-26 13:19,SIN,SELL,BOLT,1,1018,SGD,
B131,2026-03-27 17:38,AMS,BUY,DRILL,11,5011,EUR,
R506,2026-03-29 01:50,NYC,RET,CLAMP,2,,,S301
R507,2026-03-31 00:36,AMS,RET,CLAMP,5,,,S305
M707,2026-03-31 07:56,NYC,MOVE,CLAMP,52,,,SIN
B132,2026-03-31 06:13,NYC,BUY,CLAMP,16,1504,USD,
B133,2026-04-01 02:03,SIN,BUY,BOLT,11,639,SGD,

Return these keys next to any others, all integers unless stated. The state
after the last row is "the end".
- unitsAMS, unitsNYC, unitsSIN: units on hand at the end, all products.
- valueAMS, valueNYC, valueSIN: their value at unit cost in EUR cents.
- revenueBOLT, revenueCLAMP, revenueDRILL: accepted sales minus refunds.
- cogsBOLT, cogsCLAMP, cogsDRILL: unit cost of the units sold minus that of the
  units returned.
- marginJan, marginFeb, marginMar: revenue minus cost of goods sold, a return
  counting in its own month.
- marginBp: total margin / total revenue in basis points, rounded half up.
- refunded: EUR cents paid back to customers.
- shrinkage: unit cost of all units lost in counts. surplusValue: unit cost of
  all units added by counts.
- peakValue: the highest value of all stock together after any row, and
  peakAfter: the ID of the first row after which it was reached.
- lotsUsedUp: how many lots created by a BUY have no unit on hand at any site
  at the end.
- duplicateCopies: how many rows rule 1 drops. cancelledRows: how many rows are
  cancelled under rule 3, cancelled VOID rows included.
- rejected: an array of the IDs of all rejected rows, in any order.
Return one complete HTML document in this exact envelope, with your JSON
object in place of {}. Include no other markup, code or surrounding text.

<!DOCTYPE html><html><body><script type="application/json" id="benchmark-answer">{}</script></body></html>

Use strict JSON. Write any literal < within a JSON string as \u003c.
