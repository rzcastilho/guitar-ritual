defmodule Fretmonk.Accounts.EmailSignInTest do
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures

  alias Fretmonk.Accounts.{
    EmailSignIn,
    EmailSignInLink,
    EmailSignInRequest,
    Scope,
    SignInMethod,
    User
  }

  alias Fretmonk.Accounts.Workers.DeliverSignInLink

  @device :crypto.hash(:sha256, "device-nonce")

  defp request(address, opts \\ []) do
    EmailSignIn.request_link(
      address,
      Keyword.merge(
        [return_to: nil, locale: "en-US", place: "127.0.0.1", device_hash: @device],
        opts
      )
    )
  end

  # Gives the row a token as the delivery job does, and returns the raw token.
  defp deliver_token(address) do
    token = EmailSignIn.new_token()

    Repo.update_all(
      from(l in EmailSignInLink, where: l.email == ^address),
      set: [token_hash: EmailSignIn.hash_token(token)]
    )

    token
  end

  describe "request_link/2" do
    test "queues one job with only the link id and saves one row" do
      assert {:ok, :queued} = request("  Ana@Example.com ", return_to: "/plan/week")

      link = Repo.get_by!(EmailSignInLink, email: "ana@example.com")
      assert is_nil(link.token_hash)
      assert link.device_hash == @device
      assert link.return_to == "/plan/week"
      assert link.locale == "en-US"
      assert DateTime.diff(link.expires_at, link.inserted_at) == 15 * 60

      assert_enqueued(worker: DeliverSignInLink, args: %{"link_id" => link.id})
      [job] = all_enqueued(worker: DeliverSignInLink)
      assert job.args == %{"link_id" => link.id}
    end

    test "a newer request replaces the row and the older token stops matching" do
      {:ok, :queued} = request("ana@example.com")
      old_token = deliver_token("ana@example.com")
      assert {:ok, _} = EmailSignIn.peek(old_token)
      age_sign_in_requests(61)

      {:ok, :queued} = request("ana@example.com", device_hash: :crypto.hash(:sha256, "other"))

      assert Repo.aggregate(EmailSignInLink, :count) == 1
      assert :error = EmailSignIn.peek(old_token)
      assert :expired = EmailSignIn.consume(old_token, "en-US")
    end

    test "an unsafe return_to is not saved" do
      {:ok, :queued} = request("ana@example.com", return_to: "https://evil.example/x")
      assert Repo.get_by!(EmailSignInLink, email: "ana@example.com").return_to == nil
    end

    test "an invalid address writes nothing" do
      assert {:error, :invalid_address} = request("not-an-address")
      assert Repo.aggregate(EmailSignInLink, :count) == 0
      refute_enqueued(worker: DeliverSignInLink)
    end
  end

  describe "peek/1" do
    test "reads a live link without using it" do
      {:ok, :queued} = request("ana@example.com", return_to: "/plan")
      token = deliver_token("ana@example.com")

      assert {:ok, %{return_to: "/plan", device_hash: @device}} = EmailSignIn.peek(token)
      assert {:ok, _} = EmailSignIn.peek(token)
    end

    test "an unknown, malformed or expired token is :error" do
      assert :error = EmailSignIn.peek("nope")
      assert :error = EmailSignIn.peek(nil)

      {:ok, :queued} = request("ana@example.com")
      token = deliver_token("ana@example.com")
      past = DateTime.add(Fretmonk.Clock.utc_now(), -1, :second)
      Repo.update_all(EmailSignInLink, set: [expires_at: past])
      assert :error = EmailSignIn.peek(token)
    end
  end

  describe "consume/2" do
    test "signs in an existing email account and uses the link up" do
      user = email_user_fixture("ana@example.com")
      {:ok, :queued} = request("ana@example.com", return_to: "/plan/week")
      token = deliver_token("ana@example.com")

      assert {:signed_in, signed_in, "/plan/week"} = EmailSignIn.consume(token, "en-US")
      assert signed_in.id == user.id
      assert Repo.aggregate(EmailSignInLink, :count) == 0

      assert :expired = EmailSignIn.consume(token, "en-US")
    end

    test "updates last_access_at" do
      user = email_user_fixture("ana@example.com")
      old = ~U[2020-01-01 00:00:00Z]

      Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^user.id),
        set: [last_access_at: old]
      )

      {:ok, :queued} = request("ana@example.com")
      token = deliver_token("ana@example.com")

      assert {:signed_in, user, nil} = EmailSignIn.consume(token, "en-US")
      assert DateTime.compare(user.last_access_at, old) == :gt
    end

    test "an address held only by a Google account creates nothing and uses the link up" do
      google = user_fixture(%{email: "  A@Example.com "})
      before = Repo.aggregate(User, :count)

      {:ok, :queued} = request("a@example.com", return_to: "/plan/week")
      token = deliver_token("a@example.com")

      assert {:google_account, "/plan/week", holder_id} = EmailSignIn.consume(token, "en-US")
      assert holder_id == google.id
      assert Repo.aggregate(EmailSignInLink, :count) == 0
      assert Repo.aggregate(User, :count) == before
      assert Repo.get!(User, google.id).provider == :google
      refute user_by_method(:email, "a@example.com")

      assert :expired = EmailSignIn.consume(token, "en-US")
    end

    test "an email account wins over a Google account with the same address" do
      user_fixture(%{email: "a@example.com"})
      email_user = email_user_fixture("a@example.com")

      {:ok, :queued} = request("a@example.com")
      token = deliver_token("a@example.com")

      assert {:signed_in, signed_in, nil} = EmailSignIn.consume(token, "en-US")
      assert signed_in.id == email_user.id
    end

    test "no plus or dot folding: a different spelling of the address is a new account" do
      user_fixture(%{email: "a@example.com"})

      for address <- ["a+x@example.com", "a.b@example.com"] do
        {:ok, :queued} = request(address)
        token = deliver_token(address)

        assert {:created, %User{provider: :email} = user, nil} =
                 EmailSignIn.consume(token, "en-US")

        assert method_of(user, :email).identifier == address
      end
    end

    test "an email method of any account wins, whatever its created-with provider" do
      holder = user_with_methods(:both, created_with: :google, email: "a@example.com")

      {:ok, :queued} = request("a@example.com")
      token = deliver_token("a@example.com")

      assert {:signed_in, signed_in, nil} = EmailSignIn.consume(token, "en-US")
      assert signed_in.id == holder.id
    end

    test "an address that is only a Google email answers with the holder's id" do
      holder = user_with_methods(:google, google_email: "g@example.com")

      {:ok, :queued} = request("g@example.com")
      token = deliver_token("g@example.com")

      assert {:google_account, nil, holder_id} = EmailSignIn.consume(token, "en-US")
      assert holder_id == holder.id
      refute user_by_method(:email, "g@example.com")
    end

    test "an account that dropped its Google method no longer holds the address" do
      holder = user_with_methods(:both, google_email: "g@example.com")
      Repo.delete!(method_of(holder, :google))

      {:ok, :queued} = request("g@example.com")
      token = deliver_token("g@example.com")

      assert {:created, user, nil} = EmailSignIn.consume(token, "en-US")
      refute user.id == holder.id
      assert method_of(user, :email).identifier == "g@example.com"
    end

    test "a link of the add purpose is not used here" do
      user = user_with_methods(:google)
      token = EmailSignIn.new_token()
      now = Fretmonk.Clock.utc_now()

      Repo.insert!(%EmailSignInLink{
        email: "added@example.com",
        token_hash: EmailSignIn.hash_token(token),
        purpose: :add_method,
        user_id: user.id,
        locale: "en-US",
        inserted_at: now,
        expires_at: DateTime.add(now, 900)
      })

      assert :expired = EmailSignIn.consume(token, "en-US")
      assert Repo.get_by(EmailSignInLink, email: "added@example.com")
      refute user_by_method(:email, "added@example.com")
    end

    test "concurrent first uses of one address give one account and one email method" do
      {:ok, :queued} = request("race@example.com")
      token = deliver_token("race@example.com")

      results =
        1..4
        |> Task.async_stream(fn _ -> EmailSignIn.consume(token, "en-US") end, timeout: :infinity)
        |> Enum.map(fn {:ok, result} -> result end)

      assert Enum.count(results, &match?({:created, _, _}, &1)) == 1
      assert Repo.aggregate(from(u in User, where: u.email == "race@example.com"), :count) == 1

      assert Repo.aggregate(
               from(m in Fretmonk.Accounts.SignInMethod,
                 where: m.identifier == "race@example.com"
               ),
               :count
             ) == 1
    end

    test "an unknown token is :expired" do
      assert :expired = EmailSignIn.consume("unknown", "en-US")
      assert :expired = EmailSignIn.consume(nil, "en-US")
    end

    test "an expired link is :expired" do
      email_user_fixture("ana@example.com")
      {:ok, :queued} = request("ana@example.com")
      token = deliver_token("ana@example.com")
      past = DateTime.add(Fretmonk.Clock.utc_now(), -1, :second)
      Repo.update_all(EmailSignInLink, set: [expires_at: past])

      assert :expired = EmailSignIn.consume(token, "en-US")
    end

    test "two uses at once give one sign-in" do
      email_user_fixture("ana@example.com")
      {:ok, :queued} = request("ana@example.com")
      token = deliver_token("ana@example.com")

      results =
        1..4
        |> Task.async_stream(fn _ -> EmailSignIn.consume(token, "en-US") end, timeout: :infinity)
        |> Enum.map(fn {:ok, result} -> result end)

      assert Enum.count(results, &match?({:signed_in, _, _}, &1)) == 1
      assert Enum.count(results, &(&1 == :expired)) == 3
    end

    test "an address with no account creates one with the name pending and counts it once" do
      {:ok, :queued} = request("New@Example.com", return_to: "/plan/week", locale: "pt-BR")
      token = deliver_token("new@example.com")

      assert {:created, user, "/plan/week"} = EmailSignIn.consume(token, "en-US")
      assert user.provider == :email
      assert method_of(user, :email).identifier == "new@example.com"
      assert method_of(user, :email).email == "new@example.com"
      assert user.email == "new@example.com"
      assert user.locale == "en-US"
      assert is_nil(user.name)

      assert [job] = all_enqueued(worker: Fretmonk.Metrics.Workers.RecordEvent)
      assert job.args["account_id"] == user.id
      assert job.args["type"] == "account_created"

      assert :expired = EmailSignIn.consume(token, "en-US")
      assert Repo.aggregate(from(u in User, where: u.email == "new@example.com"), :count) == 1
    end

    test "an unsupported detected language falls back to the one asked from" do
      {:ok, :queued} = request("new@example.com", locale: "pt-BR")
      token = deliver_token("new@example.com")

      assert {:created, user, nil} = EmailSignIn.consume(token, nil)
      assert user.locale == "pt-BR"
    end

    test "an existing account keeps its language and is not counted" do
      user = email_user_fixture("ana@example.com", locale: "pt-BR")
      {:ok, :queued} = request("ana@example.com")
      token = deliver_token("ana@example.com")

      assert {:signed_in, signed_in, nil} = EmailSignIn.consume(token, "en-US")
      assert signed_in.id == user.id
      assert signed_in.locale == "pt-BR"
      assert all_enqueued(worker: Fretmonk.Metrics.Workers.RecordEvent) == []
    end

    test "a first sign-in that loses the race for the account signs the winner in" do
      {:ok, :queued} = request("race@example.com")
      token = deliver_token("race@example.com")

      # The other path inserts the account between the lookup and the insert: simulate it by
      # creating the row while the link is live, then using the link.
      winner = email_user_fixture("race@example.com", name: nil)

      assert {:signed_in, user, nil} = EmailSignIn.consume(token, "en-US")
      assert user.id == winner.id
      assert Repo.aggregate(from(u in User, where: u.email == "race@example.com"), :count) == 1
    end

    test "concurrent first uses of one token create exactly one account" do
      {:ok, :queued} = request("new@example.com")
      token = deliver_token("new@example.com")

      results =
        1..4
        |> Task.async_stream(fn _ -> EmailSignIn.consume(token, "en-US") end, timeout: :infinity)
        |> Enum.map(fn {:ok, result} -> result end)

      assert Enum.count(results, &match?({:created, _, _}, &1)) == 1
      assert Enum.count(results, &(&1 == :expired)) == 3
      assert Repo.aggregate(from(u in User, where: u.email == "new@example.com"), :count) == 1
    end
  end

  # Limits (US7, research R-07). Fields: `email_sign_in_requests.kind`,
  # `email_sign_in_requests.key_hash`, `email_sign_in_requests.inserted_at`.
  describe "limits" do
    defp requests, do: Repo.all(from r in EmailSignInRequest, order_by: r.id)

    defp ask_many(address, count, place \\ "127.0.0.1") do
      for _ <- 1..count do
        result = request(address, place: place)
        age_sign_in_requests(61)
        result
      end
    end

    test "five requests for one address are accepted, the sixth is refused and writes nothing" do
      assert ask_many("ana@example.com", 5) == List.duplicate({:ok, :queued}, 5)
      rows = Repo.aggregate(EmailSignInRequest, :count)
      link = Repo.get_by!(EmailSignInLink, email: "ana@example.com")

      assert {:error, {:throttled, wait}} = request("ana@example.com")
      assert wait > 0

      assert Repo.aggregate(EmailSignInRequest, :count) == rows
      assert Repo.get_by!(EmailSignInLink, email: "ana@example.com").id == link.id
      assert length(all_enqueued(worker: DeliverSignInLink)) == 5
    end

    test "the sixth request waits until the oldest of the five leaves the hour" do
      {:ok, :queued} = request("ana@example.com")
      age_sign_in_requests(3000)
      ask_many("ana@example.com", 4)

      # Five rows in the hour; the oldest is 3000 + 4 * 61 s old, so it leaves in 3600 - 3244 s.
      assert {:error, {:throttled, wait}} = request("ana@example.com")
      assert wait in (3600 - 3244 - 1)..(3600 - 3244 + 1)
    end

    test "the twenty-first request from one place is refused, whatever the address" do
      for n <- 1..20 do
        assert {:ok, :queued} = request("person#{n}@example.com", place: "198.51.100.7")
      end

      assert {:error, {:throttled, wait}} =
               request("person21@example.com", place: "198.51.100.7")

      assert wait > 0
      assert {:ok, :queued} = request("person21@example.com", place: "198.51.100.8")
      refute Repo.get_by(EmailSignInLink, email: "person21@example.com") == nil
    end

    test "a second request within 60 seconds is refused, and accepted once 61 seconds passed" do
      assert {:ok, :queued} = request("ana@example.com")
      rows = Repo.aggregate(EmailSignInRequest, :count)

      assert {:error, {:throttled, wait}} = request("ana@example.com")
      assert wait in 59..60
      assert Repo.aggregate(EmailSignInRequest, :count) == rows

      age_sign_in_requests(30)
      assert {:error, {:throttled, wait}} = request("ana@example.com")
      assert wait in 29..30

      age_sign_in_requests(31)
      assert {:ok, :queued} = request("ana@example.com")
    end

    test "only accepted requests write rows: refused and malformed ones write nothing" do
      {:ok, :queued} = request("ana@example.com")
      assert length(requests()) == 2

      assert {:error, {:throttled, _}} = request("ana@example.com")
      assert {:error, :invalid_address} = request("not-an-address")
      assert {:error, :invalid_address} = request(String.duplicate("a", 255) <> "@example.com")

      assert length(requests()) == 2
      assert Repo.aggregate(EmailSignInLink, :count) == 1
    end

    test "an accepted request writes one address row and one place row, with no address or place" do
      {:ok, :queued} = request("Ana@Example.com", place: "203.0.113.9")

      assert [%{kind: :address} = address_row, %{kind: :place} = place_row] = requests()
      assert address_row.key_hash == EmailSignIn.key_hash(:address, "ana@example.com")
      assert place_row.key_hash == EmailSignIn.key_hash(:place, "203.0.113.9")
    end

    test "key_hash is the HMAC of the kind and value under a key derived from the secret" do
      secret = FretmonkWeb.Endpoint.config(:secret_key_base)
      key = Plug.Crypto.KeyGenerator.generate(secret, "email sign-in limits", length: 32)

      assert EmailSignIn.key_hash(:address, "ana@example.com") ==
               :crypto.mac(:hmac, :sha256, key, "address:ana@example.com")

      assert EmailSignIn.key_hash(:place, "203.0.113.9") ==
               :crypto.mac(:hmac, :sha256, key, "place:203.0.113.9")

      refute EmailSignIn.key_hash(:address, "x") == EmailSignIn.key_hash(:place, "x")
    end

    test "the raw address and place never appear in the table" do
      {:ok, :queued} = request("ana@example.com", place: "203.0.113.9")

      %{rows: rows} =
        Repo.query!("SELECT kind, key_hash, inserted_at::text FROM email_sign_in_requests")

      dump = inspect(rows, limit: :infinity, binaries: :as_binaries)

      refute dump =~ "ana@example.com"
      refute dump =~ "203.0.113.9"

      for [_kind, key_hash, _at] <- rows do
        assert byte_size(key_hash) == 32
        refute key_hash == :crypto.hash(:sha256, "ana@example.com")
        refute String.contains?(key_hash, "ana@example.com")
      end
    end

    test "the longest wait wins when the address and the place are both limited" do
      for n <- 1..19, do: {:ok, :queued} = request("p#{n}@example.com", place: "198.51.100.7")
      assert {:ok, :queued} = request("ana@example.com", place: "198.51.100.7")

      # The place is full for the hour; the address is only 60 s limited. The hour is longer.
      assert {:error, {:throttled, wait}} = request("ana@example.com", place: "198.51.100.7")
      assert wait > 3000
    end

    test "wait_text_parts/1 shows seconds under a minute and rounds minutes up, never to 0" do
      assert EmailSignIn.wait_text_parts(1) == {:seconds, 1}
      assert EmailSignIn.wait_text_parts(59) == {:seconds, 59}
      assert EmailSignIn.wait_text_parts(60) == {:minutes, 1}
      assert EmailSignIn.wait_text_parts(61) == {:minutes, 2}
      assert EmailSignIn.wait_text_parts(120) == {:minutes, 2}
      assert EmailSignIn.wait_text_parts(3599) == {:minutes, 60}
      assert EmailSignIn.wait_text_parts(3600) == {:minutes, 60}
    end

    test "concurrent requests for one address never exceed five accepted rows" do
      # The 60-second rule is lifted so that only the hourly count is under test.
      original = Application.get_env(:fretmonk, EmailSignIn)
      on_exit(fn -> Application.put_env(:fretmonk, EmailSignIn, original) end)

      Application.put_env(
        :fretmonk,
        EmailSignIn,
        Keyword.put(original, :resend_after, {0, :second})
      )

      results =
        1..12
        |> Task.async_stream(fn _ -> request("ana@example.com") end,
          max_concurrency: 12,
          timeout: :infinity
        )
        |> Enum.map(fn {:ok, result} -> result end)

      assert Enum.count(results, &(&1 == {:ok, :queued})) == 5
      assert Enum.count(results, &match?({:error, {:throttled, _}}, &1)) == 7

      address_rows =
        Repo.aggregate(from(r in EmailSignInRequest, where: r.kind == :address), :count)

      assert address_rows == 5
    end

    test "concurrent requests from one place never exceed twenty accepted rows" do
      results =
        1..30
        |> Task.async_stream(fn n -> request("p#{n}@example.com", place: "198.51.100.9") end,
          max_concurrency: 15,
          timeout: :infinity
        )
        |> Enum.map(fn {:ok, result} -> result end)

      assert Enum.count(results, &(&1 == {:ok, :queued})) == 20
      assert Repo.aggregate(from(r in EmailSignInRequest, where: r.kind == :place), :count) == 20
    end

    test "the values come from the configuration" do
      original = Application.get_env(:fretmonk, EmailSignIn)

      on_exit(fn -> Application.put_env(:fretmonk, EmailSignIn, original) end)

      Application.put_env(
        :fretmonk,
        EmailSignIn,
        Keyword.merge(original, per_address_per_hour: 2, resend_after: {5, :second})
      )

      assert {:ok, :queued} = request("ana@example.com")
      assert {:error, {:throttled, wait}} = request("ana@example.com")
      assert wait in 4..5

      age_sign_in_requests(6)
      assert {:ok, :queued} = request("ana@example.com")
      age_sign_in_requests(6)
      assert {:error, {:throttled, wait}} = request("ana@example.com")
      assert wait > 3000
    end
  end

  describe "add-address links (purpose :add_method)" do
    defp add_request(user, address, opts \\ []) do
      EmailSignIn.request_link(
        address,
        Keyword.merge(
          [purpose: :add_method, user_id: user.id, locale: "en-US", place: "127.0.0.1"],
          opts
        )
      )
    end

    defp scope_of(user), do: %Scope{user: user, session_id: Ecto.UUID.generate()}

    test "saves a row for the account with no device and queues one job" do
      user = user_with_methods(:google)

      assert {:ok, :queued} = add_request(user, " New@Example.com ")

      link = Repo.get_by!(EmailSignInLink, email: "new@example.com")
      assert link.purpose == :add_method
      assert link.user_id == user.id
      assert is_nil(link.device_hash)
      assert_enqueued(worker: DeliverSignInLink, args: %{"link_id" => link.id})
    end

    test "needs the asking account" do
      assert_raise KeyError, fn ->
        EmailSignIn.request_link("new@example.com",
          purpose: :add_method,
          locale: "en-US",
          place: "127.0.0.1"
        )
      end

      assert Repo.aggregate(EmailSignInLink, :count) == 0
    end

    test "the 60-second rule and the counts are shared by both purposes" do
      user = user_with_methods(:google)

      assert {:ok, :queued} = request("new@example.com")
      assert {:error, {:throttled, wait}} = add_request(user, "new@example.com")
      assert wait > 0 and wait <= 60

      age_sign_in_requests(61)
      assert {:ok, :queued} = add_request(user, "new@example.com")

      assert Repo.aggregate(EmailSignInRequest, :count) == 4
    end

    test "five requests of either purpose in an hour refuse the sixth for the address" do
      user = user_with_methods(:google)

      for n <- 1..5 do
        purpose = if rem(n, 2) == 0, do: :sign_in, else: :add_method
        age_sign_in_requests(61)

        assert {:ok, :queued} =
                 if(purpose == :sign_in,
                   do: request("new@example.com"),
                   else: add_request(user, "new@example.com")
                 )
      end

      age_sign_in_requests(61)
      assert {:error, {:throttled, _wait}} = add_request(user, "new@example.com")
    end

    test "a newer link of either purpose replaces the older one" do
      user = user_with_methods(:google)
      {:ok, :queued} = add_request(user, "new@example.com")
      first = deliver_token("new@example.com")
      age_sign_in_requests(61)

      {:ok, :queued} = request("new@example.com")
      assert Repo.aggregate(EmailSignInLink, :count) == 1
      assert :expired = EmailSignIn.consume_addition(first, scope_of(user))
      second = deliver_token("new@example.com")
      assert {:ok, %{purpose: :sign_in, user_id: nil}} = EmailSignIn.peek(second)
      age_sign_in_requests(61)

      {:ok, :queued} = add_request(user, "new@example.com")
      assert :error = EmailSignIn.peek(second)
      assert %{purpose: :add_method, user_id: user_id} = Repo.one!(EmailSignInLink)
      assert user_id == user.id
    end

    test "peek/1 reports the purpose and the asking account" do
      user = user_with_methods(:google)
      {:ok, :queued} = add_request(user, "new@example.com")
      token = deliver_token("new@example.com")

      assert {:ok, %{purpose: :add_method, user_id: user_id, device_hash: nil}} =
               EmailSignIn.peek(token)

      assert user_id == user.id
    end

    test "consume/2 answers :expired for an add link and leaves it" do
      user = user_with_methods(:google)
      {:ok, :queued} = add_request(user, "new@example.com")
      token = deliver_token("new@example.com")

      assert :expired = EmailSignIn.consume(token, "en-US")
      assert Repo.aggregate(EmailSignInLink, :count) == 1
      assert is_nil(user_by_method(:email, "new@example.com"))
    end

    test "consume_addition/2 adds the method to the asking account and uses the link up" do
      user = user_with_methods(:google)
      {:ok, :queued} = add_request(user, "new@example.com")
      token = deliver_token("new@example.com")

      assert {:ok, %SignInMethod{kind: :email, identifier: "new@example.com"}} =
               EmailSignIn.consume_addition(token, scope_of(user))

      assert Repo.aggregate(EmailSignInLink, :count) == 0
      assert user_by_method!(:email, "new@example.com").id == user.id
      assert :expired = EmailSignIn.consume_addition(token, scope_of(user))
    end

    test "another account consumes nothing" do
      asker = user_with_methods(:google)
      other = user_with_methods(:google)
      {:ok, :queued} = add_request(asker, "new@example.com")
      token = deliver_token("new@example.com")

      assert :wrong_account = EmailSignIn.consume_addition(token, scope_of(other))

      assert Repo.aggregate(EmailSignInLink, :count) == 1
      assert is_nil(user_by_method(:email, "new@example.com"))
      assert {:ok, _method} = EmailSignIn.consume_addition(token, scope_of(asker))
    end

    test "a sign-in link is never used as an addition" do
      user = user_with_methods(:google)
      {:ok, :queued} = request("new@example.com")
      token = deliver_token("new@example.com")

      assert :wrong_account = EmailSignIn.consume_addition(token, scope_of(user))
      assert Repo.aggregate(EmailSignInLink, :count) == 1
    end

    test "no scope consumes nothing" do
      user = user_with_methods(:google)
      {:ok, :queued} = add_request(user, "new@example.com")
      token = deliver_token("new@example.com")

      assert :expired = EmailSignIn.consume_addition(token, nil)
      assert Repo.aggregate(EmailSignInLink, :count) == 1
    end

    test "expired and unknown tokens answer :expired" do
      user = user_with_methods(:google)
      {:ok, :queued} = add_request(user, "new@example.com")
      token = deliver_token("new@example.com")

      Repo.update_all(EmailSignInLink,
        set: [expires_at: DateTime.add(Fretmonk.Clock.utc_now(), -1, :second)]
      )

      assert :expired = EmailSignIn.consume_addition(token, scope_of(user))
      assert :expired = EmailSignIn.consume_addition("nope", scope_of(user))
    end

    test "a refused addition still uses the link up" do
      holder = email_user_fixture("held@example.com")
      user = user_with_methods(:google)
      {:ok, :queued} = add_request(user, "held@example.com")
      token = deliver_token("held@example.com")

      assert {:error, :taken} = EmailSignIn.consume_addition(token, scope_of(user))
      assert Repo.aggregate(EmailSignInLink, :count) == 0
      assert user_by_method!(:email, "held@example.com").id == holder.id
    end
  end

  describe "prune/1" do
    test "removes request rows past the hour and link rows past their expiry, keeps the rest" do
      {:ok, :queued} = request("old@example.com")
      {:ok, :queued} = request("young@example.com")

      past = DateTime.add(Fretmonk.Clock.utc_now(), -3601, :second)

      Repo.update_all(from(r in EmailSignInRequest, where: r.id <= ^first_id()),
        set: [inserted_at: past]
      )

      Repo.update_all(from(l in EmailSignInLink, where: l.email == "old@example.com"),
        set: [expires_at: DateTime.add(Fretmonk.Clock.utc_now(), -1, :second)]
      )

      assert {1, 2} = EmailSignIn.prune(Fretmonk.Clock.utc_now())

      assert [%{email: "young@example.com"}] = Repo.all(EmailSignInLink)
      assert length(requests()) == 2
      assert {0, 0} = EmailSignIn.prune(Fretmonk.Clock.utc_now())
    end

    defp first_id, do: Repo.one(from r in EmailSignInRequest, select: min(r.id)) + 1
  end
end
