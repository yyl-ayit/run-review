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
fn read_utf8_checked(path : String) -> String raise {
  let result = read_utf8_result(path)
  let payload = result[1:].to_owned()
  if result.has_prefix("y") {
    payload
  } else {
    raise CliProblem("Cannot read \{path} (\{payload})")
  }
}

///|
fn format_cli_error(error : Error) -> String {
  match error {
    CliProblem(message) => message
    _ => "\{error}"
  }
}

///|
let usage = "Usage: moon run cmd/main -- (BASELINE CANDIDATE | --batch MANIFEST.json) [--tolerance NUMBER] [--strict] [--rules RULES.json] [--format json|markdown|html] [--min-shared-steps N] [--summary]"

///|
fn parse_tolerance(raw : String) -> Double raise {
  let value = @string.parse_double(raw) catch { _ => -1.0 }
  if value.is_finite() && value >= 0.0 {
    value
  } else {
    raise CliProblem("--tolerance must be a finite nonnegative number")
  }
}

///|
fn read_options(args : Array[String]) -> Options raise {
  let options : Options = {
    strict: false,
    include_summary: false,
    tolerance: None,
    rules_file: None,
    format: None,
    min_shared: None,
  }
  let mut index = 4
  while index < args.length() {
    match args[index] {
      "--strict" if !options.strict => options.strict = true
      "--summary" if !options.include_summary => options.include_summary = true
      "--rules" if options.rules_file is None && index + 1 < args.length() => {
        index += 1
        options.rules_file = Some(args[index])
      }
      "--format" if options.format is None && index + 1 < args.length() => {
        index += 1
        match args[index] {
          "json" | "markdown" | "html" => options.format = Some(args[index])
          _ => raise CliProblem("--format must be json, markdown or html")
        }
      }
      "--min-shared-steps" if options.min_shared is None &&
        index + 1 < args.length() => {
        index += 1
        let count = @string.parse_int(args[index]) catch { _ => -1 }
        if count < 0 {
          raise CliProblem("--min-shared-steps must be a nonnegative integer")
        }
        options.min_shared = Some(count)
      }
      "--tolerance" if options.tolerance is None && index + 1 < args.length() => {
        index += 1
        options.tolerance = Some(parse_tolerance(args[index]))
      }
      _ => raise CliProblem(usage)
    }
    index += 1
  }
  options
}

///|
fn render_output(report : Json, format : String, batch : Bool) -> String {
  match format {
    "markdown" =>
      if batch {
        markdown_batch(report)
      } else {
        markdown_report(report)
      }
    "html" => html_report(report, batch)
    _ => report.stringify(indent=2)
  }
}

///|
fn run(args : Array[String]) -> Int32 raise {
  if args.length() < 4 {
    raise CliProblem(usage)
  }
  let options = read_options(args)
  let rules = match options.rules_file {
    Some(path) =>
      @json.parse(read_utf8_checked(path), reject_duplicate_keys=true)
    None => Json::null()
  }
  let format = options.format.unwrap_or("json")
  if args[2] == "--batch" {
    let (report, exit_code) = batch_results(read_batch(args[3]), options, rules)
    println(render_output(report, format, true))
    return exit_code
  }
  let report = compare_paths(
    read_utf8_checked(args[2]),
    args[2],
    args[3],
    options,
    rules,
  )
  println(render_output(report, format, false))
  let (shared, _, _, _) = report_totals(report)
  if shared < options.min_shared.unwrap_or(0) {
    stderr("Too few shared training steps: \{shared}")
  }
  if report_failed(report, options) {
    1
  } else {
    0
  }
}

///|
fn main {
  let args = @env.args()
  if args[:] is [_, _, "--help"] {
    println(usage)
    @env.exit(0)
  }
  let code = run(args) catch {
    error => {
      stderr(format_cli_error(error))
      @env.exit(2)
    }
  }
  if code != 0 {
    @env.exit(code)
  }
}
