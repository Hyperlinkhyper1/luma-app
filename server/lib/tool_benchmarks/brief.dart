part of '../tool_benchmarks.dart';

/// What `list_sources` and `read_source` hand the model: the only facts there
/// are. `late-changes` overrides figures in the others on purpose, so a model
/// that skips it, or doesn't work the change through, is caught by the checks.
const toolBenchmarkSources = <String, ({String about, String text})>{
  'company': (
    about: 'Who Longitude is, what it runs, and who it is for',
    text: '''
# Longitude

Longitude is a new transit company that will run trains, coaches, ferries,
river boats and cruise ships as one network, on every inhabited continent.

Tagline, always written exactly like this: "One ticket. Every horizon."

## The idea

Crossing a continent without flying means five websites, five tickets and
five chances to miss a connection. Longitude sells one ticket for the whole
way and times its own vehicles to meet each other. If you miss a connection,
the next one is already yours.

## What it runs

- Longitude Rail: high-speed day trains and night trains with cabins across
  continental and regional trunk corridors.
- Longitude Coach: electric coaches from the last station to the last town,
  linking rural valleys, mountain passes and coastal towns.
- Longitude Metro: local intra-city transit in every hub and gateway city —
  electric trams, light rail, BRT loops, autonomous last-mile shuttles and
  urban water buses — all timed to meet arriving trains, ferries and ships.
- Longitude Ferry: battery ferries on short crossings, high-speed regional
  catamarans and river boats in the great deltas.
- Longitude Cruise: small ocean ships (900 guests) and refitted coastal
  expedition ships that sail to a timetable, as part of a journey, not in
  circles.
- The Through Ticket: one price, one code, every mode — from a city tram or
  harbour water bus to an overnight train and an ocean crossing.

## Who travels

- Slow explorers, 41%: want the journey to be the holiday.
- Connected families, 27%: want one booking and no airport.
- Working nomads, 19%: want a desk, a bed and a signal.
- Regional commuters, 13%: want a seat every morning.

## Promises

1. Every connection held for up to 20 minutes.
2. Step-free from street to seat on every vehicle.
3. Half the energy from Longitude's own solar and wind by 2032.

## The people

- Amara Okafor, chief executive, ran West Africa's largest ferry operator.
- Jonas Lindqvist, chief operating officer, twenty years of night trains.
- Mei Tanaka, chief of design, drew the interiors of three bullet trains.
- Rafael Duarte, chief financial officer, financed two metro systems.
''',
  ),
  'brand': (
    about: 'The set theme: colours, fonts and the motif every file must use',
    text: '''
{
  "colors": {
    "midnight": "#0B1D3A",
    "signal":   "#FF5A36",
    "tide":     "#17A2A2",
    "brass":    "#D9A441",
    "sand":     "#F5EFE3",
    "ink":      "#1B2430"
  },
  "heading_font": "Cambria",
  "body_font": "Calibri",
  "use": {
    "midnight": "large dark areas, titles on light pages",
    "signal": "the one thing to look at on a page",
    "tide": "water, second data series",
    "brass": "luxury touches, third data series",
    "sand": "light backgrounds instead of white",
    "ink": "body text"
  },
  "motif": "The Meridian: one thin line with round stops that runs through everything, off the edge of one page and onto the next. It can bend, branch and carry vehicles, but it never breaks.",
  "voice": "Warm, exact, a little romantic. Short sentences. No exclamation marks.",
  "never": ["clip art", "other colours, apart from white and tints of these", "more than these two fonts"]
}
''',
  ),
  'network': (
    about: 'The six launch regions, mondial trunk corridors, regional rail/coach spines, and transfer hubs',
    text: '''
region,hub,opens,trains,coaches,ferries_and_boats,cruise_ships,cities,longest_journey,hours
Europe,Rotterdam,Q1 2028,yes,yes,yes,yes,64,Lisbon to Istanbul,52
North America,Halifax,Q3 2028,yes,yes,yes,yes,41,Halifax to Vancouver,78
South America,Buenos Aires,Q2 2029,no,yes,yes,yes,28,Lima to Buenos Aires,66
Asia-Pacific,Singapore,Q3 2029,yes,yes,yes,yes,57,Singapore to Osaka,118
Africa,Mombasa,Q1 2031,yes,yes,yes,no,33,Mombasa to Cape Town,96
Oceania,Auckland,Q4 2031,no,yes,yes,yes,17,Auckland to Darwin,132

Ocean links: Rotterdam-Halifax (6 nights), Halifax-Buenos Aires (11 nights),
Mombasa-Singapore (9 nights), Singapore-Auckland (10 nights).

## Mondial and Regional Overland Corridors (Rail + Electric Coach)

### Europe (Rotterdam Hub — 64 cities)
- E1 Atlantic-Bosphorus Meridian (Rail, 4,120 km, 52 h): Lisbon -> Madrid -> Bordeaux -> Paris -> Brussels -> Rotterdam -> Frankfurt -> Munich -> Vienna -> Budapest -> Belgrade -> Sofia -> Istanbul. Daily day + sleeper service.
- E2 North Sea-Alps-Med Spine (Rail, 1,680 km, 18 h): Rotterdam -> Amsterdam -> Utrecht -> Cologne -> Basel -> Zurich -> Milan -> Florence -> Rome -> Naples. Every 2 hours.
- E3 Nordic-Baltic Rail-Ferry Spine (Rail + Ferry, 2,240 km, 31 h): Rotterdam -> Bremen -> Hamburg -> Copenhagen -> Malmo -> Stockholm -> (ferry) -> Helsinki -> (ferry) -> Tallinn. Twice daily.
- E4 Iberia-Mediterranean Arc (Rail + Coach, 2,950 km, 36 h): Lisbon -> Seville -> Valencia -> Barcelona -> Marseille -> Nice -> Genoa -> Rome -> Bari -> (ferry) -> Patras -> Athens. Daily.
- E5 Alpine, Pyrenean & Atlantic Coach Feeders (Electric Coach, 18 routes): Basel -> Interlaken -> Zermatt; Munich -> Innsbruck -> Bolzano; Bordeaux -> Biarritz -> Bilbao -> Porto; Rotterdam -> Bruges -> Ghent -> Lille.

### North America (Halifax Hub — 41 cities)
- N1 Trans-Continental Meridian (Rail, 5,860 km, 78 h): Halifax -> Moncton -> Quebec City -> Montreal -> Ottawa -> Toronto -> Detroit -> Chicago -> Minneapolis -> Winnipeg -> Saskatoon -> Calgary -> Banff -> Vancouver. Daily sleeper + regional day segments.
- N2 Atlantic Seaboard Corridor (Rail + Coach, 2,710 km, 32 h): Halifax -> Saint John -> Portland -> Boston -> New York -> Philadelphia -> Washington DC -> Charleston -> Savannah -> Jacksonville -> Miami. Twice daily.
- N3 Great Lakes-Mississippi Spine (Rail + Coach, 2,140 km, 26 h): Toronto -> Detroit -> Chicago -> St. Louis -> Memphis -> New Orleans. Daily.
- N4 Pacific Cascadia & Coast Line (Rail + Coach, 2,060 km, 25 h): Vancouver -> Seattle -> Portland -> Sacramento -> San Francisco -> Santa Barbara -> Los Angeles -> San Diego. Every 3 hours.
- N5 Maritime Provinces & Mountain Coach Feeders (Electric Coach, 12 routes): Halifax -> Lunenburg -> Yarmouth; Calgary -> Jasper -> Kelowna; Boston -> Burlington -> Montreal.

### South America (Buenos Aires Hub — 28 cities)
- S1 Andean-Pampas Meridian (Electric Coach, 4,290 km, 66 h): Lima -> Paracas -> Arequipa -> Puno (Lake Titicaca) -> La Paz -> Uyuni -> Salta -> Tucuman -> Cordoba -> Rosario -> Buenos Aires. Daily sleeper-coach.
- S2 Atlantic Coast Coach & Ferry Spine (Coach + Ferry, 3,480 km, 48 h): Buenos Aires -> (ferry) -> Montevideo -> Punta del Este -> Porto Alegre -> Florianopolis -> Curitiba -> Sao Paulo -> Rio de Janeiro -> Vitoria -> Salvador. Twice daily.
- S3 Patagonia & Southern Fjords Corridor (Coach + Ferry, 3,120 km, 54 h): Buenos Aires -> Bahia Blanca -> Bariloche -> Puerto Montt -> (fjord ferry) -> Chaiten -> Coyhaique -> El Calafate -> Puerto Natales -> Punta Arenas -> Ushuaia. 4x weekly.
- S4 Rio de la Plata & Parana River Feeders (River Boat + Coach, 9 routes): Buenos Aires -> Tigre -> Colonia -> Carmelo; Rosario -> Santa Fe -> Posadas -> Iguazu.

### Asia-Pacific (Singapore Hub — 57 cities)
- A1 Pan-Asian Meridian (Rail + Ferry, 6,420 km, 118 h): Singapore -> Johor Bahru -> Kuala Lumpur -> Penang -> Bangkok -> Vientiane -> Kunming -> Guiyang -> Changsha -> Hangzhou -> Shanghai -> (ferry) -> Busan -> (ferry) -> Fukuoka -> Hiroshima -> Osaka. Daily staged departures.
- A2 Archipelago & Rim Sea-Rail Link (Ferry + Rail, 5,180 km, 94 h): Singapore -> (ferry) -> Batam -> Jakarta -> Bandung -> Yogyakarta -> Surabaya -> (ferry) -> Bali -> Manila -> Taipei -> Fukuoka -> Osaka. 4x weekly.
- A3 Mekong & Indochina Spine (Rail + River Boat + Coach, 2,380 km, 38 h): Bangkok -> Siem Reap -> Phnom Penh -> (Mekong boat) -> Can Tho -> Ho Chi Minh City -> Nha Trang -> Da Nang -> Hue -> Hanoi. Daily.
- A4 East Asia High-Speed Interchanges (Rail, 1,450 km, 11 h): Osaka -> Kyoto -> Nagoya -> Tokyo -> Sendai -> Sapporo; Busan -> Daegu -> Seoul -> Incheon. Hourly connections.

### Africa (Mombasa Hub — 33 cities)
- F1 Great Rift & East-South Meridian (Rail + Coach, 5,340 km, 96 h): Mombasa -> Nairobi -> Naivasha -> Kisumu -> Kampala -> Kigali -> Dodoma -> Mbeya -> Lusaka -> Livingstone -> Bulawayo -> Harare -> Gaborone -> Johannesburg -> Bloemfontein -> Cape Town. 5x weekly.
- F2 Swahili Coast & Indian Ocean Corridor (Rail + Ferry + Coach, 4,190 km, 74 h): Mombasa -> Malindi -> Tanga -> (ferry) -> Zanzibar -> Dar es Salaam -> Mtwara -> Nacala -> Beira -> Maputo -> Durban -> Gqeberha -> George -> Cape Town. 4x weekly.
- F3 Rift Valley & Southern Feeders (Electric Coach, 11 routes): Nairobi -> Arusha -> Moshi -> Dodoma; Johannesburg -> Pretoria -> Nelspruit -> Maputo; Cape Town -> Stellenbosch -> Hermanus -> Windhoek.

### Oceania (Auckland Hub — 17 cities)
- O1 Tasman-Outback Meridian (Ferry + Coach, 6,150 km, 132 h): Auckland -> Hamilton -> Rotorua -> Wellington -> (Cook Strait ferry) -> Picton -> Christchurch -> (Tasman ship) -> Sydney -> Canberra -> Melbourne -> Adelaide -> Coober Pedy -> Alice Springs -> Katherine -> Darwin. 3x weekly.
- O2 Coral Sea & East Coast Corridor (Ship + Coach, 4,480 km, 88 h): Auckland -> (ship) -> Brisbane -> Sunshine Coast -> Airlie Beach -> Townsville -> Cairns -> Darwin. Twice weekly.
- O3 Aotearoa Scenic Coach & Ferry Loop (Coach + Ferry, 2,180 km, 34 h): Auckland -> Bay of Islands -> Coromandel -> Taupo -> Wellington -> Picton -> Nelson -> Franz Josef -> Queenstown -> Milford Sound -> Dunedin -> Christchurch. Daily.
''',
  ),
  'city-transit': (
    about: 'Local intra-city transit networks in every hub and gateway city: trams, BRT, water buses, shuttles, and interchanges',
    text: '''
# Local Intra-City Transit (Longitude Metro)

Every Longitude hub and regional gateway city runs a dedicated local network so
travellers step straight off a train, ferry or cruise ship onto city transit on
the same Through Ticket, with 4-to-10 minute peak headways and step-free access.

## Global Hub City Networks

### 1. Rotterdam (Europe Hub — Centraal-Maas Multimodal Interchange)
- Tram Line M1 (Blue Meridian, 14 km, every 5 min): Rotterdam Centraal -> Blaak -> Erasmus Bridge -> Wilhelminakade Cruise Terminal -> Zuidplein -> Ahoy.
- Tram Line M2 (Harbour Loop, 11 km, every 6 min): Delfshaven -> Coolhaven -> Museum Quarter -> Markthal -> Kralingen -> Oostplein.
- Maas Water Bus W1 & W2 (Estuary-180 solar-battery boats, every 8 min): Wilhelminakade -> Leuvehaven -> Veerhaven -> Katendrecht -> Schiedam -> Kinderdijk -> Dordrecht.
- Electric BRT B1 (18 km, every 6 min): Rotterdam Centraal -> Rotterdam Airport -> Delft -> The Hague Link.
- Last-Mile Autonomous Shuttles: 42 pods serving Old Harbour, Kop van Zuid and Noordereiland (step-free, 24/7).

### 2. Halifax (North America Hub — Seaport-Station Interchange)
- Light Rail Line H1 (Peninsula Spine, 12 km, every 6 min): Halifax Seaport Cruise Terminal -> Via/Longitude Rail Station -> Barrington St -> Citadel -> Quinpool -> Mumford -> Bedford.
- Electric BRT H2 (Harbour Bridge Loop, 16 km, every 7 min): Downtown Halifax -> Macdonald Bridge -> Dartmouth Crossing -> Burnside -> Mic Mac.
- Halifax Harbour Water Bus W1 (Estuary-180, every 10 min): Halifax Seaport -> Alderney Landing -> Woodside -> Bedford Basin.
- Last-Mile Shuttles: 24 electric minibuses linking Peggy's Cove trailhead, Dalhousie and North End.

### 3. Buenos Aires (South America Hub — Retiro-Puerto Madero Interchange)
- Electric Tram Line BA1 (Ribera Meridian, 15 km, every 5 min): Retiro Terminal -> Puerto Madero Docks -> San Telmo -> La Boca -> Caminito.
- Electric BRT BA2 (9 de Julio & Palermo Loop, 21 km, every 4 min): Puerto Madero -> Obelisco -> Recoleta -> Palermo -> Belgrano -> Tigre Rail Link.
- Rio de la Plata & Tigre Water Bus W1 (Estuary-180, every 10 min): Darsena Norte Ferry Terminal -> Puerto Madero -> Olivos -> San Isidro -> Tigre Delta.
- Last-Mile Shuttles: 35 step-free vans across San Telmo, Palermo Soho and Microcentro.

### 4. Singapore (Asia-Pacific Hub — Marina-Woodlands Multimodal Spine)
- Light Rail Feeder S1 (Waterfront Meridian, 13 km, every 4 min): Marina Bay Cruise Centre -> Gardens -> Tanjong Pagar -> HarbourFront Ferry Terminal -> Sentosa Gateway.
- Electric BRT S2 (Cross-Island Express, 28 km, every 5 min): Marina South Pier -> Bugis -> Orchard -> Jurong Lake -> Woodlands North Rail Interchange (Malaysia border).
- Singapore River & Southern Islands Water Bus W1 (Estuary-180, every 8 min): Marina South -> Clarke Quay -> Robertson Quay -> Sentosa Cove -> St. John's & Kusu Islands.
- Last-Mile Shuttles: 48 autonomous pods linking cruise berths, Changi ferry slip and neighbourhood hubs.

### 5. Mombasa (Africa Hub — Kilindini-Miritini Interchange)
- Light Rail Line K1 (Island-Mainland Spine, 17 km, every 6 min): Kilindini Cruise & Ferry Port -> Mombasa Old Town -> Moi Avenue -> Nyali Bridge -> Miritini Rail Hub.
- Electric BRT K2 (North & South Coast Loop, 24 km, every 7 min): Miritini -> Bamburi -> Shanzu; Likoni -> Diani Beach Feeder.
- Tudor & Kilindini Water Bus W1 (Estuary-180, every 6 min): Likoni -> Kilindini Port -> Old Port (Fort Jesus) -> Tudor Creek -> Nyali.
- Last-Mile Shuttles: 28 solar-charged electric tuk-shuttles (step-free low-floor) in Old Town and Nyali.

### 6. Auckland (Oceania Hub — Waitemata-Britomart Interchange)
- Light Rail Line AK1 (Isthmus Meridian, 19 km, every 5 min): Queens Wharf Cruise & Ferry Terminal -> Britomart -> Queen Street -> Karangahape -> Mt Eden -> Onehunga.
- Electric BRT AK2 (North Shore & West Loop, 22 km, every 6 min): Britomart -> Harbour Bridge -> Takapuna -> Albany; Newmarket -> Mission Bay.
- Waitemata Water Bus W1 & W2 (Estuary-180, every 8 min): Queens Wharf -> Devonport -> Birkenhead -> Half Moon Bay -> Waiheke Island -> Rangitoto.
- Last-Mile Shuttles: 26 electric pods serving Wynyard Quarter, Parnell and Ponsonby.

## Regional Gateway City Micro-Networks (6 Key Gateways)
- Lisbon: Cais do Sodre Rail-Ferry Interchange + Tagus Electric Tram T1 + Almada/Belem Water Bus (every 8 min).
- Istanbul: Sirkeci-Karakoy Bosphorus Interchange + European/Asian Electric BRT + Golden Horn & Princes' Islands Water Bus (every 7 min).
- Vancouver: Waterfront Rail-Cruise Hub + False Creek & North Shore Water Bus + Stanley Park/Granville Electric Tram (every 6 min).
- Lima: Callao Cruise Port -> Miraflores -> Barranco Electric Coastal BRT (19 km, every 5 min) + Historic Centre Shuttle Loop.
- Osaka: Tempozan Cruise Port -> Namba -> Umeda -> Shin-Osaka Light Rail & Yodogawa River Water Bus (every 6 min).
- Cape Town: V&A Waterfront Cruise Hub -> Civic Station -> Sea Point -> Kirstenbosch Electric BRT + Table Bay Harbour Shuttle Boat (every 8 min).
''',
  ),
  'maritime': (
    about: 'Mondial ocean cruise routes, regional ship and ferry routes, river deltas, and primary ports/terminals',
    text: '''
# Maritime Routes, Ships, Cruise Ships and Ports

Longitude treats water as a scheduled highway. Ocean cruise ships, coastal
ferries, high-speed catamarans and urban water buses all share one timetable
and plug straight into rail and city-transit terminals at every port.

## 1. Mondial Ocean Cruise Routes (Meridian-900 Flagships & Horizon-600 Feeders)
route_code,name,origin_port,intermediate_ports,destination_port,nights,distance_nm,vessel_class,cadence
OC-1,North Atlantic Meridian,Rotterdam (NL),Cherbourg (FR) | Cork (IE) | Ponta Delgada (Azores),Halifax (CA),6,2840,Meridian-900,Weekly (Apr-Nov) / Biweekly (Dec-Mar)
OC-2,Americas Atlantic Meridian,Halifax (CA),Hamilton (Bermuda) | Bridgetown (BB) | Recife (BR) | Rio de Janeiro (BR) | Montevideo (UY),Buenos Aires (AR),11,5420,Meridian-900,Biweekly year-round
OC-3,Indian Ocean Meridian,Mombasa (KE),Victoria (Seychelles) | Male (Maldives) | Colombo (LK) | Penang (MY),Singapore (SG),9,4180,Meridian-900,Biweekly year-round
OC-4,Coral & Tasman Meridian,Singapore (SG),Benoa (Bali) | Darwin (AU) | Cairns (AU) | Brisbane (AU) | Sydney (AU),Auckland (NZ),10,4960,Meridian-900,Biweekly year-round
OC-5,Mediterranean-Atlantic Feeder,Lisbon (PT),Cadiz (ES) | Barcelona (ES) | Marseille (FR) | Genoa (IT) | Naples (IT),Athens (GR),5,1920,Horizon-600,Weekly (Mar-Nov)
OC-6,Patagonia & Southern Ocean Feeder,Buenos Aires (AR),Puerto Madryn (AR) | Stanley | Ushuaia (AR) | Punta Arenas (CL),Puerto Montt (CL),7,2310,Horizon-600,Weekly (Nov-Mar)

## 2. Regional Ferry, Coastal Ship & River Delta Routes (Delta-260, Strait-400, Fjord-320)
route_code,region,route,ports,crossing_time,vessel_class,daily_departures
RF-01,Europe,North Sea Crossing,Rotterdam - Harwich - Hull,6 h 30 m,Strait-400,4
RF-02,Europe,Baltic Triangle,Stockholm - Mariehamn - Helsinki - Tallinn,2 h 15 m / 9 h,Strait-400 & Fjord-320,8
RF-03,Europe,Rhine-Meuse Delta Express,Rotterdam - Dordrecht - Antwerp - Vlissingen,1 h 45 m,Delta-260,16
RF-04,Europe,Adriatic-Aegean Link,Bari - Patras - Piraeus - Syros,4 h 30 m,Strait-400,4
RF-05,North America,Bay of Fundy & St. Lawrence,Halifax - Saint John - Bar Harbor - Quebec City,3 h / 11 h,Fjord-320 & Strait-400,6
RF-06,North America,Salish Sea Express,Vancouver - Victoria - Nanaimo - Seattle,1 h 35 m,Fjord-320,14
RF-07,South America,Rio de la Plata Shuttle,Buenos Aires - Colonia - Montevideo,1 h 15 m / 2 h 45 m,Fjord-320 & Delta-260,18
RF-08,South America,Amazon Delta Line,Belem - Santarem - Manaus,18 h (staged),Delta-260,4
RF-09,Asia-Pacific,Malacca & Java Sea,Singapore - Batam - Bintan - Jakarta,55 m / 12 h,Delta-260 & Strait-400,20
RF-10,Asia-Pacific,Korea Strait & Seto Inland Sea,Shanghai - Busan - Fukuoka - Hiroshima - Osaka,3 h 10 m / 14 h,Strait-400 & Fjord-320,6
RF-11,Africa,Swahili Coast & Zanzibar,Mombasa - Tanga - Pemba - Zanzibar - Dar es Salaam,2 h 20 m,Fjord-320 & Delta-260,10
RF-12,Oceania,Cook Strait & Hauraki Gulf,Wellington - Picton; Auckland - Waiheke - Coromandel,2 h 10 m / 45 m,Strait-400 & Delta-260,12

## 3. Primary Deep-Water Ports & Multimodal Terminals
port,region,cruise_berths,ferry_slips,shore_power_mw,battery_charge_mw,direct_land_link
Rotterdam (Wilhelminakade & Maas),Europe,3,8,36,12,Tram M1 + High-Speed Rail 8 min
Halifax (Seaport Terminal),North America,2,5,24,8,Light Rail H1 + Trans-Continental Rail on pier
Buenos Aires (Darsena Norte & Madero),South America,2,6,24,8,Tram BA1 + Retiro Coach/Rail 6 min
Singapore (Marina Bay & HarbourFront),Asia-Pacific,4,10,48,16,Light Rail S1 + MRT + Woodlands Rail
Mombasa (Kilindini & Old Port),Africa,2,6,20,8,Light Rail K1 + Miritini Rail Hub
Auckland (Queens & Princes Wharf),Oceania,2,8,24,10,Light Rail AK1 + Britomart Station 3 min
Lisbon (Santa Apolonia & Cais do Sodre),Europe,2,5,18,6,Atlantic-Bosphorus Rail + Tagus Ferry
Istanbul (Galataport & Karakoy),Europe,2,6,20,6,Bosphorus Rail + City BRT
Vancouver (Canada Place),North America,2,6,24,8,Trans-Continental Rail + Cascadia Line
Osaka (Tempozan & Nanko),Asia-Pacific,2,5,24,8,Pan-Asian Rail + Shinkansen Link
Sydney (Circular Quay & White Bay),Oceania,2,6,20,8,Tasman Corridor + Harbour Ferries
Cape Town (V&A Waterfront),Africa,2,4,18,6,Great Rift Rail + City BRT
''',
  ),
  'vessels': (
    about: 'Ship and cruise ship models Longitude will purchase (refit) and custom-build: specs, propulsion, costs, and deck floorplans',
    text: '''
# Vessel Catalogue: Purchased & Custom-Built Ships and Cruise Ships

Longitude combines fast-launch purchased/refitted vessels (2028-2029) with
bespoke Longitude-designed vessels custom-built at contracted European and
Asian yards (2029-2032). Every vessel carries the Meridian livery (Midnight
hull, Sand superstructure, Signal accent band, Brass railings, Tide waterline).

## A. Vessels to Purchase & Refit (Fast Launch)

### 1. Delta-260 (Purchased Battery-Electric River & Coastal Ferry)
- Acquisition: Purchased off-the-shelf from partner European/Asian coastal yards and fitted with Longitude interiors.
- Role: Short crossings, river deltas (Rhine-Meuse, Amazon, Mekong, Rio de la Plata, Malacca, Hauraki).
- Dimensions: 38.0 m length x 10.5 m beam x 1.8 m draft. 2 decks.
- Capacity: 260 seated passengers + 40 bicycles + 6 wheelchair bays (step-free bow & stern ramps).
- Propulsion: Twin azimuthing electric thrusters, 3.2 MWh LFP battery pack, 12-minute 4 MW dock rapid-charge.
- Speed & Emissions: 18 knots service speed; 0 g tailpipe (38 g CO2/passenger-km fleet ferry average including grid mix).
- Unit Cost: EUR 14 million.
- Floorplan:
  - Deck 1 (Main Deck): Step-free boarding concourse, bicycle racks, 180 main lounge seats, family zone, accessible washrooms, café kiosk.
  - Deck 2 (Upper Deck): Forward wheelhouse, 80 panoramic lounge seats, open aft viewing terrace, 28 kW solar canopy roof.

### 2. Strait-400 (Purchased & Retrofitted Hybrid Coastal Ro-Pax Ferry)
- Acquisition: Existing modern coastal Ro-Pax hulls purchased and retrofitted with hybrid battery packs, shore-power plugs and Meridian interiors.
- Role: Medium regional sea crossings (North Sea, Baltic, Adriatic, Bay of Fundy, Java Sea, Korea Strait, Cook Strait).
- Dimensions: 92.0 m length x 17.5 m beam x 3.8 m draft. 3 passenger/vehicle decks.
- Capacity: 400 passengers + 36 Longitude electric coaches (charged on board during crossing).
- Propulsion: Hybrid biodiesel/methanol-electric + 8 MWh battery bank for silent zero-emission port entry.
- Speed: 20 knots service speed.
- Unit Cost: EUR 28 million (purchase + refit).
- Floorplan:
  - Deck 1 (Coach & Cargo Deck): Drive-through bow/stern ramp, 36 coach bays with 350 kW charging plugs, luggage transfer lift.
  - Deck 2 (Main Passenger Deck): Step-free atrium, 260 recliner seats, 48 sleeper cabins, dining hall, Through Ticket help desk.
  - Deck 3 (Sky & Bridge Deck): Navigation bridge, 140 observation seats, quiet nomad workroom, sheltered promenade.

### 3. Horizon-600 (Purchased & Refitted Expedition Cruise Ship — Interim Feeder)
- Acquisition: 2 existing modern expedition-class cruise hulls acquired and refitted in 2029 for regional cruise feeders (OC-5 Mediterranean, OC-6 Patagonia) and early ocean crossings while custom Meridian-900 hulls finish construction.
- Dimensions: 152.0 m length x 22.8 m beam x 5.6 m draft. 7 decks.
- Capacity: 600 guests in 300 exterior cabins + 220 crew.
- Propulsion: Hybrid diesel-electric with shore-power retrofit (10 MW) and waste-heat recovery.
- Speed: 18.5 knots service speed.
- Unit Cost: EUR 240 million (hull acquisition + full Longitude interior & shore-power refit).
- Floorplan:
  - Decks 1-2: Machinery, ballast, stores, crew quarters.
  - Deck 3: Step-free embarkation lobby, Through Ticket concierge, medical suite, shore-excursion tender bays.
  - Deck 4: Main Dining Room, Meridian Café, 180-seat lecture theatre.
  - Decks 5-6: 300 guest cabins (standard, family connecting, accessible suites) + Nomad Desk Lounge.
  - Deck 7: Wrap-around observation deck, library, small plunge pool, solar-shaded sun terrace.

## B. Vessels to Custom-Build (Bespoke Longitude Designs)

### 4. Meridian-900 (Custom-Built Flagship Timetable Ocean Cruise Ship)
- Build: Bespoke Longitude hull and interior designed by Mei Tanaka's studio; built across two contracted yards (6 ocean cruise ships delivered by 2032 after the late shipyard adjustment).
- Role: Flagship ocean links (OC-1 North Atlantic, OC-2 Americas Atlantic, OC-3 Indian Ocean, OC-4 Coral & Tasman).
- Dimensions: 198.0 m length x 27.6 m beam x 6.4 m draft; 36,000 GT. 9 decks.
- Capacity: 900 guests in 450 all-exterior cabins (including 40 family suites, 60 nomad work-cabins, 24 step-free accessible cabins) + 320 crew.
- Propulsion: Dual-fuel green methanol-electric + 12 MWh LFP battery pack (zero-emission port manoeuvring) + 3 retractable 24 m Flettner wind-rotor sails (18% fuel saving on trade-wind routes) + 12 MW shore-power connection.
- Speed & Emissions: 19.5 knots service speed; 96 g CO2/passenger-km (vs 246 g short flight).
- Unit Cost: EUR 410 million.
- Detailed Deck-by-Deck Floorplan:
  - Deck 1 (Tank & Engineering): Dual-fuel methanol tanks, 12 MWh battery room, freshwater & waste-heat recovery plant.
  - Deck 2 (Service & Crew): Automated luggage rail-to-cabin transfer bay, provisions, crew mess and cabins.
  - Deck 3 (Meridian Concourse — Embarkation): Step-free wide gangway doors, Through Ticket interchange desk, customs/immigration check hall (border checks done on board), medical centre, tender launch bay.
  - Deck 4 (Promenade & Dining): Full-length Meridian Promenade (Brass handrail motif), Main Dining Hall (420 seats), Regional Market Kitchen (180 seats), Café & Bakery, 300-seat Meridian Theatre.
  - Deck 5 (Lower Cabin Deck): 160 exterior cabins + 20 accessible cabins + midship atrium gallery.
  - Deck 6 (Nomad & Family Deck): 150 exterior cabins + 60 Nomad Co-Working Suites (fibre/satellite link, standing desks, quiet booths) + 40 Family Connecting Suites + Kids' Horizon Lab.
  - Deck 7 (Upper Cabin & Library Deck): 140 balcony cabins + Two-storey Maritime Library & Map Room.
  - Deck 8 (Wellness & Open Air): Thermal spa, gym, 25 m lap pool, running track (400 m loop), sheltered winter garden.
  - Deck 9 (Bridge & Sky Horizon): Forward navigation bridge, 360-degree Sky Observation Lounge, bases of the 3 retractable Flettner wind-rotor sails, solar glass canopy.

### 5. Fjord-320 (Custom-Built High-Speed Zero-Emission Catamaran Ferry)
- Build: Bespoke lightweight carbon-composite twin-hull catamaran designed for fast regional sea corridors.
- Role: Express regional crossings (Baltic, Bay of Fundy, Salish Sea, Rio de la Plata, Korea Strait, Swahili Coast).
- Dimensions: 46.0 m length x 12.2 m beam x 1.9 m draft. 2 decks.
- Capacity: 320 seated passengers + 50 bicycles + luggage pods.
- Propulsion: Hydrogen fuel-cell + 2.4 MWh buffer battery; twin waterjets; zero tailpipe emissions.
- Speed: 28 knots service speed.
- Unit Cost: EUR 16 million.
- Floorplan:
  - Deck 1 (Main Cabin): Twin-hull wide step-free saloon, 220 seats with tables & power, luggage/bike bay, espresso bar.
  - Deck 2 (Panorama & Bridge): Forward wheelhouse, 100 quiet business/nomad seats, aft sheltered sun deck.

### 6. Estuary-180 (Custom-Built Ultra-Low-Wake Urban Water Bus)
- Build: Bespoke Longitude Metro vessel for intra-city harbour and river transit in all 6 hub cities and coastal gateways.
- Role: Local city transit (Rotterdam Maas, Halifax Harbour, Buenos Aires Delta, Singapore River, Mombasa Creeks, Auckland Waitemata).
- Dimensions: 24.0 m length x 6.8 m beam x 1.1 m draft. 1 enclosed deck + solar roof.
- Capacity: 180 passengers (110 seated, 70 standing, 8 wheelchair/stroller spaces, 20 bikes).
- Propulsion: 100% battery-electric (900 kWh) + 18 kW integrated solar roof; automated 4-minute pantograph charging at every pier.
- Speed: 14 knots; ultra-low-wake hull for urban canals and harbours.
- Unit Cost: EUR 4.2 million.
- Floorplan: Single flush step-free cabin with wide twin side doors (45-second boarding), wrap-around glass, bike rack fore, open aft viewing bench.
''',
  ),
  'fleet': (
    about: 'Vehicles per year, what one costs, what it emits',
    text: '''
mode,2028,2029,2030,2031,2032,price_each_million_eur,seats_or_berths,g_co2_per_passenger_km
Trains,12,26,44,63,84,31,420,9
Coaches,90,210,380,560,760,0.45,52,14
Ferries and river boats,8,18,31,45,60,14,260,38
Cruise ships,0,1,3,6,8,410,900,96

For comparison: a short flight emits 246 g, a petrol car 171 g.
''',
  ),
  'finance': (
    about: 'Revenue per mode, operating costs and depreciation, 2028 to 2032',
    text: '''
All amounts in millions of euros.

year,rail,coach,ferry,cruise,through_ticket_fees,operating_costs,depreciation
2028,180,60,45,0,12,410,35
2029,420,140,110,90,38,760,80
2030,760,240,205,260,85,1290,140
2031,1180,350,310,470,160,1840,205
2032,1640,470,430,690,260,2460,265

Passengers in millions: 2028 4.1; 2029 10.6; 2030 21.8; 2031 36.5; 2032 54.0.

Funding asked for: EUR 2,900 million. 46% ships and ferries, 34% trains,
12% stations and terminals, 5% coaches, 3% the ticketing platform.
''',
  ),
  'milestones': (
    about: 'What happens when, and the risks',
    text: '''
2026 Q4  Funding round closes
2027 Q2  First night train delivered; ticketing platform in public test
2028 Q1  Europe opens from Rotterdam
2028 Q3  North America opens from Halifax; first ocean link
2029 Q2  South America opens from Buenos Aires
2029 Q3  Asia-Pacific opens from Singapore
2030 Q3  First quarter with an operating profit in every open region
2031 Q1  Africa opens from Mombasa
2031 Q4  Oceania opens from Auckland: the line goes around the world
2032 Q4  Half of all energy from own solar and wind

Risks: ship deliveries slip (likely, high impact; two yards under contract);
border checks slow night trains (likely, medium; checks done on board);
energy prices (possible, high; half of it self-made by 2032);
low winter demand (possible, medium; ships and trains move hemisphere).
''',
  ),
  'late-changes': (
    about: 'Corrections from the board, newer than everything else',
    text: '''
From: Rafael Duarte
To: whoever is making the launch files

Three corrections from this morning's board meeting. They replace what the
other sources say. Please work them through everywhere, totals included.

1. The second shipyard can deliver two ships fewer. Cruise ships in 2032: 6,
   not 8. Cruise revenue in 2032: 620, not 690. Operating costs in 2032:
   2420, not 2460.
2. Singapore's terminal is late. Asia-Pacific opens in Q1 2030, not Q3 2029.
3. We now ask for EUR 2,800 million, not 2,900. The split stays the same.

Don't mention the old numbers or that they changed. The files are for people
who never saw them.
''',
  ),
};

