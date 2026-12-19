// Coverage check for the browser groups (specs/047-split-the-browser-suite-into/contracts/coverage-check.md).
//
//   npm --prefix e2e run check:groups              every spec is run by exactly one project, in one group
//   npm --prefix e2e run check:groups -- --union   also: the groups' tests add up to the whole suite,
//                                                  and no group lists more than MAX_GROUP_TESTS tests
//
// Needs no server, no database and no browser: `playwright test --list` loads the config and the
// specs only. It prints every violation, one line each, and exits 1 if there is any.
import { spawnSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";

// Constitution, Development Workflow: a group that outgrows this is split by feature area.
const MAX_GROUP_TESTS = 400;

type Group = { name: string; projects: string[]; workers?: number };
type ListedSuite = { title: string; file?: string; suites?: ListedSuite[]; specs?: ListedSpec[] };
type ListedSpec = { title: string; file: string; tests: { projectName: string }[] };
type Listing = { projects: Map<string, Set<string>>; ids: string[] };

const e2eDir = join(import.meta.dirname, "..");
process.chdir(e2eDir);

const violations: string[] = [];
const fail = (line: string) => violations.push(line);
const finish = (): never => {
  for (const line of violations) console.error(line);
  console.error(`browser groups: ${violations.length} problem${violations.length === 1 ? "" : "s"}`);
  process.exit(1);
};

// ---- groups.json ---------------------------------------------------------------------------------

const groups = readGroups();
if (violations.length > 0) finish();

function readGroups(): Group[] {
  let parsed: { groups?: unknown };
  try {
    parsed = JSON.parse(readFileSync("groups.json", "utf8"));
  } catch (error) {
    fail(`groups.json cannot be read: ${(error as Error).message}`);
    return [];
  }
  if (!Array.isArray(parsed.groups) || parsed.groups.length === 0) {
    fail("groups.json: `groups` must be a non-empty array");
    return [];
  }
  const names = new Set<string>();
  for (const [index, group] of (parsed.groups as Partial<Group>[]).entries()) {
    const label = `groups.json: groups[${index}]`;
    if (typeof group.name !== "string" || !/^[a-z][a-z0-9-]*$/.test(group.name)) {
      fail(`${label}: \`name\` must match ^[a-z][a-z0-9-]*$`);
    } else if (names.has(group.name)) {
      fail(`${label}: duplicate group name ${group.name}`);
    } else {
      names.add(group.name);
    }
    const projects = group.projects;
    if (
      !Array.isArray(projects) ||
      projects.length === 0 ||
      !projects.every((name) => typeof name === "string" && name.length > 0)
    ) {
      fail(`${label}: \`projects\` must be a non-empty array of project names`);
    }
    if (group.workers !== undefined && !(Number.isInteger(group.workers) && group.workers > 0)) {
      fail(`${label}: \`workers\` must be a positive integer`);
    }
  }
  return parsed.groups as Group[];
}

// ---- playwright --list ---------------------------------------------------------------------------

// Lists in split mode, so the config has no cross-group dependencies and `--project` of one group
// lists exactly that group. Without `--project`, every project is listed.
function list(group: string, projects: string[] = []): Listing {
  const args = ["playwright", "test", "--list", "--reporter=json", ...projects.map((p) => `--project=${p}`)];
  const run = spawnSync("npx", args, {
    cwd: e2eDir,
    env: { ...process.env, E2E_GROUP: group },
    encoding: "utf8",
    maxBuffer: 512 * 1024 * 1024,
  });
  let json: { suites: ListedSuite[]; errors?: { message?: string }[] } | undefined;
  try {
    json = JSON.parse(run.stdout);
  } catch {
    // Not JSON: the config threw while loading. Its own message names the violation.
  }
  if (run.status !== 0 || !json || (json.errors?.length ?? 0) > 0) {
    const text = [run.stderr, ...(json?.errors ?? []).map((e) => e.message ?? "")].join("\n");
    const errors = [...text.matchAll(/^(?:Error: )(.+)$/gm)].map((match) => match[1]);
    for (const line of errors.length > 0 ? errors : [text.trim() || "playwright test --list failed"]) fail(line);
    return finish();
  }
  const listing: Listing = { projects: new Map(), ids: [] };
  const visit = (suite: ListedSuite, path: string[]) => {
    for (const spec of suite.specs ?? []) {
      const projectNames = new Set(spec.tests.map((test) => test.projectName));
      for (const name of projectNames) {
        if (!listing.projects.has(name)) listing.projects.set(name, new Set());
        listing.projects.get(name)!.add(spec.file);
      }
      // Project-independent: the same test in two projects is one ID, so a test run twice shows up
      // as an ID that occurs twice across the groups.
      for (const _ of projectNames) listing.ids.push([spec.file, ...path, spec.title].join(" › "));
    }
    for (const child of suite.suites ?? []) visit(child, [...path, child.title]);
  };
  for (const fileSuite of json.suites) visit(fileSuite, []);
  return listing;
}

// ---- checks --------------------------------------------------------------------------------------

const firstGroup = groups[0].name;
const whole = list(firstGroup);

// Config as Playwright sees it in split mode: project names, their dependencies, the read-only list.
process.env.E2E_GROUP = firstGroup;
const config = await import("../playwright.config.ts");
const configProjects: { name: string; dependencies?: string[] }[] = config.default.projects ?? [];
const readOnly: string[] = config.GALLERY_READ_ONLY ?? [];

const groupOf = (project: string) => groups.filter((group) => group.projects.includes(project)).map((g) => g.name);
const projectNames = configProjects.map((project) => project.name);

for (const group of groups) {
  for (const project of group.projects) {
    if (!projectNames.includes(project)) fail(`group entry matches no project: ${group.name} → ${project}`);
  }
}
for (const project of projectNames) {
  const owners = groupOf(project);
  if (owners.length === 0) fail(`project in no group: ${project}`);
  if (owners.length > 1) fail(`project in more than one group: ${project} (${owners.join(", ")})`);
}
for (const group of groups) {
  for (const project of group.projects) {
    if (projectNames.includes(project) && (whole.projects.get(project)?.size ?? 0) === 0) {
      fail(`group entry matches no spec: ${group.name} → ${project}`);
    }
  }
}
for (const project of configProjects) {
  for (const dependency of project.dependencies ?? []) {
    const [own] = groupOf(project.name);
    const [other] = groupOf(dependency);
    if (own !== other) {
      fail(`cross-group dependency: ${project.name} (${own}) → ${dependency} (${other ?? "no group"})`);
    }
  }
}

const specsOnDisk = readdirSync(join(e2eDir, "tests"), { recursive: true, encoding: "utf8" })
  .filter((file) => file.endsWith(".spec.ts"))
  .map((file) => file.split("\\").join("/"))
  .sort();
const runBy = new Map<string, string[]>();
for (const [project, files] of whole.projects) {
  for (const file of files) runBy.set(file, [...(runBy.get(file) ?? []), project]);
}
for (const file of specsOnDisk) {
  const projects = runBy.get(file) ?? [];
  const owners = [...new Set(projects.flatMap(groupOf))];
  if (projects.length === 0) fail(`spec in no group: ${file}`);
  else if (owners.length > 1) fail(`spec in more than one group: ${file} (${owners.join(", ")})`);
  else if (projects.length > 1) fail(`spec in more than one project: ${file} (${projects.join(", ")})`);
}
for (const name of readOnly) {
  if (!existsSync(join(e2eDir, "tests", `${name}.spec.ts`))) fail(`read-only list names a missing spec: ${name}.spec.ts`);
}

// ---- union of the groups ---------------------------------------------------------------------------

const counts: [string, number][] = [];
if (process.argv.includes("--union")) {
  const seen = new Map<string, string>();
  for (const group of groups) {
    const listing = list(group.name, group.projects);
    counts.push([group.name, listing.ids.length]);
    if (listing.ids.length > MAX_GROUP_TESTS) {
      fail(`group too big: ${group.name} lists ${listing.ids.length} tests (limit ${MAX_GROUP_TESTS}); split it by feature area`);
    }
    for (const id of listing.ids) {
      const earlier = seen.get(id);
      if (earlier !== undefined) fail(`test in more than one group or run twice: ${id} (${earlier}, ${group.name})`);
      else seen.set(id, group.name);
    }
  }
  const wholeIds = new Set(whole.ids);
  for (const id of wholeIds) if (!seen.has(id)) fail(`test in no group: ${id}`);
  for (const id of seen.keys()) if (!wholeIds.has(id)) fail(`group test missing from the whole suite: ${id}`);
  if (wholeIds.size !== whole.ids.length) fail("whole suite lists a test ID twice");
}

if (violations.length > 0) finish();

if (counts.length > 0) {
  for (const [name, count] of counts) console.log(`  ${name}: ${count} tests`);
  const total = counts.reduce((sum, [, count]) => sum + count, 0);
  console.log(`  total: ${total} tests (whole suite: ${whole.ids.length})`);
}
console.log(
  `browser groups: ${groups.length} groups, ${projectNames.length} projects, ${specsOnDisk.length} specs, all assigned once`,
);
