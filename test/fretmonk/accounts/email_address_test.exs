defmodule Fretmonk.Accounts.EmailAddressTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Accounts.EmailAddress

  # An address of exactly `bytes` bytes: `<local>@example.com`.
  defp address_of(bytes) do
    domain = "@example.com"
    String.duplicate("a", bytes - byte_size(domain)) <> domain
  end

  test "trims and lower-cases" do
    assert EmailAddress.normalize("  Ana.Silva@Example.COM \n") == {:ok, "ana.silva@example.com"}
  end

  test "keeps plus tags and dots as typed" do
    assert EmailAddress.normalize("a.b+tag@example.com") == {:ok, "a.b+tag@example.com"}
  end

  test "accepts a hyphenated, multi-label and punycode domain" do
    assert EmailAddress.normalize("a@mail.my-host.example.co") ==
             {:ok, "a@mail.my-host.example.co"}

    assert EmailAddress.normalize("a@xn--bcher-kva.example") == {:ok, "a@xn--bcher-kva.example"}
  end

  test "accepts 254 bytes and refuses 255" do
    assert {:ok, _} = EmailAddress.normalize(address_of(254))
    assert EmailAddress.normalize(address_of(255)) == :error
  end

  test "refuses a value without @" do
    assert EmailAddress.normalize("example.com") == :error
  end

  test "refuses two @" do
    assert EmailAddress.normalize("a@b@example.com") == :error
  end

  test "refuses an empty local part" do
    assert EmailAddress.normalize("@example.com") == :error
  end

  test "refuses empty input and blank input" do
    assert EmailAddress.normalize("") == :error
    assert EmailAddress.normalize("   ") == :error
  end

  test "refuses whitespace and control characters inside" do
    assert EmailAddress.normalize("a b@example.com") == :error
    assert EmailAddress.normalize("a\tb@example.com") == :error
    assert EmailAddress.normalize("a\u0000b@example.com") == :error
    assert EmailAddress.normalize("a\r\nb@example.com") == :error
    assert EmailAddress.normalize("a@exa mple.com") == :error
  end

  test "refuses a domain without a dot" do
    assert EmailAddress.normalize("a@localhost") == :error
  end

  test "refuses an empty label" do
    assert EmailAddress.normalize("a@example..com") == :error
    assert EmailAddress.normalize("a@.example.com") == :error
    assert EmailAddress.normalize("a@example.com.") == :error
  end

  test "refuses a Unicode domain" do
    assert EmailAddress.normalize("a@bücher.example") == :error
  end

  test "refuses characters outside a-z, 0-9 and - in a label" do
    assert EmailAddress.normalize("a@exa_mple.com") == :error
  end

  test "refuses a value that is not a binary" do
    assert EmailAddress.normalize(nil) == :error
    assert EmailAddress.normalize(42) == :error
    assert EmailAddress.normalize(%{"email" => "a@example.com"}) == :error
    assert EmailAddress.normalize(["a@example.com"]) == :error
  end

  test "refuses invalid UTF-8" do
    assert EmailAddress.normalize(<<"a", 0xFF, "@example.com">>) == :error
  end
end
