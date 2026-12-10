;;; Unary call-by-value lambda calculus. Control is either a source
;;; S-expression to evaluate or a closure to return to the continuation.
;; Expression   = Symbol | (lambda (Symbol) Expression) | (Expression Expression)
;; Environment  = List (Symbol × Value)
;; Value        = Closure
;; Closure      = (closure Symbol Expression Environment)
;; Control      = Expression | Value
;; State        = (state Control Environment Continuation)
;; Continuation = List Frame
;; Frame        = (argument Expression Environment) | (invoke Value)

(defstruct closure (parameter body env) transparent: #t)
(defstruct state (control env kont) transparent: #t)

;; The two continuation frames for an application (f a).
;; While evaluating f, remember the unevaluated a and the caller's environment.
;; Once f yields a closure, replace this frame with an invoke frame and
;; evaluate a in the saved caller's environment.
(defstruct argument (operand env) transparent: #t)

;; While evaluating a, remember the closure obtained from f. Once a yields
;; a value, pop this frame and enter the body in the closure's environment
;; extended with the parameter bound to that value.
(defstruct invoke (operator) transparent: #t)

;; Environments are alists, nearest binder first.
;; : Symbol Environment → Value
(def (lookup name env)
  (cond ((assq name env) => cdr)
        (else (error "Unbound variable" name))))

;; : Expression → State
(def (initial expr)
  (state expr '() '()))

;; : State → Boolean
(def (final? s)
  (and (closure? (state-control s)) (null? (state-kont s))))

;; : State → State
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

;; : State → Value
(def (run s)
  (if (final? s) (state-control s) (run (step s))))

;; : Expression → Value
(def (interpret expr)
  (run (initial expr)))
