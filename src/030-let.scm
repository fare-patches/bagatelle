;;; One binding, one body. The initializer is outside the binding.
;;; Keep both children intact, even when they are themselves derived forms.
(defstruct LetForm (name initializer body))

;; Expand just the root. Re-reading the generated S-expression here would
;; lose the identities and cached expansions of the two subterms.
(def (expand-let x e b)
  (def f (Term `(lambda (,x) ,(Term-source b)) (Abstraction x b) #f))
  (Term [(Term-source f) (Term-source e)] (Application f e) #f))

(def (with-let super self)
  (lambda (op arg)
    (if (eq? op 'read)
      (match arg
        (['let [[(? symbol? x) init]] body]
         (let ((e (self 'read init)) (b (self 'read body)))
           (Term arg (LetForm x e b) (delay (expand-let x e b)))))
        (_ (super op arg)))
      (super op arg))))

(def lambda+let (language (mix with-let unary-lambda)))

;; : Source → UnarySource
(def (lower-let source)
  (lambda+let 'lower (lambda+let 'read source)))

(def (interpret-let source)
  (interpret (lower-let source)))
