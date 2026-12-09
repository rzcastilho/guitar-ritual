import { test, expect } from "@playwright/test";
import { ageSession, signIn } from "../support/auth";

// US5: session expiry returns the user to where they were.

const FOURTEEN_DAYS_MINUTES = 14 * 24 * 60;

test("US5-1/2/4: an expired session returns to the same screen and keeps device data", async ({ page }) => {
  await signIn(page, { sub: "e2e-expiry" });
  await page.goto("/practice");

  const userId = await page.locator("body").getAttribute("data-user-id");
  expect(userId).toBeTruthy();

  await page.evaluate(async () => {
    localStorage.setItem("e2e-marker", "kept");
    await new Promise<void>((resolve, reject) => {
      const open = indexedDB.open("e2e-marker-db", 1);
      open.onupgradeneeded = () => open.result.createObjectStore("s");
      open.onsuccess = () => {
        const tx = open.result.transaction("s", "readwrite");
        tx.objectStore("s").put("kept", "marker");
        tx.oncomplete = () => resolve();
        tx.onerror = () => reject(tx.error);
      };
      open.onerror = () => reject(open.error);
    });
  });

  await ageSession(page, FOURTEEN_DAYS_MINUTES + 1);

  await page.goto("/exercises");
  await expect(page).toHaveURL(/\/sign-in\?return_to=%2Fexercises$/);
  await expect(page.locator("#notice-restricted")).toBeVisible();

  await signIn(page, { sub: "e2e-expiry" }, /\/exercises$/, "/sign-in?return_to=%2Fexercises");

  await expect(page.locator("body")).toHaveAttribute("data-user-id", userId!);
  expect(await page.evaluate(() => localStorage.getItem("e2e-marker"))).toBe("kept");
  const idb = await page.evaluate(
    () =>
      new Promise<string>((resolve, reject) => {
        const open = indexedDB.open("e2e-marker-db", 1);
        open.onsuccess = () => {
          const get = open.result.transaction("s").objectStore("s").get("marker");
          get.onsuccess = () => resolve(get.result);
          get.onerror = () => reject(get.error);
        };
        open.onerror = () => reject(open.error);
      }),
  );
  expect(idb).toBe("kept");
});
