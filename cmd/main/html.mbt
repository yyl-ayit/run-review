///|
fn html_escape(text : String) -> String {
  text
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
  .replace_all(old="\"", new="&quot;")
  .replace_all(old="'", new="&#39;")
}

///|
fn display_json(value : Json) -> String {
  match value {
    String(text) => text
    Null => "—"
    _ => value.stringify()
  }
}

///|
fn review_field(value : Json, key : String) -> Json {
  if value is Object(fields) {
    fields.get(key).unwrap_or(Json::null())
  } else {
    Json::null()
  }
}

///|
fn review_entries(value : Json, key : String) -> Array[Json] {
  match review_field(value, key) {
    Array(entries) => entries
    _ => []
  }
}

///|
fn html_table(
  title : String,
  entries : Array[Json],
  columns : Array[(String, String)],
) -> String {
  let body = StringBuilder()
  body.write_string("<section><h3>\{html_escape(title)}</h3>")
  if entries.is_empty() {
    body.write_string("<p>无</p></section>")
    return body.to_string()
  }
  body.write_string("<div class=\"table\"><table><thead><tr>")
  for pair in columns {
    let (_, label) = pair
    body.write_string("<th scope=\"col\">\{html_escape(label)}</th>")
  }
  body.write_string("</tr></thead><tbody>")
  for entry in entries {
    body.write_string("<tr>")
    for pair in columns {
      let (key, _) = pair
      let value = html_escape(display_json(review_field(entry, key)))
      body.write_string("<td>\{value}</td>")
    }
    body.write_string("</tr>")
  }
  body.write_string("</tbody></table></div></section>")
  body.to_string()
}

///|
fn html_metric_summary(summary : Json) -> String {
  guard summary is Object(_) else { return "" }
  let first = display_json(review_field(summary, "first_shared_step"))
  let last = display_json(review_field(summary, "last_shared_step"))
  let left = display_json(review_field(summary, "baseline_only_steps"))
  let right = display_json(review_field(summary, "candidate_only_steps"))
  let overview = "<p>共同步数范围 \{first}–\{last} · 仅基线 \{left} 步 · 仅候选 \{right} 步</p>"
  overview +
  html_table("指标统计", review_entries(summary, "metrics"), [
    ("metric", "指标"),
    ("direction", "改善方向"),
    ("paired_steps", "共同步数"),
    ("improved", "改善"),
    ("regressed", "退化"),
    ("within_tolerance", "阈值内"),
    ("missing_baseline", "基线缺失"),
    ("missing_candidate", "候选缺失"),
    ("mean_change", "候选减基线均值"),
  ])
}

///|
fn html_comparison(report : Json) -> String {
  let shared = display_json(review_field(report, "shared_steps"))
  let findings = [
    "<p>共同训练步数 \{shared}</p>",
    html_table("指标退化", review_entries(report, "regressions"), [
      ("step", "步数"),
      ("metric", "指标"),
      ("baseline", "基线"),
      ("candidate", "候选"),
    ]),
    html_table("缺失记录", review_entries(report, "missing"), [
      ("step", "步数"),
      ("metric", "指标"),
      ("missing_in", "缺失一侧"),
    ]),
    html_table("配置变化", review_entries(report, "config_drift"), [
      ("key", "参数"),
      ("baseline_present", "基线存在"),
      ("candidate_present", "候选存在"),
      ("baseline", "基线"),
      ("candidate", "候选"),
    ]),
    html_metric_summary(review_field(report, "summary")),
  ]
  findings.join("\n")
}

///|
fn status_label(status : String) -> String {
  match status {
    "pass" => "通过"
    "regression" => "未通过检查"
    _ => "输入错误"
  }
}

///|
fn html_batch(report : Json) -> String {
  let entries = review_entries(report, "candidates")
  let body = StringBuilder()
  body.write_string(
    html_table("候选实验", entries, [
      ("name", "实验"),
      ("status", "状态"),
      ("shared_steps", "共同步数"),
      ("regressions", "退化项"),
      ("missing", "缺失项"),
      ("config_drift", "配置变化"),
    ]),
  )
  for entry in entries {
    let name = html_escape(display_json(review_field(entry, "name")))
    let status = status_label(display_json(review_field(entry, "status")))
    body.write_string("<details><summary>\{name} · \{status}</summary>")
    match review_field(entry, "report") {
      Object(_) as comparison => body.write_string(html_comparison(comparison))
      _ => {
        let message = html_escape(display_json(review_field(entry, "message")))
        body.write_string("<p>\{message}</p>")
      }
    }
    body.write_string("</details>")
  }
  body.to_string()
}

///|
let html_head =
  #|<!doctype html>
  #|<html lang="zh-CN">
  #|<meta charset="utf-8">
  #|<meta name="viewport" content="width=device-width, initial-scale=1">
  #|<title>训练实验回归报告</title>
  #|<style>
  #|:root { color-scheme: light dark; font: 16px/1.5 system-ui; }
  #|body { max-width: 72rem; margin: 2rem auto; padding: 0 1rem; }
  #|h1 { font-size: 1.8rem; } h3 { margin-bottom: .5rem; }
  #|.table { overflow-x: auto; }
  #|table { width: 100%; border-collapse: collapse; }
  #|th, td { text-align: left; padding: .45rem .65rem; border-bottom: 1px solid #8886; }
  #|th { white-space: nowrap; background: #8882; }
  #|details { padding: .7rem 0; border-bottom: 1px solid #8886; }
  #|summary { cursor: pointer; font-weight: 600; }
  #|</style>
  #|<main><h1>训练实验回归报告</h1>

///|
fn html_report(report : Json, batch : Bool) -> String {
  let content = if batch { html_batch(report) } else { html_comparison(report) }
  [html_head, content, "</main></html>"].join("\n")
}
