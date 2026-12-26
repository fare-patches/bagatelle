;;; A language answers queries about occurrences of expressions.
;;; (language 'read source) builds a term. Other queries take a term.
;;; A mixin extends super, referring to the final language through self.
;;; In particular, inherited operations can encounter new forms in children.

(def (mix child parent)
  (lambda (super self)
    (child (parent super self) self)))

(def (language mixin)
  (letrec ((self (lambda (op arg) ((force methods) op arg)))
           (methods (delay (mixin (delegate self) self))))
    self))

;; Keep the spelling of each occurrence. A derived form also carries a
;; promise for its one-step expansion, shared across delegated queries.
(defstruct Term (source form expansion))
(defstruct Abstraction (parameter body))
(defstruct Application (operator operand))

(def ((delegate self) op arg)
  (cond
    ((eq? op 'read) (error "Invalid expression" arg))
    ((Term-expansion arg) (self op (force (Term-expansion arg))))
    (else (error "Unknown operation" op (Term-source arg)))))

(def (unary-lambda super self)
  (lambda (op arg)
    (case op
      ((read)
       (match arg
         ((? symbol? x) (Term x x #f))
         (['lambda [(? symbol? x)] body]
          (Term arg (Abstraction x (self 'read body)) #f))
         ([f a]
          (Term arg (Application (self 'read f) (self 'read a)) #f))
         (_ (super op arg))))
      ((lower)
       (match (Term-form arg)
         ((? symbol? x) x)
         ((Abstraction x body) `(lambda (,x) ,(self 'lower body)))
         ((Application f a) [(self 'lower f) (self 'lower a)])
         (_ (super op arg))))
      (else (super op arg)))))
