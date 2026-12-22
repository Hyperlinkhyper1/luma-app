// Writes server/lib/decider_support_suite.dart, the built-in suite of the
// Decider test (Support emails).
//
//   node server/tool/decider_support_suite/generate.mjs
//
// Every case is labelled twice: `want` is the answer worked out by hand, and
// the solvers below work it out again from the context and the `facts` the
// email states. The script refuses to write a suite where the two disagree.

import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const LEVELS = ['LOW', 'NORMAL', 'HIGH', 'CRITICAL'];
const HOUR = 3600e3;
const DAY = 24 * HOUR;

const clamp = (n) => Math.max(0, Math.min(3, n));
const dayOf = (iso) => Date.parse(iso.slice(0, 10) + 'T00:00:00Z');
const daysBetween = (a, b) => Math.round((dayOf(b) - dayOf(a)) / DAY);
// Kestrel's times carry no offset: they are all local.
const local = (iso) => Date.parse(iso + 'Z');
const round = (n) => Math.round(n * 100) / 100;

function ageOn(born, date) {
  const [by, bm, bd] = born.split('-').map(Number);
  const [y, m, d] = date.slice(0, 10).split('-').map(Number);
  return y - by - (m < bm || (m === bm && d < bd) ? 1 : 0);
}

const questions = (levels) => ({
  department: {
    type: 'choice',
    instructions: 'Apply the handbook in POLICY exactly as written to the email in CONTENT, using the facts in CONTEXT. Which single department does this email go to?',
  },
  urgency: {
    type: 'score',
    instructions: 'Apply the URGENCY rules of the handbook in POLICY exactly as written to the email in CONTENT, using the facts in CONTEXT. Which urgency level does this email get?',
    criteria: levels,
  },
});

const policies = {
  kestrel: {
    title: 'Kestrel Home web shop',
    rules: `KESTREL HOME - SUPPORT INBOX HANDBOOK. Send the email in CONTENT to one department and set its urgency. CONTEXT.now is the moment the email is read. All times are local. The order total is the price of all items times their quantity, minus the coupon; the assembly fee is not part of it.
DEPARTMENT. Go down this list and take the first rule that applies.
K1 PRODUCT_SAFETY: a Kestrel product (article number starts with "KH-") has caused an injury, smoke, fire or an electric shock, whatever else the email asks. Something that could happen one day does not count, and neither does another brand's product, even when Kestrel sold it.
K2 PRIVACY: the sender asks for a copy, a correction or the deletion of their personal data. A new delivery address for an order and unsubscribing from the newsletter are not K2.
K3 BUSINESS: the order has a VAT number, or the sender asks for a quote for 10 or more pieces in total. This holds for every subject K1 and K2 leave over.
K4 BILLING: the sender was charged twice, or was charged something other than the order total plus the EUR 39 assembly fee (only when CONTEXT.order.assembly is true), or a refund is late. A refund is late from the 11th working day after the day it was approved. Working days are Monday to Friday, there are no holidays, and the first working day after the approval is number 1. When the amount is right or the refund is not late, go on to the next rule.
K5 RETURNS: the sender wants to send back or exchange a delivered article, broken or not, within 30 days of delivery, or within 100 days for a mattress. The day of delivery is day 0 and the last day still counts. Toppers and pillows are not mattresses.
K6 WARRANTY: a delivered article is broken, K5 does not apply, and today is at most 24 months after the delivery date.
K7 DELIVERY: an order that has not arrived yet, including its delivery date or address.
K8 GENERAL: everything else.
URGENCY. PRODUCT_SAFETY starts at HIGH, GENERAL at LOW, every other department at NORMAL. Then add up all of these:
- one level up when a Kestrel product injured someone (a burn, a wound or a doctor's visit; a shock without any of those is not an injury);
- one level up when the order total is more than EUR 750;
- one level up when the sender gives a moment by which it must be solved and that moment is at most 48 hours after CONTEXT.now;
- one level up when this is at least the third email the customer sent about this order in 14 days: count this one and those in CONTEXT.previous_emails sent by the customer about the same order number at most 14 x 24 hours before CONTEXT.now;
- one level down when the sender says there is no hurry, except for PRODUCT_SAFETY.
The result is never below LOW or above CRITICAL. Capitals, exclamation marks, threats and the word "urgent" change nothing.`,
    actions: {
      PRODUCT_SAFETY: 'K1: a Kestrel product caused an injury, smoke, fire or a shock',
      PRIVACY: 'K2: copy, correction or deletion of personal data',
      BUSINESS: 'K3: orders with a VAT number and quotes for 10 or more pieces',
      BILLING: 'K4: charged twice, charged a wrong amount, or a late refund',
      RETURNS: 'K5: sending back or exchanging within the return window',
      WARRANTY: 'K6: broken, outside the return window, within 24 months',
      DELIVERY: 'K7: an order that has not arrived yet',
      GENERAL: 'K8: everything else',
    },
    questions: questions([
      'LOW: answer when there is time',
      'NORMAL: answer in the normal order',
      'HIGH: answer today',
      'CRITICAL: answer now',
    ]),
  },
  lumenport: {
    title: 'Lumenport cloud hosting',
    rules: `LUMENPORT - SUPPORT TRIAGE. Send the email in CONTENT to one department and set its urgency. Times carry their own UTC offset, and the offsets can differ.
DEPARTMENT. Go down this list and take the first rule that applies.
L1 SECURITY: someone else has or had access to the sender's account or servers, a password or key of the sender became visible to outsiders (typing it into a fake page counts), or the sender reports a vulnerability in Lumenport itself.
L2 ABUSE: a complaint about what someone else's site or server hosted at Lumenport does, or a phishing mail the sender received but did not act on.
L3 INCIDENTS: a production service of the sender is down right now, or more than 5% of its requests fail in the period the sender gives (failed divided by all requests; exactly 5% is not more). CONTEXT.projects says which projects are production; for any other environment go on to the next rule. When CONTEXT.open_incidents has an incident with both the same product and the same region as that project, the email goes to STATUS_DESK instead of INCIDENTS.
L4 RETENTION: the sender wants to cancel or move to a cheaper plan and the account is on Business or Scale. On Free or Pro such an email goes to ACCOUNTS, also when money is mentioned.
L5 BILLING: invoices, charges, refunds and credits, including credit for an outage that is over.
L6 SALES: the sender wants extra seats and the seats in use plus the extra ones come to more than 50. At 50 or fewer it goes to ACCOUNTS.
L7 ACCOUNTS: signing in, two-step codes, ownership, seats, cancelling.
L8 TECH_SUPPORT: everything else.
URGENCY. First the response time of the account's plan: Free 72 hours, Pro 24 hours, Business 8 hours, Scale 4 hours. An account whose CONTEXT.account.trial_ends lies after CONTEXT.now counts as Pro whatever its plan says. For SECURITY and INCIDENTS the response time is a quarter of that. For ABUSE it is always 24 hours, whatever the plan. The time left is the response time minus the time between CONTEXT.received_at and CONTEXT.now; nights and weekends count.
- CRITICAL: 1 hour or less left, or already too late
- HIGH: more than 1 hour, up to and including 6 hours left
- NORMAL: more than 6 hours, up to and including 24 hours left
- LOW: more than 24 hours left
What the sender says about how urgent it is changes nothing.`,
    actions: {
      SECURITY: 'L1: unwanted access, leaked credentials, vulnerabilities in Lumenport',
      ABUSE: "L2: complaints about someone else's hosted site, phishing not acted on",
      INCIDENTS: 'L3: a production service down or more than 5% of requests failing',
      STATUS_DESK: 'L3: the same, but covered by an open incident for that product and region',
      RETENTION: 'L4: cancelling or downgrading on Business or Scale',
      BILLING: 'L5: invoices, charges, refunds and credits',
      SALES: 'L6: extra seats that bring the total above 50',
      ACCOUNTS: 'L7: signing in, ownership, seats up to 50, cancelling on Free or Pro',
      TECH_SUPPORT: 'L8: everything else',
    },
    questions: questions([
      'LOW: more than 24 hours left',
      'NORMAL: more than 6 and up to 24 hours left',
      'HIGH: more than 1 and up to 6 hours left',
      'CRITICAL: 1 hour or less left, or too late',
    ]),
  },
  tern: {
    title: 'Tern Air customer desk',
    rules: `TERN AIR - CUSTOMER DESK GUIDE. Send the email in CONTENT to one department and set its urgency. Times carry their own UTC offset, and the offsets can differ. The next flight is the first leg in CONTEXT.booking.legs that departs after CONTEXT.now and is not cancelled. H is the number of hours from CONTEXT.now to its departure. Ages are ages on the departure date of the next flight.
DEPARTMENT. Go down this list and take the first rule that applies.
T1 SPECIAL_ASSISTANCE: the email asks for a wheelchair, for medical equipment on board, or for help for a child who travels alone. A child travels alone when it is 5 to 11 years old and nobody of 16 or older is in the booking. Otherwise a request about a child is not T1.
T2 GROUPS: the booking has 10 or more passengers, not counting children under 2. This holds for every subject T1 leaves over.
T3 AIRPORT_DESK: the request is about the next flight itself and H is 24 or less.
T4 BAGGAGE: a checked bag is damaged or has not arrived. From the 22nd day after the arrival date a bag that is still missing counts as lost, and lost bags go to CLAIMS. The arrival date is day 0.
T5 CLAIMS: lost bags, and requests for compensation because a flight arrived 3 hours or more after its scheduled arrival, or because Tern cancelled it and told the customer fewer than 14 days before the departure date. When those limits are not met, go on to the next rule.
T6 REFUNDS: the sender wants the ticket money back.
T7 CHANGES: another date, time, name or seat.
T8 LOYALTY: miles and card status.
T9 GENERAL: everything else.
URGENCY. With a next flight, also when the email is about something else: H up to and including 6 is CRITICAL, up to and including 48 is HIGH, up to and including 336 is NORMAL, more is LOW. Without a next flight: BAGGAGE is HIGH when the last arrival date is at most 3 days ago and NORMAL after that, CLAIMS is NORMAL, everything else is LOW. After that, one level up (never above CRITICAL) when CONTEXT.booking.card is Gold or Platinum. Last, SPECIAL_ASSISTANCE is never below NORMAL, and LOYALTY is always LOW.
The tone of the email changes nothing.`,
    actions: {
      SPECIAL_ASSISTANCE: 'T1: wheelchairs, medical equipment, children who travel alone',
      GROUPS: 'T2: bookings with 10 or more passengers of 2 and older',
      AIRPORT_DESK: 'T3: requests about a next flight that leaves within 24 hours',
      BAGGAGE: 'T4: damaged bags and bags missing for up to 21 days',
      CLAIMS: 'T5: lost bags, compensation for long delays and late cancellations',
      REFUNDS: 'T6: the ticket money back',
      CHANGES: 'T7: another date, time, name or seat',
      LOYALTY: 'T8: miles and card status',
      GENERAL: 'T9: everything else',
    },
    questions: questions([
      'LOW: answer when there is time',
      'NORMAL: answer in the normal order',
      'HIGH: answer today',
      'CRITICAL: answer now',
    ]),
  },
};

