(import :std/test/base ./bagatelle-test)

(def config (TestConfig verbosity: VERBOSITY-CASE capture-output?: #f))
(def tests (TestModule "bagatelle-test" [lambda-test let-test] [] void void))
(unless (test-result-ok? (test-run! (TestHarness "Bagatelle" config [tests])))
  (exit 1))
