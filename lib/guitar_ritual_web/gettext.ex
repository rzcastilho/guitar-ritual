defmodule GuitarRitualWeb.Gettext do
  @moduledoc """
  Text catalog backend (FR-010). Every text shown to users is a semantic key
  (`"menu.plan"`) translated in `priv/gettext/pt_BR/LC_MESSAGES/*.po`.

  Domains: `default` for screens, `errors` for error screens and messages.
  Plural forms: `nplurals=2; plural=(n > 1)`; interpolation: `%{name}`.

      use Gettext, backend: GuitarRitualWeb.Gettext

      gettext("menu.plan")
      dgettext("errors", "errors.not_found.heading")
  """
  use Gettext.Backend,
    otp_app: :guitar_ritual,
    default_locale: "pt_BR",
    locales: ~w(en pt_BR)
end
