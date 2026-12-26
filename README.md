# Bagatelle

Baby steps towards [TUNES](https://tunes.org).
See the vision document
[Creators, Turtles and Puppeteers:
  Three Axes of Runtime Reflection for Simpler, Safer Computing](https://arxiv.org/abs/2612.24412)
([my PDF](https://fare.tunes.org/files/cs/bagatelle-substrates2027.pdf))

See the [ROADMAP](doc/ROADMAP.md) towards implementing it.


## Status

The [vision paper](doc/bagatelle-substrates2027.scrbl) describes the long-term goal.
The first experiment extends a unary λ-calculus with single-binding `let`
without changing the interpreter.


## Running the Code

I am using Gerbil v0.19 (from the current `v0.19-staging` branch) as my metasystem.

Run `make test` to execute the test suite.

For interactive use, start
`gxi -L ./bagatelle.ss` and try this at the REPL.


## Unary λ-calculus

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

## A nanopass for single-binding let

```scheme
(def src '(let ((x (lambda (i) i))) (x x)))
(lower-let src)       ; ((lambda (x) (x x)) (lambda (i) i))
(interpret-let src)   ; the identity closure
```

The pass rewrites `(let ((x e)) body)` to `((lambda (x) body) e)`.
The existing call-by-value machine evaluates `e` once in the outer environment.
Use `(initial (lower-let src))` to single-step the result. The pass reads the
whole input, including unused bodies, before execution. The core `interpret`
entry point retains its original behavior.

### Lazy delegation

Each source occurrence retains its S-expression, its parsed form and,
for derived forms, a promise for its one-step expansion. An operation
that has no method for a derived form delegates to that expansion.
Only use this fallback for operations the expansion preserves.

```scheme
(def lang (language (mix with-free-variables (mix with-let unary-lambda))))
(def term (lang 'read '(let ((x y)) (x z))))
(Term-source term)    ; (let ((x y)) (x z))
(lang 'free term)     ; (z y)
(lang 'lower term)    ; ((lambda (x) (x z)) y)
```

The free-variable analysis knows only variables, abstractions and applications.
It works even if you swap the two extensions. Both queries reuse the same
expansion. Adding `with-let-free-variables` as the outermost mixin lets
the analysis answer directly, without forcing that expansion.
