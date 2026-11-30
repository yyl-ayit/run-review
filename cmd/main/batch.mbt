///|
priv suberror CliProblem {
  CliProblem(String)
}

///|
priv struct Options {
  mut strict : Bool
  mut include_summary : Bool
  mut tolerance : Double?
  mut rules_file : String?
  mut format : String?
  mut min_shared : Int32?
}

///|
priv struct BatchRun {
  name : String
  path : String
}

///|
priv struct BatchPlan {
  baseline : String
  candidates : Array[BatchRun]
}

///|
extern "js" fn manifest_path(manifest : String, entry : String) -> String =
  #|(manifest, entry) => {
  #|  const path = require("node:path");
  #|  return path.resolve(path.dirname(manifest), entry);
  #|}

///|
fn read_batch(path : String) -> BatchPlan raise {
  let value = @json.parse(read_utf8_checked(path), reject_duplicate_keys=true)
  guard value
    is { "baseline": String(baseline), "candidates": Array(items), .. } else {
    raise CliProblem("Batch manifest needs baseline and candidates fields")
  }
  if baseline.trim().is_empty() || items.is_empty() {
    raise CliProblem("Batch needs a baseline path and at least one candidate")
  }
  let candidates = []
  let seen : Map[String, Bool] = Map([])
  for index, item in items {
    guard item is { "name": String(name), "path": String(file), .. } else {
      raise CliProblem("Candidate \{index + 1} needs name and path")
    }
    let label = name.trim().to_owned()
    let entry = file.trim().to_owned()
    if label == "" || entry == "" {
      raise CliProblem("Candidate \{index + 1} has a blank name or path")
    }
    if seen.contains(label) {
      raise CliProblem("Duplicate candidate name: \{label}")
    }
    seen[label] = true
    candidates.push({ name: label, path: manifest_path(path, entry), })
  }
  { baseline: manifest_path(path, baseline), candidates, }
}

///|
fn report_totals(report : Json) -> (Int32, Int32, Int32, Int32) {
  guard! report
    is {
      "shared_steps": Number(shared, ..),
      "regressions": Array(regressions),
      "missing": Array(missing),
      "config_drift": Array(drift),
      ..
    }
  (shared.to_int(), regressions.length(), missing.length(), drift.length())
}

///|
fn report_failed(report : Json, options : Options) -> Bool {
  let (shared, regressions, missing, drift) = report_totals(report)
  regressions > 0 ||
  (options.strict && (missing > 0 || drift > 0)) ||
  shared < options.min_shared.unwrap_or(0)
}

///|
fn compare_paths(
  base_text : String,
  baseline : String,
  candidate : String,
  options : Options,
  rules : Json,
) -> Json raise {
  @review.compare_logs(
    base_text,
    read_utf8_checked(candidate),
    baseline_csv=baseline.to_lower().has_suffix(".csv"),
    candidate_csv=candidate.to_lower().has_suffix(".csv"),
    include_summary=options.include_summary,
    tolerance=options.tolerance.unwrap_or(0.01),
    rules~,
  )
}

///|
fn batch_results(
  plan : BatchPlan,
  options : Options,
  rules : Json,
) -> (Json, Int32) raise {
  let baseline = read_utf8_checked(plan.baseline)
  let outcomes = []
  let mut passed = 0
  let mut failed = 0
  let mut errors = 0
  for candidate in plan.candidates {
    let result = Ok(
      compare_paths(baseline, plan.baseline, candidate.path, options, rules),
    ) catch {
      error => Err(format_cli_error(error))
    }
    match result {
      Ok(report) => {
        let blocked = report_failed(report, options)
        if blocked {
          failed += 1
        } else {
          passed += 1
        }
        let (shared, regressions, missing, drift) = report_totals(report)
        outcomes.push(
          Json::object({
            "name": Json::string(candidate.name),
            "status": Json::string(if blocked { "regression" } else { "pass" }),
            "shared_steps": @json.to_json(shared),
            "regressions": @json.to_json(regressions),
            "missing": @json.to_json(missing),
            "config_drift": @json.to_json(drift),
            "report": report,
          }),
        )
      }
      Err(message) => {
        errors += 1
        outcomes.push(
          Json::object({
            "name": Json::string(candidate.name),
            "status": Json::string("error"),
            "message": Json::string(message),
          }),
        )
      }
    }
  }
  let result = Json::object({
    "total": @json.to_json(plan.candidates.length()),
    "passed": @json.to_json(passed),
    "failed": @json.to_json(failed),
    "errors": @json.to_json(errors),
    "candidates": Json::array(outcomes),
  })
  let exit_code = if errors > 0 { 2 } else if failed > 0 { 1 } else { 0 }
  (result, exit_code)
}
