import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/airline_tycoon/airline_game_state.dart';
import 'package:luma/features/plugins/installed/airline_tycoon/data/aircraft.dart';
import 'package:luma/features/plugins/installed/airline_tycoon/data/airport_catalog.dart';
import 'package:luma/features/plugins/installed/airline_tycoon/sim/airport_world.dart';
import 'package:luma/features/plugins/installed/airline_tycoon/sim/airport_contracts.dart';

/// The starter airport's floor zoned as [zone].
AirportZone zoned(AirportWorld world, String zone) =>
    world.zones.firstWhere((z) => z.zone == zone);

/// The biggest section of terminal with no zone painted on it: the main
/// hall of the starter airport.
AirportFacility mainHall(AirportWorld world) => world.halls
    .where((h) => world.zoneAt(h.cx, h.cy) == null)
    .reduce((a, b) => b.width * b.depth > a.width * a.depth ? b : a);

/// The terminal section [f] stands in.
AirportFacility hallOf(AirportWorld world, AirportFacility f) =>
    world.halls.firstWhere((h) => h.contains(f.cx, f.cy));

/// Signs an offer and places its flights on the first stand that fits, an
/// hour from now: the one-step contract flow the older tests assume.
String? signAndPlace(
  AirportWorld world,
  AirlineGameState airline,
  String offerId, {
  double? at,
}) {
  final error = world.acceptContract(airline, offerId);
  if (error != null) return error;
  final c = world.contracts.last;
  final stand = world.stands.firstWhere(
    (s) => s.connected && world.standAccepts(s, c.offer.model),
  );
  return world.placeContract(c.id, stand.id, at ?? world.time + 60);
}

