defmodule KestrowFieldService.People do
  @moduledoc """
  The names of the people a credential names by an id only, as EHOS's people directory gives them
  (`EhOsContract.Auth.People`, `needs.people` in `ehos.yaml`): in a release, EHOS, once someone
  who manages people has agreed for the environment; in development, the people `config/dev.exs`
  lists; in tests, the people a test stubs. No name is kept here.

  A person EHOS does not know, or does not name, and every id while EHOS refuses or cannot be
  reached, has no name: a page shows their role instead.

  It also says who the person signed in is for the pages: their name, and the role their
  credential's capabilities make them here, since a credential names capabilities, not roles: a
  planner confirms windows, the warehouse marks kit lines, an installer reports from site, and
  Sales hands orders over.
  """

  alias EhOsContract.Actor
  alias EhOsContract.Auth.People.Person

  @type role :: :planner | :warehouse | :installer | :sales_coordinator | nil
  @type person :: %{subject: String.t(), name: String.t(), initials: String.t(), role: role()}

  # The capability that only each role holds, in the order a person holding several is shown.
  @roles [
    planner: "kestrow-field-service.confirm_window",
    warehouse: "kestrow-field-service.mark_in_stock",
    installer: "kestrow-field-service.report_from_site",
    sales_coordinator: "kestrow-field-service.accept_order"
  ]

  @doc "Each id's name, or `nil`."
  @spec names([String.t() | nil]) :: %{String.t() => String.t() | nil}
  def names(ids) do
    ids
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
    |> Map.new(&{&1, name(&1)})
  end

  @doc """
  The person `actor` is: their subject, their name (their subject when the directory names them
  not), their initials and their role here.
  """
  @spec who(Actor.t()) :: person()
  def who(%Actor{} = actor) do
    name = name(actor.subject) || actor.subject
    %{subject: actor.subject, name: name, initials: initials(name), role: role(actor)}
  end

  @doc "The role the actor's capabilities make them, the planner's first; nil for none."
  @spec role(Actor.t()) :: role()
  def role(%Actor{capabilities: held}) do
    Enum.find_value(@roles, fn {role, capability} ->
      if MapSet.member?(held, capability), do: role
    end)
  end

  @doc "Whether `actor` may use `capability`, a command or query of the contracts by its name."
  @spec may?(Actor.t(), String.t()) :: boolean()
  def may?(%Actor{capabilities: held}, capability),
    do: MapSet.member?(held, "kestrow-field-service." <> capability)

  defp name(id) do
    case EhOsContract.Auth.People.directory().get(id) do
      {:ok, %Person{name: name}} -> name
      {:error, _reason} -> nil
    end
  end

  defp initials(name) do
    parts = String.split(name, ~r/\s+/, trim: true)

    case parts do
      [one] -> String.upcase(String.first(one))
      _many -> String.upcase(String.first(List.first(parts)) <> String.first(List.last(parts)))
    end
  end
end
