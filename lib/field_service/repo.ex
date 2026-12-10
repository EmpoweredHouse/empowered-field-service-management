defmodule FieldService.Repo do
  use Ecto.Repo,
    otp_app: :field_service,
    adapter: Ecto.Adapters.Postgres

  use Boundary
end
