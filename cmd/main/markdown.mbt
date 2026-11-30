///|
fn markdown_cell(value : Json) -> String {
  value
  .stringify()
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
  .replace_all(old="|", new="&#124;")
  .replace_all(old="`", new="&#96;")
  .replace_all(old="[", new="&#91;")
  .replace_all(old="]", new="&#93;")
}

///|
fn markdown_findings(entries : Array[Json], columns : Array[String]) -> String {
  if entries.is_empty() {
    return "无\n"
  }
  let lines = [
    "| " + columns.join(" | ") + " |",
    "| " + columns.map(fn(_) { "---" }).join(" | ") + " |",
  ]
  for entry in entries {
    if entry is Object(fields) {
      let values = columns.map(fn(name) {
        match fields.get(name) {
          Some(value) => markdown_cell(value)
          None => "—"
        }
      })
      lines.push("| " + values.join(" | ") + " |")
    }
  }
  lines.join("\n")
}

///|
fn markdown_report(report : Json) -> String {
  guard! report
    is {
      "shared_steps": shared,
      "regressions": Array(regressions),
      "missing": Array(missing),
      "config_drift": Array(drift),
      ..
    }
  let sections = [
    "# 训练实验回归报告",
    "共同训练步数 " + shared.stringify(),
    "## 指标退化",
    markdown_findings(regressions, ["step", "metric", "baseline", "candidate"]),
    "## 缺失记录",
    markdown_findings(missing, ["step", "metric", "missing_in"]),
    "## 配置变化",
    markdown_findings(drift, [
      "key", "baseline_present", "candidate_present", "baseline", "candidate",
    ]),
  ]
  if report is { "summary": Object(_) as summary, .. } {
    let first = display_json(review_field(summary, "first_shared_step"))
    let last = display_json(review_field(summary, "last_shared_step"))
    let baseline_only = display_json(
      review_field(summary, "baseline_only_steps"),
    )
    let candidate_only = display_json(
      review_field(summary, "candidate_only_steps"),
    )
    sections.push("## 指标统计")
    sections.push(
      "共同步数范围 \{first}–\{last} · 仅基线 \{baseline_only} 步 · 仅候选 \{candidate_only} 步",
    )
    sections.push(
      markdown_findings(review_entries(summary, "metrics"), [
        "metric", "direction", "paired_steps", "improved", "regressed", "within_tolerance",
        "missing_baseline", "missing_candidate", "mean_change",
      ]),
    )
  }
  sections.join("\n\n")
}

///|
fn markdown_batch(report : Json) -> String {
  let entries = review_entries(report, "candidates")
  let sections = [
    "# 训练实验批量回归报告",
    markdown_findings(entries, [
      "name", "status", "shared_steps", "regressions", "missing", "config_drift",
    ]),
  ]
  for entry in entries {
    let name = markdown_cell(review_field(entry, "name"))
    let status = status_label(display_json(review_field(entry, "status")))
    sections.push("## " + name + " · " + status)
    match review_field(entry, "report") {
      Object(_) as comparison => sections.push(markdown_report(comparison))
      _ => sections.push(markdown_cell(review_field(entry, "message")))
    }
  }
  sections.join("\n\n")
}
