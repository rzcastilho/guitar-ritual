import { request } from "@playwright/test";

/** Starts the run with no plans and no templates, so specs that expect an empty library are not disturbed. */
export default async function globalSetup() {
  const context = await request.newContext({ baseURL: `https://localhost:${process.env.E2E_HTTPS_PORT ?? "4443"}`, ignoreHTTPSErrors: true });
  // Gallery blocks restrict template deletion, so plans are reset first.
  const plans = await context.delete("/__test__/team/plans");
  if (plans.status() !== 204) throw new Error(`plan reset answered ${plans.status()}`);
  const response = await context.delete("/__test__/team/templates");
  if (response.status() !== 204) throw new Error(`template reset answered ${response.status()}`);
  await context.dispose();
}