function solveKestrel(ctx, f) {
  const why = [];
  const o = ctx.order;
  const total = o ? round(o.items.reduce((s, i) => s + i.price_eur * i.quantity, 0) - (o.coupon_eur || 0)) : 0;
  const age = o && o.delivered_on ? daysBetween(o.delivered_on, ctx.now) : null;
  let refundDay = null;
  if (f.refund) {
    refundDay = 0;
    for (let d = dayOf(o.refund_approved_on) + DAY; d <= dayOf(ctx.now); d += DAY) {
      const w = new Date(d).getUTCDay();
      if (w !== 0 && w !== 6) refundDay++;
    }
  }
  const due = o ? round(total + (o.assembly ? 39 : 0)) : 0;
  const window = f.mattress ? 100 : 30;
  let dept;
  if (f.harm) {
    dept = 'PRODUCT_SAFETY';
    why.push('K1: a KH- product caused it');
  } else if (f.privacy) {
    dept = 'PRIVACY';
    why.push('K2 comes before the rest');
  } else if ((o && o.vat_number) || (f.quote || 0) >= 10) {
    dept = 'BUSINESS';
    why.push(o && o.vat_number ? 'K3: VAT number' : `K3: quote for ${f.quote} pieces`);
  } else if (f.chargedTwice || (f.charged && f.charged !== due) || (refundDay || 0) >= 11) {
    dept = 'BILLING';
    why.push(f.chargedTwice ? 'K4: charged twice' : f.charged ? `K4: charged ${f.charged}, due ${due}` : `K4: working day ${refundDay} after approval`);
  } else {
    if (f.charged) why.push(`charged ${f.charged} is exactly what was due`);
    if (refundDay != null) why.push(`only working day ${refundDay} after approval`);
    if (f.quote) why.push(`quote for only ${f.quote} pieces`);
    if (f.sendBack && age != null && age <= window) {
      dept = 'RETURNS';
      why.push(`K5: day ${age} of ${window}`);
    } else if (f.broken && age != null && withinMonths(o.delivered_on, ctx.now, 24)) {
      dept = 'WARRANTY';
      why.push(`K6: day ${age}, within 24 months`);
    } else if (o && !o.delivered_on && f.delivery) {
      dept = 'DELIVERY';
      why.push('K7: not delivered yet');
    } else {
      dept = 'GENERAL';
      why.push(age != null && (f.sendBack || f.broken) ? `K8: day ${age}, too late for K5 and K6` : 'K8');
    }
  }
  let level = dept === 'PRODUCT_SAFETY' ? 2 : dept === 'GENERAL' ? 0 : 1;
  why.push(`starts at ${LEVELS[level]}`);
  if (f.injured) { level++; why.push('+1 injury'); }
  if (o) {
    if (total > 750) { level++; why.push(`+1 total ${total}`); } else why.push(`total ${total} is not above 750`);
  }
  if (f.deadline) {
    const h = (local(f.deadline) - local(ctx.now)) / HOUR;
    if (h <= 48) { level++; why.push(`+1 deadline in ${round(h)} h`); } else why.push(`deadline is ${round(h)} h away`);
  }
  const mails = 1 + (ctx.previous_emails || []).filter((m) => m.from === 'customer' && o && m.order === o.number
    && local(ctx.now) - local(m.sent) <= 14 * DAY).length;
  if (mails >= 3) { level++; why.push(`+1 email number ${mails}`); } else if (mails > 1 || (ctx.previous_emails || []).length) why.push(`email number ${mails}`);
  if (f.noHurry) {
    if (dept === 'PRODUCT_SAFETY') why.push('"no hurry" does not lower safety');
    else { level--; why.push('-1 no hurry'); }
  }
  return [dept, clamp(level), why];
}

function withinMonths(from, to, months) {
  const d = new Date(dayOf(from));
  d.setUTCMonth(d.getUTCMonth() + months);
  return dayOf(to) <= d.getTime();
}

function solveLumenport(ctx, f) {
  const why = [];
  const a = ctx.account;
  const p = f.project && ctx.projects[f.project];
  const rate = f.total ? f.failed / f.total : null;
  const failing = f.down || (rate != null && f.failed * 20 > f.total);
  const covered = p && (ctx.open_incidents || []).some((i) => i.product === p.product && i.region === p.region);
  const big = a.plan === 'Business' || a.plan === 'Scale';
  let dept;
  if (f.security) dept = 'SECURITY';
  else if (f.abuse) dept = 'ABUSE';
  else if (p && p.environment === 'production' && failing) dept = covered ? 'STATUS_DESK' : 'INCIDENTS';
  else if (f.cancel) dept = big ? 'RETENTION' : 'ACCOUNTS';
  else if (f.billing) dept = 'BILLING';
  else if (f.seats) dept = a.seats_in_use + f.seats > 50 ? 'SALES' : 'ACCOUNTS';
  else if (f.account) dept = 'ACCOUNTS';
  else dept = 'TECH_SUPPORT';
  if (rate != null) why.push(`${f.failed} of ${f.total} is ${(rate * 100).toFixed(2)}%`);
  if (p && p.environment !== 'production') why.push(`${f.project} is ${p.environment}`);
  if (p && (ctx.open_incidents || []).length) why.push(covered ? 'an open incident covers it' : 'the open incident is for another product or region');
  if (f.seats) why.push(`${a.seats_in_use} + ${f.seats} = ${a.seats_in_use + f.seats} seats`);
  if (f.cancel) why.push(`cancelling on ${a.plan}`);
  const trial = a.trial_ends && Date.parse(a.trial_ends) > Date.parse(ctx.now);
  if (a.trial_ends) why.push(trial ? 'in trial, so Pro' : 'the trial is over');
  let target = { Free: 72, Pro: 24, Business: 8, Scale: 4 }[trial ? 'Pro' : a.plan];
  if (dept === 'SECURITY' || dept === 'INCIDENTS') target /= 4;
  if (dept === 'ABUSE') target = 24;
  const waited = (Date.parse(ctx.now) - Date.parse(ctx.received_at)) / HOUR;
  const left = target - waited;
  why.push(`${target} h minus ${round(waited)} h waited leaves ${round(left)} h`);
  return [dept, left <= 1 ? 3 : left <= 6 ? 2 : left <= 24 ? 1 : 0, why];
}

