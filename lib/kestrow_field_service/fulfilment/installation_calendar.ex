defmodule KestrowFieldService.Fulfilment.InstallationCalendar do
  @moduledoc """
  The working days of an installation, as `Orders`' domain service `installation_calendar`
  declares them. Its callers go through
  `KestrowFieldService.Contracts.Orders.DomainServices.InstallationCalendar`, which holds the
  arguments and results to their types.

  The bank holidays are England's for 2026 to 2028, as GOV.UK publishes them. After the last
  listed day every weekday counts as a working day, and an estimate reaches 366 days past the
  later of its lead time and the requested date: so the next year is added here before a request
  can reach it.
  """

  use KestrowFieldService.Contracts.Orders, domain_service: :installation_calendar

  @bank_holidays MapSet.new([
                   ~D[2026-01-01],
                   ~D[2026-04-03],
                   ~D[2026-04-06],
                   ~D[2026-05-04],
                   ~D[2026-05-25],
                   ~D[2026-08-31],
                   ~D[2026-12-25],
                   ~D[2026-12-28],
                   ~D[2027-01-01],
                   ~D[2027-03-26],
                   ~D[2027-03-29],
                   ~D[2027-05-03],
                   ~D[2027-05-31],
                   ~D[2027-08-30],
                   ~D[2027-12-27],
                   ~D[2027-12-28],
                   ~D[2028-01-03],
                   ~D[2028-04-14],
                   ~D[2028-04-17],
                   ~D[2028-05-01],
                   ~D[2028-05-29],
                   ~D[2028-08-28],
                   ~D[2028-12-25],
                   ~D[2028-12-26]
                 ])

  # Two installers, eight hours each.
  @crew_hours_a_day 16

  @impl true
  def crew_days(install_hours) when install_hours <= 0, do: 1
  def crew_days(install_hours), do: div(install_hours + @crew_hours_a_day - 1, @crew_hours_a_day)

  @impl true
  def working_day(day),
    do: Date.day_of_week(day) <= 5 and not MapSet.member?(@bank_holidays, day)
end
