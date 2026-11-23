defmodule KestrowFieldService.Repo do
  use Ecto.Repo,
    otp_app: :kestrow_field_service,
    adapter: Ecto.Adapters.Postgres

  use Boundary
end
