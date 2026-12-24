import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;
import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/decider_test.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:luma_sync_server/team_board.dart';
import 'package:luma_sync_server/team_discord.dart';
import 'package:luma_sync_server/util.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

/// Not a real token, and deliberately not shaped like one, so secret
/// scanners leave it alone. It only has to pass the endpoint's charset and
/// length check; `whoAmI` is stubbed.
const _token = 'fake-bot-token-for-tests-only-0000000000';

void main() {
  group('rules', () {
    final swear = DiscordAutomodRule(id: 'a', words: ['ass', 'darn it']);
    final help = DiscordReplyRule(
        id: 'r', triggers: ['modpack'], reply: 'See #downloads.');

    test('whole-word automod ignores words inside other words', () {
      expect(swear.match('what a pain in the ass!'), 'ass');
      expect(swear.match('first class pass'), isNull);
      expect(swear.match('oh darn it.'), 'darn it');
      final loose =
          DiscordAutomodRule(id: 'b', words: ['ass'], wholeWord: false);
      expect(loose.match('first class'), 'ass');
    });

    test('automod goes first and a removed message gets no reply', () {
      final action = decideDiscordAction('Where is the modpack, ass',
          automod: [swear], replies: [help]);
      expect(action, isA<DiscordRemove>());
      final answer = decideDiscordAction('Where is the MODPACK?',
          automod: [swear], replies: [help]);
      expect(answer, isA<DiscordAnswer>());
      expect((answer as DiscordAnswer).trigger, 'modpack');
    });

    test('disabled rules and cooldowns stay quiet', () {
      final off = DiscordReplyRule(
          id: 'r', triggers: ['modpack'], reply: 'x', enabled: false);
      expect(
          decideDiscordAction('modpack', automod: [], replies: [off]), isNull);
      expect(
          decideDiscordAction('modpack',
              automod: [], replies: [help], replyReady: (_) => false),
          isNull);
    });

    test('match modes', () {
      DiscordReplyRule rule(String match) => DiscordReplyRule(
          id: 'r', triggers: ['ip'], reply: 'play.example.net', match: match);
      expect(rule('exact').matchIn(' ip '), 'ip');
      expect(rule('exact').matchIn('what is the ip'), isNull);
      expect(rule('word').matchIn('what is the ip?'), 'ip');
      expect(rule('word').matchIn('skip'), isNull);
      expect(rule('contains').matchIn('skip'), 'ip');
    });

    test('rules from the app are cleaned and checked', () {
      final rule = DiscordAutomodRule.fromJson({
        'words': ['  BadWord ', 'badword', ''],
        'timeoutMinutes': 10,
      })!;
      expect(rule.words, ['badword']);
      expect(rule.id, matches(RegExp(r'^[a-f0-9]{16}$')));
      expect(DiscordAutomodRule.fromJson({'words': []}), isNull);
      expect(
          DiscordAutomodRule.fromJson({
            'words': ['x'],
            'timeoutMinutes': kDiscordMaxTimeoutMinutes + 1,
          }),
          isNull);
      expect(
          DiscordReplyRule.fromJson({
            'triggers': ['x'],
            'reply': 'y' * (kDiscordMaxReplyChars + 1),
          }),
          isNull);
      expect(
          DiscordReplyRule.fromJson({
            'triggers': ['x'],
            'reply': 'y',
            'match': 'regex',
          }),
          isNull);
    });
  });

  group('presets', () {
    const slurs = DiscordAutomodPreset(kind: 'slurs', enabled: true);
    const swears = DiscordAutomodPreset(kind: 'swears', enabled: true);

    test('see through the usual disguises', () {
      for (final text in [
        'fuck',
        'FUUUUCK',
        'f*ck this',
        'f.u.c.k',
        's h 1 t happens',
        'what a \$hit mod',
        'sh!t!',
        '**shit**',
        '||shit||',
        'shit_',
        'fück',
        'f\u200Buck',
        '@sshole',
        'motherfucker',
        'klootzak',
        'KUT!',
        'godverdomme zeg',
        'Scheiße',
        '你他妈的',
      ]) {
        expect(swears.match(text), isNotNull, reason: text);
      }
      for (final text in [
        'n1gg3r',
        'n i g g e r',
        'niggggas',
        'n*gger',
        'kankerneger',
        'kut-marokkaan',
        'spleetogen',
      ]) {
        expect(slurs.match(text), isNotNull, reason: text);
        expect(
            decideDiscordAction(text,
                automod: [], replies: [], presets: [slurs, swears]),
            isA<DiscordPresetRemove>()
                .having((a) => a.preset.kind, 'kind', 'slurs'),
            reason: text);
      }
    });

    test('leave innocent messages alone', () {
      for (final text in [
        'first class assets pass the assembly',
        'shiitake soup and a shuttlecock cocktail',
        'the color is #a55 or #a55a55',
        'Scunthorpe, Niger and Nigeria',
        'he sniggered at my maine coon',
        'a chink in the armor, spic and span',
        'spice up the raccoon in Japan and Pakistan',
        'a lull in the sleet',
        'Schwarzenegger',
        'hoera, het werkt! lekker kutsen',
        'fire retardant block',
        'is 1.20.4 ok? 5 5 5',
        '<:shit:123456> <@55> https://example.com/shit',
        'K, I a m done',
        'Dickens wrote that',
        'vul de formule in als je zin hebt',
      ]) {
        expect(swears.match(text), isNull, reason: text);
        expect(slurs.match(text), isNull, reason: text);
      }
    });

    test('stay quick on hostile text', () {
      final watch = Stopwatch()..start();
      for (final bit in ['a', 's', 'n i ', 'nig', '*', 'a*', '\$', 'fu']) {
        swears.match(bit * (4000 ~/ bit.length));
        slurs.match(bit * (4000 ~/ bit.length));
      }
      expect(watch.elapsedMilliseconds, lessThan(2000));
    });

    test('are checked, and only swears takes a model', () {
      expect(DiscordAutomodPreset.fromJson({'kind': 'nope'}), isNull);
      expect(DiscordAutomodPreset.fromJson({'kind': 'swears', 'model': 'x y'}),
          isNull);
      expect(
          DiscordAutomodPreset.fromJson({'kind': 'swears'},
                  currentModel: 'perplexity/decider')!
              .model,
          'perplexity/decider');
      expect(
          DiscordAutomodPreset.fromJson(
                  {'kind': 'slurs', 'model': 'perplexity/decider'})!
              .model,
          '');
    });

    test('the model gets the context and its answer is read', () {
      final request = discordTargetedRequest('perplexity/decider',
          message: const DiscordContextMessage('sam', 'fuck you'),
          repliesTo: const DiscordContextMessage('kim', 'my build broke'),
          earlier: const [DiscordContextMessage('kim', 'hello')]);
      final state = request['state'] as String;
      expect(state.indexOf('hello'), lessThan(state.indexOf('my build broke')));
      expect(
          state.indexOf('my build broke'), lessThan(state.indexOf('fuck you')));
      expect((request['questions'] as Map)['targeted']['type'], 'noul');
      expect(
          discordTargetedAnswer({
            'targeted': {'noul': 0.8}
          }),
          isTrue);
      expect(
          discordTargetedAnswer({
            'targeted': {'noul': 0.2}
          }),
          isFalse);
      expect(discordTargetedAnswer({}), isNull);
      expect(discordTargetedAnswer(null), isNull);
    });
  });

  group('forums', () {
    DiscordForumTracker tracker(String id,
            {List<String> tags = const [], bool enabled = true}) =>
        DiscordForumTracker(
            id: id,
            forumId: '100',
            tags: [for (final t in tags) DiscordForumTag(t, t)],
            enabled: enabled);

    test('a rule naming the post’s tag beats one that takes every post', () {
      final any = tracker('any');
      final crash = tracker('crash', tags: ['7']);
      expect(pickDiscordForumTracker([any, crash], '100', ['7'])?.id, 'crash');
      expect(pickDiscordForumTracker([any, crash], '100', ['8'])?.id, 'any');
      expect(pickDiscordForumTracker([crash], '100', const []), isNull);
      expect(pickDiscordForumTracker([any], '200', const []), isNull);
      expect(
          pickDiscordForumTracker(
              [tracker('off', enabled: false)], '100', const []),
          isNull);
    });

    test('what a post still misses', () {
      String missing(String require, bool image, bool log) =>
          teamBoardDiscordMissing(require, hasImage: image, hasLog: log);
      expect(missing('none', false, false), '');
      expect(missing('image', false, true), 'image');
      expect(missing('log', false, true), '');
      expect(missing('either', false, false), 'either');
      expect(missing('either', true, false), '');
      expect(missing('both', false, false), 'both');
      expect(missing('both', true, false), 'log');
      expect(missing('both', true, true), '');
    });

    test('screenshots, logs and paste links are recognised', () {
      expect(discordAttachmentIsImage('shot.JPG', null), isTrue);
      expect(discordAttachmentIsImage('clip', 'image/png'), isTrue);
      expect(discordAttachmentIsImage('latest.log', 'text/plain'), isFalse);
      expect(discordAttachmentIsLog('latest.log'), isTrue);
      expect(discordAttachmentIsLog('crash-2026.txt'), isTrue);
      expect(discordAttachmentIsLog('debug.log.gz'), isTrue);
      expect(discordTextHasLogLink('log: https://mclo.gs/abc123'), isTrue);
      expect(discordTextHasLogLink('see https://evilmclo.gs/x'), isFalse);
      expect(discordTextHasLogLink('no link here'), isFalse);
    });

    test('rules from the app are checked', () {
      final ok = DiscordForumTracker.fromJson({
        'forumId': '123456789',
        'forumName': ' bug-reports ',
        'tags': [
          {'id': '5', 'name': 'Crash'},
          {'id': '5', 'name': 'Crash'},
        ],
        'kind': 'bug',
        'require': 'both',
        'missingMessage': ' Please add a screenshot and your log. ',
      })!;
      expect(ok.forumName, 'bug-reports');
      expect(ok.tags.map((t) => t.id), ['5']);
      expect(ok.missingMessage, 'Please add a screenshot and your log.');
      for (final bad in [
        {'forumId': 'general'},
        {'forumId': '1', 'kind': 'issue'},
        {'forumId': '1', 'require': 'video'},
        {'forumId': '1', 'missingMessage': 'x' * (kDiscordMaxReplyChars + 1)},
        {
          'forumId': '1',
          'tags': [
            {'id': 'x'}
          ]
        },
      ]) {
        expect(DiscordForumTracker.fromJson(bad), isNull, reason: '$bad');
      }
    });
  });

  group('spam', () {
    DiscordSpamRule rule(String check, {int? limit, List<String>? allow}) =>
        DiscordSpamRule(
            id: check, check: check, limit: limit, allow: allow ?? const []);
    String? hit(DiscordSpamRule r, String text,
            [List<DiscordSeen> recent = const []]) =>
        r.hit(text, recent, 100000);

    test('invites and links', () {
      expect(hit(rule('invites'), 'join discord.gg/abc123 now'),
          'discord.gg/abc123');
      expect(hit(rule('invites'), 'https://discord.com/invite/xyz'), isNotNull);
      expect(hit(rule('invites'), 'we are on discord'), isNull);
      final links = rule('links', allow: ['modrinth.com', 'github.com']);
      expect(hit(links, 'get it at https://modrinth.com/mod/x'), isNull);
      expect(hit(links, 'see https://cdn.modrinth.com/data/x.jar'), isNull);
      expect(hit(links, 'https://www.github.com/me'), isNull);
      expect(hit(links, 'free stuff http://evil.example/x'), 'evil.example');
      expect(hit(links, 'https://modrinth.com.evil.example'),
          'modrinth.com.evil.example');
    });

    test('mentions and caps', () {
      final mentions = rule('mentions', limit: 2);
      expect(hit(mentions, '<@1> <@!2>'), isNull);
      expect(hit(mentions, '<@1> <@!2> <@&3>'), '3 mentions');
      expect(hit(mentions, '@everyone @here <@1>'), isNotNull);
      final caps = rule('caps');
      expect(hit(caps, 'WHY IS THE GAME CRASHING'), 'caps');
      expect(hit(caps, 'OK GG'), isNull, reason: 'too short to shout');
      expect(hit(caps, 'The JEI mod and the REI mod clash'), isNull);
    });

    test('flood and repeat look at what the author sent lately', () {
      final memory = DiscordSpamMemory();
      List<DiscordSeen>? recent;
      for (var i = 0; i < 6; i++) {
        recent = memory.record('g:u', 'msg $i', 100000 + i * 500);
      }
      final flood = rule('flood', limit: 5);
      expect(flood.hit('msg 5', recent!, 102500), '6 messages in 10 s');
      expect(flood.hit('msg 5', recent, 120000), isNull);

      final repeat = rule('repeat', limit: 2);
      var said = <DiscordSeen>[];
      for (var i = 0; i < 3; i++) {
        said = memory.record('g:v', i == 1 ? 'BUY  now' : 'buy now', 100000);
      }
      expect(repeat.hit('buy now', said, 100000), 'sent 3 times');
      said = memory.record('g:v', 'something else', 100000);
      expect(repeat.hit('something else', said, 100000), isNull);
    });

    test('spam goes after automod and before replies', () {
      final help = DiscordReplyRule(id: 'r', triggers: ['ip'], reply: 'x');
      final action = decideDiscordAction('what is the ip discord.gg/abc',
          automod: [], replies: [help], spam: [rule('invites')]);
      expect(action, isA<DiscordSpamRemove>());
      expect(
          decideDiscordAction('',
              automod: [],
              replies: [],
              spam: [rule('flood', limit: 2)],
              recent: const [
                DiscordSeen(99000, ''),
                DiscordSeen(99500, ''),
                DiscordSeen(100000, ''),
              ],
              nowMs: 100000),
          isA<DiscordSpamRemove>(),
          reason: 'a flood of pictures with no text still counts');
    });

    test('rules from the app are checked', () {
      expect(DiscordSpamRule.fromJson({'check': 'flood'})!.limit, 5);
      expect(DiscordSpamRule.fromJson({'check': 'flood', 'limit': 1}), isNull);
      expect(DiscordSpamRule.fromJson({'check': 'everything'}), isNull);
      final links = DiscordSpamRule.fromJson({
        'check': 'links',
        'allow': ['https://www.Modrinth.com/mods', '*.github.io'],
      })!;
      expect(links.allow, ['modrinth.com', 'github.io']);
      expect(
          DiscordSpamRule.fromJson({
            'check': 'links',
            'allow': ['not a domain'],
          }),
          isNull);
    });
  });

  group('honeypot', () {
    test('traps from the app are checked', () {
      final trap =
          DiscordHoneypot.fromJson({'channelId': '7', 'action': 'ban'})!;
      expect(trap.clearHours, 0, reason: 'nothing is wiped unasked');
      for (final bad in [
        {'action': 'ban'},
        {'channelId': 'general', 'action': 'ban'},
        {'channelId': '7'},
        {'channelId': '7', 'action': 'shoot'},
        {'channelId': '7', 'action': 'timeout', 'timeoutMinutes': 0},
        {'channelId': '7', 'action': 'ban', 'clearHours': 169},
      ]) {
        expect(DiscordHoneypot.fromJson(bad), isNull, reason: '$bad');
      }
    });
  });

  group('schedules', () {
    // Wednesday 2026-12-09.
    DiscordSchedule schedule({int offset = 0, List<int> days = const [3]}) =>
        DiscordSchedule(
            id: 's',
            channelId: '1',
            message: 'Playtest tonight!',
            days: days,
            minuteOfDay: 20 * 60,
            utcOffsetMinutes: offset);

    test('falls on the lead’s own clock time', () {
      final s = schedule(offset: 60);
      expect(s.lastOccurrence(DateTime.utc(2026, 12, 9, 19, 0)),
          DateTime.utc(2026, 12, 9, 19, 0).millisecondsSinceEpoch);
      expect(s.lastOccurrence(DateTime.utc(2026, 12, 9, 18, 59)),
          DateTime.utc(2026, 12, 2, 19, 0).millisecondsSinceEpoch,
          reason: 'not yet today, so last week');
    });

    test('posts once, and never long after the time', () {
      final s = schedule();
      final at = DateTime.utc(2026, 12, 9, 20, 0).millisecondsSinceEpoch;
      expect(s.due(DateTime.utc(2026, 12, 9, 19, 59), 0), isNull);
      expect(s.due(DateTime.utc(2026, 12, 9, 20, 1), 0), at);
      expect(s.due(DateTime.utc(2026, 12, 9, 20, 2), at), isNull);
      expect(s.due(DateTime.utc(2026, 12, 9, 20, 30), 0), isNull,
          reason: 'past the grace period');
      expect(
          schedule(days: [4]).due(DateTime.utc(2026, 12, 9, 20, 1), 0), isNull);
    });

    test('schedules from the app are checked', () {
      final ok = DiscordSchedule.fromJson({
        'channelId': '12',
        'message': ' hi ',
        'days': [5, 1, 1],
        'minuteOfDay': 600,
      })!;
      expect(ok.days, [1, 5]);
      expect(ok.message, 'hi');
      for (final bad in [
        {'channelId': '12', 'message': 'hi', 'days': [], 'minuteOfDay': 1},
        {
          'channelId': '12',
          'message': 'hi',
          'days': [8],
          'minuteOfDay': 1
        },
        {
          'channelId': '12',
          'message': '',
          'days': [1],
          'minuteOfDay': 1
        },
        {
          'channelId': '12',
          'message': 'hi',
          'days': [1],
          'minuteOfDay': 1440
        },
        {
          'channelId': 'x',
          'message': 'hi',
          'days': [1],
          'minuteOfDay': 1
        },
      ]) {
        expect(DiscordSchedule.fromJson(bad), isNull, reason: '$bad');
      }
    });
  });

  group('board updates', () {
    test('announcer rules are checked and filter by event and kind', () {
      final a = DiscordAnnouncer.fromJson({
        'channelId': '5',
        'events': ['added', 'new'],
        'kinds': ['bug'],
      })!;
      expect(a.events, ['new', 'added']);
      expect(a.takes('new', 'bug'), isTrue);
      expect(a.takes('new', 'model'), isFalse);
      expect(a.takes('claimed', 'bug'), isFalse);
      expect(
          DiscordAnnouncer.fromJson({
            'channelId': '5',
            'events': ['new'],
            'kinds': kTeamBoardKinds,
          })!
              .kinds,
          isEmpty);
      expect(
          DiscordAnnouncer.fromJson({'channelId': '5', 'events': []}), isNull);
      expect(
          DiscordAnnouncer.fromJson({
            'channelId': '5',
            'events': ['deleted'],
          }),
          isNull);
    });
  });

  group('endpoints', () {
    late Directory dir;
    late Api api;
    late Handler handler;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('team_discord_api');
      final config = ServerConfig(
        port: 0,
        dataDir: dir.path,
        allowRegistration: true,
        maxBlobBytes: 1024 * 1024,
        tokenTtl: const Duration(days: 30),
        corsOrigin: '*',
        trustProxy: false,
        verificationTtl: const Duration(hours: 24),
        maxVerificationEmailsPerHour: 50,
        approvalMode: ApprovalMode.open,
        adminKey: 'test-admin-key',
        mistralApiKey: null,
        googleApiKey: null,
        itadApiKey: null,
        groceriesUrl: '',
        groceriesAdminKey: null,
        artificialAnalysisKey: null,
        repoPath: null,
        wikiDir: null,
        publicUrl: 'https://sync.example.com',
        oauthProviders: const {},
      );
      api = Api(
        await Store.open(dir.path),
        config,
        Mailer(MailConfig.fromEnvironment(const {})),
        await FamilyStore.open(dir.path),
        await ChatStore.open(dir.path),
        await AiUsageStore.open(dir.path),
        await SubwayStore.open(dir.path),
        await RecipeStore.open(dir.path),
        await AiModelCatalogStore.open(dir.path),
        await AiBenchmarkStore.open(dir.path),
      );
      api.teamDiscord.whoAmI = (token) async {
        if (token != _token) {
          throw const DiscordTokenRejected(
              'Discord did not accept that token.');
        }
        return const DiscordIdentity('123456789012345678', 'ModBot');
      };
      handler = api.handler;
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    Future<Map<String, dynamic>> call(String method, String path,
        {Object? json, String? form, String? token, bool admin = false}) async {
      final response = await handler(Request(
        method,
        Uri.parse('http://localhost$path'),
        headers: {
          if (json != null) 'Content-Type': 'application/json',
          if (form != null) 'Content-Type': 'application/x-www-form-urlencoded',
          if (token != null) 'Authorization': 'Bearer $token',
          if (admin) 'x-admin-key': 'test-admin-key',
        },
        body: json != null ? jsonEncode(json) : form,
      ));
      final raw = await response.readAsString();
      return {
        ...(raw.trimLeft().startsWith('{')
            ? jsonDecode(raw) as Map<String, dynamic>
            : const <String, dynamic>{}),
        'httpStatus': response.statusCode,
        'raw': raw,
      };
    }

    Future<String> register(String email, {String? role}) async {
      final result = await call('POST', '/api/v1/auth/register', json: {
        'email': email,
        'authKey': base64Encode(Uint8List.fromList(
            c.sha256.convert(utf8.encode('key:$email')).bytes)),
        'kdfSalt': base64Encode(List.filled(16, 7)),
        'kdfIterations': 210000,
      });
      expect(result['httpStatus'], 201, reason: 'register: $result');
      if (role != null) {
        await call('POST', '/admin/team-board/access?role=$role',
            admin: true, form: 'email=${Uri.encodeQueryComponent(email)}');
      }
      return result['token'] as String;
    }

    test('only the team sees the bot, and only a lead changes it', () async {
      final stranger = await register('stranger@example.com');
      final member = await register('member@example.com', role: 'member');
      final lead = await register('lead@example.com', role: 'lead');

      expect(
          (await call('GET', '/api/v1/team-board/discord',
              token: stranger))['httpStatus'],
          403);
      final seen =
          await call('GET', '/api/v1/team-board/discord', token: member);
      expect(seen['canManage'], isFalse);
      expect(seen['linked'], isFalse);

      for (final (method, path, body) in [
        ('PUT', '/api/v1/team-board/discord', {'enabled': false}),
        ('PUT', '/api/v1/team-board/discord/token', {'token': _token}),
        ('DELETE', '/api/v1/team-board/discord/token', null),
      ]) {
        expect(
            (await call(method, path, token: member, json: body))['httpStatus'],
            403,
            reason: '$method $path');
      }
      expect(
          (await call('GET', '/api/v1/team-board/discord',
              token: lead))['canManage'],
          isTrue);
    });

    test('linking checks the token and never hands it back', () async {
      final lead = await register('lead@example.com', role: 'lead');
      final wrong = await call('PUT', '/api/v1/team-board/discord/token',
          token: lead, json: {'token': '${_token}x'});
      expect(wrong['httpStatus'], 400);
      expect(wrong['error'], 'bad_token');

      final linked = await call('PUT', '/api/v1/team-board/discord/token',
          token: lead, json: {'token': _token});
      expect(linked['httpStatus'], 200);
      expect(linked['linked'], isTrue);
      expect(linked['bot'], {'id': '123456789012345678', 'name': 'ModBot'});
      expect(linked['inviteUrl'], contains('client_id=123456789012345678'));
      expect(linked['raw'], isNot(contains(_token)));
      expect(linked['status'], 'off');

      final member = await register('member@example.com', role: 'member');
      final seen =
          await call('GET', '/api/v1/team-board/discord', token: member);
      expect(seen['raw'], isNot(contains(_token)));

      final unlinked =
          await call('DELETE', '/api/v1/team-board/discord/token', token: lead);
      expect(unlinked['linked'], isFalse);
      expect(unlinked['bot'], isNull);
    });

    test('rules are saved, cleaned and survive a restart', () async {
      final lead = await register('lead@example.com', role: 'lead');
      final saved =
          await call('PUT', '/api/v1/team-board/discord', token: lead, json: {
        'automod': [
          {
            'words': ['Slur', 'slur'],
            'warn': 'Keep it friendly.',
            'timeoutMinutes': 5,
          }
        ],
        'replies': [
          {
            'triggers': ['modpack'],
            'reply': 'Grab it from #downloads.',
            'match': 'contains',
          }
        ],
      });
      expect(saved['httpStatus'], 200, reason: '$saved');
      final automod = (saved['automod'] as List).single as Map;
      expect(automod['words'], ['slur']);
      expect(automod['timeoutMinutes'], 5);

      final bad =
          await call('PUT', '/api/v1/team-board/discord', token: lead, json: {
        'replies': [
          {'triggers': [], 'reply': 'x'}
        ],
      });
      expect(bad['httpStatus'], 400);

      expect(saved['automodOn'], isFalse);
      final on = await call('PUT', '/api/v1/team-board/discord',
          token: lead, json: {'automodOn': true});
      expect(on['automodOn'], isTrue);
      expect(on['repliesOn'], isFalse);
      expect(on['automod'], hasLength(1));

      final reopened = TeamDiscordBot(dir.path);
      expect(reopened.automodOn, isTrue);
      expect(reopened.repliesOn, isFalse);
      expect(reopened.automod.single.words, ['slur']);
      expect(reopened.automod.single.warn, 'Keep it friendly.');
      expect(reopened.replies.single.reply, 'Grab it from #downloads.');
      expect(reopened.replies.single.match, 'contains');
    });

    test('only a lead picks the model behind the swear filter', () async {
      final lead = await register('lead@example.com', role: 'lead');
      final helper = await register('helper@example.com', role: 'member');
      final settings =
          await call('GET', '/api/v1/team-board/settings', token: lead);
      final helperId = (settings['members'] as List)
          .firstWhere((m) => (m as Map)['role'] == 'member')['id'];
      final granted =
          await call('PUT', '/api/v1/team-board/settings', token: lead, json: {
        'members': [
          {
            'id': helperId,
            'permissions': ['botSettings'],
            'tags': <String>[],
          }
        ],
      });
      expect(granted['httpStatus'], 200, reason: '$granted');

      Future<Map<String, dynamic>> put(String token, Map preset) =>
          call('PUT', '/api/v1/team-board/discord', token: token, json: {
            'presets': [preset],
          });
      Map swears(Map<String, dynamic> r) => (r['presets'] as List)
          .firstWhere((p) => (p as Map)['kind'] == 'swears') as Map;

      final set = await put(lead,
          {'kind': 'swears', 'enabled': true, 'model': 'perplexity/decider'});
      expect(set['canPickModel'], isTrue);
      expect(swears(set)['model'], 'perplexity/decider');

      final refused =
          await put(helper, {'kind': 'swears', 'enabled': true, 'model': ''});
      expect(refused['httpStatus'], 403);
      final kept = await put(
          helper, {'kind': 'swears', 'enabled': false, 'warn': 'Easy.'});
      expect(kept['httpStatus'], 200);
      expect(kept['canPickModel'], isFalse);
      expect(swears(kept)['model'], 'perplexity/decider');
      expect(swears(kept)['warn'], 'Easy.');

      await put(helper, {'kind': 'slurs', 'enabled': true});
      final reopened = TeamDiscordBot(dir.path);
      expect(reopened.presets.first.enabled, isTrue);
      expect(reopened.presets.last.model, 'perplexity/decider');

      expect(
          (await call('GET', '/api/v1/team-board/discord/models',
              token: helper))['httpStatus'],
          403);
    });

    test('the model decides whether swearing goes', () async {
      final lead = await register('lead@example.com', role: 'lead');
      final calls = <String>[];
      final asked = <Map<String, dynamic>>[];
      var reply = const DeciderReply(answers: {
        'targeted': {'noul': 0.9}
      });
      final bot = api.teamDiscord
        ..rest = (token, method, path, {body, reason}) async {
          calls.add('$method $path');
          return DiscordRestResult(200, [
            if (method == 'GET')
              for (final (who, text) in [('kim', 'second'), ('sam', 'first')])
                {
                  'content': text,
                  'author': {'id': '1', 'username': who},
                },
          ]);
        }
        ..judge = (body) async {
          asked.add(body);
          return reply;
        };
      await call('PUT', '/api/v1/team-board/discord/token',
          token: lead, json: {'token': _token});
      await call('PUT', '/api/v1/team-board/discord', token: lead, json: {
        'automodOn': true,
        'repliesOn': true,
        'replies': [
          {
            'triggers': ['modpack'],
            'reply': 'See #downloads.'
          }
        ],
        'presets': [
          {'kind': 'slurs', 'enabled': true},
          {'kind': 'swears', 'enabled': true, 'model': 'perplexity/decider'},
        ],
      });
      Future<void> say(String text, {String quoted = 'try it again'}) {
        calls.clear();
        return bot.handleGatewayEvent('MESSAGE_CREATE', {
          'id': '900',
          'guild_id': '1',
          'channel_id': '5',
          'content': text,
          'author': {'id': '42', 'username': 'steve'},
          'mentions': [
            {'id': '43', 'username': 'alex'}
          ],
          'referenced_message': {
            'content': quoted,
            'author': {'id': '43', 'username': 'alex'},
          },
        });
      }

      await say('fuck you <@43>');
      expect(calls, contains('DELETE /channels/5/messages/900'));
      final state = asked.single['state'] as String;
      expect(state, contains('fuck you @alex'));
      expect(state, contains('try it again'));
      expect(state.indexOf('first'), lessThan(state.indexOf('second')));

      reply = const DeciderReply(answers: {
        'targeted': {'noul': 0.1}
      });
      await say('where is the fucking modpack');
      expect(calls.where((c) => c.startsWith('DELETE')), isEmpty);
      expect(calls, contains('POST /channels/5/messages'),
          reason: 'a message that stays still gets its auto reply');
      expect(bot.log.any((e) => e.kind == 'automod_kept'), isTrue);

      reply = const DeciderReply(error: 'HTTP 500');
      await say('fuck');
      expect(calls.where((c) => c.startsWith('DELETE')), isEmpty);
      expect(bot.log.first.detail, contains('HTTP 500'));

      asked.clear();
      for (final clean in ['good morning', 'you are useless', 'see class 5']) {
        await say(clean, quoted: 'fuck you');
        expect(asked, isEmpty, reason: 'no swear word, so no model: $clean');
        expect(calls, isEmpty, reason: 'nor is the context fetched: $clean');
      }

      await say('n1gger');
      expect(calls, contains('DELETE /channels/5/messages/900'));
      expect(asked, isEmpty, reason: 'slurs go without asking');

      asked.clear();
      for (var i = 0; i < 40; i++) {
        await say('fuck');
      }
      expect(asked.length, lessThan(kDiscordMaxJudgementsPerMinute));
    });

    test('automod tells the author in a DM and privately in the channel',
        () async {
      final lead = await register('lead@example.com', role: 'lead');
      final calls = <(String, Map?)>[];
      var dmsClosed = false;
      final bot = api.teamDiscord
        ..rest = (token, method, path, {body, reason}) async {
          calls.add(('$method $path', body as Map?));
          if (path == '/users/@me/channels') {
            return DiscordRestResult(200, {'id': '77'});
          }
          if (path == '/channels/77/messages' && dmsClosed) {
            return DiscordRestResult(403, {'code': 50007, 'message': 'no'});
          }
          return DiscordRestResult(200, {'id': '901'});
        };
      await call('PUT', '/api/v1/team-board/discord/token',
          token: lead, json: {'token': _token});
      await call('PUT', '/api/v1/team-board/discord', token: lead, json: {
        'automodOn': true,
        'automod': [
          {
            'words': ['badword'],
            'warn': 'Keep it friendly.',
            'timeoutMinutes': 60,
          },
        ],
      });
      Future<void> say(String userId) {
        calls.clear();
        return bot.handleGatewayEvent('MESSAGE_CREATE', {
          'id': '900',
          'guild_id': '1',
          'channel_id': '5',
          'content': 'badword',
          'author': {'id': userId, 'username': 'steve'},
        });
      }

      Map? sent(String what) =>
          calls.where((c) => c.$1 == what).firstOrNull?.$2;

      await say('42');
      expect(sent('POST /users/@me/channels'), {'recipient_id': '42'});
      final dm = sent('POST /channels/77/messages')!['content'] as String;
      expect(dm, contains('<#5>'));
      expect(dm, contains('Keep it friendly.'));
      expect(dm, contains('timeout for 1 hour.'));
      final ping = sent('POST /channels/5/messages')!;
      expect(ping['content'], startsWith('<@42> '));
      expect(jsonEncode(ping), isNot(contains('Keep it friendly.')),
          reason: 'everyone can read the ping');
      final button = ((ping['components'] as List).single['components'] as List)
          .single as Map;

      Future<Map> press(String userId) async {
        calls.clear();
        await bot.handleGatewayEvent('INTERACTION_CREATE', {
          'id': '55',
          'token': 'tok',
          'type': 3,
          'channel_id': '5',
          'message': {'id': '901'},
          'member': {
            'user': {'id': userId}
          },
          'data': {'component_type': 2, 'custom_id': button['custom_id']},
        });
        final data = sent('POST /interactions/55/tok/callback')!['data'] as Map;
        expect(data['flags'], 64);
        return data;
      }

      expect((await press('43'))['content'], contains('someone else'));
      expect(calls, hasLength(1), reason: 'the notice stays for its reader');
      expect((await press('42'))['content'], contains('Keep it friendly.'));
      expect(calls.last.$1, 'DELETE /channels/5/messages/901');
      expect((await press('42'))['content'], contains('expired'));

      await say('42');
      expect(
          calls.map((c) => c.$1),
          [
            'DELETE /channels/5/messages/900',
            'PATCH /guilds/1/members/42',
          ],
          reason: 'told a moment ago, so only removed');

      dmsClosed = true;
      await say('44');
      expect(sent('POST /channels/5/messages'), isNotNull);
      expect(bot.log.any((e) => e.kind == 'error'), isFalse,
          reason: 'closed DMs are their choice, not a fault');
    });

    test('/mentiontask answers with the numbered entry', () async {
      final lead = await register('lead@example.com', role: 'lead');
      final posted = <String, Object?>{};
      final bot = api.teamDiscord
        ..rest = (token, method, path, {body, reason}) async {
          if (method == 'POST' || method == 'PATCH') posted[path] = body;
          return DiscordRestResult(200, {});
        };
      await call('PUT', '/api/v1/team-board/discord/token',
          token: lead, json: {'token': _token});
      final made = await call('POST', '/api/v1/team-board/entries',
          token: lead,
          json: {'kind': 'bug', 'title': 'Chest eats rubies', 'brief': 'x'});
      expect(made['number'], 1, reason: '$made');

      await bot.handleGatewayEvent('READY', {
        'user': {'id': '7', 'username': 'luma'},
        'application': {'id': '7'},
      });
      expect(
          (posted['/applications/7/commands'] as Map)['name'], 'mentiontask');

      Future<Map> ask(int number) async {
        await bot.handleGatewayEvent('INTERACTION_CREATE', {
          'id': '55',
          'application_id': '7',
          'token': 'tok',
          'type': 2,
          'data': {
            'name': 'mentiontask',
            'options': [
              {'name': 'id', 'type': 4, 'value': number},
            ],
          },
        });
        final callback = posted['/interactions/55/tok/callback'] as Map;
        if (callback['type'] == 5) {
          final body = posted['/webhooks/7/tok/messages/@original'];
          return body is DiscordMultipart ? body.data : body as Map;
        }
        return callback['data'] as Map;
      }

      final found = await ask(1);
      final embed = (found['embeds'] as List).single as Map;
      expect(embed['title'], '#1 Chest eats rubies');
      expect(embed['description'], 'x');
      expect(jsonEncode(embed), isNot(contains('lead@example.com')),
          reason: 'emails never reach Discord');

      final parent = api.teamBoard.entry(made['id'] as String)!;
      await call('POST', '/api/v1/team-board/entries', token: lead, json: {
        'kind': 'model',
        'title': 'Chest texture',
        'brief': 'Paint the lid',
        'parentId': parent.id,
      });
      for (var i = 0; i < 12; i++) {
        final fileId = TeamBoardStore.newId();
        final bytes = Uint8List.fromList([137, 80, 78, 71, i]);
        await api.teamBoard.writeFile(fileId, bytes);
        parent.files.add(TeamBoardFile(
          id: fileId,
          name: i == 0 ? 'chest texture.PNG' : 'model_$i.json',
          sizeBytes: bytes.length,
          uploaderId: parent.authorId,
          uploaderEmail: parent.authorEmail,
          createdAtMs: 0,
        ));
      }
      final detailed = await ask(1);
      final rich = (detailed['embeds'] as List).first as Map;
      expect(rich['image'], {'url': 'attachment://0_chest_texture.PNG'});
      final fields = rich['fields'] as List;
      expect(
          fields,
          contains(predicate((dynamic f) =>
              f['name'] == 'Subentries (1)' &&
              (f['value'] as String).contains('#2 Chest texture'))));
      final upload =
          posted['/webhooks/7/tok/messages/@original'] as DiscordMultipart;
      expect(upload.files, hasLength(10));
      expect(upload.files.first.bytes, [137, 80, 78, 71, 0]);
      final wire = latin1.decode(upload.encode());
      expect(wire, contains('name="payload_json"'));
      expect(wire, contains('name="files[0]"; filename="0_chest_texture.PNG"'));
      expect(wire, endsWith('--${upload.boundary}--\r\n'));
      expect(
          (posted['/webhooks/7/tok'] as DiscordMultipart).files, hasLength(2));

      await api.teamBoard.deleteFile(parent.files.first.id);
      final unavailable = await ask(1);
      expect(unavailable['content'], contains('chest texture.PNG'));
      expect((unavailable['embeds'] as List).first['image'], isNull);

      final missing = await ask(99);
      expect(missing['flags'], 64);
      expect(missing['content'], contains('#99'));
    });

    test('a forum post goes on the board and stays in step with it', () async {
      final lead = await register('lead@example.com', role: 'lead');
      final calls = <String>[];
      final posted = <Object?>[];
      final bot = api.teamDiscord
        ..rest = (token, method, path, {body, reason}) async {
          calls.add('$method $path');
          if (method == 'GET' && path == '/channels/900/messages/900') {
            return DiscordRestResult(200, {
              'id': '900',
              'content': 'The game crashes when I open the ruby chest.',
              'author': {'id': '42', 'username': 'steve', 'bot': false},
              'attachments': [
                {
                  'filename': 'crash.jpg',
                  'url': 'https://cdn.discordapp.com/a/crash.jpg',
                  'size': 10,
                  'content_type': 'image/jpeg',
                },
              ],
            });
          }
          if (method == 'POST') posted.add(body);
          return DiscordRestResult(200, {});
        }
        ..download = (url, max) async =>
            url.endsWith('.log') ? utf8.encode('[main/INFO] boom\n') : null;

      await call('PUT', '/api/v1/team-board/discord/token',
          token: lead, json: {'token': _token});
      final saved =
          await call('PUT', '/api/v1/team-board/discord', token: lead, json: {
        'forumsOn': true,
        'trackers': [
          {
            'forumId': '100',
            'forumName': 'bug-reports',
            'kind': 'bug',
            'require': 'both',
            'missingMessage': 'Please attach your latest.log.',
            'doneMessage': 'This was {status} in the mod.',
          }
        ],
      });
      expect(saved['httpStatus'], 200, reason: '$saved');
      expect(saved['forumsOn'], isTrue);

      await bot.handleGatewayEvent('GUILD_CREATE', {
        'id': '1',
        'name': 'Mod Team',
        'channels': [
          {
            'id': '100',
            'type': 15,
            'name': 'bug-reports',
            'available_tags': [
              {'id': '5', 'name': 'Crash'}
            ],
          },
          {'id': '101', 'type': 0, 'name': 'general'},
        ],
      });
      final state =
          await call('GET', '/api/v1/team-board/discord', token: lead);
      expect((state['forums'] as List).single,
          containsPair('name', 'bug-reports'));

      Future<void> thread(String id, String forum) =>
          bot.handleGatewayEvent('THREAD_CREATE', {
            'id': id,
            'parent_id': forum,
            'guild_id': '1',
            'name': 'Ruby chest crash',
            'newly_created': true,
            'applied_tags': ['5'],
          });
      await thread('900', '100');
      await thread('900', '100');
      await thread('901', '101');

      var board = await call('GET', '/api/v1/team-board', token: lead);
      final entry = (board['entries'] as List).single as Map;
      expect(entry['kind'], 'bug');
      expect(entry['title'], 'Ruby chest crash');
      expect(entry['author'], 'steve');
      expect(entry['brief'], contains('ruby chest'));
      final link = entry['discord'] as Map;
      expect(link['url'], 'https://discord.com/channels/1/900');
      expect(link['missing'], 'log');
      expect((link['attachments'] as List).single['name'], 'crash.jpg');
      expect(posted.single, containsPair('content', contains('<@42>')));

      await bot.handleGatewayEvent('MESSAGE_CREATE', {
        'id': '950',
        'channel_id': '900',
        'guild_id': '1',
        'content': 'here you go',
        'author': {'id': '42', 'username': 'steve'},
        'attachments': [
          {
            'filename': 'latest.log',
            'url': 'https://cdn.discordapp.com/a/latest.log',
            'size': 16,
          },
        ],
      });
      final id = entry['id'];
      var full =
          await call('GET', '/api/v1/team-board/entries/$id', token: lead);
      expect((full['discord'] as Map)['missing'], '');
      final file = (full['files'] as List).single as Map;
      expect(file['name'], 'latest.log');
      expect(file['fromDiscord'], isTrue);
      final message = (full['messages'] as List).single as Map;
      expect(message['text'], 'here you go\n\nShared latest.log');
      expect(message['fromDiscord'], isTrue);

      calls.clear();
      posted.clear();
      await call('POST', '/api/v1/team-board/entries/$id/stage',
          token: lead, json: {'stage': 'added'});
      for (var i = 0; i < 100 && calls.length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(calls, ['POST /channels/900/messages', 'PATCH /channels/900']);
      expect(
          posted.single, containsPair('content', 'This was fixed in the mod.'));

      calls.clear();
      await call('POST', '/api/v1/team-board/entries/$id/close',
          token: lead, json: {'closed': true});
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(calls, isEmpty, reason: 'the thread was already told');

      await bot.handleGatewayEvent('MESSAGE_CREATE', {
        'id': '951',
        'channel_id': '900',
        'guild_id': '1',
        'content': 'still broken?',
        'author': {'id': '43', 'username': 'alex'},
      });
      full = await call('GET', '/api/v1/team-board/entries/$id', token: lead);
      expect(full['messages'], hasLength(1),
          reason: 'a closed entry takes no more replies');
      board = await call('GET', '/api/v1/team-board', token: lead);
      expect(board['entries'], hasLength(1));

      final metrics = (await call('GET', '/api/v1/team-board/discord',
          token: lead))['metrics'] as Map;
      expect(metrics['cpuMs'], isA<int>());
      expect(bot.meter.cpuMicros, greaterThan(0));
      expect(metrics['diskWrittenBytes'], greaterThan(0),
          reason: 'its settings and the board saves its posts set off');
      expect(metrics['attachmentBytes'], 17, reason: 'only latest.log');
      expect(metrics['settingsBytes'],
          File('${dir.path}/team_board/discord.json').lengthSync());
      expect(metrics['memoryBytes'], greaterThan(0));
    });

    test('a honeypot catches whoever posts there, except moderators', () async {
      final lead = await register('lead@example.com', role: 'lead');
      final calls = <(String, Object?)>[];
      var answer = DiscordRestResult(200, {});
      final notices = <String, Map>{};
      final noticeCalls = <String>[];
      var noticeId = 900;
      final bot = api.teamDiscord
        ..rest = (token, method, path, {body, reason}) async {
          if (body is Map && body['embeds'] is List) {
            noticeCalls.add('$method $path');
            final id =
                method == 'POST' ? '${noticeId++}' : path.split('/').last;
            if (method == 'PATCH' && !notices.containsKey(id)) {
              return DiscordRestResult(404, null);
            }
            notices[id] = (body['embeds'] as List).single as Map;
            return DiscordRestResult(200, {'id': id});
          }
          if (method == 'DELETE' &&
              notices.remove(path.split('/').last) != null) {
            noticeCalls.add('$method $path');
            return DiscordRestResult(204, null);
          }
          calls.add(('$method $path', body));
          return path.contains('/messages/')
              ? DiscordRestResult(204, null)
              : answer;
        };
      await call('PUT', '/api/v1/team-board/discord/token',
          token: lead, json: {'token': _token});
      await bot.handleGatewayEvent('GUILD_CREATE', {
        'id': '1',
        'name': 'Mod Team',
        'owner_id': '9',
        'channels': [
          {'id': '101', 'type': 0, 'name': 'general'},
          {'id': '104', 'type': 0, 'name': 'do-not-post'},
        ],
        'roles': [
          {'id': '1', 'permissions': '8192'},
          {'id': '20', 'permissions': '8192'},
          {'id': '21', 'permissions': '2048'},
        ],
      });

      Future<Map<String, dynamic>> trap(String action, {int clear = 0}) =>
          call('PUT', '/api/v1/team-board/discord', token: lead, json: {
            'honeypotOn': true,
            'honeypots': [
              {
                'channelId': '104',
                'action': action,
                'timeoutMinutes': 60,
                'clearHours': clear,
              },
            ],
          });
      Future<List<String>> say(String user,
          {String channel = '104',
          List<String>? roles = const ['21'],
          int type = 0}) async {
        calls.clear();
        await bot.handleGatewayEvent('MESSAGE_CREATE', {
          'id': '5',
          'type': type,
          'channel_id': channel,
          'guild_id': '1',
          'content': '',
          'author': {'id': user, 'username': 'user$user'},
          if (roles != null) 'member': {'roles': roles},
        });
        return [for (final c in calls) c.$1];
      }

      Future<void> settle() =>
          Future<void>.delayed(const Duration(milliseconds: 100));
      Object? caught() => (notices.values.single['fields'] as List).single;

      const removed = 'DELETE /channels/104/messages/5';
      final saved = await trap('kick', clear: 2);
      await settle();
      expect(noticeCalls, ['POST /channels/104/messages']);
      expect(
          notices['900']!['description'],
          contains(
              '**kicked from this server**, and their messages from the last 2 hours are deleted'));
      expect(caught(), containsPair('value', '0'));
      expect(saved['httpStatus'], 200, reason: '$saved');
      expect(TeamDiscordBot(dir.path).honeypots.single.clearHours, 2);

      expect(await say('40', channel: '101'), isEmpty);
      expect(await say('40', type: 7), isEmpty,
          reason: 'joining is not posting');
      expect(await say('9'), isEmpty, reason: 'the owner');
      expect(await say('41', roles: ['20']), isEmpty, reason: 'a moderator');
      expect(await say('42', roles: null), isEmpty,
          reason: 'nobody is kicked on a guess');

      expect(await say('43'), [
        removed,
        'PUT /guilds/1/bans/43',
        'DELETE /guilds/1/bans/43',
      ]);
      expect(calls[1].$2, {'delete_message_seconds': 7200});
      expect(await say('43'), [removed], reason: 'already dealt with');

      expect(caught(), containsPair('value', '1'));
      expect(noticeCalls.last, 'PATCH /channels/104/messages/900');
      final trapId = bot.honeypots.single.id;
      expect(TeamDiscordBot(dir.path).honeypotCaught(trapId), 1,
          reason: 'the count survives a restart');

      // The app sends the rule's id back, so a new punishment keeps the count.
      final edited =
          await call('PUT', '/api/v1/team-board/discord', token: lead, json: {
        'honeypots': [
          {
            'id': trapId,
            'channelId': '104',
            'action': 'timeout',
            'timeoutMinutes': 60,
          },
        ],
      });
      expect((edited['honeypots'] as List).single['caught'], 1);
      await settle();
      expect(notices['900']!['description'],
          contains('**put in timeout for 1 hour**.'));
      expect(caught(), containsPair('value', '1'));

      // A deleted notice comes back with the next catch.
      notices.clear();
      expect(await say('50'), [removed, 'PATCH /guilds/1/members/50']);
      expect(notices.keys, ['901']);
      expect(caught(), containsPair('value', '2'));

      await trap('kick');
      expect(await say('44'), [removed, 'DELETE /guilds/1/members/44']);
      await trap('ban', clear: 24);
      expect(await say('45'), [removed, 'PUT /guilds/1/bans/45']);
      await trap('timeout');
      expect(await say('46'), [removed, 'PATCH /guilds/1/members/46']);

      answer = DiscordRestResult(403, {'code': 50013});
      expect(await say('47'), hasLength(2));
      expect(await say('47'), hasLength(2),
          reason: 'a failure is tried again on the next message');

      await bot.handleGatewayEvent('GUILD_ROLE_UPDATE', {
        'guild_id': '1',
        'role': {'id': '21', 'permissions': '8'},
      });
      expect(await say('48'), isEmpty, reason: 'the role moderates now');

      final log =
          (await call('GET', '/api/v1/team-board/discord', token: lead))['log']
              as List;
      expect([
        for (final e in log)
          if (e['kind'] == 'honeypot') e['detail']
      ], [
        'timeout',
        'ban',
        'kick',
        'timeout',
        'kick'
      ]);
      expect(
          log.where((e) =>
              e['kind'] == 'error' &&
              '${e['detail']}'.contains('may not time out members')),
          hasLength(2));

      expect(notices, hasLength(1), reason: 'replaced traps take theirs along');
      await call('PUT', '/api/v1/team-board/discord',
          token: lead, json: {'honeypotOn': false});
      await settle();
      expect(notices, isEmpty, reason: 'nothing is caught here any more');
      expect(await say('49', roles: const []), isEmpty,
          reason: 'the plugin is off');
      expect((await trap('shoot'))['httpStatus'], 400);
    });

    test('board updates, scheduled messages and the spam filter', () async {
      final lead = await register('lead@example.com', role: 'lead');
      final posted = <String, List<Map>>{};
      final calls = <String>[];
      final bot = api.teamDiscord
        ..rest = (token, method, path, {body, reason}) async {
          calls.add('$method $path');
          if (method == 'POST' && body is Map) {
            posted.putIfAbsent(path, () => []).add(body);
          }
          return DiscordRestResult(200, {});
        };
      await call('PUT', '/api/v1/team-board/discord/token',
          token: lead, json: {'token': _token});
      await call('PUT', '/api/v1/team-board/me',
          token: lead, json: {'name': 'Ana*'});
      await bot.handleGatewayEvent('GUILD_CREATE', {
        'id': '1',
        'name': 'Mod Team',
        'channels': [
          {'id': '101', 'type': 0, 'name': 'general'},
          {'id': '102', 'type': 5, 'name': 'changelog'},
          {'id': '100', 'type': 15, 'name': 'bug-reports'},
          {'id': '103', 'type': 2, 'name': 'voice'},
        ],
      });

      final saved =
          await call('PUT', '/api/v1/team-board/discord', token: lead, json: {
        'announceOn': true,
        'announcers': [
          {
            'channelId': '102',
            'channelName': 'changelog',
            'events': ['new', 'added', 'closed'],
            'kinds': ['bug'],
          },
        ],
        'spamOn': true,
        'spam': [
          {'check': 'invites', 'warn': 'No invite links here.'},
          {'check': 'flood', 'limit': 3, 'timeoutMinutes': 10},
        ],
        'schedules': [
          {
            'channelId': '101',
            'message': 'Weekly playtest!',
            'days': [1, 2, 3, 4, 5, 6, 7],
            'minuteOfDay': 0,
          },
        ],
      });
      expect(saved['httpStatus'], 200, reason: '$saved');
      expect([for (final c in saved['channels'] as List) c['name']],
          ['changelog', 'general']);
      expect((saved['spam'] as List), hasLength(2));
      expect(saved['scheduleOn'], isFalse);

      Future<void> settle() async {
        for (var i = 0; i < 20; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      }

      final created = await call('POST', '/api/v1/team-board/entries',
          token: lead,
          json: {'kind': 'bug', 'title': 'Ruby *chest* crash', 'brief': ''});
      final model = await call('POST', '/api/v1/team-board/entries',
          token: lead, json: {'kind': 'model', 'title': 'Ruby sword'});
      expect(model['httpStatus'], 201);
      await settle();
      final news = posted['/channels/102/messages']!;
      expect(news, hasLength(1), reason: 'models are not announced here');
      expect(news.single['content'],
          '🆕 New bug **#1 Ruby \\*chest\\* crash**, filed by Ana\\*');
      expect(news.single['allowed_mentions'], {'parse': []});

      final id = created['id'];
      await call('POST', '/api/v1/team-board/entries/$id/stage',
          token: lead, json: {'stage': 'claimed'});
      await call('POST', '/api/v1/team-board/entries/$id/stage',
          token: lead, json: {'stage': 'added'});
      await call('POST', '/api/v1/team-board/entries/$id/close',
          token: lead, json: {'closed': true});
      await settle();
      expect([
        for (final m in news) m['content']
      ], [
        contains('New bug'),
        '🎉 **#1 Ruby \\*chest\\* crash** was fixed',
        '🔒 **#1 Ruby \\*chest\\* crash** was closed',
      ]);

      await call('PUT', '/api/v1/team-board/discord',
          token: lead, json: {'announceOn': false});
      await call('POST', '/api/v1/team-board/entries',
          token: lead, json: {'kind': 'bug', 'title': 'Quiet'});
      await settle();
      expect(news, hasLength(3), reason: 'the plugin is off');

      // Scheduled messages: switching the plugin on never posts what it
      // missed, and each time posts once.
      await call('PUT', '/api/v1/team-board/discord',
          token: lead, json: {'scheduleOn': true});
      final midnight = DateTime.now().toUtc();
      final today = DateTime.utc(midnight.year, midnight.month, midnight.day);
      await bot.runSchedules(now: today.add(const Duration(minutes: 1)));
      expect(posted['/channels/101/messages'], isNull);
      final tomorrow = today.add(const Duration(days: 1, minutes: 2));
      await bot.runSchedules(now: tomorrow);
      await bot.runSchedules(now: tomorrow);
      expect(posted['/channels/101/messages']!.single['content'],
          'Weekly playtest!');
      final reopened = TeamDiscordBot(dir.path);
      expect(reopened.schedules.single.message, 'Weekly playtest!');
      reopened
        ..rest = bot.rest
        ..board = api.teamBoard;
      await reopened.runSchedules(now: tomorrow);
      expect(posted['/channels/101/messages'], hasLength(1),
          reason: 'a restart does not post it again');

      // Spam filter.
      calls.clear();
      Future<void> say(String id, String text) =>
          bot.handleGatewayEvent('MESSAGE_CREATE', {
            'id': id,
            'channel_id': '101',
            'guild_id': '1',
            'content': text,
            'author': {'id': '42', 'username': 'steve'},
          });
      await say('1', 'join my server discord.gg/abc');
      expect(calls, [
        'DELETE /channels/101/messages/1',
        'POST /channels/101/messages',
      ]);
      expect(posted['/channels/101/messages']!.last['content'],
          '<@42> No invite links here.');
      calls.clear();
      await say('2', 'discord.gg/abc');
      expect(calls, ['DELETE /channels/101/messages/2'],
          reason: 'warned a moment ago, so only removed');
      calls.clear();
      await say('3', 'a');
      expect(calls, isEmpty);
      await say('4', 'b');
      expect(calls,
          ['DELETE /channels/101/messages/4', 'PATCH /guilds/1/members/42'],
          reason: 'the fourth message in ten seconds is a flood');
      final log =
          (await call('GET', '/api/v1/team-board/discord', token: lead))['log']
              as List;
      expect(log.where((e) => e['kind'] == 'spam'), hasLength(3));
      expect(log.where((e) => e['kind'] == 'board'), hasLength(3));
      expect(log.where((e) => e['kind'] == 'schedule'), hasLength(1));

      final bad =
          await call('PUT', '/api/v1/team-board/discord', token: lead, json: {
        'schedules': [
          {'channelId': '101', 'message': 'x', 'days': [], 'minuteOfDay': 0}
        ]
      });
      expect(bad['httpStatus'], 400);
    });
  });

  group('metrics', () {
    void spin() {
      final clock = Stopwatch()..start();
      while (clock.elapsedMicroseconds < 30000) {}
    }

    test('only work in the bot’s zone counts as its CPU', () async {
      final meter = DiscordBotMeter();
      spin();
      expect(meter.cpuMicros, 0);
      meter.runSync(spin);
      expect(meter.cpuMicros, greaterThanOrEqualTo(30000));
      final before = meter.cpuMicros;
      await meter.run(() async {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        spin();
      });
      final added = meter.cpuMicros - before;
      expect(added, greaterThanOrEqualTo(30000));
      expect(added, lessThan(400000), reason: 'waiting is not CPU');
      spin();
      expect(meter.cpuMicros, before + added);
    });

    test('only the bot’s disk writes are counted', () async {
      final dir = await Directory.systemTemp.createTemp('team_discord_meter');
      addTearDown(() => dir.delete(recursive: true));
      final meter = DiscordBotMeter();
      await atomicWriteString('${dir.path}/a', 'hello');
      expect(meter.diskWrittenBytes, 0);
      await meter.run(() => atomicWriteString('${dir.path}/b', 'héllo'));
      expect(meter.diskWrittenBytes, 6);
    });

    test('samples turn totals into rates and keep ten minutes', () async {
      final meter = DiscordBotMeter()..netInBytes = 1000;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final s = meter.sample(memoryBytes: 10, storageBytes: 20);
      expect(s.netInPerSecond, inInclusiveRange(1000, 10000));
      expect(s.memoryBytes, 10);
      expect(s.storageBytes, 20);
      expect(meter.sample(memoryBytes: 0, storageBytes: 0).netInPerSecond, 0);
      for (var i = 0; i < kDiscordMeterSamples + 5; i++) {
        meter.sample(memoryBytes: 0, storageBytes: 0);
      }
      expect(meter.samples, hasLength(kDiscordMeterSamples));
    });

    test('byte counting', () {
      expect(discordUtf8Length('abc'), 3);
      expect(discordUtf8Length('é€😀'), 2 + 3 + 4);
      expect(discordWsFrameBytes(10, masked: false), 12);
      expect(discordWsFrameBytes(200, masked: true), 208);
      expect(discordWsFrameBytes(70000, masked: false), 70010);
      expect(
          discordApproxBytes([
            'ab',
            {'k': 'v'}
          ]),
          greaterThan(discordApproxBytes(['ab'])));
    });
  });
}
