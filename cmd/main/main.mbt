///|
extern "js" fn read_utf8(path : String) -> String =
  #|(path) => require("node:fs").readFileSync(path, "utf8")

///|
extern "js" fn stderr(message : String) -> Unit =
  #|(message) => console.error(message)

///|
fn main {
  let args = @env.args()
  if args.length() != 4 {
    stderr("Usage: moon run cmd/main -- BASELINE.jsonl CANDIDATE.jsonl")
    @env.exit(2)
  }
  let report = @review.compare(read_utf8(args[2]), read_utf8(args[3])) catch {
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
