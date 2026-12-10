# Bagatelle

Baby steps towards TUNES. The first experiment evaluates the unary lambda
calculus with lexical scope and left-to-right call-by-value application.

[Design and implementation plan](DESIGN.md) explains how this interpreter
fits into the experiment in orthogonal persistence.

Use Gerbil from the `v0.19-staging` branch. Run `make test` to execute the
`:std/test` suite in a fresh `gxi` process. For interactive use, start
`gxi -L ./bagatelle.ss` and try this at the REPL.

```scheme
(def expr '((lambda (x) x) (lambda (y) y)))
(Closure-parameter (interpret expr))   ; y
(def s (step (initial expr)))
(State-control s)                     ; (lambda (x) x)
(run s)                               ; the identity closure
```

Gerbil's reader supplies S-expressions directly. A term is a symbol,
`(lambda (x) body)`, or `(operator operand)`. Only closures are values.
The interpreter checks forms as it reaches them, so errors in unused
lambda bodies can remain latent.

Each state contains control, a symbol-keyed association list and a
continuation. A closure saves its defining environment. An `Argument`
frame saves the caller's environment while the operator runs. An `Invoke`
frame holds the resulting closure while the operand runs. Entering the
body consumes that frame and extends the saved lexical environment.

Use `step` on a nonfinal state, `final?` to detect termination and
`run` to continue to a result. The interpreter leaves earlier states
intact, so a saved state can be stepped again.
