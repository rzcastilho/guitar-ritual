defmodule FretmonkWeb.CatalogTest do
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
    alias Fretmonk.GettextStub, as: Stub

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
          use Gettext.Backend, otp_app: :fretmonk, priv: #{inspect(Path.join(dir, suffix))},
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
      assert name.("en") == ["Fretmonk"]
    end
  end

  describe "design conformance catalog values (019, contracts/catalog-keys.md)" do
    @conformance %{
      "pt_BR" => %{
        "exercise.category.improvisation" => "Improviso",
        "exercise.category.ear_training" => "Ouvido",
        "gallery.topic.improvisation" => "Improviso",
        "gallery.topic.ear_training" => "Ouvido",
        "practice.heading" => "Sessão de hoje",
        "gallery.heading" => "Galeria",
        "login.feature.practice.text" =>
          "Cronômetro, metrônomo, afinador, gravador, vídeos, tablatura e braço na mesma tela.",
        "plans.title" => "Meus planos",
        "plans.empty.title" => "Você ainda não tem um plano",
        "exercises.intro" =>
          "Sua biblioteca: os exercícios que você criou e os modelos prontos do time. Qualquer um deles pode virar um bloco em qualquer dia do plano.",
        "editor.info.title" => "Informações",
        "editor.summary.material" => "Material anexado",
        "gallery.intro" =>
          "Planos prontos do time. Copie um plano para a sua conta e adapte como quiser.",
        "gallery.empty.action" => "Voltar ao plano",
        "exercise.origin.from_team" => "Sua cópia de um modelo do time",
        "exercise.origin.from_community" => "Copiado da galeria · %{author}",
        "landing.nav.plans" => "Planos prontos",
        "landing.plans.cta" => "Entrar para ver a galeria"
      },
      "en" => %{
        "exercise.category.improvisation" => "Improvisation",
        "exercise.category.ear_training" => "Ear training",
        "practice.heading" => "Today's session",
        "gallery.heading" => "Gallery",
        "login.feature.practice.text" =>
          "Timer, metronome, tuner, recorder, videos, tablature and fretboard on one screen.",
        "plans.title" => "My plans",
        "plans.empty.title" => "You don't have a plan yet",
        "editor.info.title" => "Details",
        "editor.summary.material" => "Attached material",
        "gallery.empty.action" => "Back to the plan",
        "exercise.origin.from_team" => "Your copy of a team template",
        "exercise.origin.from_community" => "Copied from the gallery · %{author}",
        "landing.nav.plans" => "Ready-made plans",
        "landing.plans.cta" => "Sign in to see the gallery"
      }
    }

    for {locale, values} <- @conformance, {id, value} <- values do
      test "#{locale}: #{id} is #{inspect(value)}" do
        catalog = Expo.PO.parse_file!("#{@priv}/#{unquote(locale)}/LC_MESSAGES/default.po")

        message =
          Enum.find(catalog.messages, &(IO.iodata_to_binary(&1.msgid) == unquote(id)))

        assert message, "#{unquote(id)} is missing in #{unquote(locale)}"
        assert texts(message) == [unquote(value)]
      end
    end

    test "pt_BR calls the team \"time\", never \"equipe\"" do
      catalog = Expo.PO.parse_file!("#{@priv}/pt_BR/LC_MESSAGES/default.po")

      offenders =
        for message <- catalog.messages,
            text <- texts(message),
            text =~ ~r/equipe/i,
            do: IO.iodata_to_binary(message.msgid)

      assert offenders == []
    end

    test "plans.summary has both plural forms in both locales" do
      for {locale, forms} <- [
            {"pt_BR",
             [
               "%{count} dia de estudo · %{duration} por semana",
               "%{count} dias de estudo · %{duration} por semana"
             ]},
            {"en",
             [
               "%{count} practice day · %{duration} a week",
               "%{count} practice days · %{duration} a week"
             ]}
          ] do
        catalog = Expo.PO.parse_file!("#{@priv}/#{locale}/LC_MESSAGES/default.po")

        message =
          Enum.find(catalog.messages, &(IO.iodata_to_binary(&1.msgid) == "plans.summary.one"))

        assert message, "plans.summary is missing in #{locale}"
        assert texts(message) == forms
      end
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

  describe "plan screen server catalog (015 contracts/catalog-keys.md §§ 1-2)" do
    @plan_ids ~w(
      plan.intro plan.week_total plan.study_days plan.library.search_placeholder
      plan.library.filter_label plan.library.item_meta
      plan.library.search_label plan.library.no_results
      plan.library.new_exercise plan.library.clear_filters plan.library.title
      plan.library.empty plan.practice_today
      plan.day.monday plan.day.tuesday plan.day.wednesday plan.day.thursday plan.day.friday
      plan.day.saturday plan.day.sunday
      plan.default_name plan.empty.heading plan.empty.body plan.create plan.creating
      plan.leave.title plan.leave.body plan.leave.stay plan.leave.discard
      plan.status.gone plan.error.generic page_title.plan
    )

    test "every plan id has a non-empty en msgstr" do
      for id <- @plan_ids do
        assert theme_text("en", id) != "", "#{id} has an empty en msgstr"
      end
    end

    test "the revalued pt_BR copy follows the design" do
      assert theme_text("pt_BR", "plan.day.monday") == "Segunda"
      assert theme_text("pt_BR", "plan.day.friday") == "Sexta"
      assert theme_text("pt_BR", "plan.day.saturday") == "Sábado"
      assert theme_text("pt_BR", "plan.library.new_exercise") == "Criar novo exercício"
      assert theme_text("en", "plan.library.new_exercise") == "Create new exercise"
    end

    test "unused plan.today and plan.rest_day are gone from every catalog" do
      for file <- ["default.pot", "pt_BR/LC_MESSAGES/default.po", "en/LC_MESSAGES/default.po"] do
        ids =
          "#{@priv}/#{file}"
          |> Expo.PO.parse_file!()
          |> Map.fetch!(:messages)
          |> Enum.map(&IO.iodata_to_binary(&1.msgid))

        refute "plan.today" in ids
        refute "plan.rest_day" in ids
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

  describe "exercise list and editor catalog (014, contracts/catalog-keys.md)" do
    @exercise_keys ~w(
     clip.add clip.added clip.adding clip.default_name  clip.empty
     clip.field.end clip.field.name  clip.field.start 
     clip.field.url clip.field.url_hint clip.form.legend clip.interval_label clip.limit_reached
      clip.new_tab_hint clip.offline clip.open_on_youtube clip.open_on_youtube_named
       clip.removed  clip.unavailable
     common.confirm_delete common.decrease common.delete common.edit
     common.increase editor.error.name editor.summary.in_plan editor.summary.material editor.info.title common.cancel exercises.intro
     editor.video.length editor.video.loop editor.video.name_placeholder editor.video.remove
     editor.video.title exercise.already_deleted exercise.back_to_list 
     exercise.category.ear_training exercise.category.improvisation
     exercise.category.repertoire exercise.category.technique exercise.category.theory
     exercise.category.warm_up  
      exercise.deleted exercise.deleted_elsewhere.body
     exercise.duplicate_name_warning duration.hours exercise.editor.edit_heading
     exercise.editor.new_heading exercise.field.category exercise.field.duration
     exercise.field.instructions exercise.field.name
     exercise.field.start_bpm exercise.field.target_bpm exercise.material.instructions_only
     exercise.material.part.videos.one exercise.origin.own exercise.origin.template exercise.save
     exercise.save_as_new exercise.saving exercise.stale.body exercise.stale.overwrite
     exercise.stale.reload exercise.stale.title 
     exercise.summary.untitled exercise.tempo_range exercise.unit.bpm exercise.unit.minutes
     exercise.unsaved.body exercise.unsaved.discard exercise.unsaved.stay
     exercise.unsaved.title exercises.category.label 
     exercises.confirm_delete_named exercises.count_total.one exercises.count_mine.one
     exercises.count_templates.one exercises.count_split exercises.count_single exercises.defaults
     exercises.delete_failed exercises.delete_named exercises.edit_named exercises.clear_filters
     exercises.empty.body exercises.empty.title exercises.filter.all exercises.heading
     exercises.material exercises.new exercises.filter.origin.label exercises.filter.origin.all
     exercises.filter.origin.mine exercises.filter.origin.templates exercises.group.mine.title
     exercises.group.mine.text exercises.group.mine.empty exercises.group.mine.empty_filtered
     exercises.group.templates.title exercises.group.templates.text
     exercises.group.templates.empty_filtered exercises.tag.own exercises.tag.template
     exercises.origin.created exercises.origin.customized exercises.origin.has_own_version
     exercises.origin.team exercises.origin.team_with_own_version
     exercises.row.defaults exercises.row.meta exercises.search.label menu.exercises
     page_title.exercise_edit page_title.exercise_new page_title.exercises
     plan.used_in_blocks.one clip.field.time_placeholder clip.field.url_placeholder
     clip.interval.whole media.field.end_placeholder audio.preview.open audio.loop
    )
    @exercise_error_keys ~w(
     clip.error.end_after_start clip.error.limit
     clip.error.link_not_recognized clip.error.link_required clip.error.name_too_long
     clip.error.time_format clip.error.time_too_long exercise.error.category_invalid
     exercise.error.duration_invalid exercise.error.instructions_too_long
     exercise.error.name_required exercise.error.name_too_long exercise.error.tempo_range
     exercise.error.tempo_whole_number
    )

    defp domain_messages(locale, domain) do
      "#{@priv}/#{locale}/LC_MESSAGES/#{domain}.po"
      |> Expo.PO.parse_file!()
      |> Map.fetch!(:messages)
      |> Map.new(&{IO.iodata_to_binary(&1.msgid), &1})
    end

    for locale <- ~w(pt_BR en) do
      test "#{locale}: every id the list and editor render has a non-empty msgstr" do
        messages = domain_messages(unquote(locale), "default")

        for key <- @exercise_keys do
          assert %{} = message = messages[key], "#{key} is missing in #{unquote(locale)}"
          assert texts(message) != []

          for text <- texts(message) do
            assert String.trim(text) != "", "#{key} is empty in #{unquote(locale)}"
          end
        end
      end

      test "#{locale}: the exercise and clip validation messages have a msgstr" do
        messages = domain_messages(unquote(locale), "errors")

        for key <- @exercise_error_keys do
          assert %{} = message = messages[key], "#{key} is missing in #{unquote(locale)}"

          for text <- texts(message) do
            assert String.trim(text) != "", "#{key} is empty in #{unquote(locale)}"
          end
        end
      end
    end

    test "new ids are in the template" do
      template = domain_messages_from_pot()

      for key <-
            ~w(exercises.row.meta exercises.row.defaults exercises.defaults exercises.material
               exercises.origin.customized exercises.edit_named exercises.delete_named
               exercises.confirm_delete_named common.delete common.confirm_delete
               exercises.clear_filters common.edit common.decrease common.increase
               exercises.group.mine.empty exercises.delete_failed
               editor.summary.in_plan editor.summary.material editor.info.title common.cancel exercises.intro editor.video.title editor.video.length
               editor.video.loop editor.video.remove editor.video.name_placeholder
               editor.error.name) do
        assert MapSet.member?(template, key), "#{key} is missing in default.pot"
      end
    end

    defp domain_messages_from_pot do
      "#{@priv}/default.pot"
      |> Expo.PO.parse_file!()
      |> Map.fetch!(:messages)
      |> MapSet.new(&IO.iodata_to_binary(&1.msgid))
    end

    test "design copy wins for the revalued ids (en)" do
      en = domain_messages("en", "default")

      assert texts(en["exercise.origin.own"]) == ["your exercise"]
      assert texts(en["exercise.material.instructions_only"]) == ["Instructions only"]
      assert texts(en["exercise.save"]) == ["Save exercise"]
      assert texts(en["exercise.back_to_list"]) == ["Back to exercises"]
      assert texts(en["clip.add"]) == ["Add clip"]

      assert texts(en["exercise.material.part.videos.one"]) == [
               "%{count} video",
               "%{count} videos"
             ]
    end

    test "design copy wins for the revalued ids (pt_BR)" do
      pt = domain_messages("pt_BR", "default")

      assert texts(pt["exercise.origin.own"]) == ["seu exercício"]
      assert texts(pt["exercise.material.instructions_only"]) == ["Só instruções"]
      assert texts(pt["exercise.save"]) == ["Salvar exercício"]
      assert texts(pt["exercises.row.defaults"]) == ["%{duration} · %{start}→%{target} bpm"]
    end
  end

  describe "landing catalog (017 contracts/catalog-keys.md)" do
    @landing_ids ~w(
      page_title.landing
      landing.nav.label
      landing.nav.features
      landing.nav.how
      landing.nav.faq
      landing.sign_in
      landing.start_free
      landing.footer.label
      landing.hero.badge
      landing.hero.title
      landing.hero.title_highlight
      landing.hero.text
      landing.hero.cta
      landing.hero.secondary
      landing.hero.note
      landing.demo.alt
      landing.demo.pause
      landing.demo.resume
      landing.demo.day
      landing.demo.block.warmup
      landing.demo.block.chords
      landing.demo.block.riff
      landing.demo.block.improv
      landing.demo.block_meta
      landing.demo.timer_label
      landing.demo.timer_start
      landing.demo.tempo
      landing.demo.tempo_unit
      landing.demo.beat
      landing.facts.label
      landing.facts.free.value
      landing.facts.free.label
      landing.facts.tools.value
      landing.facts.tools.label
      landing.facts.days.value
      landing.facts.days.label
      landing.features.eyebrow
      landing.features.title
      landing.features.text
      landing.features.plan.title
      landing.features.plan.text
      landing.features.tools.title
      landing.features.tools.text
      landing.features.video.title
      landing.features.video.text
      landing.how.eyebrow
      landing.how.title
      landing.how.step1.title
      landing.how.step1.text
      landing.how.step2.title
      landing.how.step2.text
      landing.how.step3.title
      landing.how.step3.text
      landing.faq.title
      landing.faq.free.q
      landing.faq.free.a
      landing.faq.install.q
      landing.faq.install.a
      landing.faq.google.q
      landing.faq.google.a
      landing.faq.upload.q
      landing.faq.upload.a
      landing.cta.title
      landing.cta.text
      landing.cta.action
    )

    @landing_interim %{
      "landing.facts.free.label" => {"Gratuito para começar", "Free to start"},
      "landing.faq.free.a" =>
        {"Sim. Planejar, praticar com cronômetro, metrônomo e afinador, registrar andamentos e copiar planos é gratuito. Recursos pagos opcionais podem vir depois.",
         "Yes. Planning, practicing with the timer, metronome and tuner, logging tempos and copying plans are free. Optional paid features may come later."},
      "landing.hero.badge" =>
        {"Gratuito · no navegador · em português e inglês",
         "Free · in the browser · in Portuguese and English"},
      "landing.hero.text" =>
        {"Monte o plano da semana, pratique com cronômetro, metrônomo, afinador e gravador na mesma tela, com tablatura e braço como material, e registre o andamento limpo de cada exercício.",
         "Build your week, practice with timer, metronome, tuner and recorder on one screen, with tablature and fretboard as material, and log the clean tempo of each exercise."},
      "landing.demo.alt" =>
        {"Demonstração da tela de prática: lista de blocos da sessão, cronômetro do bloco atual, metrônomo e braço com a pentatônica menor de lá",
         "Demo of the practice screen: session block list, timer for the current block, metronome and fretboard with the A minor pentatonic"},
      "landing.facts.tools.label" =>
        {"Ferramentas na tela de prática: metrônomo, afinador e gravador",
         "Tools on the practice screen: metronome, tuner and recorder"},
      "landing.features.text" =>
        {"Chega de alternar entre o vídeo, o metrônomo do celular e um caderno de anotações.",
         "No more switching between the video, the metronome on your phone and a notebook."},
      "landing.features.tools.title" => {"Metrônomo e afinador", "Metronome and tuner"},
      "landing.features.tools.text" =>
        {"O metrônomo parte do seu último andamento limpo. O afinador diz em palavras se a corda está abaixo ou acima.",
         "The metronome starts from your last clean tempo. The tuner tells you in words whether the string is flat or sharp."},
      "landing.features.video.text" =>
        {"Cole um link do YouTube, marque início e fim, e o trecho toca em repetição dentro da sessão. Assim você estuda só a parte que importa.",
         "Paste a YouTube link, mark start and end, and the clip loops inside the session. That way you practice only the part that matters."},
      "landing.how.step1.text" =>
        {"Escolha exercícios da biblioteca ou crie os seus, e distribua pelos dias com duração e andamento alvo.",
         "Pick exercises from the library or create your own, and spread them across the days with duration and target tempo."},
      "landing.faq.upload.a" =>
        {"Não há envio de arquivos. Vídeos entram por link do YouTube.",
         "There is no file upload. Videos come in as YouTube links."}
    }

    defp landing_text(locale, id) do
      catalog = Expo.PO.parse_file!("#{@priv}/#{locale}/LC_MESSAGES/default.po")
      message = Enum.find(catalog.messages, &(IO.iodata_to_binary(&1.msgid) == id))
      assert message, "#{id} is missing in #{locale}"
      message |> texts() |> Enum.join()
    end

    test "every landing id is in the template" do
      template = Expo.PO.parse_file!("#{@priv}/default.pot")
      pot_ids = MapSet.new(template.messages, &IO.iodata_to_binary(&1.msgid))

      for id <- @landing_ids, do: assert(id in pot_ids, "#{id} is missing in default.pot")
    end

    for locale <- ["pt_BR", "en"], id <- @landing_ids do
      test "#{locale}: #{id} is a semantic key with a non-empty msgstr and no exclamation" do
        id = unquote(id)
        assert id =~ @key_pattern
        text = landing_text(unquote(locale), id)
        assert String.trim(text) != ""
        refute text =~ "!"
      end
    end

    for {id, {pt, en}} <- @landing_interim do
      test "interim copy of #{id} matches the contract" do
        assert landing_text("pt_BR", unquote(id)) == unquote(pt)
        assert landing_text("en", unquote(id)) == unquote(en)
      end
    end
  end

  describe "terms paid-features passage (056 contracts/public-copy.md §1)" do
    @terms_paid_features %{
      "pt_BR" =>
        "O Fretmonk pode oferecer recursos pagos opcionais. Ninguém é cobrado sem escolher comprar, e avisamos antes que um recurso que você já usa passe a ser pago.",
      "en" =>
        "Fretmonk may offer optional paid features. Nobody is charged without choosing to buy, and we tell you before a feature you already use becomes paid."
    }

    for {locale, expected} <- @terms_paid_features do
      test "#{locale}: terms.paid_features matches the contract" do
        assert %{} = message = messages(unquote(locale))["terms.paid_features"]
        assert texts(message) == [unquote(expected)]
      end
    end

    test "terms.paid_features is in default.pot" do
      template = Expo.PO.parse_file!("#{@priv}/default.pot")

      assert Enum.any?(
               template.messages,
               &(IO.iodata_to_binary(&1.msgid) == "terms.paid_features")
             )
    end
  end
end
