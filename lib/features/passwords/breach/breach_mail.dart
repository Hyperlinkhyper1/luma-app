import '../../plugins/installed/mail/mail_models.dart';
import '../../plugins/installed/mail/mail_repository.dart';
import '../../plugins/installed/mail/mail_transport.dart';

/// Kinds of data a breach warning can name as leaked.
enum LeakedData {
  name,
  email,
  birthDate,
  phone,
  address,
  password,
  payment,
  identity,
}

/// A mail in which a company says the user's data leaked.
class BreachMail {
  const BreachMail({required this.mail, required this.leaked});

  final MailMessageSummary mail;
  final Set<LeakedData> leaked;

  static final _automatic = RegExp(
    r'\s*[(\[]?\b(no|do.?not|niet)[-_. ]?(reply|beantwoorden)\b[)\]]?',
    caseSensitive: false,
  );

  /// Who sent it, without the "(no-reply)".
  String get company {
    final name = mail.from.name.replaceAll(_automatic, '').trim();
    return name.isEmpty ? mail.from.email.split('@').last : name;
  }

  /// Whether a login for [service] is one at the company that sent this.
  bool isFrom(String service) {
    String plain(String s) =>
        s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
    final wanted = plain(
      service
          .toLowerCase()
          .replaceFirst(RegExp(r'^(https?://)?(www\.)?'), '')
          .split('/')
          .first
          .replaceFirst(RegExp(r'\.[a-z]{2,}$'), ''),
    );
    if (wanted.length < 3) return false;
    final host = mail.from.email.split('@').last.toLowerCase().split('.');
    return plain(company) == wanted ||
        host.take(host.length - 1).map(plain).contains(wanted);
  }
}

/// Tells a company's own breach warning from the many mails that only talk
/// about breaches: news, sign-in alerts and new privacy policies.
///
/// It runs on this device and works by points, because no single phrase is
/// enough: such a mail speaks of an incident, says that data got out and
/// addresses the reader about it.
class BreachMailClassifier {
  const BreachMailClassifier._();

  /// What the mail provider is asked to search for. A warning often has a
  /// subject that says nothing ("Important information about your profile"),
  /// so these are looked for in the whole mail.
  static const searches = [
    'data breach',
    'data leak',
    'security incident',
    'security breach',
    'cybersecurity incident',
    'unauthorized access',
    'unauthorised access',
    'unauthorized party',
    'unauthorised party',
    'unauthorized third party',
    'unauthorised third party',
    'datalek',
    'beveiligingsincident',
    'onbevoegde partij',
    'onbevoegden',
    'onbevoegde derde',
    'ongeautoriseerde toegang',
    'Datenleck',
    'Datenpanne',
    'Sicherheitsvorfall',
    'unbefugte Dritte',
    'violation de données',
    'fuite de données',
    'accès non autorisé',
    'brecha de seguridad',
    'acceso no autorizado',
    'filtración de datos',
    '数据泄露',
  ];

  static RegExp _any(String pattern) =>
      RegExp(pattern, caseSensitive: false, unicode: true);

  static final _breach = _any(
    r'data ?(breach|leak)|(security|cyber\p{L}*|cyber security) (breach|incident)|datalek|beveiligingsincident|datenleck|datenpanne|datenschutzverletzung|sicherheitsvorfall|(violation|fuite) de donn|incident de (cyber)?s[eé]curit|(brecha|violaci[oó]n) de (seguridad|datos)|filtraci[oó]n de datos|incidente de seguridad|数据泄露|安全事件',
  );

  static final _intruder = _any(
    r'unauthori[sz]ed (\p{L}+ )?(access|part|person|individual|actor|user)|onbevoegd|ongeautoriseerd|unbefugt|non autoris[eé]|no autorizad|未经授权',
  );

  static final _exposed = _any(
    r'(access|expos|obtain|acquir|compromis|copi|stol|disclos|affect|download)\p{L}*|gain\p{L}* access|toegang (heeft |hebben )?(gekregen|gehad|verkregen)|gelekt|buitgemaakt|gestolen|ingezien|getroffen|zugriff|abgeflossen|betroffen|entwendet|acc[eéè]d|compromis|expos|divulgu|afectad|filtrad|sustra|访问|泄露',
  );

  static final _tells = _any(
    r'(inform|notify|let|tell|writing to) you|want(ed)? you to know|(laten|laat) (je|u|jou) weten|(je|u|jou) (te )?informeren|informeren (we|wij) (je|u)|(ihnen|dich|sie) .{0,40}(mitteilen|informieren)|vous informer|informarle|informarte|通知您',
  );

