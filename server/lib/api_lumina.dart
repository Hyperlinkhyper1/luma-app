part of 'api.dart';

extension LuminaApi on Api {
  Map<String, dynamic> _luminaJson(StoredUser user) => {
        'balance': lumina.balanceOf(user.id),
        'monthly': monthlyLuminaForPlan(user.planId),
        'nextAtMs': lumina.nextMonth.millisecondsSinceEpoch,
        'owned': lumina.ownedBy(user.id),
        'prices': kLuminaPrices,
      };

  Future<Response> _luminaGet(Request request, StoredUser user) async {
    await lumina.settle(user.id, user.planId);
    return jsonResponse(200, _luminaJson(user));
  }

  Future<Response> _luminaBuy(Request request, StoredUser user) async {
    final body = await Api._readJson(request);
    final item = body['item'];
    final price = body['price'];
    if (item is! String || price is! int) {
      return errorResponse(400, 'bad_request', 'item and price are required.');
    }
    final result = await lumina.buy(user.id, user.planId, item, price);
    final wallet = _luminaJson(user);
    return switch (result) {
      LuminaBuyResult.bought ||
      LuminaBuyResult.alreadyOwned =>
        jsonResponse(200, wallet),
      LuminaBuyResult.unknownItem =>
        errorResponse(404, 'unknown_item', 'That is not for sale.'),
      LuminaBuyResult.priceChanged => errorResponse(
          409, 'price_changed', 'The price has changed.',
          extra: {'wallet': wallet}),
      LuminaBuyResult.tooLittle => errorResponse(
          402, 'not_enough_lumina', 'Not enough Lumina.',
          extra: {'wallet': wallet}),
    };
  }

  Future<Response> _luminaBuyBundle(Request request, StoredUser user) async {
    final body = await Api._readJson(request);
    final bundle = body['bundle'];
    final price = body['price'];
    if (bundle is! String || price is! int) {
      return errorResponse(400, 'bad_request', 'bundle and price are required.');
    }
    final result = await lumina.buyBundle(user.id, user.planId, bundle, price);
    final wallet = _luminaJson(user);
    return switch (result) {
      LuminaBuyResult.bought ||
      LuminaBuyResult.alreadyOwned =>
        jsonResponse(200, wallet),
      LuminaBuyResult.unknownItem =>
        errorResponse(404, 'unknown_item', 'That bundle is not for sale.'),
      LuminaBuyResult.priceChanged => errorResponse(
          409, 'price_changed', 'The price has changed.',
          extra: {'wallet': wallet}),
      LuminaBuyResult.tooLittle => errorResponse(
          402, 'not_enough_lumina', 'Not enough Lumina.',
          extra: {'wallet': wallet}),
    };
  }

  /// The "Give Lumina" card on the Products tab and the same action in the
  /// Users tab's menu. Also how a paid pack is handed over.
  Future<Response> _adminGiveLumina(Request request) async {
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await Api._readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final email = form['email']?.trim().toLowerCase();
    final amount = int.tryParse(form['amount']?.trim() ?? '');
    if (amount == null || amount == 0 || amount.abs() > kLuminaMaxGift) {
      return errorResponse(400, 'bad_amount',
          'amount must be a whole number up to $kLuminaMaxGift. A negative '
              'number takes Lumina back.');
    }
    return store.lock.synchronized(() async {
      final userId = email == null ? null : store.userIdByEmail[email];
      final user = userId == null ? null : store.usersById[userId];
      if (user == null) {
        return errorResponse(404, 'not_found', 'No account with that email.');
      }
      final change = await lumina.give(user.id, user.planId, amount);
      final balance = lumina.balanceOf(user.id);
      await store.logActivity(
          'lumina_given',
          change < 0
              ? '${_groupDigits(-change)} Lumina was taken back from '
                  '${user.email} (now ${_groupDigits(balance)})'
              : '${user.email} was given ${_groupDigits(change)} Lumina '
                  '(now ${_groupDigits(balance)})');
      return _adminFormResponse(request, '/admin',
          fragment: form['from'] == 'users' ? 'users' : 'products',
          json: {'ok': true, 'changed': change, 'balance': balance});
    });
  }

  /// The Users tab's menu entry: asks how much before it posts.
  String _luminaMenuItem(StoredUser user) {
    final email = Api._htmlEscape(user.email);
    return '<form method="post" action="/admin/lumina" class="menu-form" '
        'onsubmit="return lumaAskLumina(this)">'
        '<input type="hidden" name="email" value="$email">'
        '<input type="hidden" name="from" value="users">'
        '<input type="hidden" name="amount" value="">'
        '<button type="submit" role="menuitem" class="menu-item">'
        'Give Lumina (has ${_groupDigits(lumina.balanceOf(user.id))})'
        '</button></form>';
  }

  /// The Products tab's Lumina cards.
  String _luminaProductCards(List<StoredUser> users) {
    final accounts = [
      for (final u in users) '<option value="${Api._htmlEscape(u.email)}"></option>',
    ].join();
    final packs = [
      for (final p in kLuminaPacks)
        '${_groupDigits(p.amount)} for \$${(p.priceCents / 100).toStringAsFixed(p.priceCents % 100 == 0 ? 0 : 2)}',
    ].join(' · ');
    final monthly = [
      for (final e in kPlanMonthlyLumina.entries)
        '${_planLabel(e.key)} ${_groupDigits(e.value)}',
    ].join(' · ');
    final holders = [
      for (final u in users)
        if (lumina.balanceOf(u.id) > 0 || lumina.ownedBy(u.id).isNotEmpty) u,
    ]..sort((a, b) =>
        lumina.balanceOf(b.id).compareTo(lumina.balanceOf(a.id)));
    final rows = [
      for (final u in holders)
        '<tr><td>${Api._htmlEscape(u.email)}</td>'
            '<td>${Api._htmlEscape(_planLabel(u.planId))}</td>'
            '<td>${_groupDigits(lumina.balanceOf(u.id))}</td>'
            '<td>${lumina.ownedBy(u.id).length}</td></tr>',
    ].join();
    return '<div class="card">'
        '<h2>Give Lumina</h2>'
        '<p class="muted">The moon coin that buys cosmetics and emotes. Use '
        'this for a gift or a paid pack ($packs). A negative number takes '
        'Lumina back. Every month plans add: $monthly.</p>'
        '<form class="product-form" method="post" action="/admin/lumina">'
        '<input type="number" name="amount" placeholder="Amount" step="1" '
        'min="-$kLuminaMaxGift" max="$kLuminaMaxGift" aria-label="Amount of '
        'Lumina" required>'
        '<input type="email" name="email" placeholder="user@example.com" '
        'list="lumina-accounts" aria-label="Account" required>'
        '<datalist id="lumina-accounts">$accounts</datalist>'
        '<button type="submit" class="btn btn-primary">Give</button>'
        '</form>'
        '</div>'
        '<div class="card table-card">'
        '<h2>Lumina balances</h2>'
        '<table><thead><tr><th>Email</th><th>Plan</th><th>Lumina</th>'
        '<th>Items bought</th></tr></thead><tbody>'
        '${rows.isEmpty ? '<tr><td colspan="4" class="muted">Nobody has any Lumina yet.</td></tr>' : rows}'
        '</tbody></table>'
        '</div>';
  }
}
