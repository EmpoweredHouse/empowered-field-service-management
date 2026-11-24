defmodule KestrowFieldServiceWeb.History do
  @moduledoc """
  An order's history as the pages tell it: each fact in one sentence with who acted ("Booked
  Kasia Nowak and Sam Okafor for Tue 1 – Thu 3 Dec." · "Rachel Hirst · planner"), the crew's
  bookings and releases of one moment told together, a kit's lines told as its start and its
  end; and each stage of the order, planned against reached, with its note.
  """

  alias KestrowFieldServiceWeb.{Format, Orders}

  @site [:crew_on_site, :site_not_ready, :installed]
  @kit_marks [:kit_line_in_stock, :kit_line_ordered, :kit_line_received]

  @doc "The feed, newest first: `%{at, what, who, site?, mark}` for each fact told."
  @spec feed(map()) :: [map()]
  def feed(%{history: history, order: order, names: names, kit: kit}) do
    first_mark = Enum.find(history, &(&1.fact in @kit_marks))

    history
    |> Enum.reject(
      &(&1.fact in [:numbered, :kit_line_opened] or (&1.fact in @kit_marks and &1 != first_mark))
    )
    |> Enum.sort_by(& &1.occurred_at, DateTime)
    |> Enum.chunk_by(&{&1.fact, &1.actor_subject, minute(&1.occurred_at), &1.window_from})
    |> Enum.map(&entry(&1, order, names, kit, history))
    |> Enum.reverse()
  end

  # The crew's bookings of one moment are told together: those of the same minute.
  defp minute(%DateTime{} = at), do: %{at | second: 0, microsecond: {0, 0}}

  @doc "Whether a fact came from site."
  @spec site?(atom()) :: boolean()
  def site?(fact), do: fact in @site

  defp entry([fact | _] = facts, order, names, kit, history) do
    %{
      at: fact.occurred_at,
      what: what(fact.fact, facts, order, kit, history),
      who: who(fact, order, names),
      site?: site?(fact.fact),
      mark: mark(fact)
    }
  end

  defp what(:received, _facts, %{quote_reference: nil}, _kit, _history),
    do: "Taken in as a direct order, with no Sales quote."

  defp what(:received, _facts, order, _kit, _history),
    do: "Handed over by Sales from quote #{order.quote_reference}."

  defp what(:window_proposed, [f | _], _order, _kit, _history),
    do: "Proposed #{Format.range(f.window_from, f.window_to)} to the customer."

  defp what(:window_confirmed, [f | _], order, _kit, _history) do
    inside? =
      Date.compare(f.window_from, order.requested_from) != :lt and
        Date.compare(f.window_to, order.requested_to) != :gt

    "Confirmed #{Format.range(f.window_from, f.window_to)}#{if inside?, do: ", inside the dates asked for", else: ""}."
  end

  defp what(:window_rescheduled, [f | _], _order, _kit, _history),
    do:
      "Rescheduled to #{Format.range(f.window_from, f.window_to)}. Reason: #{reason(f.reschedule_reason)}."

  defp what(:window_opened, _facts, _order, _kit, _history), do: "Window opened."
  defp what(:crew_on_site, _facts, _order, _kit, _history), do: "Crew on site."

  defp what(:site_not_ready, [f | _], _order, _kit, _history),
    do: "Site not ready: #{problem(f.site_problem)}."

  defp what(:installed, _facts, _order, _kit, _history), do: "Installed."

  defp what(:installer_assigned, [f | _] = facts, _order, _kit, _history),
    do: "Booked #{names(facts)} for #{Format.range(f.window_from, f.window_to)}."

  defp what(:installer_released, [f | _] = facts, _order, _kit, _history) do
    why = if f.release_reason == :window_rescheduled, do: ", as the window moved", else: ""
    "Released #{names(facts)}#{why}."
  end

  defp what(:kit_complete, _facts, _order, kit, history) do
    last = history |> Enum.filter(&(&1.fact in @kit_marks)) |> List.last()

    case last && Enum.find(kit, &(&1.sku == last.sku)) do
      %{status: :received} = line ->
        "Kit complete: the #{Orders.line_name(line) |> Orders.in_sentence()} arrived."

      _other ->
        "Kit complete."
    end
  end

  defp what(fact, _facts, _order, _kit, _history) when fact in @kit_marks, do: "Kitting started."
  defp what(fact, _facts, _order, _kit, _history), do: Phoenix.Naming.humanize(fact) <> "."

  defp names(facts),
    do: facts |> Enum.map(& &1.installer_name) |> Enum.uniq() |> Format.and_list()

  # Who acted, by the person's name where the log keeps their subject and the directory knows
  # it, and by the role the fact is a step of where it does not (the sample data's facts).
  defp who(%{actor_role: :field_service}, _order, _names), do: "Field service, automatically"

  # The seed stands in for field service's own reactions: a window opened, a crew released
  # because its window moved.
  defp who(%{actor_role: role, fact: :window_opened}, _order, _names)
       when role in [nil, :sample_data],
       do: "Field service, automatically"

  defp who(
         %{actor_role: role, fact: :installer_released, release_reason: :window_rescheduled},
         _order,
         _names
       )
       when role in [nil, :sample_data],
       do: "Field service, automatically"

  defp who(fact, order, names) do
    role = role(fact, order)

    name =
      Map.get(fact, :actor_name) || (fact.actor_subject && Map.get(names, fact.actor_subject))

    case {name, role} do
      {nil, "Sales"} -> "Sales"
      {nil, role} -> String.capitalize(role)
      {name, "Sales"} -> "#{name} · Sales"
      {name, role} -> "#{name} · #{role}"
    end
  end

  defp role(%{actor_role: role, fact: fact}, order) when role in [nil, :sample_data],
    do: role_of(fact, order)

  defp role(%{actor_role: :installer}, _order), do: "installer, on site"
  defp role(%{actor_role: :sales_coordinator}, _order), do: "Sales"
  defp role(%{actor_role: role}, _order), do: Atom.to_string(role)

  defp role_of(:received, %{quote_reference: nil}), do: "planner"
  defp role_of(:received, _order), do: "Sales"
  defp role_of(fact, _order) when fact in @site, do: "installer, on site"
  defp role_of(fact, _order) when fact in @kit_marks or fact == :kit_complete, do: "warehouse"
  defp role_of(_fact, _order), do: "planner"

  defp mark(%{fact: :site_not_ready}), do: :error
  defp mark(%{fact: fact}) when fact in [:crew_on_site, :installed], do: :accent
  defp mark(%{actor_role: :field_service}), do: :ring

  defp mark(%{fact: fact}) when fact in [:window_opened, :received, :installer_released],
    do: :ring

  defp mark(_fact), do: :ink

  @doc "Site not ready's problem, in words."
  @spec problem(atom() | nil) :: String.t()
  def problem(:no_access), do: "no access to the site"
  def problem(:openings_not_ready), do: "the openings are not ready"
  def problem(:other_trades_on_site), do: "other trades are still working"
  def problem(:no_power), do: "no power on site"
  def problem(_other), do: "something else"

  @doc "Why a window was rescheduled, in words."
  @spec reason(atom() | nil) :: String.t()
  def reason(:site_not_ready), do: "site not ready"
  def reason(:customer_request), do: "the customer's request"
  def reason(:crew_unavailable), do: "crew unavailable"
  def reason(:parts_late), do: "parts late"
  def reason(_other), do: "not given"

  @doc """
  The seven stages for the strip: each one's name, the day it was reached or is planned, the plan
  it replaced, its note, and whether it is reached, the stage now, or still ahead.
  """
  @spec stages(map()) :: [map()]
  def stages(%{stages: stages, order: order, history: history}) do
    stages = Enum.map(stages, &moved_arrival/1)

    now_position =
      stages |> Enum.filter(& &1.reached_at) |> Enum.map(& &1.position) |> Enum.max(fn -> 0 end)

    for stage <- stages do
      state =
        cond do
          stage.position == now_position -> :now
          stage.reached_at -> :reached
          true -> :next
        end

      %{
        stage: stage.stage,
        name: name(stage.stage),
        state: state,
        position: stage.position,
        date: date(stage, history),
        was:
          if(!stage.reached_at && stage.previous_planned_at,
            do: Format.day(planned_day(stage.stage, stage.previous_planned_at))
          ),
        note: note(stage, order, history, stages)
      }
    end
  end

  @doc """
  The stage as it stands for the window in force: a crew's arrival for a window that moved
  (reached before the plan now in force) is the plan replaced, not the stage reached.
  """
  @spec moved_arrival(map()) :: map()
  def moved_arrival(
        %{stage: :on_site, reached_at: %DateTime{} = at, planned_at: %DateTime{} = planned} =
          stage
      ) do
    if DateTime.compare(at, planned) == :lt, do: %{stage | reached_at: nil}, else: stage
  end

  def moved_arrival(stage), do: stage

  @doc "A stage's name."
  @spec name(atom()) :: String.t()
  def name(:received), do: "Received"
  def name(:window_confirmed), do: "Window confirmed"
  def name(:kitting), do: "Kitting"
  def name(:kitted), do: "Kitted"
  def name(:scheduled), do: "Scheduled"
  def name(:on_site), do: "On site"
  def name(:installed), do: "Installed"

  @doc """
  The day a stage is planned for: the day `planned_at` names, but for installed, planned "by" a
  window's last day, which the timeline keeps as the midnight that ends it.
  """
  @spec planned_day(atom(), DateTime.t()) :: Date.t()
  def planned_day(stage, %DateTime{} = at), do: planned_on(stage, Format.local(at))

  # The midnight in London that ends a window's last day is that day's.
  defp planned_on(:installed, %NaiveDateTime{hour: 0, minute: 0, second: 0} = local),
    do: Date.add(NaiveDateTime.to_date(local), -1)

  defp planned_on(_stage, local), do: NaiveDateTime.to_date(local)

  defp date(%{reached_at: %DateTime{} = at, stage: stage}, _history)
       when stage in [:received, :window_confirmed], do: Format.stamp(at)

  # A crew booked again is reached when it was booked last.
  defp date(%{reached_at: %DateTime{} = at, stage: :scheduled}, history) do
    case history |> Enum.filter(&(&1.fact == :installer_assigned)) |> List.last() do
      nil -> Format.day(Format.local_day(at))
      last -> Format.day(Format.local_day(last.occurred_at))
    end
  end

  defp date(%{reached_at: %DateTime{} = at}, _history), do: Format.day(Format.local_day(at))

  defp date(%{planned_at: %DateTime{} = at, stage: stage}, _history),
    do: "planned #{Format.day(planned_day(stage, at))}"

  defp date(_stage, _history), do: "Not planned yet"

  defp note(%{stage: :received}, %{quote_reference: nil}, _history, _stages), do: "direct order"
  defp note(%{stage: :received}, _order, _history, _stages), do: "from Sales"

  defp note(%{stage: :window_confirmed, reached_at: %DateTime{} = at}, order, _history, _stages),
    do: "answered in #{Format.between(order.received_at, at)}"

  defp note(%{stage: :kitting, reached_at: %DateTime{}}, _order, _history, _stages),
    do: "warehouse started"

  # Kitted on another day than the plan says the plan, the first one where it moved.
  defp note(%{stage: :kitted, reached_at: %DateTime{} = at} = stage, _order, _history, _stages) do
    plan = stage.previous_planned_at || stage.planned_at
    day = plan && Format.local_day(plan)
    if day == nil or day == Format.local_day(at), do: "", else: "planned #{Format.day(day)}"
  end

  defp note(%{stage: :scheduled, reached_at: %DateTime{}}, _order, history, _stages) do
    if Enum.any?(history, &(&1.fact == :installer_released)),
      do: "crew booked again",
      else: "crew booked"
  end

  defp note(%{stage: :on_site, reached_at: nil}, _order, history, _stages) do
    if Enum.any?(history, &(&1.fact == :site_not_ready)), do: " · not ready", else: ""
  end

  defp note(_stage, _order, _history, _stages), do: ""
end
