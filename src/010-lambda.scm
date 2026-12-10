;;; Unary call-by-value lambda calculus. Control is either a source
;;; S-expression to evaluate or a closure to return to the continuation.
(defstruct closure (parameter body env) transparent: #t)
(defstruct state (control env kont) transparent: #t)
(defstruct argument (operand env) transparent: #t)
(defstruct invoke (operator) transparent: #t)

;; Environments are alists, nearest binder first.
(def (lookup name env)
  (cond ((assq name env) => cdr)
        (else (error "Unbound variable" name))))

(def (initial expr)
  (state expr '() '()))

(def (final? s)
  (and (closure? (state-control s)) (null? (state-kont s))))

(def (step s)
  (match s
    ((state (? symbol? name) env k)
     (state (lookup name env) '() k))
    ((state ['lambda [(? symbol? x)] body] env k)
     (state (closure x body env) '() k))
    ((state [rator rand] env k)
     (state rator env (cons (argument rand env) k)))
    ((state (? closure? f) _ [(argument rand env) . k])
     (state rand env (cons (invoke f) k)))
    ((state (? closure? v) _ [(invoke (closure x body saved)) . k])
     ;; Enter the body with the callee's lexical environment and caller's k.
     (state body (cons (cons x v) saved) k))
    ((state (? closure?) _ []) (error "Already halted" s))
    (_ (error "Invalid expression" (state-control s)))))

(def (run s)
  (if (final? s) (state-control s) (run (step s))))

(def (interpret expr)
  (run (initial expr)))
