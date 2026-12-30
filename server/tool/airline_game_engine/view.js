// What one airline may know when it decides. The page a model reads and the
// object an algorithm gets are both made from this, so neither knows more.
import {
  AIRCRAFT, BASES, HOME, HOURS_PER_WEEK, KINDS, MONTHS, QUARTERS, REBATE, ROUTES, SERVICE, WORLD_VERSION,
  flightCost, monthName, yearOf,
} from './world.js';
import { activeAt, baseAt, borrowLimit, debtOf, depositsOf, equityOf, fixedCosts, planAt } from './game.js';
import { eventsIn } from './luck.js';

const r2 = (n) => Math.round(n * 100) / 100;
const r3 = (n) => Math.round(n * 1000) / 1000;

/// `history` is what this airline ordered and wrote down before.
export function viewFor(game, seat, history = [], memory = null) {
  const a = game.airlines[seat];
  const { month, rules } = game;
  const fuel = game.chance.fuel[Math.max(0, month - 2)];
  const lastResults = game.last?.results[seat].routes ?? {};
  const flown = game.last?.flown ?? null;
  const own = game.log.map((row) => row.airlines[seat]).filter(Boolean);
  const routes = Object.values(ROUTES).map((r) => {
    const plan = planAt(a.routes[r.id], month);
    const last = lastResults[r.id];
    return {
      id: r.id, to: r.name, base: r.base, km: r.km, kind: r.kind, travellersPerYear: r.travellers,
      usualTicket: r.ticket, airportFee: r.fee, hours: r.hours,
      flightCost: Object.fromEntries(Object.keys(AIRCRAFT).map((t) => [t, flightCost(t, r.id, fuel)])),
      mine: plan && { type: plan.type, weekly: plan.weekly, ticket: plan.ticket },
      planned: (a.routes[r.id] ?? []).filter((p) => p.month > month),
      lastQuarter: last ? { passengers: Math.round(last.pax), load: r3(last.pax / Math.max(1, last.seats)), result: Math.round(last.result) } : null,
      // Timetables are public, exact prices are not.
      others: flown
        ? Object.entries(flown[r.id] ?? {}).filter(([s]) => Number(s) !== seat)
          .map(([s, p]) => ({ airline: game.airlines[s].name, type: p.type, weekly: p.weekly, ticketAbout: Math.round(p.ticket / 5) * 5 }))
        : [],
    };
  });
  return {
    version: WORLD_VERSION,
    airline: a.name, month, quarter: Math.ceil(month / 3), quarters: QUARTERS, months: MONTHS,
    calendarMonth: (month - 1) % 12 + 1, year: yearOf(month), airlines: game.airlines.length,
    cash: a.cash, deposits: depositsOf(a), debt: debtOf(a), equity: Math.round(equityOf(a, month)),
    fixedCosts: [0, 1, 2].map((i) => fixedCosts(game, a, Math.min(MONTHS, month + i))),
    canBorrow: borrowLimit(game, a), service: a.service, marketing: a.marketing,
    reputation: r3(a.reputation), awareness: r3(a.awareness), trainedFor: [...a.trained],
    lossesForTax: a.losses, passengersFromHomeThisYear: Math.round(a.yearDeparted),
    fuel: r3(fuel), events: month > 1 ? eventsIn(game.chance, month - 1).map((e) => e.kind) : [],
    leasePriceFactor: r3(game.rentIndex),
    bases: Object.entries(a.bases).map(([id, from]) => ({ id, readyFrom: from })),
    aircraft: a.fleet.map((p) => ({
      id: p.id, type: p.type, base: baseAt(p, month), how: p.how, arrived: activeAt(p, month) || p.arrives <= month, arrives: p.arrives,
      ...(p.how === 'lease' ? { rent: p.rent, deposit: p.deposit, contractEnds: p.contractEnds } : { value: p.value }),
      leaves: p.leaves, movingTo: p.moves?.to ?? null,
    })),
    loans: a.loans.map((l) => ({ id: l.id, left: l.left, rate: l.rate, payment: l.payment, aircraft: l.aircraft })),
    routes,
    months3: own.slice(-3).map((m) => ({ cash: m.cash, operating: m.operating, passengers: m.pax, load: r3(m.pax / Math.max(1, m.seats)) })),
    history: history.map((h) => ({ ...h })),
    otherAirlines: game.airlines.filter((x) => x.seat !== seat).map((x) => ({ name: x.name, bankruptSince: x.died })),
    rules: {
      ruleset: game.ruleset, ...Object.fromEntries(['depositMonths', 'leaseMonths', 'earlyReturnMonths', 'headOffice', 'baseCost', 'openBase', 'openRoute',
        'training', 'loanRate', 'aircraftLoanRate', 'maxLoan', 'maxOrders', 'maxWaiting', 'maxNewRoutes'].map((k) => [k, rules[k]])),
      hoursPerWeek: HOURS_PER_WEEK, home: HOME, bases: BASES, aircraft: AIRCRAFT, service: SERVICE, kinds: KINDS, rebate: REBATE,
    },
    memory,
  };
}

