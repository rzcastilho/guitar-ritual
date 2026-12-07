defmodule GuitarRitual.Repo do
  use Ecto.Repo,
    otp_app: :guitar_ritual,
    adapter: Ecto.Adapters.Postgres
end
