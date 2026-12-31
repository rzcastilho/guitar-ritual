# Contract: server modules (066)

Public functions the web layer and workers call. All live under `lib/fretmonk/accounts/` (new
`Fretmonk.Accounts.EmailSignIn`, `EmailAddress`, `SignInEmail`, workers) plus additions to
`Fretmonk.Accounts`.

## `Fretmonk.Accounts.EmailAddress`

```elixir
@spec normalize(term()) :: {:ok, String.t()} | :error   # trim, downcase, format, ≤ 254 bytes (R-09)
```

## `Fretmonk.Accounts.EmailSignIn`

```elixir
@type request_opts :: [return_to: String.t() | nil, locale: String.t(), place: String.t(), device_hash: binary()]

@spec request_link(address :: String.t(), request_opts()) ::
        {:ok, :queued}
        | {:error, :invalid_address}
        | {:error, {:throttled, wait_seconds :: pos_integer()}}

@spec peek(token :: String.t()) :: {:ok, %{return_to: String.t() | nil, device_hash: binary()}} | :error
# read-only; used for the same-device check, the signed-in redirect and the confirm page

@spec consume(token :: String.t(), locale :: String.t()) ::
        {:signed_in, User.t(), return_to :: String.t() | nil}      # existing email account (FR-020)
        | {:created, User.t(), return_to :: String.t() | nil}      # new account, name pending (FR-019)
        | {:google_account, return_to :: String.t() | nil}         # FR-021; link used up
        | :expired                                                 # FR-017
        | {:error, :account_error}

@spec erase_for_address(address :: String.t()) :: :ok   # link row + address request rows (FR-029)
@spec prune(now :: DateTime.t()) :: {links :: non_neg_integer(), requests :: non_neg_integer()}
@spec wait_text_parts(pos_integer()) :: {:minutes | :seconds, pos_integer()}  # rounding rule (FR-026)
```

Guarantees: `request_link/2` writes nothing unless it returns `{:ok, :queued}`; `consume/2` deletes
the link row in the same transaction that resolves the account, and two concurrent calls with the
same token return one non-`:expired` result.

## `Fretmonk.Accounts` (additions)

```elixir
@spec display_name_pending?(User.t()) :: boolean()
@spec change_display_name(User.t(), map()) :: Ecto.Changeset.t()
@spec save_display_name(Scope.t(), map()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t()}
# delete_account/1 additionally calls EmailSignIn.erase_for_address(user.email)
```

`sign_in_with_identity/2` (Google) is not changed (FR-037).

## Workers

| Module | Contract |
|---|---|
| `Fretmonk.Accounts.Workers.DeliverSignInLink` | `perform(%{"link_id" => id})` — see [email.md](./email.md) "Delivery rules". |
| `Fretmonk.Accounts.Workers.PruneSignInRecords` | Cron every 15 min; calls `EmailSignIn.prune/1`. |

## Configuration

```elixir
config :fretmonk, Fretmonk.Accounts.EmailSignIn,
  link_ttl: {15, :minute},
  resend_after: {60, :second},
  per_address_per_hour: 5,
  per_place_per_hour: 20,
  message_stream: "outbound",   # runtime: SIGN_IN_MESSAGE_STREAM
  from_email: nil               # runtime: SIGN_IN_FROM_EMAIL || REMINDER_FROM_EMAIL || "no-reply@<host>"
```

Documented in `docs/operations/production-config.md` (new rows: `SIGN_IN_FROM_EMAIL`,
`SIGN_IN_MESSAGE_STREAM`; `POSTMARK_SERVER_TOKEN` row extended to say it also sends sign-in links).