  static final _regulator = _any(
    r'\bCNIL\b|information commissioner|autoriteit persoonsgegevens|gegevensbescherming|data protection (authority|commission)|supervisory authority|toezichthouder|aufsichtsbeh|datenschutzbeh|autorit[eé] de (contr|protection)|protecci[oó]n de datos|law enforcement|\bpolitie\b',
  );

  static final _response = _any(
    r'vulnerab|kwetsbaar|verholpen|sicherheitsl[uü]cke|vuln[eé]rab|investigat|onderzoek|(sincerely|deeply) (sorry|apologi)|spijt ons|apologi[sz]e|entschuldig|bedauern|d[eé]sol[eé]|excuses|lamentamos|(stay|remain|be) (alert|vigilant)|(blijf|wees) (alert|waakzaam)|phishing',
  );

  static final _your = _any(
    r"\b(your|je|jouw|uw|ihre?n?|deine?n?|votre|vos|tus?|sus?)\b|您的|你的",
  );

  static final _signInAlert = _any(
    r"(wasn.t|was not|weren.t) you\b|new (sign|log).?in|verification code|(was|ben) (jij|je|u) dit niet|nieuwe (aanmelding|inlog)|verificatiecode|inlogpoging|(sign|log).?in attempt|neue anmeldung|nouvelle connexion|nuevo inicio de sesi",
  );

  static final _news = _any(
    r'newsletter|nieuwsbrief|webinar|podcast|read (more|the full)|lees (meer|verder)|this week in|% (off|korting)|sponsored|whitepaper|subscribe now',
  );

  static final _policy = _any(
    r'(updat|chang)\p{L}* (to )?(our|the) (privacy|terms)|(privacy (policy|statement)|privacybeleid|privacyverklaring|voorwaarden) .{0,30}(updated|changed|bijgewerkt|gewijzigd|aangepast)',
  );

  static final _not = _any(
    r"\b(not|no(?! autoriz)|never|none|nobody|niet|geen|nooit|niemand|nicht|keine?|nie|pas|aucune?|ninguna?|nunca)\b|n't\b|没有|未被|并未",
  );

  static final _data = <LeakedData, RegExp>{
    LeakedData.name: _any(
      r'\b(first |last |full |user|voor|achter|vor|nach)?(names?|naam|namen|name)\b|\b(pr[eé])?noms?\b|\bnombres?\b|姓名',
    ),
    LeakedData.email: _any(
      r'e-?mail.?(address|adres)|e-?mails?\b|adresses? (e-?mail|[eé]lectronique)|correos? electr|邮箱|电子邮件',
    ),
    LeakedData.birthDate: _any(
      r'(dates?|year) of birth|birth ?da(te|y)|geboorte(datum|data|jaar)|geburts(datum|tag)|dates? de naissance|fechas? de nacimiento|生日|出生日期',
    ),
    LeakedData.phone: _any(
      r'(tele)?phone|mobile number|telefoon|telefon|mobiel(e )?nummer|t[eé]l[eé]phone|tel[eé]fono|电话|手机',
    ),
    LeakedData.address: _any(
      r'(home|postal|shipping|delivery|billing|street|physical) address|(?<!mail |mail-|ip |ip-)\baddress(es)?\b|\b(woon|huis|post|thuis|bezorg)?adres(sen|gegevens)?\b|\banschrift|adresse postale|direcci[oó]n (postal|de env)|地址',
    ),
    LeakedData.password: _any(
      r'password|wachtwoord|passw[oö]rt|mots? de passe|contrase[nñ]a|credentials|inloggegevens|密码',
    ),
    LeakedData.payment: _any(
      r'credit.?card|(payment|bank|card) (card|detail|info|account|number|data)\p{L}*|\biban\b|bankgegevens|betaalgegevens|bankrekening|rekeningnummer|bankverbindung|bancaire|bancari|银行卡|信用卡',
    ),
    LeakedData.identity: _any(
      r'social security|passport|driver.?s licen[cs]e|national id|\bbsn\b|burgerservicenummer|paspoort|identiteitsbewijs|rijbewijs|reisepass|personalausweis|passeport|pasaporte|身份证|护照',
    ),
  };

  static final _parts = _any(
    r'(?<=[.!?;。！？])\s*(?=\s|\p{Script=Han})|,? \b(?:but|maar|aber|mais|pero|however)\b ',
  );