void main() {
  final catalog = AirportCatalog.parse(
    File('assets/airline_tycoon/airports.json').readAsStringSync(),
  );
  late AirportWorld world;
  late AirlineGameState airline;
  setUp(() {
    world = AirportWorld.starter();
    airline = AirlineGameState(airlineName: 'Test Air', hubIata: 'AMS');
    airline.fleet.add(
      OwnedAircraft(
        id: 'ac1',
        registration: 'PH-TEST',
        modelId: 'atr72',
        purchasedDay: 1,
      ),
    );
    airline.routes.add(
      AirlineRoute(id: 'rt1', destIata: 'LHR', fareEur: 75, openedDay: 1),
    );
  });

  test('starter has connected stands and a usable terminal', () {
    expect(world.stands.where((s) => s.connected), hasLength(2));
    for (final kind in [
      'entrance',
      'checkIn',
      'security',
      'boardingGate',
      'fuelDepot',
      'baggage',
    ]) {
      expect(world.hasService(kind), isTrue, reason: kind);
    }
    expect(world.contractBlocker('coastal'), isNull);
    expect(world.contractBlocker('aurora'), isNotNull);
  });

  test('multi-day catch-up uses each day fuel prices just like live play', () {
    expect(
      world.schedule(
        airline,
        catalog,
        aircraftId: 'ac1',
        routeId: 'rt1',
        departure: 500,
      ),
      isNull,
    );
    expect(
      world.schedule(
        airline,
        catalog,
        aircraftId: 'ac1',
        routeId: 'rt1',
        departure: 1940,
      ),
      isNull,
    );
    final copy = AirportWorld.fromJson(world.toJson());
    final other = AirlineGameState.fromJson(airline.toJson());
    world.advance(2500, airline, catalog);
    for (var i = 0; i < 250; i++) {
      copy.advance(10, other, catalog);
    }
    expect(other.cashEur, airline.cashEur);
    expect(
      other.history.map((h) => h.toJson()),
      airline.history.map((h) => h.toJson()),
    );
    expect(copy.ledger, world.ledger);
  });

  test('moving a custom length taxiway retains its size under rotation', () {
    final taxi = world.ofKind('taxiway').first;
    expect(taxi.depth, 1700);
    expect(
      world.build(airline, taxi.kind, -800, 1000, 1, moving: taxi.id),
      isNull,
    );
    expect(world.facility(taxi.id)!.width, 1700);
    expect(world.facility(taxi.id)!.depth, 20);
  });

  test('owned flights return through the airport and settle each leg once', () {
    expect(
      world.schedule(
        airline,
        catalog,
        aircraftId: 'ac1',
        routeId: 'rt1',
        departure: 500,
      ),
      isNull,
    );
    world.advance(220, airline, catalog);
    expect(world.flights.single.stage, 'enRoute');
    expect(world.ledger.where((e) => e['category'] == 'tickets'), hasLength(1));
    final saved = AirportWorld.fromJson(world.toJson());
    final other = AirlineGameState.fromJson(airline.toJson());
    world.advance(700, airline, catalog);
    saved.advance(700, other, catalog);
    expect(world.flights.single.stage, 'completed');
    expect(world.flights.single.returnSettled, isTrue);
    expect(world.ledger.where((e) => e['category'] == 'tickets'), hasLength(2));
    expect(airline.flightsFlownEver, 2);
    expect(other.cashEur, airline.cashEur);
    expect(world.reservations, isEmpty);
  });

  test('a blocked security route prevents passengers from boarding', () {
    signAndPlace(world, airline, 'coastal');
    world.facilities.removeWhere((f) => f.kind == 'security');
    world.resolveConnections();
    world.advance(120, airline, catalog);
    expect(world.flights.first.boarded, 0);
    expect(world.passengers.any((p) => p.stage == 'checkIn'), isTrue);
  });

  test('vehicles drive back before accepting another service job', () {
    signAndPlace(world, airline, 'coastal');
    var sawReturning = false;
    for (var i = 0; i < 400; i++) {
      world.advance(.5, airline, catalog);
      for (final v in world.vehicles) {
        if (v.returning) {
          sawReturning = true;
          expect(v.flightId, isNotNull);
          expect(v.path, isNotEmpty);
        }
      }
    }
    expect(sawReturning, isTrue);
  });

  test('contract serves passengers and settles once per flight', () {
    expect(signAndPlace(world, airline, 'coastal'), isNull);
    expect(world.flights, hasLength(7));
    world.advance(400, airline, catalog);
    expect(
      world.flights.first.stage,
      'completed',
      reason: world.flights.first.issue,
    );
    expect(world.flights.first.boarded, greaterThan(0));
    final id = world.flights.first.id;
    expect(
      world.ledger.where(
        (e) =>
            e['category'] == 'handling' && '${e['description']}'.contains(id),
      ),
      hasLength(1),
    );
    final loaded = AirportWorld.fromJson(
      jsonDecode(jsonEncode(world.toJson())) as Map<String, dynamic>,
    );
    loaded.advance(10, airline, catalog);
    expect(
      loaded.ledger.where(
        (e) =>
            e['category'] == 'handling' && '${e['description']}'.contains(id),
      ),
      hasLength(1),
    );
  });

  test('event catch-up and incremental ticks produce identical books', () {
    signAndPlace(world, airline, 'coastal');
    final incremental = AirportWorld.fromJson(world.toJson());
    final otherAirline = AirlineGameState.fromJson(airline.toJson());
    world.advance(450, airline, catalog);
    for (var i = 0; i < 450; i++) {
      incremental.advance(1, otherAirline, catalog);
    }
    expect(otherAirline.cashEur, airline.cashEur);
    expect(incremental.ledger, world.ledger);
    expect(
      incremental.flights.map((f) => f.stage),
      world.flights.map((f) => f.stage),
    );
    expect(otherAirline.passengersCarriedEver, airline.passengersCarriedEver);
  });

  test('stand conflicts and impossible aircraft rotations are rejected', () {
    expect(
      world.schedule(
        airline,
        catalog,
        aircraftId: 'ac1',
        routeId: 'rt1',
        departure: 500,
      ),
      isNull,
    );
    expect(
      world.schedule(
        airline,
        catalog,
        aircraftId: 'ac1',
        routeId: 'rt1',
        departure: 550,
      ),
      contains('aircraft'),
    );
    airline.fleet.add(
      OwnedAircraft(
        id: 'ac2',
        registration: 'PH-TWO',
        modelId: 'atr72',
        purchasedDay: 1,
      ),
    );
    expect(
      world.schedule(
        airline,
        catalog,
        aircraftId: 'ac2',
        routeId: 'rt1',
        departure: 500,
        standId: world.flights.first.standId,
      ),
      contains('stand'),
    );
  });

  test('disconnected taxiway cannot accept a contract', () {
    world.facilities.removeWhere((f) => f.kind == 'taxiway');
    world.resolveConnections();
    expect(world.stands.every((s) => !s.connected), isTrue);
    expect(world.acceptContract(airline, 'coastal'), isNotNull);
    expect(world.flights, isEmpty);
  });

  test(
    'service shortage causes a penalty and leaves no stuck reservations',
    () {
      signAndPlace(world, airline, 'coastal');
      world.vehicles.removeWhere((v) => v.kind == 'fuel');
      world.advance(420, airline, catalog);
      expect(world.flights.first.stage, 'cancelled');
      expect(world.ledger.any((e) => e['category'] == 'penalty'), isTrue);
      expect(
        world.reservations.values,
        isNot(contains(world.flights.first.id)),
      );
    },
  );

  test('an imminent flight protects infrastructure from removal only', () {
    signAndPlace(world, airline, 'coastal');
    final terminal = world.ofKind('terminal').first;
    expect(world.demolish(airline, terminal.id), isNotNull);
    final stand = world.stands.first;
    expect(
      world.build(airline, stand.kind, 400, 400, 0, moving: stand.id),
      isNull,
      reason: 'anything can be moved while in use',
    );
  });

  test('a moved terminal takes its furnishings along, turned with it', () {
    final terminal = world.ofKind('terminal').first;
    final inside = world.facilities
        .where((f) => f.interior && terminal.contains(f.x, f.y))
        .map((f) => f.id)
        .toList();
    expect(inside, isNotEmpty);
    expect(
      world.build(airline, 'terminal', 1000, 1000, 1, moving: terminal.id),
      isNull,
    );
    final moved = world.facility(terminal.id)!;
    expect((moved.width, moved.depth), (60.0, 120.0));
    for (final id in inside) {
      final f = world.facility(id)!;
      expect(
        moved.contains(f.x, f.y) &&
            moved.contains(f.x + f.width, f.y + f.depth),
        isTrue,
        reason: '$id stays inside',
      );
      expect(f.rotation, 1);
    }
  });

  test('furniture must fit inside terminals and may not overlap', () {
    final cash = airline.cashEur;
    expect(world.build(airline, 'security', 1000, 1000, 0), isNotNull);
    final existing = world.ofKind('security').first;
    expect(
      world.build(airline, 'security', existing.x, existing.y, 0),
      isNotNull,
    );
    expect(airline.cashEur, cash);
    expect(world.build(airline, 'seating', -220, 5, 1), isNull);
    expect(world.facilities.last.rotation, 1);
    expect(world.facilities.last.width, 4);
  });

  test('contract cancellation charges each unserved flight once', () {
    signAndPlace(world, airline, 'coastal');
    final cash = airline.cashEur, c = world.contracts.single;
    expect(world.cancelContract(airline, c.id), isNull);
    expect(airline.cashEur, cash - 7 * c.offer.penalty);
    expect(world.cancelContract(airline, c.id), isNotNull);
    world.advance(1440, airline, catalog);
    expect(world.ledger.where((e) => e['category'] == 'penalty'), hasLength(7));
  });

  test('two arrivals never hold the same runway concurrently', () {
    signAndPlace(world, airline, 'coastal');
    final first = world.flights.first;
    world.flights.add(
      AirportFlight(
        id: 'extra',
        carrier: 'Test Air',
        modelId: 'atr72',
        standId: world.stands.last.id,
        arrival: first.arrival,
        departure: first.departure,
        passengers: 20,
      ),
    );
    for (var i = 0; i < 120; i++) {
      world.advance(1, airline, catalog);
      final using = world.flights.where(
        (f) => [
          'landing',
          'taxiIn',
          'pushback',
          'taxiOut',
          'departing',
        ].contains(f.stage),
      );
      expect(using.length, lessThanOrEqualTo(1));
    }
  });

  test(
    'save during servicing preserves resource work and later settlement',
    () {
      signAndPlace(world, airline, 'coastal');
      world.advance(80, airline, catalog);
      final restored = AirportWorld.fromJson(
        jsonDecode(jsonEncode(world.toJson())) as Map<String, dynamic>,
      );
      final other = AirlineGameState.fromJson(airline.toJson());
      world.advance(250, airline, catalog);
      restored.advance(250, other, catalog);
      expect(other.cashEur, airline.cashEur);
      expect(restored.ledger, world.ledger);
    },
  );

  test('every buildable has a menu category and stands know their limits', () {
    const categories = {
      'airfield',
      'apron',
      'services',
      'terminal',
      'interior',
      'shops',
      'decor',
    };
    for (final def in airportFacilities) {
      expect(categories, contains(def.category), reason: def.kind);
      expect(
        def.interior,
        ['interior', 'shops', 'decor'].contains(def.category),
        reason: def.kind,
      );
    }
    final regional = AirportFacility(
      id: 'r',
      kind: 'standRegional',
      x: 0,
      y: 0,
    );
    expect(world.standAccepts(regional, aircraftModelById('atr72')!), isTrue);
    expect(
      world.standAccepts(regional, aircraftModelById('a320neo')!),
      isFalse,
    );
    expect(
      world.standAccepts(world.stands.first, aircraftModelById('b787_9')!),
      isTrue,
    );
  });

  test('a jet bridge stand has to touch the main hall', () {
    final terminal = world.ofKind('terminal').first;
    expect(
      world.build(airline, 'standContact', 500, 500, 0),
      contains('main hall'),
    );
    expect(
      world.build(airline, 'standContact', terminal.x + 40, terminal.y - 65, 0),
      isNull,
    );
    expect(world.ofKind('standContact'), hasLength(1));
    expect(world.stands, hasLength(3));
  });

  test('scheduled flights move between stands only into free slots', () {
    expect(signAndPlace(world, airline, 'coastal'), isNull);
    final flight = world.flights.first;
    final other = world.stands.firstWhere((s) => s.id != flight.standId);
    expect(world.reassignFlight(flight.id, other.id), isNull);
    expect(world.flights.first.standId, other.id);
    expect(world.flights.first.arrival, flight.arrival);
    expect(world.flights, hasLength(7));

    airline.fleet.add(
      OwnedAircraft(
        id: 'ac2',
        registration: 'PH-TWO',
        modelId: 'atr72',
        purchasedDay: 1,
      ),
    );
    final free = flight.arrival + 700;
    final stands = world.stands;
    expect(
      world.schedule(
        airline,
        catalog,
        aircraftId: 'ac1',
        routeId: 'rt1',
        departure: free,
        standId: stands.first.id,
      ),
      isNull,
    );
    expect(
      world.schedule(
        airline,
        catalog,
        aircraftId: 'ac2',
        routeId: 'rt1',
        departure: free,
        standId: stands.last.id,
      ),
      isNull,
    );
    final mine = world.flights.last;
    expect(world.reassignFlight(mine.id, stands.first.id), contains('busy'));
    expect(world.reassignFlight(mine.id, 'nope'), isNotNull);
    expect(world.flights.last.standId, stands.last.id);

    final busy = world.flights.first;
    world.advance(busy.arrival - world.time + 1, airline, catalog);
    expect(world.flights.first.stage, isNot('scheduled'));
    expect(
      world.reassignFlight(world.flights.first.id, mine.standId),
      contains('not arrived'),
    );
  });

  test('a staffed counter replaces the check-in desks', () {
    final hall = zoned(world, 'arrival');
    world.facilities.removeWhere((f) => f.kind == 'checkIn');
    world.resolveConnections();
    expect(world.hasService('checkIn'), isFalse);
    expect(
      world.build(airline, 'checkInCounter', hall.x + 4, hall.y + 8, 0),
      isNull,
    );
    expect(world.hasService('checkIn'), isTrue);
    final counter = world.ofKind('checkInCounter').single;
    expect(signAndPlace(world, airline, 'coastal'), isNull);
    var used = false;
    for (var i = 0; i < 400 && !used; i++) {
      world.advance(1, airline, catalog);
      used = world.passengers.any((p) => p.facilityId == counter.id);
    }
    expect(used, isTrue);
    world.advance(400, airline, catalog);
    expect(world.flights.first.boarded, greaterThan(0));
  });

  test('ticket machines share the check-in queue with the desks', () {
    final hall = zoned(world, 'arrival');
    expect(
      world.build(airline, 'ticketMachine', hall.x + 4, hall.y + 8, 0),
      isNull,
    );
    final kiosk = world.ofKind('ticketMachine').single;
    expect(kiosk.connected, isTrue);
    // A long queue at the desks sends travellers to the machine instead.
    world.queues[world.ofKind('checkIn').single.id] = world.time + 600;
    signAndPlace(world, airline, 'coastal');
    var used = false;
    for (var i = 0; i < 400 && !used; i++) {
      world.advance(1, airline, catalog);
      used = world.passengers.any((p) => p.facilityId == kiosk.id);
    }
    expect(used, isTrue);
  });

  group('baggage reclaim', () {
    AirportContract reclaimContract() {
      final c = AirportContract(
        id: 'reclaim',
        offer: const AirportOffer(
          id: 'reclaim',
          carrier: 'Coastal Connect',
          modelId: 'atr72',
          type: AirportOffer.charter,
          flights: 1,
          slot: 'ALL',
          passengers: 60,
          fee: 42000,
          penalty: 12000,
          requiredServices: ['fuelDepot', 'baggage', 'baggageCarousel'],
        ),
        signedDay: 1,
      );
      world.contracts.add(c);
      return c;
    }

    test('medium and long-haul offers need a carousel', () {
      expect(world.contractBlocker('meridian'), contains('carousel'));
      for (var day = 1; day < 30; day++) {
        for (final o in offersPublishedOn(day)) {
          expect(
            o.requiredServices.contains('baggageCarousel'),
            o.haul != 'SH',
            reason: o.id,
          );
        }
      }
    });

    test('arrivals wait for bags, collect them and leave', () {
      final hall = zoned(world, 'departure');
      expect(
        world.build(airline, 'baggageCarousel', hall.x + 4, hall.y + 8, 0),
        isNull,
      );
      final carousel = world.ofKind('baggageCarousel').single;
      expect(carousel.connected, isTrue);
      final c = reclaimContract();
      expect(
        world.placeContract(c.id, world.stands.first.id, world.time + 60),
        isNull,
      );
      final seen = <String>{};
      var collectedWhileBagsOut = false;
      for (var i = 0; i < 400; i++) {
        world.advance(1, airline, catalog);
        final arrivals = world.passengers.where((p) => p.arriving).toList();
        seen.addAll(arrivals.map((p) => p.stage));
        expect(
          world.carouselLoad(carousel.id),
          lessThanOrEqualTo(carouselCapacity),
        );
        if (arrivals.any((p) => p.stage == 'collecting')) {
          collectedWhileBagsOut |= world.flights.single.serviced.contains(
            'baggage',
          );
        }
      }
      expect(seen, containsAll(['reclaim', 'collecting', 'leaving']));
      expect(collectedWhileBagsOut, isTrue);
      expect(world.passengers.where((p) => p.arriving), isEmpty);
      expect(world.flights.single.stage, 'completed');
    });

    test('a full carousel keeps the next arrivals waiting', () {
      final hall = zoned(world, 'departure');
      world.build(airline, 'baggageCarousel', hall.x + 4, hall.y + 8, 0);
      final carousel = world.ofKind('baggageCarousel').single;
      final c = reclaimContract();
      world.placeContract(c.id, world.stands.first.id, world.time + 60);
      for (var n = 0; n < carouselCapacity; n += 10) {
        world.passengers.add(
          AirportPassengerGroup(
              'busy$n',
              'elsewhere',
              10,
              carousel.cx,
              carousel.cy,
            )
            ..arriving = true
            ..stage = 'reclaim'
            ..facilityId = carousel.id
            ..nextEvent = 1e9,
        );
      }
      world.advance(200, airline, catalog);
      final waiting = world.passengers.where(
        (p) => p.arriving && p.flightId != 'elsewhere',
      );
      expect(waiting, isNotEmpty);
      expect(
        waiting.every((p) => const {'deplaning', 'arrived'}.contains(p.stage)),
        isTrue,
      );
      expect(waiting.any((p) => p.stage == 'arrived'), isTrue);
      expect(world.carouselLoad(carousel.id), carouselCapacity);
    });
  });

  test('food carts sell cheap snacks in tight corners', () {
    final terminal = mainHall(world);
    expect(
      world.build(airline, 'foodCart', terminal.x + 50, terminal.y + 20, 0),
      isNull,
    );
    signAndPlace(world, airline, 'coastal');
    world.advance(400, airline, catalog);
    expect(
      world.ledger.where((e) => e['description'] == 'Food cart sales'),
      isNotEmpty,
    );
  });

  test('coffee to-go stalls sell to passengers on the way to the gate', () {
    final terminal = mainHall(world);
    expect(
      world.build(airline, 'coffeeToGo', terminal.x + 50, terminal.y + 30, 0),
      isNull,
    );
    signAndPlace(world, airline, 'coastal');
    world.advance(400, airline, catalog);
    expect(
      world.ledger.where((e) => e['description'] == 'Coffee to-go sales'),
      isNotEmpty,
    );
  });

  test('restaurants serve instead of the café', () {
    world.facilities.removeWhere((f) => f.kind == 'cafe');
    world.resolveConnections();
    final terminal = mainHall(world);
    expect(
      world.build(airline, 'restaurant', terminal.x + 50, terminal.y + 30, 0),
      isNull,
    );
    signAndPlace(world, airline, 'coastal');
    world.advance(400, airline, catalog);
    expect(
      world.ledger.where((e) => e['description'] == 'Restaurant covers'),
      isNotEmpty,
    );
  });

  test('bins make the terminal cleaner and passengers happier', () {
    expect(world.cleanliness, .6);
    // No toilets costs satisfaction, so the bonus has room to show.
    world.facilities.removeWhere((f) => f.kind == 'toilets');
    world.resolveConnections();
    final plain = AirportWorld.fromJson(world.toJson());
    final plainAirline = AirlineGameState.fromJson(airline.toJson());
    final terminal = mainHall(world);
    for (var i = 0; i < 3; i++) {
      expect(
        world.build(
          airline,
          'bins',
          terminal.x + 40 + i * 4,
          terminal.y + 40,
          0,
        ),
        isNull,
      );
    }
    expect(world.cleanliness, closeTo(.72, .0001));
    expect(signAndPlace(world, airline, 'coastal'), isNull);
    expect(signAndPlace(plain, plainAirline, 'coastal'), isNull);
    world.advance(400, airline, catalog);
    plain.advance(400, plainAirline, catalog);
    expect(
      world.contracts.first.satisfaction,
      greaterThan(plain.contracts.first.satisfaction),
    );
  });

  test('information desks raise passenger satisfaction', () {
    expect(world.infoDeskBonus, 0);
    world.facilities.removeWhere((f) => f.kind == 'toilets');
    world.resolveConnections();
    final plain = AirportWorld.fromJson(world.toJson());
    final plainAirline = AirlineGameState.fromJson(airline.toJson());
    final terminal = mainHall(world);
    expect(
      world.build(airline, 'infoDesk', terminal.x + 60, terminal.y + 40, 0),
      isNull,
    );
    expect(world.infoDeskBonus, .02);
    expect(signAndPlace(world, airline, 'coastal'), isNull);
    expect(signAndPlace(plain, plainAirline, 'coastal'), isNull);
    world.advance(400, airline, catalog);
    plain.advance(400, plainAirline, catalog);
    expect(
      world.contracts.first.satisfaction,
      greaterThan(plain.contracts.first.satisfaction),
    );
  });

  test('vending machines stand in for the café', () {
    world.facilities.removeWhere((f) => f.kind == 'cafe');
    world.resolveConnections();
    final terminal = mainHall(world);
    expect(
      world.build(
        airline,
        'vendingMachine',
        terminal.x + 60,
        terminal.y + 40,
        0,
      ),
      isNull,
    );
    signAndPlace(world, airline, 'coastal');
    world.advance(400, airline, catalog);
    expect(
      world.ledger.where((e) => e['description'] == 'Vending machines'),
      isNotEmpty,
    );
    expect(
      world.ledger.where((e) => e['description'] == 'Terminal café'),
      isEmpty,
    );
  });

  test('fashion boutiques sell to passengers after security', () {
    final terminal = mainHall(world);
    expect(
      world.build(airline, 'clothingShop', terminal.x + 60, terminal.y + 40, 0),
      isNull,
    );
    signAndPlace(world, airline, 'coastal');
    world.advance(400, airline, catalog);
    expect(
      world.ledger.where((e) => e['description'] == 'Fashion boutique sales'),
      isNotEmpty,
    );
  });

  test('luxury boutiques sell to passengers after security', () {
    final terminal = mainHall(world);
    expect(
      world.build(
        airline,
        'luxuryBoutique',
        terminal.x + 60,
        terminal.y + 40,
        0,
      ),
      isNull,
    );
    signAndPlace(world, airline, 'coastal');
    world.advance(400, airline, catalog);
    expect(
      world.ledger.where((e) => e['description'] == 'Luxury boutique sales'),
      isNotEmpty,
    );
  });

  test('arcades earn tokens and lift the mood of the wait', () {
    final terminal = mainHall(world);
    expect(
      world.build(airline, 'arcade', terminal.x + 60, terminal.y + 40, 0),
      isNull,
    );
    world.facilities.removeWhere((f) => f.kind == 'seating');
    world.resolveConnections();
    signAndPlace(world, airline, 'coastal');
    world.advance(400, airline, catalog);
    expect(
      world.ledger.where((e) => e['description'] == 'Arcade tokens'),
      isNotEmpty,
    );
  });

  test('casinos earn wagers and lift the mood of the wait', () {
    final terminal = mainHall(world);
    expect(
      world.build(airline, 'casino', terminal.x + 60, terminal.y + 40, 0),
      isNull,
    );
    world.facilities.removeWhere((f) => f.kind == 'seating');
    world.resolveConnections();
    signAndPlace(world, airline, 'coastal');
    world.advance(400, airline, catalog);
    expect(
      world.ledger.where((e) => e['description'] == 'Casino wagers'),
      isNotEmpty,
    );
  });

  test('VIP lounges host passengers before boarding', () {
    final terminal = mainHall(world);
    expect(
      world.build(airline, 'vipLounge', terminal.x + 60, terminal.y + 40, 0),
      isNull,
    );
    world.facilities.removeWhere((f) => f.kind == 'seating');
    world.resolveConnections();
    signAndPlace(world, airline, 'coastal');
    world.advance(400, airline, catalog);
    expect(
      world.ledger.where((e) => e['description'] == 'VIP lounge access'),
      isNotEmpty,
    );
  });

  test('duty-free food halls sell to passengers after security', () {
    final terminal = mainHall(world);
    expect(
      world.build(airline, 'foodShop', terminal.x + 60, terminal.y + 30, 0),
      isNull,
    );
    signAndPlace(world, airline, 'coastal');
    world.advance(400, airline, catalog);
    expect(
      world.ledger.where(
        (e) => e['description'] == 'Duty-free food & drink sales',
      ),
      isNotEmpty,
    );
  });

  test('perfume boutiques sell to a quarter of each group', () {
    final terminal = mainHall(world);
    expect(
      world.build(airline, 'perfumeShop', terminal.x + 60, terminal.y + 30, 0),
      isNull,
    );
    signAndPlace(world, airline, 'coastal');
    world.advance(400, airline, catalog);
    final sales = world.ledger.where(
      (e) => e['description'] == 'Perfume sales',
    );
    expect(sales, isNotEmpty);
    for (final e in sales) {
      expect((e['amount'] as num) % 90, 0);
    }
  });

  test('flower shops sell to passengers after security', () {
    final terminal = mainHall(world);
    expect(
      world.build(airline, 'flowerShop', terminal.x + 60, terminal.y + 30, 0),
      isNull,
    );
    signAndPlace(world, airline, 'coastal');
    world.advance(400, airline, catalog);
    expect(
      world.ledger.where((e) => e['description'] == 'Flower shop sales'),
      isNotEmpty,
    );
  });

  test('newsstand kiosks sell to passengers after security', () {
    final terminal = mainHall(world);
    expect(
      world.build(airline, 'kiosk', terminal.x + 60, terminal.y + 40, 0),
      isNull,
    );
    signAndPlace(world, airline, 'coastal');
    world.advance(400, airline, catalog);
    expect(
      world.ledger.where((e) => e['description'] == 'Newsstand sales'),
      isNotEmpty,
    );
  });

  test('duty-free shops earn from passengers on their way to the gate', () {
    final terminal = mainHall(world);
    expect(
      world.build(airline, 'shop', terminal.x + 60, terminal.y + 40, 0),
      isNull,
    );
    expect(world.ofKind('shop').single.connected, isTrue);
    signAndPlace(world, airline, 'coastal');
    world.advance(400, airline, catalog);
    expect(
      world.ledger.where((e) => e['description'] == 'Duty-free sales'),
      isNotEmpty,
    );
  });

  test('passengers walk in from the kerb through the entrance doors', () {
    final entrance = world.ofKind('entrance').single;
    final hall = hallOf(world, entrance);
    final door = world.entranceDoor(entrance)!;
    // The nearest outside wall of the entrance's section: the road side.
    expect(door.door[0], hall.x + hall.width);
    expect(door.kerb[0], door.door[0] + AirportWorld.kerbDistance);
    expect(door.kerb[1], door.door[1]);
    signAndPlace(world, airline, 'coastal');
    for (var i = 0; i < 200 && world.passengers.isEmpty; i++) {
      world.advance(1, airline, catalog);
    }
    final group = world.passengers.first;
    expect(group.path.first, door.kerb);
    expect(group.path[1], door.door);
    world.advance(400, airline, catalog);
    expect(world.flights.where((f) => f.boarded > 0), isNotEmpty);
  });

  group('customs, check-in and check-out are required', () {
    for (final kind in ['customs', 'checkOut', 'checkIn']) {
      test('no contracts and no own flights without $kind', () {
        world.facilities.removeWhere((f) => f.kind == kind);
        world.resolveConnections();
        expect(world.contractBlocker('coastal'), isNotNull);
        expect(
          world.schedule(
            airline,
            catalog,
            aircraftId: 'ac1',
            routeId: 'rt1',
            departure: 500,
          ),
          isNotNull,
        );
      });
    }

    test('planned flights wait at the stand when customs is removed', () {
      signAndPlace(world, airline, 'coastal');
      world.facilities.removeWhere((f) => f.kind == 'customs');
      world.resolveConnections();
      world.advance(120, airline, catalog);
      final f = world.flights.first;
      expect(f.stage, isNot('completed'));
      expect(f.issue, contains('customs'));
    });

    test('arrivals walk off, clear customs, check out and leave', () {
      signAndPlace(world, airline, 'coastal');
      final seen = <String>{};
      var boarding = false;
      for (var i = 0; i < 400; i++) {
        world.advance(1, airline, catalog);
        for (final p in world.passengers) {
          if (p.arriving) seen.add(p.stage);
          if (p.stage == 'walkingOnBoard') boarding = true;
        }
      }
      expect(
        seen,
        containsAll(['deplaning', 'customs', 'checkOut', 'leaving']),
      );
      expect(boarding, isTrue, reason: 'departing groups walk to the plane');
      expect(world.passengers.where((p) => p.arriving), isEmpty);
      expect(world.flights.first.stage, 'completed');
    });
  });

  test('own aircraft are towed from the hangar instead of appearing', () {
    expect(
      world.schedule(
        airline,
        catalog,
        aircraftId: 'ac1',
        routeId: 'rt1',
        departure: 500,
      ),
      isNull,
    );
    world.advance(420 - world.time + .5, airline, catalog);
    final f = world.flights.single;
    expect(f.stage, 'positioning');
    final hangar = world.ofKind('hangar').single;
    expect(f.path.first, [hangar.x - 5, hangar.y - 25, 0]);
    final stand = world.facility(f.standId)!;
    expect(f.path.last, world.parkingSpot(stand, aircraftModelById('atr72')!));
  });

  group('boarding one by one', () {
    test('gate lanes and speed are upgraded separately', () {
      airline.cashEur = 5000000;
      final stand = world.stands.first;
      final gate = world.ofKind('boardingGate').first;
      final base = world.boardingRate(stand);
      expect(world.upgrade(airline, gate.id, attribute: 'lanes'), isNull);
      expect(gate.levelOf('lanes'), 2);
      expect(gate.levelOf('speed'), 1);
      expect(world.boardingRate(stand), closeTo(base * 2, 1e-9));
      expect(world.upgrade(airline, gate.id, attribute: 'speed'), isNull);
      expect(world.boardingRate(stand), greaterThan(base * 2));
      final reloaded = AirportWorld.fromJson(
        jsonDecode(jsonEncode(world.toJson())) as Map<String, Object?>,
      );
      expect(reloaded.facility(gate.id)!.levels, {'lanes': 2, 'speed': 2});
    });

    test('passengers walk out to the door in single file at that rate', () {
      signAndPlace(world, airline, 'coastal');
      AirportPassengerGroup? walking;
      for (var i = 0; i < 400 && walking == null; i++) {
        world.advance(1, airline, catalog);
        walking = world.passengers
            .where((p) => p.stage == 'walkingOnBoard')
            .firstOrNull;
      }
      expect(walking, isNotNull);
      final stand = world.stands.first;
      expect(walking!.interval, closeTo(1 / world.boardingRate(stand), 1e-9));
      final door = world.aircraftDoor(stand, aircraftModelById('atr72')!);
      expect(walking.path.last, door);
    });

    test('aircraft park on a lead-in lined up with the taxiway', () {
      final stand = world.stands.first;
      final taxiway = world
          .ofKind('taxiway')
          .firstWhere((t) => t.x + t.width == stand.x);
      expect(world.standNose(stand), '+x');
      expect(world.standLane(stand), taxiway.cy);
    });

    test('departures are not delayed by the slower, visible movement', () {
      signAndPlace(world, airline, 'coastal');
      world.advance(400, airline, catalog);
      final f = world.flights.first;
      expect(f.stage, 'completed');
      expect(f.delay, lessThan(5));
    });
  });

  group('zoning the terminal floor', () {
    test('a painted zone decides what may be placed on it', () {
      airline.cashEur = 50000000;
      world.zones.clear();
      final main = world.ofKind('terminal').first;
      // Half of a main hall section becomes an arrival hall.
      expect(
        world.paintZone('arrival', main.x + 10, main.y + 10, 50, 40),
        isNull,
      );
      expect(world.zones.single.zone, 'arrival');
      expect(world.zoneAt(main.x + 20, main.y + 20), 'arrival');
      expect(world.zoneAt(main.x + 100, main.y + 20), isNull);
      expect(
        world.build(airline, 'shop', main.x + 20, main.y + 20, 0),
        contains('main hall'),
      );
      expect(
        world.build(airline, 'checkIn', main.x + 20, main.y + 20, 0),
        isNull,
      );
      expect(
        world.build(airline, 'checkIn', main.x + 100, main.y + 20, 0),
        contains('arrival hall'),
      );
      expect(
        world.build(airline, 'shop', main.x + 100, main.y + 20, 0),
        isNull,
      );
    });

    test('zones are painted over, rubbed out and saved', () {
      world.zones.clear();
      final main = world.ofKind('terminal').first;
      expect(
        world.paintZone('departure', 500, 500, 20, 20),
        contains('inside'),
      );
      expect(
        world.paintZone('arrival', main.x + 10, main.y + 10, 1, 40),
        contains('larger'),
      );
      expect(
        world.paintZone('sideways', main.x + 10, main.y + 10, 20, 20),
        contains('Unknown'),
      );
      expect(
        world.paintZone('arrival', main.x + 10, main.y + 10, 40, 40),
        isNull,
      );
      // A later zone wins where they overlap, and covers the one under it.
      expect(
        world.paintZone('departure', main.x + 10, main.y + 10, 40, 40),
        isNull,
      );
      expect(world.zones, hasLength(1));
      expect(world.zoneAt(main.x + 20, main.y + 20), 'departure');
      expect(
        world.paintZone('arrival', main.x + 20, main.y + 20, 10, 10),
        isNull,
      );
      expect(world.zoneAt(main.x + 25, main.y + 25), 'arrival');
      expect(world.zoneAt(main.x + 15, main.y + 15), 'departure');
      final reloaded = AirportWorld.fromJson(
        jsonDecode(jsonEncode(world.toJson())) as Map<String, dynamic>,
      );
      expect(reloaded.zones, hasLength(2));
      expect(reloaded.zoneAt(main.x + 25, main.y + 25), 'arrival');
      expect(world.paintZone('none', main.x + 5, main.y + 5, 60, 60), isNull);
      expect(world.zones, isEmpty);
      expect(
        world.paintZone('none', main.x + 5, main.y + 5, 60, 60),
        contains('No zone'),
      );
    });
  });

  group('boarding through the gate door', () {
    test('the walk leaves through a door and follows the walkway', () {
      final stand = world.stands.first;
      final door = world.boardingDoor(stand)!;
      final hall = world
          .ofKind('terminal')
          .firstWhere((t) => t.contains(door.door[0] + 1, door.door[1]));
      // On the wall of the gate's hall, facing the stand, with the apron
      // point just outside it.
      expect(door.door[0], hall.x);
      expect(door.kerb[0], lessThan(door.door[0]));
      expect(hall.contains(door.door[0] + 1, door.door[1]), isTrue);
      final walk = world.boardingWalk(stand);
      expect(walk.first, door.door);
      expect(walk.last[0], lessThan(stand.x + stand.width));
      signAndPlace(world, airline, 'coastal');
      var walked = false;
      for (var i = 0; i < 400 && !walked; i++) {
        world.advance(1, airline, catalog);
        for (final p in world.passengers) {
          if (p.stage != 'walkingOnBoard') continue;
          walked = true;
          // Out through the door, along the walkway, then up to the door.
          expect(
            p.path.any((q) => q[0] == door.door[0] && q[1] == door.door[1]),
            isTrue,
          );
          expect(p.path.last[2], greaterThan(0), reason: 'up into the cabin');
        }
      }
      expect(walked, isTrue);
    });
  });

  group('taxi lines join up', () {
    test(
      'a short connector runs the way it is used, not the way it is shaped',
      () {
        airline.cashEur = 50000000;
        final stand = world.stands.first;
        final stub = world
            .ofKind('taxiway')
            .firstWhere((t) => t.gap(stand) < .01 && t.width < 60);
        // The stub is wider than it is deep, but traffic runs across it.
        expect(world.flowAxis(stub), 'x');
        expect(world.standLane(stand), stub.cy);
        // A square connector takes its direction from what it touches.
        final square = AirportFacility(
          id: 'square',
          kind: 'taxiway',
          x: stub.x,
          y: stub.y + 40,
          width: 30,
          depth: 30,
        );
        world.facilities.add(square);
        expect(world.flowAxis(square), 'x');
        // A long taxiway still runs down its length.
        final long = world.ofKind('taxiway').firstWhere((t) => t.depth > 500);
        expect(world.flowAxis(long), 'z');
      },
    );
  });

  group('three halls like the original game', () {
    test('one terminal building, zoned into the three parts', () {
      airline.cashEur = 50000000;
      // The halls are all one kind; only the zoning tells them apart.
      expect(world.ofKind('terminalLandside'), isEmpty);
      expect(world.ofKind('terminalReclaim'), isEmpty);
      expect(world.halls.map((h) => h.kind).toSet(), {'terminal'});
      expect(
        world.build(airline, 'terminalLandside', 400, 400, 0),
        contains('zone its floor'),
      );
      expect(facilityDef('terminalLandside').hidden, isTrue);
      expect(facilityDef('terminal').hidden, isFalse);
    });

    test('each part takes only its own piece of the journey', () {
      airline.cashEur = 50000000;
      final arrival = zoned(world, 'arrival');
      final departure = zoned(world, 'departure');
      final main = mainHall(world);
      String? at(String kind, AirportZone hall) =>
          world.build(airline, kind, hall.x + 4, hall.y + 8, 0);
      String? inMain(String kind) =>
          world.build(airline, kind, main.x + 60, main.y + 40, 0);
      expect(at('shop', arrival), contains('main hall'));
      expect(at('seating', departure), contains('main hall'));
      expect(at('boardingGate', arrival), contains('main hall'));
      expect(at('customs', arrival), contains('departure hall'));
      expect(inMain('checkOut'), contains('departure hall'));
      expect(inMain('baggageCarousel'), contains('departure hall'));
      expect(at('ticketMachine', departure), contains('arrival hall'));
      expect(inMain('security'), contains('arrival hall'));
      expect(
        world.build(airline, 'customs', 500, 500, 0),
        contains('inside the departure hall'),
      );
      void fits(String kind, AirportZone hall) {
        expect(at(kind, hall), isNull, reason: '$kind in ${hall.zone}');
        world.facilities.removeWhere(
          (f) => f.kind == kind && f.x == hall.x + 4 && f.y == hall.y + 8,
        );
      }

      for (final kind in ['ticketMachine', 'security', 'bins', 'infoDesk']) {
        fits(kind, arrival);
      }
      for (final kind in ['baggageCarousel', 'customs', 'bins', 'infoDesk']) {
        fits(kind, departure);
      }
      expect(inMain('shop'), isNull);
    });

    test('passengers come in through the arrival hall and leave through '
        'the departure hall', () {
      final arrival = zoned(world, 'arrival');
      final departure = zoned(world, 'departure');
      expect(world.halls.every((h) => h.connected), isTrue);
      for (final kind in ['entrance', 'checkIn', 'security']) {
        final f = world.ofKind(kind).single;
        expect(arrival.contains(f.cx, f.cy), isTrue, reason: kind);
      }
      for (final kind in ['customs', 'checkOut']) {
        final f = world.ofKind(kind).single;
        expect(departure.contains(f.cx, f.cy), isTrue, reason: kind);
      }
      final checkOut = world.ofKind('checkOut').single;
      final exit = world.entranceDoor(checkOut)!;
      expect(
        exit.door[0],
        hallOf(world, checkOut).x + hallOf(world, checkOut).width,
      );
      expect(departure.contains(exit.door[0] - 1, exit.door[1]), isTrue);
      signAndPlace(world, airline, 'coastal');
      final kerbs = <String>{};
      for (var i = 0; i < 400; i++) {
        world.advance(1, airline, catalog);
        for (final p in world.passengers) {
          if (p.arriving && p.stage == 'leaving' && p.path.isNotEmpty) {
            kerbs.add(p.path.last.take(2).join(','));
          }
        }
      }
      expect(kerbs, {exit.kerb.take(2).join(',')});
      expect(world.flights.first.stage, 'completed');
      expect(world.flights.first.boarded, greaterThan(0));
    });
  });

  group('building upgrades', () {
    test('an upgrade charges the next level and survives a reload', () {
      airline.cashEur = 5000000;
      final stand = world.stands.first;
      final cost = world.upgradeCost(stand)!;
      expect(cost, upgradeCostAt(facilityDef(stand.kind), 1));
      expect(world.upgrade(airline, stand.id), isNull);
      expect(stand.level, 2);
      expect(airline.cashEur, 5000000 - cost);
      expect(
        world.upgradeCost(stand),
        upgradeCostAt(facilityDef(stand.kind), 2),
      );
      final reloaded = AirportWorld.fromJson(
        jsonDecode(jsonEncode(world.toJson())) as Map<String, Object?>,
      );
      expect(reloaded.facility(stand.id)!.level, 2);
    });

    test('maxed, unaffordable and fixed buildings are refused', () {
      airline.cashEur = 5000000;
      expect(
        world.upgrade(airline, world.ofKind('hangar').single.id),
        isNotNull,
      );
      final stand = world.stands.first..level = maxFacilityLevel;
      expect(world.upgradeCost(stand), isNull);
      expect(world.upgrade(airline, stand.id), 'Already at the highest level.');
      airline.cashEur = 0;
      expect(
        world.upgrade(airline, world.stands.last.id),
        'Not enough cash for this upgrade.',
      );
    });

    test('demolishing refunds half of the upgrades too', () {
      airline.cashEur = 1000000;
      final taxiway = world.ofKind('taxiway').last;
      final def = facilityDef('taxiway');
      expect(world.upgrade(airline, taxiway.id), isNull);
      final before = airline.cashEur;
      expect(world.demolish(airline, taxiway.id), isNull);
      expect(
        airline.cashEur - before,
        ((def.cost + upgradeCostAt(def, 1)) * .5).round(),
      );
    });

    test('an upgraded shop sells more to each passenger', () {
      final terminal = mainHall(world);
      expect(
        world.build(airline, 'shop', terminal.x + 60, terminal.y + 40, 0),
        isNull,
      );
      world.ofKind('shop').single.level = 2;
      signAndPlace(world, airline, 'coastal');
      world.advance(400, airline, catalog);
      final sales = world.ledger
          .where((e) => e['description'] == 'Duty-free sales')
          .map((e) => e['amount'])
          .toList();
      expect(sales, isNotEmpty);
      final allowed = {for (var n = 1; n <= 10; n++) (n * 14 * 1.15).round()};
      expect(sales.every(allowed.contains), isTrue, reason: '$sales');
    });
  });

  group('planning like the timetable in the original game', () {
    test('signing waits in the holding bar until the series is placed', () {
      expect(world.acceptContract(airline, 'coastal'), isNull);
      final c = world.contracts.single;
      expect(world.flights, isEmpty);
      expect(c.remaining, 7);
      final stand = world.stands.first;
      expect(world.placeContract(c.id, stand.id, 600), isNull);
      expect(c.remaining, 0);
      expect(world.flights, hasLength(7));
      for (var d = 0; d < 7; d++) {
        final f = world.flights[d];
        expect(f.arrival, 600 + d * 1440.0);
        expect(f.departure - f.arrival, 180 - slotExitMinutes);
        expect(f.standId, stand.id);
        expect(f.passengers, c.offer.passengers);
      }
      expect(c.startDay, 1);
      expect(c.endDay, 7);
      expect(world.placeContract(c.id, stand.id, 900), contains('planned'));
      expect(world.contractBlocker('coastal'), contains('still flying'));
    });

    test('placement respects slots, stand size, conflicts and the clock', () {
      AirportContract contractFor(String id, String modelId) {
        final c = AirportContract(
          id: id,
          offer: AirportOffer(
            id: id,
            carrier: 'Northwind Regional',
            modelId: modelId,
            type: AirportOffer.regular,
            flights: 7,
            slot: 'AM',
            passengers: 50,
            fee: 40000,
            penalty: 10000,
            requiredServices: const ['fuelDepot'],
            expiresDay: 9,
          ),
          signedDay: 1,
        );
        world.contracts.add(c);
        return c;
      }

      final c = contractFor('am', 'atr72');
      final stands = world.stands;
      expect(
        world.placeContract(c.id, stands.first.id, 780),
        contains(slotLabel('AM')),
      );
      expect(
        world.placeContract(c.id, stands.first.id, 200),
        contains('30 minutes'),
      );
      expect(world.placeContract(c.id, 'nowhere', 500), contains('stand'));
      world.facilities.add(
        AirportFacility(id: 'r1', kind: 'standRegional', x: 900, y: 900)
          ..connected = true,
      );
      final jet = contractFor('jet', 'a320neo');
      expect(world.placeContract(jet.id, 'r1', 500), contains('cannot take'));
      world.contracts.remove(jet);
      world.facilities.removeWhere((f) => f.id == 'r1');
      expect(world.placeContract(c.id, stands.first.id, 1440 + 400), isNull);
      expect(world.flights, hasLength(7));
      expect(world.flights.first.departure - world.flights.first.arrival, 150);

      expect(world.acceptContract(airline, 'coastal'), isNull);
      final coastal = world.contracts.last;
      expect(
        world.placeContract(coastal.id, stands.first.id, 1440 + 500),
        contains('busy'),
      );
      expect(world.flights, hasLength(7));
      expect(
        world.placeContract(coastal.id, stands.last.id, 1440 + 500),
        isNull,
      );
      expect(world.flights, hasLength(14));
    });

    test('charters are placed one flight at a time', () {
      final base = airportOffers.first;
      final charter = AirportContract(
        id: 'charter',
        offer: AirportOffer(
          id: 'x',
          carrier: base.carrier,
          modelId: base.modelId,
          type: AirportOffer.charter,
          flights: 3,
          slot: 'ALL',
          passengers: 40,
          fee: 50000,
          penalty: 9000,
          requiredServices: const ['fuelDepot'],
          expiresDay: 3,
        ),
        signedDay: 1,
      );
      world.contracts.add(charter);
      final stand = world.stands.first.id;
      expect(world.placeContract('charter', stand, 500), isNull);
      expect(world.placeContract('charter', stand, 900), isNull);
      expect(charter.remaining, 1);
      expect(world.flights, hasLength(2));
      expect(
        world.placeContract('charter', stand, 9 * 1440),
        contains('fly by day 7'),
      );
    });

    test('flights move in time, and return to the holding bar', () {
      expect(signAndPlace(world, airline, 'coastal', at: 600), isNull);
      final c = world.contracts.single;
      final first = world.flights.first;
      final other = world.stands.last.id;
      expect(world.moveFlight(first.id, other, 800), isNull);
      final moved = world.flights.first;
      expect(moved.id, first.id);
      expect(moved.arrival, 800);
      expect(moved.departure, 950);
      expect(moved.standId, other);
      expect(world.moveFlight(moved.id, other, 250), contains('30 minutes'));

      expect(world.unscheduleFlight(moved.id), isNull);
      expect(world.flights, hasLength(6));
      expect(c.remaining, 1);
      expect(world.placeContract(c.id, other, 700), isNull);
      expect(world.flights, hasLength(7));
      expect(c.remaining, 0);

      world.advance(700 - world.time + 5, airline, catalog);
      final active = world.flights.firstWhere((f) => f.arrival == 700);
      expect(world.unscheduleFlight(active.id), contains('not arrived'));
      expect(world.moveFlight(active.id, other, 3000), contains('not arrived'));
    });

    test('flights never planned lapse with a penalty after the deadline', () {
      expect(world.acceptContract(airline, 'coastal'), isNull);
      final c = world.contracts.single;
      expect(c.deadlineDay, 4);
      final cash = airline.cashEur;
      world.advance(4 * 1440, airline, catalog);
      expect(c.remaining, 0);
      expect(c.lapsed, 7);
      final penalties = world.ledger.where((e) => e['category'] == 'penalty');
      expect(penalties, hasLength(1));
      expect(penalties.single['amount'], -7 * c.offer.penalty);
      expect(airline.cashEur, lessThan(cash));
      expect(world.contractBlocker('coastal'), isNull);
      expect(
        world.standingOf('Coastal Connect'),
        closeTo(standingStart - .2, .02),
      );
    });

    test('the market is the same everywhere and forgets signed offers', () {
      final today = world.offers.map((o) => o.toJson()).toList();
      expect(
        AirportWorld.fromJson(world.toJson()).offers.map((o) => o.toJson()),
        today,
      );
      final generated = world.offers.where((o) => o.expiresDay != null);
      expect(generated, isNotEmpty);
      for (final o in generated) {
        expect(o.flights, greaterThan(0));
        expect(haulMinutes, contains(o.haul));
        expect(o.fee, greaterThan(o.penalty));
      }
      final id = generated.first.id;
      world.contracts.add(
        AirportContract(id: 'direct', offer: generated.first, signedDay: 1),
      );
      world.signedOffers.add(id);
      expect(world.offers.map((o) => o.id), isNot(contains(id)));
      final reloaded = AirportWorld.fromJson(
        jsonDecode(jsonEncode(world.toJson())) as Map<String, dynamic>,
      );
      expect(reloaded.offers.map((o) => o.id), isNot(contains(id)));
      expect(
        reloaded.contracts.single.offer.toJson(),
        world.contracts.single.offer.toJson(),
      );
      world.advance(3 * 1440, airline, catalog);
      expect(
        world.offers.where(
          (o) => o.expiresDay != null && o.expiresDay! < world.day,
        ),
        isEmpty,
      );
    });

    test('every day opens with a short-haul offer the starter can take', () {
      for (var d = 1; d <= 30; d++) {
        expect(offersPublishedOn(d).first.haul, 'SH', reason: 'day $d');
      }
      final first = world.offers.firstWhere((o) => o.expiresDay != null);
      expect(world.contractBlocker(first.id), isNull);
    });

    test('contracts saved before placement existed still load', () {
      final c = AirportContract.fromJson({
        'id': 'c9',
        'offerId': 'coastal',
        'carrier': 'Coastal Connect',
        'startDay': 1,
        'endDay': 7,
        'satisfaction': .9,
        'cancelled': false,
      });
      expect(c.offer.id, 'coastal');
      expect(c.remaining, 0);
      expect(c.satisfaction, .9);
    });
  });

  group('airline standing', () {
    test('every airline starts neutral and pays the listed price', () {
      expect(world.airportRating, isNull);
      expect(world.standingOf('Coastal Connect'), standingStart);
      expect(world.offer('coastal')!.fee, airportOffers.first.fee);
    });

    test('well served flights raise standing and the next price', () {
      expect(signAndPlace(world, airline, 'coastal'), isNull);
      world.advance(3 * 1440, airline, catalog);
      final after = world.standingOf('Coastal Connect');
      expect(after, greaterThan(standingStart));
      expect(world.airportRating, after);
      expect(
        world.offers.firstWhere((o) => o.id == 'coastal').fee,
        greaterThan(airportOffers.first.fee),
      );
    });

    test('a signed contract keeps the price it was signed at', () {
      expect(world.acceptContract(airline, 'coastal'), isNull);
      final signedFee = world.contracts.single.offer.fee;
      world.standing['Coastal Connect'] = 1;
      expect(world.contracts.single.offer.fee, signedFee);
      expect(
        world.offer('coastal')!.fee,
        (airportOffers.first.fee * 1.2 / 100).round() * 100,
      );
    });

    test('cancelling burns the airline until it forgets', () {
      expect(world.acceptContract(airline, 'coastal'), isNull);
      expect(world.cancelContract(airline, world.contracts.single.id), isNull);
      // Seven unplanned flights: far below the refusal line.
      expect(world.standingOf('Coastal Connect'), lessThan(standingRefuse));
      expect(world.contractBlocker('coastal'), contains('Coastal Connect'));
      expect(world.offer('coastal')!.fee, lessThan(airportOffers.first.fee));
      var days = 0;
      while (world.contractBlocker('coastal') != null && days < 60) {
        world.advance(1440, airline, catalog);
        days++;
      }
      expect(days, inInclusiveRange(1, 30));
      expect(world.standingOf('Coastal Connect'), lessThan(standingStart));
    });

    test('standing survives a save and ignores junk', () {
      world.standing['Coastal Connect'] = .8;
      final json = world.toJson();
      expect(json['rating'], .8);
      final copy = AirportWorld.fromJson(
        jsonDecode(jsonEncode(json)) as Map<String, Object?>,
      );
      expect(copy.standingOf('Coastal Connect'), .8);
      final junk = {
        ...json,
        'standing': {'A': 'high', 'B': 7, 'C': double.nan},
      };
      final cleaned = AirportWorld.fromJson(junk);
      expect(cleaned.standing.keys, ['B']);
      expect(cleaned.standingOf('B'), 1);
    });
  });
}
