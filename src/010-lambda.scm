;;; Unary call-by-value lambda calculus. Control is either a source
;;; S-expression to evaluate or a closure to return to the continuation.
;; Expression   = Symbol | (lambda (Symbol) Expression) | (Expression Expression)
;; Environment  = List (Symbol × Value)
;; Value        = Closure
;; Closure      = (Closure Symbol Expression Environment)
;; Control      = Expression | Value
;; State        = (State Control Environment Continuation)
;; Continuation = List Frame
;; Frame        = (Argument Expression Environment) | (Invoke Value)

(defstruct Closure (parameter body env))
(defstruct State (control env kont))

;; Continuation frame constructors for an application (f a).

;; : Expression Environment → Frame
;; While evaluating f, remember the unevaluated a and the caller's environment.
;; Once f yields a closure, replace this frame with an Invoke frame and
;; evaluate a in the saved caller's environment.
(defstruct Argument (operand env))

;; : Value → Frame
;; While evaluating a, remember the closure obtained from f. Once a yields
;; a value, pop this frame and enter the body in the closure's environment
;; extended with the parameter bound to that value.
(defstruct Invoke (operator))

;; Environments are alists, nearest binder first.
;; : Symbol Environment → Value
(def (lookup name env)
  (cond ((assq name env) => cdr)
        (else (error "Unbound variable" name))))

;; : Expression → State
(def (initial expr)
  (State expr '() '()))

;; : State → Boolean
(def (final? s)
  (and (Closure? (State-control s)) (null? (State-kont s))))

;; : State → State
(def (step s)
  (match s
    ((State (? symbol? name) env k)
     (State (lookup name env) '() k))
    ((State ['lambda [(? symbol? x)] body] env k)
     (State (Closure x body env) '() k))
    ((State [rator rand] env k)
     (State rator env (cons (Argument rand env) k)))
    ((State (? Closure? f) _ [(Argument rand env) . k])
     (State rand env (cons (Invoke f) k)))
    ((State (? Closure? v) _ [(Invoke (Closure x body saved)) . k])
     ;; Enter the body with the callee's lexical environment and caller's k.
     (State body (cons (cons x v) saved) k))
    ((State (? Closure?) _ []) (error "Already halted" s))
    (_ (error "Invalid expression" (State-control s)))))

;; : State → Value
(def (run s)
  (if (final? s) (State-control s) (run (step s))))

;; : Expression → Value
(def (interpret expr)
  (run (initial expr)))