  static String _flat(String text) =>
      text.replaceAll('’', "'").replaceAll(RegExp(r'\s+'), ' ').trim();

  /// The kinds of data [body] names as leaked, or null when this isn't a
  /// breach warning.
  static Set<LeakedData>? read({
    required String from,
    required String subject,
    required String body,
  }) {
    final text = _flat('$subject. $body');
    final leaked = <LeakedData>{};
    var saysExposed = false;
    for (final part in text.split(_parts)) {
      if (!_exposed.hasMatch(part) && !_breach.hasMatch(part)) continue;
      if (_not.hasMatch(part) || !_your.hasMatch(part)) continue;
      saysExposed = true;
      for (final MapEntry(:key, :value) in _data.entries) {
        if (value.hasMatch(part)) leaked.add(key);
      }
    }
    if (from.toLowerCase().endsWith('@haveibeenpwned.com') &&
        _breach.hasMatch(text)) {
      return leaked;
    }
    final breach = _breach.hasMatch(text);
    final intruder = _intruder.hasMatch(text);
    if (!breach && !intruder || !saysExposed) return null;
    final points =
        (breach ? 3 : 0) +
        (intruder ? 2 : 0) +
        (leaked.isEmpty ? 0 : 2) +
        (_tells.hasMatch(text) ? 1 : 0) +
        (_regulator.hasMatch(text) ? 1 : 0) +
        (_response.hasMatch(text) ? 1 : 0) -
        (_signInAlert.hasMatch(text) ? 4 : 0) -
        (_news.hasMatch(text) ? 3 : 0) -
        (_policy.hasMatch(text) ? 4 : 0);
    return points >= 6 ? leaked : null;
  }

  /// The readable text of a mail: its plain part, else its HTML without tags.
  static String textOf(MailBody body) {
    final text = body.text?.trim() ?? '';
    if (text.isNotEmpty) return text;
    return (body.html ?? '')
        .replaceAll(
          RegExp(
            r'<(style|script|head)\b[^>]*>.*?</\1>',
            caseSensitive: false,
            dotAll: true,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll(RegExp('&(#39|rsquo|apos);'), "'")
        .replaceAll('&amp;', '&');
  }
}

class BreachScanResult {
  const BreachScanResult({required this.found, required this.complete});

  /// Newest first.
  final List<BreachMail> found;

  /// False when part of the inbox could not be searched, or it had more
  /// mails to read than one scan takes.
  final bool complete;
}

/// Searches a connected inbox for breach warnings.
///
/// The provider does the searching, and only mails that match are read, here
/// on the device. It goes through [MailRepository], so its sign-in lock holds,
/// and nothing is marked read, changed or stored.
class BreachMailScanner {
  const BreachMailScanner(this._mail);

  final MailRepository _mail;

  static const perSearch = 40;
  static const maxRead = 150;

  static bool _isAscii(String s) => s.codeUnits.every((c) => c < 128);

  Future<BreachScanResult> scan(
    String accountId, {
    void Function(double progress)? onProgress,
    bool Function()? cancelled,
  }) async {
    final candidates = <int, MailMessageSummary>{};
    var complete = true;
    const searches = BreachMailClassifier.searches;
    for (final (i, words) in searches.indexed) {
      if (cancelled?.call() ?? false) break;
      try {
        final mails = await _mail.search(
          accountId,
          text: words,
          count: perSearch,
        );
        if (mails.length >= perSearch) complete = false;
        for (final m in mails) {
          candidates[m.uid] = m;
        }
      } on MailServerException {
        complete = false;
      } on MailConnectionException {
        // Some servers drop the line over a search that isn't plain ASCII.
        if (_isAscii(words)) rethrow;
        complete = false;
      }
      onProgress?.call((i + 1) / searches.length / 2);
    }
    final reading = candidates.values.toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    if (reading.length > maxRead) {
      complete = false;
      reading.removeRange(maxRead, reading.length);
    }
    final found = <BreachMail>[];
    for (final (i, m) in reading.indexed) {
      if (cancelled?.call() ?? false) break;
      try {
        final body = await _mail.readQuietly(accountId, m.folderPath, m.uid);
        final leaked = BreachMailClassifier.read(
          from: m.from.email,
          subject: m.subject,
          body: BreachMailClassifier.textOf(body),
        );
        if (leaked != null) found.add(BreachMail(mail: m, leaked: leaked));
      } on MailServerException {
        complete = false;
      }
      onProgress?.call(0.5 + (i + 1) / reading.length / 2);
    }
    return BreachScanResult(found: found, complete: complete);
  }
}
