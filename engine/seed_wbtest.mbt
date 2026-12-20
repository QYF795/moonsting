///|
/// A seed that already violates the oracle must be reported, like any other
/// candidate. Before this check `--seed-input <bad input>` reported nothing.
test "prime: a bad seed is oracle-checked and reported" {
  let case = @targets.find("varint").unwrap()
  let session = make(
    case,
    @core.Config::default().with_seed(1).with_max_execs(100),
  )
  let before = session.stats().execs()
  session.consider_seed(@core.parse_hex("ffffffff34"))
  assert_true(session.findings().length() > 0)
  assert_true(session.stats().execs() > before)
}

///|
test "prime: a good seed is accepted and no finding appears" {
  let case = @targets.find("varint").unwrap()
  let session = make(case, @core.Config::default().with_seed(1))
  let before = session.corpus_size()
  // varint's built-in seeds include a value that overflows 32 bits, so prime()
  // itself now reports a finding; use a plain accepted seed to check the
  // other branch.
  session.consider_seed(b"\x7f")
  assert_eq(session.findings().length(), 0)
  assert_true(session.corpus_size() >= before)
}
