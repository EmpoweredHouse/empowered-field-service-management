defmodule KestrowFieldService.Seed do
  @moduledoc """
  Fills the application with sample data to try it on, in an ephemeral environment of EHOS only,
  never in production (`needs.database.seed` in `ehos.yaml`, eh-os D-98).

  EHOS runs `run/0` after the migration, from the application's image, as the schema's owner,
  with nothing of the application running: `/app/bin/kestrow_field_service eval "KestrowFieldService.Seed.run()"`.
  It starts `KestrowFieldService.Repo` and an Oban that runs no queue, and runs `priv/repo/seeds.exs`,
  which `mix ecto.setup` runs on a development database too.

  - **A business fact**, an event a contract declares, is recorded through the contract's
    command: `add/2` issues each step of a profile as the system actor `:sample_data`, which the
    command's `by:` names, stamped with the step's time in the story
    (`KestrowFieldService.Seed.Step`). `/ehos-app:sample-data` drafts the steps and keeps them in
    step with every change to a contract.
  - **A row the application owns itself** is written by the script, with an upsert or
    `on_conflict: :nothing`, never into the engine's tables.
  - **It runs at every start of the workload**, so each step is keyed `sample:<step>` and a
    second run replays it, and the script adds what it adds once; both quickly, since each start
    waits for them.
  - **It ships in every image**, production's included, so it holds no real data, credentials
    or secrets, and refuses the environments `:production_environments` names; `run/0` also
    refuses where `EHOS_ENVIRONMENT` names none, as EHOS always names one.
  - **`EHOS_SEED_PROFILE` chooses what `add/2` adds**: `empty`; `small`, the default, the UI
    design's story to its present, 08:40 on 25 November 2026, which is Sales' own, so the next
    order Sales hands over live becomes KO-0093; or `full`, the whole story to 15:30, for the
    design's screens. Each step is stamped its time in the story moved so the present is now,
    as Sales' seed moves its own (`KestrowFieldService.Seed.Story`).
  """

  alias EhOsContract.{Actor, Clock, Receipt, Rejection}
  alias KestrowFieldService.Seed.{Step, Story}

  @app :kestrow_field_service
  @profiles ["empty", "small", "full"]

  # The commands a person may issue that no profile issues, with why: for example
  # `AddCustomer => "its event holds a personal field, which the seed cannot seal yet"`
  # (ehos-tools#646).
  @not_seeded %{
    KestrowFieldService.Contracts.Orders.Commands.ReleaseInstaller =>
      "the story's one rescheduled crew is free for its new window, so it is kept",
    KestrowFieldService.Contracts.Orders.Commands.ReportInstalled =>
      "no order of the design's demo data is installed yet: KO-0089's crew is on site"
  }

  # Refusals that mean a step's fact is already there, under a key of its own: the seed done.
  # The series' first number is set once, and stands from a run before.
  @already [:line_opened_once, :numbers_start_once]

  @doc "Runs the seed as EHOS does, with the application's configuration (`run/1`)."
  @spec run() :: :ok
  def run do
    Application.load(@app)
    run(config())
  end

  @doc """
  Runs `priv/repo/seeds.exs` with `KestrowFieldService.Repo` started, and Oban, which runs nothing
  here; both stop before it returns. Raises, before starting either, where `:environment` names no
  environment or one of `:production_environments`. `config` decides these refusals alone: the
  script's `add/2` reads the application's.
  """
  @spec run(keyword()) :: :ok
  def run(config) do
    named!(config[:environment])
    refuse_production!(config)
    script = Application.app_dir(@app, "priv/repo/seeds.exs")

    # Isolated: nothing here listens for a notification, so it holds no connection of its own.
    oban =
      @app
      |> Application.fetch_env!(Oban)
      |> Keyword.merge(
        queues: false,
        plugins: false,
        peer: false,
        notifier: Oban.Notifiers.Isolated
      )

    {:ok, _result, _apps} =
      Ecto.Migrator.with_repo(KestrowFieldService.Repo, fn _repo ->
        {:ok, _started} = Application.ensure_all_started(:oban)
        {:ok, pid} = Oban.start_link(oban)

        # Stopped before `with_repo` stops the repo, which its processes query.
        try do
          if File.exists?(script), do: Code.eval_file(script)
        after
          Supervisor.stop(pid)
        end
      end)

    :ok
  end

  @doc "The profile `EHOS_SEED_PROFILE` names, `small` when it names none."
  @spec profile() :: String.t()
  def profile, do: known(config()[:profile])

  @doc "The profiles the seed knows."
  @spec profiles() :: [String.t()]
  def profiles, do: @profiles

  @doc """
  Issues the profile's steps in order, and answers each step's key, its command and whether it
  was `:added` now or there `:already`. Raises where `:environment` is one of
  `:production_environments`, whatever calls it, on an unknown profile, and on a step refused for
  any reason but its fact being there already.
  """
  @spec add(String.t(), keyword()) :: [{String.t(), module(), :added | :already}]
  def add(profile, config \\ config()) do
    refuse_production!(config)
    EhOsContract.Registry.load!()

    {steps, shift} = steps(known(profile))
    {added, _receipts} = Enum.map_reduce(steps, %{}, &step(&1, &2, shift))
    added
  end

  @doc "The commands a person may issue that the seed leaves out on purpose."
  @spec not_seeded() :: [module()]
  def not_seeded, do: Map.keys(@not_seeded)

  # A step's command is a struct, or a function of the receipts of the steps before it, keyed by
  # step, for an identity the engine generated: `fn %{"company" => r} -> ... end`.
  # Each telling's steps, with how far to move their times so its present is now.
  defp steps("empty"), do: {[], 0}

  defp steps(profile) do
    telling = String.to_existing_atom(profile)
    {Story.steps(telling), Story.shift(telling, KestrowFieldService.Clock.current().now())}
  end

  defp step(%Step{key: key, contract: contract, command: build} = step, receipts, shift) do
    command = command(build, receipts)

    {outcome, receipt} =
      Clock.at(stamp(step, shift), fn ->
        contract
        |> EhOsContract.dispatch(command,
          actor: Actor.system(:sample_data),
          idempotency_key: "sample:#{key}"
        )
        |> outcome(key)
      end)

    {{key, command.__struct__, outcome}, Map.put(receipts, key, receipt)}
  end

  # A window opens at midnight of its first day, whenever the story is moved to.
  defp stamp(step, shift) do
    if Story.fixed?(step), do: step.at, else: DateTime.add(step.at, shift, :microsecond)
  end

  defp command(build, receipts) when is_function(build, 1), do: build.(receipts)
  defp command(command, _receipts), do: command

  defp outcome({:ok, %Receipt{duplicate: false} = receipt}, _key), do: {:added, receipt}
  defp outcome({:ok, %Receipt{duplicate: true} = receipt}, _key), do: {:already, receipt}

  defp outcome({:error, %Rejection{invariant: invariant}}, key),
    do: refused(invariant in @already, invariant, key)

  # An error by its kind alone: its detail can hold the command's values, which a log never does.
  defp outcome({:error, {kind, _detail}}, key) when is_atom(kind),
    do: raise("the sample step #{key} failed: #{kind}")

  defp outcome({:error, kind}, key) when is_atom(kind),
    do: raise("the sample step #{key} failed: #{kind}")

  defp outcome({:error, _reason}, key),
    do: raise("the sample step #{key} failed, for a reason this seed does not name")

  defp refused(true, _invariant, _key), do: {:already, nil}

  defp refused(false, invariant, key),
    do: raise("the sample step #{key} was refused #{invariant}")

  defp known(nil), do: "small"
  defp known(""), do: "small"
  defp known(profile) when profile in @profiles, do: profile

  defp known(profile),
    do: raise("no sample profile #{profile}: the seed knows #{Enum.join(@profiles, ", ")}")

  defp config, do: Application.fetch_env!(@app, __MODULE__)

  # EHOS names the environment it runs the seed in: one with no name was run some other way, and
  # could be pointed at any database.
  defp named!(environment) when environment in [nil, ""],
    do: raise("EHOS_ENVIRONMENT names no environment, so the seed does not run")

  defp named!(_environment), do: :ok

  defp refuse_production!(config),
    do: production!(config[:environment] in Keyword.fetch!(config, :production_environments))

  defp production!(false), do: :ok

  defp production!(true),
    do: raise("sample data is an ephemeral environment's, never production's")
end
