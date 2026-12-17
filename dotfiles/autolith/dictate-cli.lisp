;;;; Entry point for Emacs. Stdout is reserved for the editable transcript.
(require :sb-posix)
(require :asdf)
(load (merge-pathnames "voice.lisp" *load-truename*) :verbose nil :print nil)

(defun dictate (language)
  (unless (member language '("en" "es") :test #'equal)
    (error "Usage: autolith-dictate en|es"))
  (let ((model (or (dictation-model language) (error "Whisper model unavailable.")))
        (dir (or (uiop:getenvp "XDG_RUNTIME_DIR") (error "Missing XDG_RUNTIME_DIR.")))
        (stopped nil))
    (uiop:with-temporary-file (:pathname wav :type "wav" :directory (uiop:ensure-directory-pathname dir))
      (let ((process (dictation-start-recorder wav)))
        (unwind-protect
             (progn
               ;; Forward the stop only to the recorder, not to the decoder.
               (handler-case (sb-ext:process-wait process)
                 (sb-sys:interactive-interrupt ()
                   (setf stopped t)
                   (when (sb-ext:process-alive-p process)
                     (sb-ext:process-kill process sb-posix:sigint))
                   (sb-ext:process-wait process)))
               (dictation-check-recording process wav stopped))
          (when (sb-ext:process-alive-p process)
            (sb-ext:process-kill process sb-posix:sigint))
          (sb-ext:process-close process)))
      (let ((text (dictation-transcribe wav model language)))
        (unless (dictation-speech-p text) (error "No speech detected."))
        (write-line text)))))

(handler-case (dictate (first (uiop:command-line-arguments)))
  (error (e)
    (format *error-output* "~A~%" e)
    (uiop:quit 1)))
