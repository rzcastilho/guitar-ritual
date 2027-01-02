defmodule FretmonkWeb.LimitComponents do
  @moduledoc """
  Components of the free-tier limits (feature 068): the Neutral "Limit" notice that explains a
  refused action, and the read-only Tag of an item kept above the limit. Feature 069 adds the
  same notice for a refused write of Pro material, `pro_notice/1`.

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

  @pro_parts [:audio, :region, :caged, :drawing, :note_reader]

  @doc """
  The value of `data-locked-tools` (feature 069, contracts/client-capabilities.md): the JSON
  array of the Pro tools the scope's stored tier lacks, `"[]"` on Pro. Read from
  `Fretmonk.Entitlements.locked_tools/1` only; nothing the client sent is consulted (FR-012).
  """
  @spec locked_tools_attr(Fretmonk.Entitlements.subject()) :: String.t()
  def locked_tools_attr(subject),
    do: subject |> Fretmonk.Entitlements.locked_tools() |> Phoenix.json_library().encode!()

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
  The notice of a refused write of Pro material (feature 069, contracts/ui-pro-tools.md): the
  same Neutral, Limit-style notice as `limit_notice/1`. A lead phrase names the Pro part that
  was refused, then what to do now. It carries no price, no purchase link and no number
  (FR-004, FR-010). `role="alert"` and the focus on appearance make assistive technology
  announce it at once.

  `part` is one of `:audio`, `:region`, `:caged`, `:drawing`, `:note_reader`; the texts live in
  the Gettext domain `pro`.
  """
  attr :id, :string, required: true
  attr :part, :atom, values: @pro_parts, required: true
  attr :rest, :global

  def pro_notice(assigns) do
    ~H"""
    <div
      id={@id}
      class="notice notice-neutral limit-notice pro-notice"
      role="alert"
      tabindex="-1"
      phx-mounted={JS.focus()}
      {@rest}
    >
      <.icon name="hero-information-circle" class="notice-icon" />
      <p class="notice-body">
        <strong class="notice-title">{pro_lead(@part)}</strong>
        {dgettext("pro", "pro.error.what_to_do")}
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

  defp pro_lead(:audio), do: dgettext("pro", "pro.error.audio_changed")
  defp pro_lead(:region), do: dgettext("pro", "pro.error.region_changed")
  defp pro_lead(:caged), do: dgettext("pro", "pro.error.caged_changed")
  defp pro_lead(:drawing), do: dgettext("pro", "pro.error.drawing_changed")
  defp pro_lead(:note_reader), do: dgettext("pro", "pro.error.note_reader")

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
