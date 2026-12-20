///|
test "e2e: a run exposes text, html and jsonl views of the same data" {
  let run = @api.fuzz(
    "varint",
    @core.Config::default().with_seed(1).with_max_execs(2000),
  ).unwrap()
  let text = run.summary()
  assert_true(text.contains("varint"))
  assert_true(text.contains("exec/s"))
  assert_true(text.contains("mismatch"))
  let page = run.html()
  assert_true(page.has_prefix("<!doctype html>"))
  assert_true(page.contains("moonsting report"))
  assert_true(run.jsonl().contains("\"kind\":\"mismatch\""))
}

///|
test "e2e: a clean target reports nothing but still explores" {
  let run = @api.fuzz(
    "json",
    @core.Config::default().with_seed(7).with_max_execs(6000),
  ).unwrap()
  assert_eq(run.findings().length(), 0)
  assert_true(run.corpus_size() > 20)
  assert_true(run.stats().novelty() > 20)
}

///|
test "e2e: every finding reproduces through replay" {
  let run = @api.fuzz(
    "varint",
    @core.Config::default().with_seed(5).with_max_execs(3000),
  ).unwrap()
  let findings = run.findings()
  assert_true(findings.length() > 0)
  let mut i = 0
  while i < findings.length() {
    assert_true(run.replay(findings[i].input()) != "")
    i = i + 1
  }
}

///|
test "e2e: emitted regression test is a complete, compilable test" {
  let run = @api.fuzz(
    "varint",
    @core.Config::default().with_seed(1).with_max_execs(2000),
  ).unwrap()
  let generated = run.regression_test(0)
  assert_true(generated.contains("test \"regress:"))
  assert_true(generated.contains("parse_hex("))
  // The body calls the public api and asserts the oracle's verdict. No
  // unresolved identifiers and no placeholder expected values.
  assert_true(generated.contains("@api.verdict(\"varint\", input)"))
  assert_true(generated.contains("assert_eq("))
  assert_true(generated.contains("\"\","))
  assert_true(!generated.contains("TODO"))
  assert_true(!generated.contains("<expected>"))
  // It tells the reader which package imports it needs.
  assert_true(generated.contains("QYF795/moonsting/api"))
  assert_eq(run.regression_test(99), "")
}

///|
test "e2e: the emitted assertion fails on the current build (the finding is real)" {
  let run = @api.fuzz(
    "varint",
    @core.Config::default().with_seed(1).with_max_execs(2000),
  ).unwrap()
  let finding = run.findings()[0]
  // Exactly what the generated test asserts, evaluated here: "" would mean the
  // oracle accepts. It does not, so the generated test is a failing test —
  // which is what a regression test for an unfixed bug is supposed to be.
  let verdict = @api.verdict(finding.target(), finding.input())
  assert_true(verdict != "")
  assert_eq(verdict, run.replay(finding.input()))
}

///|
test "api: verdict returns an empty string for an input the oracle accepts" {
  assert_eq(@api.verdict("varint", b"\x00"), "")
  assert_true(@api.verdict("nope", b"\x00").has_prefix("unknown target"))
}

///|
test "api: unknown target is a clean None" {
  assert_true(@api.fuzz("nope", @core.Config::default()) is None)
  assert_eq(@api.target_names().length(), 18)
}

///|
/// The same shape as the generated test, for a finding that has since been
/// fixed (the protobuf tag truncation, fixed in 0.4.0). This one passes: the
/// template in `--emit-test` turns green exactly when the finding is gone.
test "e2e: a fixed finding's regression test passes" {
  let input = @core.parse_hex("9080a4da80253d")
  assert_eq(@api.verdict("protobuf", input), "")
}
