defmodule KestrowFieldService.Contracts.WorkforceScenariosTest do
  # A query's scenario writes its read model's table in a sandboxed transaction of its own.
  use ExUnit.Case, async: false
  use EhOsContract.ScenarioCase, contract: KestrowFieldService.Contracts.Workforce
end

defmodule KestrowFieldService.Contracts.OrdersScenariosTest do
  use ExUnit.Case, async: false
  use EhOsContract.ScenarioCase, contract: KestrowFieldService.Contracts.Orders
end

defmodule KestrowFieldService.Contracts.KittingScenariosTest do
  use ExUnit.Case, async: false
  use EhOsContract.ScenarioCase, contract: KestrowFieldService.Contracts.Kitting
end

defmodule KestrowFieldService.Processes.OrderToInstallationScenariosTest do
  use ExUnit.Case, async: true
  use EhOsContract.ScenarioCase, process: KestrowFieldService.Processes.OrderToInstallation
end

defmodule KestrowFieldService.DomainExamplesTest do
  use ExUnit.Case, async: true
  use EhOsContract.ScenarioCase, domain: KestrowFieldService.Domain
end