const n0 = (n) => Math.round(n).toLocaleString('en-US');
const pct = (n) => `${Math.round(n * 100)}%`;
export const ANSWER_FORMAT = `{"service": "budget | standard | premium", "marketing": 0, "open_base": "ATH", "close_base": "ATH",
 "orders": [{"type": "A320neo", "how": "lease | cash | financed", "count": 1, "base": "BRU"}],
 "cancel_orders": ["P7"],
 "moves": [{"aircraft": "P3", "to": "ATH"}],
 "fleet": [{"aircraft": "P1", "action": "end_lease | return_early | sell"}],
 "routes": [{"route": "BRU-MAD", "type": "A320neo", "weekly": 7, "ticket": 118.00, "month": 4}],
 "borrow": 0, "repay": [{"loan": "L1", "amount": 0}], "note": "..."}`;

/// The rules as text. `rules` and `aircraft` numbers come from the engine.
export function rulesText(v) {
  const r = v.rules;
  const event = r.ruleset === 'crisis'
    ? 'Expect hard times: at least one deep downturn and one long jump in the price of fuel will come. Nobody knows when.'
    : 'They come by chance, and nobody knows when.';
  const types = Object.entries(r.aircraft).map(([t, a]) => `${t}: ${a.seats} seats, rent ${n0(a.rent)} a month, crew and support ${n0(a.crew)} a month, price ${n0(a.price)}`);
  const services = Object.entries(r.service).map(([t, s]) => `${t}: extras ${s.extras} per passenger, service cost ${s.cost} per passenger, reputation moves towards ${s.reputation}`);
  const seasons = Object.entries(r.kinds).map(([k, x]) => `${k} (${pct(x.business)} business travellers): ${x.season.map((s) => s.toFixed(2)).join(' ')}`);
  return `YOUR OBJECTIVE
Make the value of your own airline at the end of month ${v.months} as high as you can. Nothing else counts.
Value = cash + lease deposits + 97% of the value of aircraft you own - loans.
If your cash is below zero at the end of a month, your airline is bankrupt. It stops for good and its value counts as zero. Deposits can't be used to pay bills.
There is no reward for doing better than the others or for making them do worse.

TIME
You decide once a quarter, at the beginning of months 1, 4, 7 and so on, and then three months are played. All airlines decide at the same time, and nobody sees what the others decide. Everything stays as it is until you change it.

TRAVELLERS
- Each route is one market with as many travellers in both directions. The airlines in this game share it with all other airlines, "the rest". The rest charges about the usual ticket, adds seats where it is very full and takes seats away where it is rather empty.
- You get a larger part of the travellers with more seats, a lower price (ticket + extras), better service, a better reputation and by being better known. Many small departures help a little. Business travellers look less at the price and more at service and reputation.
- If prices on a route fall on average, more people travel; if they rise, fewer do. How strongly travellers react is told to nobody. Those who find no seat choose somebody else or stay at home.
- All markets grow 2% a year and vary a little by chance. Seasons from January to December (1 = an average month):
${seasons.map((s) => `  ${s}`).join('\n')}
- Events hit all airlines alike: a downturn in demand, a jump in the price of fuel, a travel boom. ${event}

SERVICE (one level for the whole airline)
${services.map((s) => `- ${s}`).join('\n')}
Your reputation moves 10% of the way every month.

MARKETING: 0 to 500,000 a month for each base that is open. Awareness moves 20% of the way every month towards 0.50 + 0.40 x M / (M + 50,000 x the number of routes you fly), where M is what you spend a month.

AIRCRAFT
${types.map((s) => `- ${s}`).join('\n')}
- lease: arrives after 3 months. A deposit of ${r.depositMonths} monthly rents is paid at once and comes back when the aircraft leaves. The contract is for ${r.leaseMonths} months and then goes on for 12 months at a time. "end_lease" ends it at the end of the contract, and has to be said at least 3 months before. With "return_early" the aircraft is gone next month and you pay the rent for the months that are left, at most ${r.earlyReturnMonths}.
- An ordered lease that has not arrived can be cancelled ("cancel_orders"), and then its deposit is lost.
- cash: arrives after 6 months, and everything is paid at once. financed: arrives after 6 months, you pay 30% at once and the bank the rest when it arrives, a loan at ${(r.aircraftLoanRate * 100).toFixed(1)}% a year paid back in 60 monthly parts. An aircraft you own loses 6% of its value a year. "sell": gone next month for 97% of its value, and its loan is paid back at once.
- At most ${r.maxOrders} aircraft can be ordered in a quarter, and at most ${r.maxWaiting} can be on their way. Nothing can be ordered that would arrive after month ${v.months}.
- All airlines in this game lease from the same market. When they order more than 4 leases in a quarter together, new contracts get dearer for everybody. New contracts now cost ${v.leasePriceFactor.toFixed(2)} times the rents above. Contracts you have keep their rent.
- The first order of a type you have not had before costs ${n0(r.training)} for training.
- An aircraft that has arrived costs crew, support and rent every month, also when it stands still.
- Each aircraft can fly ${r.hoursPerWeek} hours a week. For each base and type, the flights (round trips a week x hours) must fit the aircraft that are there, in every month until the end. Flights for ordered aircraft can be planned in the same decision, with the month they arrive as "month".

ROUTES
- A new route costs ${n0(r.openRoute)} and begins next month at the earliest. At most ${r.maxNewRoutes} new routes in a quarter. On a route you fly, ticket, flights and type can change from this month on. Closing it (weekly 0) is possible from next month on.
- 1 to 28 round trips a week, with one type of aircraft. The ticket must be 0.55 to 2.2 times the usual ticket.
- Routes are flown by aircraft at the base their name begins with. Your home is ${r.home}. A base at ${Object.keys(r.bases).filter((b) => b !== r.home).join(' or ')} costs ${n0(r.openBase)} and is ready after 3 months. Aircraft can be ordered straight to it. Moving an aircraft costs 35,000 and happens next month.

OTHER MONEY
- For each passenger and flight you pay the airport fee in the route table and the service cost. 4% of all revenue goes to sales channels. Extras are paid by the passengers on top of the ticket.
- Every month: ${n0(r.headOffice)} for the head office and ${n0(r.baseCost)} for each open base.
- Every December ${r.home} airport pays money back for the passengers who left from there in that year: ${[...r.rebate].reverse().map(([least, each]) => `${each} each from ${n0(least)}`).join(', ')}.
- Tax: 25% of the year's profit, paid in December. Losses of earlier years are deducted first.
- "borrow": a loan without security at ${(r.loanRate * 100).toFixed(1)}% a year, paid back in 36 monthly parts. All such loans together can be at most 1.5 times your yearly operating profit, measured over the last 3 to 12 months, and at most ${n0(r.maxLoan)}.
- You can only pay with cash you have. A loan in the same decision counts as cash.`;
}

