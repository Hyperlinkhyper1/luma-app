part of '../benchmark_tasks.dart';

const _dataAnalysisPrompt = r'''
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
''';

const _dataAnalysisKey = <String, Object>{
  'jan': 15543,
  'feb': 16877,
  'mar': 18799,
  'grossQ1': 60753,
  'refundsQ1': 9534,
  'refundRateBp': 1569,
  'topCustomer': 'cara',
  'topCustomerNet': 11469,
  'aovMar': 2642,
  'medianFeb': 2412,
  'repeatCustomers': 7,
  'growthFebToMarBp': 1139,
  'duplicateRows': 3,
  'outOfRangeRows': 1,
  'testRows': 2,
  'missingAmountRows': 2,
  'pendingOrVoidRows': 4,
  'invalidRefunds': 4,
};

Map<String, bool> _scoreDataAnalysis(Map<String, dynamic> answer) => {
      for (final e in _dataAnalysisKey.entries)
        e.key: e.value is String
            ? _label(answer[e.key]) == e.value
            : _sameJson(answer[e.key], e.value),
    };
