part of '../benchmark_tasks.dart';

const _documentUnderstandingPrompt = r'''
Answer only from this fictional lending policy. When the policy does not
determine an answer, use "not specified".

HARBOUR TOOL LIBRARY — LENDING RULES (revision 2026-04)

1 Definitions
1.1 An open day is any day except Sundays and the closure days in Schedule A.
1.2 A business day is Monday to Friday, except the closure days in Schedule A.
1.3 Items are Standard, Power or Specialist. Each item's replacement value is
    printed on its tag.
1.4 Members hold a Basic, Plus or Trade membership.

2 Loan periods
2.1 Standard items are lent for 14 calendar days, Power items for 7 calendar
    days and Specialist items for 3 business days.
2.2 A loan period is counted from the day after checkout. A due date counted
    in calendar days that is not an open day moves forward to the next open
    day. A due date counted in business days is the last counted business
    day.
2.3 Plus members receive 7 extra calendar days on the initial loan period of
    a Standard item.
2.4 For Trade members, Power items are lent for 14 calendar days. This
    replaces the period in 2.1 for those loans, including when renewing.

3 Renewals
3.1 A Standard item may be renewed up to twice, a Power item once and a
    Specialist item never.
3.2 A renewal must be requested before the due date. A request made on or
    after the due date is refused.
3.3 A renewal extends the loan by the item's loan period counted from the
    current due date, not from the day of the request, and the result is then
    adjusted under 2.2. The extra days in 2.3 do not apply to renewals.
3.4 An item on which another member has placed a hold cannot be renewed.
3.5 Trade members may renew Power items up to twice. This overrides 3.1.

4 Late fees
4.1 Late fees are 25 cents per day for Standard items, 150 cents per day for
    Power items and 500 cents per business day for Specialist items.
4.2 Late days run from the day after the due date up to and including the
    day the return is registered. For Standard and Power items only open days
    count; for Specialist items only business days count.
4.3 Plus and Trade members have one day of grace on Standard items: when the
    return is registered on the first open day after the due date, no late
    fee is charged. A later return pays for every late day, including the
    first.
4.4 The late fee for one loan is capped at the lower of the item's
    replacement value and 3000 cents.
4.5 A damaged item is charged its assessed repair cost in addition to any
    late fee.

5 Returns
5.1 Standard and Power items may be returned at any branch.
5.2 Specialist items belong at Central. A Specialist item dropped off at any
    other branch is registered as returned on the second business day after
    the drop-off day.
5.3 An item left in an after-hours drop box is registered as returned on the
    next open day after the drop-off day.

6 Borrowing limits
6.1 Basic members may have 2 items on loan at once, Plus members 4 and Trade
    members 6.
6.2 No member may have more than 1 Specialist item on loan, except Trade
    members, who may have 2.
6.3 A member whose unpaid fees exceed 2000 cents may not check out any item.

7 Revisions
7.1 Amendment A1, effective 1 April 2026: the late fee for Power items is
    200 cents per day.
7.2 A revision applies only to loans checked out on or after its effective
    date. A renewal continues the original loan.

Schedule A — closure days in 2026: 1 January, 3 April, 6 April, 27 April,
5 May, 14 May, 25 May, 25 December and 26 December.

Write dates as YYYY-MM-DD, fees as integer cents and sections as bare
numbers such as "2.2".

Q1 A Basic member checks out a Standard item (replacement value 4500) on
Friday 2026-03-20 and returns it at a branch counter on 2026-04-08.
Keys: dueDate, lateFee.

Q2 A Plus member checks out a Standard item (replacement value 6000) on
2026-04-13, renews it on 2026-05-01 and returns it at a branch counter on
2026-05-20. Keys: firstDueDate, renewedDueDate, lateFee.

Q3 A Basic member checks out a Specialist item (replacement value 1800) on
Thursday 2026-04-30 and drops it off at the North branch on 2026-05-08.
Keys: dueDate, registeredDate, lateFee.

Q4 A Trade member checks out a Power item (replacement value 9000) on
2026-03-28, renews it on 2026-04-10 and returns it at a branch counter on
2026-04-29. Keys: renewedDueDate, rateCents (the late fee per day that
applies), lateFee.

Q5 A Basic member checks out a Power item (replacement value 700) on
2026-04-02 and leaves it in a branch's after-hours drop box on Sunday
2026-04-12. Keys: registeredDate, lateFee.

Q6 A Trade member asks to renew a Power item two days before it is due.
They have not renewed it before, and another member has placed a hold on it.
Keys: renewalAllowed (boolean), rule (the section that decides).

Q7 A Plus member has 2 Standard items and 1 Specialist item on loan and
2000 cents in unpaid fees. Keys: maxAdditionalItems (how many more items of
any class they may check out now), canAddSpecialist (boolean),
feesBlockCheckout (boolean).

Q8 A Basic member returns a Standard item at a branch counter on its due
date with a cracked handle. Staff have not assessed the repair yet.
Keys: lateFee, damageCharge.

Q9 A Plus member checks out a Standard item (replacement value 3000) on
Saturday 2026-03-14 and returns it at a branch counter on Tuesday
2026-04-07. Keys: dueDate, lateFee.

Q10 A member asks to renew a Standard item, renewed once before, on its due
date, 2026-06-10. Nobody has placed a hold. Keys: renewalAllowed, rule.

Q11 A Trade member has 2 Specialist items and 3 Standard items on loan and
2050 cents in unpaid fees. Keys: canAddStandard (boolean), canAddSpecialist
(boolean), rule (the section that decides canAddStandard).

Return keys Q1 through Q11, each an object with exactly the keys listed for
that question. Under notes, cite the sections behind each answer.
''';

const _documentUnderstandingKey = <String, Map<String, Object>>{
  'Q1': {'dueDate': '2026-04-04', 'lateFee': 50},
  'Q2': {
    'firstDueDate': '2026-05-04',
    'renewedDueDate': '2026-05-18',
    'lateFee': 50,
  },
  'Q3': {
    'dueDate': '2026-05-06',
    'registeredDate': '2026-05-12',
    'lateFee': 1800,
  },
  'Q4': {'renewedDueDate': '2026-04-25', 'rateCents': 150, 'lateFee': 300},
  'Q5': {'registeredDate': '2026-04-13', 'lateFee': 600},
  'Q6': {'renewalAllowed': false, 'rule': '3.4'},
  'Q7': {
    'maxAdditionalItems': 1,
    'canAddSpecialist': false,
    'feesBlockCheckout': false,
  },
  'Q8': {'lateFee': 0, 'damageCharge': 'not specified'},
  'Q9': {'dueDate': '2026-04-04', 'lateFee': 0},
  'Q10': {'renewalAllowed': false, 'rule': '3.2'},
  'Q11': {'canAddStandard': false, 'canAddSpecialist': false, 'rule': '6.3'},
};

Map<String, bool> _scoreDocumentUnderstanding(Map<String, dynamic> answer) {
  final checks = <String, bool>{};
  for (final q in _documentUnderstandingKey.entries) {
    final given = answer[q.key];
    final fields = given is Map ? given : const {};
    for (final f in q.value.entries) {
      final value = fields[f.key];
      checks['${q.key} ${f.key}'] = switch (f.value) {
        final String s when f.key == 'rule' =>
          _label(value).replaceFirst(RegExp(r'^(§|section)\s*'), '') == s,
        final String s => _label(value) == s,
        final other => _sameJson(value, other),
      };
    }
  }
  return checks;
}
