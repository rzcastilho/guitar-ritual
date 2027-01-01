defmodule Fretmonk.Billing.SignatureTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Billing.Signature

  @secret "whsec_test"
  @body ~s({"id":"evt_1"})
  @now 1_800_000_000

  defp hmac(secret, t, body),
    do: :crypto.mac(:hmac, :sha256, secret, "#{t}.#{body}") |> Base.encode16(case: :lower)

  test "a correct signature within the tolerance verifies" do
    header = "t=#{@now},v1=#{hmac(@secret, @now, @body)}"
    assert :ok = Signature.verify(header, @body, @secret, @now)
  end

  test "sign/3 makes a header verify/4 accepts" do
    assert :ok = Signature.verify(Signature.sign(@secret, @body, @now), @body, @secret, @now)
  end

  test "a missing header or a missing t is refused" do
    assert {:error, :missing} = Signature.verify(nil, @body, @secret, @now)

    assert {:error, :missing} =
             Signature.verify("v1=#{hmac(@secret, @now, @body)}", @body, @secret, @now)
  end

  test "a non-integer t is refused" do
    assert {:error, :bad_timestamp} = Signature.verify("t=abc,v1=00", @body, @secret, @now)
    assert {:error, :bad_timestamp} = Signature.verify("t=12.5,v1=00", @body, @secret, @now)
  end

  test "a timestamp more than 300 s from now is refused, 300 s exactly is accepted" do
    old = @now - 301

    assert {:error, :stale} =
             Signature.verify("t=#{old},v1=#{hmac(@secret, old, @body)}", @body, @secret, @now)

    future = @now + 301

    assert {:error, :stale} =
             Signature.verify(
               "t=#{future},v1=#{hmac(@secret, future, @body)}",
               @body,
               @secret,
               @now
             )

    edge = @now - 300

    assert :ok =
             Signature.verify("t=#{edge},v1=#{hmac(@secret, edge, @body)}", @body, @secret, @now)
  end

  test "a wrong HMAC, a wrong secret and an altered body are refused" do
    assert {:error, :mismatch} =
             Signature.verify("t=#{@now},v1=#{String.duplicate("0", 64)}", @body, @secret, @now)

    header = "t=#{@now},v1=#{hmac("other", @now, @body)}"
    assert {:error, :mismatch} = Signature.verify(header, @body, @secret, @now)

    header = "t=#{@now},v1=#{hmac(@secret, @now, @body)}"
    assert {:error, :mismatch} = Signature.verify(header, @body <> " ", @secret, @now)
  end

  test "any one of several v1 signatures may match" do
    good = hmac(@secret, @now, @body)
    header = "t=#{@now},v1=#{String.duplicate("a", 64)},v1=#{good}"
    assert :ok = Signature.verify(header, @body, @secret, @now)

    assert {:error, :mismatch} =
             Signature.verify("t=#{@now},v1=aa,v1=bb", @body, @secret, @now)
  end

  test "a header with no v1 is refused" do
    assert {:error, :mismatch} = Signature.verify("t=#{@now},v0=abc", @body, @secret, @now)
  end
end
