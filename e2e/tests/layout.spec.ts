import { test } from "@playwright/test";
import { signIn } from "../support/auth";
import { SCREENS, isGated, isServed } from "../support/screens";
import { expectLayoutSound } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";
import { expandText } from "../support/expansion";

for (const path of SCREENS) {
  for (const width of [320, 768, 1920]) {
    test(`${path} at ${width}px: sound layout, 44px targets, and +40% text`, async ({ page, request }) => {
      test.skip(!(await isServed(request, path)), "screen not served yet");
      await page.setViewportSize({ width, height: 900 });
      if (isGated(path)) await signIn(page);
      await page.goto(path);
      await expectLayoutSound(page);
      await expectTargetsLargeEnough(page);

      await expandText(page);
      await expectLayoutSound(page);
      await expectTargetsLargeEnough(page);
    });
  }
}
