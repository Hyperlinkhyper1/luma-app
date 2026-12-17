part of 'api.dart';

/// Room left for the reply when a limited model's allowance is nearly
/// gone. Below this a turn is refused rather than cut off mid-sentence.
const _kPromoMinReplyTokens = 256;

const _kPromoMaxTokensPerUser = 100000000;
const _kPromoMaxDuration = Duration(days: 365);

/// What the operator typed into the Messages tab's "limited model" section,
/// checked but not yet stored.
class _PromoDraft {
  const _PromoDraft({
    required this.name,
    required this.route,
    required this.tokensPerUser,
    required this.duration,
    required this.planIds,
  });

  final String name;
  final AiModeRoute route;
  final int tokensPerUser;
  final Duration duration;
  final Set<String> planIds;

  /// The line added under the announcement, so the inbox says what was
  /// given. Relative wording keeps it right in every time zone.
  String get announcementLine {
    final hours = duration.inHours;
    final span = hours % 24 == 0
        ? '${hours ~/ 24} day${hours == 24 ? '' : 's'}'
        : '$hours hour${hours == 1 ? '' : 's'}';
    return '✨ $name: ${_groupDigits(tokensPerUser)} tokens to use over the '
        'next $span. Pick it from the model menu in the Assistant.';
  }
}

String _groupDigits(int n) => n
    .toString()
    .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

String _planLabel(String id) => switch (id) {
      'core' => 'Core',
      'orbit' => 'Orbit',
      'nova' => 'Nova',
      _ => id,
    };

extension PromoModelsApi on Api {
  /// One Assistant turn on a limited model. The app only names the model;
  /// whether this account may use it, how much it may spend and what the
  /// turn cost are all decided here. The cost is the provider's own usage
  /// report, and a turn whose report never arrives (the app hung up first)
  /// is charged its whole reservation, so stopping early never saves
  /// tokens.
  Future<Response> _promoChat(
      StoredUser user, Map<String, dynamic> body, String promoId) async {
    final promo = promoModels.byId[promoId];
    final now = DateTime.now().millisecondsSinceEpoch;
    if (promo == null || !promo.isFor(user) || !promo.isLive(now)) {
      return errorResponse(410, 'promo_ended',
          '${promo?.name ?? 'This model'} is no longer available. Pick another model.');
    }
    final remaining = promo.remainingFor(user.id);
    if (remaining <= 0) {
      return errorResponse(429, 'promo_used_up',
          "You've used all your ${promo.name} tokens. Pick another model to keep chatting.");
    }
    if (!config.configuredAiUpstreams.contains(promo.route.upstream)) {
      return errorResponse(503, 'model_disabled',
          '${promo.name} is paused right now. Try another model.');
    }
    if (assistantRequestHasImages(body) &&
        !_assistantRouteSupportsImages(promo.route)) {
      return errorResponse(400, 'unsupported_attachment',
          'This model does not support image uploads. Choose another model or a text file.');
    }

    final effort = planAssistantEffort(body, 'smarter');
    final prompt = estimatePromptTokens(body);
    final replyRoom = remaining - prompt;
    if (replyRoom < _kPromoMinReplyTokens) {
      return errorResponse(429, 'promo_used_up',
          "There aren't enough ${promo.name} tokens left for this message "
              '(${_groupDigits(remaining)} left). Start a new chat or pick another model.');
    }
    final maxTokens = math.min(effort.maxTokens, replyRoom);
    final reserved = prompt + maxTokens;
    if (!promoModels.reserve(promo.id, user.id, reserved)) {
      return errorResponse(409, 'promo_busy',
          '${promo.name} is still answering your last message.');
    }

    body
      ..remove('reasoning_effort')
      ..['max_tokens'] = maxTokens;
    if (effort.reasoningEffort != null) {
      body['reasoning_effort'] = effort.reasoningEffort;
    }
    final route = effort.overridesRoute
        ? AiModeRoute(promo.route.upstream, promo.route.model,
            reasoningEffort: effort.reasoningEffort)
        : promo.route;
    final upstreamBody =
        Api._aiUpstreamBody(body, route, maxTokensCap: maxTokens);

    final _AiChatReply reply;
    try {
      reply = await _openAiChatReply(route, upstreamBody,
          stream: body['stream'] == true,
          categories: openRouterCategoriesForFeature(body['luma_feature']),
          timeout: effort.level.index >= AssistantEffort.extra.index
              ? const Duration(seconds: 170)
              : const Duration(seconds: 60));
    } catch (_) {
      promoModels.release(promo.id, user.id);
      return errorResponse(
          502, 'upstream_error', 'Could not reach the AI service.');
    }
    if (reply.status != 200) {
      promoModels.release(promo.id, user.id);
      return reply.toResponse();
    }
    return reply.toResponse(onComplete: (responseBody) async {
      var tokens = 0;
      try {
        final decoded = jsonDecode(responseBody) as Map<String, dynamic>;
        tokens = (decoded['usage']?['total_tokens'] as num?)?.toInt() ?? 0;
      } catch (_) {}
      await promoModels.settle(
          promo.id, user.id, tokens > 0 ? tokens : reserved);
      await _logAiCall(user, 'Assistant · ${promo.name}', route, responseBody);
    });
  }

