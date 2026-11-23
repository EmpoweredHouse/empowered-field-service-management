defmodule KestrowFieldService.Workforce.InstallersQuery do
  @moduledoc "`Workforce`'s `installers` query: the roster, by name."

  use KestrowFieldService.Contracts.Workforce, query: :installers

  import Ecto.Query

  @impl true
  def installers(%Installers{}, _ctx),
    do: EhOsContract.Config.fetch!(:repo).all(from(r in Row, order_by: [r.name, r.installer_id]))
end

defmodule KestrowFieldService.Workforce.ExpiringQualificationsQuery do
  @moduledoc """
  `Workforce`'s `expiring_qualifications` query: the installers holding a qualification still
  valid on `as_of` (today, unless given) that expires within `within_days` (30, unless given).
  """

  use KestrowFieldService.Contracts.Workforce, query: :expiring_qualifications

  import Ecto.Query

  alias KestrowFieldService.Clock

  @default_days 30

  @impl true
  def expiring_qualifications(%ExpiringQualifications{} = params, _ctx) do
    from = params.as_of || Clock.current().today()
    until = Date.add(from, params.within_days || @default_days)

    from(r in Row, order_by: [r.name, r.installer_id])
    |> EhOsContract.Config.fetch!(:repo).all()
    |> Enum.filter(fn row ->
      Enum.any?(row.qualifications, &between?(&1.valid_until, from, until))
    end)
  end

  defp between?(day, from, until),
    do: Date.compare(day, from) != :lt and Date.compare(day, until) != :gt
end
