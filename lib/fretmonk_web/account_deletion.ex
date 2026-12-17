defmodule FretmonkWeb.AccountDeletion do
  @moduledoc """
  The confirmation word of the account deletion screen (feature 036, FR-005), and the marker
  that shows the "account deleted" notice on the sign-in page (FR-008, FR-016).

  The word is the gettext value of `account.delete.confirm_word` in the account's language.
  Only that language's word arms the deletion.

  The marker travels in the address, not in the session: every tab shares the session cookie, so
  a second tab could show the notice too. It is signed, short-lived and holds only the language.
  """

  use Gettext, backend: FretmonkWeb.Gettext

  alias Fretmonk.Languages
  alias FretmonkWeb.Endpoint

  @notice_salt "account deleted notice"
  # Long enough for a slow device to discard its data before it opens the sign-in page.
  @notice_max_age 300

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

  @doc "The marker for the tab that deleted an account whose language was `code`."
  @spec sign_notice(String.t()) :: String.t()
  def sign_notice(code), do: Phoenix.Token.sign(Endpoint, @notice_salt, code)

  @doc "The language in a marker from `sign_notice/1`; `nil` when it is absent, invalid or expired."
  @spec notice_language(term()) :: String.t() | nil
  def notice_language(marker) when is_binary(marker) do
    case Phoenix.Token.verify(Endpoint, @notice_salt, marker, max_age: @notice_max_age) do
      {:ok, code} -> if Languages.supported?(code), do: code
      {:error, _} -> nil
    end
  end

  def notice_language(_marker), do: nil
end
