defmodule FretmonkWeb.LimitComponents do
  @moduledoc """
  Components of the free-tier limits (feature 068): the Neutral "Limit" notice that explains a
  refused action, and the read-only Tag of an item kept above the limit.

  Every number shown is passed in by the caller, which reads it from `Fretmonk.Entitlements`;
  this module holds none.
  """
  use Phoenix.Component
  alias Phoenix.LiveView.JS
  use Gettext, backend: FretmonkWeb.Gettext

  import FretmonkWeb.CoreComponents, only: [icon: 1]

  @kinds [
    :exercises,
    :plans,
    :active_plans,
    :clips,
    :tablatures,
    :read_only_plan,
    :read_only_exercise,
    :history
  ]

  @doc """
  The Neutral notice of a limit (contracts/ui-limits.md): a lead phrase naming the limit with
  its number, what to do now, and the Pro line. It carries no price and no purchase link
  (FR-005, FR-023). `role="alert"` and the focus on appearance make assistive technology
  announce it at once.

  `limit` is always read from `Fretmonk.Entitlements`. `count` is the current count, used for
  "delete N" when the account is at or over the limit.
  """
  attr :id, :string, required: true
  attr :kind, :atom, values: @kinds, required: true
  attr :limit, :integer, required: true
  attr :count, :integer, default: nil
  attr :rest, :global

  def limit_notice(assigns) do
    assigns = assign(assigns, :to_delete, to_delete(assigns.count, assigns.limit))

    ~H"""
    <div
      id={@id}
      class="notice notice-neutral limit-notice"
      role="alert"
      tabindex="-1"
      phx-mounted={JS.focus()}
      {@rest}
    >
      <.icon name="hero-information-circle" class="notice-icon" />
      <p class="notice-body">
        <strong class="notice-title">{lead(@kind, @limit)}</strong>
        {todo(@kind, @to_delete)} {pro_raises()}
      </p>
    </div>
    """
  end

  @doc """
  The Tag of an item kept above the limit and now read-only (`02-components.md` § 8, Tag).
  """
  attr :id, :string, required: true
  attr :rest, :global

  def read_only_tag(assigns) do
    ~H"""
    <span id={@id} class="tag read-only-tag" {@rest}>{dgettext("limits", "limits.tag.read_only")}</span>
    """
  end

  # How many to delete to make room for one more (R-12): `count - limit + 1`, at least 1.
  defp to_delete(nil, _limit), do: 1
  defp to_delete(count, limit), do: max(count - limit + 1, 1)

  defp lead(:exercises, n),
    do: dngettext("limits", "limits.exercises", "limits.exercises", n, count: n)

  defp lead(:plans, n), do: dngettext("limits", "limits.plans", "limits.plans", n, count: n)

  defp lead(:active_plans, n),
    do: dngettext("limits", "limits.active_plans", "limits.active_plans", n, count: n)

  defp lead(:clips, n), do: dngettext("limits", "limits.clips", "limits.clips", n, count: n)

  defp lead(:tablatures, n),
    do: dngettext("limits", "limits.tablatures", "limits.tablatures", n, count: n)

  defp lead(:history, n), do: dngettext("limits", "limits.history", "limits.history", n, count: n)

  defp lead(:read_only_plan, n),
    do: dngettext("limits", "limits.read_only_plan", "limits.read_only_plan", n, count: n)

  defp lead(:read_only_exercise, n),
    do:
      dngettext(
        "limits",
        "limits.read_only_exercise",
        "limits.read_only_exercise",
        n,
        count: n
      )

  defp todo(kind, to_delete) when kind in [:exercises, :plans],
    do:
      dngettext(
        "limits",
        "limits.do.delete_to_make_room",
        "limits.do.delete_to_make_room",
        to_delete,
        count: to_delete
      )

  defp todo(:active_plans, _), do: dgettext("limits", "limits.do.deactivate")

  defp todo(kind, _) when kind in [:clips, :tablatures],
    do: dgettext("limits", "limits.do.remove_material")

  defp todo(kind, _) when kind in [:read_only_plan, :read_only_exercise],
    do: dgettext("limits", "limits.do.read_only")

  defp todo(:history, _), do: dgettext("limits", "limits.do.history")

  defp pro_raises, do: dgettext("limits", "limits.pro_raises")
end
