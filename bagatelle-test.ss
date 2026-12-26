(import :std/test :std/error ./bagatelle)
(export lambda-test let-test)

(def (message-is expected)
  (lambda (e) (and (Error? e) (equal? (Error-message e) expected))))

(def lambda-test
  (test-suite "Unary lambda calculus"
    (def id '(lambda (i) i))
    (def capture
      '((lambda (f) ((lambda (x) (f x)) (lambda (b) b)))
        ((lambda (x) (lambda (y) x)) (lambda (a) a))))

    (test-case "Identity and application"
      (check (interpret id) => (Closure 'i 'i '()))
      (check (interpret `((lambda (x) x) ,id)) => (interpret id)))

    (test-case "Closures retain their defining environment"
      (check (Closure-parameter (interpret capture)) => 'a))

    (test-case "The nearest binding shadows outer bindings"
      (def expr '(((lambda (x) (lambda (x) x)) (lambda (a) a))
                  (lambda (b) b)))
      (check (Closure-parameter (interpret expr)) => 'b))

    (test-case "Operator first and repeatable resumption"
      (def saved (step (initial capture)))
      (check (State-control saved) => (car capture))
      (check (run saved) => (interpret capture))
      (check (run saved) => (interpret capture)))

    (test-case "Unbound variables and malformed abstractions"
      (check-exception (interpret 'free) (message-is "Unbound variable"))
      (check-exception (interpret '(lambda (a b) a)) (message-is "Invalid expression")))

    (test-case "Even unused arguments are evaluated"
      (check-exception (interpret '((lambda (x) (lambda (y) y)) free))
                       (message-is "Unbound variable")))

    (test-case "Omega needs at most one frame over 100000 steps"
      (def omega '((lambda (x) (x x)) (lambda (x) (x x))))
      (let loop ((s (initial omega)) (fuel 100000))
        (cond
          ((> (length (State-kont s)) 1) (error "Continuation grew" s))
          ((zero? fuel) (check (final? s) => #f))
          (else (loop (step s) (- fuel 1))))))))

(def let-test
  (test-suite "Single-binding let"
    (def id '(lambda (i) i))
    (def nested
      '(let ((x (let ((a (lambda (i) i))) a)))
         (lambda (y) (let ((z (x y))) z))))

    (test-case "Lower everywhere, including unused bodies"
      (check (lower-let nested)
             => '((lambda (x) (lambda (y) ((lambda (z) z) (x y))))
                  ((lambda (a) a) (lambda (i) i))))
      (check (lower-let (lower-let nested)) => (lower-let nested))
      (check (interpret-let `(,nested ,id)) => (interpret id)))

    (test-case "The initializer sees the outer binding"
      (check (interpret-let `(let ((x ,id)) (let ((x x)) x))) => (interpret id))
      (check-exception (interpret-let '(let ((x x)) x)) (message-is "Unbound variable"))
      (check-exception (interpret-let `(let ((unused free)) ,id))
                       (message-is "Unbound variable")))

    (test-case "A closure captures the binding before shadowing"
      (check (interpret-let
              `(let ((x ,id))
                 (let ((f (lambda (y) x)))
                   (let ((x (lambda (a) a))) (f x)))))
             => (interpret id)))

    (test-case "Keep unary applications and reject malformed bindings"
      (check (interpret-let `((lambda (let) (let let)) ,id)) => (interpret id))
      (for-each
        (lambda (expr)
          (check-exception (lower-let expr) (message-is "Invalid expression")))
        '((let () x) (let ((x a) (y b)) x) (let ((1 x)) x)
          (let ((x)) x) (let ((x y)) x y))))

    (test-case "One expansion per occurrence, retaining the source and children"
      (def term (lambda+let 'read nested))
      (def expansion (force (Term-expansion term)))
      (check (Term-source expansion)
             => '((lambda (x) (lambda (y) (let ((z (x y))) z)))
                  (let ((a (lambda (i) i))) a)))
      (check (eq? (Application-operand (Term-form expansion))
                  (LetForm-initializer (Term-form term))) => #t)
      (check (lambda+let 'lower term) => (lower-let nested))
      (check (eq? expansion (force (Term-expansion term))) => #t)
      (check (Term-source term) => nested))

    (test-case "A specialized method bypasses the expansion"
      (def lang (language (mix with-let-free-variables
                            (mix with-free-variables (mix with-let unary-lambda)))))
      (def src '(let ((x y)) x))
      (def term (lang 'read src))
      (def guarded (Term src (Term-form term) (delay (error "Expansion forced"))))
      (check (lang 'free guarded) => '(y))
      (check-exception (lang 'lower guarded) (message-is "Expansion forced")))

    (test-case "Analysis and syntax commute, with or without a direct method"
      (def left (mix with-free-variables with-let))
      (def right (mix with-let with-free-variables))
      (for-each
        (lambda (increment)
          (def lang (language (mix increment unary-lambda)))
          (def (fv src) (lang 'free (lang 'read src)))
          (check (fv nested) => '())
          (check (fv '(let ((x a)) (x b))) => '(b a))
          (check (fv '(let ((x x)) x)) => '(x))
          (check (fv '(lambda (y) (let ((x (y z))) (let ((z x)) (z y))))) => '(z))
          (check (fv '(let ((x (y y))) (x y))) => '(y))
          (check (lang 'lower (lang 'read nested)) => (lower-let nested)))
        [left right (mix with-let-free-variables left)]))))
