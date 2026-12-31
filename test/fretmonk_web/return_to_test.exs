defmodule FretmonkWeb.ReturnToTest do
  use ExUnit.Case, async: true

  alias FretmonkWeb.ReturnTo

  @accepted [
    {"/plan", "/plan"},
    {"/practice", "/practice"},
    {"/exercises?tab=scales&page=2", "/exercises?tab=scales&page=2"},
    {"/plan?x=1#section", "/plan?x=1"},
    {"/terms", "/terms"},
    # Lookalikes of the excluded paths are ordinary destinations
    {"/signing-in", "/signing-in"},
    {"/account/names", "/account/names"},
    {"/gallery/plans/week", "/gallery/plans/week"},
    {"/gallery/plans/week?level=beginner&topic=scales",
     "/gallery/plans/week?level=beginner&topic=scales"},
    {"/gallery/plans/week/exercises/chromatic-1-2-3-4",
     "/gallery/plans/week/exercises/chromatic-1-2-3-4"},
    {"/gallery/publications/0f0e0d0c-0b0a-4000-8000-000000000000?level=beginner",
     "/gallery/publications/0f0e0d0c-0b0a-4000-8000-000000000000?level=beginner"}
  ]

  @rejected [
    "//evil.com",
    "//evil.com/plan",
    "/\\evil.com",
    "\\\\evil.com",
    "https://evil.com/plan",
    "http://evil.com",
    "javascript:alert(1)",
    "%2F%2Fevil.com",
    "/%2F%2Fevil.com",
    "/%5Cevil.com",
    "\t/plan",
    "/pl\nan",
    " /plan",
    "plan",
    "",
    "/",
    "/sign-in",
    "/sign-in?x=1",
    "/sign-in/",
    "/sign-in/email",
    "/sign-in/email/sent",
    "/sign-in/email/sent?x=1",
    "/sign-in/anything/else",
    "/%73ign-in/email/sent",
    "/account/name",
    "/account/name/",
    "/account/name?return_to=%2Fplan",
    "/%61ccount/name",
    "/%73ign-in",
    "/sign-out",
    "/sign-out/",
    "/auth/google",
    "/auth/google/callback",
    "/auth",
    "/__simulated_google/authorize",
    "/__test__/boom",
    "//",
    "/plan\\x",
    nil,
    :plan,
    123,
    %{"a" => "b"}
  ]

  for {input, expected} <- @accepted do
    test "accepts #{inspect(input)}" do
      assert ReturnTo.sanitize(unquote(input)) == unquote(expected)
    end
  end

  for input <- @rejected do
    test "rejects #{inspect(input)}" do
      assert ReturnTo.sanitize(unquote(Macro.escape(input))) == nil
    end
  end

  test "rejects values longer than 2048 bytes" do
    assert ReturnTo.sanitize("/plan?q=" <> String.duplicate("a", 2048)) == nil
    assert ReturnTo.sanitize("/plan?q=" <> String.duplicate("a", 100)) =~ "/plan?q="
  end

  test "is idempotent" do
    once = ReturnTo.sanitize("/exercises?tab=1")
    assert ReturnTo.sanitize(once) == once
  end
end
