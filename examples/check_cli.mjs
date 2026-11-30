import { strict as assert } from "node:assert";
import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("..", import.meta.url));
const baseline = "examples/baseline.jsonl";
const candidate = "examples/candidate.jsonl";

function run(args, expectedCode) {
  const process = spawnSync("moon", ["run", "cmd/main", "--", ...args], {
    cwd: root,
    encoding: "utf8",
    timeout: 30_000,
  });
  if (process.error) throw process.error;
  assert.equal(process.status, expectedCode, process.stderr);
  return process;
}

const defaults = JSON.parse(run([baseline, candidate], 1).stdout);
assert.equal(defaults.regressions.length, 2);
assert.equal(defaults.shared_steps, 2);
assert.equal(defaults.missing[0].step, 300);
assert.deepEqual(JSON.parse(run([baseline, baseline, "--strict"], 0).stdout).regressions, []);

run([baseline, candidate, "--tolerance", "1"], 0);
run([baseline, candidate, "--strict", "--tolerance", "1"], 1);
const coverage = run([baseline, candidate, "--tolerance", "1", "--min-shared-steps", "3"], 1);
assert.match(coverage.stderr, /Too few shared training steps/);
const opts = ["--rules", "examples/metric-rules.json", "--format", "markdown"];
const markdown = run([baseline, candidate, ...opts], 1).stdout;
assert.match(markdown, /## 指标退化/);
assert.match(markdown, /\| 200 \| "accuracy" \| 0\.9 \| 0\.86 \|/);
assert.match(run(["examples/nonexistent.jsonl", candidate], 2).stderr, /Cannot read/);
assert.match(run([baseline, candidate, "--tolerance", "NaN"], 2).stderr, /nonnegative number/);

const csv = JSON.parse(run([baseline, "examples/training.csv", "--summary"], 0).stdout);
assert.equal(csv.shared_steps, 3);
assert.equal(csv.summary.last_shared_step, 300);
assert.equal(csv.summary.metrics[0].paired_steps, 3);
const manifest = "examples/batch.json";
const batch = JSON.parse(run(["--batch", manifest, "--summary"], 1).stdout);
assert.deepEqual(batch.candidates.map((entry) => entry.status), ["regression", "pass"]);
assert.match(run(["--batch", manifest, "--summary", "--format", "html"], 1).stdout, /<details>/);
assert.match(run(["--batch", manifest, "--summary", "--format", "markdown"], 1).stdout, /## 指标统计/);
const fixtures = mkdtempSync(join(tmpdir(), "run-review-"));
try {
  const tempManifest = join(fixtures, "batch.json");
  writeFileSync(tempManifest, JSON.stringify({
    baseline: resolve(root, baseline),
    candidates: [
      { name: "<script>alert(1)</script>", path: "missing.jsonl" },
      { name: "unchanged", path: resolve(root, baseline) },
    ],
  }));
  const mixed = JSON.parse(run(["--batch", tempManifest], 2).stdout);
  assert.equal(mixed.errors, 1);
  assert.equal(mixed.passed, 1);
  const escaped = run(["--batch", tempManifest, "--format", "html"], 2).stdout;
  assert.match(escaped, /&lt;script&gt;/);
  assert.doesNotMatch(escaped, /<script>/);
} finally {
  rmSync(fixtures, { recursive: true, force: true });
}
console.log("All CLI compatibility checks passed.");
