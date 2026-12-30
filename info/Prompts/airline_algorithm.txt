# AIRLINE GAME: WRITE THE ALGORITHM

Write an algorithm that runs an airline by itself for five years. It plays against the algorithms of three other AI models and an airline with fixed rules, all in one market. Nobody helps it while it plays: there is no model behind it, only your code.

It is called at the beginning of every quarter, 20 times in a match. It gets the state of its airline and gives back its orders. All airlines decide at the same time.

Your algorithm is judged over many matches with other good and bad months, other prices of fuel and other markets, so a plan that only works with good luck loses. A bankrupt airline is worth nothing.

# THE RULES

YOUR OBJECTIVE
Make the value of your own airline at the end of month 60 as high as you can. Nothing else counts.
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
  business (42% business travellers): 0.95 0.98 1.05 1.02 1.06 1.04 0.86 0.82 1.12 1.13 1.09 0.88
  mixed (25% business travellers): 0.83 0.85 0.96 1.02 1.08 1.11 1.15 1.16 1.07 0.99 0.86 0.92
  leisure (10% business travellers): 0.63 0.66 0.77 0.94 1.12 1.32 1.52 1.53 1.21 0.96 0.67 0.67
  family (12% business travellers): 0.88 0.76 0.91 1.04 1.00 1.07 1.21 1.27 1.06 0.91 0.77 1.12
- Events hit all airlines alike: a downturn in demand, a jump in the price of fuel, a travel boom. They come by chance, and nobody knows when.

SERVICE (one level for the whole airline)
- budget: extras 24 per passenger, service cost 5 per passenger, reputation moves towards 0.55
- standard: extras 16 per passenger, service cost 9 per passenger, reputation moves towards 0.62
- premium: extras 7 per passenger, service cost 21 per passenger, reputation moves towards 0.78
Your reputation moves 10% of the way every month.

MARKETING: 0 to 500,000 a month for each base that is open. Awareness moves 20% of the way every month towards 0.50 + 0.40 x M / (M + 50,000 x the number of routes you fly), where M is what you spend a month.

AIRCRAFT
- E190-E2: 106 seats, rent 212,000 a month, crew and support 178,000 a month, price 29,500,000
- A320neo: 180 seats, rent 325,000 a month, crew and support 226,000 a month, price 45,500,000
- A321neo: 220 seats, rent 358,000 a month, crew and support 252,000 a month, price 49,500,000
- lease: arrives after 3 months. A deposit of 3 monthly rents is paid at once and comes back when the aircraft leaves. The contract is for 36 months and then goes on for 12 months at a time. "end_lease" ends it at the end of the contract, and has to be said at least 3 months before. With "return_early" the aircraft is gone next month and you pay the rent for the months that are left, at most 6.
- An ordered lease that has not arrived can be cancelled ("cancel_orders"), and then its deposit is lost.
- cash: arrives after 6 months, and everything is paid at once. financed: arrives after 6 months, you pay 30% at once and the bank the rest when it arrives, a loan at 7.5% a year paid back in 60 monthly parts. An aircraft you own loses 6% of its value a year. "sell": gone next month for 97% of its value, and its loan is paid back at once.
- At most 4 aircraft can be ordered in a quarter, and at most 12 can be on their way. Nothing can be ordered that would arrive after month 60.
- All airlines in this game lease from the same market. When they order more than 4 leases in a quarter together, new contracts get dearer for everybody. New contracts now cost 1.00 times the rents above. Contracts you have keep their rent.
- The first order of a type you have not had before costs 500,000 for training.
- An aircraft that has arrived costs crew, support and rent every month, also when it stands still.
- Each aircraft can fly 76 hours a week. For each base and type, the flights (round trips a week x hours) must fit the aircraft that are there, in every month until the end. Flights for ordered aircraft can be planned in the same decision, with the month they arrive as "month".

ROUTES
- A new route costs 80,000 and begins next month at the earliest. At most 6 new routes in a quarter. On a route you fly, ticket, flights and type can change from this month on. Closing it (weekly 0) is possible from next month on.
- 1 to 28 round trips a week, with one type of aircraft. The ticket must be 0.55 to 2.2 times the usual ticket.
- Routes are flown by aircraft at the base their name begins with. Your home is BRU. A base at ATH or WAW costs 1,500,000 and is ready after 3 months. Aircraft can be ordered straight to it. Moving an aircraft costs 35,000 and happens next month.

OTHER MONEY
- For each passenger and flight you pay the airport fee in the route table and the service cost. 4% of all revenue goes to sales channels. Extras are paid by the passengers on top of the ticket.
- Every month: 120,000 for the head office and 100,000 for each open base.
- Every December BRU airport pays money back for the passengers who left from there in that year: 5 each from 500,000, 7 each from 1,000,000, 9 each from 1,500,000.
- Tax: 25% of the year's profit, paid in December. Losses of earlier years are deducted first.
- "borrow": a loan without security at 9.0% a year, paid back in 36 monthly parts. All such loans together can be at most 1.5 times your yearly operating profit, measured over the last 3 to 12 months, and at most 15,000,000.
- You can only pay with cash you have. A loan in the same decision counts as cash.

# WHAT YOUR CODE GETS

`decide(state)`, where `state` looks like this at the start of a match:

