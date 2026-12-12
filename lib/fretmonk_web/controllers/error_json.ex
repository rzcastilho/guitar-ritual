defmodule FretmonkWeb.ErrorJSON do
  @moduledoc """
  JSON error rendering for machine-facing routes (`/practice/facts`, e.g. a CSRF mismatch).

  The body carries only the HTTP status message, never error details.
  """

  def render("400.json", %{reason: %Plug.Parsers.ParseError{}}), do: %{error: "malformed_json"}

  def render("413.json", %{reason: %Plug.Parsers.RequestTooLargeError{}}) do
    %{
      error: "body_too_large",
      limit_bytes: 1_000_000,
      message: "request body exceeds 1,000,000 bytes; split the file into smaller requests"
    }
  end

  def render(template, _assigns) do
    %{status: Phoenix.Controller.status_message_from_template(template)}
  end
end
