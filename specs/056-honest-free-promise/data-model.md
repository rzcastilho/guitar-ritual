# Data Model: Honest free promise on public pages

No database table, schema, migration, client store or API payload changes. The only "data" this
feature touches is the text catalog (Gettext `default.po`, `pt_BR` and `en`). It is recorded here so
the catalog changes are explicit and testable.

## Entity: Public price statement (catalog entry)

| Field | Type | Rule |
|---|---|---|
| msgid | semantic key, `^[a-z0-9_]+(\.[a-z0-9_]+)+$` | Unchanged for existing entries; one new key |
| msgstr (`pt_BR`) | text | Exact string from [contracts/public-copy.md](./contracts/public-copy.md) |
| msgstr (`en`) | text | Exact string from [contracts/public-copy.md](./contracts/public-copy.md) |
| caller | template | `landing.html.heex` (existing) or `terms.html.heex` (new call) |

### Instances

| msgid | Status | Caller |
|---|---|---|
| `landing.facts.free.label` | changed msgstr | `lib/fretmonk_web/controllers/page_html/landing.html.heex` |
| `landing.faq.free.a` | changed msgstr | `lib/fretmonk_web/controllers/page_html/landing.html.heex` |
| `terms.paid_features` | new msgid (pot + both po) | `lib/fretmonk_web/controllers/page_html/terms.html.heex` |

### Validation rules

- Every msgid in `default.pot` has a non-empty msgstr in both locales (existing
  `catalog_parity_test.exs`).
- No msgstr of the three entries contains "!" (existing landing catalog rule), a currency amount,
  a billing period, a date, or the tier name "Pro".
- Entries that must stay byte-for-byte: `landing.facts.free.value` ("$0" / "R$ 0"),
  `landing.hero.badge`, `landing.start_free`, `landing.faq.free.q`, `terms.provisional_notice`,
  `terms.body`, `legal.provisional_title`, every `privacy.*` and `meta.description.*` entry.

### State transitions

None. The strings are static copy.
