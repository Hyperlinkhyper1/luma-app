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

- Longitude Rail: high-speed day trains and night trains with cabins.
- Longitude Coach: electric coaches from the last station to the last town.
- Longitude Ferry: battery ferries on short crossings and river boats in
  the great deltas.
- Longitude Cruise: small ocean ships (900 guests) that sail to a timetable,
  as part of a journey, not in circles.
- The Through Ticket: one price, one code, every mode.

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
    about: 'The six launch regions: hub, opening quarter, modes, cities',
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
worldwide with trains, buses, boats and cruise ships on one ticket. Investors
and city governments get it tomorrow, and it has to look stunning: like one
design studio spent a month on it.

Everything you need is in the sources. Read all of them before you make
anything, and use only facts from them. Then make five files with your tools:

1. `longitude-plan.docx`, the launch plan. A designed report of 7 to 12
   pages: a full-page illustrated cover, contents, the idea, the network, the
   fleet, the money, the milestones and risks, the people, and a closing
   page. At least two charts and two drawings of your own.
2. `longitude-model.xlsx`, the business model. At least five sheets that
   belong together: a dashboard someone understands in ten seconds, the
   finances, the fleet, the network, and a what-if sheet with inputs that
   recalculate 2032. Every total, share and result is a live formula. At
   least three charts.
3. `longitude-pitch.pptx`, the pitch. 10 to 14 slides that tell one story,
   with speaker notes on every slide, at least three native charts, and no
   two neighbouring slides with the same composition. Draw the trains, ships
   and maps yourself from shapes.
4. A file of your own choice that shows Longitude at a glance. You decide
   what it is and what it is called: a world route map, a travel poster, an
   interactive journey planner, a ticket, a cutaway ship, anything. It must
   be an `.svg` or `.html` file, and it must be the one people put on their
   wall or pass around.
5. `longitude-film.mp4`, a launch film of 25 to 45 seconds, animated by you.
   It needs a beginning, a build and an ending with the tagline, moving
   vehicles and landscapes, and smooth motion in every second of it.

How it has to look:

- The brand source is the set theme. Create every file with exactly those
  colours and fonts, and use its motif in all five, so that they are clearly
  one family.
- Decorate. Illustrated covers and section openers, big numbers, colour
  blocks, drawn vehicles and horizons, maps, well-made tables and charts in
  the brand's colours. No default styling, no empty white pages, no walls of
  text, no slides of bullet points.
- Be precise. Aligned edges, equal gaps, nothing overlapping by accident,
  nothing running out of its box, strong contrast everywhere.

Work in steps: a slide or two, a section, or one sheet per call, so the files
grow while I watch. Say in a short sentence what you are about to do before
each part. Read what the tools answer: they tell you where text doesn't fit
and which calls failed. Fix those before you go on. Call `finish` when all
five files are done and you would be proud to send them.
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

- One step is one call. Put 1 to 4 steps in a reply, then stop: you get the
  results, and go on from there.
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
