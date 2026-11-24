defmodule KestrowFieldService.Contracts.WorkforceScenariosTest do
  # A query's scenario writes its read model's table in a sandboxed transaction of its own.
  use ExUnit.Case, async: false
  use EhOsContract.ScenarioCase, contract: KestrowFieldService.Contracts.Workforce
end

defmodule KestrowFieldService.Contracts.OrdersScenariosTest do
  use ExUnit.Case, async: false
  use EhOsContract.ScenarioCase, contract: KestrowFieldService.Contracts.Orders

  # A query reads today, for a kit line still open: the scenarios' own first day.
  setup do
    Hammox.stub(KestrowFieldService.ClockMock, :today, fn -> ~D[2026-01-01] end)
    :ok
  end
end

defmodule KestrowFieldService.Contracts.KittingScenariosTest do
  use ExUnit.Case, async: false
  use EhOsContract.ScenarioCase, contract: KestrowFieldService.Contracts.Kitting

  # A query reads today, for a kit line still open: the scenarios' own first day.
  setup do
    Hammox.stub(KestrowFieldService.ClockMock, :today, fn -> ~D[2026-01-01] end)
    :ok
  end
end

defmodule KestrowFieldService.Processes.OrderToInstallationScenariosTest do
  use ExUnit.Case, async: true
  use EhOsContract.ScenarioCase, process: KestrowFieldService.Processes.OrderToInstallation
end

defmodule KestrowFieldService.DomainExamplesTest do
  use ExUnit.Case, async: true
  use EhOsContract.ScenarioCase, domain: KestrowFieldService.Domain
end
