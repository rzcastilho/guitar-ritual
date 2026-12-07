import type { Page } from "@playwright/test";

// Simulates translation growth: lengthens every text node by 40 %.
export async function expandText(page: Page) {
  await page.evaluate(() => {
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    const nodes: Text[] = [];
    for (let n = walker.nextNode(); n; n = walker.nextNode()) nodes.push(n as Text);
    for (const node of nodes) {
      const text = node.textContent ?? "";
      if (!text.trim()) continue;
      const extra = Math.ceil(text.length * 0.4);
      node.textContent = text + " " + "x".repeat(Math.max(extra - 1, 0)).replace(/(.{6})/g, "$1 ");
    }
  });
}
