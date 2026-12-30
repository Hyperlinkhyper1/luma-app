import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/passwords/breach/breach_lookup.dart';
import 'package:luma/features/passwords/breach/breach_mail.dart';
import 'package:luma/features/passwords/password_repository.dart';
import 'package:luma/features/plugins/installed/mail/mail_models.dart';

const familyWall = '''
Hallo,

We willen je laten weten dat door een kwetsbaarheid in de
software van een van onze systemen een onbevoegde partij mogelijk
toegang heeft gekregen tot
je naam, je e-mailadres
en je
geboortedatum.
We ontdekten het probleem op 9 december en hebben het dezelfde
dag verholpen.

Niemand heeft rechtstreeks toegang gehad tot je account, en je
inloggegevens, waaronder je wachtwoord, zijn niet ingezien of
openbaar gemaakt. Ook de inhoud van je FamilyWall-account, zoals
berichten, kalenders, documenten en locatiegegevens, is niet
ingezien of openbaar gemaakt.

We hebben het incident gemeld bij de CNIL (de Franse toezichthouder
voor gegevensbescherming).

* Hoewel je inloggegevens nooit zijn ingezien of openbaar
gemaakt, is het belangrijk om alert te blijven. Klik niet op
links en reageer niet op verdachte e-mails of sms-berichten.
* FamilyWall vraagt je nooit om je wachtwoord of accountgegevens
via e-mail, sms of telefoon.
''';

Set<LeakedData>? _read(String subject, String body, {String? from}) =>
    BreachMailClassifier.read(
      from: from ?? 'noreply@example.com',
      subject: subject,
      body: body,
    );

PasswordRecord _record(int id, String password) => PasswordRecord(
  id: id,
  service: 'S$id',
  email: 'me@example.com',
  password: password,
  updatedAt: DateTime(2026),
);

BreachMail _from(String name, String email) => BreachMail(
  leaked: const {},
  mail: MailMessageSummary(
    accountId: 'a',
    folderPath: 'INBOX',
    uid: 1,
    subject: '',
    from: MailContact(name, email),
    to: const [],
    cc: const [],
    date: DateTime(2026),
    seen: false,
    flagged: false,
    answered: false,
    hasAttachments: false,
  ),
);

