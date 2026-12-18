import { appendFileSync } from "node:fs";
import type { FullConfig, Reporter, Suite } from "@playwright/test/reporter";

/**
 * Playwright skips every project that depends on a failed one, and only counts those tests as "did
 * not run". Projects are no longer chained across groups (e2e/groups.json), so "did not run" now
 * means a setup error, a cancelled job, or a failed project inside the same group. This names the
 * projects, so one failure is not mistaken for the only one: on the console, and as a table on the
 * run's page in GitHub Actions, titled with the group when E2E_GROUP is set. With retries on, it
 * also names every test that passed only on a retry, so a flaky test is not hidden by the green run.
 */
export default class ProjectSummaryReporter implements Reporter {
  private root?: Suite;

  onBegin(_config: FullConfig, suite: Suite) {
    this.root = suite;
  }

  onEnd() {
    const rows = (this.root?.suites ?? []).map((suite) => {
      const tests = suite.allTests();
      // A test skipped by its own spec has a result; one that was never started has none.
      const started = tests.filter((test) => test.results.length > 0);
      const count = (outcome: string) => started.filter((test) => test.outcome() === outcome).length;
      return {
        name: suite.project()?.name ?? suite.title,
        passed: count("expected"),
        flaky: count("flaky"),
        failed: count("unexpected"),
        skipped: count("skipped"),
        notRun: tests.length - started.length,
      };
    });

    const flakyTests = (this.root?.allTests() ?? [])
      .filter((test) => test.outcome() === "flaky")
      .map((test) => {
        const project = test.parent.project()?.name ?? "";
        const file = test.location.file.replace(/^.*\/tests\//, "");
        return `[${project}] ${file}:${test.location.line} › ${test.title}`;
      });
    if (flakyTests.length > 0) console.log(`\n${flakyTests.length} flaky test(s), passed only on a retry:\n${flakyTests.map((t) => `  ${t}`).join("\n")}`);

    const notRun = rows.filter((row) => row.notRun > 0);
    const warning =
      notRun.length > 0
        ? `${notRun.length} project(s) have tests that did not run, so their state is unknown: ` +
          notRun.map((row) => `${row.name} (${row.notRun})`).join(", ")
        : "";
    // Nothing started: `--list`, or a setup error that Playwright already prints.
    const anyStarted = rows.some((row) => row.passed + row.flaky + row.failed + row.skipped > 0);
    if (warning && anyStarted) console.log(`\n${warning}`);

    const summaryFile = process.env.GITHUB_STEP_SUMMARY;
    if (!summaryFile || rows.length === 0) return;
    const group = process.env.E2E_GROUP;
    const table = [
      group ? `### Browser suite: ${group}` : "### Browser suite",
      "",
      ...(warning ? ["> [!WARNING]", `> ${warning}`, ""] : []),
      "| Project | Passed | Flaky | Failed | Skipped | Did not run |",
      "|---|---|---|---|---|---|",
      ...rows.map((r) => `| ${r.name} | ${r.passed} | ${r.flaky} | ${r.failed} | ${r.skipped} | ${r.notRun} |`),
      ...(flakyTests.length > 0 ? ["", "#### Flaky: passed only on a retry", "", ...flakyTests.map((t) => `- \`${t}\``)] : []),
    ];
    appendFileSync(summaryFile, table.join("\n") + "\n");
  }
}
