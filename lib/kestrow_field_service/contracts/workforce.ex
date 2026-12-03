defmodule KestrowFieldService.Contracts.Workforce do
  @moduledoc """
  The installers Kestrow sends to site: a planner registers each one with a name and a region,
  records the qualifications they hold and until when, and the days they cannot work. Fulfilment
  reads these facts to book crews and to estimate windows; nothing here knows of orders.

  Personal data is kept to a name: no contact details, and no reason for an unavailable day.
  """

  # The id types every event this contract records ("kestrow-field-service.workforce.<event>"):
  # renaming it later leaves the log's earlier rows unread as those events.
  use EhosContract.Contract,
    domain: KestrowFieldService.Domain,
    context: :workforce,
    id: "kestrow-field-service.workforce"

  aggregate :installer, "Installer" do
    # The caller gives the installer's identity, a fresh UUID.
    identity(:installer_id)

    state do
      field(:registered, :boolean, default: false)
    end

    invariant(:registered_once, "An installer is registered once")

    invariant(
      :only_a_registered_installer,
      "Qualifications and unavailable days are recorded for a registered installer"
    )

    invariant(:unavailable_days_in_order, "Unavailable days end on or after the day they start")

    command :register_installer, "Register an installer",
      by: [:planner, :sample_data],
      emits: :registered,
      rejects: :registered_once do
      field(:name, :string)
      field(:region, :region)
    end

    command :record_qualification, "Record a qualification an installer holds",
      by: [:planner, :sample_data],
      emits: :qualification_recorded,
      rejects: :only_a_registered_installer do
      field(:code, :qualification_code)
      field(:valid_until, :date)
    end

    command :record_unavailability, "Record days an installer cannot work",
      by: [:planner, :sample_data],
      emits: :unavailability_recorded,
      rejects: [:only_a_registered_installer, :unavailable_days_in_order] do
      field(:unavailable_from, :date)
      field(:unavailable_to, :date)
    end

    # The person who signs in to EHOS as the installer, by their subject, so a report from site is
    # theirs alone (`Orders`' `report_from_site`).
    command :link_person, "Link an installer to the person who signs in as them",
      by: [:planner, :sample_data],
      emits: :person_linked,
      rejects: :only_a_registered_installer do
      field(:person_id, :id)
    end

    event :registered, "Installer registered" do
      field(:name, :string)
      field(:region, :region)
    end

    # A renewal is recorded again: the latest record of a code is the one that holds.
    event :qualification_recorded, "Qualification recorded" do
      field(:code, :qualification_code)
      field(:valid_until, :date)
    end

    event :unavailability_recorded, "Unavailable days recorded" do
      field(:unavailable_from, :date)
      field(:unavailable_to, :date)
    end

    event :person_linked, "Installer linked to the person who signs in as them" do
      field(:person_id, :id)
    end
  end

  read_model :installer_roster, "Installers, with their qualifications and unavailable days",
    projects: [:registered, :qualification_recorded, :unavailability_recorded, :person_linked],
    table: "installer_roster",
    key: :installer_id do
    field(:installer_id, :id)

    field(:person_id, :id,
      optional: true,
      label: "The person who signs in as the installer, by their EHOS subject"
    )

    field(:name, :string)
    field(:region, :region)
    field(:qualifications, {:list, :held_qualification})
    field(:unavailable, {:list, :unavailable_days})
  end

  query :installers, "The roster, a page at a time",
    reads: :installer_roster,
    by: :planner do
    param(:after, :id,
      optional: true,
      label: "The installer the page starts after; the first page when left out"
    )

    param(:limit, :integer,
      optional: true,
      label: "How many installers at most; 200 when left out, and never more"
    )

    constraint(
      :a_page_of_the_roster,
      "The roster comes by name, at most 200 installers a page, after the installer `after` names"
    )
  end

  query :expiring_qualifications, "Installers whose qualifications expire soon",
    reads: :installer_roster,
    by: :planner do
    param(:as_of, :date, optional: true, label: "From which day; today when left out")
    param(:within_days, :integer, optional: true, label: "How many days ahead; 30 when left out")

    constraint(
      :expiring_within_the_days,
      "An installer is listed when a qualification of theirs is valid on the first day and " <>
        "expires within the days counted from it"
    )
  end

  scenario "a planner registers an installer" do
    command(:register_installer, %{name: "Dan Okafor", region: :midlands})
    expect(:registered, %{name: "Dan Okafor", region: :midlands})
  end

  scenario "a planner links an installer to the person who signs in as them" do
    given(:registered, %{name: "Dan Okafor", region: :north})
    command(:link_person, %{person_id: "person-dan"})
    expect(:person_linked, %{person_id: "person-dan"})
  end

  scenario "only a registered installer is linked to a person" do
    command(:link_person, %{person_id: "person-dan"})
    rejected(:only_a_registered_installer)
  end

  scenario "an installer is not registered twice" do
    given(:registered, %{name: "Dan Okafor", region: :midlands})
    command(:register_installer, %{name: "Daniel Okafor", region: :north})
    rejected(:registered_once)
  end

  scenario "a planner records a fire door certificate" do
    given(:registered, %{name: "Dan Okafor", region: :midlands})
    command(:record_qualification, %{code: :fire_door_installer, valid_until: "2027-06-30"})
    expect(:qualification_recorded, %{code: :fire_door_installer})
  end

  scenario "no qualification for an installer nobody registered" do
    command(:record_qualification, %{code: :electrician, valid_until: "2027-06-30"})
    rejected(:only_a_registered_installer)
  end

  scenario "a planner records a week of leave" do
    given(:registered, %{name: "Dan Okafor", region: :midlands})

    command(:record_unavailability, %{
      unavailable_from: "2026-12-21",
      unavailable_to: "2026-12-24"
    })

    expect(:unavailability_recorded, %{unavailable_from: "2026-12-21"})
  end

  scenario "unavailable days that end before they start are refused" do
    given(:registered, %{name: "Dan Okafor", region: :midlands})

    command(:record_unavailability, %{
      unavailable_from: "2026-12-24",
      unavailable_to: "2026-12-21"
    })

    rejected(:unavailable_days_in_order)
  end

  scenario "the roster lists each installer with what they hold" do
    given(:registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :midlands})

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    given(:registered, %{installer_id: "inst-ana", name: "Ana Kowal", region: :north})
    query(:installers)

    answers([
      %{installer_id: "inst-ana", name: "Ana Kowal", qualifications: []},
      %{
        installer_id: "inst-dan",
        qualifications: [%{code: :fire_door_installer, valid_until: "2027-06-30"}]
      }
    ])
  end

  scenario "the roster comes a page at a time, by name", illustrates: :a_page_of_the_roster do
    given(:registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :midlands})
    given(:registered, %{installer_id: "inst-ana", name: "Ana Kowal", region: :north})
    given(:registered, %{installer_id: "inst-sam", name: "Sam Whitfield", region: :north})
    query(:installers, %{limit: 2})
    answers([%{installer_id: "inst-ana"}, %{installer_id: "inst-dan"}])
  end

  scenario "the next page starts after the installer the last one ended with",
    illustrates: :a_page_of_the_roster do
    given(:registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :midlands})
    given(:registered, %{installer_id: "inst-ana", name: "Ana Kowal", region: :north})
    given(:registered, %{installer_id: "inst-sam", name: "Sam Whitfield", region: :north})
    query(:installers, %{after: "inst-dan", limit: 2})
    answers([%{installer_id: "inst-sam"}])
  end

  scenario "a renewed certificate replaces the one it renews" do
    given(:registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :midlands})

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2026-12-04"
    })

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2029-12-04"
    })

    query(:installers)

    answers([
      %{
        installer_id: "inst-dan",
        qualifications: [%{code: :fire_door_installer, valid_until: "2029-12-04"}]
      }
    ])
  end

  scenario "a certificate expiring in early December is listed in late November",
    illustrates: :expiring_within_the_days do
    given(:registered, %{installer_id: "inst-sam", name: "Sam Whitfield", region: :north})

    given(:qualification_recorded, %{
      installer_id: "inst-sam",
      code: :fire_door_installer,
      valid_until: "2026-12-04"
    })

    given(:registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :midlands})

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    given(:registered, %{installer_id: "inst-old", name: "Lee Barton", region: :north})

    given(:qualification_recorded, %{
      installer_id: "inst-old",
      code: :electrician,
      valid_until: "2026-11-01"
    })

    query(:expiring_qualifications, %{as_of: "2026-11-23"})
    answers([%{installer_id: "inst-sam"}])
  end
end
