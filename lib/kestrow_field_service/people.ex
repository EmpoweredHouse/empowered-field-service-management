defmodule KestrowFieldService.People do
  @moduledoc """
  Who a person signed in is, for the pages: their name, as the company's people directory gives
  it for their subject, and the role their credential's capabilities make them here. A role is
  read from what the person may do, since a credential names capabilities, not roles: a planner
  confirms windows, the warehouse marks kit lines, an installer reports from site, and Sales hands
  orders over.
  """

  alias EhOsContract.Actor

  @type role :: :planner | :warehouse | :installer | :sales_coordinator | nil
  @type person :: %{subject: String.t(), name: String.t(), initials: String.t(), role: role()}

  # The capability that only each role holds, in the order a person holding several is shown.
  @roles [
    planner: "kestrow-field-service.confirm_window",
    warehouse: "kestrow-field-service.mark_in_stock",
    installer: "kestrow-field-service.report_on_site",
    sales_coordinator: "kestrow-field-service.accept_order"
  ]

  @doc "The person `actor` is: their subject, name, initials and role here."
  @spec who(Actor.t()) :: person()
  def who(%Actor{} = actor) do
    name = name_of(actor.subject)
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

  @doc """
  The names of `subjects`, as the people directory gives them, subject to name. A subject the
  directory does not know, or a directory that cannot answer, keeps the subject as its name.
  """
  @spec names([String.t()]) :: %{String.t() => String.t()}
  def names(subjects), do: Map.new(Enum.uniq(subjects), &{&1, name_of(&1)})

  defp name_of(subject) do
    case EhOsContract.Auth.People.directory().get(subject) do
      {:ok, %{name: name}} when is_binary(name) and name != "" -> name
      _unknown -> subject
    end
  rescue
    _error -> subject
  end

  defp initials(name) do
    name
    |> String.split(~r/\s+/, trim: true)
    |> Enum.map(&String.first/1)
    |> case do
      [one] -> String.upcase(one)
      parts -> String.upcase(List.first(parts) <> List.last(parts))
    end
  end
end
