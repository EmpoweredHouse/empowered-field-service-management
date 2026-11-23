defmodule KestrowFieldService.People do
  @moduledoc """
  The names of the people a credential names by an id only, as EHOS's people directory gives them
  (`EhOsContract.Auth.People`, `needs.people` in `ehos.yaml`): in a release, EHOS, once someone
  who manages people has agreed for the environment; in development, the people `config/dev.exs`
  lists; in tests, the people a test stubs. No name is kept here.

  A person EHOS does not know, or does not name, and every id while EHOS refuses or cannot be
  reached, has no name: a page shows their role instead.
  """

  alias EhOsContract.Auth.People.Person

  @doc "Each id's name, or `nil`."
  @spec names([String.t() | nil]) :: %{String.t() => String.t() | nil}
  def names(ids) do
    ids
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
    |> Map.new(&{&1, name(&1)})
  end

  defp name(id) do
    case EhOsContract.Auth.People.directory().get(id) do
      {:ok, %Person{name: name}} -> name
      {:error, _reason} -> nil
    end
  end
end
