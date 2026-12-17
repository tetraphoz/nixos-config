(in-package #:autolith)

;; Autolith 0.77.1, terminal client only. Keep the native renderers across
;; config reloads so the labels are applied exactly once.
(defvar *tetra-message-header* #'application--message-header)
(defvar *tetra-call-entry* #'application--call-entry)

(defun application--message-header (application &key role timestamp author)
  "Label replies in both live Markdown and history, keeping the ● jump prefix."
  (funcall *tetra-message-header* application :role role :timestamp timestamp
           :author (if (and (eq role :assistant)
                            (typep application 'terminal-transcript-presenter))
                       (format nil "RESPUESTA · ~A" (or author (application-agent-name application)))
                       author)))

(defun application--call-entry (application call label)
  "Mark tool calls outside the clickable name, arguments and result spans."
  (let ((entry (funcall *tetra-call-entry* application call label)))
    (if (and entry (typep application 'terminal-transcript-presenter))
        (let* ((prefix "  ACCIÓN  ")
               (width (application--transcript-columns application))
               (header-width (loop for span in entry
                                   for text = (terminal-span-text span)
                                   for end = (position #\Newline text)
                                   sum (text-cell-width (if end (subseq text 0 end) text))
                                   until end)))
          ;; A newline before the native header disables its outcome marker.
          (if (<= (+ (text-cell-width prefix) header-width) width)
              (cons (terminal-span :legend-accent prefix) entry)
              entry))
        entry)))
