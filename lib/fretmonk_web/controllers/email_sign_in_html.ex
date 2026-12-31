defmodule FretmonkWeb.EmailSignInHTML do
  @moduledoc """
  Screens of the email sign-in flow: "check your email" and the pages of an opened link
  (spec 066, contracts/http-routes.md).
  """
  use FretmonkWeb, :html

  import FretmonkWeb.StateComponents, only: [notice: 1]

  embed_templates "email_sign_in_html/*"

  @doc """
  The refusal of a limit, in minutes or seconds (FR-026); the same words for every address.
  `wait` is what `EmailSignIn.wait_text_parts/1` returns.
  """
  def throttled_text({:minutes, count}),
    do:
      ngettext(
        "sign_in.email.throttled.minutes.one",
        "sign_in.email.throttled.minutes.other",
        count,
        count: count
      )

  def throttled_text({:seconds, count}),
    do:
      ngettext(
        "sign_in.email.throttled.seconds.one",
        "sign_in.email.throttled.seconds.other",
        count,
        count: count
      )
end
