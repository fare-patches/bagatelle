;;; Run with gxi -L ./bagatelle.ss test.ss
(def (check actual expected)
  (unless (equal? actual expected)
    (error "Unexpected result" actual expected)))

(def id '(lambda (i) i))
(check (interpret id) (closure 'i 'i '()))
(check (interpret `((lambda (x) x) ,id)) (interpret id))

;; Call a closure from an environment that binds x differently.
(def capture
  '((lambda (f) ((lambda (x) (f x)) (lambda (b) b)))
    ((lambda (x) (lambda (y) x)) (lambda (a) a))))
(check (closure-parameter (interpret capture)) 'a)
(check (closure-parameter
        (interpret '(((lambda (x) (lambda (x) x)) (lambda (a) a))
                     (lambda (b) b))))
       'b)

;; Reuse a saved state and verify operator-first evaluation.
(def saved (step (initial capture)))
(check (state-control saved) (car capture))
(check (run saved) (interpret capture))
(check (run saved) (interpret capture))

(def (fails? thunk)
  (with-catch (lambda (_) #t) (lambda () (thunk) #f)))
(check (fails? (lambda () (interpret 'free))) #t)
(check (fails? (lambda () (interpret '(lambda (a b) a)))) #t)
(check (fails? (lambda () (interpret '((lambda (x) (lambda (y) y)) free)))) #t)

;; Omega repeatedly enters a tail call. No more than one frame is needed.
(def omega '((lambda (x) (x x)) (lambda (x) (x x))))
(let loop ((s (initial omega)) (fuel 100000))
  (when (> (length (state-kont s)) 1) (error "Continuation grew" s))
  (unless (zero? fuel) (loop (step s) (- fuel 1))))
(displayln "Bagatelle tests passed")