  /// The limited models this account can pick right now, for `/ai/status`.
  /// Empty when none is running, so the app shows nothing extra.
  List<Map<String, dynamic>> _promoStatusJson(StoredUser user) => [
        for (final p in promoModels.liveFor(user))
          {
            'id': p.id,
            'mode': p.mode,
            'name': p.name,
            'endsAtMs': p.effectiveEndMs,
            'tokensPerUser': p.tokensPerUser,
            'tokensUsed': p.usedBy(user.id),
            'tokensRemaining': p.remainingFor(user.id),
            'imageInput': _assistantRouteSupportsImages(p.route),
          },
      ];

  /// Reads the Messages form's limited-model fields. Null draft and null
  /// error: the section was left off.
  ({_PromoDraft? draft, String? error}) _promoDraftFromForm(
      Map<String, List<String>> fields) {
    String field(String name) => (fields[name]?.first ?? '').trim();
    if (field('promo') != 'on') return (draft: null, error: null);

    final name = field('promoName').isEmpty
        ? kDefaultPromoName
        : field('promoName');
    if (name.length > 60) {
      return (draft: null, error: 'Keep the model name under 60 characters.');
    }
    final upstream = AiUpstream.parse(field('promoUpstream'));
    if (upstream == null) {
      return (draft: null, error: 'Choose a provider for the limited model.');
    }
    if (!config.configuredAiUpstreams.contains(upstream)) {
      return (
        draft: null,
        error: 'No API key is configured for ${upstream.label}.'
      );
    }
    final model = field('promoModel');
    if (!isValidAiModelId(model)) {
      return (draft: null, error: 'Enter a valid model ID for the limited model.');
    }
    final effort = field('promoEffort');
    if (!kAiReasoningEfforts.contains(effort)) {
      return (draft: null, error: 'Choose a valid reasoning effort.');
    }
    final tokens = int.tryParse(field('promoTokens').replaceAll(',', ''));
    if (tokens == null || tokens < 1000 || tokens > _kPromoMaxTokensPerUser) {
      return (
        draft: null,
        error: 'Tokens per user must be between 1,000 and '
            '${_groupDigits(_kPromoMaxTokensPerUser)}.'
      );
    }
    final amount = int.tryParse(field('promoDuration'));
    final unit = field('promoUnit') == 'hours'
        ? const Duration(hours: 1)
        : const Duration(days: 1);
    final duration = amount == null ? Duration.zero : unit * amount;
    if (amount == null || amount < 1 || duration > _kPromoMaxDuration) {
      return (
        draft: null,
        error: 'The limited model can run from 1 hour up to 365 days.'
      );
    }
    final plans = <String>{
      for (final p in fields['promoPlan'] ?? const <String>[])
        if (kPlanQuotaBytes.containsKey(p)) p,
    };
    if (plans.isEmpty) {
      return (draft: null, error: 'Pick at least one plan for the limited model.');
    }
    return (
      draft: _PromoDraft(
        name: name,
        route: AiModeRoute(upstream, model,
            reasoningEffort: effort.isEmpty ? null : effort),
        tokensPerUser: tokens,
        duration: duration,
        // Every plan ticked is stored as "no restriction".
        planIds: plans.length == kPlanQuotaBytes.length ? {} : plans,
      ),
      error: null,
    );
  }

