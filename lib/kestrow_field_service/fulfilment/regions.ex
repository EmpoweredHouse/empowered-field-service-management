defmodule KestrowFieldService.Fulfilment.Regions do
  @moduledoc """
  The region a postcode lies in, by its area, the letters it starts with. Kestrow's installers
  work from the Midlands and the North; a postcode elsewhere lies in neither, and then every
  installer counts.
  """

  @midlands ~w(B CV DE DY HR LE LN NG NN ST SY TF WR WS WV)
  @north ~w(BB BD BL CA CH CW DH DL DN FY HD HG HU HX L LA LS M NE OL PR S SK SR TS WA WF WN YO)

  @doc """
  `:midlands`, `:north`, or nil for a postcode in neither.

      iex> KestrowFieldService.Fulfilment.Regions.of_postcode("LS11 5QR")
      :north
      iex> KestrowFieldService.Fulfilment.Regions.of_postcode("b1 1aa")
      :midlands
      iex> KestrowFieldService.Fulfilment.Regions.of_postcode("SW1A 1AA")
      nil
  """
  @spec of_postcode(String.t() | nil) :: :midlands | :north | nil
  def of_postcode(nil), do: nil

  def of_postcode(postcode) do
    area =
      case Regex.run(~r/^\s*([A-Za-z]{1,2})\d/, postcode) do
        [_, letters] -> String.upcase(letters)
        nil -> nil
      end

    cond do
      area in @midlands -> :midlands
      area in @north -> :north
      true -> nil
    end
  end
end
