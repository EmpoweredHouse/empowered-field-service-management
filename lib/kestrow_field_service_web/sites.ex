defmodule KestrowFieldServiceWeb.Sites do
  @moduledoc """
  How the pages name an order's site from its address, "Arden Quarter, Coventry", and its
  postcode, "CV1 5FB": the place ("Arden Quarter"), the town ("Coventry"), the town with the
  postcode's district ("Coventry CV1"), and the whole ("Arden Quarter, Coventry CV1").
  """

  @doc "Arden Quarter, Coventry CV1"
  @spec long(map()) :: String.t()
  def long(%{site_address: address} = order), do: join(address, outward(order))

  @doc "Coventry CV1"
  @spec district(map()) :: String.t()
  def district(%{site_address: address} = order), do: join(town(address), outward(order))

  @doc "Arden Quarter, Coventry"
  @spec short(String.t()) :: String.t()
  def short(address) do
    case parts(address) do
      [place] -> place
      parts -> Enum.join([hd(parts), town(address)], ", ")
    end
  end

  @doc "Arden Quarter"
  @spec place(String.t()) :: String.t()
  def place(address), do: hd(parts(address))

  @doc "Coventry"
  @spec town(String.t()) :: String.t()
  def town(address) do
    address
    |> parts()
    |> List.last()
    |> String.replace(~r/\s+[A-Z]{1,2}\d[A-Z\d]?(\s+\d[A-Z]{2})?$/, "")
  end

  defp outward(%{postcode: postcode}) when is_binary(postcode),
    do: postcode |> String.split(" ", trim: true) |> List.first()

  defp outward(_order), do: nil

  defp join(text, nil), do: text
  defp join(text, outward), do: "#{text} #{outward}"

  defp parts(address), do: address |> String.split(",") |> Enum.map(&String.trim/1)
end