  Future<PromoModel> _createPromo(_PromoDraft draft,
      {required String audience,
      required List<String> recipients,
      required String messageId,
      required int nowMs}) async {
    final promo = PromoModel(
      id: base64Url.encode(randomBytes(9)),
      name: draft.name,
      route: draft.route,
      tokensPerUser: draft.tokensPerUser,
      startsAtMs: nowMs,
      endsAtMs: nowMs + draft.duration.inMilliseconds,
      audience: audience == AdminMessage.audienceAll
          ? PromoModel.audienceAll
          : PromoModel.audienceSelected,
      createdAtMs: nowMs,
      recipientUserIds: recipients,
      planIds: draft.planIds,
      messageId: messageId,
    );
    await promoModels.add(promo);
    return promo;
  }

  Future<Response> _adminPromoEnd(Request request) async {
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await Api._readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final id = form['id']?.trim() ?? '';
    final delete = form['action'] == 'delete';
    final promo = promoModels.byId[id];
    final ok =
        delete ? await promoModels.remove(id) : await promoModels.end(id);
    if (!ok || promo == null) {
      return errorResponse(404, 'not_found', 'No such limited model.');
    }
    await store.logActivity(delete ? 'promo_deleted' : 'promo_ended',
        '${promo.name} was ${delete ? 'deleted' : 'ended early'}');
    return _adminFormResponse(request, '/admin',
        json: {'ok': true}, fragment: 'messages');
  }

  Response _adminPromoList(Request request) => jsonResponse(200, {
        'promoModels': [
          for (final p in promoModels.all)
            {
              ...p.toJson(),
              'usedBy': p.usedTokensByUserId.length,
              'totalUsed': p.totalUsed,
            },
        ],
      });

  /// The compose form's "limited model" section.
  String _promoComposeHtml() {
    final upstreams = config.configuredAiUpstreams.toList();
    final upstreamOptions = upstreams.isEmpty
        ? '<option value="">No AI provider key configured</option>'
        : upstreams
            .map((u) => '<option value="${u.name}">${_htmlEscapeText(u.label)}</option>')
            .join();
    final effortOptions = kAiReasoningEfforts
        .map((e) => '<option value="$e">${e.isEmpty ? 'App default' : e}</option>')
        .join();
    final planBoxes = kPlanQuotaBytes.keys
        .map((p) => '<label class="msg-option"><input type="checkbox" '
            'name="promoPlan" value="$p" checked><span>${_planLabel(p)}</span></label>')
        .join();
    return '<fieldset class="msg-audience"><legend>Limited model</legend>'
        '<div class="msg-options"><label class="msg-option">'
        '<input type="checkbox" name="promo" value="on" id="promoToggle">'
        '<span>Give the recipients a limited model with this message</span>'
        '</label></div></fieldset>'
        '<div id="promoFields" class="msg-picker promo-fields" style="display:none">'
        '<p class="msg-help" style="margin:0 0 14px">Shows up in the Assistant\'s '
        'model menu only while it runs, for the recipients on the plans you tick. '
        'Its tokens are counted by the server from what the provider reports and '
        'don\'t touch anyone\'s usage limit.</p>'
        '<div class="promo-grid">'
        '<div class="msg-field"><div class="msg-field-head"><label for="promoName">Name</label></div>'
        '<input class="msg-input" id="promoName" name="promoName" maxlength="60" '
        'value="$kDefaultPromoName"></div>'
        '<div class="msg-field"><div class="msg-field-head"><label for="promoUpstream">Provider</label></div>'
        '<select class="msg-input" id="promoUpstream" name="promoUpstream">$upstreamOptions</select></div>'
        '<div class="msg-field"><div class="msg-field-head"><label for="promoModel">Model ID</label></div>'
        '<input class="msg-input" id="promoModel" name="promoModel" '
        'placeholder="e.g. anthropic/claude-opus-5-5" autocomplete="off"></div>'
        '<div class="msg-field"><div class="msg-field-head"><label for="promoEffort">Reasoning effort</label></div>'
        '<select class="msg-input" id="promoEffort" name="promoEffort">$effortOptions</select></div>'
        '<div class="msg-field"><div class="msg-field-head"><label for="promoTokens">Tokens per user</label>'
        '<span class="msg-limit">Input + output</span></div>'
        '<input class="msg-input" id="promoTokens" name="promoTokens" type="number" '
        'min="1000" step="1000" value="200000"></div>'
        '<div class="msg-field"><div class="msg-field-head"><label for="promoDuration">Available for</label>'
        '<span class="msg-limit">Starts when sent</span></div>'
        '<div class="promo-duration"><input class="msg-input" id="promoDuration" '
        'name="promoDuration" type="number" min="1" value="7">'
        '<select class="msg-input" name="promoUnit" aria-label="Unit">'
        '<option value="days">days</option><option value="hours">hours</option></select></div></div>'
        '</div>'
        '<fieldset class="msg-audience" style="margin-top:16px"><legend>Plans</legend>'
        '<div class="msg-options">$planBoxes</div></fieldset>'
        '</div>';
  }

