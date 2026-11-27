defmodule KestrowFieldServiceWeb.Pages do
  @moduledoc """
  What the pages' tests share: the design's demo data recorded as the seed records it, and a
  browser signed in as a person of a role, with every capability the domain grants that role,
  through `EhOsContract.Auth.Testing.sign_in/3`, so the page reads the person as the
  `:signed_in` pipeline does.
  """

  # Outside every boundary, as the test cases are: it records the seed's story.
  use Boundary, top_level?: true, check: [in: false, out: false]

  import Phoenix.ConnTest, only: [init_test_session: 2]

  alias EhOsContract.{Model, Registry}
  alias EhOsContract.Auth.{Session, Testing}
  alias KestrowFieldService.Seed.Story

  @doc """
  Records the `full` profile's story, the design's demo data, at the story's own times (the seed
  runs as if now were the story's present, so a page's times are the design's whatever day the
  tests run), and runs the reactions after it, as a deploy and a seed would, at the story's present
  too (`drain_story/0`). The first drain is the deploy: what the log held before it is history.
  """
  @spec seed!() :: :ok
  def seed! do
    KestrowFieldService.DataCase.drain()
    Mox.stub(KestrowFieldService.ClockMock, :now, fn -> Story.present(:full) end)
    KestrowFieldService.Seed.add("full")
    Mox.stub_with(KestrowFieldService.ClockMock, KestrowFieldService.ClockImpl)
    drain_story()
    :ok
  end

  @doc """
  Runs what is waiting at the story's present, 15:30 on 25 November 2026, whatever the real day:
  a timer the story leaves waiting, such as a window still ahead of its present, stays waiting.
  A test that seeded the story drains with it.
  """
  @spec drain_story() :: EhOsContract.Testing.drained()
  def drain_story, do: KestrowFieldService.DataCase.drain(at: Story.present(:full))

  @doc "Signs `conn`'s browser in as `subject`, holding every capability the domain grants `role`."
  @spec sign_in_as(Plug.Conn.t(), atom(), String.t()) :: Plug.Conn.t()
  def sign_in_as(conn, role, subject \\ nil) do
    token = Testing.sign_in(subject || "u-#{role}", capabilities(role))
    init_test_session(conn, %{Session.session_key() => token})
  end

  @doc "Whether a call to `/api` was accepted: its receipt's body."
  @spec accepted!(Plug.Conn.t()) :: map()
  def accepted!(conn) do
    200 = conn.status
    Jason.decode!(conn.resp_body)
  end

  @doc "Every capability the domain grants `role`, by name."
  @spec capabilities(atom()) :: [String.t()]
  def capabilities(role) do
    name = "kestrow-field-service.#{role}"

    for contract <- Registry.contracts(),
        {capability, %{roles: roles, kind: kind}} <- Model.capabilities(contract),
        kind != :subscribe,
        name in roles,
        uniq: true,
        do: capability
  end
end
