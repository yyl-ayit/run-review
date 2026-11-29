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
  [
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
  ].join("\n\n")
}
