import { test, expect } from "@playwright/test";

// US5: the health check answers `up` over HTTPS.
test("/health returns up over HTTPS", async ({ request }) => {
  const response = await request.get("/health");
  expect(response.status()).toBe(200);
  expect(await response.text()).toBe("up");
  expect(response.headers()["cache-control"]).toBe("no-store");
  expect(response.headers()["content-type"]).toContain("text/plain");
});