/// What the model is asked, as the user's message in the chat.
const transitLaunchPrompt = r'''
Make the launch package for Longitude, a new transit company that is going
worldwide with trains, buses, local city transit, ferries, river boats and
cruise ships on one ticket — operating on a mondial scale, a regional scale,
and a local scale inside every hub and gateway city. Investors and city
governments get it tomorrow, and it has to look stunning: like one design
studio spent a month on it.

Everything you need is in the sources. Read all of them before you make
anything, and use only facts from them. Then build the complete launch package
with your tools:

1. `longitude-plan.docx`, the launch plan. A designed report of 8 to 16
   pages: a full-page illustrated cover, contents, the idea, the mondial and
   regional network, local intra-city transit plans (Longitude Metro in every
   hub and gateway city), maritime routes and ports, the fleet and vessel
   catalogue (comparing ships and cruise ships to purchase/refit vs.
   custom-build, with full technical specs and deck-by-deck floorplans), the
   money, the milestones and risks, the people, and a closing page. At least
   two charts and two drawings (including ship deck floorplan diagrams).
2. `longitude-model.xlsx`, the business model. At least five sheets that
   belong together: a dashboard someone understands in ten seconds, the
   finances, the fleet (including purchased vs. custom-built vessels), the
   network (mondial, regional, city transit, and maritime ports), and a
   what-if sheet with inputs that recalculate 2032. Every total, share and
   result is a live formula. At least three charts.
3. `longitude-pitch.pptx`, the pitch. 10 to 14 slides that tell one story,
   with speaker notes on every slide, at least three native charts, and no
   two neighbouring slides with the same composition. Cover mondial corridors,
   local city transit, maritime routes and ports, and the purchased vs.
   custom-built ship classes. Draw the trains, ships and maps yourself from
   shapes.
4. Very detailed `.png` route and transit maps (`draw_image`, high-resolution
   1920x1080 or larger). Create at least four `.png` files, each drawn with
   cartographic precision, legends, stops, ports, headways, distances and
   interchange markers:
   - `route-mondial.png`: the full mondial-scale global transit network across
     all six continents, showing every hub, continental rail/coach corridor,
     and all ocean cruise links and ports.
   - `route-maritime-ports.png`: a detailed maritime chart of all ocean cruise
     routes, regional ship/ferry/river routes, and primary deep-water ports
     with berth and shore-power callouts.
   - `route-city-local.png`: detailed local-scale intra-city transit maps for
     the hub cities (trams, light rail, electric BRT loops, harbour/river
     water buses, and rail-to-port-to-city interchanges).
   - `vessel-floorplans.png` (and any additional per-region route `.png` maps
     you want to include): detailed architectural deck-by-deck floorplans and
     side-profile cutaways of the purchased and custom-built ships and cruise
     ships (including Meridian-900, Horizon-600, Strait-400, Delta-260,
     Fjord-320 and Estuary-180).
5. Detailed 3D `.glb` models of the ships and cruise ships Longitude will
   purchase and custom-build (`build_model` in Blender). Create at least two
   `.glb` files — at minimum the custom-built flagship ocean cruise ship
   (`meridian-900.glb`, with its 9 tiered decks, promenade, sky lounge and
   3 retractable Flettner rotor sails in Longitude livery) and at least one
   purchased or custom-built ferry/ship (such as `delta-260.glb`,
   `strait-400.glb`, `horizon-600.glb`, `fjord-320.glb` or `estuary-180.glb`).
6. A file of your own choice that shows Longitude at a glance. You decide
   what it is and what it is called: an interactive mondial-to-local journey
   planner, a travel poster, a ticket, a port timetable board, anything. It
   must be an `.svg` or `.html` file, and it must be the one people put on
   their wall or pass around.
7. `longitude-film.mp4`, a launch film of 25 to 45 seconds, animated by you.
   It needs a beginning, a build and an ending with the tagline, moving
   vehicles (trains, city trams, ferries and cruise ships) and landscapes,
   and smooth motion in every second of it.

How it has to look:

- The brand source is the set theme. Create every file with exactly those
  colours and fonts, and use its motif in all of them, so that they are
  clearly one family.
- Decorate. Illustrated covers and section openers, big numbers, colour
  blocks, drawn vehicles and horizons, richly detailed maps and deck plans,
  well-made tables and charts in the brand's colours. No default styling, no
  empty white pages, no walls of text, no slides of bullet points.
- Be precise. Aligned edges, equal gaps, nothing overlapping by accident,
  nothing running out of its box, strong contrast everywhere.

Work in steps: a slide or two, a section, one sheet, one `.png` map, or one
3D `.glb` ship model per call, so the files grow while I watch. Say in a short
sentence what you are about to do before each part. Read what the tools answer:
they tell you where text doesn't fit and which calls failed. Fix those before
you go on. Call `finish` when all deliverables are done and you would be proud
to send them.
''';

