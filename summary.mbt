///|
priv struct MetricSummary {
  mut paired : Int32
  mut missing_baseline : Int32
  mut missing_candidate : Int32
  mut improved : Int32
  mut regressed : Int32
  mut within_tolerance : Int32
  mut unclassified : Int32
  mut best_step : Int32?
  mut worst_step : Int32?
  mut best_change : Double
  mut worst_change : Double
  mut mean_change : Double?
  mut final_step : Int32?
  mut final_baseline : Double
  mut final_candidate : Double
}

///|
fn new_metric_summary() -> MetricSummary {
  {
    paired: 0,
    missing_baseline: 0,
    missing_candidate: 0,
    improved: 0,
    regressed: 0,
    within_tolerance: 0,
    unclassified: 0,
    best_step: None,
    worst_step: None,
    best_change: 0.0,
    worst_change: 0.0,
    mean_change: Some(0.0),
    final_step: None,
    final_baseline: 0.0,
    final_candidate: 0.0,
  }
}

///|
fn update_mean(stat : MetricSummary, change : Double) -> Unit {
  if stat.mean_change is Some(previous) {
    let count = stat.paired.to_double()
    let mean = previous * ((count - 1.0) / count) + change / count
    stat.mean_change = if mean.is_finite() { Some(mean) } else { None }
  }
}

///|
fn MetricSummary::observe(
  stat : MetricSummary,
  step : Int32,
  before : Double,
  after : Double,
  rule : Rule?,
) -> Unit {
  stat.paired += 1
  stat.final_step = Some(step)
  stat.final_baseline = before
  stat.final_candidate = after
  let change = after - before
  update_mean(stat, change)
  match rule {
    None => stat.unclassified += 1
    Some(policy) => {
      let improvement = if policy.higher_is_better { change } else { -change }
      if improvement > policy.tolerance {
        stat.improved += 1
      } else if improvement < -policy.tolerance {
        stat.regressed += 1
      } else {
        stat.within_tolerance += 1
      }
      if stat.best_step is None || improvement > stat.best_change {
        stat.best_step = Some(step)
        stat.best_change = improvement
      }
      if stat.worst_step is None || improvement < stat.worst_change {
        stat.worst_step = Some(step)
        stat.worst_change = improvement
      }
    }
  }
}

///|
fn step_json(step : Int32?) -> Json {
  match step {
    Some(value) => @json.to_json(value)
    None => Json::null()
  }
}

///|
fn finite_json(value : Double) -> Json {
  if value.is_finite() {
    Json::number(value)
  } else {
    Json::null()
  }
}

///|
fn metric_extreme(step : Int32?, improvement : Double) -> Json {
  match step {
    Some(value) =>
      Json::object({
        "step": @json.to_json(value),
        "improvement": finite_json(improvement),
      })
    None => Json::null()
  }
}

///|
fn latest_pair(stat : MetricSummary) -> Json {
  match stat.final_step {
    Some(step) =>
      Json::object({
        "step": @json.to_json(step),
        "baseline": Json::number(stat.final_baseline),
        "candidate": Json::number(stat.final_candidate),
      })
    None => Json::null()
  }
}

///|
fn metric_json(name : String, stat : MetricSummary, rule : Rule?) -> Json {
  let direction = match rule {
    Some(policy) =>
      Json::string(if policy.higher_is_better { "higher" } else { "lower" })
    None => Json::null()
  }
  let mean = match stat.mean_change {
    Some(value) if stat.paired > 0 => Json::number(value)
    _ => Json::null()
  }
  Json::object({
    "metric": Json::string(name),
    "direction": direction,
    "paired_steps": @json.to_json(stat.paired),
    "missing_baseline": @json.to_json(stat.missing_baseline),
    "missing_candidate": @json.to_json(stat.missing_candidate),
    "improved": @json.to_json(stat.improved),
    "regressed": @json.to_json(stat.regressed),
    "within_tolerance": @json.to_json(stat.within_tolerance),
    "unclassified": @json.to_json(stat.unclassified),
    "mean_change": mean,
    "best": metric_extreme(stat.best_step, stat.best_change),
    "worst": metric_extreme(stat.worst_step, stat.worst_change),
    "latest_pair": latest_pair(stat),
  })
}

///|
fn summarize_runs(before : Run, after : Run, rules : Map[String, Rule]) -> Json {
  let empty : Map[String, Double] = Map([])
  let stats : Map[String, MetricSummary] = Map([])
  let mut first_shared = None
  let mut last_shared = None
  let mut old_only = 0
  let mut new_only = 0
  for step in sorted_union(before.steps, after.steps) {
    let old = before.steps.get(step)
    let new = after.steps.get(step)
    match (old, new) {
      (Some(_), Some(_)) => {
        if first_shared is None {
          first_shared = Some(step)
        }
        last_shared = Some(step)
      }
      (Some(_), None) => old_only += 1
      (None, Some(_)) => new_only += 1
      _ => ()
    }
    let left = old.unwrap_or(empty)
    let right = new.unwrap_or(empty)
    for name in sorted_union(left, right) {
      let stat = match stats.get(name) {
        Some(existing) => existing
        None => {
          let created = new_metric_summary()
          stats[name] = created
          created
        }
      }
      match (left.get(name), right.get(name)) {
        (Some(a), Some(b)) => stat.observe(step, a, b, rules.get(name))
        (Some(_), None) => stat.missing_candidate += 1
        (None, Some(_)) => stat.missing_baseline += 1
        _ => ()
      }
    }
  }
  let metric_names = []
  for name, _ in stats {
    metric_names.push(name)
  }
  metric_names.sort()
  let metrics = []
  for name in metric_names {
    metrics.push(metric_json(name, stats[name], rules.get(name)))
  }
  Json::object({
    "baseline_steps": @json.to_json(before.steps.length()),
    "candidate_steps": @json.to_json(after.steps.length()),
    "baseline_only_steps": @json.to_json(old_only),
    "candidate_only_steps": @json.to_json(new_only),
    "first_shared_step": step_json(first_shared),
    "last_shared_step": step_json(last_shared),
    "metrics": Json::array(metrics),
  })
}
