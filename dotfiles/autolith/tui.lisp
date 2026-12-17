(in-package #:autolith)

(defun bang-shell-input (text)
  "Translate !cmd or ! cmd into a local shell.run form. Skip Markdown images."
  (when (and (plusp (length text)) (char= #\! (char text 0))
             (not (uiop:string-prefix-p "![" text)))
    (let ((command (string-left-trim '(#\Space #\Tab) (subseq text 1))))
      (when (plusp (length command))
        ;; Print a single Lisp string so quotes and backslashes reach the shell.
        (with-standard-io-syntax
          (format nil "(shell.run :command ~S)" command))))))

(dolist (file '("dictation.lisp" "usage.lisp" "panel.lisp" "shortcuts.lisp"
                "leader.lisp" "presentation.lisp" "palette.lisp"))
  (load (merge-pathnames file *load-truename*) :verbose nil :print nil))

(defmethod input-port-apply :around ((view channel-view) (action (eql :submit)) &optional payload)
  "Expand local shortcuts only on direct, text-only submissions."
  (let* ((text (and (not (user-message-input-image-pathnames payload))
                    (not (channel-view-recalled-input view))
                    (user-message-input-text payload)))
         (shortcut (desk-shortcut text))
         (form (and text (bang-shell-input text))))
    (cond (shortcut
           (panel-action (channel-view-ui view) view (lambda (v) (desk-run v shortcut)))
           t)
          (form (call-next-method view action form))
          (t (call-next-method)))))
