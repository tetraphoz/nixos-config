(in-package #:autolith)

;; The pinned Clinedi decoder consumes F1 as :ignore. Inspect only unhandled
;; sequences, leaving Escape, bracketed paste, and navigation to Clinedi.
(defvar *desk-original-escape* #'clinedi::input--read-escape)
(defun clinedi::input--read-escape (stream delay)
  (let* ((suffix (make-string-output-stream))
         (event (funcall *desk-original-escape* (make-echo-stream stream suffix) delay)))
    (if (and (eq event :ignore)
             (member (get-output-stream-string suffix) '("OP" "[11~" "[1P" "[57364u") :test #'equal))
        :desk-f1 event)))

(setf (gethash "F1" *terminal-key-events*) :desk-f1)
(setkey :desk-leader '("F1" . "Menú de atajos"))

(defparameter *desk-keys*
  '(("c" "Conversación" (("c" "Cola" "/queue") ("r" "Reanudar" "/resume")
                         ("u" "Uso y límites" "/usage") ("x" "Contexto" "/context")))
    ("m" "Modelo" (("m" "Elegir modelo" "/model") ("e" "Esfuerzo" "/effort")
                    ("s" "Preferencias" "/settings")))
    ("g" "Git" (("s" "Estado y rama" "/git") ("d" "Resumen de cambios" "/diff")))
    ("a" "Agenda y memoria" (("a" "Agenda" "/agenda") ("f" "Hechos" "/facts")
                             ("p" "Procedimientos" "/procedures")))
    ("v" "Voz" (("e" "Español" :dictate-es) ("i" "Inglés" :dictate-en)))
    ("h" "Ayuda" "/help") ("/" "Buscar acción" "/")))

;; Only this locally constructed picker supports single-letter shortcuts.
;; Never handle keys for approvals, server interactions or other pickers.
(defvar *desk-picker-event* #'channel-view-interaction--picker-event)
(defvar *desk-current-choices* nil)
(defun channel-view-interaction--picker-event (entry event)
  (let ((choices (getf (getf (channel-view-interaction-descriptor entry) :content) :choices)))
    (if (and *desk-current-choices* (eq choices *desk-current-choices*)
             (consp event) (eq (first event) :insert) (stringp (second event)))
        (let ((item (find (second event) choices :test #'string-equal :key (lambda (x) (getf x :id)))))
          (when item (channel-view-interaction--answer entry :choose (getf item :id))))
        (funcall *desk-picker-event* entry event))))

(defun desk-key-menu (view &optional (rows *desk-keys*) (prefix "F1"))
  (let* ((*desk-current-choices*
           (loop for (key name action) in rows
                 collect (list :id key :label (format nil "[~A]  ~A~A" key name (if (listp action) "  ›" "")))))
         (descriptor (list :kind :picker :title (format nil "~A · Esc: salir" prefix)
                           :content (list :search-p nil :choices *desk-current-choices*))))
    (multiple-value-bind (status id) (channel-view-pick view descriptor)
      (when (eq status :result)
        (let ((action (third (assoc id rows :test #'equal))))
          (cond ((null action) nil)
                ((consp action) (desk-key-menu view action (format nil "~A ~A" prefix id)))
                ((keywordp action) (terminal-ui-dispatch-event (channel-view-ui view) view action))
                (t (desk-run view (desk-shortcut action)))))))))

(defmethod terminal-ui-dispatch-event ((ui terminal-ui) (view channel-view) (event (eql :desk-leader)))
  (panel-action ui view #'desk-key-menu))
