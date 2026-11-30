///|
priv enum CsvState {
  Start
  Plain
  Quoted
  Closed
}

///|
priv struct CsvRow {
  line : Int32
  fields : Array[String]
}

///|
fn csv_rows(input : String, label : String) -> Array[CsvRow] raise {
  let text = input[:].strip_prefix("\u{FEFF}").unwrap_or(input[:]).to_owned()
  let normalized = text
    .replace_all(old="\r\n", new="\n")
    .replace_all(old="\r", new="\n")
  let rows = []
  let mut fields = []
  let mut field = StringBuilder()
  let mut state = Start
  let mut line = 1
  let mut row_line = line
  for c in normalized {
    match (state, c) {
      (Quoted, '"') => state = Closed
      (Quoted, _) => {
        field.write_char(c)
        if c == '\n' {
          line += 1
        }
      }
      (Closed, '"') => {
        field.write_char('"')
        state = Quoted
      }
      (_, ',' | '\n') => {
        fields.push(field.to_string())
        field = StringBuilder()
        state = Start
        if c == '\n' {
          if fields.length() != 1 || fields[0].trim().to_owned() != "" {
            rows.push({ line: row_line, fields, })
          }
          fields = []
          line += 1
          row_line = line
        }
      }
      (Start, '"') => state = Quoted
      (Plain, '"') | (Closed, _) =>
        raise InvalidLog("\{label} CSV line \{line}: malformed quoted field")
      (_, _) => {
        field.write_char(c)
        state = Plain
      }
    }
  }
  match state {
    Quoted =>
      raise InvalidLog("\{label} CSV line \{row_line}: unclosed quoted field")
    Start if fields.is_empty() => ()
    _ => {
      fields.push(field.to_string())
      rows.push({ line: row_line, fields, })
    }
  }
  rows
}

///|
fn csv_number(cell : String, location : String) -> Double raise {
  let value = @string.parse_double(cell) catch {
    _ => raise InvalidLog("\{location}: expected a numeric metric")
  }
  if !value.is_finite() {
    raise InvalidLog("\{location}: expected a finite metric")
  }
  value
}

///|
fn csv_record(
  row : CsvRow,
  names : Array[String],
  step_column : Int32,
  label : String,
) -> (Int32, Map[String, Double]) raise {
  let location = "\{label} CSV line \{row.line}"
  if row.fields.length() != names.length() {
    raise InvalidLog(
      "\{location}: expected \{names.length()} fields, got \{row.fields.length()}",
    )
  }
  let step = @string.parse_int(row.fields[step_column].trim().to_owned()) catch {
    _ => raise InvalidLog("\{location}: step must be a nonnegative integer")
  }
  if step < 0 {
    raise InvalidLog("\{location}: step must be a nonnegative integer")
  }
  let metrics = Map([])
  for index, name in names {
    let value = row.fields[index].trim().to_owned()
    if index != step_column && value != "" {
      metrics[name] = csv_number(value, "\{location} metric \{name}")
    }
  }
  (step, metrics)
}

///|
fn parse_csv(input : String, label : String) -> Run raise {
  let rows = csv_rows(input, label)
  if rows.is_empty() {
    raise InvalidLog("\{label} CSV: missing header")
  }
  let names = rows[0].fields.map(fn(field) { field.trim().to_owned() })
  let seen : Map[String, Bool] = Map([])
  let mut step_column = None
  for index, name in names {
    if name == "" || seen.contains(name) {
      raise InvalidLog("\{label} CSV: blank or duplicate header \{name}")
    }
    seen[name] = true
    if name == "step" {
      step_column = Some(index)
    }
  }
  guard step_column is Some(index) else {
    raise InvalidLog("\{label} CSV: missing step column")
  }
  if names.length() < 2 {
    raise InvalidLog("\{label} CSV: expected at least one metric column")
  }
  let steps = Map([])
  for row in rows[1:] {
    let (step, metrics) = csv_record(row, names, index, label)
    if steps.contains(step) {
      raise InvalidLog("\{label} CSV line \{row.line}: duplicate step \{step}")
    }
    steps[step] = metrics
  }
  if steps.is_empty() {
    raise InvalidLog("\{label} CSV: no metric steps")
  }
  { config: Map([]), steps, }
}
