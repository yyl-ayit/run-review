///|
test "report detects regression, configuration drift, and missing step" {
  let old =
    #|{"config":{"seed":1}}
    #|{"step":10,"metrics":{"accuracy":0.9,"loss":0.2}}
    #|{"step":20,"metrics":{"accuracy":0.92}}
  let new =
    #|{"config":{"seed":2}}
    #|{"step":10,"metrics":{"accuracy":0.8,"loss":0.25}}
  guard! compare(old, new)
    is {
      "regressions": Array(regressions),
      "config_drift": Array(config),
      "missing": Array(missing),
      ..
    }
  assert_eq(regressions.length(), 2)
  assert_eq(config.length(), 1)
  assert_eq(missing.length(), 1)
}

///|
test "small changes within tolerance are accepted" {
  let old = "{\"step\":10,\"metrics\":{\"accuracy\":0.9}}"
  let new = "{\"step\":10,\"metrics\":{\"accuracy\":0.895}}"
  guard! compare(old, new) is { "regressions": Array(regressions), .. }
  assert_true(regressions.is_empty())
}

///|
test "duplicate and fractional step is rejected" {
  let valid = "{\"step\":1,\"metrics\":{\"loss\":0.2}}"
  let fractional = "{\"step\":1.5,\"metrics\":{\"loss\":0.2}}"
  let duplicate = "\{valid}\n\{valid}"
  for bad in [fractional, duplicate] {
    let result = Some(compare(valid, bad)) catch { _ => None }
    assert_true(result is None)
  }
}

///|
test "accepts a UTF-8 BOM and CRLF from Windows exports" {
  let data = "\u{FEFF}{\"config\":{\"seed\":1}}\r\n{\"step\":0,\"metrics\":{\"loss\":1}}\r\n"
  guard! compare(data, data) is { "regressions": Array(items), .. }
  assert_true(items.is_empty())
}

///|
test "rejects a mixed config and metric record" {
  let data = "{\"config\":{},\"step\":0,\"metrics\":{\"loss\":1}}\n{\"step\":1,\"metrics\":{\"loss\":1}}"
  let result = Some(compare(data, data)) catch { _ => None }
  assert_true(result is None)
}

///|
test "custom rules override default thresholds and directions" {
  let old = "{\"step\":0,\"metrics\":{\"accuracy\":0.8,\"latency\":2}}"
  let new = "{\"step\":0,\"metrics\":{\"accuracy\":0.7,\"latency\":3}}"
  let rules = @json.parse(
    "{\"accuracy\":{\"direction\":\"higher\",\"tolerance\":0.2},\"latency\":{\"direction\":\"lower\",\"tolerance\":0.1}}",
  )
  guard! compare(old, new, rules~) is { "regressions": Array(items), .. }
  assert_eq(items.length(), 1)
  assert_true(items[0] is { "metric": String("latency"), .. })
}

///|
test "invalid metric rules are not silently ignored" {
  let data = "{\"step\":0,\"metrics\":{\"loss\":1}}"
  let rules = @json.parse(
    "{\"loss\":{\"direction\":\"unknown\",\"tolerance\":0.1}}",
  )
  let result = Some(compare(data, data, rules~)) catch { _ => None }
  assert_true(result is None)
}

///|
test "CSV accepts quoted headings and preserves missing metrics" {
  let left = "\u{FEFF}step,\"validation, loss\",accuracy\r\n1,0.4,0.9\r\n2,0.3,0.95"
  let right = "step,\"validation, loss\",accuracy\n1,0.35,\n2,0.29,0.95"
  let report = compare_logs(
    left,
    right,
    baseline_csv=true,
    candidate_csv=true,
    include_summary=true,
  )
  guard! report
    is {
      "shared_steps": Number(shared, ..),
      "missing": Array(missing),
      "summary": { "metrics": Array(metrics), .. },
      ..
    }
  assert_eq(shared, 2.0)
  assert_eq(missing.length(), 1)
  assert_true(
    missing[0]
    is { "metric": String("accuracy"), "missing_in": String("candidate"), .. },
  )
  assert_true(
    metrics[0]
    is {
      "metric": String("accuracy"),
      "paired_steps": Number(1.0, ..),
      "missing_candidate": Number(1.0, ..),
      "latest_pair": { "step": Number(2.0, ..), .. },
      ..
    },
  )
}

///|
test "CSV reports malformed rows and numeric inputs" {
  let baseline = "step,accuracy\n1,0.8"
  for
    rejected in [
      "step,step\n0,1", "step,accuracy\n1,0.8,1", "step,accuracy\n-1,0.8", "step,accuracy\n1,not-a-number",
      "step,accuracy\n1,\"0.8", "step,accuracy\n1,0.8\n1,0.9",
    ] {
    let result = Some(
      compare_logs(baseline, rejected, baseline_csv=true, candidate_csv=true),
    ) catch {
      _ => None
    }
    assert_true(result is None)
  }
}

///|
test "summary handles lower is better and both kinds of missing steps" {
  let left =
    #|{"step":1,"metrics":{"loss":4}}
    #|{"step":2,"metrics":{"loss":2}}
    #|{"step":3,"metrics":{"loss":5}}
  let right =
    #|{"step":1,"metrics":{"loss":3}}
    #|{"step":2,"metrics":{"loss":4}}
    #|{"step":5,"metrics":{"loss":7}}
  guard! compare_logs(left, right, include_summary=true)
    is {
      "summary": {
        "metrics": Array(metrics),
        "baseline_only_steps": Number(1.0, ..),
        "candidate_only_steps": Number(1.0, ..),
        ..
      },
      ..
    }
  assert_true(
    metrics[0]
    is {
      "direction": String("lower"),
      "improved": Number(1.0, ..),
      "regressed": Number(1.0, ..),
      "best": { "step": Number(1.0, ..), .. },
      "worst": { "step": Number(2.0, ..), .. },
      ..
    },
  )
}