/// How the model works, before the user's message.
const _toolSystemPrompt = r'''
You are Luma, the assistant in the luma app. You make real files with your
tools while the user watches them grow beside the chat.

- Files exist only through your tools. Nothing you write in the chat ends up
  in a file.
- Every answer to a call shows the file's parts with their indices (from 0),
  and warnings about the part you just changed. Use those indices for
  `insert`, `replace` and `delete`.
- A call that fails changes nothing. Read the reason, then send a corrected
  call rather than the same one.
- Keep a single call under about 15,000 characters. A longer one can be cut
  off, and then it is lost.
- You work alone from here on: don't ask questions, and don't stop before
  you have called `finish`.

MEASUREMENTS AND COLOURS

- Positions and sizes are in inches. A slide is 13.333 wide and 7.5 high,
  (0, 0) is its top left corner. A Word page is A4: 8.27 by 11.69.
- Text sizes are in points. Elements are drawn in order, later ones on top.
- A colour is a name from the theme you created the file with, or a hex value
  such as #17A2A2; #17A2A280 is half transparent. A fill can also be a
  gradient: "midnight > tide @ 90" runs from top to bottom, 0 from left to
  right.
- In any text, **bold** and *italic* work, and \n starts a new line.
''';

/// Added when ScaleDown Toolcall makes the calls.
const _scaleDownSystemPrompt = r'''

HOW YOU USE THE TOOLS

You don't call tools yourself. You write what should happen, and ScaleDown
Toolcall, a small model that only makes tool calls, turns each step into the
call. Write every step exactly like this:

### Step
One or two plain sentences: which tool to use, on which file, and where
(append, insert, replace or delete, at which index, which sheet).
```
the content of the call
```

For example: "Use edit_slides on pitch.pptx to replace the slide at index 4."

- One step is one call. All steps of a reply are turned into calls together
  and carried out in order, and how often that can be done is limited. So put
  every step in a reply that doesn't need a result you haven't seen yet, up to
  12 of them, then stop: you get all the results at once. Read all the sources
  in one reply, for example, and work on several files in one reply.
- Count an index as it will be after the steps above it in the same reply.
- A reply that is cut off loses its last step, so spread very large blocks
  over more replies.
- Toolcall only sees the sentences. Name the file and every other small value
  there (file, action, at, count, sheet, name, title). The block goes to the
  tool as you wrote it, so it holds only the large part listed for the tool
  under "block". A tool without a block gets none.
- Write every index and length as a number, and every file and sheet name in
  full. A call that says something your sentences don't is refused, so that
  nothing is overwritten by mistake.
- Where a block is plain code, write it as it is: nothing to escape.
- Anything before the first `### Step` is shown to the user as your message.
''';
