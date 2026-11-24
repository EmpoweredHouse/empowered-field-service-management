defmodule KestrowFieldServiceWeb.Orders do
  @moduledoc """
  How the pages name an order's work, its qualifications and its crew's time: "12 FD60
  doorsets", "FD60 double-leaf", "FD · Fire door installer", "96 crew h", "6 working days for 2".
  """

  alias KestrowFieldService.WorkingDays
  alias KestrowFieldServiceWeb.Format

  @qualifications %{
    fire_door_installer: {"FD", "Fire door installer", "fire door"},
    security_door_installer: {"SD", "Security door installer", "security door"},
    electrician: {"EL", "Electrician", "electrician"}
  }

  @doc "FD, SD or EL"
  @spec qualification_code(atom()) :: String.t()
  def qualification_code(code), do: elem(Map.fetch!(@qualifications, code), 0)

  @doc "Fire door installer"
  @spec qualification(atom()) :: String.t()
  def qualification(code), do: elem(Map.fetch!(@qualifications, code), 1)

  @doc "Why the chip is there, as its tooltip."
  @spec qualification_tip(atom()) :: String.t()
  def qualification_tip(code),
    do:
      "Both installers on the crew must hold a valid #{elem(Map.fetch!(@qualifications, code), 2)} certificate through the window"

  @doc "The trade a job's qualifications make it: fire door; security door and electrician"
  @spec trade([atom()]) :: String.t()
  def trade(codes),
    do: codes |> Enum.map(&elem(Map.fetch!(@qualifications, &1), 2)) |> Format.and_list()

  @doc "North, Midlands"
  @spec region(atom() | nil) :: String.t()
  def region(:north), do: "North"
  def region(:midlands), do: "Midlands"
  def region(_region), do: ""

  @doc "How many doorsets the lines hold."
  @spec quantity([map()]) :: non_neg_integer()
  def quantity(lines), do: Enum.sum_by(lines, & &1.quantity)

  @doc "12 FD60 doorsets; 10 security doorsets"
  @spec doorsets([map()]) :: String.t()
  def doorsets(lines) do
    case ratings(lines) do
      [rating] -> "#{quantity(lines)} #{rating} doorsets"
      _other -> "#{quantity(lines)} #{kind_word(lines)}doorsets"
    end
  end

  @doc "FD60 double-leaf; FD30 single-leaf; security, electric lock"
  @spec kind([map()]) :: String.t()
  def kind([line | _] = lines) do
    rating = List.first(ratings(lines))
    leaf = attribute(line, "leaf")

    cond do
      rating && leaf -> "#{rating} #{leaf}-leaf"
      rating -> rating
      true -> line.product_label |> String.split(",", parts: 2) |> List.last() |> String.trim()
    end
  end

  def kind([]), do: ""

  @doc "The lines in full, as the work's tooltip: quantity, product and configuration."
  @spec work_tip([map()]) :: String.t()
  def work_tip(lines) do
    Enum.map_join(lines, "; ", fn line ->
      extras =
        line.configuration
        |> Enum.reject(&(&1.attribute in ["fire_rating", "leaf"] or &1.value == "none"))
        |> Enum.map(& &1.value)

      "#{line.quantity} × #{line.product_label}" <>
        if(extras == [], do: "", else: ", " <> Enum.join(extras, ", "))
    end)
  end

  @doc "The crew hours of `minutes`, to the nearest hour: 96, 21"
  @spec crew_hours(non_neg_integer()) :: String.t()
  def crew_hours(minutes), do: Integer.to_string(round(minutes / 60))

  @doc "The working days a crew of two takes"
  @spec crew_days(non_neg_integer()) :: pos_integer()
  def crew_days(minutes), do: WorkingDays.crew_days(minutes)

  @doc "The working days of `from`..`to`."
  @spec working_days(Date.t(), Date.t()) :: [Date.t()]
  def working_days(from, to), do: WorkingDays.between(from, to)

  @doc """
  Why a window form's `params` (`window_from`, `window_to`) cannot be sent as they are: its first
  or last day is a weekend or one of England's bank holidays, on which a window neither starts nor
  ends. `nil` when both are working days, or not yet chosen.
  """
  @spec off_day(map()) :: String.t() | nil
  def off_day(params) do
    Enum.find_value([{"window_from", "starts"}, {"window_to", "ends"}], fn {field, verb} ->
      off_day(Map.get(params, field), verb)
    end)
  end

  defp off_day(iso, verb) when is_binary(iso) do
    with {:ok, day} <- Date.from_iso8601(iso), false <- WorkingDays.working_day?(day) do
      "#{Format.day(day)} is #{off_kind(day)}: a window #{verb} on a working day."
    else
      _working_or_unreadable -> nil
    end
  end

  defp off_day(_none, _verb), do: nil

  defp off_kind(day), do: if(Date.day_of_week(day) > 5, do: "a weekend", else: "a bank holiday")

  @doc "`day`, or the next working day."
  @spec next_working_day(Date.t()) :: Date.t()
  def next_working_day(day), do: WorkingDays.next(day)

  @doc "`n` working days after `day`."
  @spec add_working_days(Date.t(), non_neg_integer()) :: Date.t()
  def add_working_days(day, n), do: WorkingDays.add(day, n)

  @doc "A kit line's component as a sentence names it: FD60 fire cores, Electric strikes"
  @spec line_name(map()) :: String.t()
  def line_name(%{label: label, quantity: quantity}) do
    name = label |> String.split(",", parts: 2) |> hd() |> String.trim()
    if quantity > 1, do: plural(name), else: name
  end

  @doc """
  A name as it reads inside a sentence: its first word in lower case, unless it is a code that
  keeps its capitals ("FD30 door leaves", "Electric strikes" → "electric strikes").
  """
  @spec in_sentence(String.t()) :: String.t()
  def in_sentence(name) do
    case String.split(name, " ", parts: 2) do
      [first | rest] -> Enum.join([lower_word(first) | rest], " ")
    end
  end

  defp lower_word(word) do
    if word =~ ~r/\d/ or word == String.upcase(word), do: word, else: String.downcase(word)
  end

  @doc "Why nobody of a day's installers can make a pair: who is booked where, who is away."
  @spec blocked_sentence([map()]) :: String.t()
  def blocked_sentence(blocked) do
    booked =
      blocked
      |> Enum.filter(&(&1.reason == :booked))
      |> Enum.map(& &1.order_reference)
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()

    away = blocked |> Enum.filter(&(&1.reason == :unavailable)) |> Enum.map(& &1.name)

    [
      if(booked != [], do: "The pairs are on #{Format.and_list(booked)}"),
      if(away != [],
        do: "#{Format.and_list(away)} #{if length(away) == 1, do: "is", else: "are"} away"
      )
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(", and ")
    |> then(&if(&1 == "", do: "", else: &1 <> "."))
  end

  defp ratings(lines) do
    lines |> Enum.map(&attribute(&1, "fire_rating")) |> Enum.reject(&is_nil/1) |> Enum.uniq()
  end

  defp kind_word(lines) do
    if Enum.all?(lines, &String.starts_with?(String.downcase(&1.product_label), "security")),
      do: "security ",
      else: ""
  end

  defp attribute(line, name) do
    Enum.find_value(line.configuration, fn choice ->
      if choice.attribute == name, do: choice.value
    end)
  end

  defp plural(name) do
    cond do
      String.ends_with?(name, "leaf") -> String.replace_suffix(name, "leaf", "leaves")
      String.ends_with?(name, ["s", "x", "ch", "sh"]) -> name <> "es"
      String.ends_with?(name, "y") -> String.replace_suffix(name, "y", "ies")
      true -> name <> "s"
    end
  end
end
