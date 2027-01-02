import type { Page } from "@playwright/test";

// Simulates translation growth: lengthens every text node by 40 %.
export async function expandText(page: Page) {
  // The LiveView join renders the server's text again: expanding before it would be undone.
  if (await page.locator("[data-phx-main]").count()) await page.locator("[data-phx-main].phx-connected").waitFor({ state: "attached" });
  await page.evaluate(() => {
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    const nodes: Text[] = [];
    for (let n = walker.nextNode(); n; n = walker.nextNode()) nodes.push(n as Text);
    for (const node of nodes) {
      const text = node.textContent ?? "";
      if (!text.trim()) continue;
      // The template's indentation is not text: only what the reader sees grows.
      const extra = Math.ceil(text.trim().replace(/\s+/g, " ").length * 0.4);
      node.textContent = text + " " + "x".repeat(Math.max(extra - 1, 0)).replace(/(.{6})/g, "$1 ");
    }
  });
}
