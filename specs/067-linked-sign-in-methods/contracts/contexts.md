# Contract: server modules (067)

Every function takes the owner from a `Scope` or a proof row, never from input (Principle II).
Database errors (`DBConnection.ConnectionError`, `Postgrex.Error`) become `{:error, :failed}` and
write nothing. Logs: `event=sign_in_method`, `outcome`, `user_id` only (FR-038).

## `Fretmonk.Accounts.SignInMethods` (new)

```elixir
@type kind :: :google | :email
@type method_row :: %{kind: kind, email: String.t(), added_at: DateTime.t()}

@spec list(Scope.t()) :: [method_row]
# Rows in fixed order Google, Email; only connected ones. Used by the screen, menu and export.

@spec own_address([SignInMethod.t()]) :: String.t()
# email of the oldest method by (inserted_at, id). Pure.

@spec notice_recipients(before :: [SignInMethod.t()], added :: String.t() | nil) :: [String.t()]
# distinct lower(trim(email)) of `before` minus `added`. Pure (data-model.md § 6).

@spec add_email(Scope.t() | user_id, address :: String.t()) ::
        {:ok, SignInMethod.t()}
        | {:error, :already_connected | :taken | :taken_google | :failed}
# Called only inside EmailSignIn.consume_addition/2's transaction. Locks the user row and the
# address advisory lock; refuses when another account has (email, address) → :taken, or another
# account's Google method has that email → :taken_google; own Google email never blocks (FR-017).
# On success: insert method, refresh users.email, insert notices (FR-029). Never touches name,
# locale, tier, content or sessions (FR-018).

@spec add_google(proof_token :: String.t(), identity :: map()) ::
        {:ok, SignInMethod.t()}
        | {:error, :invalid_proof | :already_connected | :taken | :failed}
# Consumes an add_google proof (single use, unexpired, its session still exists). :invalid_proof
# lets the caller fall back to the usual sign-in (FR-009). :taken when (google, sub) belongs to any
# account — nothing changes in either account (FR-008). On success: insert method with Google
# email, store photo_url (FR-010), keep name, refresh users.email, insert notices.

@spec connect_email(proof_token :: String.t(), User.t()) ::
        {:ok, SignInMethod.t()}
        | {:error, :expired | :other_account | :has_email | :taken | :failed}
# Consumes a connect_email proof; adds the email method only under the four conditions of
# data-model.md § 10 (FR-026); otherwise the reason (FR-027). Notices per FR-029 (none in the
# normal case).

@spec remove(Scope.t(), kind) ::
        {:ok, %{socket_ids: [String.t()]}}
        | {:error, :last_method | :not_connected | :failed}
# One transaction under FOR UPDATE on the user row (R-09): refuse with fewer than two methods;
# delete the method, the other sessions, the removed address's links, the account's proofs, the
# photo when Google; refresh users.email; insert notices including the removed address. The
# caller broadcasts "disconnect" on socket_ids after commit.

@spec create_proof(:add_google, Scope.t()) :: {:ok, token :: String.t()} | {:error, :failed}
@spec create_proof(:connect_email, holder_id :: Ecto.UUID.t(), address :: String.t()) ::
        {:ok, token :: String.t()} | {:error, :failed}
# 32 random bytes, URL-safe Base64; only the SHA-256 is stored; expires in 15 minutes.

@spec discard_proof(token :: String.t() | nil) :: :ok
# Used when the popup is cancelled or the session key is dropped.

@spec prune(DateTime.t()) :: {proofs :: non_neg_integer(), notices :: non_neg_integer()}
# Called by PruneSignInRecords.
```

## `Fretmonk.Accounts` (changed)

- `sign_in_with_identity/2`: resolves through `user_sign_in_methods` (R-03); same return values.
  Refreshes the Google method's `email`, `photo_url`, and `name` only for Google-created accounts.
- `display_name_pending?/1`: unchanged rule (`provider == :email` and blank name); `provider` now
  means "created with".
- `delete_own_account/1` and `delete_account/1`: call `EmailSignIn.erase_for_address/1` for every
  email method of the account; methods, proofs, notices and add links cascade (FR-035).

## `Fretmonk.Accounts.EmailSignIn` (changed)

```elixir
@spec request_link(term(), request_opts()) :: ... # unchanged returns
# new opts: purpose: :sign_in | :add_method (default :sign_in), user_id: binary() (required for
# :add_method). device_hash required only for :sign_in. Limits shared across purposes (FR-014).

@spec peek(term()) ::
        {:ok, %{purpose: :sign_in | :add_method, user_id: binary() | nil,
                return_to: String.t() | nil, device_hash: binary() | nil}} | :error

@spec consume(term(), String.t() | nil) :: ... | {:google_account, return_to, holder_id}
# sign_in links only (an add_method token answers :expired here); resolution via methods (R-04).

@spec consume_addition(term(), Scope.t()) ::
        {:ok, SignInMethod.t()}
        | {:error, :already_connected | :taken | :taken_google | :failed}
        | :expired | :wrong_account
# Deletes the row only when it matches token, unexpired, purpose add_method and user_id =
# scope.user.id; then add_email/2 in the same transaction. :wrong_account consumes nothing.
```

## `Fretmonk.Accounts.SignInEmail` (changed)

`build/2` chooses the sign-in or the add-address message by `link.purpose` (contracts/email.md § 1).

## `Fretmonk.Accounts.MethodNoticeEmail` (new)

`build(SignInMethodNotice.t()) :: Swoosh.Email.t()` (contracts/email.md § 2).

## Workers

- `DeliverMethodNotice` (new): contracts/email.md § 3.
- `PruneSignInRecords` (changed): also calls `SignInMethods.prune/1`.

## `FretmonkWeb.Format` (changed)

- `utc_datetime(DateTime.t(), locale) :: String.t()` — notice time, always suffixed "UTC".
- `day(Date.t() | DateTime.t(), locale) :: String.t()` — "date added" on the screen, unless an
  existing date formatter is found during tasks (one formatter per format, Principle VIII rule 3).

## `FretmonkWeb.AuthController` (changed)

`request/2` reads `intent`; `callback/2` branches on the attempt's `intent` (contracts/http-routes.md
§ 2). An attempt carrying a proof is aged against `proof_ttl` instead of `attempt_ttl` (R-07). The provider adapter stays `Application.compile_env` (the simulator cannot be selected in
production).

## Configuration

No new environment variable or secret. `config :fretmonk, Fretmonk.Accounts.SignInMethods,
proof_ttl: {15, :minute}, notice_ttl: {15, :minute}` (tests may shorten them).
