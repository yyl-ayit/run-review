import { strict as assert } from "node:assert";
import { spawnSync } from "node:child_process";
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
console.log("All CLI compatibility checks passed.");
