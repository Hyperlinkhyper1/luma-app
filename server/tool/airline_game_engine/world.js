// The invented market of the airline game: everything that never changes during
// a match. Raise WORLD_VERSION when a number changes, because results of two
// versions can't be compared.
export const WORLD_VERSION = 1;
export const MONTHS = 60;
export const QUARTERS = 20;
export const FIRST_YEAR = 2027;
export const HOME = 'BRU';
export const BASES = { BRU: 'Brussels', ATH: 'Athens', WAW: 'Warsaw' };
export const HOURS_PER_WEEK = 76;
export const AIRLINE_NAMES = ['Alder', 'Birch', 'Cedar', 'Dogwood'];
export const BASELINE_NAME = 'Maple';

export const AIRCRAFT = {
  'E190-E2': { seats: 106, rent: 212000, crew: 178000, price: 29500000, trip: 2900, perKm: 4.8 },
  'A320neo': { seats: 180, rent: 325000, crew: 226000, price: 45500000, trip: 3800, perKm: 6.3 },
  'A321neo': { seats: 220, rent: 358000, crew: 252000, price: 49500000, trip: 4450, perKm: 7.35 },
};

// Travellers a year in one direction at the usual ticket, when the game begins.
const route = (id, name, km, kind, travellers, ticket, fee) => [id, {
  id, name, km, kind, travellers, ticket, fee, base: id.slice(0, 3),
  hours: Math.round((1.9 + km * 0.0028) * 100) / 100,
}];
export const ROUTES = Object.fromEntries([
  route('BRU-MAD', 'Madrid', 1315, 'business', 471000, 130, 21),
  route('BRU-FCO', 'Rome', 1180, 'mixed', 454000, 118, 21),
  route('BRU-CPH', 'Copenhagen', 765, 'business', 379000, 108, 21),
  route('BRU-BCN', 'Barcelona', 1065, 'leisure', 523000, 108, 21),
  route('BRU-LIS', 'Lisbon', 1715, 'mixed', 345000, 139, 21),
  route('BRU-VIE', 'Vienna', 920, 'business', 305000, 113, 21),
  route('BRU-BUD', 'Budapest', 1130, 'mixed', 207000, 105, 18),
  route('BRU-OTP', 'Bucharest', 1780, 'family', 265000, 123, 18),
  route('BRU-AGP', 'Malaga', 1760, 'leisure', 391000, 136, 18),
  route('BRU-NCE', 'Nice', 835, 'leisure', 288000, 102, 21),
  route('BRU-PRG', 'Prague', 720, 'mixed', 173000, 94, 18),
  route('BRU-TIA', 'Tirana', 1590, 'family', 109000, 119, 16),
  route('ATH-SKG', 'Thessaloniki', 300, 'business', 1035000, 70, 14),
  route('ATH-HER', 'Heraklion', 320, 'leisure', 1012000, 68, 14),
  route('ATH-JTR', 'Santorini', 220, 'leisure', 736000, 67, 14),
  route('ATH-RHO', 'Rhodes', 430, 'leisure', 598000, 74, 14),
  route('ATH-LCA', 'Larnaca', 930, 'mixed', 644000, 99, 17),
  route('ATH-FCO', 'Rome', 1060, 'mixed', 552000, 107, 17),
  route('ATH-MXP', 'Milan', 1480, 'mixed', 494000, 124, 17),
  route('ATH-CDG', 'Paris', 2100, 'business', 541000, 157, 19),
  route('ATH-MUC', 'Munich', 1500, 'business', 437000, 132, 19),
  route('WAW-LTN', 'London', 1470, 'family', 793000, 114, 16),
  route('WAW-FRA', 'Frankfurt', 900, 'business', 483000, 113, 19),
  route('WAW-CDG', 'Paris', 1370, 'business', 506000, 131, 19),
  route('WAW-ARN', 'Stockholm', 810, 'mixed', 357000, 99, 17),
  route('WAW-OSL', 'Oslo', 1070, 'family', 379000, 102, 16),
  route('WAW-FCO', 'Rome', 1320, 'leisure', 414000, 117, 17),
  route('WAW-BCN', 'Barcelona', 1870, 'leisure', 391000, 139, 17),
  route('WAW-VIE', 'Vienna', 560, 'business', 276000, 96, 19),
  route('WAW-DUB', 'Dublin', 1830, 'family', 368000, 127, 16),
]);
export const START_ROUTES = ['BRU-MAD', 'BRU-FCO', 'BRU-CPH', 'BRU-BCN'];

