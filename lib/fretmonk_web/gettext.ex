defmodule FretmonkWeb.Gettext do
  @moduledoc """
  Text catalog backend (FR-010). Every text shown to users is a semantic key
  (`"menu.plan"`) translated in `priv/gettext/<locale>/LC_MESSAGES/*.po`, one
  directory per configured language (`Fretmonk.Languages`).

  Domains: `default` for screens, `errors` for error screens and messages.
  Plural forms: `nplurals=2; plural=(n > 1)`; interpolation: `%{name}`.

  A key missing from the active language falls back to the source language
  (`pt_BR`), so a raw key or blank text is never shown.

      use Gettext, backend: FretmonkWeb.Gettext

      gettext("menu.plan")
      dgettext("errors", "errors.not_found.heading")
  """
  use Gettext.Backend, otp_app: :fretmonk, default_locale: "pt_BR"

  @source_locale "pt_BR"
  @pseudo_locale "qps-ploc"
  @test_routes Application.compile_env(:fretmonk, :test_routes, false)

  @impl Gettext.Backend
  def handle_missing_translation(@source_locale, _domain, _msgctxt, msgid, bindings) do
    {:default, interpolate!(msgid, bindings)}
  end

  def handle_missing_translation(locale, domain, msgctxt, msgid, bindings) do
    if @test_routes and locale == @pseudo_locale do
      {_, text} = lgettext(@source_locale, domain, msgctxt, msgid, bindings)
      {:ok, pseudo(text)}
    else
      handle_other_locale(locale, domain, msgctxt, msgid, bindings)
    end
  end

  defp handle_other_locale(locale, domain, msgctxt, msgid, bindings) do
    if configured?(locale),
      do: lgettext(@source_locale, domain, msgctxt, msgid, bindings),
      else: {:default, interpolate!(msgid, bindings)}
  end

  @impl Gettext.Backend
  def handle_missing_plural_translation(
        @source_locale,
        _domain,
        _msgctxt,
        msgid,
        msgid_plural,
        n,
        bindings
      ) do
    string = if n == 1, do: msgid, else: msgid_plural
    {:default, interpolate!(string, Map.put(bindings, :count, n))}
  end

  def handle_missing_plural_translation(
        locale,
        domain,
        msgctxt,
        msgid,
        msgid_plural,
        n,
        bindings
      ) do
    if @test_routes and locale == @pseudo_locale do
      {_, text} = lngettext(@source_locale, domain, msgctxt, msgid, msgid_plural, n, bindings)
      {:ok, pseudo(text)}
    else
      handle_other_plural(locale, domain, msgctxt, msgid, msgid_plural, n, bindings)
    end
  end

  defp handle_other_plural(locale, domain, msgctxt, msgid, msgid_plural, n, bindings) do
    if configured?(locale),
      do: lngettext(@source_locale, domain, msgctxt, msgid, msgid_plural, n, bindings),
      else:
        {:default,
         interpolate!(if(n == 1, do: msgid, else: msgid_plural), Map.put(bindings, :count, n))}
  end

  # Only a configured language falls back to the source text; a locale outside the list
  # (the test pseudo-locale) shows msgids, which is what exposes hard-coded text.
  defp configured?(locale), do: Enum.any?(Fretmonk.Languages.all(), &(&1.gettext == locale))

  # Test builds only (`qps-ploc`): the pt_BR text with look-alike letters, padded to at least
  # 140% of its length and wrapped in ⟦ ⟧, so layout specs see longer text in a new language.
  # Interpolated values are part of `text` already, so only plain letters are rewritten.
  @look_alikes Map.new(
                 Enum.zip(
                   String.graphemes("aeiouyAEIOUYcnCNsS"),
                   String.graphemes("àéîõüýÀÉÎÕÜÝçñÇÑšŠ")
                 )
               )

  @doc false
  def pseudo(text) do
    body = text |> String.graphemes() |> Enum.map_join(&Map.get(@look_alikes, &1, &1))
    padding = max(ceil(1.4 * String.length(text)) - String.length(body), 0)
    "⟦" <> body <> pad(padding) <> "⟧"
  end

  # Words of "~" apart, so a long text wraps at spaces the way real translations do.
  defp pad(length) do
    Enum.map_join(0..(length - 1)//1, fn i ->
      if rem(i, 3) == 0 and i > 0 and i < length - 1, do: " ", else: "~"
    end)
  end

  defp interpolate!(string, bindings) do
    case Gettext.Interpolation.Default.runtime_interpolate(string, bindings) do
      {:ok, interpolated} -> interpolated
      {:missing_bindings, incomplete, _missing} -> incomplete
    end
  end
end
