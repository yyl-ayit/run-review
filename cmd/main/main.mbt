///|
extern "js" fn read_utf8_result(path : String) -> String =
  #|(path) => {
  #|  try {
  #|    return "y" + require("node:fs").readFileSync(path, "utf8");
  #|  } catch (error) {
  #|    return "n" + (error.code || "READ_ERROR");
  #|  }
  #|}

///|
extern "js" fn stderr(message : String) -> Unit =
  #|(message) => console.error(message)

///|
fn read_utf8(path : String) -> String {
  let result = read_utf8_result(path)
  let payload = result[1:].to_owned()
  if result.has_prefix("y") {
    payload
  } else {
    stderr("Cannot read \{path} (\{payload})")
    @env.exit(2)
  }
}

///|
let usage = "Usage: moon run cmd/main -- BASELINE.jsonl CANDIDATE.jsonl [--tolerance NUMBER] [--strict] [--rules RULES.json] [--format json|markdown] [--min-shared-steps N]"

///|
fn parse_tolerance(raw : String) -> Double? {
  let value = @string.parse_double(raw) catch { _ => return None }
  if value.is_finite() && value >= 0.0 {
    Some(value)
  } else {
    None
  }
}

///|
fn main {
  let args = @env.args()
  if args[:] is [_, _, "--help"] {
    println(usage)
    @env.exit(0)
  }
  if args.length() < 4 {
    stderr(usage)
    @env.exit(2)
  }
  let mut tolerance = None
  let mut strict = false
  let mut rules_file = None
  let mut format = None
  let mut min_shared = None
  let mut index = 4
  while index < args.length() {
    match args[index] {
      "--strict" if !strict => strict = true
      "--rules" if rules_file is None && index + 1 < args.length() => {
        index += 1
        rules_file = Some(args[index])
      }
      "--format" if format is None && index + 1 < args.length() => {
        index += 1
        match args[index] {
          "json" | "markdown" => format = Some(args[index])
          _ => {
            stderr("--format must be json or markdown")
            @env.exit(2)
          }
        }
      }
      "--min-shared-steps" if min_shared is None && index + 1 < args.length() => {
        index += 1
        let count = @string.parse_int(args[index]) catch { _ => -1 }
        if count < 0 {
          stderr("--min-shared-steps must be a nonnegative integer")
          @env.exit(2)
        }
        min_shared = Some(count)
      }
      "--tolerance" if tolerance is None && index + 1 < args.length() => {
        index += 1
        tolerance = parse_tolerance(args[index])
        if tolerance is None {
          stderr("--tolerance must be a finite nonnegative number")
          @env.exit(2)
        }
      }
      _ => {
        stderr(usage)
        @env.exit(2)
      }
    }
    index += 1
  }
  let report = try {
    let rules = match rules_file {
      Some(path) => @json.parse(read_utf8(path), reject_duplicate_keys=true)
      None => Json::null()
    }
    @review.compare(
      read_utf8(args[2]),
      read_utf8(args[3]),
      tolerance=tolerance.unwrap_or(0.01),
      rules~,
    )
  } catch {
    error => {
      stderr("\{error}")
      @env.exit(2)
    }
  }
  println(
    if format is Some("markdown") {
      markdown_report(report)
    } else {
      report.stringify(indent=2)
    },
  )
  match report {
    { "regressions": Array(items), .. } if !items.is_empty() => @env.exit(1)
    { "missing": Array(missing), "config_drift": Array(drift), .. } =>
      if strict && (!missing.is_empty() || !drift.is_empty()) {
        @env.exit(1)
      }
    _ => ()
  }
  if report is { "shared_steps": Number(count, ..), .. } &&
    count < min_shared.unwrap_or(0).to_double() {
    stderr("Too few shared training steps: \{count}")
    @env.exit(1)
  }
}