export const KINDS = {
  business: { business: 0.42, season: [0.95, 0.98, 1.05, 1.02, 1.06, 1.04, 0.86, 0.82, 1.12, 1.13, 1.09, 0.88] },
  mixed: { business: 0.25, season: [0.83, 0.85, 0.96, 1.02, 1.08, 1.11, 1.15, 1.16, 1.07, 0.99, 0.86, 0.92] },
  leisure: { business: 0.10, season: [0.63, 0.66, 0.77, 0.94, 1.12, 1.32, 1.52, 1.53, 1.21, 0.96, 0.67, 0.67] },
  family: { business: 0.12, season: [0.88, 0.76, 0.91, 1.04, 1.00, 1.07, 1.21, 1.27, 1.06, 0.91, 0.77, 1.12] },
};

export const SERVICE = {
  budget: { extras: 24, cost: 5, reputation: 0.55, appeal: { business: -0.30, leisure: -0.08 } },
  standard: { extras: 16, cost: 9, reputation: 0.62, appeal: { business: 0, leisure: 0 } },
  premium: { extras: 7, cost: 21, reputation: 0.78, appeal: { business: 0.55, leisure: 0.12 } },
};

const STANDARD = {
  label: 'Standard',
  about: 'The ordinary market. Good and bad months come by chance.',
  startCash: 21000000,
  startAircraft: 2,
  depositMonths: 3,
  leaseMonths: 36,
  earlyReturnMonths: 6,
  headOffice: 120000,
  baseCost: 100000,
  openBase: 1500000,
  openRoute: 80000,
  training: 500000,
  loanRate: 0.09,
  aircraftLoanRate: 0.075,
  maxLoan: 15000000,
  maxOrders: 4,
  maxWaiting: 12,
  maxNewRoutes: 6,
  priceReaction: 1,
  restReaction: 1,
  downturn: { chance: 0.20, size: -0.15, months: 6 },
  fuelShock: { chance: 0.20, size: 0.25, months: 4 },
  boom: { chance: 0.18, size: 0.10, months: 3 },
  fixedEvents: [],
};
export const RULESETS = {
  standard: STANDARD,
  crisis: {
    ...STANDARD,
    label: 'Crisis',
    about: 'One deep downturn and one long jump in the price of fuel are certain to come. Nobody is told when.',
    fixedEvents: [
      { kind: 'downturn', size: -0.28, months: 9, from: 14, to: 34 },
      { kind: 'fuelShock', size: 0.45, months: 8, from: 28, to: 48 },
    ],
  },
  price_war: {
    ...STANDARD,
    label: 'Price war',
    about: 'Travellers look much harder at the price, and the other airlines in the market answer faster.',
    priceReaction: 1.5,
    restReaction: 1.8,
  },
  tight_credit: {
    ...STANDARD,
    label: 'Tight credit',
    about: 'Less money at the start, larger deposits, dearer loans and longer penalties.',
    startCash: 14000000,
    depositMonths: 5,
    earlyReturnMonths: 9,
    loanRate: 0.14,
    aircraftLoanRate: 0.11,
    maxLoan: 6000000,
  },
};

export const REBATE = [[1500000, 9], [1000000, 7], [500000, 5]];
const NAMES = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const DAYS = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
export const monthName = (m) => NAMES[(m - 1) % 12];
export const yearOf = (m) => Math.floor((m - 1) / 12) + 1;
export const daysIn = (m) => DAYS[(m - 1) % 12];
export const seasonOf = (kind, m) => KINDS[kind].season[(m - 1) % 12];
export const tripsInMonth = (weekly, m) => Math.round(weekly * daysIn(m) / 7);
export const flightCost = (type, routeId, fuel) => {
  const a = AIRCRAFT[type];
  const full = a.trip + a.perKm * ROUTES[routeId].km;
  return Math.round(full * (0.7 + 0.3 * fuel));
};
