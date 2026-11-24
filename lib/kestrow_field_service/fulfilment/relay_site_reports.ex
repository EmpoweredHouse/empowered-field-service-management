defmodule KestrowFieldService.Fulfilment.RelaySiteReports do
  @moduledoc """
  `Orders`' `relay_site_reports`: a crew member's report from site, which `crew_booking` accepted
  from the person who signs in as them on a day of their booking, is recorded on the order, in
  the same transaction, as the order's lifecycle takes it.
  """

  use KestrowFieldService.Contracts.Orders, policy: :relay_site_reports

  @impl true
  def site_reported(%SiteReported{report: :on_site, order_id: order_id}),
    do: issue(%ReportOnSite{order_id: order_id})

  def site_reported(%SiteReported{report: :not_ready, order_id: order_id, problem: problem}),
    do: issue(%ReportSiteNotReady{order_id: order_id, problem: problem || :other})

  def site_reported(%SiteReported{report: :installed, order_id: order_id}),
    do: issue(%ReportInstalled{order_id: order_id})
end
