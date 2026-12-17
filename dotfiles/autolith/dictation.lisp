(in-package #:autolith)

;; One microphone per terminal. A worker owns the temporary WAV and transcription.
(defvar *dictation-lock* (sb-thread:make-mutex :name "dictation"))
(defvar *dictation-state* nil)

(load (merge-pathnames "voice.lisp" *load-truename*) :verbose nil :print nil)

(defun dictation-notice (ui text &optional (seconds 5))
  (terminal-ui-set-notice ui text :duration-seconds seconds))

(defun dictation-record (ui language model wav)
  (let ((process (dictation-start-recorder wav)))
    (unwind-protect
         (progn
           (sb-thread:with-mutex (*dictation-lock*) (setf *dictation-state* process))
           (dictation-notice ui (format nil "Recording U-Phoria input 1 (~A). Ctrl-T or Ctrl-Y to finish." language) 120)
           (sb-ext:process-wait process)
           (let ((stopped (sb-thread:with-mutex (*dictation-lock*)
                            (eq :stopping (shiftf *dictation-state* :transcribing)))))
             (dictation-check-recording process wav stopped))
           (dictation-notice ui "Filtering and transcribing locally…" 130)
           (multiple-value-bind (text filtered) (dictation-transcribe wav model language)
             (cond ((not (dictation-speech-p text))
                    (dictation-notice ui "No speech detected. Check U-Phoria input 1 and gain."))
                   (t (terminal-ui-insert-input ui text)
                    (dictation-notice ui (if filtered
                                             "Dictation inserted. Review before sending."
                                             "Dictation inserted without noise reduction."))))))
      (when (sb-ext:process-alive-p process) (sb-ext:process-kill process sb-posix:sigint))
      (sb-ext:process-close process))))

(defun dictation-stop ()
  (when (and (sb-ext:process-p *dictation-state*)
             (sb-ext:process-alive-p *dictation-state*)
             (sb-ext:process-kill *dictation-state* sb-posix:sigint))
    (setf *dictation-state* :stopping)))

(pushnew 'dictation-stop sb-ext:*exit-hooks*)

(defun dictation-worker (ui language model)
  (unwind-protect
       (handler-case
           (uiop:with-temporary-file (:pathname wav :type "wav"
                                      :directory (uiop:ensure-directory-pathname
                                                  (uiop:getenv "XDG_RUNTIME_DIR")))
             (dictation-record ui language model wav))
         (error (e) (dictation-notice ui (format nil "Dictation: ~A" e) 10)))
    (sb-thread:with-mutex (*dictation-lock*) (setf *dictation-state* nil))))

(defun dictation-toggle (ui language)
  (sb-thread:with-mutex (*dictation-lock*)
    (cond ((sb-ext:process-p *dictation-state*) (dictation-stop))
          (*dictation-state* (dictation-notice ui "Dictation is busy."))
          (t (let ((model (dictation-model language)))
               (unless model
                 (return-from dictation-toggle
                   (dictation-notice ui "Missing model: ~/.cache/autolith/ggml-base.bin" 10)))
               (sb-thread:make-thread (lambda () (dictation-worker ui language model))
                                      :name "Autolith dictation")
               (setf *dictation-state* :starting))))))

(defmethod terminal-ui-dispatch-event ((ui terminal-ui) (port channel-view) (event (eql :dictate-en)))
  (dictation-toggle ui "en"))

(defmethod terminal-ui-dispatch-event ((ui terminal-ui) (port channel-view) (event (eql :dictate-es)))
  (dictation-toggle ui "es"))

(setkey :dictate-en '("Ctrl-T" . "Toggle English dictation")
        :dictate-es '("Ctrl-Y" . "Toggle Spanish dictation"))
