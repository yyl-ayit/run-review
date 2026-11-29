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
