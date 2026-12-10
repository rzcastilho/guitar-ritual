defmodule FretmonkWeb.Gettext do
  @moduledoc """
  Text catalog backend (FR-010). Every text shown to users is a semantic key
  (`"menu.plan"`) translated in `priv/gettext/pt_BR/LC_MESSAGES/*.po`.

  Domains: `default` for screens, `errors` for error screens and messages.
  Plural forms: `nplurals=2; plural=(n > 1)`; interpolation: `%{name}`.

      use Gettext, backend: FretmonkWeb.Gettext

      gettext("menu.plan")
      dgettext("errors", "errors.not_found.heading")
  """
  use Gettext.Backend,
    otp_app: :fretmonk,
    default_locale: "pt_BR",
    locales: ~w(en pt_BR)
end
