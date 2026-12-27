import { expect, type Page } from "@playwright/test";

export type FeatureUseRow = { feature: string; date: string; mine: true };

async function csrf(page: Page) {
  return (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
}

/** The signed-in account's feature-use rows, straight from the server (no id is returned). */
export async function featureUseRows(page: Page): Promise<FeatureUseRow[]> {
  const response = await page.request.get("/__test__/metrics/feature-use");
  expect(response.status()).toBe(200);
  return response.json();
}

/** Makes the next feature-use write fail once on the server (answered 503). */
export async function failNextFeatureUse(page: Page) {
  const response = await page.request.post("/__test__/metrics/fail-next-feature-use", {
    form: { _csrf_token: await csrf(page) },
  });
  expect(response.status()).toBeLessThan(300);
}

const DB_NAME = "fretmonk-feature-use";

/** Puts a raw record into the device store of the page (creating it as the app does). */
export async function putDeviceRecord(page: Page, record: Record<string, unknown>) {
  await page.evaluate(
    ([name, value]) =>
      new Promise<void>((resolve, reject) => {
        const open = indexedDB.open(name as string, 1);
        open.onupgradeneeded = () => open.result.createObjectStore("events", { keyPath: "key" });
        open.onerror = () => reject(open.error);
        open.onsuccess = () => {
          const tx = open.result.transaction("events", "readwrite");
          tx.objectStore("events").put(value);
          tx.oncomplete = () => {
            open.result.close();
            resolve();
          };
          tx.onerror = () => reject(tx.error);
        };
      }),
    [DB_NAME, record] as const,
  );
}

/** Every record of the device store of the page. */
export async function deviceRecords(page: Page): Promise<{ key: string; owner: string; feature: string; date: string; state: string }[]> {
  return page.evaluate(
    (name) =>
      new Promise((resolve, reject) => {
        const open = indexedDB.open(name, 1);
        open.onupgradeneeded = () => open.result.createObjectStore("events", { keyPath: "key" });
        open.onerror = () => reject(open.error);
        open.onsuccess = () => {
          const req = open.result.transaction("events", "readonly").objectStore("events").getAll();
          req.onsuccess = () => {
            open.result.close();
            resolve(req.result as never);
          };
          req.onerror = () => reject(req.error);
        };
      }),
    DB_NAME,
  );
}
