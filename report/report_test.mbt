///|
test "report: regression test carries the input" {
  let finding = @core.Finding::new(
    @core.FindingKind::Mismatch,
    "varint.fast",
    b"\x80\x80\x80\x80\x80\x01",
    "expected v:1 got v:2",
    42,
  )
  let generated = @report.regression_test(finding)
  assert_true(generated.contains("test \"regress: varint.fast"))
  assert_true(generated.contains("808080808001"))
  assert_true(generated.contains("assert_eq"))
  assert_true(generated.contains("at exec 42"))
}

///|
test "report: json line is parseable by eye" {
  let finding = @core.Finding::new(
    @core.FindingKind::Violation,
    "json.lite",
    b"\"",
    "unterminated",
    7,
  )
  let line = @report.json_line(finding)
  assert_true(line.has_prefix("{"))
  assert_true(line.contains("\"kind\":\"violation\""))
  assert_true(line.contains("\"input\":\"22\""))
  assert_true(line.has_suffix("}\n"))
}

///|
test "report: coverage report lists ranges and gaps" {
  let text = @report.coverage_report([600, 601, 602, 605])
  assert_true(text.contains("4 ids hit"))
  assert_true(text.contains("600-602"))
  assert_true(text.contains("605"))
  assert_true(text.contains("gaps"))
  assert_true(text.contains("603-604"))
}

///|
test "report: an uninstrumented target says so" {
  let text = @report.coverage_report([])
  assert_true(text.contains("not instrumented"))
}

///|
test "report: a crash finding produces a note, not a test block" {
  let finding = @core.Finding::new(
    @core.FindingKind::Crash,
    "boom",
    b"\xde",
    "worker exited with code 7 on input 0 of 3",
    12,
  )
  let generated = @report.regression_test(finding)
  assert_true(generated.contains("CRASH"))
  assert_true(!generated.contains("test \""))
  assert_true(generated.contains("--isolate"))
  assert_true(generated.contains("--seed-input de"))
}

///|
test "report: generated test names differ for findings of the same length" {
  let a = @core.Finding::new(
    @core.FindingKind::Mismatch,
    "varint",
    b"12345",
    "expected v:1 got v:2",
    7,
  )
  let b = @core.Finding::new(
    @core.FindingKind::Mismatch,
    "varint",
    b"67890",
    "expected v:3 got v:4",
    99,
  )
  assert_true(@report.regression_test(a).contains("regress: varint @exec 7"))
  assert_true(@report.regression_test(b).contains("regress: varint @exec 99"))
}
