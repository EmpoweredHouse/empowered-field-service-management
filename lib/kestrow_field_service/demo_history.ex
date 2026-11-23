defmodule KestrowFieldService.DemoHistory do
  @moduledoc """
  The twelve weeks before the log began, as the UI design's demo data has them (w/c 31 August to
  w/c 16 November 2026): a fixture of the pages, never facts of the log (docs/planning.md, "No
  imported history"). A page uses a week of it only where the log holds nothing yet, for a week
  before the first order the board knows, and labels what it draws from it as demo data.

  Each week: orders answered and how many within four hours, windows ended and how many
  installed within them, starts and how many had the kit ready, visits to a site not ready and
  the crew-days lost, and the share of the roster's hours booked.
  """

  @first ~D[2026-08-31]

  # answered, within 4 h; windows, installed in them; starts, kit ready; visits, crew-days lost;
  # booked share
  @weeks [
    {{4, 4}, {4, 4}, {4, 4}, {0, 0}, 68},
    {{5, 5}, {4, 4}, {4, 4}, {0, 0}, 74},
    {{4, 4}, {5, 5}, {5, 5}, {0, 0}, 79},
    {{6, 5}, {4, 3}, {4, 4}, {1, 1}, 83},
    {{4, 4}, {4, 4}, {4, 4}, {0, 0}, 81},
    {{5, 5}, {4, 4}, {4, 4}, {0, 0}, 77},
    {{4, 4}, {4, 3}, {4, 3}, {0, 0}, 86},
    {{4, 4}, {4, 4}, {4, 4}, {1, 2}, 88},
    {{4, 4}, {4, 4}, {4, 4}, {0, 0}, 72},
    {{5, 4}, {4, 3}, {4, 4}, {0, 0}, 84},
    {{5, 5}, {4, 4}, {4, 3}, {0, 0}, 87},
    {{4, 4}, {4, 3}, {4, 3}, {1, 1}, 79}
  ]

  @typedoc "One week of the fixture."
  @type week :: %{
          week_of: Date.t(),
          answered: non_neg_integer(),
          answered_within: non_neg_integer(),
          windows: non_neg_integer(),
          installed_within: non_neg_integer(),
          starts: non_neg_integer(),
          kit_ready: non_neg_integer(),
          site_not_ready: non_neg_integer(),
          crew_days_lost: non_neg_integer(),
          booked_share: number()
        }

  @doc "The fixture's week starting `monday`, or nil for a week it does not have."
  @spec week(Date.t()) :: week() | nil
  def week(%Date{} = monday) do
    index = div(Date.diff(monday, @first), 7)

    if Date.diff(monday, @first) >= 0 and rem(Date.diff(monday, @first), 7) == 0 and
         index < length(@weeks) do
      to_week(Date.add(@first, index * 7), Enum.at(@weeks, index))
    end
  end

  @doc "Why four rescheduled windows of the fixture were rescheduled."
  @spec reschedule_reasons() :: %{atom() => non_neg_integer()}
  def reschedule_reasons, do: %{site_not_ready: 2, parts_late: 1, customer_request: 1}

  defp to_week(
         monday,
         {{answered, within}, {windows, installed}, {starts, ready}, {visits, lost}, share}
       ) do
    %{
      week_of: monday,
      answered: answered,
      answered_within: within,
      windows: windows,
      installed_within: installed,
      starts: starts,
      kit_ready: ready,
      site_not_ready: visits,
      crew_days_lost: lost,
      booked_share: share
    }
  end
end
