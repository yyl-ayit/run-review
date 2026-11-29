///|
extern "js" fn read_utf8(path : String) -> String =
  #|(path) => require("node:fs").readFileSync(path, "utf8")

///|
extern "js" fn stderr(message : String) -> Unit =
  #|(message) => console.error(message)

///|
let usage = "Usage: moon run cmd/main -- BASELINE.jsonl CANDIDATE.jsonl [--tolerance NUMBER]"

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
  let tolerance = match args[:] {
    [_, _, "--help"] => {
      println(usage)
      @env.exit(0)
    }
    [_, _, _, _] => 0.01
    [_, _, _, _, "--tolerance", value] =>
      match parse_tolerance(value) {
        Some(tolerance) => tolerance
        None => {
          stderr("--tolerance must be a finite nonnegative number")
          @env.exit(2)
        }
      }
    _ => {
      stderr(usage)
      @env.exit(2)
    }
  }
  let report = @review.compare(
    read_utf8(args[2]),
    read_utf8(args[3]),
    tolerance~,
  ) catch {
    error => {
      stderr("\{error}")
      @env.exit(2)
    }
  }
  println(report.stringify(indent=2))
  match report {
    { "regressions": Array(items), .. } if !items.is_empty() => @env.exit(1)
    _ => ()
  }
}
