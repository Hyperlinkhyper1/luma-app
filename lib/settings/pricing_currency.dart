enum PricingCurrency {
  eur('EUR', 'nl'),
  usd('USD', 'us'),
  gbp('GBP', 'gb'),
  cad('CAD', 'ca'),
  aud('AUD', 'au'),
  chf('CHF', 'ch'),
  pln('PLN', 'pl');

  const PricingCurrency(this.code, this.steamCountry);

  final String code;
  final String steamCountry;

  static PricingCurrency? fromCode(Object? code) {
    for (final currency in values) {
      if (currency.code == code) return currency;
    }
    return null;
  }
}
