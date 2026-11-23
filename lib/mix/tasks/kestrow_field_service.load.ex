defmodule Mix.Tasks.KestrowFieldService.Load do
  @shortdoc "Loads the UI design's demo data into an installation through /api"

  @moduledoc """
  Loads the story's data (`KestrowFieldService.Seed.Story`) into an installation of this
  application through `/api`, as the people who send each step (`KestrowFieldService.Seed.Load`).
  docs/demo-data.md says when to run it, and how to get the credentials.

      mix kestrow_field_service.load [--until handover] [--remote]

  - `KESTROW_LOAD_URL`: the application's address, `http://localhost:4000` by default.
  - `KESTROW_LOAD_TOKEN_<PERSON>`: a credential for each person who sends a step, by their key in
    `Story.people/0` in capitals (`RACHEL`, `ANDY`, `RUTH`, `KASIA`, `TOM`), or else
    `KESTROW_LOAD_TOKEN_<ROLE>` for their role (`PLANNER`, `WAREHOUSE`, `SALES_COORDINATOR`,
    `INSTALLER`).
  - `--until handover` stops before Sales hands KQ-0147 over, for a demonstration that hands it
    over live.
  - `--remote` lets it load an address other than this machine's; without it the task refuses.

  It runs nothing of the application here: it only sends HTTP requests.
  """

  use Mix.Task
  use Boundary, top_level?: true, deps: [KestrowFieldService]

  alias KestrowFieldService.Seed.{Load, Story}

  @switches [until: :string, remote: :boolean]

  @impl Mix.Task
  def run(args) do
    {opts, _rest, invalid} = OptionParser.parse(args, strict: @switches)

    if invalid != [],
      do: Mix.raise("unknown options: #{inspect(Enum.map(invalid, &elem(&1, 0)))}")

    Mix.Task.run("compile")
    {:ok, _apps} = Application.ensure_all_started(:req)

    url = System.get_env("KESTROW_LOAD_URL", "http://localhost:4000")
    local!(url, opts[:remote])
    steps = steps(opts[:until])

    Mix.shell().info("Loading #{length(steps)} steps into #{url}")

    Load.run(
      req: Req.new(base_url: url),
      steps: steps,
      tokens: tokens(Load.people_needed(steps)),
      log: fn line -> Mix.shell().info(line) end
    )

    Mix.shell().info("Loaded.")
  end

  defp steps(nil), do: Story.steps()
  defp steps("handover"), do: Story.steps(Story.handover())
  defp steps(other), do: Mix.raise("--until knows handover, not #{other}")

  defp local!(url, remote?) do
    host = URI.parse(url).host

    if host not in ["localhost", "127.0.0.1", "::1"] and not remote?,
      do: Mix.raise("#{url} is not this machine: pass --remote to load it")
  end

  defp tokens(keys) do
    people = Map.new(Story.people(), &{&1.key, &1})

    Map.new(keys, fn key ->
      person = Map.fetch!(people, key)
      by_person = "KESTROW_LOAD_TOKEN_" <> String.upcase(Atom.to_string(key))
      by_role = "KESTROW_LOAD_TOKEN_" <> String.upcase(Atom.to_string(person.role))

      case present(by_person) || present(by_role) do
        nil -> Mix.raise("set #{by_person} or #{by_role}: a credential for #{person.name}")
        token -> {key, token}
      end
    end)
  end

  defp present(name) do
    case System.get_env(name) do
      value when value in [nil, ""] -> nil
      value -> value
    end
  end
end
