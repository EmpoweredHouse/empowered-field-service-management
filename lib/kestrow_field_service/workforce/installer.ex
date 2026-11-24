defmodule KestrowFieldService.Workforce.Installer do
  @moduledoc "What `Workforce`'s `installer` decides: registered once, then certified and given days off."

  use KestrowFieldService.Contracts.Workforce, aggregate: :installer

  @impl true
  def register_installer(_command, %State{registered: true}), do: reject(:registered_once)

  def register_installer(%RegisterInstaller{} = command, _state),
    do:
      emit(%Registered{
        installer_id: command.installer_id,
        name: command.name,
        region: command.region
      })

  @impl true
  def record_qualification(_command, %State{registered: false}),
    do: reject(:only_a_registered_installer)

  def record_qualification(%RecordQualification{} = command, _state) do
    emit(%QualificationRecorded{
      installer_id: command.installer_id,
      code: command.code,
      valid_until: command.valid_until
    })
  end

  @impl true
  def record_unavailability(_command, %State{registered: false}),
    do: reject(:only_a_registered_installer)

  def record_unavailability(%RecordUnavailability{} = command, _state) do
    if Date.compare(command.unavailable_to, command.unavailable_from) == :lt,
      do: reject(:unavailable_days_in_order),
      else:
        emit(%UnavailabilityRecorded{
          installer_id: command.installer_id,
          unavailable_from: command.unavailable_from,
          unavailable_to: command.unavailable_to
        })
  end

  @impl true
  def link_person(_command, %State{registered: false}), do: reject(:only_a_registered_installer)

  def link_person(%LinkPerson{} = command, _state),
    do: emit(%PersonLinked{installer_id: command.installer_id, person_id: command.person_id})

  @impl true
  def evolve(state, %Registered{}), do: %{state | registered: true}
  def evolve(state, _), do: state
end
