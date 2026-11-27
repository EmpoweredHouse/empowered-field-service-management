defmodule DrainTest do
  @moduledoc """
  The tests drain through `KestrowFieldService.DataCase.drain/1` (TESTING.md), at a time the test
  chose: a drain on the real clock fires the timers of a story fixed in the past as the real days
  pass. Inside an `EhOsContract.Clock.at/2`, a drain names its time with `at:`, since
  `drain/1` otherwise takes `KestrowFieldService.Clock`'s, which is not the engine's. A test fixes
  that time with `KestrowFieldService.DataCase.now/1`, which sets today with it, never by stubbing
  the clock mock's `now` alone; a call of `/api` runs at that time, so none is written inside an
  `EhOsContract.Clock.at/2`, whose time it would not take.

  Each reads the code as written: a drain or a call in a helper that a `Clock.at` calls, an
  `EhOsContract.Clock.at/2` written through any alias, a drain through an alias renamed with `as:`
  or an `import`, a call written `KestrowFieldServiceWeb.Api.command/5` in full, and `apply/3`
  get past the drain's and the call's checks; a `stub` or `expect` imported from Mox or Hammox,
  `stub_with/2`, and the clock mock through an alias get past the check of the clock.
  """

  use ExUnit.Case, async: true

  @helper "test/support/data_case.ex"

  test "no test drains the engine's queues but through drain/1" do
    files = test_files()
    # Run from elsewhere than the project's root, the glob finds nothing and checks nothing.
    assert @helper in files

    strays =
      for path <- files,
          path != @helper,
          line <- engine_drains(code(path)),
          do: "#{path}:#{line}"

    assert strays == [],
           "Drain with drain/1 (KestrowFieldService.DataCase), not EhOsContract.Testing.drain: " <>
             inspect(strays)
  end

  test "a drain inside EhOsContract.Clock.at/2 names its time" do
    strays = for path <- test_files(), line <- untimed(code(path), false), do: "#{path}:#{line}"

    assert strays == [],
           "Inside EhOsContract.Clock.at/2, drain(at: EhOsContract.Clock.now()) or another time: " <>
             inspect(strays)
  end

  test "no call of /api is written inside EhOsContract.Clock.at/2" do
    strays =
      for path <- test_files(), line <- calls_inside(code(path), false), do: "#{path}:#{line}"

    assert strays == [],
           "A call of /api runs at the test's time: move it there with now/1, not Clock.at: " <>
             inspect(strays)
  end

  test "a test fixes its time through now/1" do
    files = test_files()
    assert @helper in files

    strays =
      for path <- files,
          path != @helper,
          line <- now_stubs(code(path)),
          do: "#{path}:#{line}"

    assert strays == [],
           "Fix the test's time with now/1 (KestrowFieldService.DataCase), which sets today too: " <>
             inspect(strays)
  end

  defp test_files, do: Path.wildcard("test/**/*.{ex,exs}")

  # Read as code, so a comment or a doc that names the call does not count.
  defp code(path), do: path |> File.read!() |> Code.string_to_quoted!()

  # `EhOsContract.Testing.drain`, or the same through an alias, called or captured.
  defp engine_drains(ast) do
    {_ast, lines} =
      Macro.prewalk(ast, [], fn
        {{:., meta, [{:__aliases__, _, parts}, :drain]}, _, _} = node, lines ->
          {node, testing(List.last(parts), meta, lines)}

        node, lines ->
          {node, lines}
      end)

    lines
  end

  # A stub or an expectation of `KestrowFieldService.ClockMock`'s `now`, through Mox or Hammox.
  defp now_stubs(ast) do
    {_ast, lines} =
      Macro.prewalk(ast, [], fn
        {{:., meta, [{:__aliases__, _, [mox]}, fun]}, _,
         [{:__aliases__, _, [:KestrowFieldService, :ClockMock]}, :now | _]} = node,
        lines
        when mox in [:Mox, :Hammox] and fun in [:stub, :expect] ->
          {node, [meta[:line] | lines]}

        node, lines ->
          {node, lines}
      end)

    lines
  end

  defp testing(:Testing, meta, lines), do: [meta[:line] | lines]
  defp testing(_module, _meta, lines), do: lines

  defp calls_inside({{:., _, [{:__aliases__, _, [:EhOsContract, :Clock]}, :at]}, _, args}, _),
    do: calls_inside(args, true)

  # `KestrowFieldServiceWeb.Api`'s `command` and `query`, imported as the tests use them.
  defp calls_inside({call, meta, args}, true) when call in [:command, :query] and is_list(args),
    do: [meta[:line] | calls_inside(args, true)]

  defp calls_inside({form, _meta, args}, inside) when is_list(args),
    do: calls_inside(form, inside) ++ calls_inside(args, inside)

  defp calls_inside({form, _meta, _context}, inside), do: calls_inside(form, inside)

  defp calls_inside({left, right}, inside),
    do: calls_inside(left, inside) ++ calls_inside(right, inside)

  defp calls_inside(nodes, inside) when is_list(nodes),
    do: Enum.flat_map(nodes, &calls_inside(&1, inside))

  defp calls_inside(_leaf, _inside), do: []

  defp untimed({{:., _, [{:__aliases__, _, [:EhOsContract, :Clock]}, :at]}, _, args}, _inside),
    do: untimed(args, true)

  # `drain_story/0` names the story's present, which overrides the block's time.
  defp untimed({:drain_story, meta, []}, true), do: [meta[:line]]
  defp untimed({:drain, meta, []}, true), do: [meta[:line]]

  defp untimed({:drain, meta, [opts]}, true) when is_list(opts),
    do: if(Keyword.has_key?(opts, :at), do: [], else: [meta[:line]])

  # Options the code cannot read here may lack `at:`.
  defp untimed({:drain, meta, [_opts]}, true), do: [meta[:line]]

  defp untimed({form, _meta, args}, inside) when is_list(args),
    do: untimed(form, inside) ++ untimed(args, inside)

  defp untimed({form, _meta, _context}, inside), do: untimed(form, inside)
  defp untimed({left, right}, inside), do: untimed(left, inside) ++ untimed(right, inside)
  defp untimed(nodes, inside) when is_list(nodes), do: Enum.flat_map(nodes, &untimed(&1, inside))
  defp untimed(_leaf, _inside), do: []
end
