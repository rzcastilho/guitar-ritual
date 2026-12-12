defmodule FretmonkWeb.AccountDeletion do
  @moduledoc """
  The confirmation word of the account deletion screen (feature 036, FR-005).

  The word is the gettext value of `account.delete.confirm_word` in the account's language.
  Only that language's word arms the deletion.
  """

  use Gettext, backend: FretmonkWeb.Gettext

  alias Fretmonk.Languages

  @doc "The confirmation word for the language `code` (the default language when unsupported)."
  @spec confirmation_word(String.t()) :: String.t()
  def confirmation_word(code) do
    code = if Languages.supported?(code), do: code, else: Languages.default()

    Gettext.with_locale(FretmonkWeb.Gettext, Languages.gettext_locale(code), fn ->
      gettext("account.delete.confirm_word")
    end)
  end

  @doc "Whether `typed` equals the word of the language `code`, ignoring surrounding space and case."
  @spec confirmation_matches?(term(), String.t()) :: boolean()
  def confirmation_matches?(typed, code) when is_binary(typed) do
    typed = String.trim(typed)

    typed != "" and String.downcase(typed) == String.downcase(confirmation_word(code))
  end

  def confirmation_matches?(_typed, _code), do: false
end
