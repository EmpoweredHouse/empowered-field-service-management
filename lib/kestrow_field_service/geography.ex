defmodule KestrowFieldService.Geography do
  @moduledoc """
  Demo data, labelled so on the pages: where the region view draws towns, each installer's home
  town and how long the drives between towns take. A fixture for the demo, since workforce keeps
  a region per installer and no town, and nothing keeps drive times (the design's build notes, "a base town per installer" and "drive times by postcode
  area", both proposed to the contracts). A town is where an installer lives or a site is, on the
  design's schematic map of the North and the Midlands, 360 × 452.
  """

  @towns %{
    "Leeds" => {249, 64},
    "Bradford" => {204, 66},
    "Keighley" => {190, 45},
    "Huddersfield" => {211, 104},
    "Oldham" => {157, 133},
    "Manchester" => {137, 149},
    "Preston" => {63, 74},
    "Sheffield" => {261, 176},
    "Chesterfield" => {269, 214},
    "Derby" => {260, 299},
    "Nottingham" => {313, 291},
    "Birmingham" => {194, 415},
    "Coventry" => {255, 436}
  }

  # Each installer's home town, by name: the design's demo data.
  @homes %{
    "Dan Whitfield" => "Leeds",
    "Priya Nair" => "Leeds",
    "Joe Barraclough" => "Bradford",
    "Tom Ashworth" => "Manchester",
    "Gareth Lloyd" => "Sheffield",
    "Kasia Nowak" => "Nottingham",
    "Liam O'Connor" => "Birmingham",
    "Sam Okafor" => "Birmingham"
  }

  # Minutes' drive each way between two towns; a town to itself is a local drive.
  @drives %{
    {"Leeds", "Bradford"} => 25,
    {"Leeds", "Huddersfield"} => 35,
    {"Leeds", "Oldham"} => 65,
    {"Leeds", "Manchester"} => 60,
    {"Leeds", "Sheffield"} => 50,
    {"Leeds", "Chesterfield"} => 55,
    {"Leeds", "Keighley"} => 35,
    {"Leeds", "Preston"} => 75,
    {"Leeds", "Nottingham"} => 85,
    {"Leeds", "Derby"} => 85,
    {"Leeds", "Birmingham"} => 120,
    {"Leeds", "Coventry"} => 130,
    {"Bradford", "Huddersfield"} => 30,
    {"Bradford", "Oldham"} => 55,
    {"Bradford", "Manchester"} => 55,
    {"Bradford", "Sheffield"} => 60,
    {"Bradford", "Chesterfield"} => 65,
    {"Bradford", "Keighley"} => 25,
    {"Bradford", "Preston"} => 70,
    {"Bradford", "Nottingham"} => 95,
    {"Bradford", "Derby"} => 95,
    {"Bradford", "Birmingham"} => 125,
    {"Bradford", "Coventry"} => 135,
    {"Manchester", "Oldham"} => 25,
    {"Manchester", "Huddersfield"} => 45,
    {"Manchester", "Sheffield"} => 60,
    {"Manchester", "Chesterfield"} => 75,
    {"Manchester", "Keighley"} => 60,
    {"Manchester", "Preston"} => 45,
    {"Manchester", "Nottingham"} => 95,
    {"Manchester", "Derby"} => 90,
    {"Manchester", "Birmingham"} => 110,
    {"Manchester", "Coventry"} => 120,
    {"Sheffield", "Oldham"} => 60,
    {"Sheffield", "Huddersfield"} => 40,
    {"Sheffield", "Chesterfield"} => 25,
    {"Sheffield", "Keighley"} => 65,
    {"Sheffield", "Preston"} => 90,
    {"Sheffield", "Nottingham"} => 55,
    {"Sheffield", "Derby"} => 50,
    {"Sheffield", "Birmingham"} => 110,
    {"Sheffield", "Coventry"} => 100,
    {"Nottingham", "Derby"} => 30,
    {"Nottingham", "Chesterfield"} => 45,
    {"Nottingham", "Coventry"} => 60,
    {"Nottingham", "Birmingham"} => 65,
    {"Nottingham", "Oldham"} => 100,
    {"Nottingham", "Huddersfield"} => 80,
    {"Nottingham", "Keighley"} => 105,
    {"Nottingham", "Preston"} => 120,
    {"Birmingham", "Coventry"} => 30,
    {"Birmingham", "Derby"} => 50,
    {"Birmingham", "Chesterfield"} => 80,
    {"Birmingham", "Oldham"} => 105,
    {"Birmingham", "Huddersfield"} => 115,
    {"Birmingham", "Keighley"} => 130,
    {"Birmingham", "Preston"} => 105,
    {"Coventry", "Derby"} => 50,
    {"Coventry", "Chesterfield"} => 85
  }

  @local 15

  @doc "Where `town` is on the map, or nil for a town it does not know."
  @spec point(String.t() | nil) :: {number(), number()} | nil
  def point(town), do: Map.get(@towns, town)

  @doc "Every town on the map, with its point."
  @spec towns() :: %{String.t() => {number(), number()}}
  def towns, do: @towns

  @doc "Each installer's home town, by name."
  @spec homes() :: %{String.t() => String.t()}
  def homes, do: @homes

  @doc "The home town of the installer named `name`, or nil."
  @spec home(String.t()) :: String.t() | nil
  def home(name), do: Map.get(@homes, name)

  @doc "Minutes' drive each way from `from` to `to`, or nil when the fixture does not know it."
  @spec drive(String.t() | nil, String.t() | nil) :: non_neg_integer() | nil
  def drive(nil, _to), do: nil
  def drive(_from, nil), do: nil
  def drive(town, town), do: @local
  def drive(from, to), do: Map.get(@drives, {from, to}) || Map.get(@drives, {to, from})
end
