defmodule GuitarRitual.Accounts.Scope do
  @moduledoc """
  The caller of a context function: the signed-in user and the browser session
  they act through (data-model.md § 4). `nil` stands for a signed-out visitor.
  """
  alias GuitarRitual.Accounts.{User, UserSession}

  defstruct [:user, :session_id]

  @type t :: %__MODULE__{user: User.t(), session_id: Ecto.UUID.t()}

  @doc "Builds the scope of a session row whose `user` is loaded."
  def for_session(%UserSession{user: %User{} = user, id: session_id}),
    do: %__MODULE__{user: user, session_id: session_id}

  def for_session(nil), do: nil
end