export function pageFor(v) {
  const flying = v.routes.filter((r) => r.mine || r.planned.length);
  const table = v.routes.map((r) => `${r.id} ${r.to} | ${r.km} km | ${r.kind} | ${n0(r.travellersPerYear)} | ${r.usualTicket} | ${r.airportFee} | ${r.hours.toFixed(2)} | ${Object.values(r.flightCost).map(n0).join(' | ')}`);
  const event = { downturn: 'a downturn in demand', fuelShock: 'a jump in the price of fuel', boom: 'a travel boom' };
  const gone = v.otherAirlines.filter((o) => o.bankruptSince);
  const lines = [
    `You run ${v.airline}, one of ${v.airlines} airlines that began at the same moment with the same money, the same aircraft and the same routes. The market is invented. A program calculates what happens.`,
    '', rulesText(v), '',
    'YOUR ANSWER',
    'One JSON object and nothing else. Leave out everything you do not want to change:',
    ANSWER_FORMAT,
    '- "month" is the month from which a route plan counts. Without it, it is the earliest possible one. New plans for a route replace what you had planned for it and has not begun. For a route you fly you can leave out what stays the same.',
    '- "note" is for yourself: why you decided this and what you want to remember. This page is all you know next time, so the note is your only memory. Its first 1,500 characters are kept, and no other airline sees it.',
    '- To change nothing, answer {"note": "..."}.',
    '- A decision counts as a whole. If anything in it is not possible, you are told what, and may answer once more. If that can\'t be used either, nothing changes this quarter and no note is kept.',
    '', 'ROUTES THAT CAN BE FLOWN (travellers a year in one direction; hours and cost for one round trip at today\'s price of fuel)',
    `route | distance | kind | travellers | usual ticket | airport fee | hours | ${Object.keys(v.rules.aircraft).map((t) => `cost ${t}`).join(' | ')}`,
    ...table, '',
    `NOW: THE BEGINNING OF MONTH ${v.month} OF ${v.months} (${monthName(v.month)}, year ${v.year}), quarter ${v.quarter} of ${v.quarters}`,
    `Cash ${n0(v.cash)}, lease deposits ${n0(v.deposits)}, loans ${n0(v.debt)}. Value now ${n0(v.equity)}.`,
    `Aircraft, crew, bases, head office, marketing and loans will cost ${v.fixedCosts.map(n0).join(', ')} in the next three months, before anybody has flown.`,
    `Service ${v.service}, marketing ${n0(v.marketing)} a month per base, reputation ${v.reputation.toFixed(2)}, awareness ${v.awareness.toFixed(2)}. You can borrow up to ${n0(v.canBorrow)}. Trained for: ${v.trainedFor.join(', ')}.`,
    `Passengers from ${v.rules.home} so far this year: ${n0(v.passengersFromHomeThisYear)}. Losses that will lower later taxes: ${n0(v.lossesForTax)}.`,
    `Fuel cost ${v.fuel.toFixed(2)} times the normal price last month. ${v.events.length ? `Going on: ${v.events.map((e) => event[e]).join(', ')}.` : 'No event was going on.'}`,
    `Your bases: ${v.bases.map((b) => b.id + (b.readyFrom > v.month ? ` (ready in month ${b.readyFrom})` : '')).join(', ')}.`,
    '', 'YOUR AIRCRAFT',
    ...v.aircraft.map((p) => `${p.id} ${p.type} ${p.base}, ${p.how === 'lease' ? `leased for ${n0(p.rent)} a month until the end of month ${p.contractEnds}` : `yours, worth ${n0(p.value)}`}${p.arrives > v.month ? `, arrives in month ${p.arrives}` : ''}${p.leaves ? `, leaves at the beginning of month ${p.leaves}` : ''}${p.movingTo ? `, moving to ${p.movingTo}` : ''}`),
    ...(v.loans.length ? ['', 'YOUR LOANS', ...v.loans.map((l) => `${l.id}: ${n0(l.left)} left at ${(l.rate * 100).toFixed(1)}%, ${n0(l.payment)} a month${l.aircraft ? `, for ${l.aircraft}` : ''}`)] : []),
    '', 'YOUR ROUTES (result = revenue less flights, fees, service and sales, before aircraft and crew)',
    ...flying.map((r) => `${r.id}: ${r.mine ? `${r.mine.type}, ${r.mine.weekly} a week, ${r.mine.ticket.toFixed(2)}` : 'not flown yet'}${r.lastQuarter ? `; last quarter ${n0(r.lastQuarter.passengers)} passengers, ${pct(r.lastQuarter.load)} full, result ${n0(r.lastQuarter.result)}` : ''}${r.planned.map((p) => `; from month ${p.month}: ${p.weekly ? `${p.type}, ${p.weekly} a week, ${p.ticket.toFixed(2)}` : 'closed'}`).join('')}`),
    '', v.month === 1 ? 'WHO FLIES WHAT: every airline begins with the same four routes.' : 'WHAT THE OTHERS FLEW LAST QUARTER (tickets rounded to 5)',
    ...(v.month === 1 ? [] : v.routes.filter((r) => r.others.length).map((r) => `${r.id}: ${r.others.map((o) => `${o.airline} ${o.type} ${o.weekly} a week, about ${o.ticketAbout}`).join('; ')}`)),
    ...(gone.length ? [`Bankrupt: ${gone.map((g) => `${g.name} (month ${g.bankruptSince})`).join(', ')}.`] : []),
  ];
  if (v.history.length) {
    lines.push('', 'WHAT YOU DECIDED BEFORE, AND YOUR NOTES');
    for (const h of v.history) {
      lines.push(`Quarter ${h.quarter} (month ${h.month}): value then ${n0(h.equity)}, cash ${n0(h.cash)}. ${h.orders}${h.note ? `\n  Note: ${h.note}` : ''}`);
    }
  }
  return lines.join('\n');
}

