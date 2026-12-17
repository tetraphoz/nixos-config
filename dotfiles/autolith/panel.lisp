(in-package #:autolith)

(defun pending-panel-choice (entry index)
  "Use an immutable submission ID for selection, never its position or text."
  (let* ((id (getf entry :submission-id))
         (lane (getf entry :status))
         (text (or (getf entry :text) "")))
    (when (and (non-empty-string-p id) (member lane '(:queued :steering)))
      (list :id id
            :label (format nil "~D · ~A · ~A~A" index
                           (if (eq lane :queued) "Cola" "En curso: pendiente")
                           (if (zerop (length text)) "[sin texto]"
                               (sanitize-text (subseq text 0 (min 240 (length text))) :single-line-p t))
                           (if (> (length text) 240) "…" ""))
            :description (sanitize-text id :single-line-p t)))))

(defun pending-panel-confirm (view choice)
  (multiple-value-bind (status answer)
      (channel-view-pick
       view (list :kind :picker :title "¿Retirar este mensaje pendiente?"
                  :content (list :default-id "keep" :search-p nil
                                 :choices (list (list :id "keep" :label "Conservar")
                                                (list :id "remove" :label (format nil "Retirar: ~A" (getf choice :label))
                                                      :description (getf choice :description))))))
    (and (eq status :result) (equal answer "remove"))))

(defun pending-panel-open (view)
  "Show editable submissions on this connection. Never recall or submit a draft."
  (let* ((connection (or (channel-view--physical-id view)
                         (return-from pending-panel-open "Sin conexión.")))
         (queue (getf (channel-view--physical-call view :state :connection-id connection) :queue))
         (choices (loop for entry in (getf queue :entries) for i from 1
                        for choice = (pending-panel-choice entry i) when choice collect choice)))
    (unless choices (return-from pending-panel-open "No hay mensajes pendientes editables aquí."))
    (multiple-value-bind (status id)
        (channel-view-pick view (list :kind :picker :title "Pendientes · Enter: revisar · Esc: salir"
                                      :content (list :choices choices :search-p t)))
      (let ((choice (and (eq status :result)
                         (find id choices :test #'equal :key (lambda (item) (getf item :id))))))
        (when (and choice (pending-panel-confirm view choice))
          ;; The server checks ownership and eligibility atomically at removal.
          (let ((reply (channel-view--physical-call view :cancel-input :connection-id connection
                                                    :fields (list :submission-id id))))
            (if (and (eq (getf reply :status) :cancelled) (equal (getf reply :submission-id) id))
                "Mensaje retirado."
                "No se pudo confirmar la retirada. Actualiza con Ctrl-G.")))))))

(defun panel-action (ui view action)
  (let ((result (handler-case (funcall action view)
                  (world-mux-request-error (e)
                    (format nil "Solicitud rechazada (~A)." (world-mux-request-error-code e)))
                  ((or channel-subscription-unavailable world-mux-interrupted) () :disconnected)
                  (error () "No se pudo completar la operación. Revisa el estado."))))
    (when (or (stringp result) (eq result :disconnected))
      (terminal-ui-set-notice ui (if (stringp result) result "Sin conexión.") :duration-seconds 5))))

(defmethod terminal-ui-dispatch-event ((ui terminal-ui) (view channel-view) (event (eql :pending-panel)))
  (panel-action ui view #'pending-panel-open))

(defmethod terminal-ui-dispatch-event ((ui terminal-ui) (view channel-view) (event (eql :panel-model)))
  (panel-action ui view #'channel-view-pick-model))

(defmethod terminal-ui-dispatch-event ((ui terminal-ui) (view channel-view) (event (eql :panel-effort)))
  (panel-action ui view #'channel-view-pick-effort))

(setkey :pending-panel '("Ctrl-G" . "Revisar y retirar mensajes pendientes")
        :panel-model '("Ctrl-Q" . "Elegir modelo")
        :panel-effort '("Ctrl-R" . "Elegir esfuerzo de razonamiento"))