{
 "version": 1,
 "airline": "Alder",
 "month": 1,
 "quarter": 1,
 "quarters": 20,
 "months": 60,
 "calendarMonth": 1,
 "year": 1,
 "airlines": 5,
 "cash": 21000000,
 "deposits": 1950000,
 "debt": 0,
 "equity": 22950000,
 "fixedCosts": [
  1322000,
  1322000,
  1322000
 ],
 "canBorrow": 0,
 "service": "standard",
 "marketing": 0,
 "reputation": 0.6,
 "awareness": 0.5,
 "trainedFor": [
  "A320neo"
 ],
 "lossesForTax": 0,
 "passengersFromHomeThisYear": 0,
 "fuel": 1.037,
 "events": [],
 "leasePriceFactor": 1,
 "bases": [
  {
   "id": "BRU",
   "readyFrom": 1
  }
 ],
 "aircraft": [
  {
   "id": "P1",
   "type": "A320neo",
   "base": "BRU",
   "how": "lease",
   "arrived": true,
   "arrives": 1,
   "rent": 325000,
   "deposit": 975000,
   "contractEnds": 36,
   "leaves": null,
   "movingTo": null
  },
  {
   "id": "P2",
   "type": "A320neo",
   "base": "BRU",
   "how": "lease",
   "arrived": true,
   "arrives": 1,
   "rent": 325000,
   "deposit": 975000,
   "contractEnds": 36,
   "leaves": null,
   "movingTo": null
  }
 ],
 "loans": [],
 "months3": [],
 "history": [],
 "otherAirlines": [
  {
   "name": "Birch",
   "bankruptSince": null
  },
  {
   "name": "Cedar",
   "bankruptSince": null
  },
  {
   "name": "Dogwood",
   "bankruptSince": null
  },
  {
   "name": "Maple",
   "bankruptSince": null
  }
 ],
 "memory": null,
 "routes": [
  {
   "id": "BRU-MAD",
   "to": "Madrid",
   "base": "BRU",
   "km": 1315,
   "kind": "business",
   "travellersPerYear": 471000,
   "usualTicket": 130,
   "airportFee": 21,
   "hours": 5.58,
   "flightCost": {
    "E190-E2": 9315,
    "A320neo": 12219,
    "A321neo": 14273
   },
   "mine": {
    "type": "A320neo",
    "weekly": 6,
    "ticket": 130
   },
   "planned": [],
   "lastQuarter": null,
   "others": []
  },
  "... all routes, also those nobody flies"
 ],
 "rules": {
  "ruleset": "standard",
  "depositMonths": 3,
  "leaseMonths": 36,
  "earlyReturnMonths": 6,
  "headOffice": 120000,
  "baseCost": 100000,
  "openBase": 1500000,
  "openRoute": 80000,
  "training": 500000,
  "loanRate": 0.09,
  "aircraftLoanRate": 0.075,
  "maxLoan": 15000000,
  "maxOrders": 4,
  "maxWaiting": 12,
  "maxNewRoutes": 6,
  "hoursPerWeek": 76,
  "home": "BRU",
  "bases": "...",
  "aircraft": "...",
  "service": "...",
  "kinds": "...",
  "rebate": "..."
 }
}

- `routes[].mine` is what you fly now, or null. `lastQuarter` is your own result there: passengers, how full (0 to 1) and result before aircraft and crew. `planned` holds your plans that have not begun.
- `routes[].others` is what the others flew last quarter: `{ airline, type, weekly, ticketAbout }`. It is empty in month 1.
- `rules.aircraft`, `rules.service`, `rules.kinds` (with `season`, twelve numbers from January) and `rules.bases` hold every number above.
- `months3` is your last three months, `history` what you ordered before, `fixedCosts` your bills of the next three months.
- `memory` is what you gave back as `memory` last time (any JSON up to 20,000 characters), or null.

# WHAT IT GIVES BACK

An object like this, with everything you do not want to change left out:

{"service": "budget | standard | premium", "marketing": 0, "open_base": "ATH", "close_base": "ATH",
 "orders": [{"type": "A320neo", "how": "lease | cash | financed", "count": 1, "base": "BRU"}],
 "cancel_orders": ["P7"],
 "moves": [{"aircraft": "P3", "to": "ATH"}],
 "fleet": [{"aircraft": "P1", "action": "end_lease | return_early | sell"}],
 "routes": [{"route": "BRU-MAD", "type": "A320neo", "weekly": 7, "ticket": 118.00, "month": 4}],
 "borrow": 0, "repay": [{"loan": "L1", "amount": 0}], "note": "..."}

- `month` in `routes` is the month from which a plan counts; without it, it is the earliest possible one.
- You can add `memory`.
- A decision counts as a whole. If anything in it is not possible, nothing of it happens that quarter, and there is no second try. So check cash, hours and limits yourself.

# LIMITS

- Plain JavaScript without modules, network, files, DOM, timers or a clock. `Math.random()` gives the same numbers in every match.
- At most one second for a decision and 200,000 characters of code.
- An error or a decision that takes too long means that nothing changes that quarter.

# YOUR ANSWER

One complete HTML page that explains your strategy to a reader in a few short paragraphs, with the algorithm in this element:

<script type="text/plain" id="airline-strategy" data-name="A short name for your strategy">
function decide(state) {
  return { note: "why" };
}
</script>

The code must not contain the text "</script". Test it in your head on month 1, on a quarter in which an ordered aircraft arrives, and on the last year.

============================================================
OUTPUT FORMAT — READ CAREFULLY
============================================================

Reply with ONE complete, self-contained HTML document and nothing else.

- Start your reply with <!DOCTYPE html> and end it with </html>.
- No explanation, summary or notes before or after the document.
- No Markdown code fences.
- No additional files: all CSS and JavaScript go inline in this one page.
- Libraries may only be loaded from the public CDN URLs this prompt allows.
- The page must fill the browser window (no page scrollbars) and start on
  its own when opened. It is shown inside an app's embedded browser.

Your reply is saved byte for byte as the page, so anything outside the
document breaks it.
