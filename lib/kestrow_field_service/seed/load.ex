defmodule KestrowFieldService.Seed.Load do
  @moduledoc """
  Loads the story's data (`KestrowFieldService.Seed.Story`) into a running installation of this
  application through `/api`, as the people who send each step, in the story's order: what the
  seed records in an ephemeral environment, for an environment the seed never runs in.
  `mix kestrow_field_service.load` runs it; docs/demo-data.md says how, and with whose
  credentials.

  - **Each step is sent as its person**, with the credential `tokens` holds for them, under an
    idempotency key made from the step's key, so a load run again, or one stopped halfway and
    started again, adds only what is missing.
  - **A step a reaction takes** (`by: :reaction`: a kit opened, a window opened, a rescheduled
    crew released) is never sent: the installation's own reaction takes it, and the load waits
    until the planner can read it before the next step.
  - **The installation stamps the time it runs**, unlike the seed, which stamps the story's: the
    facts are the seed's, their times are today's. So the load cannot replay the story after its
    dates: a window that starts before the day it is sent, or a requested window already over, is
    refused (`window_not_in_the_past`, `requested_window_not_over`), and so is a report from site
    off its installer's booking days (`reported_on_a_day_of_the_booking`), as any person's would
    be. Its test sends each step at its story time (`around:`); the demo's data comes from the
    seed (docs/demo-data.md).
  - **An installer is linked to whoever the load has a credential for in their place**, the
    subject that credential names, so the reports from site it sends as them are theirs; one it
    has none for keeps the story's person.
  - It logs each step's key and outcome, never a command's fields.
  """

  alias KestrowFieldService.Contracts.Kitting.Commands.OpenKitLine
  alias KestrowFieldService.Contracts.Workforce.Commands.LinkPerson

  alias KestrowFieldService.Contracts.Orders.Commands.{
    OpenWindow,
    RebookInstaller,
    ReleaseInstaller
  }

  alias KestrowFieldService.Seed.{Step, Story}

  @domain "kestrow-field-service"

  # Refusals that mean a step's fact is there already, under a key of its own.
  @already ["numbers_start_once", "line_opened_once"]

  @typedoc "What happened to a step: sent and recorded, there already, or taken by a reaction."
  @type outcome :: :added | :already | :awaited

  @doc """
  Sends `steps` (the `:small` telling unless given) through `req`, a `Req.Request` whose `base_url`
  is the installation's address. `tokens` maps each person's key in `Story.people/0` to a
  credential, or to a function that makes one when it is needed; `settle` runs before each look for a reaction's work (`Process.sleep/1` by
  default), and `wait` is how many looks it takes before giving up (600). `log` is called with
  each step's line. Raises on the first step refused for a reason other than its fact being
  there already, naming the step and the rule.
  `around` wraps each send, and each look for a reaction's work, `fn step, send -> send.() end`
  by default; a test in the same process runs them at the story's time with
  `EhOsContract.Clock.at/2`, so a timer fires as it would have then.
  """
  @spec run(keyword()) :: [{String.t(), outcome()}]
  def run(opts) do
    steps = Keyword.get_lazy(opts, :steps, fn -> Story.steps(:small) end)

    context = %{
      req: Keyword.fetch!(opts, :req),
      tokens: Keyword.fetch!(opts, :tokens),
      settle: Keyword.get(opts, :settle, fn -> Process.sleep(500) end),
      wait: Keyword.get(opts, :wait, 600),
      log: Keyword.get(opts, :log, fn _line -> :ok end),
      around: Keyword.get(opts, :around, fn _step, send -> send.() end)
    }

    missing = missing_people(steps, context.tokens)
    if missing != [], do: raise("no credential for #{Enum.join(missing, ", ")}")

    for step <- steps do
      outcome = send_step(step, context)
      context.log.("#{step.key}  #{step.by}  #{outcome}")
      {step.key, outcome}
    end
  end

  @doc """
  The people the steps need a credential for: those who send one, and the planner, who reads
  what the reactions did.
  """
  @spec people_needed([Step.t()]) :: [atom()]
  def people_needed(steps) do
    sent = for %Step{by: by} <- steps, by != :reaction, uniq: true, do: by
    Enum.uniq(sent ++ [:rachel])
  end

  defp missing_people(steps, tokens) do
    for key <- people_needed(steps), not is_map_key(tokens, key), do: Atom.to_string(key)
  end

  defp send_step(%Step{by: :reaction} = step, context), do: await(step, context, context.wait)

  defp send_step(%Step{} = step, context) do
    response = context.around.(step, fn -> post(step, context) end)
    outcome(response, step)
  end

  defp post(step, context) do
    Req.post!(context.req,
      url: "/api/commands/#{capability(step.command)}",
      json: body(as_sent(step.command, context)),
      headers: [
        {"authorization", "Bearer " <> bearer(context, step.by)},
        {"idempotency-key", idempotency_key(step.key)}
      ],
      retry: false
    )
  end

  defp outcome(%Req.Response{status: 200, body: %{"duplicate" => true}}, _step), do: :already
  defp outcome(%Req.Response{status: 200}, _step), do: :added

  defp outcome(%Req.Response{status: 422, body: %{"rejected" => rule}}, step) do
    if rule in @already, do: :already, else: raise("#{step.key} was refused: #{rule}")
  end

  # A 422's `invalid` names fields and reasons, never their values.
  defp outcome(%Req.Response{status: 422, body: %{"invalid" => invalid}}, step),
    do: raise("#{step.key} did not fit: #{inspect(invalid)}")

  defp outcome(%Req.Response{status: status}, step),
    do: raise("#{step.key} answered #{status}")

  # A reaction's step: the planner looks until it is done.
  defp await(step, _context, 0), do: raise("#{step.key}: no reaction took it in time")

  defp await(step, context, looks) do
    context.around.(step, context.settle)
    if done?(step.command, context), do: :awaited, else: await(step, context, looks - 1)
  end

  defp done?(%OpenKitLine{order_id: order_id, sku: sku}, context) do
    context
    |> query("kit_lines", order_id: order_id)
    |> Enum.any?(&(&1["sku"] == sku))
  end

  defp done?(%OpenWindow{order_id: order_id}, context) do
    context
    |> query("order_history", order_id: order_id)
    |> Enum.any?(&(&1["fact"] == "window_opened"))
  end

  # Kept for the rescheduled window, or released: a crew fact of theirs after the last reschedule.
  defp done?(%RebookInstaller{order_id: order_id, installer_id: installer_id}, context) do
    history = query(context, "order_history", order_id: order_id)

    moved =
      history
      |> Enum.filter(&(&1["fact"] == "window_rescheduled"))
      |> Enum.map(& &1["position"])
      |> Enum.max(fn -> 0 end)

    Enum.any?(
      history,
      &(&1["fact"] in ["installer_assigned", "installer_released"] and
          &1["installer_id"] == installer_id and &1["position"] > moved)
    )
  end

  defp done?(%ReleaseInstaller{order_id: order_id, installer_id: installer_id}, context) do
    context
    |> query("order_history", order_id: order_id)
    |> Enum.any?(&(&1["fact"] == "installer_released" and &1["installer_id"] == installer_id))
  end

  defp query(context, name, params) do
    %Req.Response{status: 200, body: %{"rows" => rows}} =
      Req.get!(context.req,
        url: "/api/queries/#{@domain}.#{name}",
        params: params,
        headers: [{"authorization", "Bearer " <> bearer(context, :rachel)}],
        retry: false
      )

    rows
  end

  # A credential, or a function that makes one when it is needed.
  defp bearer(context, key) do
    case Map.fetch!(context.tokens, key) do
      make when is_function(make, 0) -> make.()
      credential -> credential
    end
  end

  # The story's person stands for whoever the load has a credential for in their place.
  defp as_sent(%LinkPerson{} = command, context) do
    person = Enum.find(Story.people(), &(&1.person_id == command.person_id))

    if person && Map.has_key?(context.tokens, person.key),
      do: %{command | person_id: subject(bearer(context, person.key))},
      else: command
  end

  defp as_sent(command, _context), do: command

  # The subject a credential names, read from its claims: the installation verifies it, the load
  # only reads whom it is for.
  defp subject(credential) do
    [_header, claims, _signature] = String.split(credential, ".")
    claims |> Base.url_decode64!(padding: false) |> Jason.decode!() |> Map.fetch!("sub")
  end

  defp capability(%module{}),
    do: "#{@domain}." <> (module |> Module.split() |> List.last() |> Macro.underscore())

  defp body(command), do: encode(command)

  defp encode(%Date{} = date), do: Date.to_iso8601(date)

  defp encode(%_{} = struct),
    do: struct |> Map.from_struct() |> Map.delete(:__meta__) |> encode()

  defp encode(map) when is_map(map),
    do: for({key, value} <- map, value != nil, into: %{}, do: {key, encode(value)})

  defp encode(list) when is_list(list), do: Enum.map(list, &encode/1)
  defp encode(other), do: other

  # The same step gets the same key on every run, so a second run is answered as a duplicate.
  defp idempotency_key(step_key) do
    <<a::32, b::16, _::4, c::12, _::2, d::62, _rest::binary>> =
      :crypto.hash(:sha256, "kestrow-field-service.load:" <> step_key)

    <<a::32, b::16, 5::4, c::12, 2::2, d::62>>
    |> Base.encode16(case: :lower)
    |> then(fn hex ->
      Enum.join(
        [
          binary_part(hex, 0, 8),
          binary_part(hex, 8, 4),
          binary_part(hex, 12, 4),
          binary_part(hex, 16, 4),
          binary_part(hex, 20, 12)
        ],
        "-"
      )
    end)
  end
end