void main() {
  group('a breach warning', () {
    test(
      'is found behind a subject that says nothing, with only what leaked',
      () {
        expect(
          _read(
            'Belangrijke informatie over je FamilyWall-profiel',
            familyWall,
          ),
          {LeakedData.name, LeakedData.email, LeakedData.birthDate},
        );
      },
    );

    test('holds a phrase the provider is asked to search for', () {
      final flat = familyWall.replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
      expect(
        BreachMailClassifier.searches.where(
          (s) => flat.contains(s.toLowerCase()),
        ),
        isNotEmpty,
      );
    });

    test('is found in the other languages', () {
      final mails = {
        'We are writing to inform you of a data breach. An unauthorized third '
            'party accessed your name, phone number and home address, but '
            'your password was not affected.': {
          LeakedData.name,
          LeakedData.phone,
          LeakedData.address,
        },
        'Wir möchten Sie informieren, dass bei einem Sicherheitsvorfall '
            'unbefugte Dritte Zugriff auf Ihre E-Mail-Adresse und Ihr '
            'Geburtsdatum hatten.': {
          LeakedData.email,
          LeakedData.birthDate,
        },
        'Nous tenons à vous informer d’une fuite de données. Un tiers non '
            'autorisé a pu accéder à votre nom et votre numéro de '
            'téléphone.': {
          LeakedData.name,
          LeakedData.phone,
        },
        'Queremos informarle de una brecha de seguridad. Un tercero no '
            'autorizado ha accedido a su nombre y su correo electrónico.': {
          LeakedData.name,
          LeakedData.email,
        },
        '我们通知您发生了数据泄露。未经授权的人员访问了您的姓名和电话。': {LeakedData.name, LeakedData.phone},
      };
      for (final MapEntry(key: body, value: leaked) in mails.entries) {
        expect(_read('Info', body), leaked, reason: body);
      }
    });

    test('is not a sign-in alert, news, a new policy or an ordinary mail', () {
      final others = [
        'New sign-in to your account. If this wasn’t you, someone may have '
            'gained unauthorized access to your account. Change your password.',
        'This week in security: a data breach exposed names and your favourite '
            'shop was hit. Read more in our newsletter.',
        'We have updated our privacy policy. It explains how we inform you of '
            'a security incident that affects your personal data.',
        'Webinar: protect your company against a data breach before attackers '
            'access your data.',
        'Your parcel is on its way to your home address.',
        'Your bill is ready. We never ask for your password.',
      ];
      for (final body in others) {
        expect(_read('Hello', body), isNull, reason: body);
      }
    });

    test('matches the login of the company that sent it', () {
      final mail = _from(
        'FamilyWall (no-reply)',
        'noreply@news.familywall.com',
      );
      expect(mail.company, 'FamilyWall');
      expect(mail.isFrom('Family Wall'), isTrue);
      expect(mail.isFrom('https://www.familywall.com/login'), isTrue);
      expect(mail.isFrom('Family'), isFalse);
      expect(mail.isFrom('com'), isFalse);
      expect(_from('', 'info@shop.example').company, 'shop.example');
    });
  });

  group('looking up an address', () {
    BreachLookup answering(
      int status,
      Object body, [
      void Function(http.Request)? see,
    ]) => BreachLookup(
      client: MockClient((request) async {
        see?.call(request);
        return http.Response(jsonEncode(body), status);
      }),
    );

    test('asks XposedOrNot without a key', () async {
      late http.Request sent;
      final hits = await answering(200, {
        'ExposedBreaches': {
          'breaches_details': [
            {
              'breach': 'Old',
              'domain': 'old.com',
              'xposed_date': '2012',
              'xposed_records': 5,
              'xposed_data': 'Email addresses;Passwords',
            },
            {'breach': 'New', 'xposed_date': '2020'},
          ],
        },
      }, (r) => sent = r).email(' Me+a@Example.com ');
      expect(sent.url.host, 'api.xposedornot.com');
      expect(sent.url.queryParameters['email'], 'me+a@example.com');
      expect(hits.map((h) => h.title), ['New', 'Old']);
      expect(hits.last.exposed, ['Email addresses', 'Passwords']);
      expect(hits.last.records, 5);
    });

    test('asks Have I Been Pwned with one', () async {
      late http.Request sent;
      final hits = await answering(200, [
        {
          'Name': 'Adobe',
          'Title': 'Adobe',
          'Domain': 'adobe.com',
          'BreachDate': '2013-10-04',
          'PwnCount': 152445165,
          'DataClasses': ['Passwords'],
        },
      ], (r) => sent = r).email('me@example.com', hibpKey: 'k');
      expect(sent.url.host, 'haveibeenpwned.com');
      expect(sent.url.path, contains('me'));
      expect(sent.headers['hibp-api-key'], 'k');
      expect(hits.single.date, '2013-10-04');
    });

    test('takes only a real "not found" as safe', () async {
      expect(
        await answering(404, {'Error': 'Not found'}).email('a@b.nl'),
        isEmpty,
      );
      expect(
        await answering(200, {'ExposedBreaches': null}).email('a@b.nl'),
        isEmpty,
      );
      expect(await answering(404, '').email('a@b.nl', hibpKey: 'k'), isEmpty);
      Matcher problem(BreachLookupProblem p) => throwsA(
        isA<BreachLookupException>().having((e) => e.problem, 'problem', p),
      );
      for (final (status, body) in [
        (200, <String, Object>{}),
        (404, 'gone'),
        (503, ''),
      ]) {
        await expectLater(
          answering(status, body).email('a@b.nl'),
          problem(BreachLookupProblem.unavailable),
        );
      }
      await expectLater(
        answering(401, '').email('a@b.nl', hibpKey: 'k'),
        problem(BreachLookupProblem.invalidKey),
      );
      await expectLater(
        answering(429, '').email('a@b.nl'),
        problem(BreachLookupProblem.rateLimited),
      );
    });
  });

  group('checking passwords', () {
    test('sends five characters of the hash and ignores padding', () async {
      String hash(String p) =>
          sha1.convert(utf8.encode(p)).toString().toUpperCase();
      final sent = <http.Request>[];
      final lookup = BreachLookup(
        client: MockClient((request) async {
          sent.add(request);
          return http.Response(
            '${hash('leaked').substring(5)}:42\r\n'
            '${hash('padded').substring(5)}:0\r\n',
            200,
          );
        }),
      );
      final found = await lookup.passwords([
        _record(1, 'leaked'),
        _record(2, 'leaked'),
        _record(3, 'padded'),
        _record(4, 'fine'),
        _record(5, ''),
      ]);
      expect(found, {1: 42, 2: 42});
      expect(sent, hasLength(3));
      for (final r in sent) {
        expect(r.url.path, matches(RegExp(r'^/range/[0-9A-F]{5}$')));
        expect(r.headers['Add-Padding'], 'true');
      }
    });

    test('fails as a whole when one answer is missing', () async {
      final lookup = BreachLookup(
        client: MockClient((_) async => http.Response('', 500)),
      );
      await expectLater(
        lookup.passwords([_record(1, 'a')]),
        throwsA(isA<BreachLookupException>()),
      );
    });
  });
}
