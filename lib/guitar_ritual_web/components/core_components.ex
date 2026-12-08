defmodule GuitarRitualWeb.CoreComponents do
  @moduledoc """
  Shared UI components. Kept deliberately small: the skeleton has no forms, so
  only the icon helper and error translation exist. Add components here when a
  feature needs them, styled with the tokens in `assets/css/app.css`.
  """
  use Phoenix.Component

  @doc """
  Renders a [Heroicon](https://heroicons.com).

  ## Examples

      <.icon name="hero-x-mark" class="size-5" />
  """
  attr :name, :string, required: true
  attr :class, :any, default: "size-4"

  def icon(%{name: "hero-" <> _} = assigns) do
    ~H"""
    <span class={[@name, @class]} aria-hidden="true" />
    """
  end

  @doc """
  Translates an error message using the `errors` domain.
  """
  def translate_error({msg, opts}) do
    if count = opts[:count] do
      Gettext.dngettext(GuitarRitualWeb.Gettext, "errors", msg, msg, count, opts)
    else
      Gettext.dgettext(GuitarRitualWeb.Gettext, "errors", msg, opts)
    end
  end

  @doc """
  Translates the errors for a field from a keyword list of errors.
  """
  def translate_errors(errors, field) when is_list(errors) do
    for {^field, {msg, opts}} <- errors, do: translate_error({msg, opts})
  end
end