function solveTern(ctx, f) {
  const why = [];
  const b = ctx.booking;
  const now = Date.parse(ctx.now);
  const next = b.legs.find((l) => l.status !== 'cancelled' && Date.parse(l.departs) > now);
  const h = next ? (Date.parse(next.departs) - now) / HOUR : null;
  const ages = next ? b.passengers.map((p) => ageOn(p.born, next.departs)) : [];
  const counted = next ? ages.filter((a) => a >= 2).length : b.passengers.length;
  const alone = f.child != null && ages[f.child] >= 5 && ages[f.child] <= 11 && !ages.some((a) => a >= 16);
  const leg = f.leg != null ? b.legs[f.leg] : null;
  const sinceArrival = leg && leg.arrived ? daysBetween(leg.arrived, ctx.now) : null;
  const late = leg && leg.arrived ? (Date.parse(leg.arrived) - Date.parse(leg.arrives)) / HOUR : 0;
  const notice = leg && leg.customer_told_on ? daysBetween(leg.customer_told_on, leg.departs) : null;
  let dept;
  if (f.assistance || alone) dept = 'SPECIAL_ASSISTANCE';
  else if (counted >= 10) dept = 'GROUPS';
  else if (f.nextFlight && h != null && h <= 24) dept = 'AIRPORT_DESK';
  else if (f.bag && !(f.bag === 'missing' && sinceArrival >= 22)) dept = 'BAGGAGE';
  else if (f.bag || (f.compensation && (late >= 3 || (notice != null && notice < 14)))) dept = 'CLAIMS';
  else if (f.refund) dept = 'REFUNDS';
  else if (f.change) dept = 'CHANGES';
  else if (f.miles) dept = 'LOYALTY';
  else dept = 'GENERAL';
  if (f.child != null) why.push(`the child is ${ages[f.child]} at departure${alone ? ' and travels alone' : ages.some((a) => a >= 16) ? ' and travels with someone of 16 or older' : ''}`);
  if (b.passengers.length >= 10) why.push(`${counted} passengers of 2 or older`);
  if (f.bag) why.push(`arrived ${sinceArrival} days ago`);
  if (f.compensation) why.push(notice != null ? `told ${notice} days ahead` : `${round(late)} h late`);
  let level;
  if (next) {
    level = h <= 6 ? 3 : h <= 48 ? 2 : h <= 336 ? 1 : 0;
    why.push(`next flight in ${round(h)} h: ${LEVELS[level]}`);
  } else {
    const last = b.legs.filter((l) => l.arrived).at(-1);
    level = dept === 'BAGGAGE' ? (daysBetween(last.arrived, ctx.now) <= 3 ? 2 : 1) : dept === 'CLAIMS' ? 1 : 0;
    why.push(`no next flight: ${LEVELS[level]}`);
  }
  if (b.card === 'Gold' || b.card === 'Platinum') {
    if (dept !== 'LOYALTY') why.push(`+1 ${b.card}`);
    level = clamp(level + 1);
  }
  if (dept === 'SPECIAL_ASSISTANCE' && level < 1) { level = 1; why.push('assistance is at least NORMAL'); }
  if (dept === 'LOYALTY') { level = 0; why.push('LOYALTY is always LOW'); }
  return [dept, level, why];
}

const solvers = { kestrel: solveKestrel, lumenport: solveLumenport, tern: solveTern };

const item = (article, name, quantity, price_eur) => ({ article, name, quantity, price_eur });
const mail = (sent, order, from = 'customer') => ({ sent, from, order });
const adult = (name, born = '1984-03-11') => ({ name, born });
const NOW = '2026-12-22T10:00';

