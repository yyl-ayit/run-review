///|
priv suberror InvalidLog {
  InvalidLog(String)
}

///|
priv struct Run {
  config : Map[String, Json]
  steps : Map[Int32, Map[String, Double]]
}

///|
fn parse_run(text : String, label : String) -> Run raise {
  let mut config = None
  let steps = Map([])
  let mut line_number = 0
  let contents = text[:].strip_prefix("\u{FEFF}").unwrap_or(text[:])
  for line in contents.split("\n") {
    line_number += 1
    let clean = line.trim()
    if clean.is_empty() {
      continue
    }
    let location = "\{label} line \{line_number}"
    let value = @json.parse(clean, reject_duplicate_keys=true) catch {
      error => raise InvalidLog("\{location}: \{error}")
    }
    match value {
      { "config": Object(_), "step": _, .. } =>
        raise InvalidLog(
          "\{location}: config and metric steps must use separate lines",
        )
      { "config": Object(settings), .. } =>
        if config is None {
          config = Some(settings)
        } else {
          raise InvalidLog("\{location}: duplicate config")
        }
      { "step": step_json, "metrics": Object(values), .. } => {
        let step : Int32 = @json.from_json(step_json) catch {
          _ =>
            raise InvalidLog("\{location}: step must be a nonnegative integer")
        }
        if step < 0 || steps.contains(step) {
          raise InvalidLog("\{location}: negative or duplicate step \{step}")
        }
        let metrics = Map([])
        for name, metric in values {
          match metric {
            Number(number, ..) if number.is_finite() => metrics[name] = number
            _ =>
              raise InvalidLog(
                "\{location}: metric \{name} must be a finite number",
              )
          }
        }
        steps[step] = metrics
      }
      _ =>
        raise InvalidLog("\{location}: expected config or a step with metrics")
    }
  }
  if steps.is_empty() {
    raise InvalidLog("\{label}: no metric steps")
  }
  { config: config.unwrap_or(Map([])), steps, }
}

///|
fn[K : Compare + Hash, X, Y] sorted_union(
  left : Map[K, X],
  right : Map[K, Y],
) -> Array[K] {
  let keys = []
  for key, _ in left {
    keys.push(key)
  }
  for key, _ in right {
    if !left.contains(key) {
      keys.push(key)
    }
  }
  keys.sort()
  keys
}

///|
/// Compare absolute changes. Accuracy is higher-is-better and loss lower-is-better.
/// Unrecognized metric names are compared for presence only.
pub fn compare(
  baseline : String,
  candidate : String,
  tolerance~ : Double = 0.01,
) -> Json raise {
  if !tolerance.is_finite() || tolerance < 0.0 {
    raise InvalidLog("tolerance must be finite and nonnegative")
  }
  let old = parse_run(baseline, "baseline")
  let new = parse_run(candidate, "candidate")
  let config_drift = []
  let missing = []
  let regressions = []
  for key in sorted_union(old.config, new.config) {
    let before = old.config.get(key)
    let after = new.config.get(key)
    if before != after {
      config_drift.push(
        Json::object({
          "key": Json::string(key),
          "baseline_present": Json::boolean(before is Some(_)),
          "candidate_present": Json::boolean(after is Some(_)),
          "baseline": before.unwrap_or(Json::null()),
          "candidate": after.unwrap_or(Json::null()),
        }),
      )
    }
  }
  let mut shared_steps = 0
  for step in sorted_union(old.steps, new.steps) {
    match (old.steps.get(step), new.steps.get(step)) {
      (Some(before), Some(after)) => {
        shared_steps += 1
        for metric in sorted_union(before, after) {
          match (before.get(metric), after.get(metric)) {
            (Some(old_value), Some(new_value)) => {
              let decrease = old_value - new_value
              if (metric == "accuracy" && decrease > tolerance) ||
                (metric == "loss" && -decrease > tolerance) {
                regressions.push(
                  Json::object({
                    "step": @json.to_json(step),
                    "metric": Json::string(metric),
                    "baseline": Json::number(old_value),
                    "candidate": Json::number(new_value),
                  }),
                )
              }
            }
            (left, _) =>
              missing.push(
                Json::object({
                  "step": @json.to_json(step),
                  "metric": Json::string(metric),
                  "missing_in": Json::string(
                    if left is None {
                      "baseline"
                    } else {
                      "candidate"
                    },
                  ),
                }),
              )
          }
        }
      }
      (left, _) =>
        missing.push(
          Json::object({
            "step": @json.to_json(step),
            "missing_in": Json::string(
              if left is None {
                "baseline"
              } else {
                "candidate"
              },
            ),
          }),
        )
    }
  }
  {
    "shared_steps": @json.to_json(shared_steps),
    "tolerance": Json::number(tolerance),
    "config_drift": Json::array(config_drift),
    "missing": Json::array(missing),
    "regressions": Json::array(regressions),
  }
}