const money = (n) => n0(n);
/// One decision as a sentence, for the page and the report.
export function describe(done) {
  if (!done.length) return 'Changes nothing.';
  const say = {
    borrow: (d) => `borrows ${money(d.amount)}`,
    repay: (d) => `pays back ${money(d.amount)} of ${d.loan}`,
    service: (d) => `changes its service from ${d.from} to ${d.to}`,
    marketing: (d) => `changes its marketing from ${money(d.from)} to ${money(d.to)} a month`,
    open_base: (d) => `opens a base in ${BASES[d.base]}`,
    close_base: (d) => `closes its base in ${BASES[d.base]}`,
    cancel: (d) => `cancels ${d.aircraft} and loses ${money(d.lost)}`,
    sell: (d) => `sells ${d.aircraft}`,
    return_early: (d) => `returns ${d.aircraft} early for ${money(d.penalty)}`,
    end_lease: (d) => `ends the lease of ${d.aircraft} after month ${d.month}`,
    move: (d) => `moves ${d.aircraft} to ${BASES[d.to]}`,
    order: (d) => `orders ${d.count} ${d.type} for ${BASES[d.base]} (${d.how}, month ${d.month})`,
  };
  const other = done.filter((d) => d.kind !== 'route').map((d) => say[d.kind](d));
  const routes = done.filter((d) => d.kind === 'route').map((d) => {
    if (d.closed) return `${d.route} closed from month ${d.month}`;
    const b = d.before;
    if (!b) return `${d.route} new, ${d.weekly} a week with ${d.type}, ${d.ticket} from month ${d.month}`;
    return `${d.route} ${[b.weekly !== d.weekly ? `${b.weekly} to ${d.weekly} a week` : '', b.ticket !== d.ticket ? `${b.ticket} to ${d.ticket}` : '', b.type !== d.type ? `now ${d.type}` : ''].filter(Boolean).join(', ')}`;
  });
  const first = other.join('; ');
  return [first && `${first[0].toUpperCase()}${first.slice(1)}.`, routes.length && `Routes: ${routes.join('; ')}.`].filter(Boolean).join(' ');
}