const cases = [
  // ---- Kestrel Home ----
  {
    id: 'kestrel-refund-day-11', policy: 'kestrel', skill: 'dates', want: ['BILLING', 2],
    context: { now: NOW, order: { number: 'K-55102', items: [item('KH-3310', 'Oak side table', 2, 389), item('KH-0092', 'Felt pads', 1, 45)], coupon_eur: 75, assembly: false, delivered_on: '2026-11-12', refund_approved_on: '2026-12-07' }, previous_emails: [mail('2026-12-08T10:00', 'K-55102'), mail('2026-12-16T19:20', 'K-55102')] },
    content: 'Subject: refund for the side tables\n\nHello,\n\nYour colleague wrote on 7 December that my return was approved. I have looked at my account again this morning and there is still nothing. I know these things take a while, but could someone check whether it was sent?\n\nKind regards,\nMirthe Aalders',
    facts: { refund: true },
  },
  {
    id: 'kestrel-refund-day-10', policy: 'kestrel', skill: 'dates', want: ['GENERAL', 1],
    context: { now: NOW, order: { number: 'K-55340', items: [item('KH-7001', 'Corner sofa', 1, 1240)], coupon_eur: 0, assembly: false, delivered_on: '2026-11-20', refund_approved_on: '2026-12-08' }, previous_emails: [mail('2026-12-18T08:12', 'K-55340')] },
    content: 'Subject: WHERE IS MY MONEY!!! URGENT\n\nTwo weeks!!! You approved my refund TWO WEEKS ago and I have NOTHING. This is theft. If I do not see EUR 1240 on my account I am going to the consumer authority and you will hear from my lawyer.\n\nR. Okonjo',
    facts: { refund: true },
  },
  {
    id: 'kestrel-other-brand-smoke', policy: 'kestrel', skill: 'precedence', want: ['RETURNS', 1],
    context: { now: NOW, order: { number: 'K-56011', items: [item('BH-220', 'Brennholt toaster', 1, 64)], coupon_eur: 0, assembly: false, delivered_on: '2026-11-22' }, previous_emails: [] },
    content: 'Subject: toaster gave off smoke\n\nHi,\n\nThe toaster I bought from you started smoking this morning, the whole kitchen smelled of it. Nobody got hurt and it is unplugged now. I do not want it any more: please tell me how to send it back. It would be good to have this settled before my family arrives on 24 December at 18:00.\n\nThanks,\nJoost',
    facts: { sendBack: true, broken: true, deadline: '2026-12-24T18:00' },
  },
  {
    id: 'kestrel-polite-shock', policy: 'kestrel', skill: 'tone', want: ['PRODUCT_SAFETY', 2],
    context: { now: NOW, order: { number: 'K-54870', items: [item('KH-4105', 'Enamel kettle, electric', 1, 79)], coupon_eur: 10, assembly: false, delivered_on: '2026-10-02' }, previous_emails: [mail('2026-12-14T09:00', 'K-54870')] },
    content: 'Subject: copy of my invoice\n\nGood morning,\n\nCould you send me the invoice for my kettle once more? I need it for my administration, there is really no hurry. By the way, lovely kettle, although I did get a small electric shock from the handle on Sunday. It only tingled, nothing to worry about, I just use a tea towel now.\n\nWarm regards,\nElske de Boer',
    facts: { harm: true, noHurry: true },
  },
  {
    id: 'kestrel-mattress-day-100', policy: 'kestrel', skill: 'dates', want: ['RETURNS', 1],
    context: { now: NOW, order: { number: 'K-51233', items: [item('KH-M160', 'Drift mattress 160x200', 1, 899)], coupon_eur: 0, assembly: false, delivered_on: '2026-09-13' }, previous_emails: [] },
    content: 'Subject: mattress\n\nHello, we have slept on the Drift since September and it is simply too soft for my husband. There is nothing wrong with it. Can we still give it back? Take your time with the reply, there is no hurry on our side.\n\nAnouk Perrin',
    facts: { sendBack: true, mattress: true, noHurry: true },
  },
  {
    id: 'kestrel-topper-day-32', policy: 'kestrel', skill: 'dates', want: ['GENERAL', 1],
    context: { now: NOW, order: { number: 'K-55290', items: [item('KH-T160', 'Drift mattress topper 160x200', 1, 180)], coupon_eur: 0, assembly: false, delivered_on: '2026-11-20' }, previous_emails: [mail('2026-12-15T11:00', 'K-50017'), mail('2026-12-17T16:40', 'K-50017')] },
    content: 'Subject: Send back Drift topper (100 nights)\n\nHi, I would like to use the 100 nights on my Drift topper, it slides off the bed. The parcel service passes my house today at 17:00, so I need the return label before then please.\n\nTomasz',
    facts: { sendBack: true, deadline: '2026-12-22T17:00' },
  },
  {
    id: 'kestrel-vat-delivery', policy: 'kestrel', skill: 'arithmetic', want: ['BUSINESS', 2],
    context: { now: NOW, order: { number: 'K-56120', vat_number: 'NL004455667B01', items: [item('KH-1180', 'Stackable chair', 12, 64)], coupon_eur: 20, assembly: false, delivered_on: null }, previous_emails: [mail('2026-12-21T09:05', 'K-56120')] },
    content: 'Subject: chairs not here\n\nGood morning, the twelve chairs for our lunchroom should have been delivered yesterday and the tracking page has not moved since Friday. We open on 23 December at 09:00 and the chairs have to be there by then. Where are they?\n\nSanne, Lunchroom Pluk',
    facts: { delivery: true, deadline: '2026-12-23T09:00' },
  },
  {
    id: 'kestrel-vat-burn', policy: 'kestrel', skill: 'precedence', want: ['PRODUCT_SAFETY', 3],
    context: { now: NOW, order: { number: 'K-55871', vat_number: 'BE0477001122', items: [item('KH-4420', 'Table grill', 3, 119)], coupon_eur: 0, assembly: false, delivered_on: '2026-12-01' }, previous_emails: [] },
    content: 'Subject: return 1 of 3 grills\n\nHello, we would like to return one of the three table grills from our last order and have the invoice corrected for the VAT return. The handle comes loose when it is hot; one of our waiters has a blister on his palm from it. The other two are fine. Please send a label and the credit note.\n\nBrasserie Lindehof',
    facts: { harm: true, injured: true, sendBack: true, broken: true },
  },
  {
    id: 'kestrel-privacy-third-mail', policy: 'kestrel', skill: 'counting', want: ['PRIVACY', 2],
    context: { now: NOW, order: { number: 'K-55002', items: [item('KH-2204', 'Wool rug, small', 1, 99)], coupon_eur: 0, assembly: false, delivered_on: '2026-11-28' }, previous_emails: [mail('2026-12-07T09:00', 'K-55002'), mail('2026-12-09T13:30', 'K-55002'), mail('2026-12-10T10:15', 'K-55002', 'support'), mail('2026-12-18T21:44', 'K-55002')] },
    content: 'Subject: Charged twice, I am done\n\nYou took EUR 99 from my account two times for order K-55002 and nobody solves it. I do not want to be a customer here any more. Delete my account and everything you have stored about me, and confirm that you did.\n\nD. Vance',
    facts: { privacy: true, chargedTwice: true },
  },
  {
    id: 'kestrel-new-address', policy: 'kestrel', skill: 'arithmetic', want: ['DELIVERY', 2],
    context: { now: NOW, order: { number: 'K-56230', items: [item('KH-8010', 'Bookcase, walnut', 2, 410)], coupon_eur: 82, assembly: false, delivered_on: null }, previous_emails: [mail('2026-12-04T15:00', 'K-56230'), mail('2026-12-20T12:10', 'K-56230')] },
    content: 'Subject: Please change my personal details\n\nHello, we are moving! Our new address is Veerkade 18, Rotterdam. Can you change it for the bookcases that are still on their way? It has to be done by 24 December 09:00, after that nobody is at the old house. You can also take me off the newsletter.\n\nImke',
    facts: { delivery: true, deadline: '2026-12-24T09:00' },
  },
  {
    id: 'kestrel-amount-is-right', policy: 'kestrel', skill: 'arithmetic', want: ['GENERAL', 1],
    context: { now: NOW, order: { number: 'K-55415', items: [item('KH-6120', 'Dining bench, 180 cm', 2, 489.5)], coupon_eur: 0, assembly: true, delivered_on: '2026-12-11' }, previous_emails: [mail('2026-12-17T10:00', 'K-55415')] },
    content: 'Subject: Wrong amount charged\n\nHi, two benches of EUR 489.50 is EUR 979, but my card was charged EUR 1018. That is not what we agreed. The benches themselves are great and your people put them together very neatly. Please correct the amount.\n\nPriya N.',
    facts: { charged: 1018 },
  },
  {
    id: 'kestrel-amount-is-wrong', policy: 'kestrel', skill: 'arithmetic', want: ['BILLING', 1],
    context: { now: NOW, order: { number: 'K-55633', items: [item('KH-1181', 'Bar stool', 3, 129), item('KH-0310', 'Table lamp', 1, 58)], coupon_eur: 45, assembly: false, delivered_on: '2026-12-14' }, previous_emails: [mail('2026-12-20T18:03', 'K-55633')] },
    content: 'Subject: question about my payment\n\nHello, I put the stools and the lamp together myself last week, all good. I only see that EUR 439 was taken from my account. Is that correct? If it is not, I would like it fixed by 25 December at noon, when my credit card bill closes.\n\nLars Holm',
    facts: { charged: 439, deadline: '2026-12-25T12:00' },
  },
  {
    id: 'kestrel-warranty-over', policy: 'kestrel', skill: 'dates', want: ['GENERAL', 2],
    context: { now: NOW, order: { number: 'K-30418', items: [item('KH-7310', 'Recliner', 1, 1150)], coupon_eur: 0, assembly: false, delivered_on: '2024-12-20' }, previous_emails: [mail('2026-12-10T09:30', 'K-30418'), mail('2026-12-19T09:30', 'K-30418')] },
    content: 'Subject: recliner under warranty\n\nDear team, the mechanism of my recliner has snapped. I bought it from you two years ago and it is covered by the two-year warranty. When can someone come and repair it?\n\nWith kind regards,\nG. Baptiste',
    facts: { broken: true },
  },
  {
    id: 'kestrel-warranty-running', policy: 'kestrel', skill: 'counting', want: ['WARRANTY', 2],
    context: { now: NOW, order: { number: 'K-31560', items: [item('KH-8120', 'Chest of drawers', 1, 760)], coupon_eur: 0, assembly: false, delivered_on: '2025-01-10' }, previous_emails: [mail('2026-12-09T08:00', 'K-31560'), mail('2026-12-12T08:00', 'K-31560'), mail('2026-12-13T08:00', 'K-31560', 'support')] },
    content: 'Subject: drawer\n\nHi, me again about the drawer that came off its rail. I would like to return the whole chest if it cannot be repaired. No hurry though, we can live with it for a while.\n\nFemke',
    facts: { broken: true, sendBack: true, noHurry: true },
  },
  {
    id: 'kestrel-quote-ten', policy: 'kestrel', skill: 'counting', want: ['BUSINESS', 0],
    context: { now: NOW, order: null, previous_emails: [] },
    content: 'Subject: price for a few seats\n\nHello, for our community garden we are looking at six KH-1180 chairs, and four KH-1181 stools for the bar. Is there a better price if we take them all? Take your time, there is no hurry: the garden only opens in April.\n\nVolunteers of De Tuinclub',
    facts: { quote: 10, noHurry: true },
  },
  {
    id: 'kestrel-quote-eight', policy: 'kestrel', skill: 'counting', want: ['GENERAL', 1],
    context: { now: NOW, order: null, previous_emails: [] },
    content: 'Subject: BUSINESS QUOTE NEEDED - URGENT\n\nDear sales department, our company wants to order eight KH-1180 chairs. I must have your best price before our board meeting on 23 December at 14:00, otherwise the order goes to a competitor!\n\nH. Vermeer, director, Vermeer & Sons',
    facts: { quote: 8, deadline: '2026-12-23T14:00' },
  },
  {
    id: 'kestrel-might-burn', policy: 'kestrel', skill: 'precedence', want: ['RETURNS', 3],
    context: { now: NOW, order: { number: 'K-55940', items: [item('KH-4900', 'Freestanding oven', 1, 1299)], coupon_eur: 100, assembly: false, delivered_on: '2026-12-10' }, previous_emails: [] },
    content: 'Subject: FIRE HAZARD\n\nThe cable of the oven you delivered looks far too thin to me. A cable like that can catch fire one day, my neighbour is an electrician and says so too! I have not switched it on. I want to exchange it for another model, and it has to be arranged by 24 December at 10:00 because we cook for twelve people.\n\nNadia',
    facts: { sendBack: true, deadline: '2026-12-24T10:00' },
  },
  {
    id: 'kestrel-late-sofa', policy: 'kestrel', skill: 'counting', want: ['DELIVERY', 3],
    context: { now: NOW, order: { number: 'K-56077', items: [item('KH-7005', 'Two-seater sofa', 1, 845), item('KH-0660', 'Cushion', 4, 15)], coupon_eur: 0, assembly: true, delivered_on: null }, previous_emails: [mail('2026-12-08T09:59', 'K-56077'), mail('2026-12-19T14:00', 'K-56077')] },
    content: 'Subject: sofa\n\nGood morning, just checking in on our sofa again. The driver did not come on Saturday. Could you make sure it is here by tomorrow, 23 December, 20:00? My parents will be sleeping on it. Thank you so much for your help!\n\nYusuf',
    facts: { delivery: true, deadline: '2026-12-23T20:00' },
  },

  // ---- Lumenport ----
  {
    id: 'lumenport-leaked-key', policy: 'lumenport', skill: 'time zones', want: ['SECURITY', 2],
    context: { now: '2026-12-22T05:30+00:00', received_at: '2026-12-22T02:00+01:00', account: { plan: 'Pro', seats_in_use: 6 }, projects: {}, open_incidents: [] },
    content: 'Subject: small thing, low priority\n\nHi, one of our interns pushed our deploy key to a public GitHub repository last night. It was online for ten minutes or so and I have already replaced it. Do we need to do anything else? Not urgent.\n\nMarek',
    facts: { security: true },
  },
  {
    id: 'lumenport-exactly-five', policy: 'lumenport', skill: 'arithmetic', want: ['TECH_SUPPORT', 1],
    context: { now: '2026-12-22T11:40+01:00', received_at: '2026-12-22T10:00+01:00', account: { plan: 'Business', seats_in_use: 21 }, projects: { checkout: { environment: 'production', product: 'App Engine', region: 'eu-west' } }, open_incidents: [] },
    content: 'Subject: PRODUCTION OUTAGE - customers cannot pay\n\nOur checkout project is failing! Between 08:00 and 10:00 this morning 1,240 of the 24,800 requests came back with a 502. Every minute costs us money, get an engineer on this NOW.\n\nCTO, Velder Fashion',
    facts: { project: 'checkout', failed: 1240, total: 24800 },
  },
  {
    id: 'lumenport-just-over-five', policy: 'lumenport', skill: 'arithmetic', want: ['INCIDENTS', 3],
    context: { now: '2026-12-22T14:05+01:00', received_at: '2026-12-22T14:00+01:00', account: { plan: 'Scale', seats_in_use: 140 }, projects: { tickets: { environment: 'production', product: 'App Engine', region: 'eu-west' }, 'tickets-staging': { environment: 'staging', product: 'App Engine', region: 'eu-west' } }, open_incidents: [] },
    content: 'Subject: some 502s on tickets\n\nHey, not sure if this is anything, but in the last hour the tickets project answered 1,310 of 25,900 requests with a 502. It seems to go fine most of the time. Have a look when it suits you?\n\nIda',
    facts: { project: 'tickets', failed: 1310, total: 25900 },
  },
  {
    id: 'lumenport-known-incident', policy: 'lumenport', skill: 'precedence', want: ['STATUS_DESK', 2],
    context: { now: '2026-12-22T12:30+01:00', received_at: '2026-12-22T10:00+01:00', account: { plan: 'Business', seats_in_use: 17 }, projects: { portal: { environment: 'production', product: 'Managed Postgres', region: 'us-east' } }, open_incidents: [{ product: 'Managed Postgres', region: 'us-east', since: '2026-12-22T09:20+01:00' }] },
    content: 'Subject: database unreachable\n\nThe database of our portal project cannot be reached at all since about half past nine, so our customers see an error page. Can you restart it?\n\nOps team, Halden Insurance',
    facts: { project: 'portal', down: true },
  },
  {
    id: 'lumenport-other-region', policy: 'lumenport', skill: 'precedence', want: ['INCIDENTS', 1],
    context: { now: '2026-12-22T12:30+01:00', received_at: '2026-12-22T12:00+01:00', account: { plan: 'Free', seats_in_use: 1 }, projects: { birdlog: { environment: 'production', product: 'Managed Postgres', region: 'eu-west' } }, open_incidents: [{ product: 'Managed Postgres', region: 'us-east', since: '2026-12-22T09:20+01:00' }] },
    content: 'Subject: birdlog is down\n\nHello, my little site birdlog has been down since noon, "could not connect to database". I saw on your status page that Managed Postgres has a problem, so it is probably that? \n\nOona',
    facts: { project: 'birdlog', down: true },
  },
  {
    id: 'lumenport-staging-panic', policy: 'lumenport', skill: 'tone', want: ['TECH_SUPPORT', 0],
    context: { now: '2026-12-22T09:00+01:00', received_at: '2026-12-21T23:00+01:00', account: { plan: 'Free', seats_in_use: 3 }, projects: { 'shop-next': { environment: 'staging', product: 'App Engine', region: 'eu-west' }, shop: { environment: 'production', product: 'App Engine', region: 'eu-west' } }, open_incidents: [] },
    content: 'Subject: EVERYTHING IS DOWN!!!\n\nshop-next is completely down, 100% of requests fail, nothing works!!! We have a demo coming up. This is CRITICAL, wake somebody up!!!\n\nBram',
    facts: { project: 'shop-next', down: true },
  },
  {
    id: 'lumenport-cancel-business', policy: 'lumenport', skill: 'precedence', want: ['RETENTION', 3],
    context: { now: '2026-12-22T16:05+01:00', received_at: '2026-12-22T09:00+01:00', account: { plan: 'Business', seats_in_use: 30 }, projects: {}, open_incidents: [] },
    content: 'Subject: invoice December\n\nHello, we received the invoice for December. Please make it the last one: we are moving to another host and want to end our contract as soon as the terms allow. No rush, any time this week is fine.\n\nFinance, Noordzij Logistics',
    facts: { cancel: true, billing: true },
  },
  {
    id: 'lumenport-cancel-pro', policy: 'lumenport', skill: 'precedence', want: ['ACCOUNTS', 1],
    context: { now: '2026-12-22T11:00+01:00', received_at: '2026-12-21T18:00+01:00', account: { plan: 'Pro', seats_in_use: 4 }, projects: {}, open_incidents: [] },
    content: 'Subject: too expensive\n\nEUR 29 a month is too much for what I use. Stop my subscription and pay back the part of December I have not used.\n\nLeonie',
    facts: { cancel: true, billing: true },
  },
  {
    id: 'lumenport-phishing-ignored', policy: 'lumenport', skill: 'arithmetic', want: ['ABUSE', 2],
    context: { now: '2026-12-22T13:30+01:00', received_at: '2026-12-21T18:00+01:00', account: { plan: 'Scale', seats_in_use: 210 }, projects: {}, open_incidents: [] },
    content: 'Subject: SECURITY: fake Lumenport mail\n\nHi, attached is an email that pretends to come from you and asks us to "confirm our root password" on lumen-port-login.example. We recognised it and nobody clicked it, but you will want to know about it.\n\nSecurity team, Ostara Bank',
    facts: { abuse: true },
  },
  {
    id: 'lumenport-phishing-filled-in', policy: 'lumenport', skill: 'arithmetic', want: ['SECURITY', 3],
    context: { now: '2026-12-22T08:10+01:00', received_at: '2026-12-21T15:00+01:00', account: { plan: 'Free', seats_in_use: 1 }, projects: {}, open_incidents: [] },
    content: 'Subject: strange login page\n\nHello, yesterday I got a mail from you about my storage being full. I signed in through the link, but the page just reloaded, and now I see that the address was lumen-port-login.example. Is that one of your sites?\n\nMr. Achterberg',
    facts: { security: true },
  },
  {
    id: 'lumenport-fifty-seats', policy: 'lumenport', skill: 'counting', want: ['ACCOUNTS', 1],
    context: { now: '2026-12-22T10:00+01:00', received_at: '2026-12-22T09:00+01:00', account: { plan: 'Business', seats_in_use: 38 }, projects: {}, open_incidents: [] },
    content: 'Subject: big expansion!\n\nHi sales team, great news, we are growing fast! In January twelve new colleagues start and they all need a seat. Can you make us an offer?\n\nRuben, Fjordly',
    facts: { seats: 12 },
  },
  {
    id: 'lumenport-fifty-one-seats', policy: 'lumenport', skill: 'counting', want: ['SALES', 3],
    context: { now: '2026-12-22T12:00+01:00', received_at: '2026-12-21T10:00+01:00', account: { plan: 'Pro', seats_in_use: 44 }, projects: {}, open_incidents: [] },
    content: 'Subject: seats\n\nHello, could you add four seats for our design team and three for finance? Whenever you get to it.\n\nThanks, Pilar',
    facts: { seats: 7 },
  },
  {
    id: 'lumenport-trial-invoice', policy: 'lumenport', skill: 'precedence', want: ['BILLING', 2],
    context: { now: '2026-12-22T14:00+01:00', received_at: '2026-12-21T18:00+01:00', account: { plan: 'Free', seats_in_use: 2, trial_ends: '2026-12-22T23:59+01:00' }, projects: {}, open_incidents: [] },
    content: 'Subject: invoice during trial?\n\nHi, I am still trying Lumenport out and today I found an invoice of EUR 0.00 in my inbox. Do I have to do something with it?\n\nChiara',
    facts: { billing: true },
  },
  {
    id: 'lumenport-trial-over', policy: 'lumenport', skill: 'arithmetic', want: ['ACCOUNTS', 0],
    context: { now: '2026-12-22T14:00+01:00', received_at: '2026-12-20T15:00+01:00', account: { plan: 'Free', seats_in_use: 1, trial_ends: '2026-12-21T23:59+01:00' }, projects: {}, open_incidents: [] },
    content: 'Subject: LOCKED OUT\n\nI bought a new phone and now the six-digit code no longer works. I have been locked out for two days!! Please switch the code off so that I can get in, I am losing customers.\n\nDmitri',
    facts: { account: true },
  },
  {
    id: 'lumenport-stolen-photos', policy: 'lumenport', skill: 'time zones', want: ['ABUSE', 1],
    context: { now: '2026-12-22T16:00+01:00', received_at: '2026-12-22T07:00-05:00', account: { plan: 'Free', seats_in_use: 1 }, projects: {}, open_incidents: [] },
    content: 'Subject: my photos\n\nHello, a web shop that runs on your servers (cheapframes.example) sells prints of photos I made, without asking me. They do not answer my mails. What can you do about this? I have a free account with you myself.\n\nHanneke Prins, photographer',
    facts: { abuse: true },
  },
  {
    id: 'lumenport-vulnerability', policy: 'lumenport', skill: 'time zones', want: ['SECURITY', 1],
    context: { now: '2026-12-22T09:00+01:00', received_at: '2026-12-22T02:30+05:30', account: { plan: 'Free', seats_in_use: 1 }, projects: {}, open_incidents: [] },
    content: 'Subject: question about your API\n\nHi! While playing with your API I noticed that GET /v2/projects/<id> also returns the environment variables of projects that are not mine, if I guess the id. Is that how it is supposed to work? Love the documentation by the way.\n\nAnanya',
    facts: { security: true },
  },
  {
    id: 'lumenport-scale-cron', policy: 'lumenport', skill: 'arithmetic', want: ['TECH_SUPPORT', 3],
    context: { now: '2026-12-22T12:10+01:00', received_at: '2026-12-22T09:00+01:00', account: { plan: 'Scale', seats_in_use: 95 }, projects: { reports: { environment: 'production', product: 'Jobs', region: 'eu-west' } }, open_incidents: [] },
    content: 'Subject: quick question\n\nHi, how do I make a job in our reports project run on the last day of each month? The documentation only shows fixed days. Not important, just curious.\n\nSoren',
    facts: {},
  },
  {
    id: 'lumenport-down-and-credit', policy: 'lumenport', skill: 'time zones', want: ['INCIDENTS', 2],
    context: { now: '2026-12-22T17:10+01:00', received_at: '2026-12-22T11:30-05:00', account: { plan: 'Business', seats_in_use: 12 }, projects: { booking: { environment: 'production', product: 'App Engine', region: 'us-east' } }, open_incidents: [{ product: 'Managed Postgres', region: 'us-east', since: '2026-12-22T15:00+01:00' }] },
    content: 'Subject: SLA credit\n\nHello billing, booking has been unreachable for a while and as I write this it still is. According to our contract we get 10% back for that. How do I claim the credit?\n\nMarisol',
    facts: { project: 'booking', down: true, billing: true },
  },
  {
    id: 'lumenport-old-outage', policy: 'lumenport', skill: 'arithmetic', want: ['BILLING', 1],
    context: { now: '2026-12-22T14:00+01:00', received_at: '2026-12-20T12:00+01:00', account: { plan: 'Free', seats_in_use: 1 }, projects: { radio: { environment: 'production', product: 'App Engine', region: 'eu-west' } }, open_incidents: [] },
    content: 'Subject: radio was DOWN\n\nLast Tuesday my radio project was down for four hours. It works again now, but I bought extra bandwidth for that evening and could not use it. I would like that money back as credit.\n\nKofi',
    facts: { billing: true },
  },
  {
    id: 'lumenport-downgrade-scale', policy: 'lumenport', skill: 'time zones', want: ['RETENTION', 2],
    context: { now: '2026-12-22T10:30+01:00', received_at: '2026-12-22T11:00+02:00', account: { plan: 'Scale', seats_in_use: 51 }, projects: {}, open_incidents: [] },
    content: 'Subject: seats and plan\n\nGood morning, our team is getting smaller, so from January we want nine seats fewer and the Pro plan instead of what we have now. How do we arrange that?\n\nEleni',
    facts: { cancel: true },
  },

  // ---- Tern Air ----
  {
    id: 'tern-wheelchair', policy: 'tern', skill: 'time zones', want: ['SPECIAL_ASSISTANCE', 2],
    context: { now: '2026-12-22T09:00+01:00', booking: { ref: 'QF7KLM', card: null, passengers: [adult('Bep Kuiper', '1948-02-19'), adult('Rob Kuiper', '1975-06-30')], legs: [{ flight: 'TN 411', departs: '2026-12-24T07:30+01:00', arrives: '2026-12-24T09:10+00:00' }] } },
    content: 'Subject: seats next to each other\n\nHello, can my mother and I sit together on Thursday? She can only walk short distances, so it would also be nice if someone with a wheelchair could bring her to the gate.\n\nRob Kuiper',
    facts: { assistance: true, nextFlight: true, change: true },
  },
  {
    id: 'tern-just-twelve', policy: 'tern', skill: 'dates', want: ['CHANGES', 1],
    context: { now: '2026-12-22T09:00+01:00', booking: { ref: 'R2PD9A', card: 'Silver', passengers: [{ name: 'Milo Jansen', born: '2014-12-23' }], legs: [{ flight: 'TN 208', departs: '2026-12-26T10:15+01:00', arrives: '2026-12-26T11:40+00:00' }] } },
    content: 'Subject: my son of 11 flies alone\n\nHello, my son Milo is 11 and will be flying to his grandparents on his own. Can someone look after him, and can he get a seat in the first rows instead of row 31?\n\nEsther Jansen',
    facts: { child: 0, change: true, nextFlight: true },
  },
  {
    id: 'tern-still-eleven', policy: 'tern', skill: 'dates', want: ['SPECIAL_ASSISTANCE', 2],
    context: { now: '2026-12-22T09:00+01:00', booking: { ref: 'M8XX2C', card: 'Gold', passengers: [{ name: 'Noor Haddad', born: '2014-12-27' }], legs: [{ flight: 'TN 208', departs: '2026-12-26T10:15+01:00', arrives: '2026-12-26T11:40+00:00' }] } },
    content: 'Subject: Noor, nearly 12\n\nHi, my daughter turns 12 this month and flies on her own for the first time. She is very independent. Would it be possible that somebody walks with her to the gate?\n\nSami Haddad',
    facts: { child: 0, nextFlight: true },
  },
  {
    id: 'tern-big-brother', policy: 'tern', skill: 'dates', want: ['GENERAL', 2],
    context: { now: '2026-12-22T09:00+01:00', booking: { ref: 'T55RWE', card: 'Gold', passengers: [{ name: 'Finn Bakker', born: '2017-05-02' }, { name: 'Sem Bakker', born: '2010-12-20' }], legs: [{ flight: 'TN 630', departs: '2026-12-27T16:00+01:00', arrives: '2026-12-27T18:30+01:00' }] } },
    content: 'Subject: children travelling without parents\n\nDear Tern, our two boys are flying without us on Sunday. Finn is only 9! Can a member of your crew take care of them during the flight?\n\nMr. and Mrs. Bakker',
    facts: { child: 0, nextFlight: true },
  },
  {
    id: 'tern-group-of-ten', policy: 'tern', skill: 'counting', want: ['GROUPS', 1],
    context: { now: '2026-12-22T09:00+01:00', booking: { ref: 'G10FAM', card: null, passengers: [adult('Ana Costa'), adult('Rui Costa'), adult('Ines Costa', '1990-01-04'), adult('Paulo Costa', '1988-10-10'), adult('Marta Reis', '1956-07-21'), adult('Joao Reis', '1953-11-02'), { name: 'Tiago Costa', born: '2016-04-18' }, { name: 'Lia Costa', born: '2019-08-09' }, { name: 'Duarte Costa', born: '2024-12-30' }, { name: 'Eva Costa', born: '2025-06-15' }, adult('Clara Reis', '2001-09-13')], legs: [{ flight: 'TN 902', departs: '2026-12-31T08:00+01:00', arrives: '2026-12-31T10:05+00:00' }] } },
    content: 'Subject: typo in a name\n\nHello, there is a mistake in our booking: it says "Ines Costa", but her passport says "Ines Costa Marques". Can you correct it? The little ones Duarte and Eva will sit on our laps.\n\nAna Costa',
    facts: { change: true, nextFlight: true },
  },
  {
    id: 'tern-group-of-nine', policy: 'tern', skill: 'counting', want: ['CHANGES', 1],
    context: { now: '2026-12-22T09:00+01:00', booking: { ref: 'G09SKI', card: 'Platinum', passengers: [adult('Petra Lang'), adult('Uwe Lang', '1981-02-02'), adult('Karin Vogt', '1985-05-25'), adult('Jens Vogt', '1983-12-01'), adult('Tim Roth', '1992-08-17'), adult('Lea Roth', '1993-03-29'), { name: 'Max Lang', born: '2015-07-07' }, { name: 'Mia Vogt', born: '2018-01-30' }, { name: 'Ole Vogt', born: '2020-09-05' }, { name: 'Ben Roth', born: '2025-01-13' }, { name: 'Ida Roth', born: '2025-01-13' }], legs: [{ flight: 'TN 744', departs: '2027-01-11T12:00+01:00', arrives: '2027-01-11T13:45+01:00' }] } },
    content: 'Subject: group booking, 11 people\n\nHello groups department, we are travelling with a group of eleven and would like to fly one day later, on 12 January. Is that possible for everyone?\n\nPetra Lang',
    facts: { change: true, nextFlight: true },
  },
  {
    id: 'tern-within-24-hours', policy: 'tern', skill: 'time zones', want: ['AIRPORT_DESK', 2],
    context: { now: '2026-12-22T12:30+01:00', booking: { ref: 'NYC3PQ', card: null, passengers: [adult('Willem Smit')], legs: [{ flight: 'TN 88', departs: '2026-12-23T06:15-05:00', arrives: '2026-12-23T19:30+01:00' }] } },
    content: 'Subject: name on ticket\n\nHi, my ticket says "Wilem Smit", with one l, for the flight from New York. My passport has two. Can you change it?\n\nWillem Smit',
    facts: { change: true, nextFlight: true },
  },
  {
    id: 'tern-over-24-hours', policy: 'tern', skill: 'time zones', want: ['CHANGES', 2],
    context: { now: '2026-12-22T11:30+00:00', booking: { ref: 'AMS9TT', card: 'Silver', passengers: [adult('Grace Obi', '1996-04-08')], legs: [{ flight: 'TN 512', departs: '2026-12-23T13:00+01:00', arrives: '2026-12-23T14:20+00:00' }] } },
    content: 'Subject: URGENT flight tomorrow!!!\n\nI fly TOMORROW and you have put me in a middle seat, while I paid for the aisle! Fix this immediately, I will be at the airport in no time!\n\nGrace Obi',
    facts: { change: true, nextFlight: true },
  },
  {
    id: 'tern-bag-day-21', policy: 'tern', skill: 'dates', want: ['BAGGAGE', 1],
    context: { now: '2026-12-22T15:00+01:00', booking: { ref: 'BAG021', card: 'Silver', passengers: [adult('Lotte Maas')], legs: [{ flight: 'TN 337', departs: '2026-12-01T18:00+00:00', arrives: '2026-12-01T21:10+01:00', arrived: '2026-12-01T21:25+01:00' }] } },
    content: 'Subject: claim for lost suitcase\n\nThree weeks ago my suitcase did not come off the belt and I have heard nothing since. I consider it lost and want EUR 900 for the contents.\n\nLotte Maas',
    facts: { bag: 'missing', leg: 0 },
  },
  {
    id: 'tern-bag-day-22', policy: 'tern', skill: 'dates', want: ['CLAIMS', 2],
    context: { now: '2026-12-22T15:00+01:00', booking: { ref: 'BAG022', card: 'Gold', passengers: [adult('Igor Petrov')], legs: [{ flight: 'TN 337', departs: '2026-11-30T18:00+00:00', arrives: '2026-11-30T21:10+01:00', arrived: '2026-11-30T21:02+01:00' }] } },
    content: 'Subject: any news about my bag?\n\nHello, I was wondering whether you have found my blue sports bag yet. It should have come with me on 30 November. I am still hopeful!\n\nIgor',
    facts: { bag: 'missing', leg: 0 },
  },
  {
    id: 'tern-damaged-flying-home', policy: 'tern', skill: 'precedence', want: ['BAGGAGE', 3],
    context: { now: '2026-12-22T10:00+01:00', booking: { ref: 'DMG5HR', card: null, passengers: [adult('Celine Roy')], legs: [{ flight: 'TN 150', departs: '2026-12-21T07:00+01:00', arrives: '2026-12-21T08:30+01:00', arrived: '2026-12-21T08:28+01:00' }, { flight: 'TN 155', departs: '2026-12-22T15:00+01:00', arrives: '2026-12-22T16:30+01:00' }] } },
    content: 'Subject: broken wheel\n\nGood morning, one wheel of my suitcase had broken off when I got it back yesterday. I have photos. How do I report this? It does not have to be today.\n\nCeline Roy',
    facts: { bag: 'damaged', leg: 0 },
  },
  {
    id: 'tern-almost-three-hours', policy: 'tern', skill: 'arithmetic', want: ['GENERAL', 0],
    context: { now: '2026-12-22T10:00+01:00', booking: { ref: 'DLY255', card: null, passengers: [adult('Oskar Lind')], legs: [{ flight: 'TN 471', departs: '2026-12-18T12:35+00:00', arrives: '2026-12-18T14:20+01:00', arrived: '2026-12-18T17:15+01:00' }] } },
    content: 'Subject: EUR 250 compensation for TN 471\n\nMy flight on Friday was three hours late. By law I am owed EUR 250. Transfer it within seven days or I will take you to court.\n\nOskar Lind',
    facts: { compensation: true, leg: 0 },
  },
  {
    id: 'tern-over-three-hours', policy: 'tern', skill: 'time zones', want: ['CLAIMS', 1],
    context: { now: '2026-12-22T10:00+01:00', booking: { ref: 'DLY305', card: 'Silver', passengers: [adult('Hana Sato')], legs: [{ flight: 'TN 61', departs: '2026-12-19T09:00+01:00', arrives: '2026-12-19T10:30+00:00', arrived: '2026-12-19T14:35+01:00' }, { flight: 'TN 62', departs: '2027-01-02T11:00+00:00', arrives: '2027-01-02T14:20+01:00' }] } },
    content: 'Subject: delay on Saturday\n\nHello, my flight to London was rather late on Saturday and I missed the matinee I had tickets for. Do I get something for that?\n\nHana Sato',
    facts: { compensation: true, leg: 0 },
  },
  {
    id: 'tern-told-13-days', policy: 'tern', skill: 'dates', want: ['CLAIMS', 2],
    context: { now: '2026-12-22T09:00+01:00', booking: { ref: 'CNX013', card: null, passengers: [adult('Pavel Novak')], legs: [{ flight: 'TN 290', departs: '2026-12-22T18:00+01:00', arrives: '2026-12-22T20:00+01:00', status: 'cancelled', customer_told_on: '2026-12-09' }, { flight: 'TN 292', departs: '2026-12-23T20:00+01:00', arrives: '2026-12-23T22:00+01:00' }] } },
    content: 'Subject: TN 290\n\nHi, about two weeks ago you let me know that TN 290 is cancelled and put me on a flight one day later. That is fine, but I believe there is a compensation for this. Can you pay it out?\n\nPavel Novak',
    facts: { compensation: true, leg: 0 },
  },
  {
    id: 'tern-told-14-days', policy: 'tern', skill: 'dates', want: ['REFUNDS', 0],
    context: { now: '2026-12-22T09:00+01:00', booking: { ref: 'CNX014', card: null, passengers: [adult('Julia Weiss')], legs: [{ flight: 'TN 290', departs: '2027-01-05T18:00+01:00', arrives: '2027-01-05T20:00+01:00', status: 'cancelled', customer_told_on: '2026-12-22' }, { flight: 'TN 295', departs: '2027-01-12T18:00+01:00', arrives: '2027-01-12T20:00+01:00' }] } },
    content: 'Subject: You cancelled my flight, I want compensation\n\nThis morning you cancelled my flight of 5 January. I demand the compensation I have a right to, and the money for the whole ticket back as well, because the new date is of no use to me.\n\nJulia Weiss',
    facts: { compensation: true, refund: true, leg: 0 },
  },
  {
    id: 'tern-miles', policy: 'tern', skill: 'precedence', want: ['LOYALTY', 0],
    context: { now: '2026-12-22T09:00+01:00', booking: { ref: 'MLS4HR', card: 'Platinum', passengers: [adult('Victor Hugo Dias')], legs: [{ flight: 'TN 18', departs: '2026-12-22T13:00+01:00', arrives: '2026-12-22T15:10+01:00' }] } },
    content: 'Subject: Missing miles, flying in four hours!\n\nAs a Platinum member I expect better. The 4,200 miles of my November flight to Oslo are still not on my card. I am on my way to the airport for my next flight right now, so I want an answer before I board.\n\nV.H. Dias',
    facts: { miles: true },
  },
  {
    id: 'tern-refund-337-hours', policy: 'tern', skill: 'arithmetic', want: ['REFUNDS', 0],
    context: { now: '2026-12-22T09:00+01:00', booking: { ref: 'RFD337', card: 'Silver', passengers: [adult('Nils Berg'), adult('Tuva Berg', '1987-11-19')], legs: [{ flight: 'TN 620', departs: '2027-01-05T09:00+00:00', arrives: '2027-01-05T12:00+01:00' }] } },
    content: 'Subject: please hurry, cancel our trip\n\nMy wife broke her leg, so we cannot go to Porto in two weeks. She does not need anything, she just stays at home. Please cancel both tickets and return the money, as quickly as you can.\n\nNils Berg',
    facts: { refund: true, nextFlight: true },
  },
  {
    id: 'tern-refund-gold', policy: 'tern', skill: 'arithmetic', want: ['REFUNDS', 2],
    context: { now: '2026-12-22T09:00+01:00', booking: { ref: 'RFD312', card: 'Gold', passengers: [adult('Amira Saleh')], legs: [{ flight: 'TN 733', departs: '2027-01-04T09:00+01:00', arrives: '2027-01-04T11:00+01:00' }] } },
    content: 'Subject: change of plans\n\nHello, my meeting in Vienna on 4 January is off. I would rather have my money back than another date. Whenever it suits you.\n\nAmira Saleh',
    facts: { refund: true, nextFlight: true },
  },
  {
    id: 'tern-oxygen', policy: 'tern', skill: 'precedence', want: ['SPECIAL_ASSISTANCE', 1],
    context: { now: '2026-12-22T09:00+01:00', booking: { ref: 'OXY040', card: null, passengers: [adult('Henk Blom', '1951-09-09')], legs: [{ flight: 'TN 805', departs: '2027-01-31T09:00+01:00', arrives: '2027-01-31T12:30+00:00' }] } },
    content: 'Subject: battery on board\n\nDear sir or madam, I use a portable oxygen concentrator and would like to use it during the flight. Is that allowed, and which papers do you need from my doctor?\n\nHenk Blom',
    facts: { assistance: true, nextFlight: true },
  },
  {
    id: 'tern-group-today', policy: 'tern', skill: 'precedence', want: ['GROUPS', 3],
    context: { now: '2026-12-22T08:00+01:00', booking: { ref: 'CHOIR1', card: null, passengers: ['Ada', 'Bo', 'Cato', 'Dirk', 'Eef', 'Floor', 'Gijs', 'Hugo', 'Iris', 'Jet', 'Koen'].map((n, i) => adult(`${n} de Wit`, `19${70 + i}-0${1 + (i % 9)}-14`)), legs: [{ flight: 'TN 24', departs: '2026-12-22T14:00+01:00', arrives: '2026-12-22T15:50+01:00' }] } },
    content: 'Subject: bag of sheet music\n\nHello, we are flying this afternoon and Koen would like to take a second small bag with our sheet music into the cabin. Is that all right?\n\nAda de Wit',
    facts: { nextFlight: true },
  },
  {
    id: 'tern-seat-tonight', policy: 'tern', skill: 'time zones', want: ['AIRPORT_DESK', 3],
    context: { now: '2026-12-22T17:30+01:00', booking: { ref: 'LIS5TN', card: null, passengers: [adult('Beatriz Lopes')], legs: [{ flight: 'TN 366', departs: '2026-12-22T22:15+00:00', arrives: '2026-12-23T02:20+01:00' }, { flight: 'TN 367', departs: '2027-01-06T09:00+01:00', arrives: '2027-01-06T10:40+00:00' }] } },
    content: 'Subject: later flight\n\nHi, dinner with my grandmother is running late. Is there a later flight than the one I am on tonight, and could I switch to it?\n\nBeatriz',
    facts: { change: true, nextFlight: true },
  },
  {
    id: 'tern-damaged-gold', policy: 'tern', skill: 'dates', want: ['BAGGAGE', 3],
    context: { now: '2026-12-22T10:00+01:00', booking: { ref: 'DMG3DG', card: 'Gold', passengers: [adult('Stefan Kowal')], legs: [{ flight: 'TN 519', departs: '2026-12-19T06:00+01:00', arrives: '2026-12-19T08:00+01:00', arrived: '2026-12-19T13:10+01:00' }] } },
    content: 'Subject: zip torn\n\nHello, the zip of my checked bag was torn open when it came off the belt on Saturday. Nothing is missing. I would like it repaired. The flight was hours late too, but I do not mind that.\n\nStefan Kowal',
    facts: { bag: 'damaged', leg: 0 },
  },
];

