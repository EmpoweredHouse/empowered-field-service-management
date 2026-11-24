defmodule KestrowFieldService.Workforce.InstallersQuery do
  @moduledoc """
  `Workforce`'s `installers` query: the roster by name, at most `limit` installers (200, and never
  more), after the installer `after` names. An `after` the roster does not hold answers nothing,
  so a reader paging through never starts again from the top.
  """

  use KestrowFieldService.Contracts.Workforce, query: :installers

  import Ecto.Query

  @page 200

  @impl true
  def installers(%Installers{} = params, _ctx) do
    limit = params.limit |> Kernel.||(@page) |> min(@page) |> max(1)
    query = from(r in Row, order_by: [r.name, r.installer_id], limit: ^limit)
    page(query, params.after)
  end

  defp page(query, nil), do: repo().all(query)

  defp page(query, after_id) do
    case repo().get(Row, after_id) do
      nil ->
        []

      last ->
        query
        |> where(
          [r],
          r.name > ^last.name or (r.name == ^last.name and r.installer_id > ^last.installer_id)
        )
        |> repo().all()
    end
  end

  defp repo, do: EhOsContract.Config.fetch!(:repo)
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
