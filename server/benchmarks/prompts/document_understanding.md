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

PART TWO — harder tasks

Answer H1 to H17 only from this second fictional document. When it does not
determine an answer, use "not specified".

KESTREL COLD FREIGHT — TERMS OF CARRIAGE (main text of 1 January 2026, with
amendments A1 to A4)

1 Time
1.1 A working day is Monday to Friday, except the depot's holidays in Schedule
    A. Working time runs from 08:00 to 18:00 local time on the depot's working
    days. A working hour is 60 minutes of working time.
1.2 Local time is UTC+1 in Rotterdam, UTC+0 in Lisbon and UTC+2 in Athens, and
    one hour more everywhere from 2026-03-29 01:00 UTC to 2026-10-25 01:00 UTC.
1.3 Madeira is served by the Lisbon depot, Crete by Athens and Texel by
    Rotterdam. They are islands and use their depot's local time and holidays.
1.4 A booking made on a working day of the origin depot from 08:00 up to and
    including 15:00 is accepted when it is made. One made before 08:00 on a
    working day is accepted at 08:00 that day. Any other booking is accepted at
    08:00 on the origin depot's next working day.
1.5 Acceptance is judged by the origin depot. The promise, lateness and every
    deadline are judged by the destination depot, in its local time.

2 Promised moment
2.1 Express: the moment at which 12 working hours of the destination depot have
    passed since acceptance.
2.2 Standard: 18:00 on the 3rd working day after the day of acceptance.
    Economy: 18:00 on the 6th.
2.3 For an island destination, Express gets 5 more working hours, Standard and
    Economy one more working day.
2.4 When the working hours run out exactly at 18:00, the promise is 18:00 that
    day.

3 Charges
3.1 A parcel's chargeable weight is the greater of its actual weight and its
    volume weight (length × width × height in cm, divided by 5000), rounded up
    to the next half kilogram. A shipment's is the sum over its parcels.
3.2 Freight is the shipment's chargeable weight times one rate in cents per kg,
    set by the band the weight falls in:
      band                 Economy  Standard  Express
      up to 20 kg              110       160      290
      over 20 up to 60 kg       95       140      250
      over 60 kg                80       118      215
3.3 A shipment never pays more freight than a heavier one would: when 20.5 kg or
    60.5 kg at the rate of its own band comes out lower, that is the freight.
3.4 The freight is at least 2000 cents per shipment.
3.5 Contract customers get 12% off the freight found under 3.2 to 3.4, even if
    the result is below 2000. What remains, for any customer, is the net
    freight.
3.6 A fuel surcharge is added on the net freight, by the month of acceptance:
    March 14%, April 15.5%, May 13%, June 16%.
3.7 An island destination adds 900 cents per parcel, at most 2500 per shipment.
3.8 Declaring a value adds 1% of that value, at least 150 cents.
3.9 The invoice is the net freight plus 3.6 to 3.8. Every amount, discount and
    surcharge is rounded half up to a whole cent when it is worked out.

4 Late delivery
4.1 Lateness is the destination depot's working time between the promised moment
    and delivery.
4.2 Working time inside the event listed for that depot in Schedule B is taken
    off the lateness. What remains is rounded up to whole hours.
4.3 The credit per hour is 6% of the net freight for Express, 2% for Standard
    and 1% for Economy.
4.4 The credit is at most 50% of the net freight.
4.5 Standard and Economy earn no credit when the rounded lateness is one hour or
    less. When it is more, every hour counts, the first included.
4.6 A claim for credit must arrive by the 10th calendar day after the day of
    delivery. When that is not a working day, the next working day counts.

5 Loss and damage
5.1 For a lost or damaged parcel Kestrel pays the proven loss, at most 1200
    cents per kg of the parcel's actual weight.
5.2 With a declared value, the maximum is instead the parcel's share of it, in
    proportion to actual weight within the shipment.
5.3 When every parcel of a shipment is lost, the whole invoice is refunded on
    top and no credit for late delivery is due. When only some are, nothing of
    the invoice is refunded.
5.4 Damage must be reported by 18:00 on the 3rd working day after the day of
    delivery. After that nothing is paid for it.

6 Amendments
6.1 An amendment applies to shipments accepted on or after its effective date,
    unless it says otherwise, and replaces only what it names.
A1  effective 2026-04-01. For Express, volume weight divides by 4000.
A2  effective 2026-04-15. Economy freight is charged in slices: each kilogram at
    the rate of the band it falls in. 3.3 no longer applies to Economy.
A3  effective 2026-05-01. The credit per hour for Express is 8%. The maximum in
    4.4 becomes 75% for Express. For contract customers it is 60% for every
    service instead.
A4  effective 2026-06-01. For contract customers, the time 15:00 in 1.4 becomes
    16:00. For deliveries on or after the effective date, whenever the shipment
    was accepted, the period in 4.6 becomes the 7th working day after the day of
    delivery.

