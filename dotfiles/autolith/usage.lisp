(in-package #:autolith)

;; Retain the stock renderer once, including across terminal init reloads.
(defvar *usage-stock-details* (symbol-function 'terminal-status-details))

(defun usage-allowance-spans (usage)
  "Show remaining provider quotas before the model. Omit expired snapshots."
  (loop for (minutes used reset) in (getf usage :allowances)
        when (and (typep minutes '(integer 1)) (typep used '(integer 0 100))
                  (or (null reset) (and (integerp reset) (> reset (get-universal-time)))))
          append (list (terminal-span :status-accent
                                     (format nil "~A ~D% libre" (case minutes
                                                                  (10080 "7d") (1440 "24h")
                                                                  (otherwise (application--window-label minutes "")))
                                             (- 100 used)))
                       (terminal-span :status-dim
                                      (if reset
                                          (multiple-value-bind (s m h day month) (decode-universal-time reset)
                                            (declare (ignore s))
                                            (format nil " ↻ ~2,'0D/~2,'0D ~2,'0D:~2,'0D · " day month h m))
                                          " · ")))))

(defun terminal-status-details (state)
  "Add subscription limits alongside the native model and context display."
  (append (usage-allowance-spans (getf state :usage))
          (funcall *usage-stock-details* state)))

(defmethod terminal-ui-dispatch-event ((ui terminal-ui) (port channel-view) (event (eql :show-usage)))
  (input-port-apply port :command "(usage)"))

(setkey :show-usage '("Ctrl-O" . "Ver consumo, contexto y límites"))