  /// The Messages tab's table of limited models, newest first.
  String _promoTableHtml(String Function(int) fmtDate) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final rows = promoModels.all.map((p) {
      final live = p.isLive(now);
      final status = live
          ? '<span class="badge ok">live</span>'
          : p.endedAtMs != null && p.endedAtMs! < p.endsAtMs
              ? '<span class="badge err">ended early</span>'
              : '<span class="badge">expired</span>';
      final who = [
        p.audience == PromoModel.audienceAll
            ? 'All users'
            : '${p.recipientUserIds.length} selected',
        p.planIds.isEmpty
            ? 'every plan'
            : (p.planIds.map(_planLabel).toList()..sort()).join(', '),
      ].join(' · ');
      final id = _htmlEscapeText(p.id);
      final endButton = live
          ? '<form method="post" action="/admin/promo-models/end" style="margin:0;display:inline">'
              '<input type="hidden" name="id" value="$id">'
              '<button type="submit" class="btn btn-ghost btn-sm" '
              'onclick="return confirm(\'End this model now? It disappears from every model menu.\')">'
              'End now</button></form>'
          : '<form method="post" action="/admin/promo-models/end" style="margin:0;display:inline">'
              '<input type="hidden" name="id" value="$id">'
              '<input type="hidden" name="action" value="delete">'
              '<button type="submit" class="btn btn-ghost btn-sm" '
              'onclick="return confirm(\'Delete this model and its usage record?\')">'
              'Delete</button></form>';
      return '<tr>'
          '<td>${_htmlEscapeText(p.name)}<div class="muted">'
          '${_htmlEscapeText(p.route.upstream.label)} · ${_htmlEscapeText(p.route.model)}</div></td>'
          '<td>$status<div class="muted">${fmtDate(p.startsAtMs)} → ${fmtDate(p.effectiveEndMs)}</div></td>'
          '<td>${_htmlEscapeText(who)}</td>'
          '<td>${_groupDigits(p.tokensPerUser)}</td>'
          '<td>${p.usedTokensByUserId.length} user${p.usedTokensByUserId.length == 1 ? '' : 's'}'
          '<div class="muted">${_groupDigits(p.totalUsed)} tokens</div></td>'
          '<td>$endButton</td>'
          '</tr>';
    }).join();
    return '<div class="card table-card"><h2>Limited models</h2>'
        '<table><thead><tr><th>Model</th><th>Window</th><th>For</th>'
        '<th>Tokens / user</th><th>Used</th><th></th></tr></thead>'
        '<tbody>${rows.isEmpty ? '<tr><td colspan="6" class="muted">None yet. Tick "Give the recipients a limited model" above to hand one out.</td></tr>' : rows}</tbody></table>'
        '</div>';
  }

  static String _htmlEscapeText(String s) => Api._htmlEscape(s);
}
