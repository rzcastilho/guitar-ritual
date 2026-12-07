defmodule GuitarRitualWeb.CatalogCoverageTest do
  @moduledoc """
  No interface text outside the catalog (FR-010, R-10): with a locale that has
  no translations Gettext returns the msgid, so every visible text must look
  like a catalog key (data-model.md § 2).
  """
  use GuitarRitualWeb.ConnCase, async: true

  import Phoenix.Template, only: [render_to_string: 4]

  @key_pattern ~r/^[a-z0-9_]+(\.[a-z0-9_]+)+$/
  @text_attributes ~w(aria-label title alt placeholder aria-description aria-placeholder)
  @skipped_tags ~w(script style)

  setup do
    Gettext.put_locale(GuitarRitualWeb.Gettext, "en")
    :ok
  end

  @internal [:plan, :practice, :exercises]

  @screens [
    sign_in: "/",
    terms: "/terms",
    privacy: "/privacy",
    offline: "/offline",
    plan: "/plan",
    practice: "/practice",
    exercises: "/exercises",
    not_found: "/no-such-page"
  ]

  for {name, path} <- @screens do
    test "#{name} shows only catalog keys", %{conn: conn} do
      conn =
        if unquote(name) in @internal do
          conn |> log_in_user(user_fixture()) |> get(unquote(path))
        else
          get(conn, unquote(path))
        end

      assert_only_catalog_keys(conn.resp_body)
    end
  end

  test "server error page shows only catalog keys" do
    html = render_to_string(GuitarRitualWeb.ErrorHTML, "500", "html", [])
    assert_only_catalog_keys(html)
  end

  defp assert_only_catalog_keys(html) do
    document = LazyHTML.from_document(html)
    texts = document |> LazyHTML.to_tree() |> collect([])

    assert texts != []

    for text <- texts, part <- text |> String.split("·") |> Enum.map(&String.trim/1) do
      assert part =~ @key_pattern, "text outside the catalog: #{inspect(part)}"
    end
  end

  defp collect(nodes, acc) when is_list(nodes), do: Enum.reduce(nodes, acc, &collect/2)

  defp collect(text, acc) when is_binary(text) do
    case String.trim(text) do
      "" -> acc
      trimmed -> [trimmed | acc]
    end
  end

  defp collect({tag, _attrs, _children}, acc) when tag in @skipped_tags, do: acc

  # The visitor's own name and email are data, not interface text.
  defp collect({_tag, attrs, children}, acc) do
    if List.keymember?(attrs, "data-user-data", 0),
      do: acc,
      else: collect_element(attrs, children, acc)
  end

  defp collect(_other, acc), do: acc

  defp collect_element(attrs, children, acc) do
    attr_texts =
      for {name, value} <- attrs, name in @text_attributes, String.trim(value) != "", do: value

    collect(children, attr_texts ++ acc)
  end
end
