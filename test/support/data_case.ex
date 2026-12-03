defmodule KestrowFieldService.DataCase do
  @moduledoc """
  This module defines the setup for tests requiring
  access to the application's data layer.

  You may define functions here to be used as helpers in
  your tests.

  Finally, if the test case interacts with the database,
  we enable the SQL sandbox, so changes done to the database
  are reverted at the end of every test. If you are using
  PostgreSQL, you can even run database tests asynchronously
  by setting `use KestrowFieldService.DataCase, async: true`, although
  this option is not recommended for other databases.
  """

  use ExUnit.CaseTemplate

  setup {KestrowFieldService.Mocks, :setup_mocks}

  using do
    quote do
      alias KestrowFieldService.Repo

      import Ecto
      import Ecto.Changeset
      import Ecto.Query
      import KestrowFieldService.DataCase
      import KestrowFieldService.Factories
    end
  end

  setup tags do
    KestrowFieldService.DataCase.setup_sandbox(tags)
    :ok
  end

  @doc """
  Sets up the sandbox based on the test tags.
  """
  def setup_sandbox(tags) do
    pid =
      Ecto.Adapters.SQL.Sandbox.start_owner!(KestrowFieldService.Repo, shared: not tags[:async])

    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(pid) end)
  end

  @doc """
  Runs what is waiting, as `EhosContract.Testing.drain/1` does with the rest of `opts`, at
  `opts[:at]`, or else at the time `KestrowFieldService.Clock` gives: the one the test fixed, or
  the real one. A drain runs the timers that are due too, and a timer job decides that by
  `EhosContract.Clock.now/0`, the real time outside `EhosContract.Clock.at/2`: drained there, a
  story fixed in the past would move on as the real days pass. `KestrowFieldService.ClockImpl`
  reads the real time, not the engine's, so a drain inside an `EhosContract.Clock.at/2` names its
  time with `at:`; `test/drain_test.exs` holds both rules where the call is written. Every event
  the drain appends is stamped `at`, so their times tie.
  """
  @spec drain(keyword()) :: EhosContract.Testing.drained()
  def drain(opts \\ []) do
    {at, opts} = Keyword.pop_lazy(opts, :at, fn -> KestrowFieldService.Clock.current().now() end)
    EhosContract.Clock.at(at, fn -> EhosContract.Testing.drain(opts) end)
  end

  @doc """
  Fixes the test's time at `at`: `KestrowFieldService.Clock` answers it, and today is its day in
  London. What the test does runs at it: `at_now/1`, `drain/1`, a call of `/api`
  (`KestrowFieldServiceWeb.Api`), and a command a page sends (`KestrowFieldService.Ask`). A test
  that sends a fixed date fixes its time before the date, so the date stays ahead of it whatever
  the real day; a test moves its time by calling this again.
  """
  @spec now(DateTime.t()) :: :ok
  def now(%DateTime{} = at) do
    Hammox.stub(KestrowFieldService.ClockMock, :now, fn -> at end)

    Hammox.stub(KestrowFieldService.ClockMock, :today, fn ->
      KestrowFieldService.Clock.date_of(at)
    end)

    :ok
  end

  @doc """
  Runs `fun` at the time `KestrowFieldService.Clock` gives, the test's (`now/1`) or the real one:
  every event it appends is stamped then, and a credential signed in it is valid then.
  """
  @spec at_now((-> result)) :: result when result: term()
  def at_now(fun), do: EhosContract.Clock.at(KestrowFieldService.Clock.current().now(), fun)

  @doc """
  A helper that transforms changeset errors into a map of messages.

      assert {:error, changeset} = Accounts.create_user(%{password: "short"})
      assert "password is too short" in errors_on(changeset).password
      assert %{password: ["password is too short"]} = errors_on(changeset)

  """
  def errors_on(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
      Regex.replace(~r"%{(\w+)}", message, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end
end