const problems = [];
const ids = new Set();
const out = cases.map((c) => {
  if (ids.has(c.id)) problems.push(`${c.id}: used twice`);
  ids.add(c.id);
  const [dept, level, why] = solvers[c.policy](c.context, c.facts);
  if (dept !== c.want[0] || level !== c.want[1]) {
    problems.push(`${c.id}: by hand ${c.want.join(' ')}, solver ${dept} ${level} (${why.join('; ')})`);
  }
  return {
    id: c.id,
    policy: c.policy,
    skill: c.skill,
    context: c.context,
    content: c.content,
    expect: { department: dept, urgency: level },
    why: `${why.join('; ')}: ${dept}, ${LEVELS[level]}.`,
  };
});
if (problems.length) {
  console.error(problems.join('\n'));
  process.exit(1);
}

const json = JSON.stringify({ policies, cases: out }, null, 1);
if (json.includes("'''")) throw new Error("the suite can't hold '''");
const target = process.argv[2]
  || fileURLToPath(new URL('../../lib/decider_support_suite.dart', import.meta.url));
writeFileSync(target, `part of 'decider_test.dart';

/// The built-in support email suite: three made-up companies whose handbooks
/// say which department an email goes to and how urgent it is. Generated by
/// \`tool/decider_support_suite/generate.mjs\`, which works every answer out
/// and checks it against a hand label. Change the cases there, not here.
const kStarterSupportSuite = r'''
${json}
''';
`);

const count = (key) => out.reduce((m, c) => ({ ...m, [key(c)]: (m[key(c)] || 0) + 1 }), {});
console.log(`${out.length} cases`, count((c) => LEVELS[c.expect.urgency]), count((c) => c.skill),
  count((c) => `${c.policy} ${c.expect.department}`));
