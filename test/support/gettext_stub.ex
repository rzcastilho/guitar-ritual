defmodule GuitarRitual.GettextStub do
  @moduledoc """
  Test-only Gettext backend with an `en` stub catalog next to `pt_BR`, used to
  exercise plural rules and interpolation without shipping a second language.
  """
  use Gettext.Backend,
    otp_app: :guitar_ritual,
    priv: "test/support/gettext_stub",
    default_locale: "pt_BR",
    locales: ~w(en pt_BR)
end