Schedule A — holidays in 2026
Rotterdam: 6 April, 27 April, 14 May, 25 May. Lisbon: 3 April, 1 May, 4 June,
10 June. Athens: 25 March, 10 April, 13 April, 1 May, 1 June.
Schedule B — events, in local time
Lisbon: 2026-04-08 10:00 to 2026-04-09 12:00. Athens: 2026-05-20 08:00 to
2026-05-21 13:00. Rotterdam: 2026-05-28 14:00 to 2026-05-29 10:30.

Shipments. Booking times are in the origin depot's local time, delivery times in
the destination depot's. Sizes are in cm, values in cents.

H1: Economy, private customer, Rotterdam to Lisbon, booked 2026-03-27T15:20.
Parcels: 8.2 kg 60×40×30; 6 kg 50×40×24. Delivered 2026-04-09T15:30.

H2: Express, contract customer, Lisbon to Rotterdam, booked 2026-04-02T14:40.
Parcels: 11.3 kg 60×45×40; 3.1 kg 38×30×25. Delivered 2026-04-08T11:10.

H3: Standard, private customer, Athens to Madeira, booked 2026-04-02T15:00.
Parcels: 9.4 kg 40×40×31; 4 kg 30×30×30; 5.2 kg 45×35×20. Delivered
2026-04-14T09:01.

H4: Express, private customer, Rotterdam to Crete, booked 2026-04-30T14:15.
Parcels: 21 kg 70×50×50; 18.6 kg 60×60×42. Delivered 2026-05-08T13:05.

H5: Economy, contract customer, Athens to Texel, booked 2026-04-14T16:10.
Parcels: 24.1 kg 80×50×30; 30 kg 60×50×50; 13.3 kg 50×50×30. Delivered
2026-04-29T09:30.

H6: Express, contract customer, Rotterdam to Athens, booked 2026-05-19T14:55.
Parcels: 7.7 kg 55×45×30. Delivered 2026-05-26T08:20.

H7: Standard, contract customer, Lisbon to Texel, booked 2026-05-22T17:05.
Parcels: 19 kg 60×50×40; 33.4 kg 90×60×30; 2 kg 40×30×20; 1.2 kg 30×20×20.
Delivered 2026-06-03T16:40.

H8: Standard, private customer, Athens to Rotterdam, booked 2026-05-29T15:30.
Parcels: 4.3 kg 35×30×20. Declared value 12000. Delivered 2026-06-05T18:00.

H9: Express, contract customer, Athens to Lisbon, booked 2026-06-02T15:45.
Parcels: 14.6 kg 65×45×24; 2.4 kg 35×25×25. Delivered 2026-06-08T17:01.

H10: Economy, private customer, Lisbon to Rotterdam, booked 2026-05-19T09:30.
Parcels: 12 kg 60×40×44; 10.6 kg 45×45×30. Delivered 2026-05-29T11:45.

H11: Express, private customer, Lisbon to Athens, booked 2026-03-31T15:01.
Parcels: 16.1 kg 60×50×26. Delivered 2026-04-03T12:00.

H12: Standard, contract customer, Rotterdam to Crete, booked 2026-05-13T15:10.
Parcels: 41.8 kg 100×60×40; 9.9 kg 60×40×22. Declared value 90000. Delivered
2026-05-26T10:59.

For each of H1 to H12 give:
- accepted: when the booking is accepted, in the origin depot's local time.
- promised: the promised moment, in the destination depot's local time.
- invoice: the invoice in cents.
- credit: the credit for late delivery in cents, 0 when there is none.
- claimBy: the last day on which a claim for credit may arrive.
Write moments as YYYY-MM-DDTHH:MM and days as YYYY-MM-DD.

H13 In H3, only the 5.2 kg parcel is destroyed; its proven loss is 9000 cents.
Keys: paid (under section 5, in cents), invoiceRefund (in cents).
H14 In H12, only the 9.9 kg parcel is lost; its proven loss is 20000 cents.
Keys: paid, invoiceRefund.
H15 Suppose instead that both parcels of H2 are lost, with a proven loss of 9000
cents for the 11.3 kg parcel and 9000 cents for the other. Keys: paid (for both
together), invoiceRefund, credit.
H16 In H10, damage to the 10.6 kg parcel with a proven loss of 4000 cents is
reported on 2026-06-04 at 09:00. Keys: reportBy (the last moment to report
it), paid.
H17 A private customer cancels a booked Standard shipment before collection.
Key: cancellationFee.

Return keys H1 through H17, each an object with the keys listed for it. For H1
to H12 the check on the times needs accepted and promised both right, and the
check on the credit needs credit and claimBy both right.
Return one complete HTML document in this exact envelope, with your JSON
object in place of {}. Include no other markup, code or surrounding text.

<!DOCTYPE html><html><body><script type="application/json" id="benchmark-answer">{}</script></body></html>

Use strict JSON. Write any literal < within a JSON string as \u003c.
