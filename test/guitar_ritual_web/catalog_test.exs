defmodule GuitarRitualWeb.CatalogTest do
  use ExUnit.Case, async: true

  alias Expo.Message

  @priv "priv/gettext"
  @key_pattern ~r/^[a-z0-9_]+(\.[a-z0-9_]+)+$/

  describe "pt_BR catalog" do
    for domain <- ["default", "errors"] do
      test "#{domain}: every msgid is a semantic key with a non-empty translation" do
        template = Expo.PO.parse_file!("#{@priv}/#{unquote(domain)}.pot")
        translated = Expo.PO.parse_file!("#{@priv}/pt_BR/LC_MESSAGES/#{unquote(domain)}.po")

        by_id =
          Map.new(translated.messages, fn message ->
            {IO.iodata_to_binary(message.msgid), message}
          end)

        assert template.messages != []

        for message <- template.messages do
          id = IO.iodata_to_binary(message.msgid)
          assert id =~ @key_pattern, "msgid is not a semantic key: #{inspect(id)}"

          assert %{} = found = by_id[id], "#{id} is missing in pt_BR"
          assert texts(found) != []

          for text <- texts(found) do
            assert String.trim(text) != "", "#{id} has an empty pt_BR translation"
          end
        end
      end
    end
  end

  describe "server plurals and interpolation" do
    alias GuitarRitual.GettextStub, as: Stub

    test "pt_BR: 0 and 1 are singular, 2 is plural" do
      Gettext.with_locale(Stub, "pt_BR", fn ->
        assert Gettext.ngettext(Stub, "stub.items", "stub.items.plural", 0) == "0 item"
        assert Gettext.ngettext(Stub, "stub.items", "stub.items.plural", 1) == "1 item"
        assert Gettext.ngettext(Stub, "stub.items", "stub.items.plural", 2) == "2 itens"
      end)
    end

    test "en stub: 1 is singular, 0 and 2 are plural" do
      Gettext.with_locale(Stub, "en", fn ->
        assert Gettext.ngettext(Stub, "stub.items", "stub.items.plural", 1) == "1 item"
        assert Gettext.ngettext(Stub, "stub.items", "stub.items.plural", 0) == "0 items"
        assert Gettext.ngettext(Stub, "stub.items", "stub.items.plural", 2) == "2 items"
      end)
    end

    test "interpolates %{name}" do
      assert Gettext.with_locale(Stub, "pt_BR", fn ->
               Gettext.gettext(Stub, "stub.greeting", name: "Ana")
             end) == "Olá, Ana"

      assert Gettext.with_locale(Stub, "en", fn ->
               Gettext.gettext(Stub, "stub.greeting", name: "Ana")
             end) == "Hello, Ana"
    end
  end

  describe "changing a catalog entry changes the screen (US6-2)" do
    @tag :tmp_dir
    test "an edited msgstr is what the screen text shows", %{tmp_dir: dir} do
      source = File.read!("#{@priv}/pt_BR/LC_MESSAGES/default.po")
      assert source =~ ~s(msgid "menu.plan"\nmsgstr "Plano")

      render = fn suffix, po ->
        locale_dir = Path.join([dir, suffix, "pt_BR", "LC_MESSAGES"])
        File.mkdir_p!(locale_dir)
        File.write!(Path.join(locale_dir, "default.po"), po)

        module = Module.concat(__MODULE__, "Backend#{suffix}")

        Code.compile_string("""
        defmodule #{inspect(module)} do
          use Gettext.Backend, otp_app: :guitar_ritual, priv: #{inspect(Path.join(dir, suffix))},
            default_locale: "pt_BR", locales: ~w(pt_BR)
        end
        """)

        Gettext.with_locale(module, "pt_BR", fn -> Gettext.gettext(module, "menu.plan") end)
      end

      assert render.("before", source) == "Plano"

      edited =
        String.replace(
          source,
          ~s(msgid "menu.plan"\nmsgstr "Plano"),
          ~s(msgid "menu.plan"\nmsgstr "Roteiro")
        )

      assert render.("after", edited) == "Roteiro"
    end
  end

  describe "shell catalog values (contracts/ui-shell.md § 6)" do
    @expected %{
      "pt_BR" => %{
        "menu.label" => "Principal",
        "menu.practice" => "Praticar",
        "account.provider.google" => "Conectado com Google"
      },
      "en" => %{
        "menu.label" => "Main",
        "menu.practice" => "Practice",
        "account.provider.google" => "Signed in with Google"
      }
    }

    for {locale, values} <- @expected, {id, value} <- values do
      test "#{locale}: #{id} is #{inspect(value)}" do
        catalog = Expo.PO.parse_file!("#{@priv}/#{unquote(locale)}/LC_MESSAGES/default.po")

        message =
          Enum.find(catalog.messages, &(IO.iodata_to_binary(&1.msgid) == unquote(id)))

        assert texts(message) == [unquote(value)]
      end
    end

    test "app.name is identical in both locales" do
      name = fn locale ->
        catalog = Expo.PO.parse_file!("#{@priv}/#{locale}/LC_MESSAGES/default.po")
        message = Enum.find(catalog.messages, &(IO.iodata_to_binary(&1.msgid) == "app.name"))
        texts(message)
      end

      assert name.("pt_BR") == name.("en")
      assert name.("en") == ["Guitar Ritual"]
    end
  end

  describe "theme control catalog (data-model.md § 5)" do
    @theme_ids ~w(account.theme.label account.theme.option.system account.theme.option.dark
                  account.theme.option.light)

    defp theme_text(locale, id) do
      catalog = Expo.PO.parse_file!("#{@priv}/#{locale}/LC_MESSAGES/default.po")
      message = Enum.find(catalog.messages, &(IO.iodata_to_binary(&1.msgid) == id))
      assert message, "#{id} is missing in #{locale}"
      message |> texts() |> hd()
    end

    test "every id exists in the template and both locales" do
      template = Expo.PO.parse_file!("#{@priv}/default.pot")
      ids = Enum.map(template.messages, &IO.iodata_to_binary(&1.msgid))

      for id <- @theme_ids do
        assert id in ids
        assert theme_text("pt_BR", id) != ""
        assert theme_text("en", id) != ""
      end
    end

    test "each EN option label is no longer than its PT label" do
      for option <- ~w(system dark light) do
        id = "account.theme.option.#{option}"
        assert String.length(theme_text("en", id)) <= String.length(theme_text("pt_BR", id))
      end
    end
  end

  defp texts(%Message.Singular{msgstr: msgstr}), do: [IO.iodata_to_binary(msgstr)]

  defp texts(%Message.Plural{msgstr: forms}),
    do: forms |> Map.values() |> Enum.map(&IO.iodata_to_binary/1)

  describe "sign-in screen catalog (contracts/catalog-keys.md)" do
    @sign_in_keys ~w(
      page_title.sign_in login.tagline login.intro login.feature.plan.title
      login.feature.plan.text login.feature.practice.title login.feature.practice.text
      login.feature.progress.title login.feature.progress.text login.title login.explain
      login.with_google login.retry_with_google login.data_use login.agreement login.terms
      login.privacy login.restricted.title login.restricted.text login.cancelled.title
      login.cancelled.text login.failed.title login.failed.text sign_in.notice.blocked.title
      sign_in.notice.blocked.body app.name
    )
    @obsolete_keys ~w(
      sign_in.heading sign_in.introduction sign_in.social_only sign_in.data_used
      sign_in.google_button sign_in.google_button_retry sign_in.notice.restricted
      sign_in.notice.canceled.title sign_in.notice.canceled.body sign_in.notice.failed.title
      sign_in.notice.failed.body legal.terms_link legal.privacy_link
    )

    defp messages(locale) do
      "#{@priv}/#{locale}/LC_MESSAGES/default.po"
      |> Expo.PO.parse_file!()
      |> Map.fetch!(:messages)
      |> Map.new(&{IO.iodata_to_binary(&1.msgid), &1})
    end

    for locale <- ~w(pt_BR en) do
      test "#{locale}: every key exists, is non-empty and has no exclamation mark" do
        messages = messages(unquote(locale))

        for key <- @sign_in_keys do
          assert %{} = message = messages[key], "#{key} is missing in #{unquote(locale)}"
          assert texts(message) != []

          for text <- texts(message) do
            assert String.trim(text) != "", "#{key} is empty in #{unquote(locale)}"
            refute text =~ "!", "#{key} contains an exclamation mark in #{unquote(locale)}"
          end
        end
      end

      test "#{locale}: login.agreement has both placeholders exactly once" do
        [text] = texts(messages(unquote(locale))["login.agreement"])

        assert length(String.split(text, "%{terms}")) == 2
        assert length(String.split(text, "%{privacy}")) == 2
      end
    end

    # The sign-in template still renders these ids until T017 removes them (US1); drop the
    # skip tag in that task.
    @tag skip: "obsolete ids are removed by T017"
    test "obsolete ids are absent from the template and both locales" do
      template =
        "#{@priv}/default.pot"
        |> Expo.PO.parse_file!()
        |> Map.fetch!(:messages)
        |> MapSet.new(&IO.iodata_to_binary(&1.msgid))

      for key <- @obsolete_keys do
        refute MapSet.member?(template, key), "#{key} is still in default.pot"
        refute Map.has_key?(messages("pt_BR"), key), "#{key} is still in pt_BR"
        refute Map.has_key?(messages("en"), key), "#{key} is still in en"
      end
    end
  end
end
