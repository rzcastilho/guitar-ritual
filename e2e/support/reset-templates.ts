import { request } from "@playwright/test";

/** Starts the run with no templates, so specs that expect an empty library are not disturbed. */
export default async function globalSetup() {
  const context = await request.newContext({ baseURL: "https://localhost:4443", ignoreHTTPSErrors: true });
  const response = await context.delete("/__test__/team/templates");
  if (response.status() !== 204) throw new Error(`template reset answered ${response.status()}`);
  await context.dispose();
}
