(import :std/test :std/error ./bagatelle)
(export lambda-test)

(def (message-is expected)
  (lambda (e) (and (Error? e) (equal? (Error-message e) expected))))

(def lambda-test
  (test-suite "Unary lambda calculus"
    (def id '(lambda (i) i))
    (def capture
      '((lambda (f) ((lambda (x) (f x)) (lambda (b) b)))
        ((lambda (x) (lambda (y) x)) (lambda (a) a))))

    (test-case "Identity and application"
      (check (interpret id) => (closure 'i 'i '()))
      (check (interpret `((lambda (x) x) ,id)) => (interpret id)))

    (test-case "Closures retain their defining environment"
      (check (closure-parameter (interpret capture)) => 'a))

    (test-case "The nearest binding shadows outer bindings"
      (def expr '(((lambda (x) (lambda (x) x)) (lambda (a) a))
                  (lambda (b) b)))
      (check (closure-parameter (interpret expr)) => 'b))

    (test-case "Operator first and repeatable resumption"
      (def saved (step (initial capture)))
      (check (state-control saved) => (car capture))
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
          ((> (length (state-kont s)) 1) (error "Continuation grew" s))
          ((zero? fuel) (check (final? s) => #f))
          (else (loop (step s) (- fuel 1))))))))
