import { test, expect, request } from "@playwright/test";

// FR-006: every unencrypted request is permanently redirected to HTTPS.
const paths = ["/", "/terms", "/privacy", "/health", "/plan"];

for (const path of paths) {
  test(`http ${path} -> 301 to https`, async () => {
    const ctx = await request.newContext({ ignoreHTTPSErrors: true });
    const res = await ctx.get(`http://localhost:4080${path}`, { maxRedirects: 0 });
    expect(res.status()).toBe(301);
    const location = res.headers()["location"];
    expect(location).toMatch(new RegExp(`^https://[^/]+${path}$`));
    await ctx.dispose();
  });
}

test("HTTPS responses carry HSTS", async ({ request }) => {
  const res = await request.get("/");
  expect(res.headers()["strict-transport-security"]).toContain("max-age=31536000");
});
