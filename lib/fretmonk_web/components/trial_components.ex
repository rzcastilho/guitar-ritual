defmodule FretmonkWeb.TrialComponents do
  @moduledoc """
  Components of the 14-day Pro trial (spec 072).

  `trial_announcement/1` is the on-screen notice of the opening (FR-024, R-09): an informational
  notice at the top of the page content of every screen of the internal frame, until the person
  dismisses it. It sits in the shell, above the page, and is not part of any practice session area.
  """
  use FretmonkWeb, :html

  alias Fretmonk.Entitlements
  alias FretmonkWeb.Format

  attr :announcement, :map, required: true, doc: "`Fretmonk.Billing.Trials.announcement/1`"
  attr :locale, :string, required: true

  def trial_announcement(assigns) do
    ~H"""
    <section
      id="trial-announcement"
      class="trial-announcement"
      role="status"
      aria-labelledby="trial-announcement-heading"
    >
      <h2 id="trial-announcement-heading" class="trial-announcement-heading">
        {ngettext(
          "trial.announcement.heading.one",
          "trial.announcement.heading.other",
          Entitlements.trial_days()
        )}
      </h2>
      <p class="trial-announcement-line">{gettext("trial.announcement.tiers")}</p>
      <p id="trial-announcement-trial" class="trial-announcement-line">
        {ngettext(
          "trial.announcement.trial.one",
          "trial.announcement.trial.other",
          Entitlements.trial_days(),
          date: Format.day(@announcement.ends_at, @locale)
        )}
      </p>
      <p class="trial-announcement-line">{gettext("trial.announcement.no_charge")}</p>
      <p class="trial-announcement-line">{gettext("trial.announcement.nothing_deleted")}</p>
      <div class="trial-announcement-actions">
        <.link
          id="trial-announcement-plans"
          navigate={~p"/account/pro"}
          class="outline-button trial-announcement-action"
        >
          {gettext("trial.announcement.plans")}
        </.link>
        <.form
          for={%{}}
          id="trial-announcement-dismiss"
          action={~p"/account/trial-announcement/dismiss"}
          method="post"
        >
          <button
            type="submit"
            id="trial-announcement-dismiss-button"
            class="outline-button trial-announcement-action"
          >
            {gettext("trial.announcement.dismiss")}
          </button>
        </.form>
      </div>
    </section>
    """
  end
end
