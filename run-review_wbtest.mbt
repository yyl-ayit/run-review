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
