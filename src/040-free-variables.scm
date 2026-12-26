;;; A second independent increment. Answers are sets of symbols represented
;;; by lists. This analysis only needs to know the three core forms.

(def (without-name x names)
  (cond ((null? names) '())
        ((eq? x (car names)) (cdr names))
        (else (cons (car names) (without-name x (cdr names))))))

(def (names-union xs ys)
  (cond ((null? xs) ys)
        ((memq (car xs) ys) (names-union (cdr xs) ys))
        (else (cons (car xs) (names-union (cdr xs) ys)))))

(def (with-free-variables super self)
  (lambda (op arg)
    (if (eq? op 'free)
      (match (Term-form arg)
        ((? symbol? x) [x])
        ((Abstraction x body) (without-name x (self 'free body)))
        ((Application f a) (names-union (self 'free f) (self 'free a)))
        (_ (super op arg)))
      (super op arg))))

;;; Optional shortcut. This is the only method that knows about both
;;; extensions. It can answer the query without forcing the expansion.
(def (with-let-free-variables super self)
  (lambda (op arg)
    (if (eq? op 'free)
      (match (Term-form arg)
        ((LetForm x init body)
         (names-union (without-name x (self 'free body)) (self 'free init)))
        (_ (super op arg)))
      (super op arg))))
