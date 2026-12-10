defmodule Mix.Tasks.FieldService.Load do
  @shortdoc "Loads the UI design's demo data into an installation through /api"

  @moduledoc """
  Loads the story's data (`FieldService.Seed.Story`) into an installation of this
  application through `/api`, as the people who send each step (`FieldService.Seed.Load`).
  docs/demo-data.md says when to run it, and how to get the credentials.

      mix field_service.load [--profile small | full | --until <time>] [--remote | --dev]

  - `FIELD_SERVICE_LOAD_URL`: the application's address, `http://localhost:4100` by default.
  - `FIELD_SERVICE_LOAD_TOKEN_<PERSON>`: a credential for each person who sends a step, by their key in
    `Story.people/0` in capitals (`RACHEL`, `ANDY`, `RUTH`, `KASIA`, `TOM`), or else
    `FIELD_SERVICE_LOAD_TOKEN_<ROLE>` for their role (`PLANNER`, `WAREHOUSE`, `SALES_COORDINATOR`,
    `INSTALLER`).
  - `--profile` is the seed's: `small`, the default, the story to its present, 08:40 on
    25 November, so the next order Sales hands over live becomes KO-0093; `full`, the whole story.
    `--until <time>`, an ISO 8601 time in UTC, stops the whole story before that moment, such as
    `2026-11-25T10:13:00Z` for the inbox at 10:14, with KO-0093 handed over and not answered.
  - `--remote` lets it load an address other than this machine's; without it the task refuses.
  - `--dev` signs in as each of the story's people through the development sign-in of a
    `mix phx.server` on this machine, with its token as `EHOS_CONTRACT_DEV_TOKEN` (the address
    in `_build/dev/ehos_contract_auth/dev_sign_in` carries it), instead of
    the credentials above: each under the id `Story.people/0` gives them, which `config/dev.exs`
    names.

  It runs nothing of the application here: it only sends HTTP requests. It cannot replay the story
  after its dates, which `/api` refuses as it would any person's (docs/demo-data.md, "The load"):
  the demo's data comes from the seed.
  """

  use Mix.Task
  use Boundary, top_level?: true, deps: [FieldService]

  alias FieldService.Seed.{Load, Story}

  @switches [profile: :string, until: :string, remote: :boolean, dev: :boolean]

  @impl Mix.Task
  def run(args) do
    {opts, _rest, invalid} = OptionParser.parse(args, strict: @switches)

    if invalid != [],
      do: Mix.raise("unknown options: #{inspect(Enum.map(invalid, &elem(&1, 0)))}")

    Mix.Task.run("compile")
    {:ok, _apps} = Application.ensure_all_started(:req)

    port = System.get_env("FIELD_SERVICE_HTTP_PORT", "4100")
    url = System.get_env("FIELD_SERVICE_LOAD_URL", "http://localhost:#{port}")
    local!(url, opts[:remote], opts[:dev])
    steps = steps(opts[:profile], opts[:until])

    Mix.shell().info("Loading #{length(steps)} steps into #{url}")

    Load.run(
      req: Req.new(base_url: url),
      steps: steps,
      tokens: tokens(Load.people_needed(steps), opts[:dev], url),
      log: fn line -> Mix.shell().info(line) end
    )

    Mix.shell().info("Loaded.")
  end

  defp steps(nil, nil), do: Story.steps(:small)
  defp steps("small", nil), do: Story.steps(:small)
  defp steps("full", nil), do: Story.steps(:full)
  defp steps(nil, moment), do: Story.steps(until!(moment))
  defp steps(profile, nil), do: Mix.raise("--profile takes small or full, not #{profile}")
  defp steps(_profile, _moment), do: Mix.raise("give --profile or --until, not both")

  defp until!(moment) do
    case DateTime.from_iso8601(moment) do
      {:ok, at, 0} -> at
      _other -> Mix.raise("--until takes a time in UTC (2026-11-25T10:13:00Z), not #{moment}")
    end
  end

  defp local!(url, remote?, dev?) do
    local? = URI.parse(url).host in ["localhost", "127.0.0.1", "::1"]

    cond do
      dev? == true and not local? ->
        Mix.raise("--dev signs in on this machine only, not at #{url}")

      local? or remote? == true ->
        :ok

      true ->
        Mix.raise("#{url} is not this machine: pass --remote to load it")
    end
  end

  defp tokens(keys, true, url) do
    dev_token =
      present("EHOS_CONTRACT_DEV_TOKEN") ||
        Mix.raise(
          "--dev needs EHOS_CONTRACT_DEV_TOKEN, the token in the address " <>
            "_build/dev/ehos_contract_auth/dev_sign_in holds while mix phx.server runs"
        )

    people = Map.new(Story.people(), &{&1.key, &1})
    Map.new(keys, &{&1, dev_credential(url, dev_token, Map.fetch!(people, &1))})
  end

  defp tokens(keys, _dev, _url) do
    people = Map.new(Story.people(), &{&1.key, &1})

    Map.new(keys, fn key ->
      person = Map.fetch!(people, key)
      by_person = "FIELD_SERVICE_LOAD_TOKEN_" <> String.upcase(Atom.to_string(key))
      by_role = "FIELD_SERVICE_LOAD_TOKEN_" <> String.upcase(Atom.to_string(person.role))

      case present(by_person) || present(by_role) do
        nil -> Mix.raise("set #{by_person} or #{by_role}: a credential for #{person.name}")
        token -> {key, token}
      end
    end)
  end

  # As `mix ehos_contract.dev.credential` asks for one: the person, under their id, in their role.
  defp dev_credential(url, dev_token, person) do
    body = %{
      subject: person.person_id,
      actors: ["field-service.#{person.role}"],
      scopes: %{}
    }

    case Req.post(url <> "/dev/credential",
           json: body,
           headers: [{"x-dev-sign-in-token", dev_token}],
           retry: false,
           redirect: false
         ) do
      {:ok, %Req.Response{status: 200, body: %{"credential" => credential}}} ->
        credential

      {:ok, %Req.Response{status: status}} ->
        Mix.raise("#{url} refused a credential for #{person.name}, with #{status}")

      {:error, exception} ->
        Mix.raise("nothing answered at #{url}: #{Exception.message(exception)}")
    end
  end

  defp present(name) do
    case System.get_env(name) do
      value when value in [nil, ""] -> nil
      value -> value
    end
  end
end
