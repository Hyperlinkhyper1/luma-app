# Bank statement imports

Finance → Transactions → Import data opens the bank picker and reads the selected
local file. After the user chooses **Import transactions**, a local decision model
looks for pot names in the notes, consistent past assignments, and matching
spending categories. It saves credits and debits with confidence scores of 75%
or higher and sends uncertain assignments or possible payment matches to review.
The local model keeps statement notes on the device. If an administrator sets
an OpenRouter model under **Assistant → Bank import**, a signed-in user can
choose to use that model for an import. Only transaction notes, direction and
pot names are forwarded. The server validates current Zero Data Retention
routes, excludes Safety Retention endpoints, and limits routing to approved
provider tags. Keep input/output logging disabled in the OpenRouter account.
The local model still decides first: only entries it cannot book are sent, and
card payments at one shop that differ only in date, time or reference are sent
once. The app sends them as small batches in parallel (at most six at a time)
and shows a progress bar; the server asks the model to reason as little as the
route accepts and routes to the fastest allowed provider. For each entry the
model picks a pot or the main balance, so an entry no pot is meant for is saved
to the main balance instead of going to review. Rows the model leaves out, and
batches a throttled route refuses, are asked once more by the server. A failed
batch only costs its own entries. Entries below 75% confidence and entries
without a model result stay in review. Without any pots there is nothing to
choose, so a model-assisted import saves everything to the main balance.

| Bank | Supported transaction export |
| --- | --- |
| BUUT | PDF (existing parser) |
| ING | XLSX or CSV (existing parser) |
| ABN AMRO | Tab-separated TXT/TAB, eight columns without a header |
| Rabobank | CSV transaction overview with column headers |
| bunq | CSV account statement, English or Dutch headers, EUR account |
| SNS | CSV transaction overview, headers or the 17-column layout |
| Knab | CSV from Search and download, including the KNAB EXPORT preamble |

CSV handles comma, semicolon and tab delimiters, quoted descriptions, escaped
quotes and multiline fields. Text decoding supports UTF-8 (with or without BOM),
UTF-16 with BOM, and legacy Windows-1252. Dates are checked as calendar dates;
amounts are parsed as integer cents. The new parsers reject malformed rows with
the row number and reject non-EUR bookings, since Finance records use euros.
Zero-value status records do not create transactions. Transfers are presented
as income or expense for review, as in the existing import flow. Re-importing a
file shows possible existing matches for confirmation, rather than automatically
deduplicating transactions. The review suggests entries with the same income/
expense kind and amount within three calendar days, including pending recurring
occurrences. Two lines of one statement are never suggested as each other's
match while it is being saved. Select the same payment and choose **Match & next** to reuse an
existing entry or link a pending recurring occurrence. Existing ledger entries
keep their assignments; pending occurrences use the recurring rule's assignments.
The persisted occurrence link prevents recurring processing from booking the
import again. **Add & next** still creates a separate payment when no match is
selected. Payments outside this date window can be skipped manually when already
recorded.

## Format references

- [ABN AMRO export options](https://www.abnamro.nl/nl/prive/betalen/bij-en-afschrijvingen/downloaden.html)
  and [parser author's anonymized TAB examples](https://github.com/denilsonsa/abn-amro-statement-parser/blob/main/TXT_SAMPLE.TAB).
- [Rabobank format documentation](https://www.rabobank.nl/bedrijven/service/online-bankieren/informatie-over-bestandsformaten).
- [bunq statement export](https://help.bunq.com/en-ie/articles/how-do-i-export-a-bank-statement).
- [SNS transaction CSV field specification](https://www.snsbank.nl/particulier/support/download-tonen-op-pagina/uitleg-van-je-transactieoverzicht-in-mijn-sns.html).
- [Knab export instructions](https://www.knab.nl/contact/veelgestelde-vragen/hoe-maak-ik-een-spaardoel-aan)
  and [Picqer's Knab CSV example](https://github.com/picqer/knab-to-xero/blob/master/example.csv).

Tests use synthetic statements based on these layouts; no customer statements
are included for the five new banks. Live bank-account exports remain a separate
manual check.
