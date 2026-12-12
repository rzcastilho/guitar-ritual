defmodule Fretmonk.Exercises.ClipInputTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Exercises.ClipInput

  @id "dQw4w9WgXcQ"

  defp input(attrs) do
    Map.merge(
      %{"url" => "https://youtu.be/#{@id}", "start" => "", "end" => "1:00", "name" => ""},
      attrs
    )
  end

  defp errors(attrs) do
    {:error, changeset} = attrs |> input() |> ClipInput.changeset() |> ClipInput.apply()
    for {field, {message, _}} <- changeset.errors, do: {field, message}
  end

  defp assert_ok(attrs, expected) do
    assert {:ok, values} = attrs |> input() |> ClipInput.changeset() |> ClipInput.apply()
    assert values == expected
  end

  test "a valid input gives the clip values" do
    assert_ok(
      %{"url" => "https://youtu.be/#{@id}?t=90", "start" => "2:15", "end" => "3:00"},
      %{video_id: @id, start_seconds: 135, end_seconds: 180, name: nil}
    )
  end

  test "an empty start is no start" do
    assert_ok(%{}, %{video_id: @id, start_seconds: nil, end_seconds: 60, name: nil})
  end

  test "start, end and name are all optional" do
    assert_ok(%{"end" => ""}, %{video_id: @id, start_seconds: nil, end_seconds: nil, name: nil})

    assert_ok(%{"start" => "1:30", "end" => ""}, %{
      video_id: @id,
      start_seconds: 90,
      end_seconds: nil,
      name: nil
    })
  end

  test "the other accepted link forms give the same id" do
    for url <- [
          "youtube.com/watch?feature=share&v=#{@id}#t=5",
          "https://music.youtube.com/watch?v=#{@id}",
          "https://www.youtube-nocookie.com/embed/#{@id}",
          "https://www.youtube.com/shorts/#{@id}",
          "https://www.youtube.com/live/#{@id}",
          "HTTP://WWW.YOUTUBE.COM/watch?v=#{@id}"
        ] do
      assert {:ok, %{video_id: @id}} =
               %{"url" => url} |> input() |> ClipInput.changeset() |> ClipInput.apply()
    end
  end

  test "links that are not recognized" do
    for url <- [
          @id,
          "https://youtube.com.evil.example/watch?v=#{@id}",
          "https://youtube.com@evil.example/watch?v=#{@id}",
          "https://www.youtube.com/@channel",
          "https://www.youtube.com/playlist?list=PL123",
          "https://www.youtube.com/watch?v=short"
        ] do
      assert errors(%{"url" => url}) == [url: "clip.error.link_not_recognized"]
    end
  end

  test "a blank link is required" do
    assert errors(%{"url" => "   "}) == [url: "clip.error.link_required"]
  end

  test "bad start formats" do
    for start <- ["2:7x", "2:5", "2:60", ":30", "90", "1:02:03", "1:30.5", "-1:00"] do
      assert errors(%{"start" => start}) == [start: "clip.error.time_format"], start
    end
  end

  test "720:00 is the longest time" do
    assert_ok(%{"end" => "720:00"}, %{
      video_id: @id,
      start_seconds: nil,
      end_seconds: 43_200,
      name: nil
    })

    assert errors(%{"end" => "720:01"}) == [end: "clip.error.time_too_long"]

    assert errors(%{"start" => "720:01", "end" => "720:00"}) == [
             start: "clip.error.time_too_long"
           ]
  end

  test "the end must come after the start, on the end field" do
    assert errors(%{"start" => "1:30", "end" => "1:00"}) == [end: "clip.error.end_after_start"]
    assert errors(%{"start" => "1:00", "end" => "1:00"}) == [end: "clip.error.end_after_start"]
  end

  test "the order is not checked while a time is invalid" do
    assert errors(%{"start" => "2:7x", "end" => "1:00"}) == [start: "clip.error.time_format"]
    assert errors(%{"start" => "1:30", "end" => "1:0x"}) == [end: "clip.error.time_format"]
  end

  test "every error is reported at once" do
    assert errors(%{"url" => "nope", "start" => "2:7x", "end" => "9:9"}) |> Enum.sort() ==
             [
               end: "clip.error.time_format",
               start: "clip.error.time_format",
               url: "clip.error.link_not_recognized"
             ]
  end

  test "names are limited to 100 codepoints after trimming" do
    name = String.duplicate("é", 100)

    assert_ok(%{"name" => "  #{name}  "}, %{
      video_id: @id,
      start_seconds: nil,
      end_seconds: 60,
      name: name
    })

    assert errors(%{"name" => name <> "é"}) == [name: "clip.error.name_too_long"]
  end

  test "a whitespace-only name is no name" do
    assert_ok(%{"name" => "   "}, %{video_id: @id, start_seconds: nil, end_seconds: 60, name: nil})
  end

  describe "fix-it copy of the errors catalog" do
    @link %{
      "pt_BR" => "Não reconheci esse link. Cole o endereço completo de um vídeo do YouTube.",
      "en" => "That link wasn't recognized. Paste the full address of a YouTube video."
    }
    @time %{
      "pt_BR" => "Informe início e fim no formato minutos:segundos, por exemplo 2:15.",
      "en" => "Enter start and end as minutes:seconds, for example 2:15."
    }
    @order %{
      "pt_BR" => "O fim do trecho precisa vir depois do início.",
      "en" => "The clip's end has to come after its start."
    }

    defp message(locale, id) do
      Gettext.with_locale(FretmonkWeb.Gettext, locale, fn ->
        Gettext.dgettext(FretmonkWeb.Gettext, "errors", id)
      end)
    end

    for locale <- ["pt_BR", "en"] do
      test "#{locale}: link, time and order errors read as one fix-it sentence each" do
        locale = unquote(locale)

        for id <- ~w(clip.error.link_required clip.error.link_not_recognized) do
          assert message(locale, id) == @link[locale]
        end

        for id <- ~w(clip.error.time_format clip.error.time_too_long) do
          assert message(locale, id) == @time[locale]
        end

        assert message(locale, "clip.error.end_after_start") == @order[locale]
      end
    end
  end
end
