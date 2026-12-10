defmodule Fretmonk.Repo do
  use Ecto.Repo,
    otp_app: :fretmonk,
    adapter: Ecto.Adapters.Postgres
end
